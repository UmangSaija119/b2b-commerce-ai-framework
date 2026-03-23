# Batch, Queueable & Schedulable Apex for B2B Commerce

## Async Pattern Selection

```
What do you need?
├── Process large dataset (>200 records)?
│   └── Batch Apex (Database.Batchable)
│       ✓ Processes millions of records in chunks
│       ✓ Each chunk gets fresh governor limits
│       ✗ Cannot chain easily; use finish() to enqueue next job
│
├── Chain sequential steps (step A → step B → step C)?
│   └── Queueable Apex (System.Queueable)
│       ✓ Chain by enqueuing next Queueable in execute()
│       ✓ Supports member variables (pass state via constructor)
│       ✗ Stack depth limit: 5 chained jobs (or unlimited with feature)
│
├── Run on a schedule (daily, hourly)?
│   └── Schedulable Apex (System.Schedulable)
│       ✓ Cron-based scheduling
│       ✓ Often launches a Batch job from execute()
│       ✗ Limited to 100 scheduled jobs per org
│
├── Quick fire-and-forget from trigger?
│   └── @future method
│       ✓ Simple, no class setup
│       ✓ Supports callout=true
│       ✗ Cannot chain, no state, 50 calls per transaction
│
└── React to data changes in near-real-time?
    └── Platform Event trigger
        ✓ Runs in its own transaction
        ✓ Retry policy on failure
        ✗ Not idempotent by default — design for at-least-once delivery
```

## Batch Apex Template

### Product Sync Batch

```apex
public class ProductSyncBatch implements
    Database.Batchable<SObject>,
    Database.Stateful,
    Database.AllowsCallouts
{
    private Integer successCount = 0;
    private Integer failureCount = 0;
    private List<String> errorMessages = new List<String>();

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, StockKeepingUnit, Name, ProductCode,
                   IsActive, ExternalId__c, LastModifiedDate
            FROM Product2
            WHERE SyncStatus__c = 'Pending'
            WITH SECURITY_ENFORCED
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Product2> scope) {
        try {
            List<Product2> toUpdate = new List<Product2>();

            Map<String, Object> erpData = callERPForProducts(scope);

            for (Product2 p : scope) {
                try {
                    applyERPData(p, erpData);
                    p.SyncStatus__c = 'Synced';
                    p.LastSyncDate__c = Datetime.now();
                    toUpdate.add(p);
                    successCount++;
                } catch (Exception e) {
                    p.SyncStatus__c = 'Error';
                    p.SyncErrorMessage__c = e.getMessage().abbreviate(255);
                    toUpdate.add(p);
                    failureCount++;
                    errorMessages.add(p.StockKeepingUnit + ': ' + e.getMessage());
                }
            }

            if (!toUpdate.isEmpty()) {
                SObjectAccessDecision dec = Security.stripInaccessible(
                    AccessType.UPDATABLE, toUpdate
                );
                Database.update(dec.getRecords(), false);
            }
        } catch (Exception e) {
            failureCount += scope.size();
            errorMessages.add('Batch chunk failed: ' + e.getMessage());
        }
    }

    public void finish(Database.BatchableContext bc) {
        AsyncApexJob job = [
            SELECT Id, Status, NumberOfErrors,
                   JobItemsProcessed, TotalJobItems
            FROM AsyncApexJob
            WHERE Id = :bc.getJobId()
        ];

        String summary = String.format(
            'Product Sync: {0} success, {1} failures. Job status: {2}',
            new List<Object>{ successCount, failureCount, job.Status }
        );

        Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
        mail.setToAddresses(new List<String>{ 'admin@example.com' });
        mail.setSubject('Product Sync Batch Complete');
        mail.setPlainTextBody(summary + '\n\nErrors:\n' +
            String.join(errorMessages, '\n'));
        Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ mail });
    }

    private Map<String, Object> callERPForProducts(List<Product2> products) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:ERP_Product_API/products/batch');
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setTimeout(120000);

        List<String> skus = new List<String>();
        for (Product2 p : products) {
            skus.add(p.StockKeepingUnit);
        }
        req.setBody(JSON.serialize(new Map<String, Object>{ 'skus' => skus }));

        HttpResponse res = new Http().send(req);
        if (res.getStatusCode() != 200) {
            throw new IntegrationException(
                'ERP returned ' + res.getStatusCode(), res.getStatusCode()
            );
        }
        return (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
    }

    private void applyERPData(Product2 product, Map<String, Object> erpData) {
        // map ERP fields to Salesforce fields
    }
}
```

### Launching a Batch

```apex
ProductSyncBatch batch = new ProductSyncBatch();
Id jobId = Database.executeBatch(batch, 50);
```

### Batch Scope Size Guidelines

| Scenario | Recommended Scope | Rationale |
|---|---|---|
| Simple field updates | 200 (max) | No callouts, fast DML |
| With HTTP callouts | 10–25 | Callout time eats into governor limits |
| Complex calculations | 50–100 | Balance CPU time vs chunk count |
| Cross-object DML | 50 | Avoid lock contention on parent records |
| With Platform Event publish | 100 | Stay under 150 DML statements |

## Database.Stateful

`Database.Stateful` preserves instance variable values across `execute()` chunks. Without it, all member variables reset between chunks.

```apex
public class PriceUpdateBatch implements
    Database.Batchable<SObject>, Database.Stateful
{
    private Decimal totalPriceAdjustment = 0;
    private Integer recordsProcessed = 0;

    public void execute(Database.BatchableContext bc, List<PricebookEntry> scope) {
        for (PricebookEntry pbe : scope) {
            Decimal oldPrice = pbe.UnitPrice;
            pbe.UnitPrice = calculateNewPrice(pbe);
            totalPriceAdjustment += (pbe.UnitPrice - oldPrice);
            recordsProcessed++;
        }

        SObjectAccessDecision dec = Security.stripInaccessible(
            AccessType.UPDATABLE, scope
        );
        update dec.getRecords();
    }

    public void finish(Database.BatchableContext bc) {
        System.debug('Processed: ' + recordsProcessed +
                     ', Total adjustment: ' + totalPriceAdjustment);
    }
}
```

**Caution**: `Database.Stateful` serializes/deserializes the class between chunks. Keep state variables small — never accumulate large collections.

## Queueable Apex

### Order Sync Queueable

```apex
public class OrderSyncQueueable implements Queueable, Database.AllowsCallouts {
    private Set<Id> orderIds;

    public OrderSyncQueueable(Set<Id> orderIds) {
        this.orderIds = orderIds;
    }

    public void execute(QueueableContext ctx) {
        List<Order> orders = [
            SELECT Id, OrderNumber, Status, TotalAmount, AccountId,
                   Account.Name, CurrencyIsoCode, EffectiveDate,
                   (SELECT Id, Product2.StockKeepingUnit,
                           Quantity, UnitPrice, TotalPrice
                    FROM OrderItems)
            FROM Order
            WHERE Id IN :orderIds
            WITH SECURITY_ENFORCED
        ];

        for (Order o : orders) {
            try {
                pushOrderToERP(o);
                o.ExternalSyncStatus__c = 'Synced';
            } catch (Exception e) {
                o.ExternalSyncStatus__c = 'Error';
                o.SyncErrorMessage__c = e.getMessage().abbreviate(255);
            }
        }

        SObjectAccessDecision dec = Security.stripInaccessible(
            AccessType.UPDATABLE, orders
        );
        update dec.getRecords();
    }

    private void pushOrderToERP(Order o) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:ERP_Order_API/orders');
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setBody(JSON.serialize(o));

        HttpResponse res = new Http().send(req);
        if (res.getStatusCode() != 200 && res.getStatusCode() != 201) {
            throw new IntegrationException(
                'ERP order push failed: ' + res.getBody(), res.getStatusCode()
            );
        }
    }
}
```

### Enqueue from Trigger

```apex
System.enqueueJob(new OrderSyncQueueable(orderIds));
```

## Queueable Chaining Pattern

Process sequential steps where each step depends on the previous one:

```apex
public class InventoryRefreshChain implements Queueable, Database.AllowsCallouts {
    private Integer step;
    private List<String> warehouseIds;

    public InventoryRefreshChain(List<String> warehouseIds, Integer step) {
        this.warehouseIds = warehouseIds;
        this.step = step;
    }

    public void execute(QueueableContext ctx) {
        if (step >= warehouseIds.size()) {
            return;
        }

        String warehouseId = warehouseIds[step];
        refreshInventoryForWarehouse(warehouseId);

        if (step + 1 < warehouseIds.size()) {
            System.enqueueJob(
                new InventoryRefreshChain(warehouseIds, step + 1)
            );
        }
    }

    private void refreshInventoryForWarehouse(String warehouseId) {
        // callout to WMS, update Product2 inventory fields
    }
}
```

**Launch the chain**:
```apex
List<String> warehouses = new List<String>{ 'WH-001', 'WH-002', 'WH-003' };
System.enqueueJob(new InventoryRefreshChain(warehouses, 0));
```

## Schedulable Apex

### Nightly Price Refresh

```apex
public class NightlyPriceRefreshSchedulable implements Schedulable {

    public void execute(SchedulableContext ctx) {
        PriceUpdateBatch batch = new PriceUpdateBatch();
        Database.executeBatch(batch, 100);
    }
}
```

### Scheduling via Apex

```apex
// Every day at 2:00 AM
String cronExp = '0 0 2 * * ?';
System.schedule('Nightly Price Refresh', cronExp, new NightlyPriceRefreshSchedulable());
```

### Common Cron Expressions

| Schedule | Cron Expression |
|---|---|
| Every day at 2 AM | `0 0 2 * * ?` |
| Every hour | `0 0 * * * ?` |
| Every 15 minutes | `0 0/15 * * * ?` |
| Weekdays at 6 AM | `0 0 6 ? * MON-FRI` |
| First day of month at midnight | `0 0 0 1 * ?` |
| Every Sunday at 11 PM | `0 0 23 ? * SUN` |

### Abandoned Cart Cleanup

```apex
public class AbandonedCartCleanupSchedulable implements Schedulable {

    public void execute(SchedulableContext ctx) {
        Database.executeBatch(new AbandonedCartCleanupBatch(), 200);
    }
}

public class AbandonedCartCleanupBatch implements Database.Batchable<SObject> {

    public Database.QueryLocator start(Database.BatchableContext bc) {
        Datetime cutoff = Datetime.now().addDays(-30);
        return Database.getQueryLocator([
            SELECT Id FROM WebCart
            WHERE Status = 'Active'
              AND LastModifiedDate < :cutoff
            WITH SECURITY_ENFORCED
        ]);
    }

    public void execute(Database.BatchableContext bc, List<WebCart> scope) {
        for (WebCart cart : scope) {
            cart.Status = 'Closed';
        }
        SObjectAccessDecision dec = Security.stripInaccessible(
            AccessType.UPDATABLE, scope
        );
        update dec.getRecords();
    }

    public void finish(Database.BatchableContext bc) {}
}
```

## @future Methods

```apex
public class InventoryCalloutService {

    @future(callout=true)
    public static void syncInventoryAsync(Set<String> skus) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:WMS_API/inventory/check');
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setBody(JSON.serialize(new Map<String, Object>{ 'skus' => skus }));

        HttpResponse res = new Http().send(req);
        if (res.getStatusCode() == 200) {
            processInventoryResponse(res.getBody());
        }
    }

    private static void processInventoryResponse(String body) {
        // parse and update Product2 inventory fields
    }
}
```

### @future Limitations

| Constraint | Limit |
|---|---|
| Calls per transaction | 50 |
| Parameters | Only primitive types and collections of primitives |
| Chaining | Cannot call a @future from a @future |
| State | No instance state (static method) |
| Return type | Must be `void` |
| Callout in batch | Cannot call @future from batch execute() |

Prefer Queueable over @future for new development — Queueable supports complex types, state, and chaining.

## Platform Event-Triggered Processing

### Event Definition

```
OrderSync__e (Platform Event)
├── OrderId__c       (Text)
├── Action__c        (Text: 'Create', 'Update', 'Cancel')
├── Payload__c       (Long Text Area — JSON)
```

### Publishing from Trigger

```apex
protected override void afterUpdate(
    List<SObject> newRecords, Map<Id, SObject> oldMap, Map<Id, SObject> newMap
) {
    List<OrderSync__e> events = new List<OrderSync__e>();

    for (SObject rec : newRecords) {
        Order o = (Order) rec;
        Order old = (Order) oldMap.get(o.Id);

        if (o.Status == 'Activated' && old.Status != 'Activated') {
            events.add(new OrderSync__e(
                OrderId__c = o.Id,
                Action__c  = 'Create'
            ));
        }
    }

    if (!events.isEmpty()) {
        List<Database.SaveResult> results = EventBus.publish(events);
        for (Database.SaveResult sr : results) {
            if (!sr.isSuccess()) {
                System.debug(LoggingLevel.ERROR,
                    'Event publish failed: ' + sr.getErrors());
            }
        }
    }
}
```

### Event Trigger (Subscriber)

```apex
trigger OrderSyncTrigger on OrderSync__e (after insert) {
    List<Id> orderIds = new List<Id>();
    for (OrderSync__e evt : Trigger.new) {
        orderIds.add(evt.OrderId__c);
    }

    System.enqueueJob(new OrderSyncQueueable(new Set<Id>(orderIds)));
}
```

## Monitoring Async Jobs

```apex
public class AsyncJobMonitor {

    public static List<AsyncApexJob> getRecentBatchJobs(Integer hours) {
        Datetime since = Datetime.now().addHours(-hours);
        return [
            SELECT Id, ApexClass.Name, Status, JobType,
                   NumberOfErrors, JobItemsProcessed, TotalJobItems,
                   CreatedDate, CompletedDate, ExtendedStatus
            FROM AsyncApexJob
            WHERE JobType = 'BatchApex'
              AND CreatedDate >= :since
            ORDER BY CreatedDate DESC
        ];
    }

    public static List<AsyncApexJob> getFailedJobs(Integer hours) {
        Datetime since = Datetime.now().addHours(-hours);
        return [
            SELECT Id, ApexClass.Name, Status, ExtendedStatus,
                   NumberOfErrors, CreatedDate
            FROM AsyncApexJob
            WHERE Status = 'Failed'
              AND CreatedDate >= :since
            ORDER BY CreatedDate DESC
        ];
    }

    public static void abortJob(Id jobId) {
        System.abortJob(jobId);
    }
}
```

## Error Handling and Retry

### Retry Pattern for Queueable

```apex
public class RetryableOrderSync implements Queueable, Database.AllowsCallouts {
    private Set<Id> orderIds;
    private Integer retryCount;
    private static final Integer MAX_RETRIES = 3;

    public RetryableOrderSync(Set<Id> orderIds, Integer retryCount) {
        this.orderIds = orderIds;
        this.retryCount = retryCount;
    }

    public void execute(QueueableContext ctx) {
        Set<Id> failedIds = new Set<Id>();

        for (Id orderId : orderIds) {
            try {
                syncOrder(orderId);
            } catch (Exception e) {
                failedIds.add(orderId);
                logError(orderId, e, retryCount);
            }
        }

        if (!failedIds.isEmpty() && retryCount < MAX_RETRIES) {
            System.enqueueJob(
                new RetryableOrderSync(failedIds, retryCount + 1)
            );
        } else if (!failedIds.isEmpty()) {
            alertOnMaxRetryExceeded(failedIds);
        }
    }

    private void syncOrder(Id orderId) {
        // HTTP callout to ERP
    }

    private void logError(Id orderId, Exception e, Integer attempt) {
        Integration_Log__c log = new Integration_Log__c(
            RecordId__c      = orderId,
            Direction__c     = 'Outbound',
            Status__c        = 'Error',
            ErrorMessage__c  = e.getMessage().abbreviate(255),
            RetryAttempt__c  = attempt,
            Timestamp__c     = Datetime.now()
        );
        insert log;
    }

    private void alertOnMaxRetryExceeded(Set<Id> failedIds) {
        // send email or publish alert event
    }
}
```

## Governor Limits in Async Contexts

| Limit | Synchronous | Async (Batch/Queueable/Future) |
|---|---|---|
| SOQL queries | 100 | 200 |
| Heap size | 6 MB | 12 MB |
| CPU time | 10,000 ms | 60,000 ms |
| DML rows | 10,000 | 10,000 (same) |
| DML statements | 150 | 150 (same) |
| Callouts per transaction | 100 | 100 (same) |
| Total callout time | 120 s | 120 s (same) |
| Batch execute scope | — | 2,000 max (default 200) |
| Queueable chain depth | — | 5 (or unlimited with feature license) |

## Best Practices Summary

| Practice | Rationale |
|---|---|
| Set explicit batch scope size | Avoid lock contention and timeout on large chunks |
| Use `Database.Stateful` sparingly | Serialization overhead; keep state minimal |
| Prefer Queueable over @future | Supports state, chaining, complex types |
| Monitor with AsyncApexJob queries | Detect failures early |
| Implement retry with exponential backoff | Transient failures are common with external systems |
| Use Platform Events for decoupling | Publisher and subscriber run in separate transactions |
| Avoid DML on parent records in batch | Lock contention when multiple chunks update same parent |
| Test with `Test.startTest()` / `Test.stopTest()` | Forces async jobs to execute synchronously in tests |
| Check `System.isBatch()` in triggers | Prevent re-entrant async calls from batch context |
| Log integration results | Create `Integration_Log__c` for audit and troubleshooting |
