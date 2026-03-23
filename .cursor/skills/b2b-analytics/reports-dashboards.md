# Reports & Dashboards for B2B Commerce

## Standard B2B Commerce Reports (Out-of-Box)

Salesforce provides several standard report types relevant to B2B Commerce:

| Report Type | Primary Object | Related Object | Use Case |
|---|---|---|---|
| Orders | Order | — | Order volume, status, revenue |
| Orders with Order Products | Order | OrderItem | Line-item detail, product-level revenue |
| Orders with Shipments | Order | Shipment | Fulfillment tracking |
| Products | Product2 | — | Catalog completeness |
| Price Books with Entries | Pricebook2 | PricebookEntry | Pricing audit |
| Accounts | Account | — | Buyer account overview |

These standard types cover basic needs but lack B2B-specific joins (WebCart, BuyerGroup, ProductCategory). Custom report types fill that gap.

## Custom Report Types for B2B Objects

Create these custom report types in **Setup > Report Types**:

### 1. WebCart with CartItems

- **Primary Object**: WebCart
- **Related Object**: CartItem (A-to-B: "Cart Items may or may not have Cart Items")
- **Fields to expose**: `WebCart.Status`, `WebCart.GrandTotalAmount`, `WebCart.AccountId`, `WebCart.CreatedDate`, `CartItem.Product2Id`, `CartItem.Quantity`, `CartItem.SalesPrice`, `CartItem.TotalPrice`
- **Use case**: Cart abandonment analysis, cart size metrics

### 2. Order with OrderItems and Product

- **Primary Object**: Order
- **Related via**: OrderItem → Product2
- **Fields to expose**: `Order.TotalAmount`, `Order.OrderedDate`, `Order.Status`, `OrderItem.Quantity`, `OrderItem.UnitPrice`, `OrderItem.TotalPrice`, `Product2.Name`, `Product2.StockKeepingUnit`, `Product2.Family`
- **Use case**: Product performance, revenue by category

### 3. Product with Categories

- **Primary Object**: Product2
- **Related Object**: ProductCategoryProduct → ProductCategory
- **Fields to expose**: `Product2.Name`, `Product2.StockKeepingUnit`, `ProductCategory.Name`, `ProductCategoryProduct.IsPrimaryCategory`
- **Use case**: Catalog structure analysis, category performance

### 4. BuyerGroup with Members and Accounts

- **Primary Object**: BuyerGroup
- **Related via**: BuyerGroupMember → Account
- **Fields to expose**: `BuyerGroup.Name`, `Account.Name`, `Account.BillingCountry`, `Account.Industry`
- **Use case**: Buyer segmentation reporting, group membership audit

### Custom Report Type Deployment (Metadata XML)

```xml
<?xml version="1.0" encoding="UTF-8"?>
<ReportType xmlns="http://soap.sforce.com/2006/04/metadata">
    <baseObject>WebCart</baseObject>
    <category>other</category>
    <deployed>true</deployed>
    <description>WebCarts with their CartItems for abandonment analysis</description>
    <join>
        <outerJoin>false</outerJoin>
        <relationship>CartItems</relationship>
    </join>
    <label>WebCarts with Cart Items</label>
</ReportType>
```

## Order Analytics

### Order Volume and Value Over Time

Build a matrix report grouped by `CALENDAR_MONTH(OrderedDate)`:

| Metric | Report Formula |
|---|---|
| Order Count | `RowCount` |
| Total Revenue | `SUM(Order.TotalAmount)` |
| Average Order Value | `Order.TotalAmount:AVG` |
| Max Order Value | `Order.TotalAmount:MAX` |

Filter: `Order.Status = 'Activated'`

### Order Frequency by Buyer

Summary report grouped by `Account.Name`, sorted by row count descending:

```
Group: Account.Name
  Columns: COUNT(OrderId), SUM(TotalAmount), MAX(OrderedDate), MIN(OrderedDate)
  Filter: Status = 'Activated', OrderedDate = THIS_YEAR
  Custom Formula: Days Since Last Order = TODAY() - MAX(OrderedDate)
```

Identifies high-frequency buyers and accounts that have gone quiet.

### Revenue by Buyer Group

Uses the custom `Order > Account > BuyerGroupMember > BuyerGroup` relationship (requires a cross-filter or Apex-based report):

```apex
List<AggregateResult> revenueByGroup = [
    SELECT bgm.BuyerGroupId, bg.Name groupName,
           SUM(o.TotalAmount) totalRevenue,
           COUNT(o.Id) orderCount
    FROM Order o,
         BuyerGroupMember bgm,
         BuyerGroup bg
    WHERE o.AccountId = bgm.BuyerId
      AND bgm.BuyerGroupId = bg.Id
      AND o.Status = 'Activated'
      AND o.OrderedDate = THIS_YEAR
    WITH SECURITY_ENFORCED
    GROUP BY bgm.BuyerGroupId, bg.Name
    ORDER BY SUM(o.TotalAmount) DESC
];
```

> Note: The multi-object join above is conceptual. In Apex, use separate queries or a selector class that queries `BuyerGroupMember` first, then aggregates orders by the resolved account IDs.

## Product Performance Reports

### Top Sellers by Revenue

Report type: **Orders with Order Products**

```
Group: Product2.Name, Product2.StockKeepingUnit
  Columns: SUM(OrderItem.TotalPrice), SUM(OrderItem.Quantity)
  Sort: SUM(OrderItem.TotalPrice) DESC
  Filter: Order.Status = 'Activated', OrderedDate = LAST_N_DAYS:90
```

### Low-Performing Products

Identify products with few or zero orders:

```apex
Set<Id> orderedProductIds = new Set<Id>();
for (AggregateResult ar : [
    SELECT Product2Id
    FROM OrderItem
    WHERE Order.Status = 'Activated'
      AND Order.OrderedDate = LAST_N_DAYS:180
    WITH SECURITY_ENFORCED
    GROUP BY Product2Id
]) {
    orderedProductIds.add((Id) ar.get('Product2Id'));
}

List<Product2> lowPerformers = [
    SELECT Id, Name, StockKeepingUnit, Family
    FROM Product2
    WHERE IsActive = true
      AND Id NOT IN :orderedProductIds
    WITH SECURITY_ENFORCED
    ORDER BY Name
];
```

### Product Category Performance

Cross-reference `ProductCategoryProduct` with `OrderItem` to determine revenue per category. Query `ProductCategoryProduct` (filtered by `IsPrimaryCategory = true`) to build a category→product map, then aggregate `OrderItem.TotalPrice` by category.

## Buyer Engagement Metrics

### New vs. Returning Buyers

Query `Order` grouped by `AccountId` with `MIN(OrderedDate)` to find each buyer's first order date. Compare against the analysis period start to classify as new or returning.

### Buyer Lifetime Value (LTV)

```sql
SELECT AccountId, Account.Name,
       SUM(TotalAmount) lifetimeRevenue,
       COUNT(Id) totalOrders,
       MIN(OrderedDate) firstOrder,
       MAX(OrderedDate) lastOrder
FROM Order
WHERE Status = 'Activated'
WITH SECURITY_ENFORCED
GROUP BY AccountId, Account.Name
ORDER BY SUM(TotalAmount) DESC
LIMIT 100
```

## Cart Abandonment Analysis

### Identifying Abandoned Carts

A cart is considered abandoned when `Status != 'Closed'` and it has at least one `CartItem`, and sufficient time has passed since last activity:

```apex
List<WebCart> abandonedCarts = [
    SELECT Id, Name, AccountId, Account.Name,
           GrandTotalAmount, Status, CreatedDate, LastModifiedDate,
           (SELECT Product2Id, Product2.Name, Quantity, SalesPrice
            FROM CartItems)
    FROM WebCart
    WHERE Status IN ('Active', 'Checkout')
      AND LastModifiedDate < LAST_N_DAYS:2
      AND WebStoreId = :storeId
      AND Id IN (SELECT CartId FROM CartItem)
    WITH SECURITY_ENFORCED
    ORDER BY GrandTotalAmount DESC
    LIMIT 200
];
```

### Abandonment by Product

Determine which products are most frequently left in abandoned carts:

```sql
SELECT Product2Id, Product2.Name, Product2.StockKeepingUnit,
       COUNT(Id) abandonedCount,
       SUM(TotalPrice) abandonedRevenue
FROM CartItem
WHERE Cart.Status IN ('Active', 'Checkout')
  AND Cart.LastModifiedDate < LAST_N_DAYS:2
WITH SECURITY_ENFORCED
GROUP BY Product2Id, Product2.Name, Product2.StockKeepingUnit
ORDER BY SUM(TotalPrice) DESC
LIMIT 50
```

## Search Analytics

### Capturing Search Data

B2B Commerce search queries can be captured via a custom Platform Event or custom object:

**Custom Object**: `CommerceSearchLog__c`

| Field | Type | Description |
|---|---|---|
| `SearchTerm__c` | Text(255) | The query entered by the buyer |
| `ResultCount__c` | Number | Number of results returned |
| `WebStoreId__c` | Lookup(WebStore) | Store context |
| `UserId__c` | Lookup(User) | Who searched |
| `ClickedProductId__c` | Lookup(Product2) | Product clicked from results (if any) |
| `ConvertedToCart__c` | Checkbox | Whether the search led to an add-to-cart |

### Popular Search Queries

```sql
SELECT SearchTerm__c, COUNT(Id) searchCount,
       AVG(ResultCount__c) avgResults
FROM CommerceSearchLog__c
WHERE CreatedDate = THIS_MONTH
WITH SECURITY_ENFORCED
GROUP BY SearchTerm__c
ORDER BY COUNT(Id) DESC
LIMIT 25
```

### Zero-Result Searches

```sql
SELECT SearchTerm__c, COUNT(Id) searchCount
FROM CommerceSearchLog__c
WHERE ResultCount__c = 0
  AND CreatedDate = LAST_N_DAYS:30
WITH SECURITY_ENFORCED
GROUP BY SearchTerm__c
ORDER BY COUNT(Id) DESC
LIMIT 25
```

Zero-result searches reveal gaps in catalog content, product naming, or synonym configuration.

## Dashboard Design

### Component Types

| Component | Best For | Configuration Notes |
|---|---|---|
| Metric | Single KPI (GMV, AOV) | Use conditional highlighting for targets |
| Line Chart | Trends over time | Group by date, limit to 12 months |
| Bar Chart | Comparisons (top products, buyers) | Horizontal bars for long labels |
| Donut Chart | Part-of-whole (order status, category split) | Limit to 6-8 segments |
| Table | Detail drill-down (accounts, products) | Enable row-level actions |
| Gauge | Progress toward target | Set min/max/breakpoints |
| Funnel | Conversion stages (search → cart → order) | Requires staged data |

### Dashboard Layout Guidelines

- Place 3-4 KPI metric components across the top row
- Trend charts (line) in the second row, comparison charts (bar/donut) in the third
- Detail tables in lower rows; limit to 12-15 components per dashboard
- Use dynamic filters for date range, buyer group, and store selection

## Scheduled Report Delivery

Configure automated report distribution for stakeholders:

### Setup Steps

1. Open a report in Lightning Report Builder
2. Click **Subscribe** (bell icon)
3. Set frequency: Daily, Weekly, or Monthly
4. Add recipients (users, groups, or roles)
5. Set conditions (optional): only send if record count > 0
6. Save subscription

### Recommended Schedules

| Report | Audience | Frequency | Condition |
|---|---|---|---|
| Daily Order Summary | Operations team | Daily, 8 AM | Always |
| Weekly Revenue Report | Executive team | Weekly, Monday 9 AM | Always |
| Cart Abandonment Alert | Marketing | Daily, 10 AM | Abandoned carts > 5 |
| Zero-Result Search Report | Merchandising | Weekly, Tuesday | Zero-result count > 0 |
| Low-Stock Products | Operations | Daily, 7 AM | Stock < threshold |

## Report Formulas for B2B KPIs

### Custom Summary Formulas

Create these in Lightning Report Builder via **Add Formula**:

| KPI | Formula | Format |
|---|---|---|
| AOV | `Order.TotalAmount:SUM / RowCount` | Currency |
| Items per Order | `OrderItem.Quantity:SUM / Order.Id:UNIQUE` | Number (1 decimal) |
| Revenue per Unit | `OrderItem.TotalPrice:SUM / OrderItem.Quantity:SUM` | Currency |
| Discount Rate | `(OrderItem.ListPrice:SUM - OrderItem.UnitPrice:SUM) / OrderItem.ListPrice:SUM * 100` | Percent |

### Cross-Block Formulas (Joined Reports)

Use joined reports to compare periods:

- **Block A**: Orders this quarter (`OrderedDate = THIS_QUARTER`)
- **Block B**: Orders last quarter (`OrderedDate = LAST_QUARTER`)
- **Cross-block formula**: `(Block_A_SUM - Block_B_SUM) / Block_B_SUM * 100` = Quarter-over-Quarter Growth %

## Troubleshooting

| Symptom | Likely Cause |
|---|---|
| Custom report type not visible | Not deployed; check "Deployed" checkbox in report type setup |
| WebCart report shows no data | User lacks access to WebCart object; check permission set |
| Dashboard component shows "Insufficient Privileges" | Running user lacks report folder access or object permissions |
| Scheduled report not sending | Recipient user is inactive or subscription hit Salesforce limits |
| Report formula returns null | Division by zero; wrap in `IF(denominator != 0, formula, 0)` |
| Joined report blocks misaligned | Ensure both blocks use same grouping level for cross-block formulas |
