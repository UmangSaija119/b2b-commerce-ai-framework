# Cart Validation Reference

## Validation Overview

Cart validation ensures data integrity before and during checkout. Validations
run at two points:

1. **Real-time** – triggered on cart change (add/update/remove) for immediate
   feedback
2. **Checkout-time** – triggered when the buyer initiates checkout via the
   `sfdc_checkout.CartValidation` interface

## Inventory Validation

Verify stock levels for each cart item before allowing checkout:

```apex
global class InventoryValidation implements sfdc_checkout.CartInventoryValidation {
    global sfdc_checkout.IntegrationStatus startCartProcessAsync(
        sfdc_checkout.IntegrationInfo jobInfo,
        Id cartId
    ) {
        sfdc_checkout.IntegrationStatus integStatus = new sfdc_checkout.IntegrationStatus();

        List<CartItem> items = [
            SELECT Id, Product2Id, Product2.Name, Quantity, Sku
            FROM CartItem
            WHERE CartId = :cartId AND Type = 'Product'
            WITH SECURITY_ENFORCED
        ];

        Set<Id> productIds = new Set<Id>();
        for (CartItem ci : items) {
            productIds.add(ci.Product2Id);
        }

        // Query inventory (custom object or external system)
        Map<Id, Decimal> stockByProduct = getStockLevels(productIds);

        List<CartValidationOutput> errors = new List<CartValidationOutput>();
        for (CartItem ci : items) {
            Decimal available = stockByProduct.containsKey(ci.Product2Id)
                ? stockByProduct.get(ci.Product2Id) : 0;

            if (ci.Quantity > available) {
                errors.add(new CartValidationOutput(
                    CartId = cartId,
                    Name = 'Insufficient Inventory',
                    Message = ci.Product2.Name + ': only ' + available
                              + ' units available (requested ' + ci.Quantity + ')',
                    Type = 'Error',
                    Level = 'Error',
                    RelatedEntityId = ci.Id
                ));
            }
        }

        if (!errors.isEmpty()) {
            insert errors;
            integStatus.status = sfdc_checkout.IntegrationStatus.Status.FAILED;
        } else {
            integStatus.status = sfdc_checkout.IntegrationStatus.Status.SUCCESS;
        }
        return integStatus;
    }

    private Map<Id, Decimal> getStockLevels(Set<Id> productIds) {
        Map<Id, Decimal> stock = new Map<Id, Decimal>();
        for (ProductInventory__c inv : [
            SELECT Product2Id__c, AvailableQuantity__c
            FROM ProductInventory__c
            WHERE Product2Id__c IN :productIds
            WITH SECURITY_ENFORCED
        ]) {
            stock.put(inv.Product2Id__c, inv.AvailableQuantity__c);
        }
        return stock;
    }
}
```

## Price Validation

Detect stale prices when a buyer's cart has been idle and prices have changed:

```apex
global class PriceValidation implements sfdc_checkout.CartValidation {
    global sfdc_checkout.IntegrationStatus startCartProcessAsync(
        sfdc_checkout.IntegrationInfo jobInfo,
        Id cartId
    ) {
        sfdc_checkout.IntegrationStatus integStatus = new sfdc_checkout.IntegrationStatus();

        WebCart cart = [
            SELECT WebStoreId FROM WebCart
            WHERE Id = :cartId WITH SECURITY_ENFORCED
        ];

        Id pricebookId = [
            SELECT Pricebook2Id FROM WebStorePricebook
            WHERE WebStoreId = :cart.WebStoreId AND IsActive = true
            WITH SECURITY_ENFORCED LIMIT 1
        ].Pricebook2Id;

        List<CartItem> items = [
            SELECT Id, Product2Id, Product2.Name, SalesPrice
            FROM CartItem
            WHERE CartId = :cartId AND Type = 'Product'
            WITH SECURITY_ENFORCED
        ];

        Set<Id> productIds = new Set<Id>();
        for (CartItem ci : items) {
            productIds.add(ci.Product2Id);
        }

        Map<Id, Decimal> currentPrices = new Map<Id, Decimal>();
        for (PricebookEntry pbe : [
            SELECT Product2Id, UnitPrice
            FROM PricebookEntry
            WHERE Pricebook2Id = :pricebookId AND Product2Id IN :productIds
              AND IsActive = true
            WITH SECURITY_ENFORCED
        ]) {
            currentPrices.put(pbe.Product2Id, pbe.UnitPrice);
        }

        List<CartValidationOutput> errors = new List<CartValidationOutput>();
        List<CartItem> toUpdate = new List<CartItem>();

        for (CartItem ci : items) {
            Decimal currentPrice = currentPrices.get(ci.Product2Id);
            if (currentPrice != null && ci.SalesPrice != currentPrice) {
                errors.add(new CartValidationOutput(
                    CartId = cartId,
                    Name = 'Price Changed',
                    Message = ci.Product2.Name + ' price updated from '
                              + ci.SalesPrice + ' to ' + currentPrice,
                    Type = 'Warning',
                    Level = 'Info',
                    RelatedEntityId = ci.Id
                ));
                ci.SalesPrice = currentPrice;
                ci.TotalPrice = currentPrice * ci.Quantity;
                toUpdate.add(ci);
            }
        }

        if (!toUpdate.isEmpty()) {
            update Security.stripInaccessible(AccessType.UPDATABLE, toUpdate).getRecords();
        }
        if (!errors.isEmpty()) {
            insert errors;
        }

        integStatus.status = sfdc_checkout.IntegrationStatus.Status.SUCCESS;
        return integStatus;
    }
}
```

## Entitlement Validation

Ensure every product in the cart is still entitled to the buyer's account:

```apex
global class EntitlementValidation implements sfdc_checkout.CartValidation {
    global sfdc_checkout.IntegrationStatus startCartProcessAsync(
        sfdc_checkout.IntegrationInfo jobInfo,
        Id cartId
    ) {
        sfdc_checkout.IntegrationStatus integStatus = new sfdc_checkout.IntegrationStatus();

        WebCart cart = [
            SELECT AccountId, WebStoreId FROM WebCart
            WHERE Id = :cartId WITH SECURITY_ENFORCED
        ];

        List<CartItem> items = [
            SELECT Id, Product2Id, Product2.Name
            FROM CartItem
            WHERE CartId = :cartId AND Type = 'Product'
            WITH SECURITY_ENFORCED
        ];

        Set<Id> cartProductIds = new Set<Id>();
        for (CartItem ci : items) {
            cartProductIds.add(ci.Product2Id);
        }

        // Find buyer groups for this account
        Set<Id> buyerGroupIds = new Set<Id>();
        for (BuyerGroupMember bgm : [
            SELECT BuyerGroupId FROM BuyerGroupMember
            WHERE BuyerId = :cart.AccountId
            WITH SECURITY_ENFORCED
        ]) {
            buyerGroupIds.add(bgm.BuyerGroupId);
        }

        // Find entitled products
        Set<Id> entitledProductIds = new Set<Id>();
        for (CommerceEntitlementProduct cep : [
            SELECT Product2Id
            FROM CommerceEntitlementProduct
            WHERE PolicyId IN (
                SELECT PolicyId FROM CommerceEntitlementBuyerGroup
                WHERE BuyerGroupId IN :buyerGroupIds
            )
            AND Product2Id IN :cartProductIds
            WITH SECURITY_ENFORCED
        ]) {
            entitledProductIds.add(cep.Product2Id);
        }

        List<CartValidationOutput> errors = new List<CartValidationOutput>();
        for (CartItem ci : items) {
            if (!entitledProductIds.contains(ci.Product2Id)) {
                errors.add(new CartValidationOutput(
                    CartId = cartId,
                    Name = 'Product Not Entitled',
                    Message = ci.Product2.Name + ' is no longer available for your account',
                    Type = 'Error',
                    Level = 'Error',
                    RelatedEntityId = ci.Id
                ));
            }
        }

        if (!errors.isEmpty()) {
            insert errors;
            integStatus.status = sfdc_checkout.IntegrationStatus.Status.FAILED;
        } else {
            integStatus.status = sfdc_checkout.IntegrationStatus.Status.SUCCESS;
        }
        return integStatus;
    }
}
```

## Minimum Order Quantity Enforcement

```apex
public class MinOrderQuantityValidator {

    public static List<CartValidationOutput> validate(Id cartId) {
        List<CartValidationOutput> errors = new List<CartValidationOutput>();

        List<CartItem> items = [
            SELECT Id, Product2Id, Product2.Name, Quantity,
                   Product2.MinimumOrderQuantity__c
            FROM CartItem
            WHERE CartId = :cartId AND Type = 'Product'
            WITH SECURITY_ENFORCED
        ];

        for (CartItem ci : items) {
            Decimal minQty = ci.Product2.MinimumOrderQuantity__c;
            if (minQty != null && ci.Quantity < minQty) {
                errors.add(new CartValidationOutput(
                    CartId = cartId,
                    Name = 'Below Minimum Quantity',
                    Message = ci.Product2.Name + ' requires a minimum order of '
                              + minQty + ' units',
                    Type = 'Error',
                    Level = 'Error',
                    RelatedEntityId = ci.Id
                ));
            }
        }
        return errors;
    }
}
```

## Maximum Order Value Rules

```apex
public class MaxOrderValueValidator {

    private static final Decimal MAX_ORDER_VALUE = 500000.00;

    public static List<CartValidationOutput> validate(Id cartId) {
        List<CartValidationOutput> errors = new List<CartValidationOutput>();

        WebCart cart = [
            SELECT TotalAmount FROM WebCart
            WHERE Id = :cartId WITH SECURITY_ENFORCED
        ];

        if (cart.TotalAmount > MAX_ORDER_VALUE) {
            errors.add(new CartValidationOutput(
                CartId = cartId,
                Name = 'Order Value Exceeds Limit',
                Message = 'Maximum order value is '
                          + MAX_ORDER_VALUE.format()
                          + '. Current total: ' + cart.TotalAmount.format(),
                Type = 'Error',
                Level = 'Error'
            ));
        }
        return errors;
    }
}
```

Use Custom Metadata (`OrderValueLimit__mdt`) instead of a hardcoded constant for
configurable limits per buyer group or account tier.

## Product Availability Checks

Verify products are still active and purchasable:

```apex
public class ProductAvailabilityValidator {

    public static List<CartValidationOutput> validate(Id cartId) {
        List<CartValidationOutput> errors = new List<CartValidationOutput>();

        List<CartItem> items = [
            SELECT Id, Product2Id, Product2.Name, Product2.IsActive,
                   Product2.StockKeepingUnit
            FROM CartItem
            WHERE CartId = :cartId AND Type = 'Product'
            WITH SECURITY_ENFORCED
        ];

        for (CartItem ci : items) {
            if (!ci.Product2.IsActive) {
                errors.add(new CartValidationOutput(
                    CartId = cartId,
                    Name = 'Product Unavailable',
                    Message = ci.Product2.Name + ' (' + ci.Product2.StockKeepingUnit
                              + ') is no longer available for purchase',
                    Type = 'Error',
                    Level = 'Error',
                    RelatedEntityId = ci.Id
                ));
            }
        }
        return errors;
    }
}
```

## Custom Validation: Full Template

Complete implementation of `sfdc_checkout.CartValidation` that chains multiple
validation rules:

```apex
global class CompositeCartValidator implements sfdc_checkout.CartValidation {

    global sfdc_checkout.IntegrationStatus startCartProcessAsync(
        sfdc_checkout.IntegrationInfo jobInfo,
        Id cartId
    ) {
        sfdc_checkout.IntegrationStatus integStatus = new sfdc_checkout.IntegrationStatus();
        List<CartValidationOutput> allErrors = new List<CartValidationOutput>();

        // Chain validations in priority order
        allErrors.addAll(ProductAvailabilityValidator.validate(cartId));
        allErrors.addAll(MinOrderQuantityValidator.validate(cartId));
        allErrors.addAll(MaxOrderValueValidator.validate(cartId));

        // Clear previous validation errors for this cart
        List<CartValidationOutput> oldErrors = [
            SELECT Id FROM CartValidationOutput
            WHERE CartId = :cartId
            WITH SECURITY_ENFORCED
        ];
        if (!oldErrors.isEmpty()) {
            delete oldErrors;
        }

        if (!allErrors.isEmpty()) {
            insert allErrors;

            Boolean hasBlockingError = false;
            for (CartValidationOutput cvo : allErrors) {
                if (cvo.Level == 'Error') {
                    hasBlockingError = true;
                    break;
                }
            }
            integStatus.status = hasBlockingError
                ? sfdc_checkout.IntegrationStatus.Status.FAILED
                : sfdc_checkout.IntegrationStatus.Status.SUCCESS;
        } else {
            integStatus.status = sfdc_checkout.IntegrationStatus.Status.SUCCESS;
        }

        return integStatus;
    }
}
```

## Validation Error Display in LWC

### Controller

```apex
public with sharing class CartValidationController {

    @AuraEnabled(cacheable=true)
    public static List<CartValidationOutput> getCartErrors(Id cartId) {
        return [
            SELECT Id, Name, Message, Type, Level, RelatedEntityId
            FROM CartValidationOutput
            WHERE CartId = :cartId
            WITH SECURITY_ENFORCED
            ORDER BY Level ASC, CreatedDate DESC
        ];
    }

    @AuraEnabled
    public static void clearCartErrors(Id cartId) {
        List<CartValidationOutput> errors = [
            SELECT Id FROM CartValidationOutput
            WHERE CartId = :cartId
            WITH SECURITY_ENFORCED
        ];
        if (Schema.sObjectType.CartValidationOutput.isDeletable() && !errors.isEmpty()) {
            delete errors;
        }
    }
}
```

### LWC Component

```javascript
// cartValidationMessages.js
import { LightningElement, api, wire } from 'lwc';
import getCartErrors from '@salesforce/apex/CartValidationController.getCartErrors';
import { refreshApex } from '@salesforce/apex';

export default class CartValidationMessages extends LightningElement {
    @api cartId;
    errors = [];
    _wiredErrors;

    @wire(getCartErrors, { cartId: '$cartId' })
    wiredErrors(result) {
        this._wiredErrors = result;
        if (result.data) {
            this.errors = result.data.map(err => ({
                ...err,
                variant: this.getVariant(err.Level),
                iconName: this.getIcon(err.Level)
            }));
        }
    }

    get hasErrors() {
        return this.errors.length > 0;
    }

    get blockingErrors() {
        return this.errors.filter(e => e.Level === 'Error');
    }

    get warnings() {
        return this.errors.filter(e => e.Level === 'Info' || e.Level === 'Warning');
    }

    get canProceed() {
        return this.blockingErrors.length === 0;
    }

    getVariant(level) {
        const map = { 'Error': 'error', 'Warning': 'warning', 'Info': 'info' };
        return map[level] || 'info';
    }

    getIcon(level) {
        const map = {
            'Error': 'utility:error',
            'Warning': 'utility:warning',
            'Info': 'utility:info'
        };
        return map[level] || 'utility:info';
    }

    @api
    refresh() {
        return refreshApex(this._wiredErrors);
    }
}
```

```html
<!-- cartValidationMessages.html -->
<template>
    <template if:true={hasErrors}>
        <div class="validation-messages slds-m-bottom_medium">
            <template for:each={errors} for:item="err">
                <div key={err.Id} class="slds-m-bottom_x-small">
                    <lightning-alert
                        label={err.Message}
                        variant={err.variant}>
                    </lightning-alert>
                </div>
            </template>
        </div>
    </template>
</template>
```

## Multi-Rule Validation Chaining

For complex scenarios, use a rule engine pattern driven by Custom Metadata:

```apex
public class ValidationRuleEngine {

    public interface CartValidationRule {
        List<CartValidationOutput> execute(Id cartId);
    }

    public static List<CartValidationOutput> runAllRules(Id cartId) {
        List<CartValidationOutput> allResults = new List<CartValidationOutput>();

        for (CartValidationRule__mdt ruleMdt : [
            SELECT ApexClassName__c, ExecutionOrder__c, IsActive__c
            FROM CartValidationRule__mdt
            WHERE IsActive__c = true
            ORDER BY ExecutionOrder__c ASC
        ]) {
            Type ruleType = Type.forName(ruleMdt.ApexClassName__c);
            if (ruleType != null) {
                CartValidationRule rule = (CartValidationRule) ruleType.newInstance();
                allResults.addAll(rule.execute(cartId));
            }
        }
        return allResults;
    }
}
```

### Custom Metadata Setup

Create `CartValidationRule__mdt`:

| Field | Type | Description |
|---|---|---|
| `ApexClassName__c` | Text(255) | Fully qualified Apex class name |
| `ExecutionOrder__c` | Number | Ordering for rule execution |
| `IsActive__c` | Checkbox | Toggle rule on/off without deployment |

Example records:

| Label | ApexClassName__c | ExecutionOrder__c | IsActive__c |
|---|---|---|---|
| Product Availability | ProductAvailabilityValidator | 10 | true |
| Min Order Qty | MinOrderQuantityValidator | 20 | true |
| Max Order Value | MaxOrderValueValidator | 30 | true |
| Entitlement Check | EntitlementValidation | 40 | true |

## Validation Bypass for Admin Users

Allow admin users to skip validation during checkout (e.g., for manual order
corrections):

```apex
public class ValidationBypassHelper {

    private static final String BYPASS_PERMISSION = 'B2B_Bypass_Cart_Validation';

    public static Boolean shouldBypass() {
        return FeatureManagement.checkPermission(BYPASS_PERMISSION);
    }
}
```

Usage inside a validator:

```apex
global sfdc_checkout.IntegrationStatus startCartProcessAsync(
    sfdc_checkout.IntegrationInfo jobInfo,
    Id cartId
) {
    sfdc_checkout.IntegrationStatus integStatus = new sfdc_checkout.IntegrationStatus();

    if (ValidationBypassHelper.shouldBypass()) {
        integStatus.status = sfdc_checkout.IntegrationStatus.Status.SUCCESS;
        return integStatus;
    }

    // Normal validation logic continues...
}
```

Create the Custom Permission `B2B_Bypass_Cart_Validation` and assign it to the
`B2B_Commerce_Admin` permission set.

## Real-Time vs Checkout-Time Validation

| Aspect | Real-Time | Checkout-Time |
|---|---|---|
| Trigger | Cart item add/update/remove | Buyer clicks "Checkout" |
| Implementation | LWC + Apex `@AuraEnabled` | `sfdc_checkout.CartValidation` |
| User experience | Immediate inline messages | Blocking errors on checkout |
| Performance impact | Per-action latency | Single batch validation |
| Use case | Quantity limits, simple availability | Full inventory, entitlements, pricing |

### Real-Time Validation Pattern

```apex
public with sharing class RealTimeCartValidator {

    @AuraEnabled
    public static Map<String, Object> validateCartItem(
        Id cartId, Id productId, Decimal quantity
    ) {
        Map<String, Object> result = new Map<String, Object>{
            'isValid' => true,
            'messages' => new List<String>()
        };

        Product2 product = [
            SELECT MinimumOrderQuantity__c, MaximumOrderQuantity__c, IsActive
            FROM Product2
            WHERE Id = :productId
            WITH SECURITY_ENFORCED
        ];

        List<String> messages = (List<String>) result.get('messages');

        if (!product.IsActive) {
            result.put('isValid', false);
            messages.add('This product is no longer available.');
        }

        if (product.MinimumOrderQuantity__c != null
            && quantity < product.MinimumOrderQuantity__c) {
            result.put('isValid', false);
            messages.add('Minimum order quantity is '
                + product.MinimumOrderQuantity__c + '.');
        }

        if (product.MaximumOrderQuantity__c != null
            && quantity > product.MaximumOrderQuantity__c) {
            result.put('isValid', false);
            messages.add('Maximum order quantity is '
                + product.MaximumOrderQuantity__c + '.');
        }

        return result;
    }
}
```

```javascript
// Calling real-time validation from LWC before add-to-cart
import validateCartItem from '@salesforce/apex/RealTimeCartValidator.validateCartItem';

async handleAddToCart() {
    const validation = await validateCartItem({
        cartId: this.cartId,
        productId: this.productId,
        quantity: this.quantity
    });

    if (!validation.isValid) {
        this.validationErrors = validation.messages;
        return;
    }

    // Proceed with add to cart
    await addItemToCart({ /* ... */ });
}
```
