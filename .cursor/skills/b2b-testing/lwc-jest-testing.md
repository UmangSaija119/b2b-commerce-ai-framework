# LWC Jest Testing for B2B Commerce

## Jest Setup for B2B Commerce Projects

### Install Dependencies

```bash
sf force:lightning:lwc:test:setup
# or manually:
npm install --save-dev @salesforce/sfdx-lwc-jest @lwc/jest-preset jest
```

### jest.config.js

```javascript
const { jestConfig } = require('@salesforce/sfdx-lwc-jest/config');

module.exports = {
    ...jestConfig,
    modulePathIgnorePatterns: ['<rootDir>/.localdevserver'],
    moduleNameMapper: {
        '^lightning/navigation$':
            '<rootDir>/force-app/test/jest-mocks/lightning/navigation',
        '^lightning/platformShowToastEvent$':
            '<rootDir>/force-app/test/jest-mocks/lightning/platformShowToastEvent',
        '^commerce/cartApi$':
            '<rootDir>/force-app/test/jest-mocks/commerce/cartApi',
        '^commerce/productApi$':
            '<rootDir>/force-app/test/jest-mocks/commerce/productApi',
        '^commerce/contextApi$':
            '<rootDir>/force-app/test/jest-mocks/commerce/contextApi'
    },
    coverageThreshold: {
        global: {
            branches: 80,
            functions: 80,
            lines: 80,
            statements: 80
        }
    }
};
```

### package.json Scripts

```json
{
    "scripts": {
        "test": "sfdx-lwc-jest",
        "test:watch": "sfdx-lwc-jest --watch",
        "test:coverage": "sfdx-lwc-jest --coverage"
    }
}
```

### Test File Location

Place test files adjacent to the component:

```
force-app/main/default/lwc/
└── cartSummaryPanel/
    ├── cartSummaryPanel.html
    ├── cartSummaryPanel.js
    ├── cartSummaryPanel.js-meta.xml
    └── __tests__/
        └── cartSummaryPanel.test.js
```

## Mocking Wire Adapters

### @salesforce/apex Mocks

```javascript
import { createElement } from 'lwc';
import CartSummary from 'c/cartSummaryPanel';
import getCartItems from '@salesforce/apex/CartController.getCartItems';

jest.mock(
    '@salesforce/apex/CartController.getCartItems',
    () => ({ default: jest.fn() }),
    { virtual: true }
);

const MOCK_CART_ITEMS = [
    { Id: 'item1', Name: 'Widget A', Quantity: 2, TotalPrice: 200.0 },
    { Id: 'item2', Name: 'Widget B', Quantity: 1, TotalPrice: 85.0 }
];

describe('c-cart-summary-panel', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('displays cart items returned by Apex', async () => {
        getCartItems.mockResolvedValue(MOCK_CART_ITEMS);

        const element = createElement('c-cart-summary-panel', { is: CartSummary });
        document.body.appendChild(element);

        await flushPromises();

        const rows = element.shadowRoot.querySelectorAll('tr.cart-item');
        expect(rows.length).toBe(2);
    });

    it('displays error when Apex call fails', async () => {
        getCartItems.mockRejectedValue(new Error('Network error'));

        const element = createElement('c-cart-summary-panel', { is: CartSummary });
        document.body.appendChild(element);

        await flushPromises();

        const errorBanner = element.shadowRoot.querySelector('.error-message');
        expect(errorBanner).not.toBeNull();
        expect(errorBanner.textContent).toContain('error');
    });
});

function flushPromises() {
    return new Promise((resolve) => setTimeout(resolve, 0));
}
```

## Mocking Commerce Modules

### commerce/cartApi Mock

Create the mock file at `force-app/test/jest-mocks/commerce/cartApi.js`:

```javascript
export const CartSummaryAdapter = jest.fn();
export const CartItemsAdapter = jest.fn();

export const addItemToCart = jest.fn().mockResolvedValue({ cartId: 'mock-cart-id' });
export const updateItemInCart = jest.fn().mockResolvedValue({});
export const deleteItemFromCart = jest.fn().mockResolvedValue({});
export const getCartSummary = jest.fn().mockResolvedValue({
    totalProductAmount: '285.00',
    totalChargeAmount: '15.00',
    totalTaxAmount: '24.00',
    grandTotalAmount: '324.00',
    totalProductCount: '3',
    uniqueProductCount: '2',
    currencyIsoCode: 'USD'
});
```

### commerce/productApi Mock

Create at `force-app/test/jest-mocks/commerce/productApi.js`:

```javascript
export const ProductAdapter = jest.fn();
export const ProductPriceAdapter = jest.fn();
export const ProductCategoryPathAdapter = jest.fn();

export const getProduct = jest.fn().mockResolvedValue({
    id: 'mock-product-id',
    name: 'Test Product',
    fields: {
        Name: { value: 'Test Product' },
        StockKeepingUnit: { value: 'SKU-001' },
        Description: { value: 'A test product' }
    }
});
```

### commerce/contextApi Mock

Create at `force-app/test/jest-mocks/commerce/contextApi.js`:

```javascript
export const AppContextAdapter = jest.fn();

export const getAppContext = jest.fn().mockResolvedValue({
    webstoreId: 'mock-store-id',
    accountId: 'mock-account-id',
    userId: 'mock-user-id',
    currencyCode: 'USD'
});
```

### lightning/navigation Mock

Create at `force-app/test/jest-mocks/lightning/navigation.js`:

```javascript
export const NavigationMixin = (Base) => {
    return class extends Base {
        navigate = jest.fn();
        generateUrl = jest.fn().mockResolvedValue('/mock-url');
    };
};

export const CurrentPageReference = jest.fn();
```

### lightning/platformShowToastEvent Mock

Create at `force-app/test/jest-mocks/lightning/platformShowToastEvent.js`:

```javascript
export { ShowToastEventName } from 'lightning/platformShowToastEvent';
export class ShowToastEvent extends CustomEvent {
    constructor(detail) {
        super('lightning__showtoast', { detail });
    }
}
```

## Component Rendering Tests

### Basic Render Test

```javascript
import { createElement } from 'lwc';
import ProductCard from 'c/productDetailCard';

describe('c-product-detail-card', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('renders product name and SKU', () => {
        const element = createElement('c-product-detail-card', { is: ProductCard });
        element.productName = 'Industrial Widget';
        element.sku = 'IW-500';
        document.body.appendChild(element);

        const nameEl = element.shadowRoot.querySelector('.product-name');
        expect(nameEl.textContent).toBe('Industrial Widget');

        const skuEl = element.shadowRoot.querySelector('.product-sku');
        expect(skuEl.textContent).toBe('IW-500');
    });

    it('renders placeholder when no product', () => {
        const element = createElement('c-product-detail-card', { is: ProductCard });
        document.body.appendChild(element);

        const placeholder = element.shadowRoot.querySelector('.placeholder');
        expect(placeholder).not.toBeNull();
    });
});
```

### Conditional Rendering

```javascript
it('shows add-to-cart button when product is in stock', () => {
    const element = createElement('c-product-detail-card', { is: ProductCard });
    element.inStock = true;
    document.body.appendChild(element);

    const button = element.shadowRoot.querySelector('lightning-button[data-id="add-to-cart"]');
    expect(button).not.toBeNull();
    expect(button.disabled).toBe(false);
});

it('disables add-to-cart button when product is out of stock', () => {
    const element = createElement('c-product-detail-card', { is: ProductCard });
    element.inStock = false;
    document.body.appendChild(element);

    const button = element.shadowRoot.querySelector('lightning-button[data-id="add-to-cart"]');
    expect(button.disabled).toBe(true);
});
```

## User Interaction Simulation

### Click Events

```javascript
it('calls addToCart on button click', async () => {
    const element = createElement('c-product-detail-card', { is: ProductCard });
    element.productId = 'prod-001';
    element.inStock = true;
    document.body.appendChild(element);

    const addButton = element.shadowRoot.querySelector('lightning-button[data-id="add-to-cart"]');
    addButton.click();

    await flushPromises();

    expect(addItemToCart).toHaveBeenCalledWith(
        expect.objectContaining({ productId: 'prod-001' })
    );
});
```

### Input Change Events

```javascript
it('updates quantity on input change', async () => {
    const element = createElement('c-cart-item-row', { is: CartItemRow });
    element.item = { Id: 'item1', Quantity: 1 };
    document.body.appendChild(element);

    const input = element.shadowRoot.querySelector('lightning-input[data-id="quantity"]');
    input.value = 5;
    input.dispatchEvent(new CustomEvent('change', { detail: { value: 5 } }));

    await flushPromises();

    expect(element.item.Quantity).toBe(5);
});
```

## Event Handling Tests

### CustomEvent Dispatch Verification

```javascript
it('fires quantitychanged event when quantity is updated', async () => {
    const element = createElement('c-cart-item-row', { is: CartItemRow });
    element.item = { Id: 'item1', Quantity: 1 };
    document.body.appendChild(element);

    const handler = jest.fn();
    element.addEventListener('quantitychanged', handler);

    const input = element.shadowRoot.querySelector('lightning-input[data-id="quantity"]');
    input.dispatchEvent(new CustomEvent('change', { detail: { value: 3 } }));

    await flushPromises();

    expect(handler).toHaveBeenCalledTimes(1);
    expect(handler.mock.calls[0][0].detail).toEqual(
        expect.objectContaining({ itemId: 'item1', newQuantity: 3 })
    );
});
```

### Toast Event Verification

```javascript
it('shows success toast after adding to cart', async () => {
    const element = createElement('c-product-detail-card', { is: ProductCard });
    element.productId = 'prod-001';
    element.inStock = true;
    document.body.appendChild(element);

    const toastHandler = jest.fn();
    element.addEventListener('lightning__showtoast', toastHandler);

    const addButton = element.shadowRoot.querySelector('lightning-button[data-id="add-to-cart"]');
    addButton.click();

    await flushPromises();

    expect(toastHandler).toHaveBeenCalled();
    expect(toastHandler.mock.calls[0][0].detail.variant).toBe('success');
});
```

## Snapshot Testing

```javascript
it('matches snapshot for default state', () => {
    const element = createElement('c-cart-summary-panel', { is: CartSummary });
    element.cartSummary = {
        totalProductAmount: '285.00',
        totalTaxAmount: '24.00',
        grandTotalAmount: '324.00',
        currencyIsoCode: 'USD'
    };
    document.body.appendChild(element);

    expect(element).toMatchSnapshot();
});

it('matches snapshot for empty cart', () => {
    const element = createElement('c-cart-summary-panel', { is: CartSummary });
    element.cartSummary = null;
    document.body.appendChild(element);

    expect(element).toMatchSnapshot();
});
```

## Async Operation Testing

### flushPromises Utility

```javascript
function flushPromises() {
    return new Promise((resolve) => setTimeout(resolve, 0));
}
```

### Testing Wire Adapter Lifecycle

```javascript
import { createElement } from 'lwc';
import ProductList from 'c/productList';
import getProducts from '@salesforce/apex/ProductController.getProducts';

jest.mock(
    '@salesforce/apex/ProductController.getProducts',
    () => ({ default: jest.fn() }),
    { virtual: true }
);

describe('c-product-list async behavior', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('shows spinner while loading', () => {
        getProducts.mockReturnValue(new Promise(() => {})); // never resolves

        const element = createElement('c-product-list', { is: ProductList });
        document.body.appendChild(element);

        const spinner = element.shadowRoot.querySelector('lightning-spinner');
        expect(spinner).not.toBeNull();
    });

    it('hides spinner after data loads', async () => {
        getProducts.mockResolvedValue([{ Id: '1', Name: 'Product A' }]);

        const element = createElement('c-product-list', { is: ProductList });
        document.body.appendChild(element);

        await flushPromises();

        const spinner = element.shadowRoot.querySelector('lightning-spinner');
        expect(spinner).toBeNull();
    });

    it('renders products after async load', async () => {
        const mockProducts = [
            { Id: '1', Name: 'Product A' },
            { Id: '2', Name: 'Product B' },
            { Id: '3', Name: 'Product C' }
        ];
        getProducts.mockResolvedValue(mockProducts);

        const element = createElement('c-product-list', { is: ProductList });
        document.body.appendChild(element);

        await flushPromises();

        const items = element.shadowRoot.querySelectorAll('.product-item');
        expect(items.length).toBe(3);
    });
});
```

## Code Coverage Configuration

### Per-Component Coverage

```bash
npx sfdx-lwc-jest --coverage --collectCoverageFrom="force-app/main/default/lwc/cartSummaryPanel/**/*.js"
```

### Coverage Thresholds in jest.config.js

```javascript
module.exports = {
    ...jestConfig,
    coverageThreshold: {
        global: {
            branches: 80,
            functions: 80,
            lines: 80,
            statements: 80
        },
        './force-app/main/default/lwc/cartComponents/': {
            branches: 90,
            functions: 90,
            lines: 90,
            statements: 90
        }
    },
    collectCoverageFrom: [
        'force-app/main/default/lwc/**/*.js',
        '!force-app/main/default/lwc/**/__tests__/**',
        '!force-app/test/jest-mocks/**'
    ]
};
```

## Full Test File Example: Cart Summary Component

```javascript
import { createElement } from 'lwc';
import CartSummaryPanel from 'c/cartSummaryPanel';
import getCartSummary from '@salesforce/apex/CartController.getCartSummary';
import { getAppContext } from 'commerce/contextApi';

jest.mock(
    '@salesforce/apex/CartController.getCartSummary',
    () => ({ default: jest.fn() }),
    { virtual: true }
);

const MOCK_SUMMARY = {
    totalProductAmount: 500.0,
    totalTaxAmount: 42.5,
    totalChargeAmount: 15.0,
    grandTotalAmount: 557.5,
    totalProductCount: 8,
    uniqueProductCount: 3,
    currencyIsoCode: 'USD'
};

function flushPromises() {
    return new Promise((resolve) => setTimeout(resolve, 0));
}

describe('c-cart-summary-panel', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('renders summary totals', async () => {
        getCartSummary.mockResolvedValue(MOCK_SUMMARY);

        const element = createElement('c-cart-summary-panel', { is: CartSummaryPanel });
        document.body.appendChild(element);

        await flushPromises();

        const subtotal = element.shadowRoot.querySelector('[data-id="subtotal"]');
        expect(subtotal.textContent).toContain('500');

        const tax = element.shadowRoot.querySelector('[data-id="tax"]');
        expect(tax.textContent).toContain('42.5');

        const total = element.shadowRoot.querySelector('[data-id="total"]');
        expect(total.textContent).toContain('557.5');
    });

    it('shows empty cart message when no items', async () => {
        getCartSummary.mockResolvedValue({
            totalProductAmount: 0,
            totalProductCount: 0,
            uniqueProductCount: 0,
            grandTotalAmount: 0
        });

        const element = createElement('c-cart-summary-panel', { is: CartSummaryPanel });
        document.body.appendChild(element);

        await flushPromises();

        const emptyMsg = element.shadowRoot.querySelector('.empty-cart');
        expect(emptyMsg).not.toBeNull();
    });

    it('renders item count badge', async () => {
        getCartSummary.mockResolvedValue(MOCK_SUMMARY);

        const element = createElement('c-cart-summary-panel', { is: CartSummaryPanel });
        document.body.appendChild(element);

        await flushPromises();

        const badge = element.shadowRoot.querySelector('.item-count');
        expect(badge.textContent).toContain('8');
    });

    it('fires checkout event on checkout button click', async () => {
        getCartSummary.mockResolvedValue(MOCK_SUMMARY);

        const element = createElement('c-cart-summary-panel', { is: CartSummaryPanel });
        document.body.appendChild(element);

        await flushPromises();

        const handler = jest.fn();
        element.addEventListener('checkout', handler);

        const checkoutBtn = element.shadowRoot.querySelector(
            'lightning-button[data-id="checkout"]'
        );
        checkoutBtn.click();

        expect(handler).toHaveBeenCalledTimes(1);
    });

    it('handles API error gracefully', async () => {
        getCartSummary.mockRejectedValue(new Error('Server error'));

        const element = createElement('c-cart-summary-panel', { is: CartSummaryPanel });
        document.body.appendChild(element);

        await flushPromises();

        const errorEl = element.shadowRoot.querySelector('.error-message');
        expect(errorEl).not.toBeNull();
    });

    it('matches snapshot', async () => {
        getCartSummary.mockResolvedValue(MOCK_SUMMARY);

        const element = createElement('c-cart-summary-panel', { is: CartSummaryPanel });
        document.body.appendChild(element);

        await flushPromises();

        expect(element).toMatchSnapshot();
    });
});
```

## Full Test File Example: Product Detail Card

```javascript
import { createElement } from 'lwc';
import ProductDetailCard from 'c/productDetailCard';
import { addItemToCart } from 'commerce/cartApi';
import { NavigationMixin } from 'lightning/navigation';

function flushPromises() {
    return new Promise((resolve) => setTimeout(resolve, 0));
}

describe('c-product-detail-card', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('renders product details', () => {
        const element = createElement('c-product-detail-card', {
            is: ProductDetailCard
        });
        element.productName = 'Heavy Duty Bolt';
        element.sku = 'HDB-200';
        element.unitPrice = 12.5;
        element.inStock = true;
        document.body.appendChild(element);

        expect(element.shadowRoot.querySelector('.product-name').textContent).toBe(
            'Heavy Duty Bolt'
        );
        expect(element.shadowRoot.querySelector('.product-sku').textContent).toBe(
            'HDB-200'
        );
        expect(element.shadowRoot.querySelector('.product-price').textContent).toContain(
            '12.5'
        );
    });

    it('calls addItemToCart with correct quantity', async () => {
        addItemToCart.mockResolvedValue({ cartId: 'cart-001' });

        const element = createElement('c-product-detail-card', {
            is: ProductDetailCard
        });
        element.productId = 'prod-001';
        element.inStock = true;
        document.body.appendChild(element);

        const qtyInput = element.shadowRoot.querySelector(
            'lightning-input[data-id="quantity"]'
        );
        qtyInput.value = 4;
        qtyInput.dispatchEvent(new CustomEvent('change', { detail: { value: 4 } }));

        const addBtn = element.shadowRoot.querySelector(
            'lightning-button[data-id="add-to-cart"]'
        );
        addBtn.click();

        await flushPromises();

        expect(addItemToCart).toHaveBeenCalledWith(
            expect.objectContaining({ productId: 'prod-001', quantity: 4 })
        );
    });

    it('shows out-of-stock badge when not available', () => {
        const element = createElement('c-product-detail-card', {
            is: ProductDetailCard
        });
        element.inStock = false;
        document.body.appendChild(element);

        const badge = element.shadowRoot.querySelector('.out-of-stock-badge');
        expect(badge).not.toBeNull();
    });
});
```
