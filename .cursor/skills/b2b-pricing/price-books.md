# Price Books Reference

## Standard Price Book

Every Salesforce org has exactly one Standard Price Book. It serves as the mandatory base price for all products. A product cannot have a custom price book entry unless it first has a standard price book entry.

### Verify / Retrieve the Standard Price Book

```apex
Pricebook2 standardPB = [
    SELECT Id, Name, IsActive, IsStandard
    FROM Pricebook2
    WHERE IsStandard = true
    WITH SECURITY_ENFORCED
    LIMIT 1
];
```

In unit tests, use `Test.getStandardPricebookId()` to get the Standard PB Id.

### Create a Standard Price Book Entry

```apex
PricebookEntry standardEntry = new PricebookEntry(
    Pricebook2Id = Test.getStandardPricebookId(), // or standardPB.Id
    Product2Id   = productId,
    UnitPrice    = 100.00,
    IsActive     = true
);
insert standardEntry;
```

Every product must have an active standard entry before you can add it to any custom price book.

## Custom Price Books

Custom price books hold contract-specific, buyer-group-specific, or regional prices.

### Create a Custom Price Book

```apex
Pricebook2 contractPB = new Pricebook2(
    Name        = 'Acme Corp Contract 2026',
    Description = 'Negotiated prices for Acme Corp',
    IsActive    = true
);
insert contractPB;
```

### Naming Conventions

| Pattern | Example |
|---|---|
| Per buyer group | `Enterprise Tier Pricing` |
| Per contract | `Acme Corp Contract 2026` |
| Per region | `EMEA Price Book - EUR` |
| Per channel | `Distributor Wholesale Pricing` |

## PricebookEntry Fields

| Field | Type | Description |
|---|---|---|
| `Pricebook2Id` | Reference | The price book this entry belongs to |
| `Product2Id` | Reference | The product being priced |
| `UnitPrice` | Currency | The price per unit |
| `UseStandardPrice` | Boolean | If true, inherits price from the standard PB entry |
| `CurrencyIsoCode` | Picklist | ISO currency code (multi-currency orgs only) |
| `IsActive` | Boolean | Whether the entry is available for use |

### Create a Custom Price Book Entry

```apex
PricebookEntry customEntry = new PricebookEntry(
    Pricebook2Id = contractPB.Id,
    Product2Id   = productId,
    UnitPrice    = 85.00,   // contract price
    IsActive     = true
);
insert customEntry;
```

### UseStandardPrice Pattern

When `UseStandardPrice = true`, the custom entry mirrors the standard entry's price automatically. Useful for price books that only override select products:

```apex
PricebookEntry mirrorEntry = new PricebookEntry(
    Pricebook2Id    = contractPB.Id,
    Product2Id      = productId,
    UseStandardPrice = true,
    IsActive        = true
);
insert mirrorEntry;
```

## Price Book to Store Assignment

The `WebStorePricebook` junction object links a price book to a web store.

```apex
WebStorePricebook wsPB = new WebStorePricebook(
    WebStoreId   = webStoreId,
    Pricebook2Id = contractPB.Id,
    IsActive     = true
);
insert wsPB;
```

A store can have multiple price books assigned. The platform uses buyer group entitlements to determine which one applies.

### Query Store Price Books

```apex
List<WebStorePricebook> storePBs = [
    SELECT Id, Pricebook2Id, Pricebook2.Name, IsActive
    FROM WebStorePricebook
    WHERE WebStoreId = :webStoreId
      AND IsActive = true
    WITH SECURITY_ENFORCED
];
```

## Price Book to Buyer Group Assignment

The `BuyerGroupPricebook` junction connects a price book to a buyer group.

```apex
BuyerGroupPricebook bgPB = new BuyerGroupPricebook(
    BuyerGroupId = buyerGroupId,
    Pricebook2Id = contractPB.Id,
    IsActive     = true,
    Priority     = 1           // lower number = higher priority
);
insert bgPB;
```

### Priority and Fallback Logic

When a buyer belongs to multiple buyer groups with different price books:

1. Platform gathers all entitled price books for the buyer
2. Entries are compared across price books for each product
3. **Lowest price wins** by default
4. The `Priority` field on `BuyerGroupPricebook` can influence resolution order in custom pricing logic

Fallback chain:

```
Custom PB (entitled) → Standard PB → No price (product hidden)
```

If no `PricebookEntry` exists in any entitled price book for a product, the product will not be purchasable.

## Multi-Currency Price Book Entries

In orgs with multi-currency enabled, each `PricebookEntry` is currency-specific.

```apex
// EUR entry for the same product in the same price book
PricebookEntry eurEntry = new PricebookEntry(
    Pricebook2Id  = contractPB.Id,
    Product2Id    = productId,
    UnitPrice     = 78.00,
    CurrencyIsoCode = 'EUR',
    IsActive      = true
);
insert eurEntry;

// USD entry
PricebookEntry usdEntry = new PricebookEntry(
    Pricebook2Id  = contractPB.Id,
    Product2Id    = productId,
    UnitPrice     = 85.00,
    CurrencyIsoCode = 'USD',
    IsActive      = true
);
insert usdEntry;
```

The storefront displays the price matching the buyer's currency. If no entry exists for the buyer's currency, the product shows no price.

### Query Multi-Currency Entries

```apex
List<PricebookEntry> entries = [
    SELECT Id, Product2Id, UnitPrice, CurrencyIsoCode, Pricebook2.Name
    FROM PricebookEntry
    WHERE Pricebook2Id = :pricebookId
      AND CurrencyIsoCode = :buyerCurrency
      AND IsActive = true
    WITH SECURITY_ENFORCED
];
```

## Effective Date Pricing Patterns

Salesforce PricebookEntry does not have native start/end date fields. Common patterns for time-based pricing:

### Pattern 1: Custom Fields on PricebookEntry

Add custom fields `EffectiveStartDate__c` and `EffectiveEndDate__c`:

```apex
List<PricebookEntry> activeEntries = [
    SELECT Id, Product2Id, UnitPrice
    FROM PricebookEntry
    WHERE Pricebook2Id = :pricebookId
      AND IsActive = true
      AND EffectiveStartDate__c <= TODAY
      AND (EffectiveEndDate__c >= TODAY OR EffectiveEndDate__c = null)
    WITH SECURITY_ENFORCED
];
```

### Pattern 2: Seasonal Price Books

Create separate price books per time period and swap activation:

```apex
// Deactivate expiring PB
Pricebook2 oldPB = new Pricebook2(Id = oldPricebookId, IsActive = false);
update oldPB;

// Activate new PB
Pricebook2 newPB = new Pricebook2(Id = newPricebookId, IsActive = true);
update newPB;
```

Automate this with a Scheduled Apex job or Flow.

## Programmatic Price Book Management

### Bulk Create Price Book Entries

```apex
public class PriceBookService {

    public static void createBulkEntries(
        Id pricebookId,
        Map<Id, Decimal> productPriceMap
    ) {
        Id standardPBId = [
            SELECT Id FROM Pricebook2 WHERE IsStandard = true LIMIT 1
        ].Id;

        Set<Id> productIds = productPriceMap.keySet();

        Set<Id> productsWithStdEntry = new Set<Id>();
        for (PricebookEntry pbe : [
            SELECT Product2Id
            FROM PricebookEntry
            WHERE Pricebook2Id = :standardPBId
              AND Product2Id IN :productIds
              AND IsActive = true
            WITH SECURITY_ENFORCED
        ]) {
            productsWithStdEntry.add(pbe.Product2Id);
        }

        List<PricebookEntry> stdEntries = new List<PricebookEntry>();
        for (Id prodId : productIds) {
            if (!productsWithStdEntry.contains(prodId)) {
                stdEntries.add(new PricebookEntry(
                    Pricebook2Id = standardPBId,
                    Product2Id   = prodId,
                    UnitPrice    = productPriceMap.get(prodId),
                    IsActive     = true
                ));
            }
        }
        if (!stdEntries.isEmpty()) {
            SObjectAccessDecision decision = Security.stripInaccessible(
                AccessType.CREATABLE, stdEntries
            );
            insert decision.getRecords();
        }

        List<PricebookEntry> customEntries = new List<PricebookEntry>();
        for (Id prodId : productIds) {
            customEntries.add(new PricebookEntry(
                Pricebook2Id = pricebookId,
                Product2Id   = prodId,
                UnitPrice    = productPriceMap.get(prodId),
                IsActive     = true
            ));
        }

        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.CREATABLE, customEntries
        );
        insert decision.getRecords();
    }
}
```

### Bulk Price Updates

```apex
public class PriceUpdateService {

    public static void applyPercentageIncrease(
        Id pricebookId,
        Decimal percentIncrease
    ) {
        List<PricebookEntry> entries = [
            SELECT Id, UnitPrice
            FROM PricebookEntry
            WHERE Pricebook2Id = :pricebookId
              AND IsActive = true
            WITH SECURITY_ENFORCED
        ];

        Decimal multiplier = 1 + (percentIncrease / 100);
        for (PricebookEntry entry : entries) {
            entry.UnitPrice = (entry.UnitPrice * multiplier).setScale(2);
        }

        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.UPDATABLE, entries
        );
        update decision.getRecords();
    }

    public static void importPricesFromCSV(
        Id pricebookId,
        List<PriceImportRow> rows
    ) {
        Map<String, Id> skuToProductId = new Map<String, Id>();
        Set<String> skus = new Set<String>();
        for (PriceImportRow row : rows) {
            skus.add(row.sku);
        }

        for (Product2 p : [
            SELECT Id, StockKeepingUnit
            FROM Product2
            WHERE StockKeepingUnit IN :skus
            WITH SECURITY_ENFORCED
        ]) {
            skuToProductId.put(p.StockKeepingUnit, p.Id);
        }

        Map<Id, Decimal> productPriceMap = new Map<Id, Decimal>();
        for (PriceImportRow row : rows) {
            Id prodId = skuToProductId.get(row.sku);
            if (prodId != null) {
                productPriceMap.put(prodId, row.price);
            }
        }

        PriceBookService.createBulkEntries(pricebookId, productPriceMap);
    }

    public class PriceImportRow {
        public String sku;
        public Decimal price;
    }
}
```

## SOQL Quick Reference

### All prices for a product across all price books

```sql
SELECT Id, UnitPrice, Pricebook2.Name, CurrencyIsoCode, IsActive
FROM PricebookEntry
WHERE Product2Id = :productId
WITH SECURITY_ENFORCED
ORDER BY UnitPrice ASC
```

### Products missing prices in a specific price book

```sql
SELECT Id, Name, StockKeepingUnit
FROM Product2
WHERE Id NOT IN (
    SELECT Product2Id
    FROM PricebookEntry
    WHERE Pricebook2Id = :pricebookId AND IsActive = true
)
AND IsActive = true
WITH SECURITY_ENFORCED
```

### Price comparison across entitled price books for a buyer

```apex
public static Map<Id, Decimal> getBestPricesForBuyer(
    Id accountId,
    Set<Id> productIds
) {
    List<BuyerGroupMember> memberships = [
        SELECT BuyerGroupId
        FROM BuyerGroupMember
        WHERE BuyerId = :accountId
        WITH SECURITY_ENFORCED
    ];
    Set<Id> bgIds = new Set<Id>();
    for (BuyerGroupMember m : memberships) {
        bgIds.add(m.BuyerGroupId);
    }

    List<BuyerGroupPricebook> bgPBs = [
        SELECT Pricebook2Id
        FROM BuyerGroupPricebook
        WHERE BuyerGroupId IN :bgIds AND IsActive = true
        WITH SECURITY_ENFORCED
    ];
    Set<Id> pbIds = new Set<Id>();
    for (BuyerGroupPricebook bp : bgPBs) {
        pbIds.add(bp.Pricebook2Id);
    }

    List<PricebookEntry> entries = [
        SELECT Product2Id, UnitPrice
        FROM PricebookEntry
        WHERE Pricebook2Id IN :pbIds
          AND Product2Id IN :productIds
          AND IsActive = true
        WITH SECURITY_ENFORCED
        ORDER BY UnitPrice ASC
    ];

    Map<Id, Decimal> bestPrices = new Map<Id, Decimal>();
    for (PricebookEntry e : entries) {
        if (!bestPrices.containsKey(e.Product2Id)) {
            bestPrices.put(e.Product2Id, e.UnitPrice);
        }
    }
    return bestPrices;
}
```
