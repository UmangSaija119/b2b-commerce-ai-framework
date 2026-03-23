# Search Configuration Reference

## Commerce Search Index Overview

B2B Commerce uses a dedicated search index built on the Salesforce Search
platform. The index must be configured and rebuilt whenever product data
changes significantly.

### Index Components

| Component | Purpose |
|---|---|
| Searchable fields | Product2 fields included in full-text search |
| Facets | Fields exposed as filter controls in search results |
| Sort options | Fields available for result ordering |
| Synonyms | Alternate terms that expand search matches |
| Stop words | Common terms ignored during search |

### Accessing Search Configuration

1. Navigate to **Commerce App → Stores → [Your Store] → Search**.
2. Use the tabs: **Searchable Fields**, **Facets**, **Sort Options**, **Synonyms**.

---

## Searchable Fields Configuration

### Recommended Fields to Index

| Field | Object | Why Index |
|---|---|---|
| `Name` | Product2 | Primary search target |
| `StockKeepingUnit` | Product2 | Buyers often search by SKU |
| `ProductCode` | Product2 | Alternate product identifier |
| `Description` | Product2 | Full-text search on descriptions |
| `Family` | Product2 | Product family filtering |
| Custom fields | Product2 | Domain-specific (e.g., `TechnicalSpec__c`) |

### Adding a Searchable Field (Setup UI)

1. Go to **Store → Search → Searchable Fields**.
2. Click **Add Field**.
3. Select the Product2 field from the picklist.
4. Set the field weight (higher = more influence on relevance ranking).
5. Save and rebuild the search index.

### Field Weight Guidelines

| Weight | When to Use |
|---|---|
| High (boost) | Name, SKU — buyers expect exact matches to rank first |
| Medium | ProductCode, Family — useful but not primary search terms |
| Low | Description, custom spec fields — broad matching |

---

## Facet Configuration

Facets are filter controls displayed alongside search results, allowing
buyers to narrow results by specific field values.

### Common Facets for B2B

| Facet Field | Display Type | Example Values |
|---|---|---|
| `Family` | Checkbox list | Valves, Pumps, Fittings |
| `Brand__c` | Checkbox list | BrandX, BrandY |
| `Material__c` | Checkbox list | Steel, Copper, PVC |
| `UnitPrice` (via Pricebook) | Range slider | $0 – $500 |
| `ProductCategory.Name` | Tree | Hierarchical category filter |

### Adding a Facet (Setup UI)

1. Go to **Store → Search → Facets**.
2. Click **Add Facet**.
3. Select the field.
4. Configure:
   - **Display Type**: Checkbox, radio, range slider, or color swatch.
   - **Sort Order**: Alphabetical, count, or custom.
   - **Display Name**: Label shown to buyers.
   - **Collapsed by Default**: Whether the facet starts collapsed.
5. Save and rebuild index.

### Facet Best Practices

- Limit to 6–8 facets to avoid overwhelming buyers.
- Place high-usage facets (Category, Brand) at the top.
- Use range facets for numeric values (price, weight, dimensions).
- Hide facets with fewer than 2 distinct values in current results.
- Test facet performance with production-scale data volumes.

---

## Sort Option Configuration

Sort options control how buyers can reorder search results.

### Default Sort Options

| Sort Option | Field | Direction |
|---|---|---|
| Relevance | (search score) | Descending |
| Name A–Z | `Name` | Ascending |
| Name Z–A | `Name` | Descending |
| Price Low–High | `UnitPrice` | Ascending |
| Price High–Low | `UnitPrice` | Descending |
| Newest | `CreatedDate` | Descending |

### Adding a Custom Sort Option (Setup UI)

1. Go to **Store → Search → Sort Options**.
2. Click **Add Sort**.
3. Select the field and direction.
4. Set the display label.
5. Save.

### Sort in Connect API

When querying via Connect API, pass sort parameters:

```apex
ConnectApi.ProductSearchInput searchInput = new ConnectApi.ProductSearchInput();
searchInput.searchTerm = 'valve';
searchInput.sortRuleId = sortRuleId;

ConnectApi.ProductSearchResults results =
    ConnectApi.CommerceSearch.searchProducts(
        webStoreId, null, searchInput
    );
```

---

## Synonyms and Stop Words

### Synonyms

Synonyms expand search queries so buyers find products regardless of the
exact terminology they use.

#### Types of Synonyms

| Type | Example | Behavior |
|---|---|---|
| Two-way | `valve ↔ gate valve` | Searching either term returns both |
| One-way | `PPE → personal protective equipment` | Searching "PPE" also returns "personal protective equipment" |

#### Adding Synonyms (Setup UI)

1. Go to **Store → Search → Synonyms**.
2. Click **Add Synonym Group**.
3. Enter the terms.
4. Select one-way or two-way.
5. Save and rebuild index.

#### Synonym Best Practices

- Add common abbreviations (PPE, HVAC, PVC).
- Include industry jargon and brand-specific terms.
- Add common misspellings as one-way synonyms.
- Review search analytics to find terms with zero results and add synonyms.
- Limit synonym groups to avoid diluting relevance.

### Stop Words

Stop words are common terms excluded from search indexing.

#### Default Stop Words (English)

The platform automatically excludes articles and prepositions (a, an, the,
of, in, for, etc.). Custom stop words can be added for domain-specific
noise terms.

#### Adding Custom Stop Words

1. Go to **Store → Search → Stop Words**.
2. Add terms that should be ignored (e.g., "model", "type" if they appear
   in every product name and reduce search precision).

---

## Search Ranking and Boosting

### Relevance Scoring

The search engine scores results based on:

1. **Term frequency** — how often the search term appears in indexed fields.
2. **Field weight** — configured boost per searchable field.
3. **Document freshness** — optional recency bias.
4. **Exact match bonus** — exact SKU or Name matches rank higher.

### Boosting Strategies

| Strategy | Implementation |
|---|---|
| Boost popular products | Increase field weight on a `Popularity__c` score field |
| Boost new arrivals | Add `CreatedDate` as a lightweight boost signal |
| Boost promoted products | Create a `SearchBoost__c` numeric field and index it |
| Suppress discontinued | Set `IsActive = false`; inactive products are excluded |

### Custom Ranking via Apex

For advanced ranking, post-process results from the Connect API:

```apex
public class SearchRankingService {
    public static List<ConnectApi.ProductSummary> rerank(
        List<ConnectApi.ProductSummary> results,
        Id buyerGroupId
    ) {
        Set<Id> productIds = new Set<Id>();
        for (ConnectApi.ProductSummary ps : results) {
            productIds.add(ps.id);
        }

        Map<Id, Decimal> boostScores = new Map<Id, Decimal>();
        for (Product2 p : [
            SELECT Id, SearchBoost__c
            FROM Product2
            WHERE Id IN :productIds
            WITH SECURITY_ENFORCED
        ]) {
            boostScores.put(p.Id, p.SearchBoost__c ?? 0);
        }

        results.sort(new ProductBoostComparator(boostScores));
        return results;
    }
}
```

---

## Rebuilding the Search Index

### When to Rebuild

| Trigger | Rebuild Required |
|---|---|
| Bulk product import/update | Yes |
| Category restructure | Yes |
| Searchable fields changed | Yes |
| Facet added or removed | Yes |
| Individual product edit | No (auto-indexed) |
| Synonym or stop word change | Yes |

### How to Rebuild (Setup UI)

1. Go to **Store → Search**.
2. Click **Rebuild Index**.
3. Monitor the status; large catalogs can take 30+ minutes.

### Rebuild via Connect API

```apex
ConnectApi.CommerceSearchIndex.rebuildIndex(webStoreId);
```

### Scheduling Rebuilds

For stores with frequent bulk updates, schedule nightly rebuilds:

```apex
public class SearchIndexRebuildSchedulable implements Schedulable {
    private Id webStoreId;

    public SearchIndexRebuildSchedulable(Id storeId) {
        this.webStoreId = storeId;
    }

    public void execute(SchedulableContext ctx) {
        ConnectApi.CommerceSearchIndex.rebuildIndex(webStoreId);
    }
}
```

Schedule it:

```apex
String cronExpr = '0 0 2 * * ?'; // 2 AM daily
System.schedule(
    'Nightly Search Index Rebuild',
    cronExpr,
    new SearchIndexRebuildSchedulable(webStoreId)
);
```

---

## External Search Integration

For advanced search capabilities (ML-based relevance, merchandising rules,
NLP), integrate an external search engine.

### Supported External Engines

| Engine | Integration Path |
|---|---|
| Coveo | Coveo for Commerce Cloud connector |
| Algolia | Custom Connect API implementation |
| Elasticsearch | Custom Connect API implementation |

### Integration Architecture

```
Buyer → LWR Store → Commerce Search API
                         ↓
              Custom Search Adapter (Apex)
                         ↓
              External Search Engine (Coveo / Algolia)
                         ↓
              Results mapped back to Product2 Ids
```

### Custom Search Adapter Pattern

Override the default search by implementing a custom search component
that calls your external engine and maps results back to Salesforce
product records.

```apex
public class ExternalSearchService {
    private static final String NAMED_CREDENTIAL = 'callout:Algolia_Search';

    public static List<Id> search(String query, Integer maxResults) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint(NAMED_CREDENTIAL + '/indexes/products/query');
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setBody(JSON.serialize(new Map<String, Object>{
            'query'         => query,
            'hitsPerPage'   => maxResults,
            'attributesToRetrieve' => new List<String>{ 'sfdc_id' }
        }));

        HttpResponse resp = new Http().send(req);

        List<Id> productIds = new List<Id>();
        if (resp.getStatusCode() == 200) {
            Map<String, Object> body =
                (Map<String, Object>) JSON.deserializeUntyped(resp.getBody());
            List<Object> hits = (List<Object>) body.get('hits');
            for (Object hit : hits) {
                Map<String, Object> hitMap = (Map<String, Object>) hit;
                productIds.add((Id) hitMap.get('sfdc_id'));
            }
        }
        return productIds;
    }
}
```

### Data Sync to External Engine

Keep the external index in sync by publishing product changes:

```apex
public class ProductSearchSyncTriggerHandler {
    public static void afterUpdate(
        List<Product2> newList,
        Map<Id, Product2> oldMap
    ) {
        List<Product2> changed = new List<Product2>();
        for (Product2 p : newList) {
            Product2 old = oldMap.get(p.Id);
            if (p.Name != old.Name ||
                p.Description != old.Description ||
                p.IsActive != old.IsActive) {
                changed.add(p);
            }
        }

        if (!changed.isEmpty()) {
            ExternalSearchSyncQueueable syncJob =
                new ExternalSearchSyncQueueable(changed);
            System.enqueueJob(syncJob);
        }
    }
}
```

---

## Search Analytics and Zero-Result Monitoring

### Built-In Analytics

Commerce dashboards in **Analytics Studio** include:

- **Top search terms** — most frequently searched queries.
- **Zero-result queries** — searches that returned no products.
- **Search-to-cart conversion** — how often search leads to add-to-cart.
- **Facet usage** — which filters buyers use most.

### Custom Zero-Result Tracking

Log zero-result queries for review and synonym/product gap analysis:

```apex
public class SearchAnalyticsService {
    public static void logSearch(
        String searchTerm,
        Integer resultCount,
        Id webStoreId
    ) {
        SearchLog__c log = new SearchLog__c(
            SearchTerm__c  = searchTerm,
            ResultCount__c = resultCount,
            WebStore__c    = webStoreId,
            SearchDate__c  = Datetime.now()
        );

        SObjectAccessDecision decision =
            Security.stripInaccessible(AccessType.CREATABLE,
                new List<SearchLog__c>{ log });
        insert decision.getRecords();
    }
}
```

### Actionable Insights from Zero-Result Queries

| Pattern | Action |
|---|---|
| Common misspelling | Add as one-way synonym |
| Industry abbreviation | Add as two-way synonym |
| Product not in catalog | Consider adding the product |
| Different terminology | Add synonyms mapping buyer language to catalog terms |
| Brand name search | Ensure brand field is indexed and faceted |

---

## Custom Search Result LWC Components

### Overriding the Default Search Results Page

In Experience Builder, replace the default search results component with
a custom LWC for full control over layout and behavior.

### Custom Search Result Component

```html
<!-- customSearchResults.html -->
<template>
    <div class="search-results-container">
        <div class="search-header">
            <p>{resultCountLabel}</p>
            <lightning-combobox
                label="Sort By"
                value={selectedSort}
                options={sortOptions}
                onchange={handleSortChange}
                variant="label-hidden">
            </lightning-combobox>
        </div>

        <div class="results-grid">
            <template for:each={products} for:item="product">
                <div key={product.id} class="product-card">
                    <img src={product.imageUrl} alt={product.name} />
                    <h3>{product.name}</h3>
                    <p class="sku">{product.sku}</p>
                    <p class="price">{product.formattedPrice}</p>
                    <lightning-button
                        label="Add to Cart"
                        onclick={handleAddToCart}
                        data-product-id={product.id}>
                    </lightning-button>
                </div>
            </template>
        </div>

        <template if:true={hasMore}>
            <lightning-button
                label="Load More"
                onclick={handleLoadMore}
                class="load-more-btn">
            </lightning-button>
        </template>
    </div>
</template>
```

```javascript
// customSearchResults.js
import { LightningElement, api, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import searchProducts from '@salesforce/apex/ProductSearchController.searchProducts';

export default class CustomSearchResults extends NavigationMixin(LightningElement) {
    @api searchTerm;
    @api webStoreId;

    products = [];
    pageNumber = 0;
    pageSize = 20;
    totalCount = 0;
    selectedSort = 'relevance';

    sortOptions = [
        { label: 'Relevance', value: 'relevance' },
        { label: 'Name A-Z', value: 'name_asc' },
        { label: 'Name Z-A', value: 'name_desc' },
        { label: 'Price Low-High', value: 'price_asc' },
        { label: 'Price High-Low', value: 'price_desc' }
    ];

    get resultCountLabel() {
        return `${this.totalCount} result${this.totalCount !== 1 ? 's' : ''} for "${this.searchTerm}"`;
    }

    get hasMore() {
        return this.products.length < this.totalCount;
    }

    @wire(searchProducts, {
        webStoreId: '$webStoreId',
        searchTerm: '$searchTerm',
        sortRule: '$selectedSort',
        pageNumber: '$pageNumber',
        pageSize: '$pageSize'
    })
    wiredSearch({ data, error }) {
        if (data) {
            this.products = [...this.products, ...data.products];
            this.totalCount = data.totalCount;
        }
    }

    handleSortChange(event) {
        this.selectedSort = event.detail.value;
        this.products = [];
        this.pageNumber = 0;
    }

    handleLoadMore() {
        this.pageNumber++;
    }

    handleAddToCart(event) {
        const productId = event.target.dataset.productId;
        this.dispatchEvent(new CustomEvent('addtocart', {
            detail: { productId }
        }));
    }
}
```

### Search Controller (Apex)

```apex
public with sharing class ProductSearchController {
    @AuraEnabled(cacheable=true)
    public static SearchResult searchProducts(
        Id webStoreId,
        String searchTerm,
        String sortRule,
        Integer pageNumber,
        Integer pageSize
    ) {
        ConnectApi.ProductSearchInput input = new ConnectApi.ProductSearchInput();
        input.searchTerm = searchTerm;
        input.page = pageNumber;
        input.pageSize = pageSize;

        ConnectApi.ProductSearchResults results =
            ConnectApi.CommerceSearch.searchProducts(
                webStoreId, null, input
            );

        SearchResult sr = new SearchResult();
        sr.totalCount = results.productsPage.totalItemCount;
        sr.products = new List<ProductSummary>();

        for (ConnectApi.ProductSummary ps : results.productsPage.products) {
            ProductSummary summary = new ProductSummary();
            summary.id = ps.id;
            summary.name = ps.name;
            summary.sku = ps.fields.get('StockKeepingUnit')?.value;
            sr.products.add(summary);
        }
        return sr;
    }

    public class SearchResult {
        @AuraEnabled public Integer totalCount;
        @AuraEnabled public List<ProductSummary> products;
    }

    public class ProductSummary {
        @AuraEnabled public String id;
        @AuraEnabled public String name;
        @AuraEnabled public String sku;
        @AuraEnabled public String formattedPrice;
        @AuraEnabled public String imageUrl;
    }
}
```
