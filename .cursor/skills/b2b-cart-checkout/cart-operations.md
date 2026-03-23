# Cart Operations Reference

## Add to Cart via Connect API

The primary method for adding items is `ConnectApi.CommerceCart.addItemToCart`:

```apex
public class CartOperationsService {

    public static ConnectApi.CartItem addProductToCart(
        String webStoreId,
        String effectiveAccountId,
        String productId,
        String quantity
    ) {
        ConnectApi.CartItemInput cartInput = new ConnectApi.CartItemInput();
        cartInput.productId = productId;
        cartInput.quantity = quantity;
        cartInput.type = ConnectApi.CartItemType.PRODUCT;

        return ConnectApi.CommerceCart.addItemToCart(
            webStoreId,
            effectiveAccountId,
            'active',   // cartStateOrId – 'active' targets the current cart
            cartInput
        );
    }
}
```

### Key Parameters

| Parameter | Description |
|---|---|
| `webStoreId` | The `WebStore.Id` for the storefront |
| `effectiveAccountId` | The buyer `Account.Id`; use `null` for the running user's account |
| `cartStateOrId` | `'active'` for current cart, or a specific `WebCart.Id` |
| `cartInput` | `ConnectApi.CartItemInput` with product, quantity, and type |

### Handling Duplicates

When adding a product that already exists in the cart, the platform **merges**
quantities by default. To override this behavior and create a separate line item,
set a unique `CartItem.Name` or use a different `CartDeliveryGroup`.

## Update Cart Item Quantity

```apex
public static ConnectApi.CartItem updateCartItemQuantity(
    String webStoreId,
    String effectiveAccountId,
    String cartItemId,
    String newQuantity
) {
    ConnectApi.CartItemInput updateInput = new ConnectApi.CartItemInput();
    updateInput.quantity = newQuantity;

    return ConnectApi.CommerceCart.updateCartItem(
        webStoreId,
        effectiveAccountId,
        'active',
        cartItemId,
        updateInput
    );
}
```

Setting quantity to `0` removes the item.

## Remove Cart Item

```apex
public static void removeCartItem(
    String webStoreId,
    String effectiveAccountId,
    String cartItemId
) {
    ConnectApi.CommerceCart.deleteCartItem(
        webStoreId,
        effectiveAccountId,
        'active',
        cartItemId
    );
}
```

## Clear Entire Cart

```apex
public static void clearCart(
    String webStoreId,
    String effectiveAccountId
) {
    ConnectApi.CommerceCart.deleteCart(
        webStoreId,
        effectiveAccountId,
        'active'
    );
}
```

This sets the cart status to `PendingDelete` and removes all items. A new
`Active` cart is created automatically on the next add-to-cart call.

## Cart Summary Calculation

Cart totals are derived from child records:

```
TotalProductAmount  = SUM(CartItem.TotalPrice) WHERE Type = 'Product'
TotalChargeAmount   = SUM(CartItem.TotalPrice) WHERE Type = 'Charge'
TotalTaxAmount      = SUM(CartTax.Amount)
TotalAmount         = TotalProductAmount + TotalChargeAmount + TotalTaxAmount
```

To retrieve a cart summary via Connect API:

```apex
public static ConnectApi.CartSummary getCartSummary(
    String webStoreId,
    String effectiveAccountId
) {
    return ConnectApi.CommerceCart.getCartSummary(
        webStoreId,
        effectiveAccountId,
        'active'
    );
}
```

### CartSummary Properties

| Property | Type | Description |
|---|---|---|
| `cartId` | `String` | WebCart record Id |
| `totalProductAmount` | `String` | Product line total |
| `totalChargeAmount` | `String` | Shipping/charge total |
| `totalTaxAmount` | `String` | Tax total |
| `grandTotalAmount` | `String` | Grand total |
| `totalProductCount` | `String` | Total quantity |
| `uniqueProductCount` | `String` | Distinct SKU count |
| `currencyIsoCode` | `String` | Cart currency |
| `status` | `String` | Cart status |

## Multi-Cart Support

B2B Commerce supports one **active** cart per buyer account per store by default.
To support multiple carts:

1. Use the `Type` field to differentiate (`Cart` vs custom types via Wishlist).
2. Create named carts by setting `WebCart.Name` to a user-friendly label.
3. Query specific carts by Id rather than using the `'active'` shorthand.

```apex
public static List<WebCart> getBuyerCarts(Id accountId, Id webStoreId) {
    return [
        SELECT Id, Name, Status, TotalAmount, TotalProductCount,
               CreatedDate, LastModifiedDate
        FROM WebCart
        WHERE AccountId = :accountId
          AND WebStoreId = :webStoreId
          AND Status = 'Active'
        WITH SECURITY_ENFORCED
        ORDER BY LastModifiedDate DESC
    ];
}
```

## Cart-to-Quote Conversion

Convert a cart into a `Quote` for approval workflows:

```apex
public static Quote convertCartToQuote(Id cartId) {
    WebCart cart = [
        SELECT Id, AccountId, TotalAmount, CurrencyIsoCode,
               (SELECT Id, Product2Id, Quantity, SalesPrice, TotalPrice
                FROM CartItems WHERE Type = 'Product')
        FROM WebCart
        WHERE Id = :cartId
        WITH SECURITY_ENFORCED
    ];

    Quote quote = new Quote(
        Name = 'Quote from Cart ' + cart.Id,
        AccountId__c = cart.AccountId,
        Status = 'Draft',
        GrandTotal = cart.TotalAmount,
        CurrencyIsoCode = cart.CurrencyIsoCode
    );
    insert quote;

    List<QuoteLineItem> qlis = new List<QuoteLineItem>();
    for (CartItem ci : cart.CartItems) {
        qlis.add(new QuoteLineItem(
            QuoteId = quote.Id,
            Product2Id = ci.Product2Id,
            Quantity = ci.Quantity,
            UnitPrice = ci.SalesPrice
        ));
    }
    insert qlis;

    return quote;
}
```

## Saved Carts / Wishlists

B2B Commerce uses the same `WebCart` object for wishlists by setting
`Type = 'Wishlist'`:

```apex
public static WebCart createWishlist(Id accountId, Id webStoreId, String name) {
    WebCart wishlist = new WebCart(
        Name = name,
        AccountId = accountId,
        WebStoreId = webStoreId,
        Status = 'Active',
        Type = 'Wishlist'
    );
    insert wishlist;
    return wishlist;
}

public static void moveWishlistItemToCart(
    String webStoreId,
    String effectiveAccountId,
    CartItem wishlistItem
) {
    ConnectApi.CartItemInput input = new ConnectApi.CartItemInput();
    input.productId = wishlistItem.Product2Id;
    input.quantity = String.valueOf(wishlistItem.Quantity);
    input.type = ConnectApi.CartItemType.PRODUCT;

    ConnectApi.CommerceCart.addItemToCart(
        webStoreId, effectiveAccountId, 'active', input
    );
}
```

## Cart Merge on Login

When an anonymous guest adds items and then logs in, merge the guest cart into
the authenticated user's active cart:

```apex
public static void mergeGuestCart(
    Id webStoreId,
    Id guestCartId,
    Id authenticatedAccountId
) {
    List<CartItem> guestItems = [
        SELECT Product2Id, Quantity
        FROM CartItem
        WHERE CartId = :guestCartId AND Type = 'Product'
        WITH SECURITY_ENFORCED
    ];

    for (CartItem gi : guestItems) {
        ConnectApi.CartItemInput input = new ConnectApi.CartItemInput();
        input.productId = gi.Product2Id;
        input.quantity = String.valueOf(gi.Quantity);
        input.type = ConnectApi.CartItemType.PRODUCT;

        ConnectApi.CommerceCart.addItemToCart(
            webStoreId,
            authenticatedAccountId,
            'active',
            input
        );
    }

    // Mark guest cart for deletion
    WebCart guestCart = new WebCart(Id = guestCartId, Status = 'PendingDelete');
    update guestCart;
}
```

## Cart Expiration and Cleanup

Stale carts consume storage. Implement a scheduled batch to purge expired carts:

```apex
global class CartCleanupBatch implements Database.Batchable<SObject>, Schedulable {

    private static final Integer EXPIRATION_DAYS = 30;

    global void execute(SchedulableContext sc) {
        Database.executeBatch(this, 200);
    }

    global Database.QueryLocator start(Database.BatchableContext bc) {
        DateTime cutoff = DateTime.now().addDays(-EXPIRATION_DAYS);
        return Database.getQueryLocator([
            SELECT Id
            FROM WebCart
            WHERE Status = 'Active'
              AND LastModifiedDate < :cutoff
            WITH SECURITY_ENFORCED
        ]);
    }

    global void execute(Database.BatchableContext bc, List<WebCart> scope) {
        for (WebCart cart : scope) {
            cart.Status = 'PendingDelete';
        }
        update scope;
    }

    global void finish(Database.BatchableContext bc) {
        // Optional: send admin notification
    }
}
```

Schedule via Anonymous Apex:

```apex
System.schedule('Cart Cleanup - Daily', '0 0 2 * * ?', new CartCleanupBatch());
```

## Full Cart Operations Service

Consolidated service class following the project's code organization pattern:

```apex
public with sharing class CartService {

    public static ConnectApi.CartItem addItem(
        String webStoreId, String accountId, String productId, Decimal qty
    ) {
        ConnectApi.CartItemInput input = new ConnectApi.CartItemInput();
        input.productId = productId;
        input.quantity = String.valueOf(qty);
        input.type = ConnectApi.CartItemType.PRODUCT;
        return ConnectApi.CommerceCart.addItemToCart(
            webStoreId, accountId, 'active', input
        );
    }

    public static ConnectApi.CartItem updateItemQuantity(
        String webStoreId, String accountId, String cartItemId, Decimal qty
    ) {
        ConnectApi.CartItemInput input = new ConnectApi.CartItemInput();
        input.quantity = String.valueOf(qty);
        return ConnectApi.CommerceCart.updateCartItem(
            webStoreId, accountId, 'active', cartItemId, input
        );
    }

    public static void removeItem(
        String webStoreId, String accountId, String cartItemId
    ) {
        ConnectApi.CommerceCart.deleteCartItem(
            webStoreId, accountId, 'active', cartItemId
        );
    }

    public static void clearCart(String webStoreId, String accountId) {
        ConnectApi.CommerceCart.deleteCart(webStoreId, accountId, 'active');
    }

    public static ConnectApi.CartSummary getSummary(
        String webStoreId, String accountId
    ) {
        return ConnectApi.CommerceCart.getCartSummary(
            webStoreId, accountId, 'active'
        );
    }
}
```

## LWC Cart Component Patterns

### Mini Cart (Header Component)

```javascript
// miniCart.js
import { LightningElement, wire } from 'lwc';
import { getCartSummary } from 'commerce/cartApi';
import { NavigationMixin } from 'lightning/navigation';

export default class MiniCart extends NavigationMixin(LightningElement) {
    cartSummary;

    @wire(getCartSummary)
    handleCartSummary({ data, error }) {
        if (data) {
            this.cartSummary = data;
        }
    }

    get itemCount() {
        return this.cartSummary?.totalProductCount ?? 0;
    }

    get hasItems() {
        return this.itemCount > 0;
    }

    get formattedTotal() {
        return this.cartSummary?.grandTotalAmount ?? '$0.00';
    }

    navigateToCart() {
        this[NavigationMixin.Navigate]({
            type: 'comm__namedPage',
            attributes: { name: 'Current_Cart' }
        });
    }
}
```

```html
<!-- miniCart.html -->
<template>
    <div class="mini-cart" onclick={navigateToCart}>
        <lightning-icon icon-name="utility:cart" size="medium"></lightning-icon>
        <template if:true={hasItems}>
            <lightning-badge label={itemCount}></lightning-badge>
            <span class="cart-total">{formattedTotal}</span>
        </template>
    </div>
</template>
```

### Full Cart Page Component

```javascript
// cartPage.js
import { LightningElement, wire } from 'lwc';
import { getCartItems } from 'commerce/cartApi';
import { updateItemInCart, removeItemFromCart } from 'commerce/cartApi';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

export default class CartPage extends LightningElement {
    cartItems = [];
    isLoading = false;

    @wire(getCartItems)
    handleCartItems({ data, error }) {
        if (data) {
            this.cartItems = data.cartItems;
        }
    }

    get isEmpty() {
        return this.cartItems.length === 0;
    }

    async handleQuantityChange(event) {
        const { cartItemId, quantity } = event.detail;
        this.isLoading = true;
        try {
            await updateItemInCart(cartItemId, { quantity });
        } catch (error) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Error',
                message: error.body?.message || 'Failed to update quantity',
                variant: 'error'
            }));
        } finally {
            this.isLoading = false;
        }
    }

    async handleRemoveItem(event) {
        const cartItemId = event.detail.cartItemId;
        this.isLoading = true;
        try {
            await removeItemFromCart(cartItemId);
        } catch (error) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Error',
                message: error.body?.message || 'Failed to remove item',
                variant: 'error'
            }));
        } finally {
            this.isLoading = false;
        }
    }
}
```
