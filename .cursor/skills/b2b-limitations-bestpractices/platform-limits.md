# B2B Commerce Platform Limits — Exhaustive Reference

Every hard limit in Salesforce B2B Commerce, organized by category.
For each limit: the exact number, what happens when exceeded, and the recommended workaround.

> **How to use this file**: Search by category (Store, Product, Pricing, Cart, Payment, Order,
> Integration, User, Search, Performance). Each section includes a limit table, supplementary
> detail tables, and actionable guidelines. Cross-reference with
> [known-issues-workarounds.md](./known-issues-workarounds.md) for symptoms and
> [best-practices-guide.md](./best-practices-guide.md) for recommended patterns.

---

## Store Limits

| Limit | Value | Exceeded Behavior | Workaround |
|-------|-------|-------------------|------------|
| Max stores per org | **100** | Cannot create additional `WebStore` records | One store per brand/region; share catalogs via `WebStoreCatalog` junction |
| Max buyer groups per store | **100** | Cannot assign additional `BuyerGroup` records to `WebStoreBuyerGroup` | Consolidate buyer groups; use entitlement policies for fine-grained product/price control |
| Max entitlement policies per store | **100** | Cannot create additional `CommerceEntitlementPolicy` records | Combine policies using broader product sets; avoid per-product policies |
| Max pages per Experience site | **500** | Experience Builder blocks new page creation | Use dynamic components with URL parameters instead of static pages; one LWC page with conditional rendering |
| Max custom domains per org | **100** (Experience Cloud limit) | Cannot add more custom domain mappings | Share domains across stores using path-based routing |
| Max components per Experience page | **25** (recommended) / **50** (hard) | Page load degradation; Experience Builder may timeout | Break complex pages into fewer, composed components; lazy-load below-the-fold content |
| Max active site versions | **25** per site | Cannot publish new versions until old ones are deactivated | Deactivate unused versions regularly; automate cleanup in CI/CD |
| Session timeout | **Org-level only** (not per-store) | All Experience Cloud sites share the same timeout | Document this limitation; set timeout based on most restrictive store requirement |
| Guest user profile | **One per site** | Cannot differentiate guest access between sections | Use page-level visibility rules and component conditions |

### Store Configuration Limits

| Configuration | Limit | Notes |
|---------------|-------|-------|
| `StoreIntegratedService` registrations per store | **One per service type** (Price, Inventory, Shipment, Tax, CheckoutValidation) | Cannot register multiple implementations per type; use routing logic inside a single class |
| Navigation menu items | **50** per menu | Build custom mega-menu LWC for larger navigation needs |
| CMS content per workspace | **5,000** (recommended) | Performance degrades above this; archive old content |
| SEO-friendly URL rules | **No hard limit** | Test URL generation with large catalogs; duplicates cause 404s |
| Store language support | **One default language** + translations via Translation Workbench | Multi-language store requires translated content for every product, category, and CMS item |

### Store Limit Guidelines

- Plan multi-store architectures carefully — at 100 stores, you hit a hard wall.
- Share catalogs across stores using `WebStoreCatalog` rather than duplicating products.
- Each store requires its own `StoreIntegratedService` registrations for checkout extensions.
- Monitor active site version count — hitting 25 blocks deployments until old versions are cleaned up.
- Guest user profile must be carefully configured per site — over-permissioning is a common security gap.

---

## Product & Catalog Limits

| Limit | Value | Exceeded Behavior | Workaround |
|-------|-------|-------------------|------------|
| Max products per catalog | **10,000,000** | Catalog operations degrade; search becomes unreliable | Paginate; use search index exclusively for discovery; avoid loading full category listings |
| Max categories per catalog | **10,000** | Cannot create additional `ProductCategory` records | Flatten hierarchy; use faceted search for product discovery instead of deep trees |
| Max category depth | **5 levels** | Platform rejects categories at level 6+ | Design 3–4 levels maximum; use search filters for deeper classification |
| Max products per category | **No hard limit** | Performance degrades above ~50K products/category | Limit to 10K products per leaf category; use search for broader categories |
| Max product variations per parent | **No documented hard limit** | Performance degrades above ~250 variations | Keep under 200 variations; split large variant sets into separate parents |
| Max attributes per product attribute set | **100** | Cannot add more attributes to the set | Prioritize high-value attributes; use custom fields on Product2 for overflow |
| Max media per product | **No hard limit** | Performance degrades with many images | Limit to 10 images per product; use CDN for thumbnails; lazy-load galleries |
| Max product search index fields | **30 searchable + 20 filterable** | Additional fields are ignored by Commerce Search | Prioritize high-value fields; combine related fields into single searchable composite |
| Commerce Search reindex time | **5–15 minutes** (varies by catalog size) | Stale search results after product/price updates | Cache-aside pattern; show "recently updated" banner; trigger manual reindex via Connect API |
| Max searchable custom fields | **30** | Fields beyond 30 are not indexed | Audit indexed fields quarterly; remove low-usage fields |
| Max product media file size | **25 MB** per file | Upload rejected | Compress images; use CDN-hosted URLs for large assets |
| Product2 custom field limit | **800** (platform limit) | Cannot add more fields | Use custom objects for extended attributes (e.g., `ProductSpec__c`) |

### Product Variation Limits

| Limit | Value | Notes |
|-------|-------|-------|
| Variation attributes per parent | **3** (recommended) / **5** (practical max) | More attributes = exponential variant count |
| ProductAttributeSetProduct assignments | **No hard limit** | Keep attribute sets focused; reuse across similar product families |
| Product image recommended count | **5–8** per product | Primary, alternates, and lifestyle shots; CDN-hosted for performance |
| Product description max length | **32,000 characters** (Long Text Area limit) | Use CMS managed content for rich content beyond text |
| SKU uniqueness | **Enforced across org** (`StockKeepingUnit` field) | Plan SKU naming conventions before import; collisions block inserts |

### Product Data Quality Thresholds

| Metric | Target | Warning | Critical |
|--------|--------|---------|----------|
| Products without images | < 5% | 5–15% | > 15% |
| Products without description | < 2% | 2–10% | > 10% |
| Products without PricebookEntry | **0%** | Any | Any |
| Products without category | < 1% | 1–5% | > 5% |
| Orphaned ProductCategoryProduct records | **0** | Any | Any |

### Product Limit Guidelines

- Commerce Search is the primary discovery mechanism — treat it as the source of truth for buyers.
- Category trees beyond 3–4 levels create poor UX and hit depth limits. Flatten and use facets.
- Reindex delay means product changes are NOT real-time. Design UX around eventual consistency.
- Monitor SKU uniqueness before bulk imports — duplicate SKUs cause silent failures.
- Track product data quality metrics monthly using scheduled reports.

---

## Pricing Limits

| Limit | Value | Exceeded Behavior | Workaround |
|-------|-------|-------------------|------------|
| Max price books per store | **100** | Cannot associate additional price books via `WebStorePricebook` | Use custom pricing calculator (`CartPricing` extension) for complex pricing beyond 100 tiers |
| Max PricebookEntry records (global) | **No hard limit** | Performance degrades above ~1M entries; bulk operations slow | Partition by active/inactive; archive historical entries; use batch Apex for updates |
| Max promotions per store | **500** | Cannot create additional `Promotion` records | Archive expired promotions; combine overlapping rules into single promotions |
| Max coupons per promotion | **1,000** | Cannot add more `Coupon` records to a promotion | Use unique coupon code patterns with single master coupon; validate via Apex |
| Max coupon redemptions | Configurable per coupon | Coupon becomes invalid after limit reached | Monitor redemptions; auto-deactivate via scheduled job |
| Max promotion qualifiers | **10** per promotion | Cannot add more qualifier conditions | Consolidate qualifier logic; use Apex-based pricing for complex conditions |
| Max promotion targets | **10** per promotion | Cannot add more target products/categories | Use category-level targeting instead of product-level |
| Price book entry currency | Must match price book currency | Mismatched currency entries cause errors | Create separate price books per currency in multi-currency orgs |
| Custom pricing extension timeout | **120 seconds** (but runs synchronously) | Extension is terminated; checkout fails | Cache ERP prices locally; implement fallback to Pricebook; keep callouts under 10s |

### Pricing Calculation Limits

| Calculation Aspect | Limit | Notes |
|--------------------|-------|-------|
| Custom pricing extension CPU time | **10,000 ms** (sync transaction) | Include time for SOQL + callout + DML |
| Price adjustment records per CartItem | **No hard limit** | Multiple promotions create multiple adjustments; performance degrades above ~10 per item |
| Discount percentage precision | **2 decimal places** | Rounding issues can create cent-level discrepancies at scale |
| Price override via CartPricing | **Can set any price** | Audit trail is critical; log all overrides |
| Promotion evaluation order | **Not explicitly configurable** | Use exclusive promotion groups to control which promotion wins |

### Pricing Limit Guidelines

- If you need > 100 pricing tiers, move to a custom `CartPricing` extension.
- Always create a Standard Pricebook entry for every product as fallback.
- Multi-currency requires separate PricebookEntry records per currency — design from day one.
- Archive expired promotions proactively — the 500-per-store limit is reached faster than expected.
- Log all price overrides from custom calculators for audit and dispute resolution.

---

## Cart & Checkout Limits

| Limit | Value | Exceeded Behavior | Workaround |
|-------|-------|-------------------|------------|
| Max cart items per cart | **500** | Connect API rejects additional items; Apex DML may silently truncate | Split into multiple carts; implement CSV quick-order for large orders |
| Max carts per buyer (active) | **No hard limit** (but only 1 active cart per store per user) | Second active cart replaces or conflicts with first | Implement cart merge logic; use `WebCart.Type = 'Wishlist'` for secondary carts |
| Max Connect API calls per transaction | **10** | `System.LimitException` thrown | Batch operations; use Apex DML for bulk cart manipulation instead of Connect API |
| Checkout extension timeout | **120 seconds** per extension | Extension terminated; entire checkout fails | Cache external data; keep each callout under 10s; implement circuit breaker |
| `startCartProcessAsync` execution | **Synchronous** (despite the name) | Blocks until complete; no async benefit | Design all extensions for synchronous execution; do not rely on async patterns |
| Cart validation SOQL limit | **100 queries per transaction** | `System.LimitException` — checkout aborted | Keep validation queries under 50; bulkify; use cached data |
| Cart validation DML limit | **150 DML statements per transaction** | `System.LimitException` — checkout aborted | Batch DML operations; defer non-critical updates to Platform Events |
| CartDeliveryGroup per cart | **No hard limit** | Performance degrades above ~20 groups | Limit delivery groups; consolidate shipping addresses where possible |
| Cart expiration | **Configurable** (default: no auto-expiration) | Stale carts accumulate, impacting storage | Implement scheduled batch to close/delete carts older than N days |
| Checkout session timeout | **Matches org session timeout** | Buyer loses checkout progress | Warn buyers of timeout; save checkout state to custom object for recovery |
| Cart currency change | **Not supported** on existing cart | Items with old currency remain; price mismatch | Delete cart and create new one in correct currency; warn buyer |

### Checkout Extension Transaction Budget

All extensions in a single checkout run share one transaction. Budget your governor limits:

```
Extension Budget Allocation (recommended for 500-item cart):
──────────────────────────────────────────────────────────────
Pricing Extension:    15 SOQL, 20 DML, 2 callouts, 3s CPU
Inventory Extension:  10 SOQL, 10 DML, 1 callout,  2s CPU
Shipping Extension:   10 SOQL, 15 DML, 1 callout,  2s CPU
Tax Extension:         5 SOQL, 10 DML, 1 callout,  1s CPU
Cart Validation:      10 SOQL,  5 DML, 0 callouts, 1s CPU
──────────────────────────────────────────────────────────────
TOTAL:                50 SOQL, 60 DML, 5 callouts, 9s CPU
REMAINING HEADROOM:   50 SOQL, 90 DML, 95 callouts, 1s CPU
```

### Cart & Checkout Limit Guidelines

- The 500 cart item limit is the most common production issue for B2B buyers placing bulk orders.
- Never loop `addToCart` — each call counts against the 10 Connect API limit.
- All checkout extensions share the same transaction context — cumulative governor limits apply across all steps.
- Budget governor limits across extensions — leave at least 30% headroom for platform overhead.
- Implement `Limits` class monitoring at entry and exit of each extension for production diagnostics.

---

## Payment Limits

| Limit | Value | Exceeded Behavior | Workaround |
|-------|-------|-------------------|------------|
| Max payment methods per account | **No platform hard limit** | UI may become unwieldy | Limit displayed methods; allow default selection |
| Authorization hold duration | **Gateway-dependent** (typically 7–30 days) | Authorization expires; capture fails | Reauthorize before capture if order fulfillment is delayed; implement auth-check job |
| Payment gateway callouts per transaction | **1 authorize + 1 capture** (recommended) | Multiple retries risk duplicate charges | Implement idempotency keys; check payment status before retry |
| Tokenization | **Gateway-specific** | Raw card data cannot be stored in Salesforce (PCI) | Always use gateway tokenization; store only token references |
| Refund per original payment | **Cannot exceed original capture amount** | Gateway rejects over-refund | Validate refund amount in Apex before submitting to gateway |
| Payment gateway adapter callout timeout | **120 seconds** | Transaction fails; buyer sees error | Set gateway timeout to 30s max; implement timeout handling with retry |
| Max `PaymentAuthorization` per order | **No hard limit** | Multiple auths for split payment require custom logic | Use `PaymentGroup` for multiple payment methods per order |
| PO payment | **No native support** | No standard PO object or checkout component | Build custom `PurchaseOrder__c` + custom payment LWC component |

### Payment Processing Flow Limits

| Step | Governor Impact | Notes |
|------|----------------|-------|
| Payment gateway adapter instantiation | 1 Apex class load | Adapter class must implement `commercepayments.PaymentGatewayAdapter` |
| Authorization request | 1 callout + 1–2 DML | Creates `PaymentAuthorization` record |
| Capture request | 1 callout + 1–2 DML | Creates `Payment` record linked to authorization |
| Void/Refund request | 1 callout + 1–2 DML | Creates `Refund` record; gateway must support it |
| Payment status check | 1 callout | Use for timeout recovery and reconciliation |
| Tokenization | 1 callout (typically in authorization) | Store token in `PaymentMethod` |

### Payment Limit Guidelines

- Never store raw card data — use tokenization via the payment gateway.
- Implement idempotency keys to prevent duplicate charges on gateway timeouts.
- Authorization hold expiry is the #1 cause of failed captures in delayed-fulfillment scenarios.
- Budget 2–4 callouts for the payment step (auth, capture, status check).
- Implement scheduled jobs to check authorization expiry dates and alert operations.

---

## Order Limits

| Limit | Value | Exceeded Behavior | Workaround |
|-------|-------|-------------------|------------|
| Cart-to-order transaction | **Single transaction** — all governor limits apply | `LimitException` if cart has many items with complex logic | Minimize DML; defer post-order actions to Platform Events |
| Max OrderItems per Order | **No hard limit** | Performance degrades above ~500 items (mirrors cart limit) | Split large orders; implement order batching |
| Order status transitions | **Restricted paths** — cannot skip states | Status update rejected | Follow defined state machine; use Flow for status management |
| Order amendment | **No native support** | Cannot modify order after creation | Cancel + re-create; or implement custom amendment logic with `OrderAction` |
| OrderDeliveryGroup per order | **Mirrors CartDeliveryGroup** | Created automatically from cart | Manage at cart level; modify after order creation with caution |
| Order summary for OMS | **Requires Salesforce Order Management license** | `OrderSummary` object not available without OMS | Use standard `Order` with custom status tracking if no OMS license |
| Post-order callout | **Same transaction as cart-to-order** | Callout limits shared with conversion logic | Use Platform Events to trigger async post-order integrations |

### Cart-to-Order Conversion Budget

The conversion creates multiple records in one transaction:

```
Records created during cart-to-order (500-item cart example):
─────────────────────────────────────────────────────
1 × Order record                      =   1 DML row
500 × OrderItem records               = 500 DML rows
1–5 × OrderDeliveryGroup records      =   5 DML rows
1–5 × OrderDeliveryGroupMethod        =   5 DML rows
1 × PaymentAuthorization update       =   1 DML row
1 × WebCart status update             =   1 DML row
─────────────────────────────────────────────────────
TOTAL:                                ≈ 513 DML rows
DML ROW LIMIT:                        10,000
REMAINING:                            9,487
```

The DML row count is usually safe, but DML statement count (150 limit) can be problematic if each OrderItem requires a separate DML operation due to custom logic.

### Order Limit Guidelines

- The cart-to-order conversion is the most governor-limit sensitive operation in B2B Commerce.
- Always defer ERP sync, email notifications, and inventory updates to Platform Events.
- Design order status transitions as a state machine — document valid transitions explicitly.
- Test cart-to-order with 500 items to validate DML row and statement counts.
- Monitor `Limits.getDmlRows()` during conversion — approaching 10K means you need to split orders.

---

## Integration Limits

| Limit | Value | Exceeded Behavior | Workaround |
|-------|-------|-------------------|------------|
| Callouts per transaction (synchronous) | **100** | `System.CalloutException` | Batch callouts; consolidate into fewer requests; use composite API |
| Callouts per transaction (within a trigger/checkout) | **10** (practical — checkout extensions share the limit) | Callout rejected | Cache results; minimize external calls during checkout |
| HTTP request body size | **6 MB** (sync) / **12 MB** (async) | Request rejected | Paginate large payloads; compress with gzip; use Bulk API for large datasets |
| HTTP response body size | **6 MB** (sync) / **12 MB** (async) | Response truncated or rejected | Paginate responses; use streaming for large result sets |
| Callout timeout | **120 seconds** max per callout | `System.CalloutException` | Set realistic timeouts (10–30s); implement circuit breaker pattern |
| Named Credential per org | **No hard limit** | Metadata deployment limits may apply | Group related endpoints under one Named Credential with path variations |
| Platform Event publish limit | **150 per transaction** | Events beyond limit are dropped | Batch event data; use fewer, richer events; consider CDC for standard objects |
| CDC entity limit per org | **5** (default) / **up to 100** (configurable) | Cannot enable CDC on additional objects | Prioritize high-value objects; use triggers + Platform Events as alternative |
| External Service limit | **No hard limit** | Metadata complexity increases | Group related operations under one External Service definition |
| Bulk API batch size | **10,000 records** per batch | Batch rejected | Chunk data into 10K batches; use Bulk API 2.0 for automatic chunking |
| Streaming API concurrent subscriptions | **50** per user (Enterprise) | Subscription rejected | Share subscriptions across components; use empApi efficiently |

### Integration Callout Budgeting

```
Typical B2B checkout callout allocation:
──────────────────────────────────────────
Pricing (ERP price check):      2 callouts
Inventory (ERP stock check):    1 callout
Shipping (carrier rate API):    1 callout
Tax (Avalara/Vertex):           1 callout
Payment (gateway auth):         1 callout
──────────────────────────────────────────
TOTAL:                          6 callouts
LIMIT (sync transaction):      100 callouts
REMAINING:                      94 callouts
```

The practical limit is lower because checkout extensions run synchronously and share the total callout time limit of 120 seconds.

### Named Credential Best Practices for B2B

| Pattern | When to Use |
|---------|------------|
| Named Credential per external system | ERP, tax engine, shipping carrier, payment gateway |
| Per-user Named Credential | When external system requires user-level auth |
| Custom Header Named Credential | API key-based auth with custom headers |
| OAuth Named Credential | Modern REST APIs with token refresh |

### Integration Limit Guidelines

- Checkout extensions share the same callout pool — design each extension to use 1–2 callouts max.
- Always implement circuit breaker and fallback patterns for external system calls.
- Platform Events are fire-and-forget — implement acknowledgment pattern for critical integrations.
- Use Named Credentials for every external callout — never hardcode endpoints or credentials.
- Monitor CDC replay ID gaps — missing events require full sync reconciliation.

---

## User & Access Limits

| Limit | Value | Exceeded Behavior | Workaround |
|-------|-------|-------------------|------------|
| Community user licenses | **Per contract** (varies by edition) | Cannot create additional community users | Monitor license usage; implement self-service deactivation; contact Salesforce for additional licenses |
| Guest user capabilities | **Browse only** — no cart, checkout, or buyer prices | Guest attempts to add-to-cart are rejected | Login wall before cart actions; implement guest browsing with recently-viewed cookies |
| Sharing rules per object | **300** (criteria-based) | Cannot create additional sharing rules | Use Apex managed sharing; consolidate rules |
| Permission sets per user | **1,000** | Assignment fails | Consolidate permission sets; use permission set groups |
| Permission set groups per org | **No hard limit** | Metadata deployment limits apply | Keep permission set groups focused; avoid excessive nesting |
| Max buyer accounts per buyer group | **No hard limit** | Performance degrades at very large scales | Partition buyer groups by region/tier; keep under 10K accounts per group |
| Self-registration custom fields | **Limited to mapped fields** | Additional fields require custom Apex | Build custom registration LWC with Apex controller |
| External identity license | **Limited features** | No access to standard CRM objects | Use Customer Community Plus for full B2B Commerce access |

### Community License Types for B2B Commerce

| License Type | B2B Commerce Support | Key Limitations |
|-------------|---------------------|-----------------|
| Customer Community | **Basic** | No report access; limited object access; sharing model restrictions |
| Customer Community Plus | **Full** | Includes reports, dashboards, and standard object access |
| External Identity | **Not recommended** | No access to standard CRM objects needed by B2B Commerce |
| Partner Community | **Possible** | Designed for partners, not buyers; overpriced for buyer-only use |

### Sharing Model Considerations for B2B

| Object | Default Sharing | B2B Recommendation |
|--------|----------------|-------------------|
| Product2 | Public Read | Appropriate — products are visible via entitlement policies |
| Pricebook2 | Use | Restrict via `BuyerGroupPricebook` assignment, not sharing rules |
| WebCart | Private | Correct — each buyer sees only their own cart |
| Order | Private | Correct — buyer sees own orders; account-based sharing for team ordering |
| Account | Private with sharing rules | Use Apex managed sharing for complex buyer hierarchies |

### User & Access Limit Guidelines

- Guest user restrictions are the most common source of buyer confusion — design clear login prompts.
- Monitor community license utilization monthly — over-provisioning is wasteful, under-provisioning blocks buyers.
- Use permission set groups (not individual sets) for B2B Commerce buyer permissions.
- Choose Customer Community Plus license for full B2B Commerce feature access.
- Implement Apex managed sharing when buyer group structures exceed the 300 sharing rule limit.

---

## Search Limits

| Limit | Value | Exceeded Behavior | Workaround |
|-------|-------|-------------------|------------|
| Max facets displayed | **10** per search result page | Additional facets hidden from buyer | Choose top 10 facets by business value; build custom "show more" LWC |
| Max searchable fields | **30** | Additional fields not indexed | Audit quarterly; remove low-value fields; use composite fields |
| Max filterable fields | **20** | Additional fields not available for filtering | Prioritize by buyer usage patterns |
| Search synonym sets | **No documented hard limit** | Performance degrades with excessive synonyms | Keep synonym sets focused; review quarterly for relevance |
| Stop word list | **Platform-managed** | Cannot customize stop words extensively | Use synonym sets as alternative; build custom pre-processing |
| Search term max length | **100 characters** | Query truncated | Validate input length in search LWC |
| Search reindex trigger | **Manual** via Connect API or automatic on data change | Stale results during reindex window | Call `ConnectApi.CommerceSearch.rebuildSearchIndex()` after bulk updates |
| Search boost rules | **No hard limit** | Complex boost rules degrade search performance | Limit to 5–10 boost rules; test query performance after changes |

### Search Index Configuration Reference

| Configuration | How to Set | Notes |
|---------------|-----------|-------|
| Add searchable field | Setup > Commerce Search > Search Index | Consumes one of 30 searchable slots |
| Add filterable field | Setup > Commerce Search > Search Index | Consumes one of 20 filterable slots |
| Configure facets | Setup > Commerce Search > Search Results | Max 10 displayed; order matters for UX |
| Add synonyms | Setup > Commerce Search > Synonyms | Bidirectional or one-way; effective after reindex |
| Trigger manual reindex | `ConnectApi.CommerceSearch.rebuildSearchIndex(webStoreId)` | Takes 5–15 min depending on catalog size |
| Monitor index status | Commerce Diagnostics dashboard | Check for stale index warnings |

### Search Performance Benchmarks

| Catalog Size | Typical Search Latency | Reindex Duration | Notes |
|-------------|----------------------|------------------|-------|
| < 10K products | < 200ms | 1–2 min | Most responsive range |
| 10K–100K products | 200–500ms | 3–5 min | Acceptable for most B2B stores |
| 100K–500K products | 500ms–1s | 5–10 min | Consider search-first UX |
| 500K–1M products | 1–2s | 10–15 min | Requires optimized index fields |
| > 1M products | > 2s (risk of timeout) | 15+ min | Use pagination aggressively; reduce indexed fields |

### Search Limit Guidelines

- The 10-facet display limit is a UX design constraint — choose facets that drive the most conversions.
- Search is eventually consistent — never assume instant reflection of product/price changes.
- Trigger manual reindex after bulk product imports to minimize the stale data window.
- Monitor search latency with Commerce Diagnostics — degradation above 1s requires index optimization.
- Audit indexed fields quarterly — unused fields waste index capacity and slow reindex.

---

## Metadata & Deployment Limits

| Limit | Value | Notes |
|-------|-------|-------|
| Metadata API deploy size | **39 MB** (compressed zip) | Split large deployments; use delta/incremental deploys |
| Apex class size | **1 MB** per class | Break monolithic classes into service/selector/domain layers |
| Apex total code size | **6 MB** per org (uncompiled) | Monitor with `sfdx force:limits:api:display` |
| LWC bundle file count | **No hard limit** | Keep components focused; avoid monolithic bundles |
| LWC JavaScript file size | **128 KB** per file | Use lazy loading for large libraries |
| Custom object limit | **2,000** per org | Plan custom object usage; share objects across features |
| Custom field limit per object | **800** | Use custom objects for attribute overflow |
| Validation rule limit per object | **500** | Consolidate rules where possible |
| Flow limit per org | **No hard limit** | Version management becomes critical above ~200 flows |
| Process Builder limit | **Deprecated** — migrate to Flow | Use Record-Triggered Flows instead |

---

## Performance (Governor) Limits

These are standard Apex governor limits but are critical in B2B Commerce because checkout
extensions, cart validation, and order creation all share the same transaction context.

| Limit | Synchronous | Asynchronous | Impact in B2B |
|-------|-------------|-------------|---------------|
| SOQL queries | **100** | **200** | Cart validation + checkout extensions share this pool |
| SOQL rows returned | **50,000** | **50,000** | Large cart queries can exhaust this quickly |
| DML statements | **150** | **150** | Cart-to-order with many items approaches this limit |
| DML rows | **10,000** | **10,000** | Bulk order creation can exceed this |
| CPU time | **10,000 ms** | **60,000 ms** | Complex pricing/tax calculations can exceed sync limit |
| Heap size | **6 MB** | **12 MB** | Large cart payloads or external API responses fill heap |
| Callouts | **100** | **100** | Checkout extensions share the callout pool |
| Callout timeout (total) | **120 seconds** | **120 seconds** | Sum of all callout durations in transaction |
| Future calls | **50** | N/A | Use Platform Events instead for post-order processing |
| Queueable jobs | **50** | **50** | Use for async processing but monitor chain depth |
| Describe calls | **100** | **100** | Avoid dynamic describes in loops; cache results |
| Email invocations | **10** | **10** | Use Platform Events to trigger emails outside checkout transaction |

### B2B-Specific Governor Limit Thresholds

| Scenario | Safe Threshold | Warning Zone | Danger Zone |
|----------|---------------|-------------|-------------|
| Checkout with all extensions | < 50 SOQL, < 80 DML | 50–80 SOQL, 80–120 DML | > 80 SOQL, > 120 DML |
| Add to cart (bulk) | 1–5 Connect API calls | 5–8 calls | 8–10 calls |
| Cart validation | < 30 SOQL | 30–50 SOQL | > 50 SOQL |
| Pricing extension with ERP callout | Callout < 10s | 10–30s | > 30s |
| Order creation from 200+ item cart | < 100 DML rows | 100–500 rows | > 500 rows |
| Post-order ERP sync | 0 sync callouts (use Platform Events) | 1 sync callout | > 1 sync callout |

### Platform Cache Limits

| Cache Type | Default Capacity | B2B Usage |
|-----------|-----------------|-----------|
| Org Cache | **10 MB** (default partition) | Configuration, category trees, tax rates, shipping rules |
| Session Cache | **10 MB** (default partition) | Buyer-specific pricing, entitled products, cart state |
| Cache TTL max | **48 hours** | Use shorter TTL for frequently changing data (prices: 5 min) |
| Cache key max length | **50 characters** | Namespace + partition + key; plan key naming carefully |
| Cached value max size | **100 KB** per entry | Break large objects into smaller cached segments |

### Governor Limit Monitoring Pattern

```apex
public class LimitMonitor {
    public static void logCheckpoint(String extensionName, String checkpoint) {
        System.debug(LoggingLevel.INFO,
            extensionName + ' [' + checkpoint + '] ' +
            'SOQL=' + Limits.getQueries() + '/' + Limits.getLimitQueries() +
            ' DML=' + Limits.getDmlStatements() + '/' + Limits.getLimitDmlStatements() +
            ' CPU=' + Limits.getCpuTime() + '/' + Limits.getLimitCpuTime() +
            ' Heap=' + Limits.getHeapSize() + '/' + Limits.getLimitHeapSize() +
            ' Callouts=' + Limits.getCallouts() + '/' + Limits.getLimitCallouts()
        );
    }
}
```

### Performance Limit Guidelines

- Monitor governor limits with `Limits` class in every checkout extension.
- Log `Limits.getQueries()` and `Limits.getDmlStatements()` at extension entry and exit.
- Design for the worst case: 500-item cart, multi-currency, with all extensions active.
- Use Platform Cache (`Cache.Org` or `Cache.Session`) to reduce SOQL in hot paths.
- Set up email alerts for batch jobs that consistently use > 80% of any governor limit.
- Review debug logs weekly for checkout transactions approaching threshold zones.

---

## API Rate Limits

| API | Limit | Per | Notes |
|-----|-------|-----|-------|
| REST API | **100,000** requests/24hr (Enterprise) | Org | Shared across all integrations; monitor via `sfdx force:limits:api:display` |
| Bulk API 2.0 | **15,000** batches/24hr | Org | Each batch processes up to 10K records |
| Streaming API (PushTopic) | **50** concurrent subscriptions | User | Shared with empApi in LWC |
| Platform Events (publish) | **150** per transaction | Transaction | Batch event payloads to stay under limit |
| Platform Events (delivery) | **100,000** per hour | Org | Monitor with Event Bus metrics |
| Connect API | **10** per transaction | Transaction | Critical for cart operations; use DML alternatives |
| Metadata API | **10** concurrent deployments | Org | Queue deployments in CI/CD pipeline |
| CommerceSearch API | Rate-limited by org type | Org | Monitor for 429 errors during peak traffic |

### API Rate Limit Guidelines

- Monitor daily API usage via Setup > System Overview or `Limits` REST endpoint.
- Reserve at least 20% of daily API capacity for ad-hoc operations and monitoring.
- Use Bulk API 2.0 for any operation exceeding 200 records.
- Implement exponential backoff for 429 (Too Many Requests) responses.

---

## Composite Limit Reference

This table shows how multiple limits interact in common B2B Commerce scenarios.

| Scenario | SOQL | DML | Callouts | CPU | Heap | Risk Level |
|----------|------|-----|----------|-----|------|------------|
| Simple checkout (10 items, no external calls) | ~20 | ~30 | 0 | ~2s | ~1 MB | Low |
| Standard checkout (50 items, tax + shipping callout) | ~40 | ~70 | 2 | ~5s | ~2 MB | Medium |
| Complex checkout (200 items, ERP pricing + tax + shipping) | ~70 | ~120 | 4 | ~8s | ~4 MB | High |
| Bulk checkout (500 items, all extensions active) | ~90 | ~145 | 5 | ~9.5s | ~5.5 MB | Critical |
| Cart-to-order (500 items with post-order trigger) | ~95 | ~148 | 5+ | ~10s | ~6 MB | DANGER |

Governor limits are cumulative across all code executing in the transaction — triggers, flows,
validation rules, and checkout extensions all contribute to the same pool.
