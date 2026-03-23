---
name: b2b-analytics
description: Build analytics and reporting for Salesforce B2B Commerce including reports, dashboards, CRM Analytics, Einstein AI features, and commerce KPI tracking. Use when creating B2B Commerce reports, building dashboards, setting up Einstein recommendations, or analyzing commerce data.
---

# B2B Commerce Analytics Skill

## Analytics Overview

Salesforce B2B Commerce generates data across the entire buyer journey. An effective analytics strategy combines native Reports & Dashboards, CRM Analytics (Tableau CRM), and Einstein AI features to surface actionable insights for commerce stakeholders.

```
Data Sources
├── WebStore ─── Page views, sessions, search queries
├── WebCart / CartItem ─── Cart creation, abandonment, line-item detail
├── Order / OrderItem ─── Revenue, AOV, order frequency
├── Product2 / ProductCategoryProduct ─── Catalog performance
├── BuyerGroup / BuyerAccount ─── Buyer segmentation
├── Promotion / Coupon ─── Campaign effectiveness
└── Search (Commerce Search) ─── Query popularity, zero-result searches
```

## Key Commerce KPIs

| KPI | Formula / Source | Target Audience |
|---|---|---|
| Gross Merchandise Value (GMV) | `SUM(Order.TotalAmount)` over period | Executive |
| Average Order Value (AOV) | `GMV / COUNT(Orders)` | Executive, Operations |
| Order Volume | `COUNT(Order)` by day/week/month | Operations |
| Conversion Rate | `Orders / Unique Sessions × 100` | Marketing, Executive |
| Cart Abandonment Rate | `(Carts Created − Orders Placed) / Carts Created × 100` | Marketing, UX |
| Repeat Purchase Rate | `Buyers with >1 Order / Total Buyers × 100` | Sales, Marketing |
| Items per Order | `COUNT(OrderItem) / COUNT(Order)` | Operations |
| Revenue per Buyer | `GMV / COUNT(DISTINCT Buyer Accounts)` | Sales |
| Product Attach Rate | Products purchased together ÷ Total Orders | Merchandising |
| Search-to-Purchase Rate | Searches leading to an order ÷ Total Searches | Merchandising |
| Fulfillment Cycle Time | `AVG(Order.FulfilledDate − Order.ActivatedDate)` | Operations |
| Return Rate | `Returned OrderItems / Total OrderItems × 100` | Operations, Finance |

## Data Model for Analytics

### Core Objects and Relationships

```
Order (revenue facts)
 ├── OrderItem (line-item detail)
 │    ├── Product2 (product dimension)
 │    ├── PricebookEntry (price dimension)
 │    └── OrderDeliveryGroup (shipping dimension)
 ├── Account (buyer dimension)
 │    └── BuyerGroup (segment dimension)
 └── WebStore (channel dimension)

WebCart (funnel facts)
 ├── CartItem (cart line-item detail)
 │    └── Product2
 ├── Account (buyer)
 └── WebStore

CommerceSearchQuery (search facts)  -- custom object or platform event
 ├── Query term
 ├── Result count
 └── WebStore
```

### Useful Standard Fields for Reporting

| Object | Key Fields |
|---|---|
| `Order` | `TotalAmount`, `Status`, `OrderedDate`, `AccountId`, `SalesStoreId` |
| `OrderItem` | `Quantity`, `UnitPrice`, `TotalPrice`, `Product2Id`, `Type` |
| `WebCart` | `Status`, `GrandTotalAmount`, `AccountId`, `WebStoreId`, `CreatedDate` |
| `CartItem` | `Quantity`, `ListPrice`, `SalesPrice`, `TotalPrice`, `Product2Id` |
| `Product2` | `Name`, `StockKeepingUnit`, `ProductCode`, `Family`, `IsActive` |

## Dashboard Strategy

Design dashboards for three primary stakeholder groups:

### Executive Dashboard

Focus: Revenue trends, growth, high-level health metrics.

- GMV over time (line chart)
- AOV trend (line chart)
- Order volume by month (bar chart)
- Top 10 buyer accounts by revenue (horizontal bar)
- Conversion rate trend (line chart)
- Year-over-year comparison (metric components)

### Operations Dashboard

Focus: Order processing, fulfillment, inventory signals.

- Orders by status (donut chart)
- Fulfillment cycle time distribution (histogram)
- Orders requiring action / stuck in status (table)
- Items per order distribution (bar chart)
- Return rate trend (line chart)
- Shipping method breakdown (donut chart)

### Sales / Account Manager Dashboard

Focus: Buyer engagement, account health, upsell opportunities.

- Revenue by buyer group (bar chart)
- Top buyers by order frequency (table)
- Buyers with declining order volume (table, filtered)
- Repeat vs. new buyer ratio (donut chart)
- Product recommendations by account (Einstein component)
- Cart abandonment by account (table)

## SOQL Patterns for KPI Calculation

### Monthly GMV and Order Count

```sql
SELECT CALENDAR_MONTH(OrderedDate) monthNum,
       SUM(TotalAmount) gmv,
       COUNT(Id) orderCount
FROM Order
WHERE Status = 'Activated'
  AND OrderedDate = THIS_YEAR
WITH SECURITY_ENFORCED
GROUP BY CALENDAR_MONTH(OrderedDate)
ORDER BY CALENDAR_MONTH(OrderedDate)
```

### Cart Abandonment Rate (Apex)

```apex
Integer totalCarts = [
    SELECT COUNT()
    FROM WebCart
    WHERE CreatedDate = LAST_N_DAYS:30
      AND WebStoreId = :storeId
    WITH SECURITY_ENFORCED
];

Integer convertedCarts = [
    SELECT COUNT()
    FROM WebCart
    WHERE CreatedDate = LAST_N_DAYS:30
      AND WebStoreId = :storeId
      AND Status = 'Closed'
    WITH SECURITY_ENFORCED
];

Decimal abandonmentRate = totalCarts > 0
    ? ((totalCarts - convertedCarts) / (Decimal) totalCarts) * 100
    : 0;
```

### Top Products by Revenue

```sql
SELECT Product2.Name productName,
       Product2.StockKeepingUnit sku,
       SUM(TotalPrice) totalRevenue,
       SUM(Quantity) totalUnits
FROM OrderItem
WHERE Order.Status = 'Activated'
  AND Order.OrderedDate = THIS_YEAR
WITH SECURITY_ENFORCED
GROUP BY Product2.Name, Product2.StockKeepingUnit
ORDER BY SUM(TotalPrice) DESC
LIMIT 20
```

### Buyer Order Frequency

```apex
List<AggregateResult> buyerFrequency = [
    SELECT AccountId, Account.Name accName,
           COUNT(Id) orderCount,
           SUM(TotalAmount) totalSpend,
           MAX(OrderedDate) lastOrderDate
    FROM Order
    WHERE Status = 'Activated'
      AND OrderedDate = LAST_N_DAYS:365
    WITH SECURITY_ENFORCED
    GROUP BY AccountId, Account.Name
    ORDER BY COUNT(Id) DESC
    LIMIT 50
];
```

## Analytics Implementation Approach

### Phase 1 — Foundation (Week 1-2)

1. Identify 5-8 core KPIs aligned to business goals
2. Create custom report types for B2B object relationships
3. Build standard reports for orders, products, and buyers
4. Assemble an executive dashboard with key metrics

### Phase 2 — Advanced Reporting (Week 3-4)

1. Build operations and sales dashboards
2. Configure scheduled report delivery to stakeholders
3. Implement cart abandonment tracking
4. Create search analytics (if Commerce Search data is captured)

### Phase 3 — AI & Predictive (Week 5-8)

1. Enable Einstein Product Recommendations
2. Deploy CRM Analytics (Tableau CRM) app for B2B Commerce
3. Configure prediction builder for churn / next-best-product
4. Set up A/B testing for recommendation strategies

## Troubleshooting

| Symptom | Likely Cause |
|---|---|
| Dashboard shows no order data | Report filter excludes Draft orders; check Status filter |
| Cart abandonment rate seems too high | Include only carts with at least one CartItem; exclude empty carts |
| Revenue numbers don't match ERP | Ensure only `Activated` orders are counted; check currency conversion |
| Einstein recommendations not appearing | Insufficient order history (<200 orders); check feature license |
| CRM Analytics dataset empty | Dataflow not scheduled or sync user lacks object permissions |
| Report type missing B2B objects | Custom report type not created; Order-OrderItem is standard but WebCart requires custom |

## Reference Files

| Topic | File |
|---|---|
| Reports, dashboards, custom report types, scheduled delivery | [reports-dashboards.md](./reports-dashboards.md) |
| Einstein recommendations, CRM Analytics, predictive features | [einstein-features.md](./einstein-features.md) |

## Platform Limitations & Workarounds

### Hard Limits
| Limit | Value | Workaround |
|-------|-------|------------|
| Max report rows returned in UI | 2,000 rows | Use Analytics API for up to 2,000 rows per call; use Bulk report export or CRM Analytics for larger datasets |
| Max dashboard components | 20 per dashboard | Split into multiple dashboards by stakeholder group (Executive, Operations, Sales) |
| Max custom report types per org | 2,000 | Consolidate overlapping report types; archive unused ones; use joined reports where possible |
| CRM Analytics (Tableau CRM) | Requires additional license | Budget for CRM Analytics license; use standard Reports & Dashboards for basic needs |

### Feature Limitations
| Missing Feature | Impact | Workaround |
|----------------|--------|------------|
| No native cart abandonment report | Cannot track abandoned carts out-of-box | Build custom report type on WebCart where `Status != 'Closed'` and `CartItem COUNT > 0`; add CreatedDate filter |
| No native commerce conversion funnel | Cannot visualize browse → cart → checkout → order funnel | Build custom tracking with Flow or Apex that logs funnel events to a custom `CommerceFunnelEvent__c` object |
| No native search analytics dashboard | No visibility into what buyers search for or zero-result queries | Log search events to a custom `SearchAnalytics__c` object via Commerce Search extension; build reports on that object |
| Einstein Recommendations | Requires Commerce license add-on; needs 200+ orders for training | Budget for Einstein license; seed with historical order data; use rule-based recommendations as a fallback |
| No native buyer lifetime value calculation | Cannot see cumulative buyer value without custom logic | Build a scheduled batch that rolls up `Order.TotalAmount` per Account into a custom `Lifetime_Value__c` field |
| No native real-time analytics | Standard reports and dashboards refresh on demand, not in real time | Use Streaming API or Platform Events to publish live metrics; build a custom LWC dashboard component that subscribes to events |

### Cross-Reference
- For complete limits, see `b2b-limitations-bestpractices` skill → `platform-limits.md`
- For known issues, see `b2b-limitations-bestpractices` skill → `known-issues-workarounds.md`

## API Version

All metadata and Apex in this skill targets **API version 59.0+** (Winter '24 and later). Use `sourceApiVersion: "62.0"` in `sfdx-project.json` for new projects.
