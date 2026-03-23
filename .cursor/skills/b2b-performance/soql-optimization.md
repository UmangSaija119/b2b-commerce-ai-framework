# SOQL Optimization for B2B Commerce

## Selective Query Fundamentals

A query is **selective** when it uses an indexed field in its `WHERE` clause and the filter narrows results to less than a platform-defined threshold (varies by object size). Non-selective queries on objects with > 200 K records trigger a full table scan and may time out.

### Standard Indexed Fields

These fields are indexed by default on every object:

| Field | Notes |
|---|---|
| `Id` | Always indexed, always selective |
| `Name` | Indexed; selective for exact match, less so for `LIKE` |
| `OwnerId` | Indexed |
| `CreatedDate` | Indexed |
| `SystemModstamp` | Indexed |
| `RecordTypeId` | Indexed |
| Lookup / Master-Detail | Foreign key fields are indexed |
| `ExternalId` fields | Custom fields marked External ID are auto-indexed |

### B2B Commerce Fields Worth Indexing

Request custom indexes (via Salesforce Support case) for high-volume objects:

| Object | Field | Why |
|---|---|---|
| `Product2` | `StockKeepingUnit` | SKU lookups during cart operations |
| `Product2` | `IsActive` | Filters active products; low cardinality but used everywhere |
| `PricebookEntry` | `Product2Id` + `Pricebook2Id` | Composite lookups during price resolution |
| `CartItem` | `CartId` | Every cart operation filters by cart |
| `OrderItem` | `OrderId` | Order detail queries |
| `BuyerGroupMember` | `BuyerId` | Entitlement checks per account |

## Query Plan Tool

Use the Query Plan tool in Developer Console to evaluate query cost before deployment.

### How to Access

1. Open Developer Console → **Query Editor**
2. Check **Use Tooling API** (unchecked)
3. Enter your SOQL query
4. Click **Query Plan** (button next to Execute)

### Reading the Output

| Column | Meaning |
|---|---|
| Cardinality | Estimated rows returned |
| Fields | Fields used by this plan |
| Leading Operation Type | `Index` (good), `TableScan` (bad), `Other` |
| Cost | Relative cost; lower is better. < 1.0 generally means index is used |
| sObject Cardinality | Total rows in the object |
| sObject Type | The queried object |

### Cost Thresholds

| Cost | Interpretation |
|---|---|
| < 0.5 | Excellent — highly selective index |
| 0.5 – 1.0 | Good — index used but consider narrowing filters |
| > 1.0 | Warning — optimizer may choose table scan |
| >> 1.0 | Critical — almost certainly a table scan |

### Example Analysis

```sql
-- BEFORE: Non-selective, potential table scan on large Product2 table
SELECT Id, Name, StockKeepingUnit
FROM Product2
WHERE Name LIKE '%widget%'
  AND IsActive = true
```

Query Plan result: Cost = 3.2, Leading Operation = TableScan

```sql
-- AFTER: Selective with indexed ExternalId field
SELECT Id, Name, StockKeepingUnit
FROM Product2
WHERE StockKeepingUnit = 'WIDGET-100'
  AND IsActive = true
WITH SECURITY_ENFORCED
```

Query Plan result: Cost = 0.1, Leading Operation = Index

## Avoiding Full Table Scans

### Anti-Patterns That Cause Table Scans

```sql
-- Leading wildcard — index cannot be used
WHERE Name LIKE '%search%'

-- Negation operators — not index-friendly
WHERE Status__c != 'Inactive'

-- OR across non-indexed fields
WHERE Custom_Field_A__c = 'x' OR Custom_Field_B__c = 'y'

-- Formula fields (not indexable by default)
WHERE Formula_Field__c = 'calculated_value'

-- Null checks on non-indexed fields
WHERE Custom_Field__c != null
```

### Fixes

| Anti-Pattern | Selective Alternative |
|---|---|
| `LIKE '%term%'` | Use SOSL or Commerce Search for text search |
| `!= 'value'` | Restructure: query for the values you want, not the ones you don't |
| `OR` across fields | Split into two queries and merge in Apex |
| Formula filter | Create a workflow/flow-updated indexed field that mirrors the formula |
| `!= null` | Use a default value and query for the specific value |

## Relationship Queries vs. Separate Queries

### When to Use Parent-to-Child Subquery

Use when you need parent + children in one round trip and the child count per parent is manageable:

```apex
List<WebCart> carts = [
    SELECT Id, Name, Status, GrandTotalAmount,
        (SELECT Id, Product2Id, Product2.Name, Quantity, SalesPrice
         FROM CartItems
         WHERE Type = 'Product')
    FROM WebCart
    WHERE Id = :cartId
    WITH SECURITY_ENFORCED
];
```

Limits: each subquery counts as 1 additional SOQL query (towards the 100 limit). Child records per parent are capped at 200 in a subquery; use separate query if you expect more.

### When to Use Separate Queries

Use when:
- Child record count per parent may exceed 200
- You need to apply complex filters on the child object
- You want to reduce heap by processing children independently

```apex
WebCart cart = [
    SELECT Id, Name, Status, GrandTotalAmount
    FROM WebCart
    WHERE Id = :cartId
    WITH SECURITY_ENFORCED
];

List<CartItem> items = [
    SELECT Id, Product2Id, Product2.Name, Quantity, SalesPrice, ListPrice
    FROM CartItem
    WHERE CartId = :cartId AND Type = 'Product'
    WITH SECURITY_ENFORCED
    ORDER BY CreatedDate
];
```

### Decision Guide

| Scenario | Recommendation |
|---|---|
| Cart + items (< 100 items typical) | Subquery — single round trip |
| Order + 500+ line items | Separate query with pagination |
| Product + price book entries (multi-currency) | Subquery if ≤ 5 currencies, else separate |
| Category tree traversal | Separate queries per level to control depth |

## SOQL For-Loop Pattern

For result sets that may be large, use the SOQL for-loop to process records in chunks of 200 and avoid heap limits:

```apex
Integer processedCount = 0;

for (List<Product2> products : [
    SELECT Id, Name, StockKeepingUnit, IsActive
    FROM Product2
    WHERE IsActive = true
    WITH SECURITY_ENFORCED
]) {
    for (Product2 p : products) {
        // process each product
        processedCount++;
    }
}
```

The runtime delivers records in batches of 200 to the outer loop, keeping heap usage flat regardless of total result size.

### When to Use

| Scenario | Use SOQL For-Loop? |
|---|---|
| Processing > 2 000 records | Yes |
| Building a `Map` from results | No — you need all records in memory anyway |
| Read-only iteration for side effects (updates, callouts) | Yes |
| Result set < 500 records | Optional — standard query is fine |

## Async SOQL for Analytics

For analytical queries against very large datasets (millions of rows), use Async SOQL via the Chatter REST API:

```http
POST /services/data/v62.0/async-queries

{
  "query": "SELECT Product2Id, SUM(Quantity), SUM(TotalPrice) FROM OrderItem WHERE Order.Status = 'Activated' GROUP BY Product2Id",
  "targetObject": "OrderItemAggregation__b",
  "targetFieldMap": {
    "Product2Id": "ProductId__c",
    "SUM(Quantity)": "TotalQuantity__c",
    "SUM(TotalPrice)": "TotalRevenue__c"
  }
}
```

Results are written to a Big Object. This runs outside governor limits and can process up to billions of rows. Use for:
- Sales analytics across all orders
- Product performance dashboards
- Inventory trend analysis

## Custom Index Requests

To request a custom index:

1. Open a Salesforce Support case (requires Premier Support or similar)
2. Provide the object API name, field API name, and estimated row count
3. Explain the query pattern and the current cost from Query Plan tool
4. Salesforce evaluates field cardinality and approves/denies

### Candidates for Custom Index in B2B

| Object | Field | Typical Use |
|---|---|---|
| `Product2` | `ProductClass` | Filter configurable vs. simple products |
| `Product2` | `Family` | Category-based filtering |
| `CartItem` | `Type` | Distinguish Product vs. Charge items |
| `Order` | `Status` | Filter activated/draft orders |
| `PricebookEntry` | `IsActive` | Active price filtering |

## Query Performance Monitoring

### In-Transaction Monitoring

```apex
public class QueryMonitor {

    public static void logQueryStats(String context) {
        System.debug(LoggingLevel.INFO,
            context + ' | ' +
            'Queries: ' + Limits.getQueries() + '/' + Limits.getLimitQueries() + ' | ' +
            'Rows: ' + Limits.getQueryRows() + '/' + Limits.getLimitQueryRows() + ' | ' +
            'CPU: ' + Limits.getCpuTime() + '/' + Limits.getLimitCpuTime()
        );
    }
}
```

Call at entry and exit points of service methods:

```apex
public List<Product2> getEntitledProducts(Id accountId) {
    QueryMonitor.logQueryStats('getEntitledProducts:start');

    // ... query logic ...

    QueryMonitor.logQueryStats('getEntitledProducts:end');
    return products;
}
```

### Event Monitoring (Shield)

Subscribe to the `ApexExecution` event type to track:

- `SOQL_QUERIES_USED` — total queries per transaction
- `ROWS_PROCESSED` — total rows read
- `CPU_TIME` — milliseconds of CPU
- `EXEC_TIME` — wall-clock time

Query the event logs:

```sql
SELECT Id, EventType, LogDate, LogFile
FROM EventLogFile
WHERE EventType = 'ApexExecution'
  AND LogDate = LAST_N_DAYS:7
```

## B2B Commerce Query Optimization Examples

### Entitled Products for a Buyer

```apex
public List<Product2> getEntitledProducts(Id accountId, Id webStoreId) {
    Set<Id> buyerGroupIds = new Map<Id, BuyerGroupMember>(
        [SELECT BuyerGroupId
         FROM BuyerGroupMember
         WHERE BuyerId = :accountId
         WITH SECURITY_ENFORCED]
    ).keySet();

    Set<Id> entitledProductIds = new Map<Id, CommerceEntitlementProduct>(
        [SELECT ProductId
         FROM CommerceEntitlementProduct
         WHERE Policy.BuyerGroupId IN :buyerGroupIds
           AND Policy.IsActive = true
         WITH SECURITY_ENFORCED]
    ).keySet();

    return [
        SELECT Id, Name, StockKeepingUnit, Description
        FROM Product2
        WHERE Id IN :entitledProductIds
          AND IsActive = true
        WITH SECURITY_ENFORCED
        LIMIT 200
    ];
}
```

Three queries, all selective (Id/lookup filters), properly bounded with `LIMIT`.

### Cart Summary with Items

```apex
public WebCart getCartWithItems(Id cartId) {
    List<WebCart> carts = [
        SELECT Id, Name, Status, TotalProductAmount, GrandTotalAmount,
            (SELECT Id, Product2.Name, Product2.StockKeepingUnit,
                    Quantity, ListPrice, SalesPrice, TotalPrice
             FROM CartItems
             WHERE Type = 'Product'
             ORDER BY Name)
        FROM WebCart
        WHERE Id = :cartId
        WITH SECURITY_ENFORCED
    ];
    return carts.isEmpty() ? null : carts[0];
}
```

Single query with subquery — optimal for carts with < 200 line items.

### Bulk Price Lookup

```apex
public Map<Id, Decimal> getPricesForProducts(
    Set<Id> productIds, Id pricebookId
) {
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

    return priceMap;
}
```

Bulk-fetches all prices in a single selective query using `IN` clause on indexed fields.
