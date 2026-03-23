---
name: b2b-product-catalog
description: >
  Manage Salesforce B2B Commerce product catalogs, categories, attributes,
  variations, media, and search configuration. Use when creating products,
  organizing categories, configuring product search, or setting up product
  entitlements.
---

# B2B Commerce Product Catalog Skill

## Product Object Model Overview

The B2B Commerce product catalog is built on a layered object model:

```
ProductCatalog
 └── ProductCategory (hierarchical via ParentCategoryId)
      └── ProductCategoryProduct (junction)
           └── Product2
                ├── ProductAttribute / ProductAttributeSet
                ├── ProductMedia → ElectronicMediaGroup
                ├── PricebookEntry → Pricebook2
                └── CommerceEntitlementProduct → CommerceEntitlementPolicy
```

### Core Objects

| Object | Purpose |
|---|---|
| `Product2` | Standard product record — holds SKU, name, description, family |
| `ProductCatalog` | Top-level container linked to a WebStore via `WebStoreCatalog` |
| `ProductCategory` | Hierarchical grouping; self-referencing via `ParentCategoryId` |
| `ProductCategoryProduct` | Junction assigning a product to one or more categories |
| `ProductAttribute` | Defines an attribute value on a product (e.g., Color = Red) |
| `ProductAttributeSet` | Groups attribute definitions for variation dimensions |
| `ProductMedia` | Junction linking a product to media assets |
| `CommerceEntitlementProduct` | Junction granting buyer-group visibility to a product |

### Store Wiring

A product becomes visible in a storefront only when **all** of the following are true:

1. The product's `IsActive = true`.
2. The product belongs to a `ProductCategory` inside a `ProductCatalog`.
3. That catalog is linked to the `WebStore` via a `WebStoreCatalog` record.
4. A `CommerceEntitlementPolicy` (type = Product) includes the product, and
   that policy is linked to the store via `WebStoreEntitlementPolicy`.
5. A `PricebookEntry` exists in a `Pricebook2` associated with the store.
6. The buyer's account is a member of a `BuyerGroup` with access to the
   entitlement policy and pricebook.

---

## Quick Workflows

### 1. Create a Simple Product

```apex
Product2 prod = new Product2(
    Name            = 'Industrial Valve A200',
    StockKeepingUnit = 'IVA-200',
    ProductCode     = 'IVA-200',
    Description     = 'High-pressure industrial valve rated to 500 PSI',
    Family          = 'Valves',
    IsActive        = true
);
insert prod;
```

After insert, assign to a category, create a pricebook entry, and add to an
entitlement policy. See [product-data-model.md](product-data-model.md) for the
full workflow.

### 2. Assign a Product to a Category

```apex
ProductCategoryProduct pcp = new ProductCategoryProduct(
    ProductCategoryId = categoryId,
    ProductId         = prod.Id,
    SortOrder         = 10
);
insert pcp;
```

See [category-management.md](category-management.md) for hierarchy design and
bulk operations.

### 3. Configure Product Search

After products are created and categorized:

1. Navigate to **Commerce App → Stores → [Your Store] → Search**.
2. Add searchable fields, facets, and sort options.
3. Rebuild the search index.

See [search-configuration.md](search-configuration.md) for facet strategy,
synonyms, and external search integration.

---

## Decision Points

### Simple vs Variation vs Bundle

```
Does the product come in multiple attribute combinations (size, color)?
├── YES → Use the Variation model
│   - Create a parent Product2 (IsActive = true, Type = 'Base')
│   - Create child Product2 records for each variant
│   - Link via ProductAttributeSet and ProductAttribute
│   - Each child has its own SKU, price, and inventory
│
└── NO → Does the product consist of multiple sub-products sold together?
    ├── YES → Use a Product Bundle (kit)
    │   - Create a parent Product2 with child products
    │   - Use ProductRelatedComponent for bundle items
    │   - Define pricing: per-component or bundle-level
    │
    └── NO → Use a Simple Product
        - Single Product2 record with SKU, price, and inventory
```

### When to Use Custom Attributes vs Standard Fields

| Scenario | Approach |
|---|---|
| Common across all products (weight, dimensions) | Custom fields on `Product2` |
| Category-specific (e.g., voltage for electronics) | `ProductAttribute` + `ProductAttributeSet` |
| Drives variation selection | `ProductAttributeSet` with variation type |
| Display-only, no filtering | Rich-text Description or custom fields |

### Category Depth Guidance

| Levels | Example | Recommendation |
|---|---|---|
| 1 | Valves | Too flat — consider sub-categories |
| 2 | Valves → Ball Valves | Good for small catalogs |
| 3 | Industrial → Valves → Ball Valves | Recommended for most B2B stores |
| 4 | Industrial → Fluid Control → Valves → Ball Valves | Maximum recommended depth |
| 5+ | Deeper nesting | Avoid — hurts navigation UX |

---

## Reference Files

| File | Contents |
|---|---|
| [product-data-model.md](product-data-model.md) | Product2 fields, attributes, variations, bundles, media, entitlements, catalog setup, import/export, Apex examples, SOQL queries |
| [category-management.md](category-management.md) | Category hierarchy design, CRUD operations, sort order, navigation vs catalog categories, bulk ops, LWC display, SEO |
| [search-configuration.md](search-configuration.md) | Search index, searchable fields, facets, sort options, synonyms, ranking, external search (Coveo/Algolia), analytics |

---

## Common SOQL Patterns

### Retrieve products in a category with prices

```sql
SELECT Id, Name, StockKeepingUnit, Description,
       (SELECT UnitPrice, Pricebook2.Name
        FROM PricebookEntries
        WHERE Pricebook2.IsActive = true)
FROM Product2
WHERE Id IN (
    SELECT ProductId
    FROM ProductCategoryProduct
    WHERE ProductCategoryId = :categoryId
)
AND IsActive = true
WITH SECURITY_ENFORCED
```

### Retrieve full category tree for a catalog

```sql
SELECT Id, Name, ParentCategoryId, SortOrder,
       (SELECT Id, Name, ParentCategoryId
        FROM ChildCategories)
FROM ProductCategory
WHERE CatalogId = :catalogId
AND ParentCategoryId = null
WITH SECURITY_ENFORCED
ORDER BY SortOrder ASC
```

---

## Platform Limitations & Workarounds

### Hard Limits

| Limit | Value | Workaround |
|---|---|---|
| Max categories per catalog | 10,000 | Flatten hierarchy to 3-4 levels; use faceted search for deep discovery |
| Max category depth | 5 levels | Design 3-4 levels max; deeper navigation via search facets |
| Max searchable fields | 30 | Prioritize high-value fields; concatenate related fields into single indexed field |
| Max filterable fields | 20 | Choose top business-critical facets; combine related attributes |
| Max facets displayed in search | 10 | Rotate facets based on category context; add "Show All Filters" custom component |
| Search index rebuild time | 5-15 minutes | Show "recently updated" banner; use Connect API for manual reindex |
| Max attributes per attribute set | Platform limit ~100 | Split into multiple attribute sets for different product families |
| Products per store | 10M cap, but degradation at ~2M | Partition catalogs by buyer group; archive inactive products |
| Attributes per product | 100 custom fields on Product2 | Use `ProductAttribute` object for overflow attributes |
| Media per product | Limited by org file storage (varies by edition) | Use external CDN via CMS Connect or ExternalMediaUrl |

### Feature Limitations

| Missing Feature | Impact | Workaround |
|----------------|--------|------------|
| No native product comparison | Buyers cannot compare products side-by-side | Custom LWC comparison component |
| No native recently viewed products | No tracking of buyer's product browsing | Custom object or client-side cookie tracking |
| No native product reviews/ratings | Social proof missing from storefront | Custom object `ProductReview__c` + LWC display |
| No native product bundles pricing | Bundles exist but pricing is manual | Custom pricing calculator summing component prices |
| No native configurable products (CPQ-style) | Cannot build product configurators | Integrate with Salesforce CPQ or build custom configuration LWC |
| No native stock level display | Buyers cannot see "X items in stock" | Custom field + real-time ERP callout or cached inventory |
| Search index is asynchronous | Product changes not immediately searchable | Cache-aside pattern; show "pending updates" indicator |
| No native product PDF/spec sheet | Cannot attach downloadable specs natively | Use ContentDocumentLink or ExternalMediaUrl to link to static resources |

### Cross-Reference

- For complete product/catalog limits, see `b2b-limitations-bestpractices` skill → `platform-limits.md`
- For search issues and workarounds, see `b2b-limitations-bestpractices` skill → `known-issues-workarounds.md`
