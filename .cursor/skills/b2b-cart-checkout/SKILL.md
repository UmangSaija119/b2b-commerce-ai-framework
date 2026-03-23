---
name: b2b-cart-checkout
description: >
  Build and customize Salesforce B2B Commerce cart operations and checkout flows
  including add-to-cart, cart validation, multi-step checkout, and cart-to-order
  conversion. Use when implementing cart functionality, customizing checkout, or
  building cart validation logic.
---

# B2B Commerce Cart & Checkout Skill

## Cart Object Model

The B2B Commerce cart is built on four core standard objects:

```
WebCart (the cart container)
 ├── CartItem (individual line items)
 │    ├── Type: Product / Charge
 │    ├── Product2Id → Product2
 │    ├── Quantity, ListPrice, SalesPrice, TotalPrice
 │    └── CartDeliveryGroupId → CartDeliveryGroup
 ├── CartDeliveryGroup (shipping groups)
 │    ├── DeliverToName, DeliverToStreet, DeliverToCity, etc.
 │    └── CartDeliveryGroupMethod (selected shipping option)
 │         ├── ShippingFee, Name
 │         └── ExternalProvider, Carrier
 └── CartTax (tax line items per CartItem)
      ├── Amount, TaxRate, TaxType
      └── CartItemId → CartItem
```

### Key WebCart Fields

| Field | Description |
|---|---|
| `WebStoreId` | The store this cart belongs to |
| `AccountId` | Buyer account |
| `OwnerId` | Cart owner (buyer user) |
| `Status` | `Active`, `Closed`, `PendingDelete`, `Checkout`, `Processing` |
| `Type` | `Cart` (standard) or `Wishlist` |
| `TotalAmount` | Calculated grand total |
| `TotalTaxAmount` | Calculated tax total |
| `TotalChargeAmount` | Shipping/surcharge total |
| `TotalProductAmount` | Sum of product line items |
| `CurrencyIsoCode` | Multi-currency support |
| `UniqueProductCount` | Distinct SKU count |
| `TotalProductCount` | Total quantity across items |

### Cart Status Lifecycle

```
Active → Checkout → Processing → Closed
                                   └─→ PendingDelete (on failure)
```

- **Active** – buyer is shopping, cart is editable
- **Checkout** – buyer initiated checkout; cart is locked for edits
- **Processing** – cart-to-order conversion in progress
- **Closed** – order created successfully; cart is archived
- **PendingDelete** – conversion failed; cart scheduled for cleanup

## Checkout Flow Overview

The B2B checkout is a sequential pipeline of extension points. Each step is
implemented as an Apex class registered via `StoreIntegratedService`:

```
┌──────────┐    ┌───────────┐    ┌──────────┐    ┌─────┐    ┌─────────┐    ┌───────┐
│ Pricing  │───▸│ Inventory │───▸│ Shipping │───▸│ Tax │───▸│ Payment │───▸│ Order │
└──────────┘    └───────────┘    └──────────┘    └─────┘    └─────────┘    └───────┘
```

1. **Pricing** – recalculate prices from Pricebook, apply promotions/discounts
2. **Inventory** – verify stock levels for each CartItem
3. **Shipping** – calculate shipping rates, create CartDeliveryGroupMethod records
4. **Tax** – compute tax per CartItem using tax engine or external provider
5. **Payment** – authorize/capture payment via gateway integration
6. **Order** – convert WebCart → Order + OrderItems (cart-to-order)

## Extension Point Map

Each checkout step maps to a specific Apex interface:

| Step | Apex Interface | Registration |
|---|---|---|
| Pricing | `sfdc_checkout.CartPricing` | `StoreIntegratedService` (type: Price) |
| Inventory | `sfdc_checkout.CartInventoryValidation` | `StoreIntegratedService` (type: Inventory) |
| Shipping | `sfdc_checkout.CartShippingCharges` | `StoreIntegratedService` (type: Shipment) |
| Tax | `sfdc_checkout.CartTaxCalculations` | `StoreIntegratedService` (type: Tax) |
| Payment | Payment Gateway Adapter | `PaymentGatewayProvider` record |
| Cart Validation | `sfdc_checkout.CartValidation` | `StoreIntegratedService` (type: CheckoutValidation) |
| Cart-to-Order | Invocable Apex / Flow | Checkout Flow in Flow Builder |

### Implementing an Extension

All checkout extension classes follow this pattern:

```apex
global class MyShippingCalculator implements sfdc_checkout.CartShippingCharges {
    global sfdc_checkout.IntegrationStatus startCartProcessAsync(
        sfdc_checkout.IntegrationInfo jobInfo,
        Id cartId
    ) {
        sfdc_checkout.IntegrationStatus integStatus = new sfdc_checkout.IntegrationStatus();
        try {
            // 1. Query CartItems and CartDeliveryGroups
            // 2. Call external shipping provider or calculate internally
            // 3. Upsert CartDeliveryGroupMethod records
            integStatus.status = sfdc_checkout.IntegrationStatus.Status.SUCCESS;
        } catch (Exception e) {
            integStatus.status = sfdc_checkout.IntegrationStatus.Status.FAILED;
            return integrationStatusFailedWithCartValidationOutputError(
                'Shipping Calculation Error',
                e.getMessage(),
                sfdc_checkout.IntegrationStatus.Status.FAILED,
                integStatus
            );
        }
        return integStatus;
    }
}
```

### Registering Extensions

Extensions are registered via `StoreIntegratedService` metadata linking:

```
StoreIntegratedService
 ├── StoreId → WebStore.Id
 ├── Integration → RegisteredExternalService.Id
 └── ServiceProviderType (Price | Inventory | Shipment | Tax | CheckoutValidation)
```

## Reference Files

| Topic | File |
|---|---|
| Cart operations (add, update, remove, clear, merge) | [cart-operations.md](./cart-operations.md) |
| Checkout flow customization and cart-to-order | [checkout-flows.md](./checkout-flows.md) |
| Cart validation rules and patterns | [cart-validation.md](./cart-validation.md) |

## Quick Decision Guide

```
Need to modify cart contents?
 → See cart-operations.md

Need to customize a checkout step (shipping, tax, payment)?
 → See checkout-flows.md § Extension Point Implementation

Need to validate cart before/during checkout?
 → See cart-validation.md

Need to convert cart to order with custom logic?
 → See checkout-flows.md § Cart-to-Order Conversion

Need to build a custom cart or checkout UI?
 → See cart-operations.md § LWC Patterns
   and checkout-flows.md § Custom Checkout LWC
```

## Platform Limitations & Workarounds

### Hard Limits

| Limit | Value | Workaround |
|-------|-------|------------|
| Max cart items | 500 per cart | Split into multiple carts; implement CSV upload with batch processing |
| Max Connect API calls per transaction | 10 | Use Apex DML for bulk cart updates; batch Connect API calls |
| Checkout extension timeout | 120s (runs synchronously despite async name) | Keep external callouts under 10s; cache shipping/tax rates |
| Cart-to-order runs in single transaction | Governor limits apply | Minimize DML; defer post-order processing to Platform Events |
| Max carts per buyer | No hard limit but performance degrades >50 | Implement cart cleanup scheduled job; expire carts after 30 days |

### Feature Limitations

| Missing Feature | Impact | Workaround |
|----------------|--------|------------|
| No native quick order / CSV upload | B2B buyers expect bulk ordering | Custom LWC with CSV parser (PapaParse) + batch addItemToCart |
| No native saved cart / wishlist UI | WebCart.Type='Wishlist' exists but no UI | Custom LWC component for saved carts management |
| No native cart merge UI | Guest-to-auth cart merge has no standard component | Custom Apex service to merge carts on login event |
| No native multi-address shipping UI | CartDeliveryGroup supports it, no UI | Custom checkout LWC for address-per-item assignment |
| No native cart-to-quote conversion | Buyers cannot request quotes from cart | Custom Apex: map CartItem → QuoteLineItem |
| No native reorder from order history | Very common B2B requirement, not built-in | Custom LWC + Apex to clone OrderItems to new WebCart |
| `startCartProcessAsync` runs synchronously | Misleading method name causes timeout assumptions | Design all extensions for synchronous execution; budget time carefully |
| No partial checkout | Cannot check out subset of cart items | Let buyer remove items before checkout; or split carts by fulfillment |
| No native minimum order value enforcement | Cannot enforce "$500 minimum order" declaratively | Custom cart validation Apex checking TotalAmount threshold |
| Checkout cannot be resumed after browser close | Session state is lost | Store checkout progress in custom object; rebuild on return |

### Cross-Reference

- For complete cart/checkout limits, see `b2b-limitations-bestpractices` skill → `platform-limits.md`
- For checkout troubleshooting, see `b2b-complex-scenarios` skill → `troubleshooting-playbook.md`

---

## Common Pitfalls

1. **Forgetting CRUD/FLS** – All Apex extensions run in system context; enforce
   `WITH SECURITY_ENFORCED` on every SOQL query and use `Security.stripInaccessible`.
2. **Cart locking during checkout** – Once Status = `Checkout`, the cart is immutable.
   Attempting edits throws `CartIsReadOnlyException`.
3. **Currency mismatch** – CartItem currency must match the WebCart currency.
   Multi-currency orgs must align Pricebook currency with the store's default.
4. **Governor limits in loops** – Checkout extensions process all cart items in a
   single invocation. Bulkify all SOQL/DML operations.
5. **Missing CartDeliveryGroup** – Every CartItem must belong to a
   CartDeliveryGroup. Items without a delivery group fail at shipping calculation.
