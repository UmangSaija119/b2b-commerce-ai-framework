---
name: b2b-lwc-development
description: >
  Build Lightning Web Components for Salesforce B2B Commerce including product
  pages, cart components, checkout steps, and store customizations using commerce
  wire adapters and Experience Builder. Use when developing custom LWC for B2B
  stores, working with commerce APIs, or customizing the storefront UI.
---

# B2B Commerce LWC Development Skill

## Architecture: LWR vs Aura-Based Sites

B2B Commerce on Lightning Experience uses **LWR (Lightning Web Runtime)** sites
by default (API 56.0+). Legacy stores may still run on Aura-based Experience
Cloud sites.

```
LWR Site (recommended)
├── Server-side rendered (SSR) for initial load
├── Client-side hydration for interactivity
├── Commerce WebRuntime (CWR) framework
├── Native commerce modules (commerce/cartApi, commerce/productApi, etc.)
├── Enhanced SEO support (meta tags, canonical URLs, structured data)
└── Slot-based composition in Experience Builder

Aura-Based Site (legacy)
├── Fully client-side rendered
├── Uses Aura wrapper components around LWC
├── Limited commerce-specific modules
├── Community Builder (predecessor to Experience Builder)
└── Component attributes configured via design files
```

### Key Differences

| Capability | LWR Site | Aura Site |
|---|---|---|
| Rendering | SSR + hydration | Client-side only |
| Commerce modules | Full support | Limited / polyfilled |
| Experience Builder | Slot-based composition | Attribute-based config |
| SEO | Native meta, canonical, slug | Requires custom workaround |
| Performance | Faster first paint (SSR) | Slower initial load |
| Custom themes | CSS custom properties | SLDS overrides |
| API minimum | 56.0 | 48.0 |

### When to Use Which

```
Is this a new B2B store (greenfield)?
├── YES → Use LWR site
│   - Full commerce module support
│   - Better performance and SEO
│   - Modern slot-based Experience Builder
│
└── NO → Is it an existing Aura-based store?
    ├── YES → Can you migrate to LWR?
    │   ├── YES → Migrate; rebuild custom components for LWR
    │   └── NO → Build LWC that work within Aura wrappers
    │            Use lightning/navigation, imperative Apex
    └── NO → Use LWR site
```

---

## Commerce Modules and Imports

LWR-based B2B stores expose purpose-built JavaScript modules for commerce
operations. Import them directly in your LWC.

### Cart API

```javascript
import { getCartItems, getCartSummary, addItemToCart,
         updateItemInCart, deleteItemFromCart,
         createCart, deleteCart } from 'commerce/cartApi';
```

### Product API

```javascript
import { getProduct, getProductPrice,
         getProductCategoryPath } from 'commerce/productApi';
```

### Search API

```javascript
import { productSearch } from 'commerce/searchApi';
```

### Order API

```javascript
import { getOrderSummaries, getOrderSummary,
         getOrderItems } from 'commerce/orderApi';
```

### Context API

```javascript
import { getSessionContext } from 'commerce/contextApi';
// Provides: webstoreId, effectiveAccountId, userId
```

### Navigation (Standard LWC)

```javascript
import { NavigationMixin } from 'lightning/navigation';
```

### Experience Builder Awareness

```javascript
import { CurrentPageReference } from 'lightning/navigation';
import communityId from '@salesforce/community/Id';
import basePath from '@salesforce/community/basePath';
```

### Apex Integration

```javascript
import myMethod from '@salesforce/apex/MyController.myMethod';
```

---

## Component Lifecycle in Commerce Context

LWC in B2B Commerce follow the standard lifecycle with additional commerce-
specific considerations:

### Initialization Flow

```
constructor()
 → connectedCallback()
    → @wire adapters fire (context, product, cart data)
       → renderedCallback()
          → User interaction → imperative Apex / API calls
             → disconnectedCallback() (on navigation)
```

### Commerce Context Availability

Context values (`webstoreId`, `effectiveAccountId`) are resolved
asynchronously. Always guard against undefined:

```javascript
import { LightningElement, wire } from 'lwc';
import { getSessionContext } from 'commerce/contextApi';

export default class MyCommerceComponent extends LightningElement {
    webstoreId;
    effectiveAccountId;

    @wire(getSessionContext)
    handleContext({ data, error }) {
        if (data) {
            this.webstoreId = data.webstoreId;
            this.effectiveAccountId = data.effectiveAccountId;
        }
        if (error) {
            console.error('Context error:', error);
        }
    }

    get isContextReady() {
        return this.webstoreId && this.effectiveAccountId;
    }
}
```

### Wire Adapter Sequencing

Wire adapters that depend on context values use reactive properties. The wire
re-fires automatically when the dependency changes:

```javascript
@wire(getProduct, {
    webstoreId: '$webstoreId',
    productId: '$recordId',
    effectiveAccountId: '$effectiveAccountId'
})
product;
```

The `$` prefix makes the parameter reactive — the wire re-invokes whenever the
property value changes.

### Lifecycle Pitfalls in Commerce

| Pitfall | Cause | Fix |
|---|---|---|
| Wire returns undefined | Context not yet resolved | Guard with `lwc:if` or getter |
| Component flickers | Multiple wire re-fires | Debounce state updates |
| Navigation loses state | LWR page transitions | Use `CurrentPageReference` |
| SSR mismatch | DOM differs between SSR and client | Avoid `window`/`document` in `connectedCallback` |
| Stale cart data | Cart modified elsewhere | Use `refreshApex` or re-fetch |

---

## Experience Builder Integration

### Exposing Properties

Expose configurable properties via the component's `.js-meta.xml`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<LightningComponentBundle xmlns="http://soap.sforce.com/2006/04/metadata">
    <apiVersion>62.0</apiVersion>
    <isExposed>true</isExposed>
    <masterLabel>Product Specs Card</masterLabel>
    <description>Displays product specifications in a tabular format</description>
    <targets>
        <target>lightningCommunity__Page</target>
        <target>lightningCommunity__Default</target>
    </targets>
    <targetConfigs>
        <targetConfig targets="lightningCommunity__Default">
            <property name="columns" type="Integer" default="2"
                      label="Number of Columns" />
            <property name="showHeader" type="Boolean" default="true"
                      label="Show Section Header" />
        </targetConfig>
    </targetConfigs>
</LightningComponentBundle>
```

### Slot-Based Composition

LWR Experience Builder uses named slots to compose pages:

```html
<template>
    <div class="product-detail-wrapper">
        <slot name="productImage"></slot>
        <div class="product-info">
            <slot name="productName"></slot>
            <slot name="productPrice"></slot>
            <slot name="addToCartButton"></slot>
        </div>
    </div>
</template>
```

Administrators drag components into these slots in Experience Builder without
touching code.

---

## File Organization for B2B LWC

```
force-app/main/default/lwc/
├── productComponents/
│   ├── productDetailCard/
│   ├── productImageGallery/
│   ├── productSpecsTable/
│   └── productPriceDisplay/
├── cartComponents/
│   ├── cartLineItem/
│   ├── cartSummaryPanel/
│   ├── cartUpsellBanner/
│   └── miniCart/
├── checkoutComponents/
│   ├── checkoutAddressForm/
│   ├── checkoutPaymentStep/
│   ├── checkoutShippingSelector/
│   └── checkoutOrderReview/
├── orderComponents/
│   ├── orderHistoryList/
│   ├── orderDetailView/
│   └── reorderButton/
├── accountComponents/
│   ├── effectiveAccountSwitcher/
│   └── buyerDashboard/
├── navigationComponents/
│   ├── storeHeader/
│   ├── storeFooter/
│   ├── megaMenu/
│   └── breadcrumbNav/
└── sharedComponents/
    ├── quantitySelector/
    ├── priceFormatter/
    ├── loadingSpinner/
    └── errorBoundary/
```

---

## Common Patterns at a Glance

```
Need to build a custom product detail page?
 → See component-patterns.md § Product Detail Components

Need to work with cart or checkout wire adapters?
 → See wire-adapters-b2b.md § Cart API / Checkout Patterns

Need to customize B2B store navigation, SEO, or page types?
 → See commerce-webruntime.md § Page Types and URL Routing

Need to understand wire adapter caching and refresh?
 → See wire-adapters-b2b.md § Caching and Refresh

Need component communication (events, LMS)?
 → See component-patterns.md § Communication Patterns
```

---

## Reference Files

| File | Contents |
|---|---|
| [component-patterns.md](component-patterns.md) | Product, cart, checkout, account, header/footer component patterns; slot composition; CSS/SLDS integration; full code examples |
| [wire-adapters-b2b.md](wire-adapters-b2b.md) | Commerce wire adapters (cart, product, search, order, context); Apex wire adapters; error handling; caching; reactive variables; imperative calls |
| [commerce-webruntime.md](commerce-webruntime.md) | CWR architecture; page types; SEO metadata; URL routing; SSR considerations; performance; custom pages; audience targeting; deployment |

---

## Platform Limitations & Workarounds

### Hard Limits

| Limit | Value | Workaround |
|---|---|---|
| LWR sites do NOT support Aura components | Aura components cannot be used in LWR Experience Builder | Rebuild as LWC; wrap shared logic in Apex services callable from both Aura and LWC |
| LWR sites do NOT support Visualforce pages | VF pages cannot be embedded in LWR stores | Rebuild as LWC; for PDF generation, use VF page via Apex `PageReference` and serve as download |
| Lightning Locker restricts DOM access | Cannot access DOM elements outside component boundary | Use `this.template.querySelector` within component; use events for cross-component communication |
| Max component nesting depth | No hard limit, but performance degrades beyond ~10 levels | Flatten component hierarchy; use composition (slots) instead of deep nesting |

### Feature Limitations

| Missing Feature | Impact | Workaround |
|---|---|---|
| No native product comparison component | Buyers cannot compare products side-by-side | Build custom `productComparison` LWC with wire adapters to fetch multiple product details |
| No native recently viewed tracking | No out-of-box browsing history for buyers | Build custom LWC using `localStorage` or a custom `RecentlyViewed__c` object |
| No native infinite scroll | Product lists require manual pagination | Build custom LWC using `IntersectionObserver` API to detect scroll position and fetch next page |
| Limited theme customization in LWR | Cannot use SLDS overrides like Aura sites | Use CSS custom properties (`--lwc-*`) and `@import` from Static Resources |
| No native component versioning | Cannot run multiple versions of a component simultaneously | Manage versions via SFDX branching; use feature flags in Custom Metadata |
| Wire adapters cache aggressively | Stale data after mutations (cart updates, price changes) | Use `refreshApex` after mutations; implement manual cache-busting with reactive properties |
| No native real-time cart count badge | Header cart icon does not auto-update on add-to-cart | Use `empApi` to subscribe to a Platform Event published on cart changes; update badge reactively |

### Cross-Reference

- **Known issues & extended workarounds:** See `b2b-limitations-bestpractices` skill (`.cursor/skills/b2b-limitations-bestpractices/SKILL.md`)
- **Multi-store LWC architecture & enterprise storefront patterns:** See `b2b-complex-scenarios` skill (`.cursor/skills/b2b-complex-scenarios/SKILL.md`)

## Common Pitfalls

1. **Using `document` or `window` in SSR** — LWR performs server-side rendering
   where browser globals are unavailable. Gate browser-only code behind
   `renderedCallback` or a client-side flag.
2. **Hardcoding `webstoreId`** — Always resolve it dynamically via
   `commerce/contextApi` or `@salesforce/community/Id`.
3. **Ignoring `effectiveAccountId`** — B2B buyers can switch accounts. All
   commerce API calls must pass the effective account to return the correct
   entitlements, prices, and cart.
4. **Missing CRUD/FLS in Apex controllers** — LWC call Apex controllers that
   must enforce `WITH SECURITY_ENFORCED` and `Security.stripInaccessible`.
5. **Not handling wire errors** — Wire adapters can fail (network, permissions).
   Always destructure `{ data, error }` and display user-friendly messages.
6. **Over-fetching with wire adapters** — Wire adapters cache aggressively.
   Avoid redundant calls; use `refreshApex` only when data is known to be stale.
7. **Ignoring mobile viewport** — B2B buyers increasingly use tablets. Use SLDS
   grid and responsive breakpoints.
