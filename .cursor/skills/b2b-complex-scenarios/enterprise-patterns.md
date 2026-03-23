# Enterprise-Scale B2B Commerce Patterns

## When Enterprise Patterns Apply

Use these patterns when the B2B Commerce implementation meets ANY of these
thresholds. Below these thresholds, standard patterns from other agent skills
are sufficient.

| Dimension | Enterprise Threshold |
|---|---|
| Product catalog size | > 100,000 active SKUs |
| Buyer accounts | > 10,000 active accounts |
| Monthly orders | > 50,000 orders/month |
| Cart items per order | > 100 line items average |
| Concurrent checkout sessions | > 500 simultaneous |
| Integration endpoints | > 5 external systems |
| Global regions | > 3 regions with data residency needs |
| Price book complexity | > 50 price books with overlapping entitlements |

## Large Data Volume (LDV) Strategies

### B2B Commerce Objects at Scale

| Object | LDV Threshold | Strategy |
|---|---|---|
| `Product2` | > 500K records | Skinny tables, selective SOQL, archive inactive |
| `PricebookEntry` | > 2M records | Index on `Product2Id + Pricebook2Id`, batch updates |
| `Order` | > 5M records | Archive closed orders > 12 months, Big Object for history |
| `OrderItem` | > 20M records | Big Object archival, async reporting queries |
| `WebCart` | > 1M records | Purge `Closed` / `PendingDelete` carts on schedule |
| `CartItem` | > 5M records | Cascade purge with WebCart cleanup |
| `ProductCategoryProduct` | > 1M records | Index on `ProductCategoryId`, limit category depth |

### Skinny Tables

Request skinny tables from Salesforce Support for frequently queried objects.
Skinny tables contain a subset of fields and bypass the standard table join,
dramatically improving SOQL performance.

**Candidates for skinny tables**:
- `Product2` — fields: `Id, Name, StockKeepingUnit, IsActive, Family, ProductCode`
- `PricebookEntry` — fields: `Id, Product2Id, Pricebook2Id, UnitPrice, IsActive, CurrencyIsoCode`
- `Order` — fields: `Id, AccountId, Status, TotalAmount, EffectiveDate, OrderNumber`

### Custom Indexes

Request custom indexes for fields used in SOQL WHERE clauses that are not
already indexed:

| Object | Field | Query Pattern |
|---|---|---|
| `Product2` | `StockKeepingUnit` | Lookup by SKU |
| `Product2` | `ExternalId` / `ExternalProductId__c` | Integration upsert |
| `Order` | `AccountId + Status` | Buyer order history |
| `Order` | `WebStoreId__c + CreatedDate` | Store-specific reporting |
| `PricebookEntry` | `Product2Id + Pricebook2Id` | Price resolution |
| `CartItem` | `WebCartId` | Cart loading |

### Selective SOQL Queries

At LDV scale, non-selective queries cause full table scans. Every query must be
selective:

```apex
// SELECTIVE: Uses indexed field in WHERE, returns < 10% of records
List<Product2> products = [
    SELECT Id, Name, StockKeepingUnit
    FROM Product2
    WHERE StockKeepingUnit IN :skuSet
      AND IsActive = true
    WITH SECURITY_ENFORCED
    LIMIT 200
];

// NON-SELECTIVE: Boolean field alone is not selective at LDV scale
// List<Product2> products = [
//     SELECT Id FROM Product2 WHERE IsActive = true
// ];
```

### Data Archival Strategy

```
Active Data (Salesforce)     Archive (Big Objects / External)
├── Orders < 12 months       ├── Orders > 12 months → OrderArchive__b
├── Carts: Active + Checkout  ├── Carts: Closed → Purge
├── Products: IsActive=true   ├── Products: IsActive=false → archive
└── Full PricebookEntries     └── Expired prices → Bulk delete
```

**Big Object for Order History**:

```apex
OrderArchive__b archive = new OrderArchive__b();
archive.OrderNumber__c = order.OrderNumber;
archive.AccountId__c = order.AccountId;
archive.TotalAmount__c = order.TotalAmount;
archive.OrderDate__c = order.EffectiveDate;
archive.OriginalOrderId__c = order.Id;
Database.insertImmediate(archive);
```

## Async Architecture for High-Throughput Order Processing

### Platform Events Pipeline

For > 50K orders/month, synchronous post-order processing hits governor limits.
Use a Platform Event pipeline:

```
Cart-to-Order
     │
     ▼
Order Created (Status = Activated)
     │
     ▼
OrderCreated__e (Platform Event published by trigger)
     │
     ├──→ Subscriber 1: ERP Order Sync (Queueable Apex)
     ├──→ Subscriber 2: Inventory Reservation (Queueable Apex)
     ├──→ Subscriber 3: Email Confirmation (Flow)
     └──→ Subscriber 4: Analytics Update (Flow)
```

### Platform Event Definition

```xml
<?xml version="1.0" encoding="UTF-8"?>
<CustomObject xmlns="http://soap.sforce.com/2006/04/metadata">
    <label>Order Created Event</label>
    <pluralLabel>Order Created Events</pluralLabel>
    <publishBehavior>PublishAfterCommit</publishBehavior>
    <fields>
        <fullName>OrderId__c</fullName>
        <type>Text</type>
        <length>18</length>
    </fields>
    <fields>
        <fullName>WebStoreId__c</fullName>
        <type>Text</type>
        <length>18</length>
    </fields>
    <fields>
        <fullName>AccountId__c</fullName>
        <type>Text</type>
        <length>18</length>
    </fields>
    <fields>
        <fullName>TotalAmount__c</fullName>
        <type>Number</type>
        <precision>18</precision>
        <scale>2</scale>
    </fields>
</CustomObject>
```

### Publishing from Order Trigger

```apex
public class OrderEventPublisher {
    public static void publishOrderCreated(List<Order> newOrders, Map<Id, Order> oldMap) {
        List<OrderCreated__e> events = new List<OrderCreated__e>();
        for (Order ord : newOrders) {
            if (ord.Status == 'Activated' &&
                (oldMap == null || oldMap.get(ord.Id)?.Status != 'Activated')) {
                events.add(new OrderCreated__e(
                    OrderId__c = ord.Id,
                    WebStoreId__c = ord.WebStoreId__c,
                    AccountId__c = ord.AccountId,
                    TotalAmount__c = ord.TotalAmount
                ));
            }
        }
        if (!events.isEmpty()) {
            List<Database.SaveResult> results = EventBus.publish(events);
            for (Database.SaveResult sr : results) {
                if (!sr.isSuccess()) {
                    Logger.error('Failed to publish OrderCreated event: ' + sr.getErrors());
                }
            }
        }
    }
}
```

## Event-Driven Architecture

### Real-Time Inventory Across Systems

```
ERP/WMS                    Salesforce                  Storefront
   │                          │                           │
   │── inventory update ──→ REST API ──→ Inventory__c     │
   │                          │                           │
   │                    InventoryChanged__e ──→ LWC empApi │
   │                          │               subscriber  │
   │                          │                    │      │
   │                          │              UI updates    │
   │                          │              stock badge   │
```

### Change Data Capture for Price Sync

Use CDC on `PricebookEntry` to detect price changes and propagate them:

```apex
// CDC trigger on PricebookEntryChangeEvent
trigger PricebookEntryCDC on PricebookEntryChangeEvent (after insert) {
    List<PricebookEntryChangeEvent> changes = Trigger.new;
    List<PriceChanged__e> events = new List<PriceChanged__e>();
    for (PricebookEntryChangeEvent change : changes) {
        EventBus.ChangeEventHeader header = change.ChangeEventHeader;
        if (header.getChangeType() == 'UPDATE') {
            for (String recordId : header.getRecordIds()) {
                events.add(new PriceChanged__e(
                    PricebookEntryId__c = recordId
                ));
            }
        }
    }
    if (!events.isEmpty()) {
        EventBus.publish(events);
    }
}
```

## CQRS Pattern for B2B Commerce

Separate read and write models when query patterns differ significantly
from transaction patterns.

### Write Side (Commands)

Standard Salesforce DML for cart operations, order creation, pricing updates.
Enforce all validation, CRUD/FLS, and business rules here.

### Read Side (Queries)

Optimized read models for high-frequency storefront queries:

| Read Model | Implementation | Data Source |
|---|---|---|
| Product catalog search | Commerce Search Index | Automatic from Product2 |
| Price lookup | Platform Cache (Org partition) | Populated by batch job from PricebookEntry |
| Inventory check | Platform Cache + custom object | Updated by ERP sync |
| Order history | Custom summary object or Big Object | Populated by async job |
| Buyer entitlements | Platform Cache | Populated on login |

### Cache-Based Read Model

```apex
public class PriceCacheService {
    private static final String PARTITION = 'local.B2BPrices';
    private static final Integer TTL_SECONDS = 3600;

    public static Decimal getPrice(Id productId, Id pricebookId) {
        String key = productId + '_' + pricebookId;
        Decimal cachedPrice = (Decimal) Cache.Org.get(PARTITION + '.' + key);
        if (cachedPrice != null) {
            return cachedPrice;
        }

        List<PricebookEntry> entries = [
            SELECT UnitPrice
            FROM PricebookEntry
            WHERE Product2Id = :productId
              AND Pricebook2Id = :pricebookId
              AND IsActive = true
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];

        if (!entries.isEmpty()) {
            Cache.Org.put(PARTITION + '.' + key, entries[0].UnitPrice, TTL_SECONDS);
            return entries[0].UnitPrice;
        }
        return null;
    }

    public static void warmCache(Set<Id> productIds, Id pricebookId) {
        List<PricebookEntry> entries = [
            SELECT Product2Id, UnitPrice
            FROM PricebookEntry
            WHERE Product2Id IN :productIds
              AND Pricebook2Id = :pricebookId
              AND IsActive = true
            WITH SECURITY_ENFORCED
        ];
        for (PricebookEntry entry : entries) {
            String key = entry.Product2Id + '_' + pricebookId;
            Cache.Org.put(PARTITION + '.' + key, entry.UnitPrice, TTL_SECONDS);
        }
    }
}
```

## Saga Pattern for Distributed Transactions

B2B Commerce orders often span multiple systems. The saga pattern manages
distributed transactions with compensating actions on failure.

### Order Fulfillment Saga

```
Step 1: Create Order in Salesforce
  ├── Success → Step 2
  └── Failure → End (no compensation needed)

Step 2: Reserve Inventory in ERP
  ├── Success → Step 3
  └── Failure → Compensate: Cancel Order in Salesforce

Step 3: Create Shipment in WMS
  ├── Success → Step 4
  └── Failure → Compensate: Release Inventory, Cancel Order

Step 4: Capture Payment
  ├── Success → Complete
  └── Failure → Compensate: Cancel Shipment, Release Inventory, Cancel Order
```

### Saga Orchestrator

```apex
public class OrderFulfillmentSaga implements Queueable, Database.AllowsCallouts {
    private Id orderId;
    private String currentStep;
    private Map<String, Object> sagaState;

    public OrderFulfillmentSaga(Id orderId) {
        this.orderId = orderId;
        this.currentStep = 'RESERVE_INVENTORY';
        this.sagaState = new Map<String, Object>();
    }

    public void execute(QueueableContext ctx) {
        try {
            switch on currentStep {
                when 'RESERVE_INVENTORY' {
                    String reservationId = InventoryService.reserve(orderId);
                    sagaState.put('reservationId', reservationId);
                    currentStep = 'CREATE_SHIPMENT';
                    if (!Test.isRunningTest()) {
                        System.enqueueJob(this);
                    }
                }
                when 'CREATE_SHIPMENT' {
                    String shipmentId = ShipmentService.create(orderId);
                    sagaState.put('shipmentId', shipmentId);
                    currentStep = 'CAPTURE_PAYMENT';
                    if (!Test.isRunningTest()) {
                        System.enqueueJob(this);
                    }
                }
                when 'CAPTURE_PAYMENT' {
                    PaymentService.capture(orderId);
                    OrderService.updateStatus(orderId, 'Fulfilled');
                }
            }
        } catch (Exception e) {
            compensate(e);
        }
    }

    private void compensate(Exception originalError) {
        try {
            if (sagaState.containsKey('shipmentId')) {
                ShipmentService.cancel((String) sagaState.get('shipmentId'));
            }
            if (sagaState.containsKey('reservationId')) {
                InventoryService.release((String) sagaState.get('reservationId'));
            }
            OrderService.updateStatus(orderId, 'Failed');
            OrderService.logSagaFailure(orderId, currentStep, originalError.getMessage());
        } catch (Exception compensationError) {
            Logger.error('Saga compensation failed for Order ' + orderId +
                ': ' + compensationError.getMessage());
        }
    }
}
```

## External Compute for Intensive Operations

When Salesforce governor limits are insufficient for compute-intensive tasks,
offload to external services.

### Heroku / AWS Lambda Use Cases

| Use Case | Why External | Implementation |
|---|---|---|
| PDF invoice generation | CPU/heap limits | Heroku app with REST API |
| Complex pricing calculations | SOQL/CPU limits | AWS Lambda + API Gateway |
| Image processing (resize, watermark) | Heap/callout limits | AWS Lambda + S3 |
| ML-based product recommendations | No native ML runtime | Heroku + Einstein or external ML |
| Bulk CSV order import | 10K+ lines, async | Heroku worker with Bulk API |

### Integration Pattern

```
Salesforce → Named Credential → External Compute → Callback to Salesforce
                                                          │
                                    Platform Event or REST API callback
```

## Global Deployment Patterns

### Multi-Region with Data Residency

```
Region: North America          Region: Europe (GDPR)
Org: Production NA             Org: Production EU
├── WebStore: NA Store         ├── WebStore: EU Store
├── Data: NA buyers, orders    ├── Data: EU buyers, orders
└── Integration: NA ERP        └── Integration: EU ERP
         │                              │
         └──── Middleware (MuleSoft) ────┘
              Syncs: Products, Prices (non-PII)
              Does NOT sync: Buyer PII, Orders
```

### Latency Optimization

| Technique | Impact | Implementation |
|---|---|---|
| CDN for static assets | Reduce page load by 40-60% | Salesforce CDN (automatic for Experience Sites) |
| Platform Cache for prices | Eliminate SOQL for repeat lookups | Org-level cache, 1h TTL |
| Commerce Search (prebuilt) | Sub-200ms product search | Native; optimize indexed fields |
| Async checkout extensions | Prevent UI blocking | Keep callouts < 5s; show spinner |
| Edge-cached product images | Faster image rendering | Static Resources or CDN-served media |

## Complex Pricing Scenarios

### Contract + Volume + Promotion + Multi-Currency

When all four pricing dimensions apply simultaneously:

```
Resolution Order:
1. Base Price        → Standard PricebookEntry (fallback)
2. Contract Price    → BuyerGroupPricebook (account-specific PB)
3. Volume Discount   → Custom CartPricing extension (tiered logic)
4. Promotion         → Promotion engine (applied after volume)
5. Currency          → CurrencyIsoCode on PricebookEntry

Final Price = min(Contract, Volume-Adjusted) - Promotion Discount
              in buyer's CurrencyIsoCode
```

### Custom Pricing Extension for Complex Resolution

```apex
global class EnterprisePricingCalculator implements sfdc_checkout.CartPricing {
    global sfdc_checkout.IntegrationStatus startCartProcessAsync(
        sfdc_checkout.IntegrationInfo jobInfo, Id cartId
    ) {
        sfdc_checkout.IntegrationStatus status = new sfdc_checkout.IntegrationStatus();
        try {
            WebCart cart = [
                SELECT Id, AccountId, CurrencyIsoCode,
                    (SELECT Id, Product2Id, Quantity, ListPrice, SalesPrice
                     FROM CartItems WHERE Type = 'Product')
                FROM WebCart
                WHERE Id = :cartId
                WITH SECURITY_ENFORCED
            ];

            Map<Id, Decimal> contractPrices = getContractPrices(cart);
            Map<Id, List<TierRule__c>> volumeTiers = getVolumeTiers(cart);

            List<CartItem> updatedItems = new List<CartItem>();
            for (CartItem item : cart.CartItems) {
                Decimal price = resolvePrice(
                    item, contractPrices, volumeTiers, cart.CurrencyIsoCode
                );
                item.SalesPrice = price;
                item.TotalPrice = price * item.Quantity;
                updatedItems.add(item);
            }

            SObjectAccessDecision decision = Security.stripInaccessible(
                AccessType.UPDATABLE, updatedItems
            );
            update decision.getRecords();

            status.status = sfdc_checkout.IntegrationStatus.Status.SUCCESS;
        } catch (Exception e) {
            status.status = sfdc_checkout.IntegrationStatus.Status.FAILED;
        }
        return status;
    }

    private Decimal resolvePrice(
        CartItem item, Map<Id, Decimal> contractPrices,
        Map<Id, List<TierRule__c>> tiers, String currencyCode
    ) {
        Decimal contractPrice = contractPrices.containsKey(item.Product2Id)
            ? contractPrices.get(item.Product2Id)
            : item.ListPrice;

        Decimal volumePrice = applyVolumeTier(
            contractPrice, item.Quantity, tiers.get(item.Product2Id)
        );

        return Math.min(contractPrice, volumePrice);
    }

    private Decimal applyVolumeTier(Decimal basePrice, Decimal qty, List<TierRule__c> tiers) {
        if (tiers == null || tiers.isEmpty()) return basePrice;
        Decimal discount = 0;
        for (TierRule__c tier : tiers) {
            if (qty >= tier.Min_Quantity__c) {
                discount = tier.Discount_Percent__c;
            }
        }
        return basePrice * (1 - discount / 100);
    }

    private Map<Id, Decimal> getContractPrices(WebCart cart) {
        // Implementation: query BuyerGroupPricebook → PricebookEntry
        return new Map<Id, Decimal>();
    }

    private Map<Id, List<TierRule__c>> getVolumeTiers(WebCart cart) {
        // Implementation: query TierRule__c records
        return new Map<Id, List<TierRule__c>>();
    }
}
```

## Complex Approval Chains

### Multi-Level Approval Pattern

```
Order Submitted
     │
     ▼
Budget Check (automatic)
├── Under $5K → Auto-approve → Fulfillment
├── $5K-$50K → Manager Approval
│   ├── Approved → Fulfillment
│   └── Rejected → Notify Buyer
└── Over $50K → Manager Approval → Director Approval → Compliance Review
    ├── All Approved → Fulfillment
    └── Any Rejected → Notify Buyer with reason
```

### Approval Process Configuration

Use Salesforce Approval Processes with entry criteria based on `Order.TotalAmount`:

```xml
<ApprovalProcess>
    <label>B2B Order Approval</label>
    <object>Order</object>
    <entryCriteria>
        <formula>TotalAmount >= 5000</formula>
    </entryCriteria>
    <approvalStep>
        <label>Manager Approval</label>
        <assignTo>relatedUserField: Account.Owner</assignTo>
        <entryCriteria>
            <formula>TotalAmount >= 5000</formula>
        </entryCriteria>
    </approvalStep>
    <approvalStep>
        <label>Director Approval</label>
        <assignTo>role: Director_of_Sales</assignTo>
        <entryCriteria>
            <formula>TotalAmount >= 50000</formula>
        </entryCriteria>
    </approvalStep>
</ApprovalProcess>
```

## Complex Checkout Flows

### Split Payment Checkout

Buyer pays with multiple methods (e.g., $10K on credit card + $40K on PO):

```
Checkout Step: Payment
├── Payment Method 1: Credit Card
│   └── Authorize $10,000
├── Payment Method 2: Purchase Order
│   └── Record PO# and PO Amount $40,000
└── Total authorized must equal cart total
```

### Partial Shipment / Backorder

```
Order with 5 line items:
├── Items 1-3: In stock → Ship immediately
├── Item 4: Low stock → Reserve, ship in 3 days
└── Item 5: Out of stock → Backorder, ship when available

Implementation:
├── Create 3 OrderDeliveryGroups
├── Assign OrderItems to respective groups
└── Track fulfillment status per group
```

## Complex User Hierarchies

### Parent-Child Account Structure

```
Parent Account: "Global Corp"
├── Child Account: "Global Corp - NA"
│   ├── BuyerGroupMember → "NA Buyers"
│   └── Users: 50 buyers, 5 admins
├── Child Account: "Global Corp - EU"
│   ├── BuyerGroupMember → "EU Buyers"
│   └── Users: 30 buyers, 3 admins
└── Child Account: "Global Corp - APAC"
    ├── BuyerGroupMember → "APAC Buyers"
    └── Users: 20 buyers, 2 admins

Pricing: Parent contract price, child-level overrides
Orders: Visible to parent admin, restricted to child buyers
Budget: Parent sets budget, children draw from it
```

### Delegated Administration

Allow parent account admins to manage child account users without
Salesforce admin intervention:

```apex
public class DelegatedBuyerAdmin {
    @AuraEnabled
    public static void addBuyerToGroup(Id contactId, Id buyerGroupId) {
        Contact contact = [
            SELECT Id, AccountId, Account.ParentId
            FROM Contact
            WHERE Id = :contactId
            WITH SECURITY_ENFORCED
        ];

        // Verify the running user has admin authority over this account
        if (!hasAdminAuthority(UserInfo.getUserId(), contact.AccountId)) {
            throw new AuraHandledException('Insufficient authority');
        }

        BuyerGroupMember bgm = new BuyerGroupMember(
            BuyerId = contact.AccountId,
            BuyerGroupId = buyerGroupId
        );
        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.CREATABLE, new List<BuyerGroupMember>{ bgm }
        );
        insert decision.getRecords();
    }

    private static Boolean hasAdminAuthority(Id userId, Id accountId) {
        List<AccountContactRelation> acrs = [
            SELECT Id FROM AccountContactRelation
            WHERE ContactId IN (
                SELECT ContactId FROM User WHERE Id = :userId
            )
            AND AccountId = :accountId
            AND Roles INCLUDES ('Admin')
            WITH SECURITY_ENFORCED
        ];
        return !acrs.isEmpty();
    }
}
```

## High-Availability Patterns

### Circuit Breaker for External Callouts

```apex
public class CircuitBreaker {
    private static final String CACHE_PARTITION = 'local.CircuitBreaker';
    private static final Integer FAILURE_THRESHOLD = 5;
    private static final Integer RESET_TIMEOUT_MS = 60000;

    public static Boolean isOpen(String serviceName) {
        Map<String, Object> state = (Map<String, Object>)
            Cache.Org.get(CACHE_PARTITION + '.' + serviceName);
        if (state == null) return false;

        Integer failures = (Integer) state.get('failures');
        Long lastFailure = (Long) state.get('lastFailure');

        if (failures >= FAILURE_THRESHOLD) {
            if (System.currentTimeMillis() - lastFailure > RESET_TIMEOUT_MS) {
                reset(serviceName);
                return false;
            }
            return true;
        }
        return false;
    }

    public static void recordFailure(String serviceName) {
        Map<String, Object> state = (Map<String, Object>)
            Cache.Org.get(CACHE_PARTITION + '.' + serviceName);
        if (state == null) {
            state = new Map<String, Object>{
                'failures' => 0, 'lastFailure' => 0
            };
        }
        state.put('failures', ((Integer) state.get('failures')) + 1);
        state.put('lastFailure', System.currentTimeMillis());
        Cache.Org.put(CACHE_PARTITION + '.' + serviceName, state, 300);
    }

    public static void reset(String serviceName) {
        Cache.Org.remove(CACHE_PARTITION + '.' + serviceName);
    }
}
```

### Graceful Degradation

| External Service | Degraded Behavior |
|---|---|
| ERP pricing API | Fall back to Pricebook prices |
| Inventory service | Show "Check availability" instead of stock count |
| Tax engine (Avalara) | Use estimated tax rate from Custom Metadata |
| Shipping carrier API | Show flat-rate shipping option |
| Payment gateway | Queue order for manual payment processing |

## Common Pitfalls at Enterprise Scale

1. **Non-selective SOQL at LDV** — Every WHERE clause must use indexed fields.
   Non-selective queries cause full table scans and timeouts.

2. **Synchronous callouts in order processing** — Use Platform Events and
   Queueable Apex for post-order integrations. Synchronous callouts risk
   timeout and block the buyer.

3. **No cache strategy** — Without Platform Cache, every page load hits SOQL.
   At 500+ concurrent users, this exhausts API and query limits.

4. **Monolithic checkout extensions** — Each extension should be lean and focused.
   Offload complex logic to Queueable or external compute.

5. **No data archival** — Without archiving, Order and OrderItem tables grow
   indefinitely, degrading query performance org-wide.

6. **Hard-coded thresholds** — Store pricing tiers, approval thresholds, and
   integration configs in Custom Metadata, not in Apex constants.

7. **Missing circuit breakers** — External service outages cascade into Salesforce
   checkout failures. Always implement circuit breakers with fallback behavior.
