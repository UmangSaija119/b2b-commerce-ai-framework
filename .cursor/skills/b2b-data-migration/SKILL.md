---
name: b2b-data-migration
description: Plan and execute data migration for Salesforce B2B Commerce including import/export patterns, data loading sequences, bulk operations, data quality rules, and transformation patterns. Use when migrating data to B2B Commerce, importing products, or managing bulk data operations.
---

# B2B Commerce Data Migration Skill

## Migration Strategy Overview

Data migration for Salesforce B2B Commerce requires careful planning around object dependencies, governor limits, and data integrity. The platform enforces strict referential integrity — parent records must exist before children, and junction objects require both sides of the relationship.

### Core Migration Phases

```
1. Assessment & Planning
   ├── Source system inventory (objects, record counts, field mapping)
   ├── Target org capacity analysis (storage, API limits)
   ├── Data quality baseline (completeness, accuracy, duplicates)
   └── Migration runbook (sequence, timing, rollback plan)

2. Data Extraction
   ├── Export from source system (ERP, legacy commerce, CSV)
   ├── Data profiling and cleansing
   └── Transformation to Salesforce schema

3. Data Loading
   ├── Load in dependency order (see below)
   ├── Validate after each stage
   └── Run reconciliation checks

4. Post-Migration Validation
   ├── Record count verification
   ├── Referential integrity checks
   ├── Storefront smoke testing
   └── Buyer acceptance testing
```

## Object Dependency Order

Load objects in this sequence to satisfy all lookup and master-detail relationships:

```
Phase 1: Foundation Objects
  ├── Account (Buyer Accounts)
  ├── Contact (Buyer Contacts)
  └── User (Buyer Users — linked to Contact)

Phase 2: Product Catalog
  ├── Product2 (with ExternalId__c for upsert)
  ├── ProductCategory
  ├── ProductCategoryProduct (junction)
  ├── ProductAttribute
  └── ProductMedia / ContentVersion (product images)

Phase 3: Pricing
  ├── Pricebook2 (Standard PB must exist first)
  ├── PricebookEntry (Standard PB entries, then Custom PB entries)
  └── PricingTier__mdt / VolumeDiscount__c (custom pricing data)

Phase 4: Store Configuration
  ├── WebStore
  ├── WebStoreCatalog
  ├── ProductCatalog
  └── WebStorePricebook

Phase 5: Buyer Access & Entitlements
  ├── BuyerGroup
  ├── BuyerGroupMember (Account → BuyerGroup)
  ├── BuyerGroupPricebook
  ├── CommerceEntitlementPolicy
  ├── CommerceEntitlementProduct
  └── CommerceEntitlementBuyerGroup

Phase 6: Transactional Data (optional, historical)
  ├── Order
  ├── OrderItem
  ├── OrderDeliveryGroup
  └── OrderDeliveryGroupMethod
```

### Dependency Diagram

```
Account ──────────────┐
  │                   │
  ├── Contact         │
  │    └── User       │
  │                   │
  ├── BuyerGroupMember ──── BuyerGroup
  │                          ├── BuyerGroupPricebook ─── Pricebook2
  │                          └── CommerceEntitlementBuyerGroup
  │                                └── CommerceEntitlementPolicy
  │                                     └── CommerceEntitlementProduct ─── Product2
  │
Product2 ─── PricebookEntry ─── Pricebook2
  │
  ├── ProductCategoryProduct ─── ProductCategory
  └── ProductMedia
```

## Tool Selection Guide

Choose the right tool based on data volume, complexity, and frequency:

| Criteria | Data Loader | SFDX CLI | Bulk API 2.0 | MuleSoft / Middleware |
|---|---|---|---|---|
| **Best for** | One-time loads < 5M records | Dev/sandbox seeding | Large volumes 100K+ | Recurring integrations |
| **Record limit** | 5M per operation | ~200 records (tree) | 150M per 24hr | Unlimited (batched) |
| **Format** | CSV | JSON (tree format) | CSV | Any (DataWeave) |
| **Relationships** | External ID upsert | Nested JSON refs | External ID upsert | Custom mapping |
| **Automation** | CLI mode (scriptable) | Fully scriptable | REST API scriptable | Fully automated |
| **Error handling** | Success/error CSV | Console output | Job status API | Flow error handling |
| **Learning curve** | Low | Low | Medium | High |

### Decision Tree

```
How many records?
├── < 200 (sandbox seed data)
│   └── Use: sf data import tree (SFDX)
├── 200 – 100K
│   └── Is this a one-time migration?
│       ├── YES → Use: Salesforce Data Loader
│       └── NO  → Use: Bulk API 2.0 or Middleware
├── 100K – 5M
│   └── Use: Bulk API 2.0 (or Data Loader in Bulk mode)
└── > 5M
    └── Use: Bulk API 2.0 with chunked jobs + middleware orchestration
```

### Salesforce Data Loader Quick Reference

```
Insert:  dataloader.bat process -Dsalesforce.config.dir=conf insert_accounts.sdl
Upsert:  dataloader.bat process -Dsalesforce.config.dir=conf upsert_products.sdl
Export:  dataloader.bat process -Dsalesforce.config.dir=conf export_orders.sdl
Delete:  dataloader.bat process -Dsalesforce.config.dir=conf delete_carts.sdl
```

Key settings in `process-conf.xml`:

| Setting | Recommended Value |
|---|---|
| `sfdc.useBulkApi` | `true` (for > 10K records) |
| `sfdc.bulkApiSerialMode` | `true` (to avoid lock contention) |
| `sfdc.loadBatchSize` | `2000` (Bulk API) or `200` (SOAP) |
| `sfdc.insertNulls` | `false` |
| `sfdc.externalIdField` | `ExternalId__c` (for upserts) |

### SFDX CLI Quick Reference

```bash
# Export data as a plan (preserves relationships)
sf data export tree --query "SELECT Id, Name FROM Account WHERE Type = 'Buyer'" \
  --output-dir ./data --plan

# Import data from a plan file
sf data import tree --plan ./data/Account-plan.json --target-org myOrg

# Bulk upsert from CSV
sf data upsert bulk --sobject Product2 --file products.csv \
  --external-id ExternalId__c --target-org myOrg --wait 10
```

### Bulk API 2.0 Quick Reference

```
POST /services/data/v62.0/jobs/ingest
{
  "operation": "upsert",
  "object": "Product2",
  "externalIdFieldName": "ExternalId__c",
  "contentType": "CSV",
  "lineEnding": "CRLF"
}

PUT /services/data/v62.0/jobs/ingest/{jobId}/batches
Content-Type: text/csv
<CSV data>

PATCH /services/data/v62.0/jobs/ingest/{jobId}
{ "state": "UploadComplete" }
```

## External ID Strategy

Every migrated object should have an External ID field for idempotent upserts:

| Object | External ID Field | Format Example |
|---|---|---|
| Account | `ExternalAccountId__c` | `ERP-ACCT-00123` |
| Contact | `ExternalContactId__c` | `ERP-CONT-00456` |
| Product2 | `ExternalProductId__c` | `SKU-WIDGET-100` or `ERP-PROD-789` |
| Pricebook2 | `ExternalPricebookId__c` | `PB-STANDARD-USD` |
| PricebookEntry | `ExternalPBEntryId__c` | `PB-STD-USD_SKU-WIDGET-100` |
| BuyerGroup | `ExternalBuyerGroupId__c` | `BG-ENTERPRISE` |
| ProductCategory | `ExternalCategoryId__c` | `CAT-ELECTRONICS-001` |
| Order | `ExternalOrderId__c` | `ERP-ORD-2026-00100` |

### Composite External ID for Junction Objects

For junction objects like `PricebookEntry`, create a composite key:

```apex
trigger PricebookEntryTrigger on PricebookEntry (before insert, before update) {
    for (PricebookEntry pbe : Trigger.new) {
        pbe.ExternalPBEntryId__c = pbe.Pricebook2Id + '_' + pbe.Product2Id;
    }
}
```

## Migration Sizing & Timelines

### Estimation Guide

| Volume Tier | Records | Estimated Load Time | Approach |
|---|---|---|---|
| Small | < 10K total | 1–2 hours | SFDX or Data Loader |
| Medium | 10K – 500K | 4–8 hours | Data Loader (Bulk mode) |
| Large | 500K – 5M | 1–3 days | Bulk API 2.0 + scripting |
| Enterprise | > 5M | 3–7 days | Middleware-orchestrated Bulk API |

### API Limit Considerations

| Limit | Value | Impact |
|---|---|---|
| Bulk API jobs/24hr | 15,000 | Plan batch sizes to stay under |
| Bulk API records/24hr | 150,000,000 | Rarely a constraint |
| Data storage | Varies by edition | Check before loading historical data |
| File storage | Varies by edition | Product images consume file storage |
| API calls/24hr | Varies by edition | Data Loader SOAP mode consumes calls |

## Rollback Strategy

### Pre-Migration Backup

Before any destructive migration step, export existing data:

```bash
sf data export tree --query "SELECT Id, Name, IsActive FROM Product2" \
  --output-dir ./backup/pre-migration --plan --target-org myOrg
```

### Rollback Approaches

| Scenario | Strategy |
|---|---|
| Bad product data loaded | Delete imported products by External ID, reload corrected CSV |
| Wrong prices loaded | Query PricebookEntries by ExternalId, update or delete + re-insert |
| Full migration rollback | Use sandbox snapshot (if available) or full org export pre-migration |
| Partial failure mid-load | Resume from last successful batch using External ID upsert (idempotent) |

### Rollback Apex Script

```apex
public class MigrationRollback {

    public static void rollbackByExternalIds(
        String sObjectType,
        String externalIdField,
        Set<String> externalIds
    ) {
        String query = 'SELECT Id FROM ' + String.escapeSingleQuotes(sObjectType)
            + ' WHERE ' + String.escapeSingleQuotes(externalIdField) + ' IN :externalIds';

        List<SObject> records = Database.query(query);

        if (Schema.getGlobalDescribe().get(sObjectType).getDescribe().isDeletable()) {
            Database.delete(records, false);
        }
    }
}
```

## Environment Strategy

| Environment | Purpose | Data Volume |
|---|---|---|
| Developer Sandbox | Unit testing migration scripts | Minimal (< 100 records per object) |
| Partial Sandbox | Integration testing | Subset (1K–10K representative records) |
| Full Sandbox | Dress rehearsal | Full production volume |
| Production | Final migration | Full data set |

### Migration Rehearsal Checklist

- [ ] Run full migration in Full Sandbox with production-volume data
- [ ] Measure total elapsed time and API consumption
- [ ] Validate all record counts match source
- [ ] Test storefront as buyer user (search, browse, add to cart, checkout)
- [ ] Document any manual steps and their timing
- [ ] Run the migration at least twice to confirm repeatability

## Reference Files

| Topic | File |
|---|---|
| Import/export patterns, data loading, Bulk API, CSV templates | [import-export-patterns.md](./import-export-patterns.md) |
| Data quality rules, validation, cleansing, reconciliation | [data-quality-rules.md](./data-quality-rules.md) |

## Common Pitfalls

| Pitfall | Prevention |
|---|---|
| Loading PricebookEntry before Standard PB entry | Always load Standard PB entries first |
| Missing External IDs on source data | Add External ID fields and populate before migration |
| Exceeding API limits during load | Use Bulk API; monitor usage in Setup → Company Information |
| Product images bloating file storage | Compress images before upload; use CDN for large catalogs |
| Loading inactive records | Filter source data: only migrate active products, accounts |
| Ignoring field-level security | Test data visibility as buyer user, not admin |
| Not testing with realistic volume | Rehearse with full volume in Full Sandbox |
| Orphaned junction records | Validate parent existence before loading children |

## Platform Limitations & Workarounds

### Hard Limits
| Limit | Value | Workaround |
|-------|-------|------------|
| Bulk API 2.0 max file size | 150 MB per job | Split CSV files into chunks < 150 MB; orchestrate multi-job uploads via script or middleware |
| Data Loader max records per batch | 10,000 for insert (SOAP), 200 for complex objects with triggers | Use Bulk API mode for large volumes; set `sfdc.loadBatchSize` appropriately in `process-conf.xml` |
| Max external ID field length | 255 characters | Use composite keys with compact encoding; avoid concatenating too many fields |
| Max concurrent Bulk API jobs | Varies by edition (typically 5–15 concurrent) | Queue jobs sequentially or use middleware orchestration to manage concurrency |

### Feature Limitations
| Missing Feature | Impact | Workaround |
|----------------|--------|------------|
| No native data rollback | Cannot undo a migration atomically | Script reverse operations using External ID-based deletes; export backups before every load |
| Junction objects require parent IDs (not all support external ID lookup) | Cannot upsert some junction objects by external ID alone | Load parent objects first, export their Salesforce IDs, then map into junction CSV files |
| WebStore / BuyerGroup / Entitlement records are not easily portable | Store configuration records lack External ID support by default | Add custom External ID fields; script store setup via Apex or SFDX post-deploy |
| Search index must be manually rebuilt after product data migration | New/updated products are invisible in storefront search until reindexed | Trigger reindex via Connect API (`/commerce/management/webstores/{id}/search/indexes`) after migration |
| No native data validation framework | No built-in pre-load validation for data quality | Build custom Apex validation scripts or use ETL tool validation rules before loading |

### Cross-Reference
- For complete limits, see `b2b-limitations-bestpractices` skill → `platform-limits.md`
- For known issues, see `b2b-limitations-bestpractices` skill → `known-issues-workarounds.md`

## API Version

All metadata and Apex in this skill targets **API version 59.0+** (Winter '24 and later). Use `sourceApiVersion: "62.0"` in `sfdx-project.json` for new projects.
