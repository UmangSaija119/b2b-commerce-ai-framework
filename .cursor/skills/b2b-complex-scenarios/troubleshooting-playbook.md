# B2B Commerce Troubleshooting Playbook

## Troubleshooting Methodology

Follow this structured process for every production issue. Never skip steps.

```
1. OBSERVE    → Gather symptoms, error messages, affected users, timestamps
2. HYPOTHESIZE → Form 2-3 possible root causes based on observations
3. TEST       → Run diagnostic queries and check debug logs to validate/eliminate hypotheses
4. FIX        → Apply the targeted fix for the confirmed root cause
5. VERIFY     → Confirm the fix resolves the issue without side effects
6. DOCUMENT   → Record root cause, fix, and prevention measures
```

### Diagnostic Toolkit

Before investigating, enable these:

| Tool | How to Enable | What It Shows |
|---|---|---|
| Debug Logs | Setup > Debug Logs > New | Apex execution, SOQL, DML, callouts |
| Commerce Diagnostics | Setup > Commerce Diagnostics | Store health, extension errors |
| Event Monitor | Setup > Event Monitoring | Login history, API usage, performance |
| Query Plan | Developer Console > Query Plan | SOQL selectivity and index usage |
| Platform Event Monitor | Setup > Platform Events | Event publish/subscribe status |

---

## Category: Store & Access Issues

### Issue: Store Not Loading / Blank Page

**Symptoms**: Buyer navigates to store URL; page is blank or shows generic error.

**Diagnostic Steps**:

1. Check Experience Site status:

```sql
SELECT Id, Name, Status, UrlPathPrefix
FROM Site
WHERE Name LIKE '%StoreName%'
WITH SECURITY_ENFORCED
```

2. Check WebStore status:

```sql
SELECT Id, Name, Type, PricingStrategy, DefaultTaxLocaleType
FROM WebStore
WHERE Name = 'Your Store Name'
WITH SECURITY_ENFORCED
```

3. Verify site is published in Experience Builder (Setup > All Sites > check Status = Active).

**Root Cause Patterns**:
- Experience Site not published or set to Inactive
- Custom domain DNS not propagated
- CSP Trusted Sites missing for external resources (fonts, scripts)
- LWC component JavaScript error preventing render

**Fix**: Publish the site from Experience Builder. Check browser console for JS errors.
If CSP error, add the domain to Setup > CSP Trusted Sites.

**Prevention**: Include site publish verification in deployment checklists.

---

### Issue: Buyer Can't See Products

**Symptoms**: Buyer logs in, search returns empty, category pages show no products.

**Diagnostic Steps**:

1. Verify buyer account is in a BuyerGroup linked to the store:

```sql
SELECT bgm.BuyerId, bg.Name, wsbg.WebStoreId
FROM BuyerGroupMember bgm
JOIN BuyerGroup bg ON bg.Id = bgm.BuyerGroupId
JOIN WebStoreBuyerGroup wsbg ON wsbg.BuyerGroupId = bg.Id
WHERE bgm.BuyerId = ':accountId'
WITH SECURITY_ENFORCED
```

> In Apex, use separate queries:

```apex
Set<Id> buyerGroupIds = new Set<Id>();
for (BuyerGroupMember bgm : [
    SELECT BuyerGroupId FROM BuyerGroupMember
    WHERE BuyerId = :accountId
    WITH SECURITY_ENFORCED
]) {
    buyerGroupIds.add(bgm.BuyerGroupId);
}

List<WebStoreBuyerGroup> storeLinks = [
    SELECT WebStoreId, BuyerGroupId
    FROM WebStoreBuyerGroup
    WHERE BuyerGroupId IN :buyerGroupIds
    WITH SECURITY_ENFORCED
];
```

2. Check entitlement policy covers the products:

```sql
SELECT Id, Name, IsActive, CanViewProduct, CanViewPrice
FROM CommerceEntitlementPolicy
WHERE IsActive = true
WITH SECURITY_ENFORCED
```

3. Check products are in the store's catalog:

```sql
SELECT pcp.ProductId, pcp.ProductCategoryId, pc.CatalogId
FROM ProductCategoryProduct pcp
JOIN ProductCategory pc ON pc.Id = pcp.ProductCategoryId
WHERE pc.CatalogId IN (
    SELECT ProductCatalogId FROM WebStoreCatalog
    WHERE SalesStoreId = ':webStoreId'
)
WITH SECURITY_ENFORCED
```

**Root Cause Patterns**:
- Account not added to any BuyerGroup
- BuyerGroup not linked to WebStore via WebStoreBuyerGroup
- CommerceEntitlementPolicy inactive or missing product assignments
- Products not in the store's catalog
- Product2.IsActive = false
- Search index not yet rebuilt after product changes

**Fix**: Create missing junction records (BuyerGroupMember, WebStoreBuyerGroup,
CommerceEntitlementProduct). Rebuild search index.

**Prevention**: Automate buyer provisioning with Flow; include entitlement
validation in product import scripts.

---

### Issue: Price Unavailable on PDP (logged-in buyer)

**Symptoms**: Product detail shows **Price Unavailable**; Add to Cart disabled; buyer is logged in and entitled to the product.

**Diagnostic Steps**:

1. Confirm **`PricebookEntry`** exists on the **Standard List** (or buyer-group) book for the SKU — not only on a differently named custom book.
2. List every price book on the WebStore and compare **`PricebookEntry`** counts per book:

```sql
SELECT Pricebook2Id, COUNT(Id) cnt
FROM PricebookEntry
WHERE IsActive = true
AND Pricebook2Id IN (
    SELECT Pricebook2Id FROM WebStorePricebook WHERE WebStoreId = ':webStoreId'
)
GROUP BY Pricebook2Id
```

3. If **`WebStore.PricingStrategy`** is **`LowestPrice`** and one linked book has far fewer rows, that gap often causes **Price Unavailable** for SKUs missing on the sparse book.

**Root Cause Patterns**:

- Extra **`WebStorePricebook`** row for a legacy/sparse price book (common after linking **all** org custom books to the store).
- **Mismatched** product Id casing in URLs is rare; verify with SOQL on **`Product2`** by SKU.

**Fix**: Remove sparse books from **`WebStorePricebook`** or backfill entries; run store sync (this repo: **`AstoundB2BStoreCreator.linkPricebooksToStore`** / `project/scripts/sync-webstore-pricebooks-lowestprice.apex`). Rebuild Commerce Search if needed.

**Prevention**: Only attach price books that share full catalog coverage with List/Premium (or buyer-group books). Documented in `project/docs/b2b-storefront-no-prices.md`.

---

### Issue: Guest User Errors

**Symptoms**: Unauthenticated users see 403 errors or broken pages.

**Diagnostic Steps**:

1. Verify guest user profile has access to required objects and LWC components.
2. Check Experience Site > Administration > General > Guest User profile permissions.
3. Review Apex classes — guest context has no Account, so code assuming an Account throws NPE.

**Root Cause Patterns**:
- Apex code calls `[SELECT ... FROM BuyerGroupMember WHERE BuyerId = :accountId]`
  with null accountId
- LWC wire adapters that require authenticated context used on guest-visible pages
- Object permissions not granted on guest user profile

**Fix**: Add null checks for account/user context in Apex. Restrict cart/checkout
components to authenticated pages only.

**Prevention**: Test all storefront pages in guest mode during QA.

---

### Issue: Experience Builder Publish Failures

**Symptoms**: Clicking "Publish" in Experience Builder fails with a generic error.

**Diagnostic Steps**:
1. Check Setup > Deploy > Deployment Status for failed deployments.
2. Review debug logs for the admin user during publish.
3. Check for LWC compilation errors in the component bundle.

**Root Cause Patterns**:
- LWC component has JavaScript syntax errors
- Referenced Apex class has compilation errors
- Custom component references a deleted or renamed component
- Page count exceeds 500-page limit

**Fix**: Resolve the compilation error in the referenced component or Apex class.
Remove references to deleted components.

**Prevention**: Validate LWC and Apex compilation before publishing.

---

## Category: Product & Search Issues

### Issue: Products Missing from Search

**Symptoms**: Product exists in the catalog but does not appear in storefront search.

**Diagnostic Steps**:

1. Check product is active and in the catalog:

```sql
SELECT Id, Name, IsActive, StockKeepingUnit
FROM Product2
WHERE Id = ':productId'
WITH SECURITY_ENFORCED
```

2. Check product is in the store's catalog:

```sql
SELECT Id FROM ProductCategoryProduct
WHERE ProductId = ':productId'
  AND ProductCategoryId IN (
      SELECT Id FROM ProductCategory
      WHERE CatalogId IN (
          SELECT ProductCatalogId FROM WebStoreCatalog
          WHERE SalesStoreId = ':webStoreId'
      )
  )
WITH SECURITY_ENFORCED
```

3. Check entitlement:

```sql
SELECT Id FROM CommerceEntitlementProduct
WHERE ProductId = ':productId'
  AND PolicyId IN (
      SELECT Id FROM CommerceEntitlementPolicy WHERE IsActive = true
  )
WITH SECURITY_ENFORCED
```

4. Check search index status: Setup > Commerce > Search > verify last reindex time.

**Root Cause Patterns**:
- Product not assigned to a category in the store's catalog
- Product not in any active entitlement policy
- Search index stale (5-15 min delay after changes)
- Product2.IsActive = false
- Missing PricebookEntry (some configurations require a price for search visibility)

**Fix**: Add product to catalog category and entitlement policy. Trigger manual
reindex via Setup > Commerce Search.

**Prevention**: Include search index rebuild in product import automation.

---

### Issue: Facets Not Working

**Symptoms**: Facet filters show on the search page but return zero results or
don't filter correctly.

**Diagnostic Steps**:
1. Verify facet fields are marked as "Filterable" in Commerce Search configuration.
2. Check that product records have values in the faceted fields.
3. Confirm the search index has been rebuilt since the field was added.

**Root Cause Patterns**:
- Field added as filterable but index not rebuilt
- Field values are null on most products
- Custom field not included in the 20 filterable field limit

**Fix**: Rebuild the search index. Ensure products have values in faceted fields.

**Prevention**: Plan filterable fields before launch; stay within the 20-field limit.

---

### Issue: Product Images Not Displaying

**Symptoms**: Product detail or listing pages show broken image icons.

**Diagnostic Steps**:

```sql
SELECT Id, ElectronicMediaId, ProductId, ElectronicMediaGroup.Name
FROM ProductMedia
WHERE ProductId = ':productId'
WITH SECURITY_ENFORCED
```

**Root Cause Patterns**:
- No `ProductMedia` record linking the product to a `ManagedContentVersion`
- Image URL expired or pointing to an inaccessible CDN
- CSP Trusted Sites missing for external image domains
- Guest user profile lacks access to `ProductMedia` or content objects

**Fix**: Create `ProductMedia` records. Add image domains to CSP Trusted Sites.
Grant guest profile access to content objects.

---

## Category: Pricing Issues

### Issue: Wrong Price Displayed

**Symptoms**: Buyer sees a different price than expected on product page or in cart.

**Diagnostic Steps**:

1. Check which price book entries exist for the product:

```sql
SELECT Id, UnitPrice, Pricebook2.Name, Pricebook2Id, CurrencyIsoCode, IsActive
FROM PricebookEntry
WHERE Product2Id = ':productId'
  AND IsActive = true
WITH SECURITY_ENFORCED
```

2. Check which price books are linked to the buyer's group:

```sql
SELECT Pricebook2Id, Pricebook2.Name, BuyerGroupId
FROM BuyerGroupPricebook
WHERE BuyerGroupId IN (
    SELECT BuyerGroupId FROM BuyerGroupMember WHERE BuyerId = ':accountId'
)
WITH SECURITY_ENFORCED
```

3. Check which price books are linked to the store:

```sql
SELECT Pricebook2Id, Pricebook2.Name, WebStoreId
FROM WebStorePricebook
WHERE WebStoreId = ':webStoreId'
WITH SECURITY_ENFORCED
```

**Root Cause Patterns**:
- Buyer entitled to multiple price books; lowest-price logic picking unexpected PB
- BuyerGroupPricebook missing for the contract price book
- Standard PricebookEntry price being used as fallback
- Custom pricing extension has a bug
- Multi-currency: entry exists but not in the buyer's currency

**Fix**: Verify all junction records. Check custom pricing extension logic. Ensure
PricebookEntry exists in the correct currency.

---

### Issue: "No Price Available" Error

**Symptoms**: Product page or cart shows "No price available" or price is blank.

**Diagnostic Steps**:

1. Verify a PricebookEntry exists in the Standard Price Book:

```sql
SELECT Id, UnitPrice FROM PricebookEntry
WHERE Product2Id = ':productId'
  AND Pricebook2.IsStandard = true
  AND IsActive = true
WITH SECURITY_ENFORCED
```

2. Verify the store has at least one WebStorePricebook with a matching entry.

3. Check `CommerceEntitlementPolicy.CanViewPrice` = true for the buyer's policy.

**Root Cause Patterns**:
- No Standard PricebookEntry for the product (required even if custom PB is used)
- No PricebookEntry in any price book linked to the store
- Entitlement policy has `CanViewPrice = false`
- Multi-currency mismatch: buyer's currency has no PricebookEntry

**Fix**: Create the missing PricebookEntry in the Standard and/or store price book.

---

### Issue: Promotion Not Applying

**Symptoms**: Buyer adds qualifying products but discount does not appear on cart.

**Diagnostic Steps**:

```sql
SELECT Id, Name, IsActive, StartDate, EndDate, DiscountType, DiscountAmount
FROM Promotion
WHERE IsActive = true
  AND StartDate <= TODAY
  AND EndDate >= TODAY
WITH SECURITY_ENFORCED
```

**Root Cause Patterns**:
- Promotion date range expired or not yet started
- Promotion inactive
- Promotion qualifier not met (minimum quantity, specific products)
- Promotion not associated with the buyer's entitlement/buyer group
- Cart cache showing stale totals (buyer needs to refresh)

**Fix**: Verify promotion dates, qualifier criteria, and buyer group association.
Refresh cart.

---

## Category: Cart & Checkout Issues

### Issue: Add to Cart Failures

**Symptoms**: Buyer clicks "Add to Cart" and receives an error or nothing happens.

**Diagnostic Steps**:
1. Check browser console for JavaScript errors in the LWC component.
2. Check debug logs for the buyer user — look for Apex exceptions.
3. Verify the Connect API call payload.

**Root Cause Patterns**:
- Product not entitled to the buyer (no BuyerGroupMember / Entitlement)
- Cart already at 500-item limit
- No active PricebookEntry for the product in the store
- Connect API daily limit reached
- Custom cart validation Apex throwing an exception

**Fix**: Based on root cause — add entitlement, clear old cart items, or fix
the validation Apex.

---

### Issue: Checkout Hangs or Times Out

**Symptoms**: Buyer clicks "Checkout" and the page hangs, eventually times out.

**Diagnostic Steps**:
1. Check debug logs for long-running Apex — filter for `LIMIT_USAGE_FOR_NS`.
2. Look for callout timeouts in checkout extensions.
3. Check `StoreIntegratedService` registrations:

```sql
SELECT Id, Integration, ServiceProviderType, StoreId
FROM StoreIntegratedService
WHERE StoreId = ':webStoreId'
WITH SECURITY_ENFORCED
```

**Root Cause Patterns**:
- Shipping or tax extension making a slow external callout (> 30s)
- SOQL queries in loops within an extension (hitting 100-query limit)
- Inventory validation calling ERP synchronously for each line item
- Extension throws unhandled exception, causing retry loops

**Fix**: Optimize the slow extension. Add callout timeouts (< 10s). Bulkify
SOQL queries. Add try-catch with clear error messages.

**Prevention**: Load test checkout with 200+ cart items before go-live.

---

### Issue: Checkout Extension Errors

**Symptoms**: Checkout fails at a specific step (pricing, inventory, shipping, tax)
with a generic error message.

**Diagnostic Steps**:
1. Check debug logs filtered for the extension class name.
2. Look for `sfdc_checkout.IntegrationStatus.Status.FAILED` returns.
3. Check for DML exceptions, callout exceptions, or null pointer exceptions.

**Root Cause Patterns**:
- Extension class not handling null values (e.g., null CartDeliveryGroup)
- Extension not bulkified — fails when cart has many items
- External callout returns unexpected response format
- Missing CRUD/FLS enforcement causing security exception

**Fix**: Add null checks, bulkify operations, validate callout responses,
enforce CRUD/FLS.

---

### Issue: Cart-to-Order Conversion Failures

**Symptoms**: Checkout completes payment but order is not created. Cart status
may be stuck in `Processing` or move to `PendingDelete`.

**Diagnostic Steps**:

1. Check cart status:

```sql
SELECT Id, Status, Name, TotalAmount, OwnerId
FROM WebCart
WHERE Id = ':cartId'
WITH SECURITY_ENFORCED
```

2. Check for orders created from this cart:

```sql
SELECT Id, OrderNumber, Status, TotalAmount
FROM Order
WHERE OriginalOrderId = ':cartId'
   OR Cart__c = ':cartId'
WITH SECURITY_ENFORCED
```

3. Check debug logs for DML exceptions during order creation.

**Root Cause Patterns**:
- Governor limit exceeded during conversion (too many DML operations)
- Required field on Order or OrderItem not populated
- Validation rule on Order blocking creation
- Trigger on Order throwing exception
- OrderDeliveryGroup missing required shipping fields

**Fix**: Identify the specific DML or validation error from logs. Fix the
root cause (reduce DML, populate required fields, adjust validation rules).

**Prevention**: Test conversion with maximum cart size (500 items).

---

## Category: Payment Issues

### Issue: Payment Authorization Failures

**Symptoms**: Buyer enters payment details but authorization fails.

**Diagnostic Steps**:
1. Check debug logs for the `PaymentGatewayAdapter` class.
2. Look for callout response codes from the payment gateway.
3. Check Named Credential configuration for the gateway.

**Root Cause Patterns**:
- Named Credential expired or misconfigured
- Payment gateway sandbox/production mismatch
- Card details invalid (in test: using real card in sandbox)
- Gateway-side daily limit reached
- Apex adapter not handling gateway error responses

**Fix**: Verify Named Credential, gateway environment, and adapter error handling.

---

### Issue: Duplicate Charges

**Symptoms**: Buyer is charged twice for the same order.

**Diagnostic Steps**:

```sql
SELECT Id, Amount, Status, GatewayRefNumber, PaymentMethodId
FROM PaymentAuthorization
WHERE OrderPaymentSummaryId IN (
    SELECT Id FROM OrderPaymentSummary WHERE OrderSummaryId = ':orderSummaryId'
)
WITH SECURITY_ENFORCED
```

**Root Cause Patterns**:
- Retry logic in payment adapter authorizing twice
- Buyer clicked "Pay" multiple times (no UI debounce)
- Cart-to-order conversion ran twice due to timeout retry

**Fix**: Implement idempotency keys in the payment adapter. Add UI debounce
to the payment button. Use the gateway's idempotency header.

**Prevention**: Always send an idempotency key with payment requests.

---

## Category: Integration Issues

### Issue: Order Not Syncing to ERP

**Symptoms**: Order created in Salesforce but not appearing in ERP system.

**Diagnostic Steps**:

1. Check Platform Event delivery:

```sql
SELECT Id, CreatedDate, OrderId__c
FROM OrderCreated__e
WHERE OrderId__c = ':orderId'
```

> Note: Platform Events can only be queried via EventBus replay or CometD. Use
> debug logs or the Platform Event monitor in Setup instead.

2. Check integration logs:

```sql
SELECT Id, CreatedDate, Status__c, Error_Message__c, Order__c
FROM Integration_Log__c
WHERE Order__c = ':orderId'
WITH SECURITY_ENFORCED
ORDER BY CreatedDate DESC
```

3. Check Named Credential status and recent callout logs.

**Root Cause Patterns**:
- Platform Event subscriber failed and hit retry limit
- Named Credential authentication token expired
- ERP endpoint down or returning 500
- Order payload missing required ERP fields
- Queueable job failed silently (no error logging)

**Fix**: Reprocess the failed event. Refresh Named Credential token. Add
comprehensive error logging to integration Apex.

**Prevention**: Implement dead-letter logging for all integration failures.
Set up monitoring alerts for failed integration jobs.

---

### Issue: Inventory Discrepancy

**Symptoms**: Store shows product in stock, but ERP says out of stock (or vice versa).

**Diagnostic Steps**:

1. Check last sync timestamp:

```sql
SELECT Id, Product__c, Available_Quantity__c, Last_Sync__c
FROM Inventory__c
WHERE Product__r.StockKeepingUnit = ':sku'
WITH SECURITY_ENFORCED
```

2. Compare with ERP inventory (via admin API call or manual check).

**Root Cause Patterns**:
- Sync job failed or is delayed
- Inventory updated in ERP but sync hasn't run
- Race condition: inventory reserved during sync window
- Delta sync missing records due to timestamp rounding

**Fix**: Trigger manual sync. Fix the sync job if it's failing. Adjust sync
frequency for high-velocity products.

**Prevention**: Set up alerts for sync job failures. Monitor sync latency.

---

### Issue: Platform Event Delivery Gaps

**Symptoms**: Some events are published but never received by subscribers.

**Diagnostic Steps**:
1. Check EventBusSubscriber status in Setup > Platform Events.
2. Check for subscriber errors in debug logs.
3. Verify `ReplayId` — subscriber may have fallen behind retention window (72h).

**Root Cause Patterns**:
- Subscriber trigger throws unhandled exception, causing retry exhaustion
- Event volume exceeds subscriber processing capacity
- Subscriber paused due to too many consecutive failures
- Event retention period exceeded (events older than 72h are not replayable)

**Fix**: Resume the subscriber. Fix the exception in the subscriber trigger.
Implement batch replay for missed events.

**Prevention**: Add robust error handling in all event subscribers. Monitor
subscriber lag.

---

## Category: Performance Issues

### Issue: Slow Page Loads

**Symptoms**: Store pages take > 3 seconds to load.

**Diagnostic Steps**:
1. Use browser DevTools Network tab to identify slow requests.
2. Check debug logs for SOQL query count and CPU time.
3. Review Platform Cache hit rates.

**Root Cause Patterns**:
- LWC component making multiple sequential wire adapter calls
- No Platform Cache — every page load queries the database
- Large DOM rendering (too many products on one page)
- External resource loading from slow CDN
- Non-selective SOQL in Apex controllers

**Fix**: Implement Platform Cache for product/price data. Paginate product
listings. Optimize SOQL queries. Lazy-load below-the-fold components.

---

### Issue: SOQL Limit Exceeded

**Symptoms**: `System.LimitException: Too many SOQL queries: 101`

**Diagnostic Steps**:
1. Check debug log for all SOQL statements — identify queries inside loops.
2. Filter debug log by `SOQL_EXECUTE_BEGIN` events.

**Root Cause Patterns**:
- SOQL query inside a for loop
- Trigger calling a service that runs SOQL, triggered by bulk DML
- Multiple checkout extensions each running 20+ queries
- Recursive trigger execution

**Fix Example**:

```apex
// BAD: Query in loop
for (CartItem item : cartItems) {
    Product2 prod = [SELECT Name FROM Product2 WHERE Id = :item.Product2Id];
}

// GOOD: Bulk query before loop
Set<Id> productIds = new Set<Id>();
for (CartItem item : cartItems) {
    productIds.add(item.Product2Id);
}
Map<Id, Product2> products = new Map<Id, Product2>([
    SELECT Id, Name FROM Product2
    WHERE Id IN :productIds
    WITH SECURITY_ENFORCED
]);
for (CartItem item : cartItems) {
    Product2 prod = products.get(item.Product2Id);
}
```

**Prevention**: Use the Selector pattern — all SOQL goes through dedicated
selector classes that enforce bulkification.

---

### Issue: CPU Timeout

**Symptoms**: `System.LimitException: Apex CPU time limit exceeded`

**Diagnostic Steps**:
1. Check debug log CPU time per method.
2. Identify hot paths — methods consuming > 50% of CPU budget.

**Root Cause Patterns**:
- Complex pricing calculation running per line item without optimization
- String manipulation in loops (concatenation instead of String.join)
- Excessive trigger recursion
- Large JSON serialization/deserialization

**Fix**: Optimize hot paths. Use collections and Maps instead of nested loops.
Move heavy computation to Queueable/Batch Apex. Reduce trigger recursion with
static flags.

---

### Issue: Heap Size Exceeded

**Symptoms**: `System.LimitException: Apex heap size too large`

**Diagnostic Steps**:
1. Check debug log for `HEAP_ALLOCATE` events.
2. Identify large collections or query result sets.

**Root Cause Patterns**:
- Querying all fields (`SELECT *` equivalent) on large result sets
- Storing full order history in memory for processing
- Large JSON response from external API stored in String variable
- Not clearing collections after processing

**Fix**: Query only needed fields. Process records in batches. Use SOQL
`FOR` loops for large query results. Stream external API responses instead
of loading entirely into memory.

```apex
// BAD: Loads all into heap
List<OrderItem> allItems = [SELECT Id, Quantity, UnitPrice, ...20 more fields...
    FROM OrderItem WHERE Order.AccountId = :accountId WITH SECURITY_ENFORCED];

// GOOD: Process in chunks with SOQL for loop
for (List<OrderItem> chunk : [
    SELECT Id, Quantity, UnitPrice
    FROM OrderItem
    WHERE Order.AccountId = :accountId
    WITH SECURITY_ENFORCED
]) {
    processChunk(chunk);
}
```

**Prevention**: Always specify explicit field lists in SOQL. Use SOQL for loops
when processing > 1,000 records.

---

## Quick Troubleshooting Reference

| Symptom | Start Here |
|---|---|
| Blank store page | Store & Access > Store Not Loading |
| No products visible | Store & Access > Buyer Can't See Products |
| Wrong price | Pricing > Wrong Price Displayed |
| "No price available" | Pricing > No Price Available |
| Add to cart fails | Cart & Checkout > Add to Cart Failures |
| Checkout hangs | Cart & Checkout > Checkout Hangs |
| Payment error | Payment > Authorization Failures |
| Order not in ERP | Integration > Order Not Syncing |
| Slow pages | Performance > Slow Page Loads |
| SOQL 101 error | Performance > SOQL Limit Exceeded |
| CPU timeout | Performance > CPU Timeout |
| Heap error | Performance > Heap Size Exceeded |
| Promotion not working | Pricing > Promotion Not Applying |
| Search empty | Product & Search > Products Missing from Search |
| Images broken | Product & Search > Images Not Displaying |

## Post-Incident Documentation Template

After resolving any production issue, document it:

```markdown
## Incident Report: {TITLE}

**Date**: {YYYY-MM-DD}
**Duration**: {start time} – {end time}
**Severity**: P1 (site down) | P2 (major feature broken) | P3 (minor issue)
**Affected Users**: {count and segment}

### Symptoms
What users experienced.

### Root Cause
Technical root cause with evidence.

### Timeline
- HH:MM — Issue reported
- HH:MM — Investigation started
- HH:MM — Root cause identified
- HH:MM — Fix deployed
- HH:MM — Verified resolved

### Fix Applied
What was changed (with code references).

### Prevention Measures
What will prevent recurrence:
- [ ] Monitoring alert added
- [ ] Test coverage added
- [ ] Code review checklist updated
- [ ] Runbook updated
```
