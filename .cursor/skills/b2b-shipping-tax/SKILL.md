---
name: b2b-shipping-tax
description: >
  Configure shipping and tax calculations for Salesforce B2B Commerce including
  carrier integrations, custom shipping calculators, tax engine integrations
  with Avalara and Vertex, and tax-exempt buyer handling. Use when setting up
  shipping methods, integrating tax engines, or building custom calculation logic.
---

# B2B Commerce Shipping & Tax Skill

## Checkout Pipeline Position

Shipping and tax are steps 3 and 4 in the B2B Commerce checkout pipeline:

```
┌──────────┐    ┌───────────┐    ┌──────────┐    ┌─────┐    ┌─────────┐    ┌───────┐
│ Pricing  │───▸│ Inventory │───▸│ Shipping │───▸│ Tax │───▸│ Payment │───▸│ Order │
└──────────┘    └───────────┘    └──────────┘    └─────┘    └─────────┘    └───────┘
                                  ▲                ▲
                                  │                │
                            CartShipping      CartTax
                            Charges           Calculations
```

Both steps are implemented as Apex classes registered via `StoreIntegratedService`
and invoked during checkout.

## Extension Point Interfaces

| Step | Interface | Service Type | Registration |
|---|---|---|---|
| Shipping | `sfdc_checkout.CartShippingCharges` | `Shipment` | `StoreIntegratedService` |
| Tax | `sfdc_checkout.CartTaxCalculations` | `Tax` | `StoreIntegratedService` |

Both interfaces require a single method:

```apex
global sfdc_checkout.IntegrationStatus startCartProcessAsync(
    sfdc_checkout.IntegrationInfo jobInfo,
    Id cartId
)
```

## Core Objects

### Shipping Objects

```
CartDeliveryGroup (one per shipping address)
 ├── DeliverToName, DeliverToStreet, DeliverToCity,
 │   DeliverToState, DeliverToPostalCode, DeliverToCountry
 └── CartDeliveryGroupMethod (shipping option for this group)
      ├── Name          → "Standard Ground", "Express 2-Day"
      ├── ShippingFee   → Decimal amount
      ├── Carrier       → "UPS", "FedEx", "DHL"
      ├── ClassOfService → "Ground", "Next Day Air"
      └── ExternalProvider → external reference Id
```

### Tax Objects

```
CartTax (one per taxable CartItem per jurisdiction)
 ├── CartItemId   → CartItem being taxed
 ├── Amount       → tax amount (Decimal)
 ├── TaxRate      → rate applied (e.g. 0.0825)
 ├── TaxType      → "Actual" or "Estimated"
 ├── Name         → description ("CA State Tax", "County Tax")
 └── TaxCalculationDate → date tax was calculated
```

### Relationship Map

```
WebCart
 ├── CartItem
 │    └── CartTax (1:N — one per jurisdiction)
 └── CartDeliveryGroup
      └── CartDeliveryGroupMethod (1:N — options buyer can select)
```

## Quick Setup Paths

### Basic: Flat-Rate Shipping + No Tax Engine

1. Create an Apex class implementing `sfdc_checkout.CartShippingCharges`
2. Hard-code flat-rate `CartDeliveryGroupMethod` records (e.g. $9.99 Standard, $24.99 Express)
3. Register via `StoreIntegratedService` with type `Shipment`
4. For tax, create an Apex class implementing `sfdc_checkout.CartTaxCalculations`
5. Apply a fixed tax rate per state using Custom Metadata
6. Register via `StoreIntegratedService` with type `Tax`

### Advanced: Carrier Integration + Tax Engine

1. Set up **Named Credentials** for carrier APIs (FedEx, UPS, DHL)
2. Implement `sfdc_checkout.CartShippingCharges` with HTTP callouts for real-time rates
3. Set up **Named Credentials** for tax engine (Avalara or Vertex)
4. Implement `sfdc_checkout.CartTaxCalculations` with tax engine REST API callout
5. Handle tax-exempt buyers via `Tax_Exempt__c` flag on Account
6. Register both via `StoreIntegratedService`

## Registering Extensions

Link your Apex class to a WebStore:

```
RegisteredExternalService
 ├── ExternalServiceProviderId → Apex class Id
 ├── ExternalServiceProviderType → "Extension"
 └── DeveloperName → unique name

StoreIntegratedService
 ├── StoreId → WebStore.Id
 ├── Integration → RegisteredExternalService.Id
 └── ServiceProviderType → "Shipment" | "Tax"
```

### Metadata XML Registration

```xml
<!-- RegisteredExternalService -->
<RegisteredExternalService>
    <DeveloperName>CustomShippingCalculator</DeveloperName>
    <MasterLabel>Custom Shipping Calculator</MasterLabel>
    <ExternalServiceProviderId>CustomShippingCalculator</ExternalServiceProviderId>
    <ExternalServiceProviderType>Extension</ExternalServiceProviderType>
</RegisteredExternalService>
```

```xml
<!-- StoreIntegratedService -->
<StoreIntegratedService>
    <Integration>CustomShippingCalculator</Integration>
    <ServiceProviderType>Shipment</ServiceProviderType>
    <StoreId>{WebStoreId}</StoreId>
</StoreIntegratedService>
```

## Common SOQL Patterns

### Query shipping groups and methods for a cart

```apex
List<CartDeliveryGroup> groups = [
    SELECT Id, DeliverToStreet, DeliverToCity, DeliverToState,
           DeliverToPostalCode, DeliverToCountry,
           (SELECT Id, Name, ShippingFee, Carrier, ClassOfService
            FROM CartDeliveryGroupMethods)
    FROM CartDeliveryGroup
    WHERE CartId = :cartId
    WITH SECURITY_ENFORCED
];
```

### Query tax records for cart items

```apex
List<CartTax> taxes = [
    SELECT Id, CartItemId, Amount, TaxRate, TaxType, Name
    FROM CartTax
    WHERE CartItemId IN :cartItemIds
    WITH SECURITY_ENFORCED
];
```

### Get cart items with product weight for shipping

```apex
List<CartItem> items = [
    SELECT Id, Quantity, TotalPrice, Product2Id,
           Product2.Weight__c, Product2.ShippingClass__c,
           CartDeliveryGroupId
    FROM CartItem
    WHERE CartId = :cartId AND Type = 'Product'
    WITH SECURITY_ENFORCED
];
```

## Reference Files

| Topic | File |
|---|---|
| Shipping calculators, carrier integrations, rate shopping | [shipping-providers.md](./shipping-providers.md) |
| Tax engine integrations, Avalara, Vertex, exemptions | [tax-engines.md](./tax-engines.md) |

## Quick Decision Guide

```
Need flat-rate or weight-based shipping?
 → See shipping-providers.md § Flat-Rate / Weight-Based

Need real-time carrier rates (FedEx, UPS, DHL)?
 → See shipping-providers.md § Carrier Integration

Need to integrate Avalara AvaTax?
 → See tax-engines.md § Avalara Integration

Need to integrate Vertex O Series?
 → See tax-engines.md § Vertex Integration

Need to handle tax-exempt buyers?
 → See tax-engines.md § Tax-Exempt Buyers

Need to display shipping options in checkout LWC?
 → See shipping-providers.md § Shipping Method LWC Display
```

## Common Pitfalls

1. **Missing CartDeliveryGroupMethod** – The checkout will fail at the shipping
   step if no `CartDeliveryGroupMethod` records are inserted. Always insert at
   least one method per `CartDeliveryGroup`.

2. **Tax calculated on shipping fees** – Some jurisdictions tax shipping charges.
   Ensure your tax calculator queries `CartDeliveryGroupMethod.ShippingFee` and
   includes it in the taxable amount when required.

3. **Delete old records before recalculation** – Checkout may re-invoke shipping
   or tax steps. Always delete existing `CartDeliveryGroupMethod` and `CartTax`
   records for the cart before inserting new ones to avoid duplicates.

4. **Named Credential callout limits** – Carrier/tax API callouts count against
   governor limits. Batch cart items into a single API request where possible.

5. **Currency mismatch** – `CartDeliveryGroupMethod.ShippingFee` and `CartTax.Amount`
   must use the same currency as the `WebCart.CurrencyIsoCode`.

6. **CRUD/FLS enforcement** – Use `WITH SECURITY_ENFORCED` on all SOQL and
   `Security.stripInaccessible` on DML operations per security standards.

## Platform Limitations & Workarounds

### Hard Limits

| Limit | Value | Workaround |
|---|---|---|
| Extension timeout | 120s per transaction (shipping or tax extension) | Cache carrier/tax rates locally via Platform Cache; keep callouts under 10s |
| Max delivery groups per cart | No hard limit, but performance degrades beyond ~20 | Consolidate shipments where possible; paginate delivery group display in checkout LWC |
| Carrier API callout limits | 10 callouts per synchronous transaction | Batch cart items into a single rate-shop request; use composite carrier APIs |

### Feature Limitations

| Missing Feature | Impact | Workaround |
|---|---|---|
| No native multi-address shipping UI | Buyers cannot split shipments to different addresses in standard checkout | Build custom checkout LWC that assigns CartItems to different CartDeliveryGroups |
| No native carrier tracking integration | No real-time tracking status in storefront | Build custom `Shipment__c` or use `FulfillmentOrder` with tracking fields + carrier webhooks |
| No native free shipping rules | Cannot declaratively define free-shipping thresholds | Implement threshold logic in `CartShippingCharges` calculator; use Custom Metadata for rules |
| No native tax exemption certificate management | Cannot store/validate tax-exempt certificates | Build custom `TaxExemptCertificate__c` object; validate in tax extension before calculating |
| Cannot mix flat-rate and calculated shipping per delivery group | All methods in a group must use the same calculation type | Create separate CartDeliveryGroups per calculation method; or normalize all to calculated |
| No native shipping rules engine | Cannot declaratively configure weight/zone/value-based rules | Build rules in Custom Metadata Type (`ShippingRule__mdt`) and evaluate in calculator Apex |

### Cross-Reference

- **Known issues & extended workarounds:** See `b2b-limitations-bestpractices` skill (`.cursor/skills/b2b-limitations-bestpractices/SKILL.md`)
- **Multi-store shipping & enterprise tax patterns:** See `b2b-complex-scenarios` skill (`.cursor/skills/b2b-complex-scenarios/SKILL.md`)

## API Version

All metadata and Apex in this skill targets **API version 59.0+** (Winter '24
and later). Use `sourceApiVersion: "62.0"` in `sfdx-project.json` for new projects.
