---
name: b2b-integration-architect
description: >
  Design and implement integrations for Salesforce B2B Commerce with ERP systems,
  middleware platforms, external APIs, and event-driven architectures. Use when
  planning integrations with SAP, Oracle, NetSuite, MuleSoft, or building custom
  APIs and platform event architectures.
---

# B2B Commerce Integration Architect Skill

## Integration Pattern Decision Tree

Use this decision tree to choose the right integration pattern before writing any code.

```
What is the integration scenario?
├── Product / Price / Inventory sync (master data)
│   ├── Volume > 10,000 records per sync?
│   │   ├── YES → Batch integration (Bulk API 2.0 or middleware ETL)
│   │   │         Schedule: nightly or every N hours
│   │   └── NO  → Near-real-time sync via Platform Events or middleware
│   ├── Source of truth is ERP?
│   │   ├── YES → ERP pushes to Salesforce (inbound)
│   │   │         Pattern: Middleware listener → REST API / Bulk API
│   │   └── NO  → Salesforce pushes to ERP (outbound)
│   │             Pattern: CDC / Platform Event → Middleware → ERP
│   └── Need real-time price from ERP at cart time?
│       └── YES → Synchronous callout from CartPricing extension
│                 Pattern: Named Credential → Apex HTTP → ERP pricing API
│
├── Order sync (transactional)
│   ├── Order must be confirmed synchronously?
│   │   ├── YES → Synchronous callout at checkout
│   │   │         Pattern: CartToOrder extension → REST callout → ERP
│   │   │         Risk: Timeout at 120s governor limit
│   │   └── NO  → Asynchronous order push (recommended)
│   │             Pattern: Platform Event on Order create →
│   │                      Apex trigger / Flow → Middleware → ERP
│   └── Need order status updates from ERP?
│       └── YES → ERP pushes status via REST API or middleware callback
│                 Pattern: @RestResource endpoint in Salesforce
│
├── Invoice / Payment sync
│   └── Always asynchronous batch
│       Pattern: Scheduled middleware job → Salesforce REST/Bulk API
│
└── Real-time UI updates (stock alerts, price changes)
    └── Platform Events + LWC empApi subscription
        Pattern: Backend publishes event → LWC subscribes via empApi
```

## Synchronous vs Asynchronous Decision Matrix

| Factor | Synchronous | Asynchronous |
|---|---|---|
| User needs immediate response | Yes | No |
| External system latency < 5s | Required | Not critical |
| Failure can block user flow | Acceptable with fallback | Must not block user |
| Volume per transaction | Low (1–50 records) | Any volume |
| Governor limit friendly | Must complete in 120s | Queueable/Batch = 60s/200s |
| Retry on failure | Caller must retry | Built-in retry via event bus |
| Typical use cases | Price lookup, stock check | Order push, data sync |

## Canonical Data Model — B2B Commerce Objects

Map all integrations through this canonical model to normalize field names
across systems. Each integration must define a field mapping from the canonical
model to the target system's schema.

### Product Canonical Model

| Canonical Field | Salesforce Field | Direction | Notes |
|---|---|---|---|
| `productId` | `Product2.Id` | — | Salesforce internal ID |
| `externalId` | `Product2.ExternalId` / `StockKeepingUnit` | Bi-directional | ERP material/item number |
| `name` | `Product2.Name` | Inbound | Product display name |
| `description` | `Product2.Description` | Inbound | Long description |
| `sku` | `Product2.StockKeepingUnit` | Inbound | Unique SKU |
| `productCode` | `Product2.ProductCode` | Inbound | Alternate code |
| `isActive` | `Product2.IsActive` | Inbound | Availability flag |
| `unitOfMeasure` | `Product2.QuantityUnitOfMeasure` | Inbound | UOM |
| `family` | `Product2.Family` | Inbound | Product family |
| `weight` | Custom field | Inbound | Shipping weight |
| `categoryPath` | `ProductCategoryProduct` junction | Inbound | Category hierarchy |

### Price Canonical Model

| Canonical Field | Salesforce Field | Direction | Notes |
|---|---|---|---|
| `sku` | `PricebookEntry.Product2.StockKeepingUnit` | Lookup | Match key |
| `listPrice` | `PricebookEntry.UnitPrice` | Inbound | Catalog price |
| `currency` | `PricebookEntry.CurrencyIsoCode` | Inbound | ISO 4217 code |
| `pricebook` | `PricebookEntry.Pricebook2Id` | Inbound | Target price book |
| `effectiveDate` | Custom field or separate object | Inbound | Price valid-from |
| `expirationDate` | Custom field or separate object | Inbound | Price valid-to |

### Inventory Canonical Model

| Canonical Field | Salesforce Field | Direction | Notes |
|---|---|---|---|
| `sku` | `Product2.StockKeepingUnit` | Lookup | Match key |
| `locationId` | Custom field or `LocationGroup` | Inbound | Warehouse/DC |
| `availableQuantity` | Custom field or OCI | Inbound | ATP quantity |
| `reservedQuantity` | Custom field or OCI | Inbound | Allocated stock |
| `lastSyncTimestamp` | Custom field | Inbound | Watermark for delta sync |

### Order Canonical Model

| Canonical Field | Salesforce Field | Direction | Notes |
|---|---|---|---|
| `orderId` | `Order.Id` | Outbound | Salesforce order ID |
| `orderNumber` | `Order.OrderNumber` | Outbound | Human-readable number |
| `externalOrderId` | `Order.ExternalOrderId__c` | Inbound | ERP order number |
| `accountId` | `Order.AccountId` | Outbound | Buyer account |
| `status` | `Order.Status` | Bi-directional | Lifecycle status |
| `orderDate` | `Order.EffectiveDate` | Outbound | Order placement date |
| `currency` | `Order.CurrencyIsoCode` | Outbound | Order currency |
| `totalAmount` | `Order.TotalAmount` | Outbound | Grand total |
| `lineItems` | `OrderItem` children | Outbound | Line item array |
| `shippingAddress` | `OrderDeliveryGroup` fields | Outbound | Ship-to address |

### Order Line Item Canonical Model

| Canonical Field | Salesforce Field | Direction | Notes |
|---|---|---|---|
| `lineNumber` | `OrderItem.OrderItemNumber` | Outbound | Line sequence |
| `sku` | `OrderItem.Product2.StockKeepingUnit` | Outbound | Product SKU |
| `quantity` | `OrderItem.Quantity` | Outbound | Ordered quantity |
| `unitPrice` | `OrderItem.UnitPrice` | Outbound | Agreed price |
| `totalPrice` | `OrderItem.TotalPrice` | Outbound | Line total |

## Integration Checklist by Scenario

### Product Sync (ERP → Salesforce)

- [ ] Define external ID field on Product2 (`StockKeepingUnit` or custom)
- [ ] Build canonical-to-Salesforce field mapping
- [ ] Choose transport: Bulk API 2.0 (batch) or REST API (real-time)
- [ ] Configure middleware job or Apex scheduled class
- [ ] Handle upsert on external ID to prevent duplicates
- [ ] Map product categories via `ProductCategoryProduct`
- [ ] Sync product media via `ElectronicMediaGroup` / `ProductMedia`
- [ ] Add to `CommerceEntitlementProduct` for storefront visibility
- [ ] Set up error logging and dead-letter queue
- [ ] Test with delta sync (only changed records)

### Price Sync (ERP → Salesforce)

- [ ] Create dedicated custom Pricebook2 per buyer group or contract
- [ ] Map ERP price lists to Salesforce price books
- [ ] Upsert `PricebookEntry` records using composite key (Product2Id + Pricebook2Id)
- [ ] Handle multi-currency entries
- [ ] Validate `WebStorePricebook` and `BuyerGroupPricebook` junctions exist
- [ ] Schedule sync frequency (nightly recommended)
- [ ] Handle effective/expiration dates if applicable
- [ ] Log sync results for reconciliation

### Inventory Sync (ERP/WMS → Salesforce)

- [ ] Choose inventory model: custom fields on Product2, custom object, or Omnichannel Inventory (OCI)
- [ ] Define sync frequency (every 15 min for near-real-time, or batch)
- [ ] Map warehouse/location to Salesforce location model
- [ ] Implement delta sync using last-modified timestamp
- [ ] Build inventory check in `CartInventoryValidation` extension
- [ ] Handle out-of-stock scenarios in cart/checkout
- [ ] Set up alerts for low-stock thresholds

### Order Sync (Salesforce → ERP)

- [ ] Define trigger point: Order status = `Activated` or custom status
- [ ] Choose pattern: Platform Event (recommended) or synchronous callout
- [ ] Build Order + OrderItem serialization to canonical model
- [ ] Send to middleware or direct to ERP API
- [ ] Handle ERP confirmation number writeback to `Order.ExternalOrderId__c`
- [ ] Implement retry logic for failed pushes
- [ ] Build reconciliation report for order sync status
- [ ] Handle partial failures (some lines accepted, some rejected)

## Reference Files

| Topic | File |
|---|---|
| ERP integration patterns (SAP, Oracle, NetSuite, Dynamics) | [erp-integration.md](./erp-integration.md) |
| Middleware patterns (MuleSoft, Boomi, Workato, direct) | [middleware-patterns.md](./middleware-patterns.md) |
| API development (REST, SOAP, Connect API, Bulk API) | [api-development.md](./api-development.md) |
| Platform Events and Change Data Capture | [platform-events-cdc.md](./platform-events-cdc.md) |

## Quick Decision Guide

```
Need to connect to SAP, Oracle, NetSuite, or Dynamics?
 → See erp-integration.md

Need to set up MuleSoft, Boomi, or direct HTTP callouts?
 → See middleware-patterns.md

Need to build or consume REST/SOAP APIs in Salesforce?
 → See api-development.md

Need event-driven architecture or real-time data streaming?
 → See platform-events-cdc.md

Need to choose sync vs async for a new integration?
 → Use the decision tree above

Need a field mapping template for a new system?
 → Start from the canonical data model above, map to target system
```

## Common Pitfalls

1. **Synchronous callouts in triggers** — Apex triggers cannot make HTTP callouts
   directly. Use `@future(callout=true)` or Queueable with `Database.AllowsCallouts`.

2. **Governor limits on batch sync** — A single Apex transaction supports 100 SOQL
   queries, 150 DML statements, and 10 callouts. Use Batch Apex or Bulk API for
   large volumes.

3. **Missing Named Credentials** — Never hardcode endpoints or credentials. Always
   use Named Credentials for authentication and endpoint management.

4. **No retry on async failures** — Platform Events have a retry policy, but custom
   callouts do not. Implement exponential backoff and dead-letter logging.

5. **External ID not indexed** — For upsert operations, ensure the external ID field
   is marked as `External ID` (indexed) on the object. Otherwise upsert performance
   degrades at scale.

6. **Ignoring time zones in scheduling** — Batch sync jobs must account for time zone
   differences between Salesforce org and ERP system. Use UTC internally.

7. **Not handling partial success** — Bulk API and composite API can return mixed
   success/failure results per record. Always parse individual record results.

8. **CRUD/FLS not enforced** — All integration Apex must use `WITH SECURITY_ENFORCED`
   on SOQL and `Security.stripInaccessible` on DML per security standards.

## Platform Limitations & Workarounds

### Hard Limits

| Limit | Value | Workaround |
|---|---|---|
| Max callouts per transaction (sync) | 10 per synchronous transaction | Batch operations; use composite API; move to Queueable/Batch for bulk |
| Max callouts per transaction (batch) | 100 per `execute()` scope | Keep batch scope small; chain Queueable jobs for sequential callouts |
| Max callout timeout | 120s per callout | Design external APIs for fast response (<10s); implement async pattern for slow endpoints |
| Max HTTP request/response size (sync) | 6 MB | Paginate large payloads; compress data; use Bulk API for large transfers |
| Max HTTP request/response size (async) | 12 MB | Split large payloads across multiple requests |
| Max Platform Events per transaction | 150 published events | Aggregate events; batch publish with `EventBus.publish(list)` |
| CDC entity limit | Varies by edition (typically 5–25 entities) | Prioritize high-value entities; use Platform Events for others |
| Max composite API subrequests | 25 per composite request, 5000 per batch | Chain composite requests; use Bulk API for >25 records |

### Feature Limitations

| Missing Feature | Impact | Workaround |
|---|---|---|
| No native dead-letter queue | Failed async messages can be lost | Build custom `IntegrationError__c` object to capture failed payloads for retry |
| No native circuit breaker | Repeated calls to failing endpoints waste callouts and CPU | Implement circuit breaker in Apex using Platform Cache (track failure count + cooldown) |
| No native idempotency enforcement | Retries can create duplicate records in target system | Implement idempotency with external ID checks and `GatewayRefNumber`-style deduplication |
| Triggers cannot make callouts directly | Cannot send data to external systems from trigger context | Use `@future(callout=true)` or Queueable with `Database.AllowsCallouts` |
| Platform Events have at-least-once delivery | Duplicate event delivery can cause duplicate processing | Implement duplicate detection using event `ReplayId` or custom correlation ID |
| CDC has no replay beyond 3 days | Cannot recover missed change events after 72 hours | Implement custom replay store in Big Object or external system for audit trail |

### Cross-Reference

- **Known issues & extended workarounds:** See `b2b-limitations-bestpractices` skill (`.cursor/skills/b2b-limitations-bestpractices/SKILL.md`)
- **Enterprise integration patterns & multi-org architecture:** See `b2b-complex-scenarios` skill (`.cursor/skills/b2b-complex-scenarios/SKILL.md`)

## Usage Notes

- Always confirm the integration direction (inbound/outbound) and pattern (sync/async)
  using the decision tree before writing any code.
- Follow the security standards in `.cursor/rules/security-standards.mdc` for all Apex code.
- Follow the naming conventions in `.cursor/rules/salesforce-b2b-general.mdc`.
- When generating Apex code, use API version 62.0 unless the org explicitly requires older.
- For multi-org architectures, each org requires its own Named Credentials and Connected App setup.
