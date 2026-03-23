# Trigger Framework for B2B Commerce

## Core Principle

**One trigger per object, zero logic in the trigger.** The trigger file delegates all work to a handler class. This keeps triggers simple, testable, and merge-conflict-free.

```
Trigger file (5 lines)  →  TriggerHandler (routing)  →  Domain class (logic)
```

## TriggerHandler Abstract Base Class

```apex
public abstract class TriggerHandler {

    @TestVisible
    private static Set<String> bypassedHandlers = new Set<String>();

    private Boolean isExecuting = false;
    private Integer batchSize = 0;

    public void run() {
        if (isBypassed()) {
            return;
        }

        isExecuting = true;
        batchSize = Trigger.size;

        switch on Trigger.operationType {
            when BEFORE_INSERT  { beforeInsert(Trigger.new); }
            when BEFORE_UPDATE  { beforeUpdate(Trigger.new, Trigger.oldMap); }
            when BEFORE_DELETE  { beforeDelete(Trigger.old, Trigger.oldMap); }
            when AFTER_INSERT   { afterInsert(Trigger.new, Trigger.newMap); }
            when AFTER_UPDATE   { afterUpdate(Trigger.new, Trigger.oldMap, Trigger.newMap); }
            when AFTER_DELETE   { afterDelete(Trigger.old, Trigger.oldMap); }
            when AFTER_UNDELETE { afterUndelete(Trigger.new, Trigger.newMap); }
        }

        isExecuting = false;
    }

    protected virtual void beforeInsert(List<SObject> newRecords) {}
    protected virtual void beforeUpdate(List<SObject> newRecords, Map<Id, SObject> oldMap) {}
    protected virtual void beforeDelete(List<SObject> oldRecords, Map<Id, SObject> oldMap) {}
    protected virtual void afterInsert(List<SObject> newRecords, Map<Id, SObject> newMap) {}
    protected virtual void afterUpdate(List<SObject> newRecords, Map<Id, SObject> oldMap, Map<Id, SObject> newMap) {}
    protected virtual void afterDelete(List<SObject> oldRecords, Map<Id, SObject> oldMap) {}
    protected virtual void afterUndelete(List<SObject> newRecords, Map<Id, SObject> newMap) {}

    // --- Bypass mechanism ---

    public static void bypass(String handlerName) {
        bypassedHandlers.add(handlerName);
    }

    public static void clearBypass(String handlerName) {
        bypassedHandlers.remove(handlerName);
    }

    public static void clearAllBypasses() {
        bypassedHandlers.clear();
    }

    private Boolean isBypassed() {
        return bypassedHandlers.contains(getHandlerName());
    }

    private String getHandlerName() {
        return String.valueOf(this).substringBefore(':');
    }
}
```

## Trigger File Template

```apex
trigger WebCartTrigger on WebCart (
    before insert, before update, before delete,
    after insert, after update, after delete, after undelete
) {
    new WebCartTriggerHandler().run();
}
```

## Handler Implementation

```apex
public class WebCartTriggerHandler extends TriggerHandler {

    protected override void beforeUpdate(
        List<SObject> newRecords, Map<Id, SObject> oldMap
    ) {
        List<WebCart> carts = (List<WebCart>) newRecords;
        Map<Id, WebCart> oldCarts = (Map<Id, WebCart>) oldMap;

        Carts domain = new Carts(carts);
        domain.validateStatusTransitions(oldCarts);
    }

    protected override void afterUpdate(
        List<SObject> newRecords, Map<Id, SObject> oldMap, Map<Id, SObject> newMap
    ) {
        List<WebCart> carts = (List<WebCart>) newRecords;
        Map<Id, WebCart> oldCarts = (Map<Id, WebCart>) oldMap;

        List<WebCart> closedCarts = new List<WebCart>();
        for (WebCart c : carts) {
            WebCart old = oldCarts.get(c.Id);
            if (c.Status == 'Closed' && old.Status != 'Closed') {
                closedCarts.add(c);
            }
        }

        if (!closedCarts.isEmpty()) {
            CartArchiveService.archiveAsync(
                new Map<Id, WebCart>(closedCarts).keySet()
            );
        }
    }
}
```

## Recursive Trigger Prevention

### Static Flag Approach

```apex
public class TriggerControl {
    private static Set<String> executedContexts = new Set<String>();

    public static Boolean hasRun(String context) {
        return executedContexts.contains(context);
    }

    public static void setRun(String context) {
        executedContexts.add(context);
    }

    public static void reset(String context) {
        executedContexts.remove(context);
    }

    @TestVisible
    public static void resetAll() {
        executedContexts.clear();
    }
}
```

### Usage in Handler

```apex
protected override void afterUpdate(
    List<SObject> newRecords, Map<Id, SObject> oldMap, Map<Id, SObject> newMap
) {
    if (TriggerControl.hasRun('OrderTriggerHandler.afterUpdate')) {
        return;
    }
    TriggerControl.setRun('OrderTriggerHandler.afterUpdate');

    // ... handler logic ...
}
```

## Trigger Bypass via Custom Metadata

Define `TriggerBypass__mdt` to disable triggers per object without code deployment:

| Field | Type | Description |
|---|---|---|
| `ObjectApiName__c` | Text | e.g. `WebCart` |
| `HandlerClass__c` | Text | e.g. `WebCartTriggerHandler` |
| `IsActive__c` | Checkbox | Uncheck to bypass |

```apex
private Boolean isBypassed() {
    if (bypassedHandlers.contains(getHandlerName())) {
        return true;
    }

    List<TriggerBypass__mdt> configs = [
        SELECT IsActive__c FROM TriggerBypass__mdt
        WHERE HandlerClass__c = :getHandlerName() LIMIT 1
    ];

    return !configs.isEmpty() && !configs[0].IsActive__c;
}
```

## B2B Commerce Trigger Scenarios

### WebCart Triggers

| Event | Use Case |
|---|---|
| Before Update | Validate status transitions (Active → Checkout → Closed) |
| After Update | Archive closed carts, notify on abandoned carts |
| After Insert | Initialize cart defaults from buyer account settings |

### CartItem Triggers

| Event | Use Case |
|---|---|
| Before Insert | Enforce max line items, validate product entitlement |
| Before Update | Validate quantity against inventory, enforce min/max qty |
| After Insert/Update | Recalculate cart totals, fire repricing event |
| After Delete | Recalculate cart totals |

### Order Triggers

| Event | Use Case |
|---|---|
| Before Insert | Set default status, validate required fields |
| Before Update | Validate status transitions (Draft → Activated → Fulfilled) |
| After Insert | Send order confirmation, create integration log |
| After Update (status = Activated) | Push to ERP via Platform Event, reserve inventory |
| After Update (status = Cancelled) | Release inventory, notify fulfillment |

### OrderItem Triggers

| Event | Use Case |
|---|---|
| Before Insert | Validate price against entitled price book |
| After Insert | Update order totals, create delivery group association |
| After Update | Recalculate order totals |

## Order of Execution Awareness

Understanding Salesforce's order of execution prevents unexpected behavior:

```
1. System validation rules (required fields, field types)
2. BEFORE triggers
3. Custom validation rules
4. After duplicate rules
5. Record saved to database (not committed)
6. AFTER triggers
7. Assignment rules
8. Auto-response rules
9. Workflow rules  →  field updates  →  re-fire before/after update triggers
10. Processes / Flows (record-triggered)
11. Escalation rules
12. Entitlement rules
13. Roll-up summary fields recalculated
14. Cross-object formula fields updated
15. Criteria-based sharing re-evaluated
16. DML committed to database
17. Post-commit logic (sending email, enqueuing async)
```

### Key Implications for B2B Commerce

| Scenario | Impact |
|---|---|
| Workflow field update on CartItem | Re-fires before/after update triggers — use recursion guard |
| Flow on Order status change | Runs after your trigger — coordinate sequencing |
| Roll-up on Order from OrderItems | Happens after triggers — don't rely on aggregated total in trigger |
| Before trigger field change | Changes persist without explicit DML (use `Trigger.new` directly) |
| After trigger field change | Requires explicit DML (cannot modify `Trigger.new`) |

## Trigger + Batch Interaction

When a trigger fires during batch processing, each `execute()` chunk is a separate transaction:

```apex
protected override void afterInsert(
    List<SObject> newRecords, Map<Id, SObject> newMap
) {
    if (System.isBatch()) {
        // skip heavy async operations that would fail in batch context
        return;
    }

    // safe to enqueue or publish events here
    System.enqueueJob(new OrderSyncQueueable(newMap.keySet()));
}
```

## Error Handling in Triggers

### Before Triggers — addError()

```apex
protected override void beforeUpdate(
    List<SObject> newRecords, Map<Id, SObject> oldMap
) {
    for (SObject rec : newRecords) {
        Order o = (Order) rec;
        Order old = (Order) oldMap.get(o.Id);

        if (old.Status == 'Fulfilled' && o.Status != 'Fulfilled') {
            o.addError('Cannot change status of a fulfilled order.');
        }
    }
}
```

### After Triggers — Collect and Report

```apex
protected override void afterUpdate(
    List<SObject> newRecords, Map<Id, SObject> oldMap, Map<Id, SObject> newMap
) {
    List<B2BCommerceException> errors = new List<B2BCommerceException>();

    for (SObject rec : newRecords) {
        try {
            processRecord((Order) rec, (Order) oldMap.get(rec.Id));
        } catch (B2BCommerceException e) {
            errors.add(e);
        }
    }

    if (!errors.isEmpty()) {
        ErrorLogService.logErrors(errors);
    }
}
```

## Testing Triggers

### TestDataFactory Pattern

```apex
@IsTest
public class TestDataFactory {

    public static WebCart createCart(Id accountId, Id webStoreId) {
        WebCart cart = new WebCart(
            AccountId  = accountId,
            WebStoreId = webStoreId,
            Status     = 'Active',
            Name       = 'Test Cart'
        );
        insert cart;
        return cart;
    }

    public static List<CartItem> createCartItems(
        Id cartId, Integer count
    ) {
        List<Product2> products = createProducts(count);
        List<CartItem> items = new List<CartItem>();

        for (Integer i = 0; i < count; i++) {
            items.add(new CartItem(
                CartId     = cartId,
                Product2Id = products[i].Id,
                Quantity   = 1,
                Type       = 'Product',
                Name       = 'Item ' + i
            ));
        }
        insert items;
        return items;
    }

    public static List<Product2> createProducts(Integer count) {
        List<Product2> products = new List<Product2>();
        for (Integer i = 0; i < count; i++) {
            products.add(new Product2(
                Name              = 'Test Product ' + i,
                StockKeepingUnit  = 'SKU-' + String.valueOf(i).leftPad(5, '0'),
                IsActive          = true
            ));
        }
        insert products;
        return products;
    }

    public static Order createOrder(Id accountId, Id pricebookId) {
        Order o = new Order(
            AccountId     = accountId,
            Pricebook2Id  = pricebookId,
            EffectiveDate = Date.today(),
            Status        = 'Draft'
        );
        insert o;
        return o;
    }
}
```

### Trigger Test Example

```apex
@IsTest
static void testOrderStatusTransitionBlocked() {
    Account acc = new Account(Name = 'Test Buyer');
    insert acc;

    Order o = TestDataFactory.createOrder(acc.Id, Test.getStandardPricebookId());
    o.Status = 'Activated';
    update o;

    o.Status = 'Fulfilled';
    update o;

    Test.startTest();
    o.Status = 'Draft';
    Database.SaveResult sr = Database.update(o, false);
    Test.stopTest();

    System.assert(!sr.isSuccess(), 'Should block reverting fulfilled order to draft');
}
```

### Testing with Bypass

```apex
@IsTest
static void testBypassHandler() {
    TriggerHandler.bypass('OrderTriggerHandler');

    // trigger logic will be skipped
    Order o = TestDataFactory.createOrder(accId, pbId);

    TriggerHandler.clearBypass('OrderTriggerHandler');
}
```
