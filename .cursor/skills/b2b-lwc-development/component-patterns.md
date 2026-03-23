# B2B Commerce LWC Component Patterns

## Product Detail Page Components

### Product Image Gallery

A swipeable gallery with thumbnail strip. Uses `ProductMedia` data from the
product wire adapter.

```html
<!-- productImageGallery.html -->
<template>
    <div class="gallery-container">
        <div class="main-image">
            <template lwc:if={hasImages}>
                <img src={activeImageUrl} alt={activeImageAlt}
                     class="slds-img" loading="lazy" />
            </template>
            <template lwc:else>
                <div class="placeholder-image">
                    <lightning-icon icon-name="standard:product"
                                   size="large"></lightning-icon>
                </div>
            </template>
        </div>
        <div class="thumbnail-strip" role="listbox" aria-label="Product images">
            <template for:each={images} for:item="img">
                <button key={img.id} class={img.thumbnailClass}
                        onclick={handleThumbnailClick}
                        data-index={img.index}
                        aria-selected={img.isActive}>
                    <img src={img.thumbnailUrl} alt={img.alt}
                         class="thumbnail-img" />
                </button>
            </template>
        </div>
    </div>
</template>
```

```javascript
// productImageGallery.js
import { LightningElement, api } from 'lwc';

export default class ProductImageGallery extends LightningElement {
    @api mediaItems = [];
    activeIndex = 0;

    get hasImages() {
        return this.mediaItems && this.mediaItems.length > 0;
    }

    get activeImageUrl() {
        return this.hasImages ? this.mediaItems[this.activeIndex].url : '';
    }

    get activeImageAlt() {
        return this.hasImages ? this.mediaItems[this.activeIndex].alternateText : '';
    }

    get images() {
        return (this.mediaItems || []).map((item, index) => ({
            id: item.id,
            index,
            thumbnailUrl: item.thumbnailUrl || item.url,
            alt: item.alternateText || `Image ${index + 1}`,
            isActive: index === this.activeIndex,
            thumbnailClass: `thumbnail${index === this.activeIndex ? ' active' : ''}`
        }));
    }

    handleThumbnailClick(event) {
        this.activeIndex = parseInt(event.currentTarget.dataset.index, 10);
    }
}
```

### Product Specifications Table

Renders product attributes in a responsive two-column layout:

```html
<!-- productSpecsTable.html -->
<template>
    <lightning-card title="Specifications">
        <div class="slds-table_header-fixed_container">
            <table class="slds-table slds-table_cell-buffer slds-table_bordered"
                   aria-label="Product specifications">
                <tbody>
                    <template for:each={specs} for:item="spec">
                        <tr key={spec.name}>
                            <th scope="row" class="spec-label">{spec.label}</th>
                            <td class="spec-value">{spec.value}</td>
                        </tr>
                    </template>
                </tbody>
            </table>
        </div>
    </lightning-card>
</template>
```

```javascript
// productSpecsTable.js
import { LightningElement, api } from 'lwc';

export default class ProductSpecsTable extends LightningElement {
    @api productFields = [];

    get specs() {
        return (this.productFields || [])
            .filter(f => f.value !== null && f.value !== undefined)
            .map(f => ({
                name: f.apiName,
                label: f.label,
                value: String(f.value)
            }));
    }
}
```

### Product Price Display

Shows list price, sale price, and savings with buyer-group-aware pricing:

```javascript
// productPriceDisplay.js
import { LightningElement, api } from 'lwc';

export default class ProductPriceDisplay extends LightningElement {
    @api listPrice;
    @api unitPrice;
    @api currencyCode = 'USD';

    get hasSavings() {
        return this.listPrice && this.unitPrice && this.listPrice > this.unitPrice;
    }

    get savingsPercent() {
        if (!this.hasSavings) return 0;
        return Math.round((1 - this.unitPrice / this.listPrice) * 100);
    }

    get formattedListPrice() {
        return this.formatCurrency(this.listPrice);
    }

    get formattedUnitPrice() {
        return this.formatCurrency(this.unitPrice);
    }

    formatCurrency(amount) {
        if (amount == null) return '';
        return new Intl.NumberFormat(undefined, {
            style: 'currency',
            currency: this.currencyCode
        }).format(amount);
    }
}
```

---

## Product List / Search Results Customization

### Custom Search Result Card

Override the default product card in search results:

```html
<!-- searchResultCard.html -->
<template>
    <div class="product-card slds-card">
        <a href={productUrl} class="product-link">
            <div class="product-card__image">
                <img src={imageUrl} alt={productName} loading="lazy" />
            </div>
            <div class="product-card__body">
                <h3 class="product-card__name">{productName}</h3>
                <p class="product-card__sku">SKU: {sku}</p>
                <c-product-price-display
                    list-price={listPrice}
                    unit-price={unitPrice}
                    currency-code={currencyCode}>
                </c-product-price-display>
            </div>
        </a>
        <div class="product-card__actions">
            <c-quantity-selector
                value={quantity}
                min="1"
                onchange={handleQuantityChange}>
            </c-quantity-selector>
            <lightning-button
                label="Add to Cart"
                variant="brand"
                onclick={handleAddToCart}>
            </lightning-button>
        </div>
    </div>
</template>
```

---

## Cart Page Components

### Cart Line Item

A row component for each item in the cart:

```javascript
// cartLineItem.js
import { LightningElement, api } from 'lwc';
import { updateItemInCart, deleteItemFromCart } from 'commerce/cartApi';

export default class CartLineItem extends LightningElement {
    @api item;
    @api webstoreId;
    @api effectiveAccountId;

    isUpdating = false;

    get imageUrl() {
        return this.item?.productDetails?.thumbnailImage?.url || '';
    }

    get totalPrice() {
        return this.item?.totalPrice || 0;
    }

    async handleQuantityChange(event) {
        const newQty = event.detail.value;
        if (newQty < 1 || newQty === this.item.quantity) return;

        this.isUpdating = true;
        try {
            await updateItemInCart(this.webstoreId, this.effectiveAccountId,
                this.item.cartItemId, { quantity: newQty });
            this.dispatchEvent(new CustomEvent('cartupdate'));
        } catch (err) {
            this.dispatchEvent(new CustomEvent('carterror', {
                detail: { message: err.body?.message || 'Update failed' }
            }));
        } finally {
            this.isUpdating = false;
        }
    }

    async handleRemove() {
        this.isUpdating = true;
        try {
            await deleteItemFromCart(this.webstoreId, this.effectiveAccountId,
                this.item.cartItemId);
            this.dispatchEvent(new CustomEvent('cartupdate'));
        } catch (err) {
            this.dispatchEvent(new CustomEvent('carterror', {
                detail: { message: err.body?.message || 'Remove failed' }
            }));
        } finally {
            this.isUpdating = false;
        }
    }
}
```

### Cart Summary Panel

Displays totals, taxes, and a checkout button:

```html
<!-- cartSummaryPanel.html -->
<template>
    <lightning-card title="Order Summary">
        <div class="slds-p-horizontal_medium">
            <div class="summary-row">
                <span>Subtotal ({itemCount} items)</span>
                <span>{formattedSubtotal}</span>
            </div>
            <div class="summary-row" lwc:if={hasShipping}>
                <span>Shipping</span>
                <span>{formattedShipping}</span>
            </div>
            <div class="summary-row" lwc:if={hasTax}>
                <span>Estimated Tax</span>
                <span>{formattedTax}</span>
            </div>
            <hr />
            <div class="summary-row summary-total">
                <strong>Total</strong>
                <strong>{formattedTotal}</strong>
            </div>
            <lightning-button
                label="Proceed to Checkout"
                variant="brand"
                class="checkout-btn slds-m-top_medium"
                onclick={handleCheckout}
                disabled={isCartEmpty}>
            </lightning-button>
        </div>
    </lightning-card>
</template>
```

### Cart Upsell Banner

Cross-sell component that shows related products based on cart contents:

```javascript
// cartUpsellBanner.js
import { LightningElement, api, wire } from 'lwc';
import getRecommendations from '@salesforce/apex/CartRecommendationController.getRecommendations';

export default class CartUpsellBanner extends LightningElement {
    @api cartId;
    recommendations = [];

    @wire(getRecommendations, { cartId: '$cartId' })
    handleRecommendations({ data, error }) {
        if (data) {
            this.recommendations = data.slice(0, 4);
        }
        if (error) {
            this.recommendations = [];
        }
    }

    get hasRecommendations() {
        return this.recommendations.length > 0;
    }
}
```

---

## Checkout Step Components

### Address Form

Custom address entry step for checkout:

```html
<!-- checkoutAddressForm.html -->
<template>
    <div class="address-form slds-form">
        <lightning-input label="Full Name" value={address.name}
                         onchange={handleFieldChange} data-field="name"
                         required></lightning-input>
        <lightning-input label="Street Address" value={address.street}
                         onchange={handleFieldChange} data-field="street"
                         required></lightning-input>
        <div class="slds-grid slds-gutters">
            <div class="slds-col slds-size_1-of-2">
                <lightning-input label="City" value={address.city}
                                 onchange={handleFieldChange} data-field="city"
                                 required></lightning-input>
            </div>
            <div class="slds-col slds-size_1-of-2">
                <lightning-combobox label="State" value={address.state}
                                   options={stateOptions}
                                   onchange={handleFieldChange}
                                   data-field="state"
                                   required></lightning-combobox>
            </div>
        </div>
        <div class="slds-grid slds-gutters">
            <div class="slds-col slds-size_1-of-2">
                <lightning-input label="Postal Code" value={address.postalCode}
                                 onchange={handleFieldChange}
                                 data-field="postalCode"
                                 required></lightning-input>
            </div>
            <div class="slds-col slds-size_1-of-2">
                <lightning-combobox label="Country" value={address.country}
                                   options={countryOptions}
                                   onchange={handleFieldChange}
                                   data-field="country"
                                   required></lightning-combobox>
            </div>
        </div>
    </div>
</template>
```

```javascript
// checkoutAddressForm.js
import { LightningElement, api } from 'lwc';

export default class CheckoutAddressForm extends LightningElement {
    @api address = {
        name: '', street: '', city: '',
        state: '', postalCode: '', country: 'US'
    };

    handleFieldChange(event) {
        const field = event.currentTarget.dataset.field;
        this.address = { ...this.address, [field]: event.detail.value };
        this.dispatchEvent(new CustomEvent('addresschange', {
            detail: { address: this.address }
        }));
    }

    @api
    validate() {
        const inputs = this.template.querySelectorAll(
            'lightning-input, lightning-combobox'
        );
        let isValid = true;
        inputs.forEach(input => {
            if (!input.reportValidity()) isValid = false;
        });
        return isValid;
    }
}
```

### Payment Form

A tokenized payment form that never handles raw card data:

```javascript
// checkoutPaymentStep.js
import { LightningElement, api } from 'lwc';
import tokenizeCard from '@salesforce/apex/PaymentController.tokenizeCard';

export default class CheckoutPaymentStep extends LightningElement {
    @api webstoreId;
    @api cartId;
    isPOPayment = false;
    poNumber = '';

    get paymentMethods() {
        return [
            { label: 'Credit Card', value: 'card' },
            { label: 'Purchase Order', value: 'po' }
        ];
    }

    handleMethodChange(event) {
        this.isPOPayment = event.detail.value === 'po';
    }

    handlePOInput(event) {
        this.poNumber = event.detail.value;
    }

    @api
    async getPaymentToken() {
        if (this.isPOPayment) {
            return { method: 'po', poNumber: this.poNumber };
        }
        const token = await tokenizeCard({ cartId: this.cartId });
        return { method: 'card', token };
    }
}
```

---

## Account / Order History Components

### Order History List

```javascript
// orderHistoryList.js
import { LightningElement, wire } from 'lwc';
import { getSessionContext } from 'commerce/contextApi';
import getOrders from '@salesforce/apex/OrderHistoryController.getOrders';

export default class OrderHistoryList extends LightningElement {
    webstoreId;
    effectiveAccountId;
    orders = [];
    error;

    @wire(getSessionContext)
    handleContext({ data }) {
        if (data) {
            this.webstoreId = data.webstoreId;
            this.effectiveAccountId = data.effectiveAccountId;
        }
    }

    @wire(getOrders, {
        accountId: '$effectiveAccountId',
        webstoreId: '$webstoreId'
    })
    handleOrders({ data, error }) {
        if (data) this.orders = data;
        if (error) this.error = error;
    }

    columns = [
        { label: 'Order #', fieldName: 'orderNumber', type: 'text' },
        { label: 'Date', fieldName: 'orderedDate', type: 'date' },
        { label: 'Status', fieldName: 'status', type: 'text' },
        { label: 'Total', fieldName: 'grandTotalAmount', type: 'currency' }
    ];
}
```

### Effective Account Switcher

Allows buyers with multiple accounts to switch effective account context:

```javascript
// effectiveAccountSwitcher.js
import { LightningElement, wire } from 'lwc';
import { getSessionContext } from 'commerce/contextApi';
import getAccounts from '@salesforce/apex/AccountSwitcherController.getBuyerAccounts';
import { NavigationMixin } from 'lightning/navigation';

export default class EffectiveAccountSwitcher extends NavigationMixin(
    LightningElement
) {
    currentAccountId;
    accounts = [];

    @wire(getSessionContext)
    handleContext({ data }) {
        if (data) this.currentAccountId = data.effectiveAccountId;
    }

    @wire(getAccounts)
    handleAccounts({ data }) {
        if (data) {
            this.accounts = data.map(a => ({
                label: a.Name,
                value: a.Id
            }));
        }
    }

    handleAccountChange(event) {
        const accountId = event.detail.value;
        this[NavigationMixin.Navigate]({
            type: 'standard__webPage',
            attributes: {
                url: `?effectiveAccountId=${accountId}`
            }
        });
    }
}
```

---

## Header / Footer Customization

### Custom Store Header

```html
<!-- storeHeader.html -->
<template>
    <header class="store-header" role="banner">
        <div class="slds-grid slds-grid_align-spread slds-grid_vertical-align-center">
            <div class="header-logo">
                <a href={homeUrl}>
                    <img src={logoUrl} alt={storeName} class="logo-img" />
                </a>
            </div>
            <div class="header-search slds-col slds-size_1-of-2">
                <slot name="searchBar"></slot>
            </div>
            <div class="header-actions slds-grid slds-grid_vertical-align-center">
                <c-effective-account-switcher></c-effective-account-switcher>
                <slot name="miniCart"></slot>
                <slot name="userMenu"></slot>
            </div>
        </div>
        <nav class="store-nav" role="navigation">
            <slot name="navigation"></slot>
        </nav>
    </header>
</template>
```

---

## Component Communication Patterns

### Custom Events (Parent-Child)

Child dispatches, parent handles:

```javascript
// Child: dispatches event with detail
this.dispatchEvent(new CustomEvent('addtocart', {
    detail: { productId: this.productId, quantity: this.quantity },
    bubbles: true,
    composed: false
}));

// Parent: handles in template
// <c-product-card onaddtocart={handleAddToCart}></c-product-card>
```

### Lightning Message Service (Cross-Component)

Use LMS for sibling or unrelated component communication:

```javascript
import { publish, subscribe, MessageContext } from 'lightning/messageService';
import CART_UPDATED from '@salesforce/messageChannel/CartUpdated__c';

// Publisher
@wire(MessageContext) messageContext;
publish(this.messageContext, CART_UPDATED, { cartId: this.cartId });

// Subscriber
connectedCallback() {
    this.subscription = subscribe(
        this.messageContext, CART_UPDATED,
        (message) => this.handleCartUpdate(message)
    );
}
```

### Wire-Based Reactivity

Components sharing the same wire adapter with identical parameters receive
cached data automatically — no explicit communication needed.

---

## Slot-Based Composition in Experience Builder

Slots let admins compose pages by dragging components into designated areas.

### Defining Slots

```html
<template>
    <div class="page-layout">
        <div class="left-rail">
            <slot name="filters"></slot>
        </div>
        <div class="main-content">
            <slot></slot> <!-- default slot -->
        </div>
        <div class="right-rail">
            <slot name="sidebar"></slot>
        </div>
    </div>
</template>
```

### Configuring in `.js-meta.xml`

```xml
<targetConfigs>
    <targetConfig targets="lightningCommunity__Default">
        <supportedFormFactors>
            <supportedFormFactor type="Large" />
            <supportedFormFactor type="Small" />
        </supportedFormFactors>
    </targetConfig>
</targetConfigs>
```

---

## Dynamic Component Rendering

### Conditional Rendering with `lwc:if`

```html
<template>
    <template lwc:if={isGridView}>
        <c-product-grid items={products}></c-product-grid>
    </template>
    <template lwc:elseif={isListView}>
        <c-product-list items={products}></c-product-list>
    </template>
    <template lwc:else>
        <c-product-table items={products}></c-product-table>
    </template>
</template>
```

### Iteration with Keyed Templates

```html
<template for:each={cartItems} for:item="item">
    <c-cart-line-item
        key={item.cartItemId}
        item={item}
        webstore-id={webstoreId}
        effective-account-id={effectiveAccountId}
        oncartupdate={refreshCart}>
    </c-cart-line-item>
</template>
```

---

## CSS Patterns and SLDS Integration

### Scoped CSS with Custom Properties

```css
/* productDetailCard.css */
:host {
    --product-card-bg: var(--lwc-colorBackground, #ffffff);
    --product-card-border: var(--lwc-colorBorder, #dddbda);
    display: block;
}

.product-card {
    background: var(--product-card-bg);
    border: 1px solid var(--product-card-border);
    border-radius: 0.25rem;
    padding: 1rem;
}

.product-card__image {
    width: 100%;
    aspect-ratio: 1;
    object-fit: contain;
}

@media (max-width: 768px) {
    .product-card {
        padding: 0.5rem;
    }
}
```

### Using SLDS Utility Classes

LWR sites include SLDS by default. Use utility classes directly:

```html
<div class="slds-grid slds-wrap slds-gutters_small">
    <div class="slds-col slds-size_1-of-1 slds-medium-size_1-of-3">
        <!-- sidebar -->
    </div>
    <div class="slds-col slds-size_1-of-1 slds-medium-size_2-of-3">
        <!-- main content -->
    </div>
</div>
```

### Theming with CSS Custom Properties

Override store-level design tokens in Experience Builder's Theme panel, or
programmatically:

```css
:host {
    --brand-primary: #0070d2;
    --brand-secondary: #1b5297;
}

.cta-button {
    background-color: var(--brand-primary);
    color: #ffffff;
    border: none;
    padding: 0.75rem 1.5rem;
    border-radius: 0.25rem;
    cursor: pointer;
}

.cta-button:hover {
    background-color: var(--brand-secondary);
}
```
