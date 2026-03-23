# Governor Limits Guide for B2B Commerce

## Critical Limits for B2B Scenarios

### Synchronous Transaction Limits

| Limit | Value | B2B Risk Level | Common Trigger |
|---|---|---|---|
| SOQL queries | 100 | **High** | Cart calculation with multiple extensions |
| SOQL rows returned | 50 000 | **High** | Product catalog queries, order history |
| DML statements | 150 | **Medium** | Checkout cart-to-order conversion |
| DML rows | 10 000 | **Medium** | Bulk order creation, data import |
| CPU time | 10 000 ms | **High** | Checkout flow combining price + tax + shipping |
| Heap size | 6 MB | **High** | Large cart serialization, product list caching |
| Callout time (per callout) | 120 000 ms | **Low** | ERP price lookup, tax calculation |
| Total callout time | 120 000 ms | **Medium** | Multiple external integrations in checkout |
| Callouts | 100 | **Low** | Rarely hit; batch callouts into single request |
| Future calls | 50 | **Low** | Post-checkout async processing |
| Queueable jobs | 50 | **Medium** | Chained order sync jobs |
| SOSL queries | 20 | **Low** | Product search |
| Email invocations | 10 | **Low** | Order confirmation emails |

### Asynchronous Limits

| Context | SOQL | DML Statements | CPU Time | Heap |
|---|---|---|---|---|
| `@future` | 100 | 150 | 60 000 ms | 12 MB |
| `Queueable` | 100 | 150 | 60 000 ms | 12 MB |
| `Batch` (per execute) | 100 | 150 | 60 000 ms | 12 MB |
| `Schedulable` | 100 | 150 | 60 000 ms | 12 MB |
| Platform Event trigger | 100 | 150 | 10 000 ms | 6 MB |

Key differences: `@future`, `Queueable`, and `Batch` get **6x CPU time** and **2x heap** compared to synchronous.

## Limit Consumption by B2B Operation

### Cart Operations

| Operation | Typical SOQL | Typical DML | CPU Estimate | Notes |
|---|---|---|---|---|
| Add to cart | 5–10 | 2–4 | 500–1 500 ms | Price lookup + cart upsert |
| Update quantity | 3–6 | 1–2 | 300–800 ms | Reprice single item |
| Remove item | 2–4 | 1–2 | 200–500 ms | Delete + recalculate totals |
| Cart calculation (full) | 15–30 | 5–15 | 2 000–6 000 ms | All extensions fire |
| Apply coupon | 5–8 | 2–4 | 500–1 200 ms | Promotion engine evaluation |

### Checkout Steps

| Step | Typical SOQL | Typical DML | CPU Estimate | Risk |
|---|---|---|---|---|
| Shipping calculation | 5–10 | 2–5 | 800–2 000 ms | Callout to carrier API |
| Tax calculation | 5–10 | 3–8 | 1 000–3 000 ms | Callout to tax engine |
| Payment authorization | 3–5 | 2–4 | 500–1 500 ms | Callout to gateway |
| Place order (cart → order) | 20–40 | 10–30 | 3 000–7 000 ms | **Highest risk** |
| Order confirmation | 3–5 | 2–3 | 300–800 ms | Email + platform event |

### Place Order Breakdown

The cart-to-order conversion is the most governor-intensive single operation:

```
Place Order Transaction
├── Read cart + items              (3–5 SOQL)
├── Create Order                   (1 DML)
├── Create OrderItems              (1 DML, up to N rows)
├── Create OrderDeliveryGroup      (1 DML)
├── Create OrderDeliveryGroupMethod(1 DML)
├── Link payment                   (1–2 DML)
├── Update cart status             (1 DML)
├── Fire platform event            (1 DML)
├── Post-processing triggers       (varies)
└── Total                          ~20–40 SOQL, ~10–30 DML
```

## Bulkification Patterns

### Anti-Pattern: SOQL in a Loop

```apex
// WRONG: hits 100-query limit at 100 items
for (CartItem item : cartItems) {
    PricebookEntry pbe = [
        SELECT UnitPrice FROM PricebookEntry
        WHERE Product2Id = :item.Product2Id
          AND Pricebook2Id = :pricebookId
        WITH SECURITY_ENFORCED
        LIMIT 1
    ];
    item.ListPrice = pbe.UnitPrice;
}
```

### Fix: Bulk Query + Map

```apex
Set<Id> productIds = new Set<Id>();
for (CartItem item : cartItems) {
    productIds.add(item.Product2Id);
}

Map<Id, Decimal> priceMap = new Map<Id, Decimal>();
for (PricebookEntry pbe : [
    SELECT Product2Id, UnitPrice
    FROM PricebookEntry
    WHERE Product2Id IN :productIds
      AND Pricebook2Id = :pricebookId
      AND IsActive = true
    WITH SECURITY_ENFORCED
]) {
    priceMap.put(pbe.Product2Id, pbe.UnitPrice);
}

for (CartItem item : cartItems) {
    Decimal price = priceMap.get(item.Product2Id);
    if (price != null) {
        item.ListPrice = price;
    }
}
```

### Anti-Pattern: DML in a Loop

```apex
// WRONG: hits 150-DML limit
for (CartItem item : cartItems) {
    item.SalesPrice = calculatePrice(item);
    update item;
}
```

### Fix: Collect and Single DML

```apex
List<CartItem> toUpdate = new List<CartItem>();
for (CartItem item : cartItems) {
    item.SalesPrice = calculatePrice(item);
    toUpdate.add(item);
}

SObjectAccessDecision decision = Security.stripInaccessible(
    AccessType.UPDATABLE, toUpdate
);
update decision.getRecords();
```

### Bulkified Trigger Handler

```apex
public class CartItemTriggerHandler {

    public static void afterInsert(List<CartItem> newItems) {
        Set<Id> productIds = new Set<Id>();
        Set<Id> cartIds = new Set<Id>();

        for (CartItem item : newItems) {
            productIds.add(item.Product2Id);
            cartIds.add(item.CartId);
        }

        Map<Id, Product2> products = new Map<Id, Product2>([
            SELECT Id, StockKeepingUnit, IsActive
            FROM Product2
            WHERE Id IN :productIds
            WITH SECURITY_ENFORCED
        ]);

        Map<Id, WebCart> carts = new Map<Id, WebCart>([
            SELECT Id, Status, AccountId
            FROM WebCart
            WHERE Id IN :cartIds
            WITH SECURITY_ENFORCED
        ]);

        List<CartItem> toUpdate = new List<CartItem>();
        for (CartItem item : newItems) {
            Product2 product = products.get(item.Product2Id);
            WebCart cart = carts.get(item.CartId);
            // apply business logic using pre-queried data
        }

        if (!toUpdate.isEmpty()) {
            SObjectAccessDecision decision = Security.stripInaccessible(
                AccessType.UPDATABLE, toUpdate
            );
            update decision.getRecords();
        }
    }
}
```

## Async Offloading Strategies

### When to Go Async

| Scenario | Sync OK? | Recommended Async |
|---|---|---|
| ERP order sync after checkout | No | Platform Event → Queueable |
| Inventory reservation callback | No | `@future(callout=true)` |
| Order confirmation email with PDF | Borderline | Queueable |
| Bulk price update (> 1 000 PBEs) | No | Batch Apex |
| Analytics aggregation | No | Async SOQL or Batch |
| Real-time tax calculation | Yes | Keep synchronous (user waits) |
| Payment authorization | Yes | Keep synchronous (user waits) |

### Platform Event for Post-Checkout

Decouple post-checkout processing from the buyer's transaction:

```apex
public class CheckoutCompletionService {

    public static void publishOrderEvent(Id orderId) {
        OrderSync__e event = new OrderSync__e(
            OrderId__c = orderId,
            Action__c  = 'NEW_ORDER'
        );

        Database.SaveResult sr = EventBus.publish(event);
        if (!sr.isSuccess()) {
            System.debug(LoggingLevel.ERROR,
                'Failed to publish OrderSync event: ' + sr.getErrors()
            );
        }
    }
}
```

```apex
public class OrderSyncEventTriggerHandler {

    public static void handleEvents(List<OrderSync__e> events) {
        Set<Id> orderIds = new Set<Id>();
        for (OrderSync__e evt : events) {
            orderIds.add(evt.OrderId__c);
        }

        System.enqueueJob(new ERPOrderSyncQueueable(orderIds));
    }
}
```

### Queueable with Callout

```apex
public class ERPOrderSyncQueueable implements Queueable, Database.AllowsCallouts {

    private Set<Id> orderIds;

    public ERPOrderSyncQueueable(Set<Id> orderIds) {
        this.orderIds = orderIds;
    }

    public void execute(QueueableContext ctx) {
        List<Order> orders = [
            SELECT Id, OrderNumber, TotalAmount, Status,
                (SELECT Id, Product2.StockKeepingUnit, Quantity, UnitPrice
                 FROM OrderItems)
            FROM Order
            WHERE Id IN :orderIds
            WITH SECURITY_ENFORCED
        ];

        for (Order ord : orders) {
            HttpRequest req = new HttpRequest();
            req.setEndpoint('callout:ERP_Order_API/orders');
            req.setMethod('POST');
            req.setHeader('Content-Type', 'application/json');
            req.setBody(JSON.serialize(buildPayload(ord)));
            req.setTimeout(30000);

            HttpResponse res = new Http().send(req);
            if (res.getStatusCode() != 200 && res.getStatusCode() != 201) {
                logFailure(ord.Id, res);
            }
        }
    }

    private Map<String, Object> buildPayload(Order ord) {
        return new Map<String, Object>{
            'orderNumber' => ord.OrderNumber,
            'totalAmount' => ord.TotalAmount,
            'items'       => ord.OrderItems
        };
    }

    private void logFailure(Id orderId, HttpResponse res) {
        System.debug(LoggingLevel.ERROR,
            'ERP sync failed for Order ' + orderId +
            ' Status: ' + res.getStatusCode() +
            ' Body: ' + res.getBody()
        );
    }
}
```

## Limits Class Monitoring

### In-Code Monitoring

```apex
public class LimitsMonitor {

    public static void checkpoint(String label) {
        System.debug(LoggingLevel.INFO, String.format(
            'LIMITS [{0}] SOQL: {1}/{2} | Rows: {3}/{4} | DML: {5}/{6} | ' +
            'DML Rows: {7}/{8} | CPU: {9}/{10} | Heap: {11}/{12}',
            new List<Object>{
                label,
                Limits.getQueries(), Limits.getLimitQueries(),
                Limits.getQueryRows(), Limits.getLimitQueryRows(),
                Limits.getDmlStatements(), Limits.getLimitDmlStatements(),
                Limits.getDmlRows(), Limits.getLimitDmlRows(),
                Limits.getCpuTime(), Limits.getLimitCpuTime(),
                Limits.getHeapSize(), Limits.getLimitHeapSize()
            }
        ));
    }

    public static Boolean isApproachingLimit(String limitType, Decimal thresholdPct) {
        Decimal used;
        Decimal max;

        switch on limitType {
            when 'SOQL' {
                used = Limits.getQueries();
                max = Limits.getLimitQueries();
            }
            when 'DML' {
                used = Limits.getDmlStatements();
                max = Limits.getLimitDmlStatements();
            }
            when 'CPU' {
                used = Limits.getCpuTime();
                max = Limits.getLimitCpuTime();
            }
            when 'HEAP' {
                used = Limits.getHeapSize();
                max = Limits.getLimitHeapSize();
            }
            when else {
                return false;
            }
        }

        return (used / max * 100) >= thresholdPct;
    }
}
```

### Test Assertions for Limit Budgets

Catch governor regressions in unit tests:

```apex
@IsTest
static void testCartCalculation_limitBudget() {
    WebCart cart = B2BTestDataFactory.createCartWithItems(50);

    Integer queriesBefore = Limits.getQueries();
    Integer dmlBefore = Limits.getDmlStatements();
    Integer cpuBefore = Limits.getCpuTime();

    Test.startTest();
    CartCalculationService.calculateCart(cart.Id);
    Test.stopTest();

    Integer queriesUsed = Limits.getQueries() - queriesBefore;
    Integer dmlUsed = Limits.getDmlStatements() - dmlBefore;
    Integer cpuUsed = Limits.getCpuTime() - cpuBefore;

    System.assert(queriesUsed <= 30,
        'Cart calculation used ' + queriesUsed + ' queries; budget is 30');
    System.assert(dmlUsed <= 15,
        'Cart calculation used ' + dmlUsed + ' DML; budget is 15');
    System.assert(cpuUsed <= 5000,
        'Cart calculation used ' + cpuUsed + 'ms CPU; budget is 5000ms');
}
```

## Limit Exception Handling

### Graceful Degradation Pattern

```apex
public class LimitSafeService {

    public static List<Product2> getProductsSafely(Set<Id> productIds) {
        if (LimitsMonitor.isApproachingLimit('SOQL', 80)) {
            System.debug(LoggingLevel.WARN, 'SOQL limit at 80%, returning cached data');
            return getCachedProducts(productIds);
        }

        return [
            SELECT Id, Name, StockKeepingUnit
            FROM Product2
            WHERE Id IN :productIds
            WITH SECURITY_ENFORCED
        ];
    }

    private static List<Product2> getCachedProducts(Set<Id> productIds) {
        Cache.OrgPartition partition = Cache.Org.getPartition('local.B2BProducts');
        List<Product2> results = new List<Product2>();
        for (Id pid : productIds) {
            Product2 cached = (Product2) partition.get('prod_' + pid);
            if (cached != null) {
                results.add(cached);
            }
        }
        return results;
    }
}
```

### Catching Limit Exceptions

```apex
try {
    CartCalculationService.calculateCart(cartId);
} catch (System.LimitException e) {
    System.debug(LoggingLevel.ERROR, 'Governor limit exceeded: ' + e.getMessage());
    // LimitException cannot be caught in production — this only works in tests.
    // In production, prevent limit breaches proactively using LimitsMonitor.
}
```

`System.LimitException` is **uncatchable in production**. The only defense is proactive monitoring and circuit-breaking before limits are reached.

## Limit-Safe Patterns for Checkout Flow

### Budget Allocation

Reserve governor capacity across checkout steps:

| Checkout Step | SOQL Budget | DML Budget | CPU Budget |
|---|---|---|---|
| Cart validation | 10 | 5 | 1 000 ms |
| Pricing | 15 | 5 | 2 000 ms |
| Shipping | 10 | 5 | 1 500 ms |
| Tax | 10 | 5 | 1 500 ms |
| Payment | 5 | 5 | 1 000 ms |
| Place order | 25 | 15 | 2 000 ms |
| **Reserve** | **25** | **110** | **1 000 ms** |
| **Total** | **100** | **150** | **10 000 ms** |

### Multi-Step Checkout with Limit Checks

```apex
public class CheckoutOrchestrator {

    public static CheckoutResult processCheckout(Id cartId) {
        CheckoutResult result = new CheckoutResult();

        LimitsMonitor.checkpoint('checkout:start');

        result.pricingResult = PricingService.calculate(cartId);
        LimitsMonitor.checkpoint('checkout:post-pricing');

        if (LimitsMonitor.isApproachingLimit('SOQL', 60)) {
            result.addWarning('High SOQL usage after pricing');
        }

        result.shippingResult = ShippingService.calculate(cartId);
        LimitsMonitor.checkpoint('checkout:post-shipping');

        result.taxResult = TaxService.calculate(cartId);
        LimitsMonitor.checkpoint('checkout:post-tax');

        if (LimitsMonitor.isApproachingLimit('CPU', 70)) {
            result.addWarning('CPU approaching limit; deferring non-critical work');
        }

        result.orderId = OrderCreationService.createOrder(cartId);
        LimitsMonitor.checkpoint('checkout:post-order');

        CheckoutCompletionService.publishOrderEvent(result.orderId);
        LimitsMonitor.checkpoint('checkout:complete');

        return result;
    }
}
```

## Async Limits Comparison

| Feature | `@future` | `Queueable` | `Batch` | `Schedulable` |
|---|---|---|---|---|
| Callouts | Yes (with annotation) | Yes (implements interface) | Yes (per execute) | No (chain to Queueable) |
| Chaining | No | Yes (1 child job) | No | No |
| State passing | Primitive params only | Full object state | Stateful interface | No state |
| Max concurrent | 50 per txn | 50 per txn | 5 active batches | 100 scheduled |
| Governor limits | Async (60s CPU, 12 MB) | Async (60s CPU, 12 MB) | Async per execute | Async |
| Monitoring | Limited | `AsyncApexJob` | `AsyncApexJob` | `CronTrigger` |
| Use case | Fire-and-forget callouts | Chained processing, ERP sync | Bulk data operations (> 10 K rows) | Scheduled cache warming, cleanup |
| B2B example | Inventory reservation | Order → ERP sync | Nightly price book refresh | Cache warming at 6 AM |

### Choosing the Right Async Pattern

```
Need to process > 10,000 records?
├── YES → Batch Apex (scope 200)
└── NO
    ├── Need callout?
    │   ├── YES → Need to chain jobs?
    │   │   ├── YES → Queueable (AllowsCallouts)
    │   │   └── NO  → @future(callout=true) for simple cases
    │   └── NO  → Need complex state?
    │       ├── YES → Queueable
    │       └── NO  → @future for simple fire-and-forget
    └── Need to run on schedule?
        └── YES → Schedulable → chains to Queueable/Batch
```
