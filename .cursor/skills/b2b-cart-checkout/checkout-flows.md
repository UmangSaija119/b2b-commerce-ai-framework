# Checkout Flows Reference

## Default B2B Checkout Flow

The out-of-the-box B2B checkout follows this sequence of components, each
backed by a `StoreIntegratedService` Apex class:

```
1. Cart Review       → Display cart contents, allow last edits
2. Shipping Address  → Select/enter delivery address
3. Delivery Method   → Choose shipping speed/carrier
4. Payment Method    → Enter/select payment instrument
5. Order Summary     → Review totals, apply promo code
6. Place Order       → Execute cart-to-order conversion
7. Confirmation      → Display order number, next steps
```

### Default LWR Store Checkout Components

| Component | API Name | Purpose |
|---|---|---|
| Checkout | `commerce_checkout-checkout` | Orchestrator; manages step navigation |
| Shipping Address | `commerce_checkout-shipping-address` | Address form with account address book |
| Delivery Method | `commerce_checkout-delivery-method` | Shipping rate selector |
| Payment | `commerce_checkout-payment` | Payment method form |
| Order Summary | `commerce_checkout-order-summary` | Read-only totals display |
| Place Order | `commerce_checkout-place-order` | Submit button + processing |
| Order Confirmation | `commerce_checkout-order-confirmation` | Post-order success message |

## Custom Checkout Flow in Flow Builder

To customize the checkout sequence, create a **Screen Flow** triggered from the
checkout page:

1. Navigate to **Setup → Flows → New Flow → Screen Flow**.
2. Use the `sfdc_checkout` namespace actions as flow elements.
3. Assign the flow to your store via **Store Administration → Checkout**.

### Flow Elements for Checkout

| Flow Action | Namespace | Purpose |
|---|---|---|
| `Start Checkout Session` | `sfdc_checkout` | Initializes `CartCheckoutSession` |
| `Calculate Cart Prices` | `sfdc_checkout` | Invokes pricing extension |
| `Check Cart Inventory` | `sfdc_checkout` | Invokes inventory extension |
| `Calculate Shipping` | `sfdc_checkout` | Invokes shipping extension |
| `Calculate Taxes` | `sfdc_checkout` | Invokes tax extension |
| `Authorize Payment` | `sfdc_checkout` | Invokes payment gateway |
| `Create Order` | `sfdc_checkout` | Converts cart to order |

### Flow Variable Inputs

Every checkout flow action requires these input variables:

```
cartId         : Id     → WebCart.Id
webStoreId     : Id     → WebStore.Id
```

## Checkout Step Customization

### Shipping Address Step

Override the default address component to add custom validation or integrate
with an address verification service:

```apex
global class AddressVerificationService implements sfdc_checkout.CartValidation {
    global sfdc_checkout.IntegrationStatus startCartProcessAsync(
        sfdc_checkout.IntegrationInfo jobInfo,
        Id cartId
    ) {
        sfdc_checkout.IntegrationStatus status = new sfdc_checkout.IntegrationStatus();

        List<CartDeliveryGroup> groups = [
            SELECT DeliverToStreet, DeliverToCity, DeliverToState,
                   DeliverToPostalCode, DeliverToCountry
            FROM CartDeliveryGroup
            WHERE CartId = :cartId
            WITH SECURITY_ENFORCED
        ];

        for (CartDeliveryGroup cdg : groups) {
            if (!verifyAddress(cdg)) {
                return buildError(status, 'Invalid shipping address',
                    'Please verify the address for delivery group: ' + cdg.Id);
            }
        }

        status.status = sfdc_checkout.IntegrationStatus.Status.SUCCESS;
        return status;
    }

    private Boolean verifyAddress(CartDeliveryGroup cdg) {
        // Call external address verification API
        return String.isNotBlank(cdg.DeliverToStreet)
            && String.isNotBlank(cdg.DeliverToCity)
            && String.isNotBlank(cdg.DeliverToPostalCode);
    }

    private sfdc_checkout.IntegrationStatus buildError(
        sfdc_checkout.IntegrationStatus status, String title, String msg
    ) {
        CartValidationOutput cvo = new CartValidationOutput(
            BackgroundOperationId = null,
            Message = msg,
            Name = title,
            Type = 'Error',
            Level = 'Error'
        );
        insert cvo;
        status.status = sfdc_checkout.IntegrationStatus.Status.FAILED;
        return status;
    }
}
```

### Delivery Method Step

Implement `sfdc_checkout.CartShippingCharges` to provide custom shipping rates:

```apex
global class CustomShippingCalculator implements sfdc_checkout.CartShippingCharges {
    global sfdc_checkout.IntegrationStatus startCartProcessAsync(
        sfdc_checkout.IntegrationInfo jobInfo,
        Id cartId
    ) {
        sfdc_checkout.IntegrationStatus status = new sfdc_checkout.IntegrationStatus();

        List<CartDeliveryGroup> groups = [
            SELECT Id FROM CartDeliveryGroup
            WHERE CartId = :cartId
            WITH SECURITY_ENFORCED
        ];

        List<CartDeliveryGroupMethod> methods = new List<CartDeliveryGroupMethod>();
        for (CartDeliveryGroup cdg : groups) {
            methods.add(new CartDeliveryGroupMethod(
                CartDeliveryGroupId = cdg.Id,
                Name = 'Standard Shipping',
                ShippingFee = 9.99,
                Carrier = 'UPS',
                ClassOfService = 'Ground'
            ));
            methods.add(new CartDeliveryGroupMethod(
                CartDeliveryGroupId = cdg.Id,
                Name = 'Express Shipping',
                ShippingFee = 24.99,
                Carrier = 'UPS',
                ClassOfService = 'Next Day Air'
            ));
        }
        insert methods;

        status.status = sfdc_checkout.IntegrationStatus.Status.SUCCESS;
        return status;
    }
}
```

### Payment Method Step

Payment is handled by `PaymentGatewayAdapter`. Implement the
`commercepayments.PaymentGatewayAdapter` interface:

```apex
global class CustomPaymentGateway implements commercepayments.PaymentGatewayAdapter {
    global commercepayments.GatewayResponse processRequest(
        commercepayments.paymentGatewayContext gatewayContext
    ) {
        commercepayments.RequestType requestType = gatewayContext.getPaymentRequestType();

        if (requestType == commercepayments.RequestType.Authorize) {
            return handleAuthorize(gatewayContext);
        } else if (requestType == commercepayments.RequestType.Capture) {
            return handleCapture(gatewayContext);
        } else if (requestType == commercepayments.RequestType.Sale) {
            return handleSale(gatewayContext);
        }
        return new commercepayments.GatewayErrorResponse('400', 'Unsupported request type');
    }

    private commercepayments.GatewayResponse handleAuthorize(
        commercepayments.paymentGatewayContext ctx
    ) {
        commercepayments.AuthorizationRequest authRequest =
            (commercepayments.AuthorizationRequest) ctx.getPaymentRequest();
        Decimal amount = authRequest.amount;
        // Call external payment gateway
        commercepayments.AuthorizationResponse response =
            new commercepayments.AuthorizationResponse();
        response.setGatewayResultCode('00');
        response.setGatewayResultCodeDescription('Approved');
        response.setGatewayAuthCode('AUTH-' + String.valueOf(Crypto.getRandomLong()));
        response.setSalesforceResultCodeInfo(
            new commercepayments.SalesforceResultCodeInfo(
                commercepayments.SalesforceResultCode.Success
            )
        );
        response.setAmount(amount);
        return response;
    }

    private commercepayments.GatewayResponse handleCapture(
        commercepayments.paymentGatewayContext ctx
    ) {
        commercepayments.CaptureResponse response =
            new commercepayments.CaptureResponse();
        response.setGatewayResultCode('00');
        response.setSalesforceResultCodeInfo(
            new commercepayments.SalesforceResultCodeInfo(
                commercepayments.SalesforceResultCode.Success
            )
        );
        return response;
    }

    private commercepayments.GatewayResponse handleSale(
        commercepayments.paymentGatewayContext ctx
    ) {
        return handleAuthorize(ctx);
    }
}
```

## One-Page vs Multi-Step Checkout

| Aspect | One-Page | Multi-Step |
|---|---|---|
| User experience | All fields visible, faster for repeat buyers | Guided flow, less overwhelming |
| Complexity | Higher – all validations fire at once | Lower per step, sequential validation |
| Performance | Heavier initial load | Lighter per-step load |
| Error handling | Must highlight errors across many sections | Errors scoped to current step |
| Best for | Experienced B2B buyers with saved addresses/payment | New buyers, complex configurations |

### Implementing One-Page Checkout

Use a single LWC that composes all sub-components on one screen:

```html
<!-- onePageCheckout.html -->
<template>
    <div class="checkout-container">
        <c-shipping-address-form
            onaddresschange={handleAddressChange}>
        </c-shipping-address-form>

        <c-delivery-method-selector
            delivery-groups={deliveryGroups}
            onmethodselect={handleMethodSelect}>
        </c-delivery-method-selector>

        <c-payment-form
            onpaymentchange={handlePaymentChange}>
        </c-payment-form>

        <c-order-summary
            cart-id={cartId}>
        </c-order-summary>

        <lightning-button
            label="Place Order"
            variant="brand"
            onclick={handlePlaceOrder}>
        </lightning-button>
    </div>
</template>
```

## Express Checkout

For repeat buyers with saved addresses and payment methods, skip intermediate
steps and go straight to order review:

```apex
public class ExpressCheckoutService {

    @AuraEnabled
    public static Map<String, Object> executeExpressCheckout(
        Id webStoreId,
        Id cartId,
        Id accountId
    ) {
        Map<String, Object> result = new Map<String, Object>();

        // Use default shipping address
        ContactPointAddress defaultAddr = [
            SELECT Id, Street, City, State, PostalCode, Country
            FROM ContactPointAddress
            WHERE ParentId = :accountId AND IsDefault = true
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];

        // Apply to delivery groups
        List<CartDeliveryGroup> groups = [
            SELECT Id FROM CartDeliveryGroup
            WHERE CartId = :cartId
            WITH SECURITY_ENFORCED
        ];
        for (CartDeliveryGroup cdg : groups) {
            cdg.DeliverToStreet = defaultAddr.Street;
            cdg.DeliverToCity = defaultAddr.City;
            cdg.DeliverToState = defaultAddr.State;
            cdg.DeliverToPostalCode = defaultAddr.PostalCode;
            cdg.DeliverToCountry = defaultAddr.Country;
        }
        update groups;

        result.put('addressApplied', true);
        result.put('cartId', cartId);
        return result;
    }
}
```

## Checkout Session Management

The `CartCheckoutSession` object tracks checkout state:

| Field | Description |
|---|---|
| `WebCartId` | Link to the active cart |
| `State` | `Start`, `Shipping`, `Payment`, `Review`, `Complete`, `Error` |
| `NextCartCheckoutSessionStepId` | Pointer to next step |
| `IsProcessing` | Whether an async operation is running |
| `OrderId` | Populated after successful conversion |
| `BackgroundOperationId` | Async job Id for long-running steps |

```apex
CartCheckoutSession session = [
    SELECT Id, WebCartId, State, IsProcessing, OrderId
    FROM CartCheckoutSession
    WHERE WebCartId = :cartId
    WITH SECURITY_ENFORCED
    LIMIT 1
];
```

## Cart-to-Order Conversion

The conversion maps cart objects to order objects:

```
WebCart            → Order
CartItem           → OrderItem
CartDeliveryGroup  → OrderDeliveryGroup
CartDeliveryGroupMethod → OrderDeliveryMethod
CartTax            → (applied to OrderItem.TotalTaxAmount)
```

### Using the Standard Invocable Action

In Flow Builder, use the **Create Order** action from the `sfdc_checkout`
namespace. It accepts:

- `cartId` – the WebCart to convert
- `webStoreId` – the store context

### Custom Cart-to-Order Apex

For advanced mapping logic (custom fields, split orders, etc.):

```apex
public class CartToOrderService {

    public static Order convertCartToOrder(Id cartId) {
        WebCart cart = [
            SELECT Id, AccountId, WebStoreId, TotalAmount, TotalTaxAmount,
                   TotalChargeAmount, CurrencyIsoCode, OwnerId,
                   (SELECT Id, Product2Id, Quantity, SalesPrice, TotalPrice,
                           ListPrice, CartDeliveryGroupId, Type
                    FROM CartItems WHERE Type = 'Product'),
                   (SELECT Id, DeliverToName, DeliverToStreet, DeliverToCity,
                           DeliverToState, DeliverToPostalCode, DeliverToCountry,
                           (SELECT Id, ShippingFee, Name, Carrier
                            FROM CartDeliveryGroupMethods)
                    FROM CartDeliveryGroups)
            FROM WebCart
            WHERE Id = :cartId
            WITH SECURITY_ENFORCED
        ];

        Order ord = new Order(
            AccountId = cart.AccountId,
            Status = 'Draft',
            EffectiveDate = Date.today(),
            OwnerId = cart.OwnerId,
            CurrencyIsoCode = cart.CurrencyIsoCode,
            Pricebook2Id = getStorePricebook(cart.WebStoreId)
        );
        insert ord;

        Map<Id, Id> cdgToOdg = new Map<Id, Id>();
        List<OrderDeliveryGroup> odgs = new List<OrderDeliveryGroup>();
        for (CartDeliveryGroup cdg : cart.CartDeliveryGroups) {
            OrderDeliveryGroup odg = new OrderDeliveryGroup(
                OrderId = ord.Id,
                DeliverToName = cdg.DeliverToName,
                DeliverToStreet = cdg.DeliverToStreet,
                DeliverToCity = cdg.DeliverToCity,
                DeliverToState = cdg.DeliverToState,
                DeliverToPostalCode = cdg.DeliverToPostalCode,
                DeliverToCountry = cdg.DeliverToCountry
            );
            odgs.add(odg);
        }
        insert odgs;

        Integer idx = 0;
        for (CartDeliveryGroup cdg : cart.CartDeliveryGroups) {
            cdgToOdg.put(cdg.Id, odgs[idx].Id);
            idx++;
        }

        List<OrderItem> orderItems = new List<OrderItem>();
        for (CartItem ci : cart.CartItems) {
            orderItems.add(new OrderItem(
                OrderId = ord.Id,
                Product2Id = ci.Product2Id,
                Quantity = ci.Quantity,
                UnitPrice = ci.SalesPrice,
                ListPrice = ci.ListPrice,
                TotalLineAmount = ci.TotalPrice,
                OrderDeliveryGroupId = cdgToOdg.get(ci.CartDeliveryGroupId),
                Type = 'Order Product'
            ));
        }
        insert orderItems;

        cart.Status = 'Closed';
        update cart;

        ord.Status = 'Activated';
        update ord;

        return ord;
    }

    private static Id getStorePricebook(Id webStoreId) {
        return [
            SELECT Pricebook2Id
            FROM WebStorePricebook
            WHERE WebStoreId = :webStoreId AND IsActive = true
            WITH SECURITY_ENFORCED
            LIMIT 1
        ].Pricebook2Id;
    }
}
```

## Post-Checkout Actions

After successful order creation, trigger downstream processes:

### Confirmation Page

```javascript
// orderConfirmation.js
import { LightningElement, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';

export default class OrderConfirmation extends NavigationMixin(LightningElement) {
    @api orderId;
    @api orderNumber;

    navigateToOrderDetail() {
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: this.orderId,
                objectApiName: 'Order',
                actionName: 'view'
            }
        });
    }
}
```

### Email Triggers

Use a Platform Event or Flow to trigger order confirmation emails:

```apex
// Fire platform event after order creation
OrderConfirmation__e event = new OrderConfirmation__e(
    OrderId__c = order.Id,
    AccountId__c = order.AccountId,
    TotalAmount__c = order.TotalAmount
);
EventBus.publish(event);
```

## Error Handling During Checkout

### Validation Errors

All checkout extensions communicate errors via `CartValidationOutput`:

```apex
CartValidationOutput error = new CartValidationOutput(
    CartId = cartId,
    Name = 'Checkout Error',
    Message = 'Insufficient inventory for product: ' + productName,
    Type = 'Error',
    Level = 'Error',
    RelatedEntityId = cartItemId
);
insert error;
```

### Payment Failures

```apex
if (paymentResponse.getGatewayResultCode() != '00') {
    CartValidationOutput paymentError = new CartValidationOutput(
        CartId = cartId,
        Name = 'Payment Failed',
        Message = 'Payment authorization declined: '
                  + paymentResponse.getGatewayResultCodeDescription(),
        Type = 'Error',
        Level = 'Error'
    );
    insert paymentError;

    integStatus.status = sfdc_checkout.IntegrationStatus.Status.FAILED;
    return integStatus;
}
```

### Displaying Errors in LWC

```javascript
// checkoutErrors.js
import { LightningElement, wire, api } from 'lwc';
import getValidationErrors from '@salesforce/apex/CheckoutErrorController.getValidationErrors';

export default class CheckoutErrors extends LightningElement {
    @api cartId;
    errors = [];

    @wire(getValidationErrors, { cartId: '$cartId' })
    handleErrors({ data, error }) {
        if (data) {
            this.errors = data;
        }
    }

    get hasErrors() {
        return this.errors.length > 0;
    }
}
```

```html
<!-- checkoutErrors.html -->
<template>
    <template if:true={hasErrors}>
        <div class="error-container">
            <template for:each={errors} for:item="err">
                <div key={err.Id} class="slds-notify slds-notify_alert slds-alert_error">
                    <h2>{err.Name}</h2>
                    <p>{err.Message}</p>
                </div>
            </template>
        </div>
    </template>
</template>
```

## Checkout Flow Debugging

### Common Issues and Solutions

| Symptom | Cause | Fix |
|---|---|---|
| Checkout stuck on "Processing" | Extension class threw unhandled exception | Check debug logs for the extension class |
| "No shipping methods available" | `CartDeliveryGroupMethod` not created | Verify shipping extension inserts methods |
| Tax = $0 on all items | Tax extension not registered | Check `StoreIntegratedService` for Tax type |
| Payment always fails | Gateway adapter returns error response | Verify gateway credentials in Named Credential |
| Order created but items missing | Cart items not queried in conversion | Ensure SOQL includes all CartItem fields |
| Duplicate orders | User double-clicked Place Order | Add `IsProcessing` check on `CartCheckoutSession` |

### Debug Log Filters

Set trace flags on these classes during checkout debugging:

```
sfdc_checkout.*
Your custom extension classes
commercepayments.*
ConnectApi.CommerceCart
```

### Monitoring Checkout Sessions

```apex
SELECT Id, WebCartId, State, IsProcessing, OrderId,
       BackgroundOperationId, CreatedDate, LastModifiedDate
FROM CartCheckoutSession
WHERE WebCart.AccountId = :accountId
ORDER BY CreatedDate DESC
LIMIT 10
```
