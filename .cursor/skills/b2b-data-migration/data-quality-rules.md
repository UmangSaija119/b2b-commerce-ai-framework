# Data Quality Rules for B2B Commerce Migration

## Required Field Validation by Object

### Product2

| Field | Type | Required | Validation |
|---|---|---|---|
| `Name` | Text(255) | Yes | Non-blank, max 255 chars |
| `StockKeepingUnit` | Text(180) | Recommended | Unique across org, alphanumeric + hyphens |
| `IsActive` | Boolean | Yes | Must be `true` for storefront visibility |
| `ExternalProductId__c` | Text(255) | Migration | Unique, non-blank for upsert operations |
| `ProductCode` | Text(255) | No | Unique if populated |
| `Description` | Long Text | No | Max 4000 chars for storefront display |
| `Family` | Picklist | No | Must match existing picklist values |

### Pricebook2

| Field | Type | Required | Validation |
|---|---|---|---|
| `Name` | Text(255) | Yes | Non-blank, unique recommended |
| `IsActive` | Boolean | Yes | Must be `true` to resolve prices |
| `ExternalPricebookId__c` | Text(255) | Migration | Unique for upsert |

### PricebookEntry

| Field | Type | Required | Validation |
|---|---|---|---|
| `Pricebook2Id` | Reference | Yes | Must reference active Pricebook2 |
| `Product2Id` | Reference | Yes | Must reference active Product2 |
| `UnitPrice` | Currency | Yes | >= 0, max 2 decimal places for most currencies |
| `IsActive` | Boolean | Yes | Must be `true` for availability |
| `CurrencyIsoCode` | Text | Multi-currency | Valid ISO 4217 code, enabled in org |
| `ExternalPBEntryId__c` | Text(255) | Migration | Unique composite key |

**Rule**: A Standard PricebookEntry must exist for a Product2 before any Custom PricebookEntry can be created.

### Account (Buyer)

| Field | Type | Required | Validation |
|---|---|---|---|
| `Name` | Text(255) | Yes | Non-blank |
| `Type` | Picklist | Recommended | Set to `'Buyer'` or matching value |
| `ExternalAccountId__c` | Text(255) | Migration | Unique for upsert |
| `BillingStreet` | Text | Recommended | For shipping/tax calculation |
| `BillingCity` | Text | Recommended | For shipping/tax calculation |
| `BillingState` | Text | Recommended | Valid state/province code |
| `BillingPostalCode` | Text | Recommended | Valid postal format for country |
| `BillingCountry` | Text | Recommended | Valid ISO 3166-1 alpha-2 code |

### Contact

| Field | Type | Required | Validation |
|---|---|---|---|
| `FirstName` | Text(40) | Recommended | Max 40 chars |
| `LastName` | Text(80) | Yes | Non-blank, max 80 chars |
| `Email` | Email | Yes (for users) | Valid email format, unique for portal users |
| `AccountId` | Reference | Yes | Must reference existing Account |

### BuyerGroup

| Field | Type | Required | Validation |
|---|---|---|---|
| `Name` | Text(255) | Yes | Non-blank |
| `ExternalBuyerGroupId__c` | Text(255) | Migration | Unique for upsert |

### ProductCategory

| Field | Type | Required | Validation |
|---|---|---|---|
| `Name` | Text(255) | Yes | Non-blank |
| `CatalogId` | Reference | Yes | Must reference existing ProductCatalog |
| `ExternalCategoryId__c` | Text(255) | Migration | Unique for upsert |
| `SortOrder` | Number | No | Positive integer for display ordering |

## Data Type Validation Rules

### SKU Format Validation

```apex
public static Boolean isValidSKU(String sku) {
    if (String.isBlank(sku)) return false;
    Pattern skuPattern = Pattern.compile('^[A-Z0-9][A-Z0-9\\-]{2,49}$');
    return skuPattern.matcher(sku.toUpperCase()).matches();
}
```

Accepted formats: `SKU-001`, `WIDGET-100-BLK`, `ERP001234`
Rejected: `sku 001` (spaces), `@PROD!` (special chars), `A` (too short)

### Price Precision Validation

```apex
public static Boolean isValidPrice(Decimal price) {
    if (price == null || price < 0) return false;
    return price.scale() <= 2;
}
```

### Date Format Validation

All dates must conform to ISO 8601 for API imports:

| Format | Example | Use Case |
|---|---|---|
| Date only | `2026-03-19` | Contract dates, effective dates |
| DateTime | `2026-03-19T14:30:00Z` | LastModifiedDate, sync timestamps |
| DateTime with offset | `2026-03-19T14:30:00-05:00` | Timezone-specific events |

### Email Validation

```apex
public static Boolean isValidEmail(String email) {
    if (String.isBlank(email)) return false;
    Pattern emailPattern = Pattern.compile(
        '^[a-zA-Z0-9._%+\\-]+@[a-zA-Z0-9.\\-]+\\.[a-zA-Z]{2,}$'
    );
    return emailPattern.matcher(email).matches();
}
```

### Currency Code Validation

```apex
public static Boolean isValidCurrency(String currencyCode) {
    Set<String> validCodes = new Set<String>{
        'USD', 'EUR', 'GBP', 'CAD', 'AUD', 'JPY', 'CHF', 'CNY'
    };
    return String.isNotBlank(currencyCode) && validCodes.contains(currencyCode.toUpperCase());
}
```

Expand the set with all ISO 4217 codes enabled in the org.

## Duplicate Detection Rules

### Product Duplicate Rule

Matching criteria:

| Field | Match Type | Weight |
|---|---|---|
| `StockKeepingUnit` | Exact | Primary — must be unique |
| `Name` + `Family` | Fuzzy | Secondary — flag for review |
| `ExternalProductId__c` | Exact | Migration key — must be unique |

```apex
public static List<Product2> findDuplicateProducts(List<String> skus) {
    return [
        SELECT Id, Name, StockKeepingUnit, ExternalProductId__c
        FROM Product2
        WHERE StockKeepingUnit IN :skus
        WITH SECURITY_ENFORCED
    ];
}
```

### Account Duplicate Rule

| Field | Match Type | Weight |
|---|---|---|
| `Name` | Fuzzy (Soundex) | Medium |
| `BillingStreet` + `BillingPostalCode` | Exact | High |
| `ExternalAccountId__c` | Exact | Migration key |

### Contact Duplicate Rule

| Field | Match Type | Weight |
|---|---|---|
| `Email` | Exact | Primary |
| `FirstName` + `LastName` + `AccountId` | Exact | Secondary |

### Declarative Duplicate Rule Setup

Configure in Setup > Duplicate Rules:

1. Create a **Matching Rule** on Product2 using `StockKeepingUnit` (exact match)
2. Create a **Duplicate Rule** referencing the matching rule
3. Set action to **Alert** (not Block) during migration to log duplicates without stopping the load
4. After migration, switch to **Block** for ongoing data entry

## Data Cleansing Patterns

### Address Standardization

```apex
public class AddressCleaner {

    private static final Map<String, String> STATE_ABBREVS = new Map<String, String>{
        'ALABAMA' => 'AL', 'ALASKA' => 'AK', 'ARIZONA' => 'AZ',
        'CALIFORNIA' => 'CA', 'COLORADO' => 'CO', 'CONNECTICUT' => 'CT',
        'FLORIDA' => 'FL', 'GEORGIA' => 'GA', 'ILLINOIS' => 'IL',
        'NEW YORK' => 'NY', 'TEXAS' => 'TX', 'WASHINGTON' => 'WA'
    };

    public static String standardizeState(String state) {
        if (String.isBlank(state)) return state;
        String upper = state.trim().toUpperCase();
        if (upper.length() == 2) return upper;
        return STATE_ABBREVS.containsKey(upper) ? STATE_ABBREVS.get(upper) : state.trim();
    }

    public static String standardizePostalCode(String postalCode, String country) {
        if (String.isBlank(postalCode)) return postalCode;
        String cleaned = postalCode.replaceAll('[^A-Z0-9\\- ]', '').trim();
        if (country == 'US' && cleaned.length() > 5 && !cleaned.contains('-')) {
            return cleaned.substring(0, 5) + '-' + cleaned.substring(5);
        }
        return cleaned;
    }
}
```

### SKU Normalization

```apex
public static String normalizeSKU(String rawSKU) {
    if (String.isBlank(rawSKU)) return null;
    String normalized = rawSKU.toUpperCase()
        .replaceAll('\\s+', '-')
        .replaceAll('[^A-Z0-9\\-]', '')
        .replaceAll('-{2,}', '-');
    return normalized.removeEnd('-').removeStart('-');
}
```

### Price Format Standardization

```apex
public static Decimal standardizePrice(String rawPrice) {
    if (String.isBlank(rawPrice)) return null;
    String cleaned = rawPrice.replaceAll('[^0-9.\\-]', '');
    try {
        return Decimal.valueOf(cleaned).setScale(2, RoundingMode.HALF_UP);
    } catch (Exception e) {
        return null;
    }
}
```

### Name Sanitization

```apex
public static String sanitizeProductName(String raw) {
    if (String.isBlank(raw)) return 'Unnamed Product';
    String cleaned = raw.trim()
        .replaceAll('\\s+', ' ')
        .replaceAll('[<>\"\'&]', '');
    return cleaned.length() > 255 ? cleaned.substring(0, 255) : cleaned;
}
```

## Referential Integrity Checks

### Pre-Load Integrity Validation

```apex
public class ReferentialIntegrityChecker {

    public class IntegrityReport {
        public Integer orphanedPBEntries = 0;
        public Integer missingStandardEntries = 0;
        public Integer buyersWithoutGroup = 0;
        public Integer productsWithoutEntitlement = 0;
        public List<String> details = new List<String>();
    }

    public static IntegrityReport runFullCheck() {
        IntegrityReport report = new IntegrityReport();

        List<PricebookEntry> orphaned = [
            SELECT Id, Product2Id, Pricebook2Id
            FROM PricebookEntry
            WHERE Product2.IsActive = false
              AND IsActive = true
            WITH SECURITY_ENFORCED
        ];
        report.orphanedPBEntries = orphaned.size();

        List<Product2> missingStd = [
            SELECT Id, Name FROM Product2
            WHERE Id NOT IN (
                SELECT Product2Id FROM PricebookEntry
                WHERE Pricebook2.IsStandard = true AND IsActive = true
            )
            AND IsActive = true
            WITH SECURITY_ENFORCED
        ];
        report.missingStandardEntries = missingStd.size();
        for (Product2 p : missingStd) {
            report.details.add('Missing standard PB entry: ' + p.Name + ' (' + p.Id + ')');
        }

        List<Account> noBuyerGroup = [
            SELECT Id, Name FROM Account
            WHERE Id NOT IN (SELECT BuyerId FROM BuyerGroupMember)
              AND Type = 'Buyer'
            WITH SECURITY_ENFORCED
        ];
        report.buyersWithoutGroup = noBuyerGroup.size();

        List<Product2> noEntitlement = [
            SELECT Id, Name FROM Product2
            WHERE Id NOT IN (SELECT ProductId FROM CommerceEntitlementProduct)
              AND IsActive = true
            WITH SECURITY_ENFORCED
        ];
        report.productsWithoutEntitlement = noEntitlement.size();

        return report;
    }
}
```

### Post-Load Orphaned Record Detection

```sql
-- CartItems referencing deleted products
SELECT Id, CartId, Product2Id
FROM CartItem
WHERE Product2Id NOT IN (SELECT Id FROM Product2)

-- BuyerGroupMembers referencing deleted accounts
SELECT Id, BuyerGroupId, BuyerId
FROM BuyerGroupMember
WHERE BuyerId NOT IN (SELECT Id FROM Account)

-- ProductCategoryProduct with missing product or category
SELECT Id, ProductId, ProductCategoryId
FROM ProductCategoryProduct
WHERE ProductId NOT IN (SELECT Id FROM Product2 WHERE IsActive = true)
   OR ProductCategoryId NOT IN (SELECT Id FROM ProductCategory)
```

## Pre-Migration Validation Script

```apex
public class MigrationValidator {

    public static Map<String, Object> validateReadiness() {
        Map<String, Object> report = new Map<String, Object>();

        Integer activeProducts = [
            SELECT COUNT() FROM Product2 WHERE IsActive = true
        ];
        report.put('activeProducts', activeProducts);

        Integer stdPBEntries = [
            SELECT COUNT() FROM PricebookEntry
            WHERE Pricebook2.IsStandard = true AND IsActive = true
        ];
        report.put('standardPBEntries', stdPBEntries);

        Integer customPBs = [
            SELECT COUNT() FROM Pricebook2
            WHERE IsStandard = false AND IsActive = true
        ];
        report.put('customPricebooks', customPBs);

        Integer buyerAccounts = [
            SELECT COUNT() FROM Account WHERE Type = 'Buyer'
        ];
        report.put('buyerAccounts', buyerAccounts);

        Integer buyerGroups = [SELECT COUNT() FROM BuyerGroup];
        report.put('buyerGroups', buyerGroups);

        Integer entitlementPolicies = [
            SELECT COUNT() FROM CommerceEntitlementPolicy WHERE IsActive = true
        ];
        report.put('entitlementPolicies', entitlementPolicies);

        Boolean hasStandardPB = [
            SELECT COUNT() FROM Pricebook2 WHERE IsStandard = true
        ] > 0;
        report.put('standardPricebookExists', hasStandardPB);

        report.put('integrityReport',
            JSON.serialize(ReferentialIntegrityChecker.runFullCheck()));

        return report;
    }
}
```

## Post-Migration Reconciliation Queries

### Record Count Verification

```apex
public class ReconciliationService {

    public static Map<String, Integer> getRecordCounts() {
        Map<String, Integer> counts = new Map<String, Integer>();
        counts.put('Product2', [SELECT COUNT() FROM Product2 WHERE ExternalProductId__c != null]);
        counts.put('PricebookEntry', [SELECT COUNT() FROM PricebookEntry WHERE ExternalPBEntryId__c != null]);
        counts.put('Account', [SELECT COUNT() FROM Account WHERE ExternalAccountId__c != null]);
        counts.put('BuyerGroup', [SELECT COUNT() FROM BuyerGroup WHERE ExternalBuyerGroupId__c != null]);
        counts.put('BuyerGroupMember', [SELECT COUNT() FROM BuyerGroupMember]);
        counts.put('ProductCategory', [SELECT COUNT() FROM ProductCategory WHERE ExternalCategoryId__c != null]);
        counts.put('CommerceEntitlementPolicy', [SELECT COUNT() FROM CommerceEntitlementPolicy]);
        return counts;
    }

    public static Map<String, Decimal> getPriceSummaries() {
        Map<String, Decimal> sums = new Map<String, Decimal>();
        AggregateResult[] stdPrices = [
            SELECT SUM(UnitPrice) totalPrice, COUNT(Id) entryCount
            FROM PricebookEntry
            WHERE Pricebook2.IsStandard = true AND IsActive = true
        ];
        if (!stdPrices.isEmpty()) {
            sums.put('standardPB_totalPrice', (Decimal) stdPrices[0].get('totalPrice'));
            sums.put('standardPB_entryCount', (Decimal) stdPrices[0].get('entryCount'));
        }
        return sums;
    }
}
```

### Source-to-Target Comparison Checklist

| Check | Source Query | Target Query | Match Criteria |
|---|---|---|---|
| Product count | `SELECT COUNT(*) FROM erp_products WHERE active = 1` | `SELECT COUNT() FROM Product2 WHERE IsActive = true` | Exact match |
| Price entry count | `SELECT COUNT(*) FROM erp_prices` | `SELECT COUNT() FROM PricebookEntry WHERE ExternalPBEntryId__c != null` | Exact match |
| Total price sum | `SELECT SUM(unit_price) FROM erp_prices` | `SELECT SUM(UnitPrice) FROM PricebookEntry` | Within 0.01% |
| Account count | `SELECT COUNT(*) FROM erp_customers WHERE type = 'B2B'` | `SELECT COUNT() FROM Account WHERE ExternalAccountId__c != null` | Exact match |
| Category count | `SELECT COUNT(*) FROM erp_categories` | `SELECT COUNT() FROM ProductCategory WHERE ExternalCategoryId__c != null` | Exact match |

## Data Archival Strategy

### Historical Order Archival

For orders older than a retention threshold, archive to Big Objects or external storage:

```apex
public class OrderArchivalService {

    public static void archiveOldOrders(Integer monthsToRetain) {
        DateTime cutoff = DateTime.now().addMonths(-monthsToRetain);

        List<Order> oldOrders = [
            SELECT Id, OrderNumber, Status, TotalAmount, CreatedDate, AccountId
            FROM Order
            WHERE CreatedDate < :cutoff
              AND Status = 'Fulfilled'
            WITH SECURITY_ENFORCED
            LIMIT 10000
        ];

        List<ArchivedOrder__b> archived = new List<ArchivedOrder__b>();
        for (Order o : oldOrders) {
            archived.add(new ArchivedOrder__b(
                OrderNumber__c  = o.OrderNumber,
                AccountId__c    = o.AccountId,
                TotalAmount__c  = o.TotalAmount,
                OrderDate__c    = o.CreatedDate,
                Status__c       = o.Status
            ));
        }

        if (!archived.isEmpty()) {
            Database.insertImmediate(archived);
        }
    }
}
```

### Cart Cleanup

Remove abandoned carts to free storage before migration:

```apex
public class CartCleanupService {

    public static Integer deleteAbandonedCarts(Integer daysOld) {
        DateTime cutoff = DateTime.now().addDays(-daysOld);

        List<WebCart> abandoned = [
            SELECT Id FROM WebCart
            WHERE Status = 'Active'
              AND LastModifiedDate < :cutoff
            WITH SECURITY_ENFORCED
            LIMIT 10000
        ];

        if (Schema.sObjectType.WebCart.isDeletable() && !abandoned.isEmpty()) {
            Database.delete(abandoned, false);
        }
        return abandoned.size();
    }
}
```

## Data Masking for Sandbox Refreshes

### PII Fields to Mask

| Object | Field | Masking Strategy |
|---|---|---|
| Contact | `FirstName` | Random first name |
| Contact | `LastName` | Random last name |
| Contact | `Email` | `masked_{hash}@example.com` |
| Contact | `Phone` | `555-000-{random4}` |
| Account | `Name` | `Test Account {sequence}` |
| Account | `BillingStreet` | `{random} Test Street` |
| User | `Email` | `sandbox.{original}@example.com` |

### Apex Data Masking Script

```apex
public class SandboxDataMasker {

    public static void maskContactPII() {
        List<Contact> contacts = [
            SELECT Id, FirstName, LastName, Email, Phone
            FROM Contact
            WITH SECURITY_ENFORCED
            LIMIT 50000
        ];

        for (Integer i = 0; i < contacts.size(); i++) {
            Contact c = contacts[i];
            c.FirstName = 'TestFirst' + i;
            c.LastName  = 'TestLast' + i;
            c.Email     = 'testuser' + i + '@example.com';
            c.Phone     = '555-000-' + String.valueOf(Math.mod(i, 10000)).leftPad(4, '0');
        }

        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.UPDATABLE, contacts
        );
        Database.update(decision.getRecords(), false);
    }

    public static void maskAccountNames() {
        List<Account> accounts = [
            SELECT Id, Name, BillingStreet
            FROM Account
            WHERE Type = 'Buyer'
            WITH SECURITY_ENFORCED
            LIMIT 50000
        ];

        for (Integer i = 0; i < accounts.size(); i++) {
            accounts[i].Name = 'Test Account ' + (i + 1);
            accounts[i].BillingStreet = (i + 1) + ' Test Street';
        }

        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.UPDATABLE, accounts
        );
        Database.update(decision.getRecords(), false);
    }
}
```

### Sandbox Post-Refresh Script

Implement `SandboxPostCopy` for automatic masking on sandbox refresh:

```apex
global class B2BSandboxPostRefresh implements SandboxPostCopy {

    global void runApexClass(SandboxContext context) {
        SandboxDataMasker.maskContactPII();
        SandboxDataMasker.maskAccountNames();
    }
}
```

## Data Quality Dashboards and Monitoring

### Key Metrics to Track

| Metric | Query | Threshold |
|---|---|---|
| Products without prices | `SELECT COUNT() FROM Product2 WHERE Id NOT IN (SELECT Product2Id FROM PricebookEntry WHERE IsActive = true) AND IsActive = true` | 0 |
| Buyers without groups | `SELECT COUNT() FROM Account WHERE Type = 'Buyer' AND Id NOT IN (SELECT BuyerId FROM BuyerGroupMember)` | 0 |
| Duplicate SKUs | `SELECT StockKeepingUnit, COUNT(Id) FROM Product2 GROUP BY StockKeepingUnit HAVING COUNT(Id) > 1` | 0 |
| Zero-price entries | `SELECT COUNT() FROM PricebookEntry WHERE UnitPrice = 0 AND IsActive = true` | 0 |
| Inactive products in entitlements | `SELECT COUNT() FROM CommerceEntitlementProduct WHERE Product.IsActive = false` | 0 |

### Scheduled Quality Monitor

```apex
public class DataQualityMonitor implements Schedulable {

    public void execute(SchedulableContext ctx) {
        Map<String, Integer> issues = new Map<String, Integer>();

        issues.put('productsWithoutPrices', [
            SELECT COUNT() FROM Product2
            WHERE Id NOT IN (
                SELECT Product2Id FROM PricebookEntry WHERE IsActive = true
            )
            AND IsActive = true
        ]);

        issues.put('buyersWithoutGroups', [
            SELECT COUNT() FROM Account
            WHERE Type = 'Buyer'
              AND Id NOT IN (SELECT BuyerId FROM BuyerGroupMember)
        ]);

        issues.put('duplicateSKUs', [
            SELECT COUNT() FROM Product2
            WHERE StockKeepingUnit IN (
                SELECT StockKeepingUnit FROM Product2
                GROUP BY StockKeepingUnit HAVING COUNT(Id) > 1
            )
        ]);

        issues.put('zeroPriceEntries', [
            SELECT COUNT() FROM PricebookEntry
            WHERE UnitPrice = 0 AND IsActive = true
        ]);

        Boolean hasIssues = false;
        for (Integer count : issues.values()) {
            if (count > 0) { hasIssues = true; break; }
        }

        if (hasIssues) {
            sendAlertEmail(issues);
        }
    }

    private void sendAlertEmail(Map<String, Integer> issues) {
        Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
        mail.setToAddresses(new List<String>{'b2b-admins@company.com'});
        mail.setSubject('B2B Commerce Data Quality Alert');

        String body = 'The following data quality issues were detected:\n\n';
        for (String key : issues.keySet()) {
            if (issues.get(key) > 0) {
                body += key + ': ' + issues.get(key) + ' records\n';
            }
        }
        mail.setPlainTextBody(body);
        Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ mail });
    }
}
```

### Schedule the Monitor

```apex
// Run daily at 6 AM
String cronExp = '0 0 6 * * ?';
System.schedule('B2B Data Quality Monitor', cronExp, new DataQualityMonitor());
```
