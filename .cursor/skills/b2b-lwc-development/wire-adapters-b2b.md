# B2B Commerce Wire Adapters and Data Access

## commerce/cartApi

Provides reactive access to cart data and imperative methods for cart mutations.

### getCartItems

Returns all items in the active cart for the current buyer.

```javascript
import { LightningElement, wire } from 'lwc';
import { getCartItems } from 'commerce/cartApi';
import { getSessionContext } from 'commerce/contextApi';

export default class CartItemList extends LightningElement {
    webstoreId;
    effectiveAccountId;
    cartItems = [];
    error;

    @wire(getSessionContext)
    handleContext({ data }) {
        if (data) {
            this.webstoreId = data.webstoreId;
            this.effectiveAccountId = data.effectiveAccountId;
        }
    }

    @wire(getCartItems, {
        webstoreId: '$webstoreId',
        effectiveAccountId: '$effectiveAccountId'
    })
    handleCartItems({ data, error }) {
        if (data) {
            this.cartItems = data.cartItems || [];
            this.error = undefined;
        }
        if (error) {
            this.error = error;
            this.cartItems = [];
        }
    }
}
```

### getCartSummary

Returns totals, tax, shipping, and item counts:

```javascript
import { getCartSummary } from 'commerce/cartApi';

@wire(getCartSummary, {
    webstoreId: '$webstoreId',
    effectiveAccountId: '$effectiveAccountId'
})
cartSummary;

get totalAmount() {
    return this.cartSummary?.data?.totalProductAmount || 0;
}

get itemCount() {
    return this.cartSummary?.data?.totalProductCount || 0;
}
```

### addItemToCart (Imperative)

Adds a product to the cart. This is an imperative function, not a wire adapter:

```javascript
import { addItemToCart } from 'commerce/cartApi';

async handleAddToCart() {
    try {
        await addItemToCart(this.webstoreId, this.effectiveAccountId, {
            productId: this.productId,
            quantity: this.quantity
        });
        this.dispatchEvent(new ShowToastEvent({
            title: 'Success',
            message: 'Item added to cart',
            variant: 'success'
        }));
    } catch (err) {
        this.dispatchEvent(new ShowToastEvent({
            title: 'Error',
            message: err.body?.message || 'Failed to add item',
            variant: 'error'
        }));
    }
}
```

### updateItemInCart (Imperative)

```javascript
import { updateItemInCart } from 'commerce/cartApi';

await updateItemInCart(this.webstoreId, this.effectiveAccountId,
    cartItemId, { quantity: newQuantity });
```

### deleteItemFromCart (Imperative)

```javascript
import { deleteItemFromCart } from 'commerce/cartApi';

await deleteItemFromCart(this.webstoreId, this.effectiveAccountId, cartItemId);
```

---

## commerce/productApi

Wire adapters for product detail, pricing, and category path data.

### getProduct

Returns full product detail including fields, images, and variations:

```javascript
import { LightningElement, api, wire } from 'lwc';
import { getProduct } from 'commerce/productApi';
import { getSessionContext } from 'commerce/contextApi';

export default class ProductDetail extends LightningElement {
    @api recordId; // product ID from page context

    webstoreId;
    effectiveAccountId;
    product;

    @wire(getSessionContext)
    handleContext({ data }) {
        if (data) {
            this.webstoreId = data.webstoreId;
            this.effectiveAccountId = data.effectiveAccountId;
        }
    }

    @wire(getProduct, {
        webstoreId: '$webstoreId',
        productId: '$recordId',
        effectiveAccountId: '$effectiveAccountId'
    })
    handleProduct({ data, error }) {
        if (data) {
            this.product = data;
        }
        if (error) {
            console.error('Product fetch error:', error);
        }
    }

    get productName() {
        return this.product?.fields?.Name || '';
    }

    get productDescription() {
        return this.product?.fields?.Description || '';
    }

    get mediaItems() {
        return this.product?.mediaItems || [];
    }

    get variationInfo() {
        return this.product?.variationInfo || null;
    }
}
```

### getProductPrice

Returns the resolved price for a product considering buyer group entitlements:

```javascript
import { getProductPrice } from 'commerce/productApi';

@wire(getProductPrice, {
    webstoreId: '$webstoreId',
    productId: '$recordId',
    effectiveAccountId: '$effectiveAccountId'
})
handlePrice({ data, error }) {
    if (data) {
        this.listPrice = data.listPrice;
        this.unitPrice = data.unitPrice;
        this.currencyCode = data.currencyIsoCode;
    }
    if (error) {
        this.priceError = error;
    }
}
```

### getProductCategoryPath

Returns the breadcrumb path from root category to the product's category:

```javascript
import { getProductCategoryPath } from 'commerce/productApi';

@wire(getProductCategoryPath, {
    webstoreId: '$webstoreId',
    productId: '$recordId',
    effectiveAccountId: '$effectiveAccountId'
})
categoryPath;

get breadcrumbs() {
    return (this.categoryPath?.data?.path || []).map(cat => ({
        id: cat.id,
        name: cat.name
    }));
}
```

---

## commerce/searchApi

### productSearch

Executes a product search with filters, sorting, and pagination:

```javascript
import { LightningElement, wire } from 'lwc';
import { productSearch } from 'commerce/searchApi';
import { getSessionContext } from 'commerce/contextApi';

export default class ProductSearchResults extends LightningElement {
    webstoreId;
    effectiveAccountId;
    searchTerm = '';
    categoryId = '';
    pageNumber = 0;
    pageSize = 20;

    @wire(getSessionContext)
    handleContext({ data }) {
        if (data) {
            this.webstoreId = data.webstoreId;
            this.effectiveAccountId = data.effectiveAccountId;
        }
    }

    @wire(productSearch, {
        webstoreId: '$webstoreId',
        searchQuery: '$searchInput',
        effectiveAccountId: '$effectiveAccountId'
    })
    searchResults;

    get searchInput() {
        if (!this.webstoreId) return undefined;
        return {
            searchTerm: this.searchTerm,
            categoryId: this.categoryId,
            refinements: [],
            page: this.pageNumber,
            pageSize: this.pageSize,
            sortRuleId: null,
            includeQuantityRule: true
        };
    }

    get products() {
        return this.searchResults?.data?.productsPage?.products || [];
    }

    get totalCount() {
        return this.searchResults?.data?.productsPage?.total || 0;
    }

    get facets() {
        return this.searchResults?.data?.productsPage?.facets || [];
    }
}
```

---

## commerce/orderApi

### Wire Adapters for Order Data

```javascript
import { getOrderSummaries, getOrderSummary, getOrderItems } from 'commerce/orderApi';

@wire(getOrderSummaries, {
    webstoreId: '$webstoreId',
    effectiveAccountId: '$effectiveAccountId'
})
orders;

@wire(getOrderSummary, {
    webstoreId: '$webstoreId',
    orderSummaryId: '$selectedOrderId',
    effectiveAccountId: '$effectiveAccountId'
})
orderDetail;

@wire(getOrderItems, {
    webstoreId: '$webstoreId',
    orderSummaryId: '$selectedOrderId',
    effectiveAccountId: '$effectiveAccountId'
})
orderItems;
```

---

## commerce/contextApi

### getSessionContext

Provides the store context that almost every other wire adapter depends on:

```javascript
import { getSessionContext } from 'commerce/contextApi';

@wire(getSessionContext)
handleContext({ data, error }) {
    if (data) {
        // data.webstoreId         – the current store Id
        // data.effectiveAccountId – the buyer's active account
        // data.userId             – the running user Id
        this.webstoreId = data.webstoreId;
        this.effectiveAccountId = data.effectiveAccountId;
    }
    if (error) {
        console.error('Context unavailable:', error);
    }
}
```

The `effectiveAccountId` changes when a buyer uses the account switcher. All
downstream wire adapters using `'$effectiveAccountId'` automatically re-fire.

---

## lightning/navigation for B2B Page References

### Navigate to a Product Page

```javascript
import { NavigationMixin } from 'lightning/navigation';

export default class MyComponent extends NavigationMixin(LightningElement) {
    navigateToProduct(productId) {
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: productId,
                objectApiName: 'Product2',
                actionName: 'view'
            }
        });
    }
}
```

### Navigate to a Category Page

```javascript
navigateToCategory(categoryId) {
    this[NavigationMixin.Navigate]({
        type: 'standard__recordPage',
        attributes: {
            recordId: categoryId,
            objectApiName: 'ProductCategory',
            actionName: 'view'
        }
    });
}
```

### Navigate to Cart

```javascript
navigateToCart() {
    this[NavigationMixin.Navigate]({
        type: 'comm__namedPage',
        attributes: {
            name: 'Current_Cart'
        }
    });
}
```

### Navigate to Checkout

```javascript
navigateToCheckout() {
    this[NavigationMixin.Navigate]({
        type: 'comm__namedPage',
        attributes: {
            name: 'Current_Checkout'
        }
    });
}
```

### Generate a URL Without Navigating

```javascript
connectedCallback() {
    this[NavigationMixin.GenerateUrl]({
        type: 'standard__recordPage',
        attributes: {
            recordId: this.productId,
            objectApiName: 'Product2',
            actionName: 'view'
        }
    }).then(url => {
        this.productUrl = url;
    });
}
```

---

## Custom Apex Wire Adapters

When commerce modules don't cover a use case, create a custom Apex controller
and wire it into LWC.

### Apex Controller

```apex
public with sharing class ProductRecommendationController {
    @AuraEnabled(cacheable=true)
    public static List<Product2> getRecommendations(
        Id productId, Id accountId
    ) {
        Set<Id> categoryIds = new Set<Id>();
        for (ProductCategoryProduct pcp : [
            SELECT ProductCategoryId FROM ProductCategoryProduct
            WHERE ProductId = :productId
            WITH SECURITY_ENFORCED
        ]) {
            categoryIds.add(pcp.ProductCategoryId);
        }

        List<Product2> products = [
            SELECT Id, Name, StockKeepingUnit, Description
            FROM Product2
            WHERE Id IN (
                SELECT ProductId FROM ProductCategoryProduct
                WHERE ProductCategoryId IN :categoryIds
            )
            AND Id != :productId
            AND IsActive = true
            WITH SECURITY_ENFORCED
            LIMIT 10
        ];

        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.READABLE, products
        );
        return (List<Product2>) decision.getRecords();
    }
}
```

### LWC Wire Usage

```javascript
import getRecommendations from '@salesforce/apex/ProductRecommendationController.getRecommendations';

@wire(getRecommendations, {
    productId: '$recordId',
    accountId: '$effectiveAccountId'
})
recommendations;
```

---

## Error Handling Patterns

### Structured Error Handling for Wire Adapters

```javascript
@wire(getProduct, {
    webstoreId: '$webstoreId',
    productId: '$recordId',
    effectiveAccountId: '$effectiveAccountId'
})
handleProduct({ data, error }) {
    if (data) {
        this.product = data;
        this.error = undefined;
    }
    if (error) {
        this.product = undefined;
        this.error = this.reduceError(error);
    }
}

reduceError(error) {
    if (typeof error === 'string') return error;
    if (error.body) {
        if (typeof error.body.message === 'string') return error.body.message;
        if (Array.isArray(error.body)) {
            return error.body.map(e => e.message).join(', ');
        }
    }
    return 'Unknown error';
}
```

### Displaying Errors in Template

```html
<template lwc:if={error}>
    <div class="slds-notify slds-notify_alert slds-alert_error" role="alert">
        <lightning-icon icon-name="utility:error" variant="inverse"
                        size="x-small"></lightning-icon>
        <span class="slds-m-left_x-small">{error}</span>
    </div>
</template>
```

---

## Reactive Variables and Wire Refresh

### Reactive Property Pattern

Wire adapters re-fire when a reactive (`$`-prefixed) parameter changes:

```javascript
categoryId;

handleCategoryChange(event) {
    this.categoryId = event.detail.value;
    // Wire adapter using '$categoryId' automatically re-fires
}
```

### refreshApex

Force a wire adapter to re-fetch data after an imperative mutation:

```javascript
import { refreshApex } from '@salesforce/apex';

_wiredCartResult;

@wire(getCartItems, {
    webstoreId: '$webstoreId',
    effectiveAccountId: '$effectiveAccountId'
})
wiredCart(result) {
    this._wiredCartResult = result;
    if (result.data) this.cartItems = result.data.cartItems;
    if (result.error) this.error = result.error;
}

async handleRemoveItem(event) {
    await deleteItemFromCart(
        this.webstoreId, this.effectiveAccountId, event.detail.itemId
    );
    await refreshApex(this._wiredCartResult);
}
```

---

## Imperative Apex Calls for Mutations

Use imperative calls (not wire) for create/update/delete operations:

```javascript
import updateCartDeliveryAddress
    from '@salesforce/apex/CheckoutController.updateCartDeliveryAddress';

async handleSaveAddress() {
    try {
        await updateCartDeliveryAddress({
            cartId: this.cartId,
            address: this.shippingAddress
        });
    } catch (error) {
        this.error = this.reduceError(error);
    }
}
```

The backing Apex method must **not** be `cacheable=true` when performing DML:

```apex
@AuraEnabled
public static void updateCartDeliveryAddress(Id cartId, Map<String,String> address) {
    CartDeliveryGroup cdg = [
        SELECT Id FROM CartDeliveryGroup
        WHERE CartId = :cartId
        WITH SECURITY_ENFORCED
        LIMIT 1
    ];

    cdg.DeliverToStreet = address.get('street');
    cdg.DeliverToCity   = address.get('city');
    cdg.DeliverToState  = address.get('state');
    cdg.DeliverToPostalCode = address.get('postalCode');
    cdg.DeliverToCountry = address.get('country');

    SObjectAccessDecision decision = Security.stripInaccessible(
        AccessType.UPDATABLE, new List<CartDeliveryGroup>{ cdg }
    );
    update decision.getRecords();
}
```

---

## Wire Adapter Caching Behavior

| Adapter Type | Caching | Refresh Method |
|---|---|---|
| `@wire` with `commerce/*` | Framework-managed | Re-fires on reactive param change |
| `@wire` with Apex (`cacheable=true`) | Client-side LDS cache | `refreshApex(wiredResult)` |
| Imperative Apex (no `cacheable`) | No caching | Re-call the function |
| `getSessionContext` | Cached for session | Automatic on account switch |

### Cache Invalidation Strategies

1. **Reactive params** — Change a tracked property used in `$param` to trigger
   re-fetch.
2. **refreshApex** — Store the wired result reference and call `refreshApex`
   after mutations.
3. **Event-driven** — Use LMS or custom events to signal other components to
   refresh their data.
4. **Polling** — For near-real-time needs, use `setInterval` with imperative
   calls (sparingly).

### Performance Tips

| Concern | Recommendation |
|---|---|
| Redundant wire calls | Hoist data fetching to a parent; pass data down via `@api` |
| Large result sets | Use pagination (`page`, `pageSize`) on search and order APIs |
| Stale prices after cart edit | Call `refreshApex` on price wire after quantity update |
| Multiple products on list page | Wire fires per component instance — batch via Apex if >50 |
