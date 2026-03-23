---
name: b2b-apex-development
description: >
  Develop Apex code for Salesforce B2B Commerce following enterprise patterns
  including service layer, selector pattern, trigger framework, batch processing,
  and B2B Commerce extension interfaces. Use when writing Apex classes, triggers,
  services, or implementing B2B Commerce extension points.
---

# B2B Commerce Apex Development Skill

## Layered Architecture

All B2B Commerce Apex code follows a four-layer architecture. Each layer has a single responsibility and depends only on the layer below it.

```
┌─────────────────────────────────────────────────────────┐
│                    Controller Layer                      │
│  LWC @AuraEnabled  │  @RestResource  │  Invocable/Flow  │
│  Thin — delegates to services, never contains logic     │
└──────────────────────────┬──────────────────────────────┘
                           │ calls
┌──────────────────────────▼──────────────────────────────┐
│                     Service Layer                        │
│  CartService  │  OrderService  │  PricingService  │ …   │
│  Orchestrates business logic, enforces transactions      │
│  Accepts collections (List/Set/Map), returns results     │
│  Owns Unit of Work for DML                               │
└──────────────────────────┬──────────────────────────────┘
                           │ queries via
┌──────────────────────────▼──────────────────────────────┐
│                    Selector Layer                         │
│  CartSelector  │  OrderSelector  │  ProductSelector  │ … │
│  All SOQL lives here — WITH SECURITY_ENFORCED            │
│  Returns SObject lists or typed wrapper collections       │
└──────────────────────────┬──────────────────────────────┘
                           │ operates on
┌──────────────────────────▼──────────────────────────────┐
│                     Domain Layer                         │
│  Carts (Domain)  │  Orders (Domain)  │  CartItems  │ …  │
│  SObject collection wrappers — validation, defaulting    │
│  Trigger handlers delegate to domain methods             │
└─────────────────────────────────────────────────────────┘
```

### Layer Responsibilities

| Layer | Responsibility | Never Does |
|---|---|---|
| Controller | Deserialize input, call service, serialize output | SOQL, DML, business logic |
| Service | Orchestrate operations, enforce transactions, return results | Direct SOQL (delegates to Selector) |
| Selector | Execute SOQL/SOSL, enforce FLS via `WITH SECURITY_ENFORCED` | DML, business logic |
| Domain | Validate SObject collections, apply defaults, derive fields | SOQL, DML (returns modified collections) |

### Quick Rules

1. **Controllers are thin** — one-liner delegation to a service method
2. **Services accept collections** — `processOrders(List<Order>)` not `processOrder(Order)`
3. **Selectors enforce security** — every query uses `WITH SECURITY_ENFORCED`
4. **Domain classes are stateless** — operate on whatever collection is passed in
5. **DML happens once** — use Unit of Work to batch all DML at the end of the service method

## B2B Commerce Extension Points

The B2B Commerce platform exposes Apex interfaces for each checkout step. Register implementations via **Store Administration → Extensions** or `StoreIntegratedService` metadata.

### Commerce Extension Framework (API 59.0+)

| Extension Point | Base Class / Interface | Purpose |
|---|---|---|
| Pricing | `commerce.PricingCartCalculator` | Custom price calculation during cart repricing |
| Shipping | `commerce.ShippingCartCalculator` | Custom shipping rate calculation |
| Tax | `commerce.TaxCartCalculator` | Custom tax calculation |
| Inventory | `commerce.InventoryCartCalculator` | Inventory availability check |
| Checkout | `commerce.CheckoutValdationCartCalculator` | Cart validation before checkout |
| Cart to Order | `commerce.CartToOrderAction` | Custom cart-to-order conversion |

### Legacy Checkout Interfaces (sfdc_checkout)

| Interface | Purpose |
|---|---|
| `sfdc_checkout.CartCalculatePricing` | Cart pricing in Aura-based checkout |
| `sfdc_checkout.CartCalculateShipping` | Shipping rate calculation |
| `sfdc_checkout.CartCalculateTax` | Tax calculation |
| `sfdc_checkout.CartInventoryValidation` | Inventory check |
| `sfdc_checkout.CartCheckoutValidation` | Pre-checkout validation |

### Extension Registration

```apex
RegisteredExternalService res = new RegisteredExternalService(
    DeveloperName               = 'CustomPricing',
    MasterLabel                 = 'Custom Pricing Calculator',
    ExternalServiceProviderId   = apexClassId,
    ExternalServiceProviderType = 'PRICING'
);
insert res;

StoreIntegratedService sis = new StoreIntegratedService(
    ServiceProviderType = 'Pricing',
    StoreId             = webStoreId,
    Integration         = res.Id
);
insert sis;
```

## ConnectApi Commerce Namespaces

| Namespace | Operations |
|---|---|
| `ConnectApi.CommerceCart` | Add/remove/update cart items, get cart summary |
| `ConnectApi.CommerceSearch` | Product search and filtering |
| `ConnectApi.CommerceStorePricing` | Get product prices |
| `ConnectApi.CommerceCatalog` | Browse categories and products |
| `ConnectApi.CommerceCheckout` | Start/advance checkout |

## Async Pattern Decision Tree

```
What is the operation?
├── Bulk data processing (>200 records)?
│   └── Batch Apex (Database.Batchable)
│       Scope: 200 records/execute, up to 50M records total
│
├── Sequential multi-step processing?
│   └── Queueable Apex (System.Queueable)
│       Chain: enqueue next Queueable from execute()
│
├── Fire-and-forget callout from trigger?
│   └── @future(callout=true)
│       Limit: 50 future calls per transaction
│
├── Scheduled recurring job?
│   └── Schedulable Apex (System.Schedulable)
│       Often launches a Batch job from execute()
│
└── Event-driven reaction?
    └── Platform Event trigger
        Pattern: publish event → trigger → Queueable
```

### Governor Limits by Context

| Limit | Synchronous | @future | Queueable | Batch (execute) |
|---|---|---|---|---|
| SOQL queries | 100 | 200 | 200 | 200 |
| DML statements | 150 | 150 | 150 | 150 |
| DML rows | 10,000 | 10,000 | 10,000 | 10,000 |
| CPU time | 10,000 ms | 60,000 ms | 60,000 ms | 60,000 ms |
| Heap size | 6 MB | 12 MB | 12 MB | 12 MB |
| Callouts | 100 | 100 | 100 | 100 |
| Callout timeout | 120 s | 120 s | 120 s | 120 s |

## Exception Hierarchy

```apex
public virtual class B2BCommerceException extends Exception {}
public class CartException extends B2BCommerceException {}
public class PricingException extends B2BCommerceException {}
public class InventoryException extends B2BCommerceException {}
public class ShippingException extends B2BCommerceException {}
public class TaxException extends B2BCommerceException {}
public class OrderException extends B2BCommerceException {}
public class IntegrationException extends B2BCommerceException {}
```

## CRUD/FLS Enforcement Quick Reference

| Operation | Enforcement |
|---|---|
| SOQL query | `WITH SECURITY_ENFORCED` |
| Record create | `Security.stripInaccessible(AccessType.CREATABLE, records)` |
| Record update | `Security.stripInaccessible(AccessType.UPDATABLE, records)` |
| Record read (Apex) | `Security.stripInaccessible(AccessType.READABLE, records)` |
| Record delete | `Schema.sObjectType.MyObject__c.isDeletable()` |

## Reference Files

| Topic | File |
|---|---|
| Service layer, selector, domain, Unit of Work, DI | [service-layer-patterns.md](./service-layer-patterns.md) |
| Trigger handler framework, B2B trigger scenarios | [trigger-framework.md](./trigger-framework.md) |
| Batch, Queueable, Schedulable, async patterns | [batch-queueable.md](./batch-queueable.md) |

## Quick Decision Guide

```
Need to write a new service class or selector?
 → See service-layer-patterns.md

Need to add a trigger on a B2B Commerce object?
 → See trigger-framework.md

Need to process data in bulk or schedule async work?
 → See batch-queueable.md

Need to implement a checkout extension (pricing, shipping, tax)?
 → Use the extension point table above, then see service-layer-patterns.md

Need to call ConnectApi for cart or product operations?
 → Use the ConnectApi namespace table above
```

## Common Pitfalls

1. **Business logic in controllers** — Controllers should be one-line delegations to service methods. Logic in `@AuraEnabled` methods cannot be reused.

2. **SOQL in loops** — Always bulkify. Query before the loop, process in the loop, DML after the loop.

3. **Missing CRUD/FLS** — Every SOQL must use `WITH SECURITY_ENFORCED`. Every DML must use `Security.stripInaccessible`.

4. **Mixing concerns** — Services should not execute SOQL directly. Selectors should not perform DML. Triggers should not contain logic.

5. **Non-bulkified triggers** — Always process `Trigger.new` as a collection. Never assume single-record execution.

6. **Synchronous callouts in triggers** — Triggers cannot make HTTP callouts. Use `@future(callout=true)` or Queueable with `Database.AllowsCallouts`.

7. **Hardcoded IDs** — Never hardcode record IDs or org-specific values. Use Custom Metadata, Custom Settings, or SOQL lookups.

8. **Ignoring partial failures** — `Database.insert(records, false)` returns `Database.SaveResult[]`. Always check each result.

## Platform Limitations & Workarounds

### Hard Limits

| Limit | Value | Workaround |
|---|---|---|
| SOQL queries per transaction | 100 (sync) / 200 (async) | Bulkify queries; use selector pattern; query before loops |
| DML statements per transaction | 150 | Use Unit of Work to batch all DML; combine operations |
| CPU time | 10,000 ms (sync) / 60,000 ms (async) | Optimize loops; move heavy processing to async context |
| Heap size | 6 MB (sync) / 12 MB (async) | Avoid loading large collections; use `FOR` loops on SOQL; process in batches |
| Callouts per transaction | 10 (sync) / 100 (batch) | Batch callouts; use composite API; chain Queueable jobs |
| Callout timeout | 120s per callout | Design external APIs for fast response; implement async fallback |
| Apex extension classes run in system context | Security not automatically enforced | Manually enforce CRUD/FLS with `WITH SECURITY_ENFORCED` and `Security.stripInaccessible` |

### Feature Limitations

| Missing Feature | Impact | Workaround |
|---|---|---|
| No native dependency injection framework | Hard to swap implementations for testing/extensibility | Build custom `ServiceFactory` pattern or adopt fflib / AT4DX |
| No native circuit breaker pattern | Repeated calls to failing external systems waste resources | Implement circuit breaker using Platform Cache (failure count + cooldown timer) |
| ConnectApi limitations in async contexts | `ConnectApi` cannot be called from all batch/future/queueable contexts | Check API compatibility per method; use direct DML or REST API as fallback |
| Apex REST 6 MB request/response limit | Large payloads rejected | Paginate responses; compress data; use Bulk API for large transfers |
| Custom exceptions don't serialize well via AuraHandledException | Stack traces and custom fields lost when thrown to LWC | Serialize error details as JSON string in `AuraHandledException.setMessage()` |

### Cross-Reference

- **Known issues & extended workarounds:** See `b2b-limitations-bestpractices` skill (`.cursor/skills/b2b-limitations-bestpractices/SKILL.md`)
- **Enterprise Apex patterns & multi-store architecture:** See `b2b-complex-scenarios` skill (`.cursor/skills/b2b-complex-scenarios/SKILL.md`)

## Usage Notes

- Follow the security standards in `.cursor/rules/security-standards.mdc` for all Apex code.
- Follow the naming conventions in `.cursor/rules/salesforce-b2b-general.mdc`.
- Use API version 62.0 unless the org explicitly requires older.
- All code examples target API version 59.0+ (Winter '24 and later).
