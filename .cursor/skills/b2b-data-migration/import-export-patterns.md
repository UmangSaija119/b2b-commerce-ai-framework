# Import/Export Patterns for B2B Commerce Data Migration

## Complete Data Loading Sequence

Follow this dependency-ordered sequence for a full B2B Commerce data load. Each phase must complete and validate before the next begins.

```
Phase 1: Foundation ─────────────────────────────────────────────
  1.1  Account          (Buyer Accounts with ExternalAccountId__c)
  1.2  Contact          (linked to Account)
  1.3  User             (linked to Contact, with buyer profile)

Phase 2: Catalog ────────────────────────────────────────────────
  2.1  Product2         (with ExternalProductId__c, StockKeepingUnit)
  2.2  ProductCategory  (with ExternalCategoryId__c)
  2.3  ProductCategoryProduct  (junction: Product ↔ Category)
  2.4  ContentVersion   (product images as files)
  2.5  ProductMedia     (link ContentVersion to Product2)

Phase 3: Pricing ────────────────────────────────────────────────
  3.1  Pricebook2       (Standard PB exists by default; load custom PBs)
  3.2  PricebookEntry   (Standard PB entries FIRST, then custom PB entries)

Phase 4: Store Config ───────────────────────────────────────────
  4.1  WebStore         (usually created via Setup, not data load)
  4.2  ProductCatalog   (link catalog to store)
  4.3  WebStoreCatalog  (junction: Store ↔ Catalog)
  4.4  WebStorePricebook (junction: Store ↔ Pricebook)

Phase 5: Buyer Access ───────────────────────────────────────────
  5.1  BuyerGroup       (with ExternalBuyerGroupId__c)
  5.2  BuyerGroupMember (junction: Account ↔ BuyerGroup)
  5.3  BuyerAccount     (enable Account as buyer)
  5.4  BuyerGroupPricebook (junction: BuyerGroup ↔ Pricebook)
  5.5  CommerceEntitlementPolicy
  5.6  CommerceEntitlementProduct (junction: Policy ↔ Product)
  5.7  CommerceEntitlementBuyerGroup (junction: Policy ↔ BuyerGroup)

Phase 6: Historical (optional) ──────────────────────────────────
  6.1  Order            (with ExternalOrderId__c)
  6.2  OrderItem
  6.3  OrderDeliveryGroup
```

## Salesforce Data Loader Patterns

### Insert Configuration

`process-conf.xml` entry for Account insert:

```xml
<bean id="insertAccounts"
      class="com.salesforce.dataloader.process.ProcessRunner"
      singleton="false">
    <property name="name" value="insertAccounts"/>
    <property name="configOverrideMap">
        <map>
            <entry key="sfdc.entity" value="Account"/>
            <entry key="process.operation" value="insert"/>
            <entry key="process.mappingFile" value="conf/accountMapping.sdl"/>
            <entry key="dataAccess.name" value="data/accounts.csv"/>
            <entry key="dataAccess.type" value="csvRead"/>
            <entry key="process.outputSuccess" value="output/accounts_success.csv"/>
            <entry key="process.outputError" value="output/accounts_error.csv"/>
            <entry key="sfdc.loadBatchSize" value="200"/>
            <entry key="sfdc.useBulkApi" value="false"/>
        </map>
    </property>
</bean>
```

### Upsert Configuration (Recommended for Idempotency)

```xml
<bean id="upsertProducts"
      class="com.salesforce.dataloader.process.ProcessRunner"
      singleton="false">
    <property name="name" value="upsertProducts"/>
    <property name="configOverrideMap">
        <map>
            <entry key="sfdc.entity" value="Product2"/>
            <entry key="process.operation" value="upsert"/>
            <entry key="sfdc.externalIdField" value="ExternalProductId__c"/>
            <entry key="process.mappingFile" value="conf/productMapping.sdl"/>
            <entry key="dataAccess.name" value="data/products.csv"/>
            <entry key="dataAccess.type" value="csvRead"/>
            <entry key="process.outputSuccess" value="output/products_success.csv"/>
            <entry key="process.outputError" value="output/products_error.csv"/>
            <entry key="sfdc.loadBatchSize" value="2000"/>
            <entry key="sfdc.useBulkApi" value="true"/>
            <entry key="sfdc.bulkApiSerialMode" value="true"/>
        </map>
    </property>
</bean>
```

### Export Configuration

```xml
<bean id="exportOrders"
      class="com.salesforce.dataloader.process.ProcessRunner"
      singleton="false">
    <property name="name" value="exportOrders"/>
    <property name="configOverrideMap">
        <map>
            <entry key="sfdc.entity" value="Order"/>
            <entry key="process.operation" value="extract"/>
            <entry key="sfdc.extractionSOQL"
                   value="SELECT Id, OrderNumber, Status, TotalAmount, AccountId
                          FROM Order WHERE CreatedDate > 2025-01-01T00:00:00Z"/>
            <entry key="dataAccess.name" value="output/orders_export.csv"/>
            <entry key="dataAccess.type" value="csvWrite"/>
        </map>
    </property>
</bean>
```

### Mapping File Example (`productMapping.sdl`)

```
# Source CSV Column=Salesforce Field
ExternalId=ExternalProductId__c
SKU=StockKeepingUnit
ProductName=Name
Description=Description
IsActive=IsActive
Family=Family
```

## SFDX Data Import/Export Commands

### Export with Plan (Preserves Relationships)

```bash
# Export accounts and related contacts as a plan
sf data export tree \
  --query "SELECT Id, Name, ExternalAccountId__c, Type,
           (SELECT Id, FirstName, LastName, Email FROM Contacts)
           FROM Account WHERE Type = 'Buyer' AND IsActive__c = true" \
  --output-dir ./data/seed \
  --plan \
  --target-org myOrg

# Export products with categories
sf data export tree \
  --query "SELECT Id, Name, StockKeepingUnit, ExternalProductId__c, IsActive,
           Description, Family FROM Product2 WHERE IsActive = true" \
  --output-dir ./data/seed \
  --plan \
  --target-org myOrg
```

### Import from Plan

```bash
sf data import tree \
  --plan ./data/seed/Account-Contact-plan.json \
  --target-org targetOrg

sf data import tree \
  --plan ./data/seed/Product2-plan.json \
  --target-org targetOrg
```

### Plan File Structure

```json
[
    {
        "sobject": "Account",
        "saveRefs": true,
        "resolveRefs": false,
        "files": ["Account.json"]
    },
    {
        "sobject": "Contact",
        "saveRefs": false,
        "resolveRefs": true,
        "files": ["Contact.json"]
    }
]
```

### Bulk Upsert via SFDX

```bash
sf data upsert bulk \
  --sobject Product2 \
  --file ./data/products.csv \
  --external-id ExternalProductId__c \
  --target-org myOrg \
  --wait 15

sf data upsert bulk \
  --sobject PricebookEntry \
  --file ./data/pricebook_entries.csv \
  --external-id ExternalPBEntryId__c \
  --target-org myOrg \
  --wait 15
```

## Bulk API 2.0 for Large Datasets

### Apex Client for Bulk API 2.0

```apex
public class BulkDataLoader {

    private static final String API_VERSION = 'v62.0';

    public static Id createIngestJob(
        String sObjectName,
        String operation,
        String externalIdField
    ) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint(URL.getOrgDomainURL().toExternalForm()
            + '/services/data/' + API_VERSION + '/jobs/ingest');
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');

        Map<String, String> jobSpec = new Map<String, String>{
            'operation'           => operation,
            'object'              => sObjectName,
            'contentType'         => 'CSV',
            'lineEnding'          => 'CRLF'
        };
        if (String.isNotBlank(externalIdField)) {
            jobSpec.put('externalIdFieldName', externalIdField);
        }
        req.setBody(JSON.serialize(jobSpec));

        HttpResponse res = new Http().send(req);
        Map<String, Object> result =
            (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
        return (Id) result.get('id');
    }

    public static void uploadCSVData(Id jobId, String csvData) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint(URL.getOrgDomainURL().toExternalForm()
            + '/services/data/' + API_VERSION + '/jobs/ingest/' + jobId + '/batches');
        req.setMethod('PUT');
        req.setHeader('Content-Type', 'text/csv');
        req.setBody(csvData);

        new Http().send(req);
    }

    public static void closeJob(Id jobId) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint(URL.getOrgDomainURL().toExternalForm()
            + '/services/data/' + API_VERSION + '/jobs/ingest/' + jobId);
        req.setMethod('PATCH');
        req.setHeader('Content-Type', 'application/json');
        req.setBody('{"state":"UploadComplete"}');

        new Http().send(req);
    }

    public static Map<String, Object> getJobStatus(Id jobId) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint(URL.getOrgDomainURL().toExternalForm()
            + '/services/data/' + API_VERSION + '/jobs/ingest/' + jobId);
        req.setMethod('GET');

        HttpResponse res = new Http().send(req);
        return (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
    }
}
```

### Orchestrating a Bulk Load

```apex
Id jobId = BulkDataLoader.createIngestJob('Product2', 'upsert', 'ExternalProductId__c');

String csv = 'ExternalProductId__c,Name,StockKeepingUnit,IsActive\n'
           + 'ERP-001,Widget A,SKU-001,true\n'
           + 'ERP-002,Widget B,SKU-002,true\n';

BulkDataLoader.uploadCSVData(jobId, csv);
BulkDataLoader.closeJob(jobId);
```

## External ID-Based Upsert Patterns

### Idempotent Product Import

```apex
public class ProductImportService {

    public static List<Database.UpsertResult> importProducts(
        List<ProductImportDTO> dtos
    ) {
        List<Product2> products = new List<Product2>();
        for (ProductImportDTO dto : dtos) {
            products.add(new Product2(
                ExternalProductId__c = dto.externalId,
                Name                = dto.name,
                StockKeepingUnit    = dto.sku,
                Description         = dto.description,
                IsActive            = dto.isActive,
                Family              = dto.family
            ));
        }

        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.UPSERTABLE, products
        );

        List<Database.UpsertResult> results = Database.upsert(
            decision.getRecords(),
            Product2.Fields.ExternalProductId__c,
            false
        );

        logResults(results, dtos);
        return results;
    }

    private static void logResults(
        List<Database.UpsertResult> results,
        List<ProductImportDTO> dtos
    ) {
        for (Integer i = 0; i < results.size(); i++) {
            if (!results[i].isSuccess()) {
                System.debug(LoggingLevel.ERROR,
                    'Failed to upsert product ' + dtos[i].externalId + ': '
                    + results[i].getErrors()[0].getMessage()
                );
            }
        }
    }

    public class ProductImportDTO {
        public String externalId;
        public String name;
        public String sku;
        public String description;
        public Boolean isActive;
        public String family;
    }
}
```

### Relationship Resolution via External IDs

Reference parent records by External ID in CSV to avoid two-pass loading:

**PricebookEntry CSV with External ID references:**

```csv
ExternalPBEntryId__c,Pricebook2.ExternalPricebookId__c,Product2.ExternalProductId__c,UnitPrice,IsActive
PBE-STD-001,PB-STANDARD,ERP-PROD-001,100.00,true
PBE-STD-002,PB-STANDARD,ERP-PROD-002,250.00,true
PBE-CUST-001,PB-ENTERPRISE,ERP-PROD-001,85.00,true
```

**BuyerGroupMember CSV:**

```csv
BuyerGroup.ExternalBuyerGroupId__c,Buyer.ExternalAccountId__c
BG-ENTERPRISE,ERP-ACCT-001
BG-ENTERPRISE,ERP-ACCT-002
BG-SMB,ERP-ACCT-003
```

## Data Transformation Patterns

### MuleSoft DataWeave Transform

```dataweave
%dw 2.0
output application/csv
---
payload map (item) -> {
    ExternalProductId__c: item.erp_product_id,
    Name: if (sizeOf(item.product_name) > 255)
              item.product_name[0 to 254]
          else item.product_name,
    StockKeepingUnit: upper(item.sku),
    Description: item.long_description default "",
    IsActive: if (item.status == "ACTIVE") "true" else "false",
    Family: item.category_level_1 default "Uncategorized"
}
```

### Custom Apex Transformer

```apex
public class DataTransformService {

    public static List<Product2> transformERPProducts(
        List<Map<String, String>> rawRows
    ) {
        List<Product2> products = new List<Product2>();
        for (Map<String, String> row : rawRows) {
            Product2 p = new Product2();
            p.ExternalProductId__c = row.get('erp_id');
            p.Name = sanitizeName(row.get('name'));
            p.StockKeepingUnit = normalizeSKU(row.get('sku'));
            p.IsActive = row.get('status') == 'ACTIVE';
            p.Description = row.get('description');
            products.add(p);
        }
        return products;
    }

    private static String sanitizeName(String raw) {
        if (String.isBlank(raw)) return 'Unnamed Product';
        return raw.length() > 255 ? raw.substring(0, 255) : raw;
    }

    private static String normalizeSKU(String raw) {
        if (String.isBlank(raw)) return null;
        return raw.toUpperCase().replaceAll('[^A-Z0-9\\-]', '');
    }
}
```

## Incremental Sync Patterns

### Change Data Capture (CDC) Based

```apex
public class ProductCDCHandler {

    public static void handleChanges(List<ProductChangeEvent> events) {
        List<Product2> toUpsertExternal = new List<Product2>();

        for (ProductChangeEvent event : events) {
            EventBus.ChangeEventHeader header = event.ChangeEventHeader;
            String changeType = header.getChangeType();

            if (changeType == 'CREATE' || changeType == 'UPDATE') {
                toUpsertExternal.add(new Product2(
                    Id                   = header.getRecordIds()[0],
                    ExternalProductId__c = event.ExternalProductId__c,
                    Name                 = event.Name,
                    StockKeepingUnit     = event.StockKeepingUnit
                ));
            }
        }
    }
}
```

### Timestamp-Based Delta Sync

```apex
public class DeltaSyncService {

    public static List<Product2> getModifiedProducts(DateTime sinceTimestamp) {
        return [
            SELECT Id, Name, StockKeepingUnit, ExternalProductId__c,
                   IsActive, Description, LastModifiedDate
            FROM Product2
            WHERE LastModifiedDate > :sinceTimestamp
            WITH SECURITY_ENFORCED
            ORDER BY LastModifiedDate ASC
        ];
    }

    public static DateTime getLastSyncTimestamp(String syncName) {
        List<IntegrationSync__c> syncs = [
            SELECT LastSyncTimestamp__c
            FROM IntegrationSync__c
            WHERE Name = :syncName
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];
        return syncs.isEmpty() ? DateTime.newInstance(2020, 1, 1) : syncs[0].LastSyncTimestamp__c;
    }

    public static void updateSyncTimestamp(String syncName, DateTime ts) {
        IntegrationSync__c sync = new IntegrationSync__c(
            Name = syncName,
            LastSyncTimestamp__c = ts
        );
        upsert sync IntegrationSync__c.Fields.Name;
    }
}
```

## Full Data Refresh Pattern

### Truncate and Reload

```apex
public class FullRefreshService {

    public static void refreshPricebookEntries(
        Id pricebookId,
        List<PricebookEntry> newEntries
    ) {
        List<PricebookEntry> existing = [
            SELECT Id FROM PricebookEntry
            WHERE Pricebook2Id = :pricebookId
            WITH SECURITY_ENFORCED
        ];

        if (Schema.sObjectType.PricebookEntry.isDeletable()) {
            Database.delete(existing, false);
        }

        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.CREATABLE, newEntries
        );
        Database.insert(decision.getRecords(), false);
    }
}
```

## CSV Template Files

### Product2 CSV

```csv
ExternalProductId__c,Name,StockKeepingUnit,Description,IsActive,Family,ProductCode
ERP-PROD-001,Industrial Widget A,SKU-WIDG-001,High-grade industrial widget,true,Widgets,WIDG-001
ERP-PROD-002,Safety Bolt Pack,SKU-BOLT-002,Pack of 100 safety bolts,true,Fasteners,BOLT-002
```

### PricebookEntry CSV

```csv
ExternalPBEntryId__c,Pricebook2.ExternalPricebookId__c,Product2.ExternalProductId__c,UnitPrice,IsActive,CurrencyIsoCode
PBE-STD-001,PB-STANDARD,ERP-PROD-001,99.99,true,USD
PBE-STD-002,PB-STANDARD,ERP-PROD-002,24.50,true,USD
PBE-ENT-001,PB-ENTERPRISE,ERP-PROD-001,84.99,true,USD
```

### Account (Buyer) CSV

```csv
ExternalAccountId__c,Name,Type,Industry,BillingStreet,BillingCity,BillingState,BillingPostalCode,BillingCountry
ERP-ACCT-001,Acme Manufacturing,Buyer,Manufacturing,123 Industrial Blvd,Chicago,IL,60601,US
ERP-ACCT-002,Beta Electronics,Buyer,Electronics,456 Tech Park Dr,Austin,TX,73301,US
```

### BuyerGroupMember CSV

```csv
BuyerGroup.ExternalBuyerGroupId__c,Buyer.ExternalAccountId__c
BG-ENTERPRISE,ERP-ACCT-001
BG-SMB,ERP-ACCT-002
```

### ProductCategoryProduct CSV

```csv
Product.ExternalProductId__c,ProductCategory.ExternalCategoryId__c,IsPrimaryCategory
ERP-PROD-001,CAT-WIDGETS,true
ERP-PROD-001,CAT-INDUSTRIAL,false
ERP-PROD-002,CAT-FASTENERS,true
```

## Pre-Import Validation Script

```apex
public class PreImportValidator {

    public class ValidationResult {
        public Boolean isValid = true;
        public List<String> errors = new List<String>();
    }

    public static ValidationResult validateProductCSV(
        List<Map<String, String>> rows
    ) {
        ValidationResult result = new ValidationResult();
        Set<String> seenExternalIds = new Set<String>();
        Set<String> seenSKUs = new Set<String>();
        Integer rowNum = 1;

        for (Map<String, String> row : rows) {
            rowNum++;
            String extId = row.get('ExternalProductId__c');
            String sku   = row.get('StockKeepingUnit');
            String name  = row.get('Name');
            String price = row.get('UnitPrice');

            if (String.isBlank(extId)) {
                result.errors.add('Row ' + rowNum + ': Missing ExternalProductId__c');
                result.isValid = false;
            } else if (seenExternalIds.contains(extId)) {
                result.errors.add('Row ' + rowNum + ': Duplicate ExternalProductId__c: ' + extId);
                result.isValid = false;
            } else {
                seenExternalIds.add(extId);
            }

            if (String.isBlank(name)) {
                result.errors.add('Row ' + rowNum + ': Missing Name');
                result.isValid = false;
            } else if (name.length() > 255) {
                result.errors.add('Row ' + rowNum + ': Name exceeds 255 characters');
                result.isValid = false;
            }

            if (String.isNotBlank(sku)) {
                if (seenSKUs.contains(sku.toUpperCase())) {
                    result.errors.add('Row ' + rowNum + ': Duplicate SKU: ' + sku);
                    result.isValid = false;
                } else {
                    seenSKUs.add(sku.toUpperCase());
                }
            }

            if (String.isNotBlank(price)) {
                try {
                    Decimal d = Decimal.valueOf(price);
                    if (d < 0) {
                        result.errors.add('Row ' + rowNum + ': Negative price');
                        result.isValid = false;
                    }
                } catch (Exception e) {
                    result.errors.add('Row ' + rowNum + ': Invalid price format: ' + price);
                    result.isValid = false;
                }
            }
        }

        return result;
    }
}
```

## Post-Import Verification Queries

```sql
-- Record count verification
SELECT COUNT(Id) totalProducts FROM Product2 WHERE ExternalProductId__c != null
SELECT COUNT(Id) totalEntries FROM PricebookEntry WHERE ExternalPBEntryId__c != null
SELECT COUNT(Id) totalAccounts FROM Account WHERE ExternalAccountId__c != null

-- Orphaned PricebookEntries (product deleted or missing)
SELECT Id, ExternalPBEntryId__c, Product2Id
FROM PricebookEntry
WHERE Product2Id NOT IN (SELECT Id FROM Product2 WHERE IsActive = true)
  AND ExternalPBEntryId__c != null

-- Products missing standard PB entries
SELECT Id, Name, StockKeepingUnit
FROM Product2
WHERE Id NOT IN (
    SELECT Product2Id FROM PricebookEntry
    WHERE Pricebook2.IsStandard = true AND IsActive = true
)
AND IsActive = true

-- Buyer accounts not in any buyer group
SELECT Id, Name, ExternalAccountId__c
FROM Account
WHERE Id NOT IN (SELECT BuyerId FROM BuyerGroupMember)
  AND Type = 'Buyer'

-- Price book entries with zero or null price
SELECT Id, Product2.Name, UnitPrice, Pricebook2.Name
FROM PricebookEntry
WHERE (UnitPrice = 0 OR UnitPrice = null)
  AND IsActive = true

-- Entitlement gaps: products not covered by any policy
SELECT Id, Name
FROM Product2
WHERE Id NOT IN (
    SELECT ProductId FROM CommerceEntitlementProduct
)
AND IsActive = true
```

## Rollback Strategy for Failed Imports

### Staged Rollback

```apex
public class StagedRollback {

    public static void rollbackPhase(String phase) {
        switch on phase {
            when 'PRICING' {
                deleteByQuery('PricebookEntry',
                    'SELECT Id FROM PricebookEntry WHERE ExternalPBEntryId__c != null');
                deleteByQuery('Pricebook2',
                    'SELECT Id FROM Pricebook2 WHERE ExternalPricebookId__c != null AND IsStandard = false');
            }
            when 'CATALOG' {
                deleteByQuery('ProductCategoryProduct',
                    'SELECT Id FROM ProductCategoryProduct WHERE Product.ExternalProductId__c != null');
                deleteByQuery('Product2',
                    'SELECT Id FROM Product2 WHERE ExternalProductId__c != null');
            }
            when 'BUYERS' {
                deleteByQuery('BuyerGroupMember',
                    'SELECT Id FROM BuyerGroupMember WHERE BuyerGroup.ExternalBuyerGroupId__c != null');
                deleteByQuery('BuyerGroup',
                    'SELECT Id FROM BuyerGroup WHERE ExternalBuyerGroupId__c != null');
            }
        }
    }

    private static void deleteByQuery(String objectName, String query) {
        if (Schema.getGlobalDescribe().get(objectName).getDescribe().isDeletable()) {
            List<SObject> records = Database.query(query);
            if (!records.isEmpty()) {
                Database.delete(records, false);
            }
        }
    }
}
```

### Rollback Execution Order

Roll back in reverse dependency order:

```
1. CommerceEntitlementBuyerGroup
2. CommerceEntitlementProduct
3. CommerceEntitlementPolicy
4. BuyerGroupPricebook
5. BuyerGroupMember
6. BuyerGroup
7. PricebookEntry (custom PB entries)
8. Pricebook2 (custom only — never delete Standard PB)
9. ProductCategoryProduct
10. ProductMedia
11. Product2
12. Contact
13. Account
```
