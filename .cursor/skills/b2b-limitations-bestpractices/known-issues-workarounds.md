# B2B Commerce Known Issues & Workarounds — Exhaustive Reference

Every major known issue in Salesforce B2B Commerce with symptoms, root cause, and proven workarounds.
For issues with a Salesforce Known Issue ID, the ID is included for tracking.

---

## Missing Native Features

These are capabilities that B2B buyers commonly expect but do NOT exist natively in B2B Commerce.

### 1. No Native Inventory Object

**Description**: B2B Commerce has no standard object for tracking product inventory or stock levels.

**Symptoms**: No inventory-related fields on Product2; no way to show "in stock / out of stock" without customization.

**Root Cause**: B2B Commerce was designed to integrate with external ERP/WMS systems for inventory.

**Workaround A — Custom Object**:
```apex
// Inventory__c custom object with Location__c lookup
public class InventoryService {
    public static Map<Id, Decimal> getAvailableStock(Set<Id> productIds) {
        Map<Id, Decimal> stockMap = new Map<Id, Decimal>();
        for (Inventory__c inv : [
            SELECT Product__c, Available_Quantity__c
            FROM Inventory__c
            WHERE Product__c IN :productIds AND Location__r.IsActive__c = true
            WITH SECURITY_ENFORCED
        ]) {
            Decimal current = stockMap.containsKey(inv.Product__c) 
                ? stockMap.get(inv.Product__c) : 0;
            stockMap.put(inv.Product__c, current + inv.Available_Quantity__c);
        }
        return stockMap;
    }
}
```

**Workaround B**: Salesforce Omnichannel Inventory (OCI) — separate add-on license with real-time ATP.

**Workaround C**: Real-time callout to ERP in `CartInventoryValidation` extension with Platform Cache fallback.

**NEVER** store inventory on Product2 directly — not scalable, no location support, no audit trail.

### 2. No Native Bundle/Kit Pricing

**Description**: Product bundles exist but pricing is NOT automatically calculated from component prices.

**Symptoms**: Bundle products display zero price or incorrect total.

**Workaround**: Custom `CartPricing` extension that sums component PricebookEntry prices and applies bundle discount.

### 3. No Native Minimum Order Quantity (MOQ)

**Description**: No standard field on Product2 or PricebookEntry for minimum order quantity.

**Symptoms**: Buyers can order quantity 1 of products that should require bulk purchase.

**Workaround**: Custom field `Minimum_Order_Qty__c` on Product2 + cart validation in `CartValidation` extension.

### 4. No Native Back-in-Stock Notifications

**Description**: No built-in mechanism to alert buyers when out-of-stock products are restocked.

**Workaround**: Custom `StockNotification__c` object (Product, Contact, NotifyWhen) + scheduled batch job that checks inventory changes + sends email alerts.

### 5. No Native Quick Order / CSV Upload

**Description**: B2B buyers expect bulk ordering via SKU list or CSV upload — not available out-of-box.

**Workaround**: Custom LWC component with PapaParse CSV parser (loaded as Static Resource) + batch `ConnectApi.CommerceCart.addItemToCart()` calls or direct Apex DML on CartItem.

### 6. No Native Reorder Button

**Description**: Reorder from order history is not a standard component.

**Workaround**: Custom LWC + Apex service that clones `OrderItem` records to a new `WebCart`/`CartItem` set, validating product availability and pricing.

### 7. No Native Cart-to-Quote Conversion

**Description**: Direct cart-to-quote conversion is not supported natively.

**Workaround**: Custom Apex that maps `WebCart`/`CartItem` → `Quote`/`QuoteLineItem` with price and quantity preservation.

### 8. No Native Saved Cart / Wishlist UI

**Description**: `WebCart.Type = 'Wishlist'` exists as a field value but no standard UI component renders it.

**Workaround**: Custom LWC that creates/manages carts with `Type = 'Wishlist'` and provides add/remove/move-to-cart functionality.

### 9. No Native Multi-Address Shipping UI

**Description**: `CartDeliveryGroup` supports multiple shipping addresses per cart, but no standard checkout component exposes this.

**Workaround**: Custom checkout LWC step that lets buyers assign cart items to different `CartDeliveryGroup` records with distinct addresses.

### 10. No Native PO Payment Method

**Description**: Purchase Order is not a standard payment type in B2B Commerce checkout.

**Workaround**: Custom `PurchaseOrder__c` object + custom payment component in checkout flow that creates PO records and bypasses payment gateway.

### 11. No Native Multi-Cart Management UI

**Description**: Buyers cannot manage multiple named carts (e.g., "Project A", "Monthly Supplies").

**Workaround**: Custom LWC that creates multiple `WebCart` records with a custom `CartName__c` field; only one can be `Status = 'Active'` at a time per user per store.

### 12. No Native Order Approval Workflow

**Description**: There is no built-in order approval flow for B2B Commerce (e.g., manager approval for orders above a threshold).

**Workaround**: Implement Apex approval process triggered at cart-to-order conversion; use Flow to route approvals based on `Order.TotalAmount` and buyer's `Account.Credit_Limit__c`.

```apex
public static void submitForApproval(Id orderId, Decimal threshold) {
    Order ord = [SELECT TotalAmount FROM Order WHERE Id = :orderId WITH SECURITY_ENFORCED];
    if (ord.TotalAmount > threshold) {
        Approval.ProcessSubmitRequest req = new Approval.ProcessSubmitRequest();
        req.setObjectId(orderId);
        req.setComments('Auto-submitted: Order exceeds $' + threshold + ' threshold');
        Approval.process(req);
    }
}
```

### 13. No Native Contract Pricing UI

**Description**: While BuyerGroupPricebook supports contract pricing, there is no buyer-facing UI to show "your contracted price" vs. list price.

**Workaround**: Custom product detail LWC that queries both standard and buyer-group PricebookEntry to display "List Price" and "Your Price" with savings callout.

---

## Experience Builder Issues

### EB-1: Component Rendering Flicker on LWR Sites

**Symptoms**: Components briefly show loading state or blank space before rendering content.

**Root Cause**: LWR hydration process; components render server-side, then re-render client-side.

**Workaround**: Use `isLoading` state variable with skeleton UI; avoid `connectedCallback` heavy processing; use `@wire` for data loading to leverage framework caching.

### EB-2: Theme Customization Limitations

**Symptoms**: Cannot apply fine-grained theme changes; standard theme tokens don't cover all components.

**Root Cause**: LWR sites have limited theme token support compared to Aura-based sites.

**Workaround**: Use CSS custom properties in component stylesheets; create a theme override LWC that injects CSS variables at page level.

### EB-3: Page Performance with Many Components

**Symptoms**: Experience Builder pages with 15+ components load slowly; builder itself becomes sluggish.

**Root Cause**: Each component increases DOM complexity and wire adapter invocations.

**Workaround**: Limit to 10–12 components per page; use composite components that combine multiple functions; lazy-load below-fold content.

### EB-4: No Aura or Visualforce Support in LWR

**Symptoms**: Legacy Aura components or Visualforce pages cannot be placed in LWR Experience Builder.

**Root Cause**: LWR architecture is fundamentally different from Aura-based sites.

**Workaround**: Rewrite components as LWC; for complex Visualforce functionality, embed via iframe (with CSP configuration) as last resort.

### EB-5: Session Timeout Not Per-Store

**Symptoms**: All Experience Cloud sites share the same session timeout; cannot set different values for different stores.

**Root Cause**: Session timeout is an org-level setting in Salesforce Setup.

**Workaround**: Set timeout based on most restrictive requirement; implement client-side activity tracking with warning modal before timeout.

---

## Commerce Search Issues

### CS-1: Stale Search Index After Product/Price Changes

**Symptoms**: Newly created products don't appear in search; updated prices show old values; deleted products still return in results.

**Root Cause**: Commerce Search reindex runs asynchronously and takes 5–15 minutes depending on catalog size.

**Workaround**: 
- Show banner: "Recently updated products may take a few minutes to appear"
- Trigger manual reindex via `ConnectApi.CommerceSearch.rebuildSearchIndex(webStoreId)`
- Use Platform Cache to serve latest prices while search index catches up

### CS-2: Missing Products in Search Results

**Symptoms**: Products exist in catalog with active PricebookEntry but don't appear in search.

**Root Cause**: Product missing from `CommerceEntitlementPolicy`, not in a published `ProductCategory`, or search index not rebuilt after assignment.

**Workaround**: Verify checklist — (1) Product is Active, (2) PricebookEntry exists and is active, (3) Product assigned to a category in the store's catalog, (4) Entitlement policy includes the product, (5) Buyer's BuyerGroup is assigned to the policy, (6) Search index rebuilt.

### CS-3: Facet Configuration Issues

**Symptoms**: Configured facets don't appear on search result page; facet counts are incorrect.

**Root Cause**: Field must be marked as "filterable" in Commerce Search configuration; max 10 facets displayed simultaneously.

**Workaround**: Verify field is configured as filterable in Setup > Commerce Search; rebuild index after changes; build custom facet expansion LWC for more than 10 facets.

### CS-4: Zero-Result Queries with Valid Products

**Symptoms**: Buyer searches for a product name that exists but gets zero results.

**Root Cause**: Search field not indexed; product name uses special characters that are tokenized differently; search synonyms not configured.

**Workaround**: Add relevant fields to search index; configure synonyms; test with exact vs. partial matches; consider implementing "did you mean" suggestions.

---

## Cart Issues

### CART-1: Cart Merge Issues on Login

**Symptoms**: Guest cart items are lost when buyer logs in; duplicate items appear; quantities don't add up correctly.

**Root Cause**: Cart merge logic during guest-to-authenticated transition is not configurable.

**Workaround**: Disable guest cart (require login before adding to cart); or implement custom merge logic with `@AuraEnabled` controller that compares guest and authenticated carts.

### CART-2: Currency Mismatch

**Symptoms**: CartItem shows wrong price or error when buyer's currency differs from cart currency.

**Root Cause**: CartItem currency must match WebCart currency; WebCart currency is set at creation and cannot be changed.

**Workaround**: Delete cart and create new one in the correct currency; ensure buyer's account currency matches store's default currency; validate currency at add-to-cart time.

### CART-3: Cart Expiration / Stale Carts

**Symptoms**: Old abandoned carts accumulate; storage consumption increases; buyer returns to a cart with outdated prices.

**Root Cause**: No native cart expiration mechanism; carts persist indefinitely unless explicitly closed.

**Workaround**: Implement scheduled batch Apex that queries carts older than N days with `Status = 'Active'` and sets `Status = 'PendingDelete'`; re-validate prices when buyer returns to cart.

```apex
global class StaleCartCleanupBatch implements Database.Batchable<SObject> {
    global Database.QueryLocator start(Database.BatchableContext bc) {
        DateTime cutoff = DateTime.now().addDays(-30);
        return Database.getQueryLocator([
            SELECT Id FROM WebCart
            WHERE Status = 'Active' AND LastModifiedDate < :cutoff
            WITH SECURITY_ENFORCED
        ]);
    }
    global void execute(Database.BatchableContext bc, List<WebCart> carts) {
        for (WebCart cart : carts) {
            cart.Status = 'Closed';
        }
        update Security.stripInaccessible(AccessType.UPDATABLE, carts).getRecords();
    }
    global void finish(Database.BatchableContext bc) {}
}
```

### CART-4: Guest-to-Authenticated Cart Transition

**Symptoms**: Items in guest browsing session are not carried over after login.

**Root Cause**: Guest users cannot create WebCart records; session-based browsing data is not automatically persisted.

**Workaround**: Use browser localStorage/cookies to store recently viewed products; after login, offer "add recently viewed to cart" prompt.

### CART-5: CartItem Type Confusion

**Symptoms**: Custom charges or fees appear as products in cart; totals are miscalculated.

**Root Cause**: `CartItem.Type` can be `Product` or `Charge`; mixing types without proper handling causes display and calculation issues.

**Workaround**: Always filter CartItems by `Type` when displaying to buyer; separate product lines from charge lines in cart display LWC.

### CART-6: Cart Quantity Update Race Condition

**Symptoms**: Rapid quantity changes result in wrong final quantity; concurrent updates overwrite each other.

**Root Cause**: Multiple `updateCartItem` calls in quick succession can race; last write wins.

**Workaround**: Implement debounce (300ms) on quantity input in LWC; use optimistic locking pattern; disable input during pending API call.

```javascript
// LWC debounce pattern for quantity updates
handleQuantityChange(event) {
    clearTimeout(this._debounceTimer);
    this._debounceTimer = setTimeout(() => {
        this.updateCartItemQuantity(event.target.dataset.itemId, event.target.value);
    }, 300);
}
```

---

## Checkout Issues

### CK-1: Extension Ordering Not Guaranteed

**Symptoms**: Checkout extensions execute in unexpected order; tax calculated before shipping is set.

**Root Cause**: Extension execution order depends on `StoreIntegratedService` registration and internal framework sequencing.

**Workaround**: Design each extension to be self-contained; if one extension depends on another's output (e.g., tax needs shipping amount), query the data directly rather than relying on execution order.

### CK-2: Error Handling Gaps in Checkout

**Symptoms**: Buyer sees generic error message; no detail about which step failed; checkout stuck in "Processing" state.

**Root Cause**: Extension errors are returned via `IntegrationStatus` but the standard checkout UI has limited error display.

**Workaround**: Use `CartValidationOutput` records to surface specific error messages per cart item; implement custom error display LWC that reads `CartValidationOutput`.

```apex
private sfdc_checkout.IntegrationStatus addError(
    sfdc_checkout.IntegrationStatus status, String errorMessage, Id cartId
) {
    CartValidationOutput cvo = new CartValidationOutput();
    cvo.CartId = cartId;
    cvo.Level = 'Error';
    cvo.Message = errorMessage;
    cvo.Name = 'Checkout Error';
    cvo.Type = 'SystemError';
    insert cvo;
    status.status = sfdc_checkout.IntegrationStatus.Status.FAILED;
    return status;
}
```

### CK-3: Validation Message Display Limitations

**Symptoms**: CartValidationOutput messages are not visible to buyers; only generic error shown.

**Root Cause**: Standard checkout component has limited support for displaying validation messages from extensions.

**Workaround**: Build custom checkout step LWC that queries `CartValidationOutput` records for the current cart and displays them prominently.

### CK-4: Session Timeout During Long Checkout

**Symptoms**: Buyer fills out checkout form but session expires before completion; data lost.

**Root Cause**: Checkout can take several minutes for complex orders; org session timeout applies.

**Workaround**: Implement client-side session keep-alive (periodic lightweight API call); save checkout progress to custom object; display countdown timer.

### CK-5: startCartProcessAsync Is Synchronous

**Symptoms**: Checkout appears to hang while extension processes; long callouts block the entire transaction.

**Root Cause**: Despite the method name suggesting async execution, `startCartProcessAsync` runs synchronously.

**Workaround**: Design all extensions for synchronous execution; keep external callouts under 10 seconds; cache results; implement timeout handling.

### CK-6: Cart Locked During Checkout — Cannot Edit

**Symptoms**: Buyer wants to change quantity or remove item during checkout but cart is read-only.

**Root Cause**: When `WebCart.Status` changes to `Checkout`, the platform locks the cart for edits.

**Workaround**: Provide "Edit Cart" button that resets `WebCart.Status` back to `Active`; warn buyer that checkout progress will be lost; re-validate cart on return to checkout.

### CK-7: Shipping Extension Cannot Mix Rate Types

**Symptoms**: Need flat rate for some delivery groups and calculated rate for others in the same cart.

**Root Cause**: `CartShippingCharges` extension applies one calculation method to all delivery groups.

**Workaround**: Create separate `CartDeliveryGroup` records per rate type; implement routing logic inside the shipping extension that checks delivery group metadata to determine calculation method.

---

## Pricing Issues

### PRC-1: Price Book Priority — Lowest Price Wins by Default

**Symptoms**: Buyer sees a lower price than expected; contract price overridden by a promotional price book.

**Root Cause**: When multiple price books are entitled to a buyer, B2B Commerce selects the lowest price by default.

**Workaround**: Use a custom `CartPricing` extension to implement priority-based pricing logic instead of lowest-price-wins.

### PRC-2: Promotion Stacking Conflicts

**Symptoms**: Multiple promotions apply when only one should; discount exceeds expected amount.

**Root Cause**: Promotion stacking rules are limited; "exclusive" vs. "combinable" settings can conflict.

**Workaround**: Define explicit stacking groups; test all promotion combinations; implement custom promotion validation in `CartPricing` extension that enforces business rules.

### PRC-3: Multi-Currency Edge Cases

**Symptoms**: Buyer sees prices in wrong currency; PricebookEntry not found for buyer's currency.

**Root Cause**: Multi-currency requires PricebookEntry records for each currency; price book must support the currency; store must be configured for multi-currency.

**Workaround**: Validate PricebookEntry coverage for all active currencies during deployment; build data quality check that reports missing currency entries.

### PRC-4: Price Cache Staleness

**Symptoms**: Buyer sees old price even after PricebookEntry was updated.

**Root Cause**: Commerce platform caches resolved prices; cache invalidation is not immediate.

**Workaround**: Buyer can refresh cart to force price recalculation; implement "price may have changed" notification on cart load; use `CartPricing` extension to always fetch fresh prices for high-value items.

---

## Payment Issues

### PAY-1: Gateway Timeout Handling

**Symptoms**: Buyer clicks "Place Order" but nothing happens; or order is placed but payment status is unknown.

**Root Cause**: Payment gateway timeout exceeded; no clear success/failure signal returned.

**Workaround**: Set gateway callout timeout to 30s max; implement status polling after timeout; create `PaymentGatewayLog` record for every attempt; build reconciliation job.

### PAY-2: Duplicate Charge Prevention

**Symptoms**: Buyer is charged twice for the same order; double-click on "Place Order" triggers two authorizations.

**Root Cause**: No built-in idempotency in the standard checkout flow; rapid re-submission possible.

**Workaround**: Disable submit button after first click; implement idempotency key in payment adapter (unique per cart + checkout session); check for existing `PaymentAuthorization` before creating new one.

### PAY-3: Refund Edge Cases

**Symptoms**: Partial refund fails; refund amount doesn't match expected value; refund to original payment method not supported.

**Root Cause**: Refund processing depends on gateway capabilities; Salesforce refund objects have specific constraints.

**Workaround**: Validate refund amount against original capture in Apex before submitting to gateway; implement refund audit trail; handle gateway-specific refund limitations.

### PAY-4: Authorization Expiry on Delayed Fulfillment

**Symptoms**: Capture fails weeks after authorization because hold has expired.

**Root Cause**: Authorization holds typically expire in 7–30 days depending on gateway/card network.

**Workaround**: Implement scheduled job that checks `PaymentAuthorization.ExpirationDate`; reauthorize before capture; notify operations team of expiring authorizations.

---

## Order Issues

### ORD-1: Status Transition Constraints

**Symptoms**: Order status update fails with validation error; cannot move order to desired state.

**Root Cause**: Order status field has restricted picklist values with defined transition paths.

**Workaround**: Map valid transitions in a Custom Metadata Type; build Flow or Apex service that validates transitions before DML; never update status directly without validation.

### ORD-2: Order Amendment Limitations

**Symptoms**: Cannot modify an existing order (add/remove items, change quantities).

**Root Cause**: Standard Order object does not support amendment natively; `OrderItem` records are locked after activation.

**Workaround**: Implement cancel-and-reorder pattern; or use custom `OrderAmendment__c` object to track changes and reconcile with ERP.

### ORD-3: Reorder Data Mismatch

**Symptoms**: Reorder creates cart with outdated prices or discontinued products.

**Root Cause**: Product availability and pricing change between original order and reorder.

**Workaround**: Validate each OrderItem's product availability and current price during reorder; display discrepancies to buyer before adding to cart.

---

## Integration Issues

### INT-1: Callout Limits in Triggers

**Symptoms**: `System.CalloutException: You have uncommitted work pending` in trigger context.

**Root Cause**: DML in the same transaction before callout; or callout attempted in trigger context.

**Workaround**: Use `@future(callout=true)` or Platform Events to move callouts outside the DML transaction.

### INT-2: CDC Gap Detection

**Symptoms**: Change Data Capture events are missed; integration is out of sync.

**Root Cause**: CDC has no guaranteed delivery; system events can indicate gaps with `GAP_CREATE`, `GAP_UPDATE`, `GAP_DELETE` header values.

**Workaround**: Implement gap detection handler in CDC subscriber; on gap event, trigger full sync for affected object; log gaps for monitoring.

### INT-3: Platform Event Ordering

**Symptoms**: Events processed out of order; dependent events arrive before prerequisites.

**Root Cause**: Platform Events guarantee ordering within a single publish call but not across transactions.

**Workaround**: Include sequence numbers or timestamps in event payloads; implement event buffer that reorders before processing; use `ReplayId` for recovery.

### INT-4: Bulk API Chunking Issues

**Symptoms**: Large data load fails partway through; some records processed, others not.

**Root Cause**: Bulk API processes in chunks; failure in one chunk doesn't roll back others.

**Workaround**: Use Bulk API 2.0 with automatic chunking; implement record-level error handling; build reconciliation job to identify and retry failed records.

---

## LWC Issues in B2B Commerce

### LWC-1: Wire Adapter Caching and Stale Data

**Symptoms**: Component shows old data after backend changes; refresh doesn't update values.

**Root Cause**: LDS (Lightning Data Service) and wire adapters cache aggressively; manual cache invalidation is limited.

**Workaround**: Use `refreshApex()` on user actions; implement manual refresh button; for critical data, use imperative Apex calls instead of wire.

### LWC-2: Navigation Issues in Experience Cloud

**Symptoms**: `NavigationMixin` links don't work correctly; page transitions show blank screens.

**Root Cause**: Experience Cloud navigation differs from standard Lightning; some navigation types are not supported.

**Workaround**: Use `NavigationMixin.GenerateUrl` to create proper URLs; test navigation in published site (not preview); use `window.location.href` as fallback with CSP considerations.

### LWC-3: empApi Subscription Limits

**Symptoms**: Platform Event subscriptions stop receiving events; component doesn't update in real-time.

**Root Cause**: Maximum concurrent streaming API subscriptions per user (50 for Enterprise).

**Workaround**: Share subscriptions across components via a shared service module; unsubscribe when component is destroyed; use polling as fallback.

### LWC-4: CSS Overriding SLDS in Experience Sites

**Symptoms**: Custom CSS breaks standard Lightning components; inconsistent styling between components.

**Root Cause**: Experience Cloud applies global CSS that can conflict with SLDS and component-scoped styles.

**Workaround**: Use `:host` selector for component-scoped styles; avoid global CSS overrides; use CSS custom properties for theming; test in both preview and published modes.

### LWC-5: Commerce Wire Adapter Data Shape Changes

**Symptoms**: Wire adapter returns data in unexpected format after platform update; component displays blank or errors.

**Root Cause**: Salesforce occasionally updates wire adapter response shapes in major releases without full backward compatibility.

**Workaround**: Add null-safe checks on all wire adapter responses; implement adapter response validation; pin API version in component meta XML.

```javascript
@wire(getProduct, { productId: '$recordId' })
wiredProduct({ data, error }) {
    if (data) {
        this.product = data.fields ? data.fields : data;
        this.productName = this.product.Name?.value || this.product.Name || 'Unknown';
    } else if (error) {
        this.handleError(error);
    }
}
```

### LWC-6: Lightning Message Service Channel Limits

**Symptoms**: Cross-component communication fails; messages not received by subscriber components.

**Root Cause**: Lightning Message Service channels must be pre-defined as metadata; channel proliferation creates maintainability issues.

**Workaround**: Use a small number of shared channels with message type discrimination; implement a centralized event bus pattern.

---

## Deployment Issues

### DEP-1: Metadata Dependencies During Deployment

**Symptoms**: Deployment fails with missing dependency errors; components deploy in wrong order.

**Root Cause**: B2B Commerce metadata has complex dependencies (WebStore → StoreIntegratedService → RegisteredExternalService → Apex Class).

**Workaround**: Deploy in dependency order — (1) Apex classes, (2) RegisteredExternalService, (3) StoreIntegratedService, (4) WebStore configuration; use `sfdx force:source:deploy` with manifest that respects ordering.

### DEP-2: Permission Set Deploy Ordering

**Symptoms**: Permission set deployment fails because referenced objects/fields don't exist yet.

**Root Cause**: Permission sets reference custom objects/fields that must exist before the permission set can be deployed.

**Workaround**: Deploy in phases — (1) Objects and fields, (2) Apex and LWC, (3) Permission sets, (4) Profiles; use CI/CD pipeline with ordered steps.

### DEP-3: Experience Bundle Conflicts

**Symptoms**: Experience site shows wrong components; published version doesn't match source.

**Root Cause**: Experience Bundle metadata can conflict between developer changes and builder changes.

**Workaround**: Establish single source of truth (either Experience Builder OR source control, not both); lock site in builder during deployments; always publish after deployment.

### DEP-4: Custom Metadata Deployment with Record Data

**Symptoms**: Custom Metadata Type deploys but records are empty; configuration missing in target org.

**Root Cause**: Custom Metadata Type definition and records are separate metadata; records must be included in the deployment package.

**Workaround**: Always include Custom Metadata Type records in `package.xml`; use `sfdx force:cmdt:record:create` to generate record files; validate records exist post-deployment.

### DEP-5: Scratch Org Feature Dependency Failures

**Symptoms**: Scratch org creation fails with "Feature not available" for B2B Commerce features.

**Root Cause**: B2B Commerce requires specific features and settings enabled in the scratch org definition file; missing any dependency blocks creation.

**Workaround**: Use a validated scratch org definition file with all required features (see best-practices-guide.md § OPS-3); keep template updated with each Salesforce release.

### DEP-6: Profile vs. Permission Set Conflicts

**Symptoms**: Buyers see "Insufficient Privileges" despite permission set assignment; field-level access missing.

**Root Cause**: Profile denies access that permission set grants; profile restrictions can override permission set grants for certain settings.

**Workaround**: Use a minimal base profile for community users; grant all additional access via permission sets; never rely on profile for positive grants in B2B Commerce.

---

## Large Data Volume Issues

### LDV-1: Search Performance Degradation at Scale

**Symptoms**: Search queries take > 2 seconds; timeout errors on category pages.

**Root Cause**: Catalogs with > 500K products stress the search index; unoptimized queries compound the issue.

**Workaround**: Ensure search index is optimized; limit category page product counts; implement search-first UX; use Platform Cache for frequently accessed product data.

### LDV-2: Price Book Entry Performance at Scale

**Symptoms**: Price resolution slows with > 1M PricebookEntry records; checkout pricing step times out.

**Root Cause**: Large PricebookEntry tables cause SOQL performance degradation.

**Workaround**: Archive inactive entries; partition price books by buyer group; use indexed fields in WHERE clauses; implement custom pricing with cached data.

### LDV-3: Category Tree Performance

**Symptoms**: Category navigation loads slowly; nested menus timeout.

**Root Cause**: Deep or wide category trees require recursive queries that hit governor limits.

**Workaround**: Flatten to 3–4 levels; cache category tree in Platform Cache; use lazy-loading for subcategories; pre-render navigation menu.

---

## Multi-Store & Multi-Org Issues

### MS-1: Cross-Store Cart Isolation

**Symptoms**: Buyer expects a shared cart across stores but each store has a separate cart.

**Root Cause**: `WebCart` is scoped to a single `WebStore`; there is no cross-store cart capability.

**Workaround**: Document this behavior for buyers; implement custom "transfer to cart" feature that copies items between store carts (validating product entitlements per store).

### MS-2: Shared Catalog Pricing Conflicts

**Symptoms**: Two stores share a catalog but need different prices for the same product.

**Root Cause**: Price books are assigned to stores via `WebStorePricebook`; overlapping price books can cause unexpected price resolution.

**Workaround**: Use distinct buyer groups per store; assign store-specific price books to those buyer groups; test price resolution for shared products across stores.

### MS-3: Experience Bundle Per-Store Customization

**Symptoms**: UI customizations in one store bleed into another store using the same template.

**Root Cause**: Experience Bundle metadata is per-site; but template components are shared.

**Workaround**: Use component properties for per-store customization; avoid hardcoded store-specific logic in shared components; use Custom Metadata Types for store-specific configuration.

---

## Quick Troubleshooting Reference

| Symptom | Most Likely Cause | First Check |
|---------|------------------|-------------|
| "No price available" | Missing PricebookEntry or entitlement | Verify PricebookEntry + EntitlementPolicy |
| Product not in search | Not in category, entitlement, or index stale | Verify product setup checklist (CS-2) |
| Checkout hangs | Extension callout timeout | Check debug logs for callout duration |
| Cart empty after login | Guest cart not merged | Check CART-1 merge logic |
| Duplicate order charges | Double-click without idempotency | Check PAY-2 idempotency implementation |
| Deployment fails | Metadata dependency ordering | Follow DEP-1 deployment sequence |
| Promotion not applying | Inactive, expired, or stacking conflict | Verify promotion dates and stacking rules |
| Session expired during checkout | Org timeout too short | Implement session keep-alive (CK-4) |
| Order status won't update | Invalid transition path | Check ORD-1 state machine |
| Slow category pages | LDV or unoptimized queries | Check search index and cache usage |
| Buyer sees wrong prices | PB priority conflict or cache | Check PRC-1 and PRC-4 |
| Extension timeout | External callout too slow | Implement circuit breaker (INT-1 in best-practices) |
| Buyer can't register | Self-reg configuration | Check guest profile permissions |
| Products missing from category | ProductCategoryProduct not created | Verify assignment records exist |

---

## Seasonal & Peak Traffic Issues

### PEAK-1: Checkout Queuing at Scale

**Symptoms**: Multiple buyers attempting checkout simultaneously causes timeouts and lock contention.

**Root Cause**: Checkout extensions with shared resources (e.g., inventory counters) create contention; governor limits are hit more easily under concurrent load.

**Workaround**: Implement optimistic locking for inventory; use `FOR UPDATE` selectively; consider queuing mechanism for flash-sale scenarios; distribute checkout processing across longer windows.

### PEAK-2: Search Index Under Heavy Load

**Symptoms**: Search results slow to > 2s during peak traffic; sporadic timeout errors.

**Root Cause**: Commerce Search shares compute resources with other org operations; concurrent search requests compound latency.

**Workaround**: Implement client-side search result caching; use CDN-cached category pages for common navigation paths; stagger promotions to distribute traffic.

### PEAK-3: Payment Gateway Capacity

**Symptoms**: Payment authorizations fail or timeout during high-traffic periods.

**Root Cause**: Payment gateway has its own rate limits and capacity constraints independent of Salesforce.

**Workaround**: Pre-coordinate capacity with gateway provider for known peak events; implement gateway failover to secondary provider; queue payment processing with retry logic.
