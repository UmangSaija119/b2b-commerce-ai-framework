---
name: b2b-pricing
description: Configure Salesforce B2B Commerce pricing including price books, tiered pricing, volume discounts, contract pricing, promotions, and coupons. Use when setting up pricing strategies, creating price books, implementing custom pricing calculators, or configuring promotions.
---

# B2B Commerce Pricing Skill

## Pricing Model Overview

Salesforce B2B Commerce pricing revolves around these core objects:

```
Pricebook2 (Standard & Custom)
 └── PricebookEntry (per Product2 + CurrencyIsoCode)
      ├── UnitPrice
      ├── UseStandardPrice (Boolean)
      └── IsActive

WebStorePricebook (junction: WebStore ↔ Pricebook2)
BuyerGroupPricebook (junction: BuyerGroup ↔ Pricebook2)

Promotion → PromotionTarget / PromotionQualifier
Coupon → CouponCode (redeemed on cart)
```

### Key Relationships

| Object | Purpose |
|---|---|
| `Pricebook2` | Container for a set of prices; one Standard PB is always required |
| `PricebookEntry` | Unit price for a specific Product2 in a specific Pricebook2 |
| `WebStorePricebook` | Associates a price book with a WebStore |
| `BuyerGroupPricebook` | Associates a price book with a BuyerGroup for entitlement-based pricing |
| `CommerceEntitlementPolicy` | Controls which products and prices a buyer group can see |
| `Promotion` | Discount rules applied during cart calculation |

## Pricing Flow

The B2B Commerce pricing engine resolves prices in this order:

```
1. Standard Price Book
   └── Every product MUST have a Standard PricebookEntry (base price)

2. Custom Price Book (per buyer group / contract)
   └── Overrides standard price when assigned via BuyerGroupPricebook
   └── Multiple custom PBs can exist; priority determines winner

3. Entitlement Check
   └── CommerceEntitlementPolicy verifies buyer can access the product + price
   └── BuyerGroupMember links Account → BuyerGroup

4. Cart Price Calculation
   └── CartItem.ListPrice = resolved PricebookEntry.UnitPrice
   └── CartItem.SalesPrice = ListPrice after adjustments
   └── Promotions / coupons apply as AdjustmentAmount
   └── Custom CartCalculatePricing service can override any step

5. Checkout Price Finalization
   └── Prices locked at order creation
   └── OrderItem.UnitPrice = final calculated price
```

### Price Resolution Priority

When multiple price books are assigned to a buyer group:

1. The platform evaluates all entitled price books for the buyer
2. The **lowest price** wins by default (best-price logic)
3. Custom pricing services can override this behavior
4. If no custom PB entry exists, the standard PB entry is used as fallback

## Quick Setup Checklist

### Minimum Viable Pricing

- [ ] Ensure a **Standard Price Book** exists and is active
- [ ] Create `PricebookEntry` records in the Standard PB for every product
- [ ] Create at least one **Custom Price Book** for your buyer groups
- [ ] Create `PricebookEntry` records in the Custom PB
- [ ] Create a `WebStorePricebook` record linking the Custom PB to your WebStore
- [ ] Create a `BuyerGroup` and add buyer accounts via `BuyerGroupMember`
- [ ] Create a `BuyerGroupPricebook` linking the BuyerGroup to the Custom PB
- [ ] Create a `CommerceEntitlementPolicy` and assign products + buyer group
- [ ] Verify pricing in the storefront as a buyer user

### Advanced Pricing

- [ ] Implement tiered / volume pricing via custom pricing calculator
- [ ] Configure `Promotion` records for discounts
- [ ] Create `Coupon` codes for targeted campaigns
- [ ] Build Apex pricing extension for ERP-driven prices
- [ ] Set up multi-currency price book entries

## Reference Files

| Topic | File |
|---|---|
| Price book setup, assignment, bulk management | [price-books.md](./price-books.md) |
| Tiered pricing, volume discounts, custom calculators | [tiered-pricing.md](./tiered-pricing.md) |
| Promotions, coupons, discount rules | [promotions-coupons.md](./promotions-coupons.md) |

## Common SOQL Patterns

### Get active price book entries for a product

```sql
SELECT Id, UnitPrice, Pricebook2.Name, CurrencyIsoCode
FROM PricebookEntry
WHERE Product2Id = :productId
  AND IsActive = true
  AND Pricebook2.IsActive = true
WITH SECURITY_ENFORCED
```

### Get entitled prices for a buyer account

```sql
SELECT pb.Id, pb.Name, pbEntry.UnitPrice, pbEntry.Product2Id
FROM BuyerGroupPricebook bgpb
JOIN Pricebook2 pb ON pb.Id = bgpb.Pricebook2Id
JOIN PricebookEntry pbEntry ON pbEntry.Pricebook2Id = pb.Id
WHERE bgpb.BuyerGroupId IN (
    SELECT BuyerGroupId FROM BuyerGroupMember WHERE BuyerId = :accountId
)
```

> Note: The join syntax above is conceptual. In Apex, use separate queries or subqueries:

```apex
Set<Id> buyerGroupIds = new Map<Id, BuyerGroupMember>(
    [SELECT BuyerGroupId FROM BuyerGroupMember WHERE BuyerId = :accountId]
).keySet();

List<BuyerGroupPricebook> bgPricebooks = [
    SELECT Pricebook2Id
    FROM BuyerGroupPricebook
    WHERE BuyerGroupId IN :buyerGroupIds
    WITH SECURITY_ENFORCED
];
```

## Platform Limitations & Workarounds

### Hard Limits

| Limit | Value | Workaround |
|-------|-------|------------|
| Max price books per store | 100 | Use custom pricing calculator for >100 price tiers |
| Max promotions per store | 500 | Archive expired promotions; combine overlapping rules |
| PricebookEntry performance degradation | >1M entries per org | Partition by active/inactive; archive old price books |
| Promotion stacking | Max 1 cart-level + 1 line-item per item | Implement custom stacking logic in Apex pricing calculator |
| Best-price logic is default | Cannot natively enforce "first-match" | Custom pricing calculator to implement priority-based pricing |

### Feature Limitations

| Missing Feature | Impact | Workaround |
|----------------|--------|------------|
| No native tiered/volume pricing UI | Buyers can't see tier breaks in storefront | Custom LWC displaying pricing tiers from Custom Metadata |
| No native contract pricing management UI | Sales reps must create price books manually | Build custom admin LWC or integrate with CPQ |
| No effective date on PricebookEntry | Cannot schedule future price changes | Custom `Price_Schedule__c` object + scheduled Apex to swap prices |
| No price history tracking | Cannot audit price changes over time | Field History Tracking on PricebookEntry or custom audit log |
| Price resolution is "lowest wins" | Cannot enforce specific price book priority | Custom `CartCalculatePricing` that checks priority field on BuyerGroupPricebook |
| No native multi-UOM pricing | Single price per product per currency | Custom fields or separate products per UOM |
| Promotion conditions limited | Cannot create complex eligibility rules declaratively | Apex-based promotion evaluation in custom pricing calculator |
| Cart price cache | Prices may be stale if PB changed mid-session | Force cart recalculation on checkout initiation; add "Refresh Prices" button |

### Cross-Reference

- For complete pricing limits, see `b2b-limitations-bestpractices` skill → `platform-limits.md` § Pricing Limits
- For pricing best practices, see `b2b-limitations-bestpractices` skill → `best-practices-guide.md` § Pricing

---

## Troubleshooting

| Symptom | Likely Cause |
|---|---|
| "No price available" in storefront | Missing PricebookEntry in entitled PB, or PB not linked to WebStore |
| Buyer sees standard price instead of contract price | BuyerGroupPricebook not created, or entitlement policy missing |
| Price not updating after PB change | Cart cache — buyer must refresh cart or clear session |
| Promotion not applying | Promotion inactive, date range wrong, or segment mismatch |
| Multi-currency prices missing | PricebookEntry not created for buyer's currency |

## API Version

All metadata and Apex in this skill targets **API version 59.0+** (Winter '24 and later). Use `sourceApiVersion: "62.0"` in `sfdx-project.json` for new projects.
