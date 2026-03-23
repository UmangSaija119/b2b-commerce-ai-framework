# B2B Commerce Best Practices Guide — Comprehensive Reference

Best practices organized by domain. For each practice: what to do, why it matters,
what happens if you don't, and example code or configuration.

---

## Architecture Best Practices

### ARCH-1: Separation of Concerns

**What**: Implement service layer, selector layer, and domain layer as separate Apex classes. Controllers should only marshal data between UI and services.

**Why**: B2B Commerce projects grow complex quickly — pricing, inventory, checkout, and integrations all intersect. Clean separation prevents tangled logic.

**If you don't**: Changes to checkout logic break pricing; integration code leaks into controllers; testing becomes impossible.

**Example**:
```
controllers/    → CartController (thin layer, delegates to service)
services/       → CartService (business logic, orchestration)
selectors/      → CartSelector (SOQL queries only)
domains/        → CartDomain (trigger handler logic)
integrations/   → ErpCartSync (external callouts)
```

### ARCH-2: Extension Point Design

**What**: Design checkout extensions as independent, stateless, and idempotent. Each extension should query its own data, not depend on prior extension output.

**Why**: Extension execution order is not guaranteed; extensions may be re-executed on retry.

**If you don't**: Tax calculation fails because it assumes shipping was already set; retry causes duplicate charges.

**Example**:
```apex
global class ShippingCalculator implements sfdc_checkout.CartShippingCharges {
    global sfdc_checkout.IntegrationStatus startCartProcessAsync(
        sfdc_checkout.IntegrationInfo jobInfo, Id cartId
    ) {
        // Query fresh data — never assume prior extension ran
        List<CartDeliveryGroup> groups = [
            SELECT Id, DeliverToCity, DeliverToState, DeliverToCountry,
                   (SELECT Id, Quantity, Product2.Weight__c FROM CartItems)
            FROM CartDeliveryGroup WHERE CartId = :cartId
            WITH SECURITY_ENFORCED
        ];
        // Delete existing methods before recalculating (idempotent)
        delete [SELECT Id FROM CartDeliveryGroupMethod 
                WHERE CartDeliveryGroupId IN :groups WITH SECURITY_ENFORCED];
        // Calculate and insert fresh results
        // ...
    }
}
```

### ARCH-3: Multi-Store Architecture

**What**: Share catalogs and price books across stores using junction objects (`WebStoreCatalog`, `WebStorePricebook`). Don't duplicate product data per store.

**Why**: Product duplication leads to data inconsistency, increased storage costs, and synchronization nightmares.

**If you don't**: Price change in one store doesn't propagate to others; inventory is fragmented; catalog maintenance multiplies by store count.

### ARCH-4: Scalability Patterns

**What**: Design every feature to work with 500 cart items, 10K products per category, and 100+ concurrent buyers. Test at these limits during development.

**Why**: B2B buyers place large orders; catalogs are extensive; buyer groups can be large.

**If you don't**: Features that work in sandbox with 10 items break in production with 500.

### ARCH-5: Configuration over Code

**What**: Use Custom Metadata Types for all business rules that may change without deployment: tax exemption flags, shipping rate tables, integration endpoints, feature toggles, buyer group configurations.

**Why**: Business rules change frequently; code deployments are expensive and risky.

**If you don't**: Every business rule change requires a developer, a deployment, and regression testing.

```apex
// Custom Metadata for configurable checkout rules
public class CheckoutConfig {
    private static Map<String, Checkout_Rule__mdt> rulesCache;

    public static Checkout_Rule__mdt getRule(String ruleName) {
        if (rulesCache == null) {
            rulesCache = new Map<String, Checkout_Rule__mdt>();
            for (Checkout_Rule__mdt rule : Checkout_Rule__mdt.getAll().values()) {
                rulesCache.put(rule.DeveloperName, rule);
            }
        }
        return rulesCache.get(ruleName);
    }
}
```

### ARCH-6: Error Handling Strategy

**What**: Define three error tiers: (1) Buyer-facing errors with actionable messages, (2) Operations-facing errors with diagnostic detail, (3) Developer-facing errors with full stack traces. Route each appropriately.

**Why**: Buyers need actionable guidance; operations needs monitoring; developers need debugging context.

**If you don't**: Generic error messages frustrate buyers; support cannot diagnose issues; developers waste time reproducing problems.

---

## Product & Catalog Best Practices

### PROD-1: Data Model Design

**What**: Use Product2 for core attributes. Use custom objects for extended attributes that vary by product type (e.g., `TechnicalSpec__c`). Use `ProductAttribute` for variant-defining attributes.

**Why**: Product2 has a field limit (800); different product types need different attribute sets.

**If you don't**: Field limit exhaustion; irrelevant fields on products that don't need them; poor search performance.

### PROD-2: Category Hierarchy — Max 3–4 Levels

**What**: Design category trees with a maximum of 3–4 levels, even though the platform allows 5. Use faceted search for deeper classification.

**Why**: Deep hierarchies create poor navigation UX and approach the 5-level hard limit with no room for future expansion.

**If you don't**: Navigation becomes unusable; restructuring a live category tree requires reindex and can break bookmarked URLs.

### PROD-3: Search Optimization

**What**: Index only high-value fields (product name, SKU, description, key attributes). Use the 30 searchable + 20 filterable field budget wisely.

**Why**: Over-indexing degrades search performance and wastes limited index slots.

**If you don't**: Important fields get left out; search returns irrelevant results; reindex takes longer.

**Configuration checklist**:
- Index: Name, StockKeepingUnit, Description, key custom fields
- Filter: Category, Brand, Price Range, key product attributes
- Boost: Name and SKU matches should rank highest

### PROD-4: Media Management

**What**: Use CDN-hosted image URLs in `ElectronicMediaGroup`. Limit to 5–8 images per product. Compress to web-optimized formats (WebP, max 200 KB per image).

**Why**: Large product image payloads slow page load; unoptimized media degrades mobile experience.

**If you don't**: 3+ second page loads; excessive bandwidth usage; poor Core Web Vitals scores.

### PROD-5: Product Data Governance

**What**: Establish data stewardship for product data: one team owns product creation, category assignment, and media. Use validation rules to enforce data quality at entry.

**Why**: Inconsistent product data causes search failures, missing images, and buyer confusion.

**If you don't**: Products without descriptions rank poorly in search; missing images reduce conversion; inconsistent naming confuses buyers.

**Validation rule examples**:
- Product must have Description populated before activation
- Product must have at least one ProductCategoryProduct assignment
- StockKeepingUnit must follow naming convention (e.g., `^[A-Z]{3}-[0-9]{6}$`)

---

## Pricing Best Practices

### PRICE-1: Price Book Strategy

**What**: Use Standard Price Book as universal fallback. Create custom price books per buyer segment or contract. Never exceed 100 price books per store — use custom calculator beyond that.

**Why**: Standard PB ensures every product has a base price; segmented PBs enable differentiated pricing.

**If you don't**: "No price available" errors; incorrect prices shown to wrong buyer groups; hitting the 100 PB limit.

### PRICE-2: Custom Pricing Calculator Design

**What**: Implement `CartPricing` extension with fallback chain: ERP price → Contract price → Price book price → Standard price.

**Why**: External pricing systems are unreliable; buyers must always see a price.

**If you don't**: Buyer sees zero price or error during ERP outage; checkout fails.

```apex
global class PricingCalculator implements sfdc_checkout.CartPricing {
    global sfdc_checkout.IntegrationStatus startCartProcessAsync(
        sfdc_checkout.IntegrationInfo jobInfo, Id cartId
    ) {
        sfdc_checkout.IntegrationStatus status = new sfdc_checkout.IntegrationStatus();
        try {
            Map<Id, Decimal> erpPrices = fetchErpPrices(cartId);
            if (erpPrices == null || erpPrices.isEmpty()) {
                erpPrices = fetchPricebookPrices(cartId); // fallback
            }
            applyPricesToCart(cartId, erpPrices);
            status.status = sfdc_checkout.IntegrationStatus.Status.SUCCESS;
        } catch (Exception e) {
            applyStandardPricebookPrices(cartId); // ultimate fallback
            status.status = sfdc_checkout.IntegrationStatus.Status.SUCCESS;
        }
        return status;
    }
}
```

### PRICE-3: Multi-Currency From Day One

**What**: Enable multi-currency in the org before building pricing. Create PricebookEntry records for every active currency. Test with non-default currencies.

**Why**: Retrofitting multi-currency requires recreating price book entries, updating cart logic, and modifying all pricing extensions.

**If you don't**: Months of rework when international expansion happens; currency mismatch errors; cart failures for non-default currency buyers.

### PRICE-4: Promotion Lifecycle Management

**What**: Set start/end dates on all promotions. Run scheduled batch to deactivate expired promotions. Monitor active promotion count (max 500 per store).

**Why**: Stale promotions cause unexpected discounts; approaching the 500 limit requires cleanup.

**If you don't**: Revenue leakage from forgotten active promotions; hitting the promotion limit blocks new campaigns.

---

## Cart & Checkout Best Practices

### CART-1: Cart Validation Order

**What**: Implement cart validation in this priority order: (1) Product availability, (2) Inventory check, (3) Minimum order quantity, (4) Price validation, (5) Business rules (credit limit, ship-to restrictions).

**Why**: Failing fast on critical checks reduces unnecessary processing and gives buyers clear guidance.

**If you don't**: Buyer discovers product is discontinued only after entering payment info; wasted processing on unavailable items.

### CART-2: Checkout Performance

**What**: Keep each checkout extension under 5 seconds. Cache external data in Platform Cache. Minimize SOQL/DML per extension. Target total checkout under 15 seconds.

**Why**: Long checkouts cause buyer abandonment; timeout kills the transaction.

**If you don't**: Checkout timeout at 120s; buyer retries and creates duplicate orders; conversion rate drops.

### CART-3: Error Handling UX

**What**: Use `CartValidationOutput` records with clear, buyer-friendly messages. Display per-item errors next to the relevant cart line. Provide actionable guidance (not just "error occurred").

**Why**: B2B buyers need to know exactly which item has an issue and what to do about it.

**If you don't**: Buyer sees generic error; calls support; abandons checkout; places order by phone (defeating self-service purpose).

**Example message**: "Product XYZ-123 requires a minimum order of 10 units. Current quantity: 3. Please increase quantity or remove from cart."

### CART-4: Bulkify Cart Operations

**What**: Never loop `ConnectApi.CommerceCart.addItemToCart()` for multiple items. Use direct Apex DML on `CartItem` records for bulk operations.

**Why**: Connect API has a 10-call-per-transaction limit; looping hits this limit with just 10 items.

**If you don't**: `System.LimitException` on bulk add-to-cart; CSV upload feature fails; quick order breaks.

```apex
public static void bulkAddToCart(Id cartId, Map<Id, Decimal> productQuantities) {
    Id deliveryGroupId = getOrCreateDeliveryGroup(cartId);
    List<CartItem> items = new List<CartItem>();
    for (Id productId : productQuantities.keySet()) {
        items.add(new CartItem(
            CartId = cartId,
            Product2Id = productId,
            Quantity = productQuantities.get(productId),
            CartDeliveryGroupId = deliveryGroupId,
            Type = 'Product',
            Name = 'Cart Item'
        ));
    }
    insert Security.stripInaccessible(AccessType.CREATABLE, items).getRecords();
}
```

---

## Payment Best Practices

### PAY-1: PCI Compliance

**What**: Never store raw card data (PAN, CVV) in Salesforce — not in fields, not in logs, not in debug output. Use gateway tokenization for all card payments.

**Why**: PCI-DSS compliance is mandatory; storing card data creates massive liability and audit exposure.

**If you don't**: PCI violations; potential fines; data breach liability; loss of payment processing privileges.

### PAY-2: Idempotency in Payment Processing

**What**: Generate a unique idempotency key per checkout session. Check for existing authorization before creating a new one. Include the key in every gateway request.

**Why**: Network timeouts and buyer double-clicks can trigger duplicate payment attempts.

**If you don't**: Double charges; customer complaints; refund processing overhead; revenue reconciliation issues.

### PAY-3: Error Recovery

**What**: Implement clear error states: (1) Auth failed → show specific error + retry option, (2) Auth succeeded but capture failed → hold order + notify ops, (3) Timeout → check status before retry.

**Why**: Payment errors are the highest-anxiety moment for buyers; unclear errors destroy trust.

**If you don't**: Buyer unsure if they were charged; calls support; potential duplicate orders.

### PAY-4: Purchase Order Management

**What**: For PO payments, create a custom `PurchaseOrder__c` object with PO number, approval status, credit limit check. Integrate with ERP for PO validation.

**Why**: PO is the most common B2B payment method; native support doesn't exist.

**If you don't**: No PO workflow; manual processing; no credit limit enforcement; cash flow risk.

### PAY-5: Payment Method Selection UX

**What**: Present payment methods in priority order: saved methods first, then new payment entry. Allow buyers to set a default payment method. Show last-4-digits for card identification.

**Why**: B2B buyers reorder frequently; friction in payment selection reduces checkout conversion.

**If you don't**: Buyers re-enter payment info every order; checkout abandonment increases.

### PAY-6: Payment Reconciliation

**What**: Implement automated reconciliation between Salesforce `Payment` records and gateway transaction logs. Run daily batch job to identify mismatches. Alert finance team on discrepancies.

**Why**: Gateway timeouts and network issues can create orphaned transactions on either side.

**If you don't**: Revenue leakage; unreconciled charges; audit failures.

---

## Integration Best Practices

### INT-1: Circuit Breaker Pattern

**What**: Implement a circuit breaker that tracks consecutive failures to an external system. After N failures, "open" the circuit and use fallback data. Periodically "half-open" to test recovery.

**Why**: External systems go down; without a circuit breaker, every buyer's checkout fails during outage.

**If you don't**: Cascading failures; 100% checkout failure during ERP outage; governor limits wasted on failed callouts.

```apex
public class CircuitBreaker {
    private static final String CACHE_KEY = 'local.CircuitBreaker.';
    private static final Integer FAILURE_THRESHOLD = 5;
    private static final Integer RESET_TIMEOUT_SECONDS = 300;

    public static Boolean isOpen(String serviceName) {
        Integer failures = (Integer) Cache.Org.get(CACHE_KEY + serviceName + '.failures');
        return failures != null && failures >= FAILURE_THRESHOLD;
    }

    public static void recordFailure(String serviceName) {
        String key = CACHE_KEY + serviceName + '.failures';
        Integer current = (Integer) Cache.Org.get(key);
        Cache.Org.put(key, (current == null ? 0 : current) + 1, RESET_TIMEOUT_SECONDS);
    }

    public static void recordSuccess(String serviceName) {
        Cache.Org.put(CACHE_KEY + serviceName + '.failures', 0);
    }
}
```

### INT-2: Idempotency for All Integrations

**What**: Every integration message must include a unique idempotency key (e.g., OrderId + timestamp hash). Receiving system must detect and discard duplicates.

**Why**: Platform Events, callouts, and CDC can all deliver duplicate messages.

**If you don't**: Duplicate orders in ERP; double shipments; inventory discrepancies.

### INT-3: Canonical Data Model

**What**: Define a canonical data model for entities shared between Salesforce and external systems (Product, Order, Price, Inventory). Map to/from this model in integration layer.

**Why**: Direct object-to-object mapping creates tight coupling; changes in either system break the integration.

**If you don't**: Every ERP change requires Salesforce changes; integration becomes unmaintainable.

### INT-4: Post-Order Processing via Platform Events

**What**: After cart-to-order conversion, publish a `OrderCreated__e` Platform Event. All post-order processing (ERP sync, email, inventory update) subscribes to this event.

**Why**: Cart-to-order runs in a single governor-limited transaction; synchronous callouts risk failure.

**If you don't**: Order creation fails because ERP sync exceeded callout limits; buyer gets error after payment was already captured.

```apex
// In cart-to-order completion
OrderCreated__e event = new OrderCreated__e(
    Order_Id__c = orderId,
    Account_Id__c = accountId,
    Total_Amount__c = totalAmount
);
EventBus.publish(event);
```

### INT-5: Retry and Dead Letter Handling

**What**: Implement retry logic with exponential backoff for failed integration calls. After max retries, route to a dead letter queue (custom object `FailedIntegration__c`) for manual review.

**Why**: Transient failures are common in distributed systems; permanent failures need human intervention.

**If you don't**: Data gets lost silently; integrations drift out of sync; no visibility into failure patterns.

```apex
public class IntegrationRetryService {
    private static final Integer MAX_RETRIES = 3;
    
    public static void handleFailure(String integrationName, String payload, String error) {
        Integer retryCount = getRetryCount(integrationName, payload);
        if (retryCount < MAX_RETRIES) {
            scheduleRetry(integrationName, payload, retryCount + 1);
        } else {
            insert new FailedIntegration__c(
                Integration_Name__c = integrationName,
                Payload__c = payload,
                Error_Message__c = error,
                Retry_Count__c = retryCount,
                Status__c = 'Dead Letter'
            );
        }
    }
}
```

### INT-6: API Versioning Strategy

**What**: Version all custom REST APIs (`/services/apexrest/v1/orders`). Support at least N-1 version for backward compatibility. Document breaking changes per version.

**Why**: External systems cannot upgrade simultaneously; breaking changes cause integration outages.

**If you don't**: ERP integration breaks on every Salesforce deployment; middleware requires emergency patches.

---

## Development Best Practices

### DEV-1: Apex Patterns — Service / Selector / Domain

**What**: 
- **Selector**: All SOQL queries. One selector per SObject. Always use `WITH SECURITY_ENFORCED`.
- **Service**: Business logic orchestration. Calls selectors for data, applies rules, performs DML.
- **Domain**: Trigger handler logic. Invokes services for complex operations.

**Why**: Testability, reusability, and maintainability.

**If you don't**: SOQL scattered everywhere; business logic duplicated; triggers become unmaintainable.

### DEV-2: LWC Component Design

**What**: Keep components small and focused (single responsibility). Use `@api` properties for configurable components. Implement loading states and error boundaries. Use `lightning-formatted-*` components for data display.

**Why**: Small components are reusable, testable, and performant.

**If you don't**: Monolithic components that can't be reused; poor performance; difficult testing.

### DEV-3: Flow vs. Apex Decision Guide

**What**: Use Flow for simple orchestration, record updates, and approval processes. Use Apex for complex business logic, external callouts, and bulk data processing.

```
Is it a simple record create/update with basic conditions?
 └── YES → Flow (Record-Triggered or Screen Flow)
Does it involve external callout or complex logic?
 └── YES → Apex (with Flow as orchestrator if needed)
Does it need to handle 200+ records in bulk?
 └── YES → Apex Batch
Is it a user-facing multi-step wizard?
 └── YES → Screen Flow or Custom LWC (depending on complexity)
```

### DEV-4: Testing Strategy

**What**: Minimum 85% code coverage (Salesforce requirement: 75%, but aim higher). Test with bulk data (200+ records). Test negative paths (errors, limits, invalid data). Use test data factory for consistent test data.

**Why**: B2B Commerce has complex interactions — undertested code fails at scale.

**If you don't**: Production failures during peak ordering; governor limit exceptions; data corruption.

**Test data factory pattern**:
```apex
@IsTest
public class B2BTestDataFactory {
    public static WebStore createStore(String name) {
        WebStore store = new WebStore(Name = name, DefaultLanguage = 'en_US');
        insert store;
        return store;
    }

    public static Map<String, Object> createFullCommerceSuite() {
        WebStore store = createStore('Test Store');
        Account buyerAccount = createBuyerAccount('Test Buyer');
        BuyerGroup bg = createBuyerGroup('Test BG');
        Pricebook2 pb = createPricebook('Test PB');
        List<Product2> products = createProducts(200);
        createPricebookEntries(pb.Id, products, 100.00);
        assignBuyerToGroup(buyerAccount.Id, bg.Id);
        assignPricebookToGroup(pb.Id, bg.Id);
        return new Map<String, Object>{
            'store' => store, 'account' => buyerAccount,
            'buyerGroup' => bg, 'pricebook' => pb, 'products' => products
        };
    }
}
```

### DEV-5: Logging Strategy

**What**: Use structured logging with consistent format: `[ClassName.methodName] [Level] Message {context}`. Never log sensitive data (PII, card numbers, tokens). Use custom object or Platform Event for production-grade logging.

**Why**: Debug logs are the primary diagnostic tool for B2B Commerce issues; consistent logging reduces MTTR (mean time to resolution).

**If you don't**: Cannot trace issues in production; inconsistent log formats waste debugging time; sensitive data in logs creates compliance violations.

---

## Security Best Practices

### SEC-1: CRUD/FLS Enforcement Everywhere

**What**: Every SOQL query uses `WITH SECURITY_ENFORCED`. Every DML uses `Security.stripInaccessible()`. Every delete checks `Schema.sObjectType.MyObj.isDeletable()`.

**Why**: Checkout extensions run in system context — they bypass all security by default.

**If you don't**: Buyers can see/modify data they shouldn't; audit failures; security review rejection.

### SEC-2: Guest User Lockdown

**What**: Configure guest user profile with minimal permissions — read-only access to products and categories only. No cart, checkout, pricing, or account access. Use page-level visibility rules.

**Why**: Guest profiles are the largest attack surface in Experience Cloud sites.

**If you don't**: Unauthorized data access; order placement without authentication; pricing exposure.

### SEC-3: Data Classification

**What**: Classify all custom fields by sensitivity: Public, Internal, Confidential, Restricted. Apply field-level encryption for Restricted fields. Never log Confidential or Restricted data.

**Why**: B2B Commerce handles PII, financial data, and pricing agreements.

**If you don't**: Data breach liability; GDPR violations; customer trust erosion.

### SEC-4: Audit Logging

**What**: Log all significant business events: order creation, payment processing, price overrides, admin configuration changes. Use Platform Events or custom `AuditLog__c` object.

**Why**: B2B transactions require audit trails for compliance and dispute resolution.

**If you don't**: Cannot trace issues; cannot prove compliance; dispute resolution impossible.

---

## Performance Best Practices

### PERF-1: Query Optimization

**What**: Use selective queries with indexed fields in WHERE clauses. Avoid `SELECT *` — query only needed fields. Use relationship queries instead of multiple round-trips. Use `WITH SECURITY_ENFORCED` (also improves query planning).

**Why**: SOQL is the most common governor limit hit in B2B Commerce.

**If you don't**: 100 SOQL limit exceeded during checkout; slow page loads; timeout errors.

### PERF-2: Caching Strategy

**What**: 
- **Platform Cache (Org)**: Store configuration, category trees, frequently accessed product data.
- **Platform Cache (Session)**: Store buyer-specific data (entitled products, resolved prices).
- **Cache TTL**: 5 min for prices, 15 min for product data, 60 min for configuration.

**Why**: Reduces SOQL queries, callouts, and CPU time in critical paths.

**If you don't**: Every page load queries the same configuration data; checkout extensions repeatedly fetch the same external data; governor limits exhausted.

```apex
public static List<ProductCategory> getCategoryTree(Id catalogId) {
    String cacheKey = 'local.Commerce.catTree_' + catalogId;
    List<ProductCategory> cached = (List<ProductCategory>) Cache.Org.get(cacheKey);
    if (cached != null) return cached;

    cached = [
        SELECT Id, Name, ParentCategoryId, SortOrder
        FROM ProductCategory WHERE CatalogId = :catalogId
        WITH SECURITY_ENFORCED ORDER BY SortOrder
    ];
    Cache.Org.put(cacheKey, cached, 3600); // 1 hour TTL
    return cached;
}
```

### PERF-3: Lazy Loading

**What**: Load only above-the-fold content initially. Load product images, reviews, and recommendations on scroll. Use skeleton UI during loading.

**Why**: Initial page load time directly impacts buyer engagement and conversion.

**If you don't**: 5+ second page loads; high bounce rate; poor mobile experience.

### PERF-4: Batch Sizing

**What**: Use batch size of 100 for standard processing. Reduce to 50 for operations with callouts. Reduce to 25 for operations with complex logic + callouts.

**Why**: Larger batches risk governor limits; smaller batches increase execution time and API consumption.

**If you don't**: `LimitException` in batch jobs; partial processing; data inconsistency.

---

## DevOps Best Practices

### OPS-1: Branching Strategy

**What**: Use feature branches from `develop`. Merge to `develop` for integration testing. Merge to `main` for UAT/production. Tag releases with semantic versioning.

**Why**: B2B Commerce has complex metadata dependencies; uncoordinated changes break deployments.

**If you don't**: Deployment conflicts; broken integrations; rollback nightmares.

### OPS-2: Deployment Ordering

**What**: Deploy in this exact order:
1. Custom objects and fields
2. Apex classes (services, selectors, domains)
3. Apex triggers
4. LWC components
5. Flows
6. Permission sets and profiles
7. Custom Metadata records
8. Experience Bundle
9. StoreIntegratedService registrations

**Why**: Each layer depends on the previous; out-of-order deployment causes missing dependency errors.

**If you don't**: Deployment failures; partial deployments leaving org in inconsistent state.

### OPS-3: Scratch Org Configuration

**What**: Include B2B Commerce features in scratch org definition. Enable Experience Cloud, Commerce, and required dependencies. Create setup scripts for buyer data.

**Example scratch-def.json**:
```json
{
    "orgName": "B2B Commerce Dev",
    "edition": "Enterprise",
    "features": ["Communities", "B2BCommerce", "LightningSalesConsole"],
    "settings": {
        "communitiesSettings": { "enableNetworksEnabled": true },
        "experienceBundleSettings": { "enableExperienceBundleMetadata": true },
        "commerceSettings": { "enableB2BCommerce": true }
    }
}
```

### OPS-4: CI/CD Quality Gates

**What**: Enforce these gates before merge: (1) Apex tests pass with 85%+ coverage, (2) Jest tests pass for all LWC, (3) PMD static analysis with no critical/high issues, (4) No SOQL without `WITH SECURITY_ENFORCED`, (5) Successful deployment to scratch org.

**Why**: Quality gates catch issues before they reach shared environments.

**If you don't**: Broken builds; security vulnerabilities; production incidents.

---

## Data Best Practices

### DATA-1: Migration Sequence

**What**: Load data in this order to respect relationships:
1. Accounts (buyer accounts)
2. Contacts and Users
3. Product2 records
4. PricebookEntry records (Standard PB first, then Custom PBs)
5. ProductCatalog and ProductCategory
6. ProductCategoryProduct assignments
7. BuyerGroup, BuyerGroupMember, BuyerGroupPricebook
8. CommerceEntitlementPolicy and assignments
9. WebStore configuration
10. Rebuild search index

**Why**: Each object depends on the previous; out-of-order loading creates orphaned records and broken references.

**If you don't**: Missing price book entries; products not visible in search; buyers without entitlements.

### DATA-2: External ID Strategy

**What**: Add `ExternalId__c` fields (unique, indexed) on Product2, Account, PricebookEntry, and any object synced with external systems. Use External IDs for upsert operations.

**Why**: External IDs enable idempotent upserts and reliable cross-system linking.

**If you don't**: Duplicate records on re-import; broken references after data refresh; no way to reconcile Salesforce records with ERP.

### DATA-3: Data Quality Rules

**What**: Implement validation rules and Apex validation for: required product fields (Name, SKU, Description), price book entry completeness (all currencies, all buyer groups), category assignment (every product in at least one category).

**Why**: Missing data causes "invisible" products, missing prices, and poor search results.

**If you don't**: Products without prices; products not appearing in search; buyer complaints; support tickets.

### DATA-4: Archival Strategy

**What**: Archive closed orders older than 2 years to Big Objects or external storage. Archive inactive PricebookEntry records. Clean up abandoned carts monthly.

**Why**: Data volume directly impacts query performance, search index time, and storage costs.

**If you don't**: Degraded performance over time; increased storage costs; slower reindex cycles; SOQL query timeouts.

### DATA-5: Data Import Validation

**What**: Before every bulk import, run validation checks: (1) External IDs are unique, (2) Required fields are populated, (3) Lookup references exist, (4) Data types match field definitions. Use a staging custom object or external validation script.

**Why**: Failed imports leave partial data that is difficult to clean up; broken references cascade across the object model.

**If you don't**: Orphaned records; broken entitlements; products without prices; support escalations from buyers who see incomplete catalogs.

---

## Monitoring & Observability Best Practices

### MON-1: Commerce Health Dashboard

**What**: Build a dashboard tracking key B2B Commerce metrics: checkout success rate, cart abandonment rate, search zero-result rate, payment failure rate, average checkout duration, governor limit usage trends.

**Why**: Proactive monitoring catches issues before buyers report them.

**If you don't**: Issues are discovered when buyers complain; revenue impact is realized after the fact.

### MON-2: Governor Limit Alerting

**What**: Implement custom monitoring that logs governor limit usage in checkout extensions. Create scheduled reports or Platform Event-driven alerts when any extension consistently uses > 70% of any limit.

**Why**: Governor limits are cliff edges — 99% is fine, 101% is a hard failure.

**If you don't**: No warning before a limit is hit; production checkout failures during peak traffic.

### MON-3: Integration Health Checks

**What**: Implement scheduled health check jobs for every external integration: ERP, tax engine, shipping carrier, payment gateway. Log latency, error rate, and availability. Alert on degradation.

**Why**: Integration failures cascade to buyer-facing issues; early detection enables proactive response.

**If you don't**: ERP goes down and checkout fails for all buyers; no alert until support tickets spike.

### MON-4: Search Quality Monitoring

**What**: Track search metrics: queries per day, zero-result query percentage, average results per query, click-through rate on search results. Review monthly and adjust search configuration.

**Why**: Search is the primary product discovery mechanism; degraded search directly impacts revenue.

**If you don't**: Buyers can't find products; revenue decreases without clear cause; search optimization opportunities missed.
