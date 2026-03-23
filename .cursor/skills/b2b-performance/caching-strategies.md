# Caching Strategies for B2B Commerce

## Platform Cache Overview

Salesforce Platform Cache provides a key-value store that lives in the application tier, avoiding repeated SOQL queries and callouts for frequently-accessed data.

### Session Cache vs. Org Cache

| Aspect | Session Cache | Org Cache |
|---|---|---|
| Scope | Per user session | Shared across all users in the org |
| Lifetime | Until session expires (up to 8 hours) | Until TTL expires or eviction |
| Max capacity | 8 MB (default allocation) | 10 MB (default allocation) |
| Use case | Buyer-specific data (entitled categories, cart state) | Shared config (shipping rules, entitlements, product catalog) |
| Visibility | Only the session owner | All Apex code in the org |
| Concurrency | No contention | Potential contention on hot keys |

### Partition Setup

Create a cache partition for B2B data to isolate it from other application caches.

**Setup → Platform Cache → New Partition**

| Partition | Session Allocation | Org Allocation | Purpose |
|---|---|---|---|
| `B2BProducts` | 1 MB | 4 MB | Product catalog, category trees |
| `B2BPricing` | 1 MB | 2 MB | Price book entries, tier definitions |
| `B2BConfig` | 0 MB | 2 MB | Shipping rules, tax config, integration settings |
| `B2BBuyer` | 2 MB | 0 MB | Buyer entitlements, recent searches |

### Partition Naming in Apex

Access partitions using the namespace-qualified name:

```apex
Cache.OrgPartition orgPart = Cache.Org.getPartition('local.B2BProducts');
Cache.SessionPartition sessPart = Cache.Session.getPartition('local.B2BBuyer');
```

For managed packages, replace `local` with the namespace prefix.

## Cache Operations in Apex

### Cache-Aside Pattern

The standard pattern: check cache → miss → query → store → return.

```apex
public class ProductCacheService {

    private static final String PARTITION = 'local.B2BProducts';
    private static final Integer TTL_SECONDS = 3600;

    public static Product2 getProduct(Id productId) {
        String cacheKey = 'prod_' + productId;
        Cache.OrgPartition partition = Cache.Org.getPartition(PARTITION);

        Product2 product = (Product2) partition.get(cacheKey);
        if (product != null) {
            return product;
        }

        product = [
            SELECT Id, Name, StockKeepingUnit, Description,
                   Family, ProductClass, IsActive
            FROM Product2
            WHERE Id = :productId
            WITH SECURITY_ENFORCED
        ];

        if (product != null) {
            partition.put(cacheKey, product, TTL_SECONDS);
        }
        return product;
    }

    public static void invalidateProduct(Id productId) {
        String cacheKey = 'prod_' + productId;
        Cache.Org.getPartition(PARTITION).remove(cacheKey);
    }
}
```

### Bulk Cache Operations

For batch scenarios, fetch multiple keys and backfill misses:

```apex
public class BulkProductCache {

    private static final String PARTITION = 'local.B2BProducts';

    public static Map<Id, Product2> getProducts(Set<Id> productIds) {
        Cache.OrgPartition partition = Cache.Org.getPartition(PARTITION);
        Map<Id, Product2> results = new Map<Id, Product2>();
        Set<Id> misses = new Set<Id>();

        for (Id pid : productIds) {
            Product2 cached = (Product2) partition.get('prod_' + pid);
            if (cached != null) {
                results.put(pid, cached);
            } else {
                misses.add(pid);
            }
        }

        if (!misses.isEmpty()) {
            for (Product2 p : [
                SELECT Id, Name, StockKeepingUnit, Description, Family
                FROM Product2
                WHERE Id IN :misses
                WITH SECURITY_ENFORCED
            ]) {
                results.put(p.Id, p);
                partition.put('prod_' + p.Id, p, 3600);
            }
        }

        return results;
    }
}
```

### Session Cache for Buyer Context

Store buyer-specific data in Session Cache to avoid repeated entitlement queries:

```apex
public class BuyerSessionCache {

    private static final String PARTITION = 'local.B2BBuyer';

    public static Set<Id> getEntitledCategoryIds(Id accountId) {
        String cacheKey = 'cats_' + accountId;
        Cache.SessionPartition partition = Cache.Session.getPartition(PARTITION);

        Set<Id> categoryIds = (Set<Id>) partition.get(cacheKey);
        if (categoryIds != null) {
            return categoryIds;
        }

        Set<Id> buyerGroupIds = new Map<Id, BuyerGroupMember>(
            [SELECT BuyerGroupId FROM BuyerGroupMember
             WHERE BuyerId = :accountId WITH SECURITY_ENFORCED]
        ).keySet();

        categoryIds = new Set<Id>();
        for (CommerceEntitlementProduct cep : [
            SELECT Product.ProductCategoryProducts.ProductCategoryId
            FROM CommerceEntitlementProduct
            WHERE Policy.BuyerGroupId IN :buyerGroupIds
            WITH SECURITY_ENFORCED
        ]) {
            // collect category Ids from entitlement results
        }

        partition.put(cacheKey, categoryIds, 1800);
        return categoryIds;
    }
}
```

## Product Catalog Caching Patterns

### Category Tree Cache

Category hierarchies change infrequently and are read on every page. Cache the tree in Org Cache:

```apex
public class CategoryTreeCache {

    private static final String PARTITION = 'local.B2BProducts';
    private static final String CACHE_KEY = 'categoryTree';
    private static final Integer TTL = 7200;

    public static List<ProductCategory> getCategoryTree(Id catalogId) {
        Cache.OrgPartition partition = Cache.Org.getPartition(PARTITION);
        List<ProductCategory> tree = (List<ProductCategory>) partition.get(CACHE_KEY + '_' + catalogId);

        if (tree != null) {
            return tree;
        }

        tree = [
            SELECT Id, Name, ParentCategoryId, SortOrder,
                   (SELECT Id, Name, SortOrder
                    FROM ChildCategories
                    ORDER BY SortOrder)
            FROM ProductCategory
            WHERE CatalogId = :catalogId
              AND ParentCategoryId = null
            WITH SECURITY_ENFORCED
            ORDER BY SortOrder
        ];

        partition.put(CACHE_KEY + '_' + catalogId, tree, TTL);
        return tree;
    }

    public static void invalidate(Id catalogId) {
        Cache.Org.getPartition(PARTITION).remove(CACHE_KEY + '_' + catalogId);
    }
}
```

### Product List Cache by Category

Cache product lists per category with pagination support:

```apex
public class CategoryProductCache {

    private static final String PARTITION = 'local.B2BProducts';

    public static List<Product2> getProductsByCategory(
        Id categoryId, Integer pageSize, Integer offset
    ) {
        String cacheKey = 'catProds_' + categoryId + '_' + pageSize + '_' + offset;
        Cache.OrgPartition partition = Cache.Org.getPartition(PARTITION);

        List<Product2> products = (List<Product2>) partition.get(cacheKey);
        if (products != null) {
            return products;
        }

        List<Id> productIds = new List<Id>();
        for (ProductCategoryProduct pcp : [
            SELECT ProductId
            FROM ProductCategoryProduct
            WHERE ProductCategoryId = :categoryId
            WITH SECURITY_ENFORCED
            ORDER BY SortOrder
            LIMIT :pageSize
            OFFSET :offset
        ]) {
            productIds.add(pcp.ProductId);
        }

        products = [
            SELECT Id, Name, StockKeepingUnit, Description
            FROM Product2
            WHERE Id IN :productIds AND IsActive = true
            WITH SECURITY_ENFORCED
        ];

        partition.put(cacheKey, products, 1800);
        return products;
    }
}
```

## Pricing Cache Invalidation Strategy

Price data is sensitive — stale prices cause revenue leakage. Use an event-driven invalidation approach:

### Trigger-Based Invalidation

```apex
public class PricebookEntryTriggerHandler {

    public static void afterUpdate(
        List<PricebookEntry> newRecords,
        Map<Id, PricebookEntry> oldMap
    ) {
        Set<Id> changedProductIds = new Set<Id>();

        for (PricebookEntry pbe : newRecords) {
            PricebookEntry old = oldMap.get(pbe.Id);
            if (pbe.UnitPrice != old.UnitPrice || pbe.IsActive != old.IsActive) {
                changedProductIds.add(pbe.Product2Id);
            }
        }

        if (!changedProductIds.isEmpty()) {
            PriceCacheService.invalidateProducts(changedProductIds);
        }
    }
}
```

```apex
public class PriceCacheService {

    private static final String PARTITION = 'local.B2BPricing';

    public static void invalidateProducts(Set<Id> productIds) {
        Cache.OrgPartition partition = Cache.Org.getPartition(PARTITION);
        for (Id pid : productIds) {
            partition.remove('price_' + pid);
        }
    }

    public static Decimal getCachedPrice(Id productId, Id pricebookId) {
        String cacheKey = 'price_' + productId + '_' + pricebookId;
        Cache.OrgPartition partition = Cache.Org.getPartition(PARTITION);

        Decimal price = (Decimal) partition.get(cacheKey);
        if (price != null) {
            return price;
        }

        List<PricebookEntry> entries = [
            SELECT UnitPrice FROM PricebookEntry
            WHERE Product2Id = :productId
              AND Pricebook2Id = :pricebookId
              AND IsActive = true
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];

        if (!entries.isEmpty()) {
            price = entries[0].UnitPrice;
            partition.put(cacheKey, price, 900);
        }
        return price;
    }
}
```

### TTL Guidelines for B2B Data

| Data Type | Recommended TTL | Rationale |
|---|---|---|
| Category tree | 2 hours | Changes infrequently, admin-driven |
| Product list by category | 30 minutes | New products added periodically |
| Product detail | 1 hour | Descriptions/images updated rarely |
| Price book entry | 15 minutes | Prices may update; short TTL limits stale window |
| Buyer entitlements | 30 minutes (session) | Changes on buyer group membership update |
| Shipping rules | 2 hours | Config-driven, infrequent changes |
| Tax rates | 1 hour | Rates change quarterly at most |
| Integration config | 4 hours | Named Credential / endpoint config |

## LWC Client-Side Caching

### Wire Adapter Caching

LWC `@wire` adapters cache results automatically in the Lightning Data Service (LDS) cache. For Commerce wire adapters:

```javascript
import { LightningElement, wire } from 'lwc';
import { getProduct } from 'commerce/productApi';

export default class ProductDetail extends LightningElement {
    productId;

    @wire(getProduct, {
        productId: '$productId',
        fields: ['Product2.Name', 'Product2.StockKeepingUnit', 'Product2.Description']
    })
    product;
}
```

LDS caches results per record Id. Subsequent requests for the same product skip the server round trip.

### Imperative Call Caching

For imperative Apex calls, implement a client-side Map cache:

```javascript
const productCache = new Map();

export default class ProductList extends LightningElement {
    async loadProduct(productId) {
        if (productCache.has(productId)) {
            return productCache.get(productId);
        }

        const product = await getProductDetail({ productId });
        productCache.set(productId, product);
        return product;
    }
}
```

Caveats:
- Map lives only for the component lifecycle; navigation clears it
- No TTL enforcement — suitable for data stable within a session
- Memory grows unbounded — limit cache size for large catalogs

## CDN and Static Asset Caching

### Experience Cloud CDN

LWR-based Experience Sites use the Salesforce CDN by default. Optimize by:

- Uploading compressed images (WebP preferred, < 200 KB per product image)
- Using `lightning-img` or `img` with `loading="lazy"` for below-fold images
- Storing shared assets (logos, icons, CSS) in Static Resources

### Cache-Control for Static Resources

Static Resources served from `/resource/` paths receive long cache headers automatically. To bust cache on updates:

```html
<img src={logoUrl} alt="Logo" />
```

```javascript
import LOGO from '@salesforce/resourceUrl/CompanyLogo';

get logoUrl() {
    return LOGO + '/images/logo.webp';
}
```

Static Resource URLs include a version hash — browsers automatically fetch the new version when the resource is updated.

### Content Delivery Network Tips

| Asset Type | Cache Strategy |
|---|---|
| Product images (CMS) | CDN auto-caches; set reasonable TTL in CMS workspace |
| Static Resources (JS/CSS/images) | Versioned URL — long cache, auto-invalidated on deploy |
| Apex REST responses | Not CDN-cached; use Platform Cache on server side |
| LWC component bundles | Bundled and cached by the LWR framework |

## Cache Warming Strategies

Pre-populate caches during off-peak hours to avoid cold-start latency for the first buyer of the day.

### Scheduled Apex for Org Cache Warming

```apex
public class CacheWarmingSchedulable implements Schedulable {

    public void execute(SchedulableContext ctx) {
        warmCategoryTree();
        warmTopProducts();
        warmPricingConfig();
    }

    private void warmCategoryTree() {
        List<ProductCatalog> catalogs = [
            SELECT Id FROM ProductCatalog WITH SECURITY_ENFORCED
        ];
        for (ProductCatalog catalog : catalogs) {
            CategoryTreeCache.getCategoryTree(catalog.Id);
        }
    }

    private void warmTopProducts() {
        for (Product2 p : [
            SELECT Id FROM Product2
            WHERE IsActive = true
            WITH SECURITY_ENFORCED
            ORDER BY LastViewedDate DESC NULLS LAST
            LIMIT 500
        ]) {
            ProductCacheService.getProduct(p.Id);
        }
    }

    private void warmPricingConfig() {
        PricingTier__mdt.getAll();
    }
}
```

Schedule to run before business hours:

```apex
String cronExpr = '0 0 6 * * ?';
System.schedule('B2B Cache Warming', cronExpr, new CacheWarmingSchedulable());
```

## Cache Hit Rate Monitoring

### Diagnostic Utility

```apex
public class CacheDiagnostics {

    public static Map<String, Object> getPartitionStats(String partitionName) {
        Cache.OrgPartition partition = Cache.Org.getPartition(partitionName);

        Map<String, Object> stats = new Map<String, Object>{
            'partition'   => partitionName,
            'isAvailable' => partition.isAvailable(),
            'capacity'    => partition.getCapacity()
        };

        return stats;
    }
}
```

### Custom Telemetry for Cache Hits/Misses

Track hit rates with a lightweight counter:

```apex
public class CacheMetrics {

    private static Integer hits = 0;
    private static Integer misses = 0;

    public static void recordHit() { hits++; }
    public static void recordMiss() { misses++; }

    public static Decimal getHitRate() {
        Integer total = hits + misses;
        return total == 0 ? 0 : ((Decimal) hits / total * 100).setScale(1);
    }

    public static void logAndReset(String context) {
        System.debug(LoggingLevel.INFO,
            'CacheMetrics [' + context + '] ' +
            'Hits: ' + hits + ' Misses: ' + misses +
            ' Rate: ' + getHitRate() + '%'
        );
        hits = 0;
        misses = 0;
    }
}
```

Integrate into cache-aside methods:

```apex
Product2 product = (Product2) partition.get(cacheKey);
if (product != null) {
    CacheMetrics.recordHit();
    return product;
}
CacheMetrics.recordMiss();
```

## Troubleshooting Cache Issues

| Symptom | Likely Cause | Fix |
|---|---|---|
| `Cache.ItemSizeLimitExceededException` | Single cached value > 100 KB | Reduce object fields or split into smaller keys |
| Low hit rate (< 50 %) | TTL too short or high key cardinality | Increase TTL, group data into coarser keys |
| `CacheException: Partition not found` | Partition not created or wrong namespace | Verify partition exists in Setup → Platform Cache |
| Stale data after admin change | No invalidation trigger | Add trigger/flow to call `partition.remove()` on change |
| Eviction under load | Partition capacity too small | Increase allocation or consolidate partitions |
| Session cache lost on page nav | LWR single-page navigation may reset session | Use Org Cache for data that must persist across pages |
