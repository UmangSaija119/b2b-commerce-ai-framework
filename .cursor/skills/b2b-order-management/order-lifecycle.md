# Order Lifecycle Reference

## Order Creation from Cart

When checkout completes, the cart-to-order conversion creates order records
from the cart hierarchy. This can happen via the standard `sfdc_checkout`
Create Order action in Flow Builder or via custom Apex.

### Field Mapping: Cart → Order

| Cart Field | Order Field |
|---|---|
| `WebCart.AccountId` | `Order.AccountId` |
| `WebCart.OwnerId` | `Order.OwnerId` |
| `WebCart.TotalAmount` | `Order.TotalAmount` (calculated) |
| `WebCart.CurrencyIsoCode` | `Order.CurrencyIsoCode` |
| `WebCart.WebStoreId` | `Order.SalesStoreId` |
| `CartItem.Product2Id` | `OrderItem.Product2Id` |
| `CartItem.Quantity` | `OrderItem.Quantity` |
| `CartItem.SalesPrice` | `OrderItem.UnitPrice` |
| `CartItem.ListPrice` | `OrderItem.ListPrice` |
| `CartItem.TotalPrice` | `OrderItem.TotalLineAmount` |
| `CartDeliveryGroup.*` | `OrderDeliveryGroup.*` |
| `CartDeliveryGroupMethod.*` | `OrderDeliveryMethod.*` |

### Custom Cart-to-Order with Additional Fields

```apex
public class OrderCreationService {

    public static Order createOrderFromCart(Id cartId) {
        WebCart cart = [
            SELECT Id, AccountId, OwnerId, WebStoreId, TotalAmount,
                   CurrencyIsoCode, BillingStreet, BillingCity,
                   BillingState, BillingPostalCode, BillingCountry,
                   (SELECT Id, Product2Id, Quantity, SalesPrice, ListPrice,
                           TotalPrice, CartDeliveryGroupId, Type, Sku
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
            OwnerId = cart.OwnerId,
            Status = 'Draft',
            EffectiveDate = Date.today(),
            Pricebook2Id = getStorePricebook(cart.WebStoreId),
            CurrencyIsoCode = cart.CurrencyIsoCode,
            BillingStreet = cart.BillingStreet,
            BillingCity = cart.BillingCity,
            BillingState = cart.BillingState,
            BillingPostalCode = cart.BillingPostalCode,
            BillingCountry = cart.BillingCountry
        );
        insert Security.stripInaccessible(AccessType.CREATABLE,
            new List<Order>{ ord }).getRecords();
        ord = [SELECT Id FROM Order WHERE Id = :ord.Id WITH SECURITY_ENFORCED];

        Map<Id, Id> cdgToOdg = createDeliveryGroups(cart, ord.Id);
        createOrderItems(cart, ord.Id, cdgToOdg);

        return ord;
    }

    private static Map<Id, Id> createDeliveryGroups(WebCart cart, Id orderId) {
        Map<Id, Id> cdgToOdg = new Map<Id, Id>();
        List<OrderDeliveryGroup> odgs = new List<OrderDeliveryGroup>();

        for (CartDeliveryGroup cdg : cart.CartDeliveryGroups) {
            odgs.add(new OrderDeliveryGroup(
                OrderId = orderId,
                DeliverToName = cdg.DeliverToName,
                DeliverToStreet = cdg.DeliverToStreet,
                DeliverToCity = cdg.DeliverToCity,
                DeliverToState = cdg.DeliverToState,
                DeliverToPostalCode = cdg.DeliverToPostalCode,
                DeliverToCountry = cdg.DeliverToCountry
            ));
        }
        insert Security.stripInaccessible(AccessType.CREATABLE, odgs).getRecords();

        Integer idx = 0;
        for (CartDeliveryGroup cdg : cart.CartDeliveryGroups) {
            cdgToOdg.put(cdg.Id, odgs[idx].Id);
            idx++;
        }
        return cdgToOdg;
    }

    private static void createOrderItems(
        WebCart cart, Id orderId, Map<Id, Id> cdgToOdg
    ) {
        List<OrderItem> items = new List<OrderItem>();
        for (CartItem ci : cart.CartItems) {
            items.add(new OrderItem(
                OrderId = orderId,
                Product2Id = ci.Product2Id,
                Quantity = ci.Quantity,
                UnitPrice = ci.SalesPrice,
                ListPrice = ci.ListPrice,
                TotalLineAmount = ci.TotalPrice,
                OrderDeliveryGroupId = cdgToOdg.get(ci.CartDeliveryGroupId),
                Type = 'Order Product'
            ));
        }
        insert Security.stripInaccessible(AccessType.CREATABLE, items).getRecords();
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

## Order Status Values and Transitions

### Standard Status Values

| Status | Description | Editable | Next States |
|---|---|---|---|
| `Draft` | Newly created, pending confirmation | Yes | Activated, Cancelled |
| `Activated` | Confirmed, submitted for processing | No | Fulfilled, Cancelled |
| `Fulfilled` | All items shipped/delivered | No | (terminal) |
| `Cancelled` | Order cancelled | No | (terminal) |

### Status Transition Rules

```apex
public class OrderStatusService {

    private static final Map<String, Set<String>> VALID_TRANSITIONS =
        new Map<String, Set<String>>{
            'Draft'     => new Set<String>{ 'Activated', 'Cancelled' },
            'Activated' => new Set<String>{ 'Fulfilled', 'Cancelled' }
        };

    public static void transitionStatus(Id orderId, String newStatus) {
        Order ord = [
            SELECT Id, Status FROM Order
            WHERE Id = :orderId
            WITH SECURITY_ENFORCED
        ];

        Set<String> allowed = VALID_TRANSITIONS.get(ord.Status);
        if (allowed == null || !allowed.contains(newStatus)) {
            throw new OrderStatusException(
                'Cannot transition from ' + ord.Status + ' to ' + newStatus
            );
        }

        ord.Status = newStatus;
        update Security.stripInaccessible(AccessType.UPDATABLE,
            new List<Order>{ ord }).getRecords();
    }

    public class OrderStatusException extends Exception {}
}
```

### Custom Status Transitions

To add custom statuses (e.g., `Pending Approval`, `Backordered`), use a
custom picklist field instead of overriding the standard `Status`:

```apex
public class CustomOrderStatusService {

    @AuraEnabled
    public static void updateCustomStatus(Id orderId, String newStatus) {
        Order ord = [
            SELECT Id, CustomOrderStatus__c FROM Order
            WHERE Id = :orderId
            WITH SECURITY_ENFORCED
        ];

        validateCustomTransition(ord.CustomOrderStatus__c, newStatus);

        ord.CustomOrderStatus__c = newStatus;
        update Security.stripInaccessible(AccessType.UPDATABLE,
            new List<Order>{ ord }).getRecords();
    }

    private static void validateCustomTransition(String current, String next) {
        Map<String, Set<String>> transitions = new Map<String, Set<String>>{
            'New'              => new Set<String>{ 'Pending Approval', 'Cancelled' },
            'Pending Approval' => new Set<String>{ 'Approved', 'Rejected' },
            'Approved'         => new Set<String>{ 'In Fulfillment', 'Cancelled' },
            'In Fulfillment'   => new Set<String>{ 'Shipped', 'Backordered' },
            'Backordered'      => new Set<String>{ 'In Fulfillment', 'Cancelled' },
            'Shipped'          => new Set<String>{ 'Delivered' }
        };
        Set<String> allowed = transitions.get(current);
        if (allowed == null || !allowed.contains(next)) {
            throw new AuraHandledException(
                'Invalid transition: ' + current + ' → ' + next
            );
        }
    }
}
```

## OrderSummary Generation (Salesforce OMS)

When Salesforce Order Management is enabled, an `OrderSummary` is created
from the activated `Order`:

```apex
public class OrderSummaryService {

    public static Id createOrderSummary(Id orderId) {
        ConnectApi.OrderSummaryInputRepresentation input =
            new ConnectApi.OrderSummaryInputRepresentation();
        input.orderId = orderId;
        input.orderLifeCycleType = 'MANAGED';

        ConnectApi.OrderSummaryOutputRepresentation output =
            ConnectApi.OrderSummaryCreation.createOrderSummary(input);

        return output.orderSummaryId;
    }
}
```

### OrderSummary Key Fields

| Field | Description |
|---|---|
| `OriginalOrderId` | Source Order record |
| `OrderNumber` | Display-friendly order number |
| `GrandTotalAmount` | Total including tax and shipping |
| `TotalAdjustedProductAmount` | Product total after discounts |
| `TotalTaxAmount` | Tax total |
| `Status` | Summary-level status |
| `BillingAddress` | Compound billing address |
| `AccountId` | Buyer account |
| `OrderedDate` | Date the order was placed |

## Fulfillment Order Creation

FulfillmentOrders represent units of work for warehouse/fulfillment:

```apex
public class FulfillmentService {

    public static Id createFulfillmentOrder(
        Id orderSummaryId, Id fulfillmentLocationId
    ) {
        List<OrderItemSummary> lineItems = [
            SELECT Id, Quantity, QuantityAvailableToFulfill
            FROM OrderItemSummary
            WHERE OrderSummaryId = :orderSummaryId
              AND QuantityAvailableToFulfill > 0
              AND Type = 'Order Product'
            WITH SECURITY_ENFORCED
        ];

        ConnectApi.FulfillmentOrderInputRepresentation input =
            new ConnectApi.FulfillmentOrderInputRepresentation();
        input.orderSummaryId = orderSummaryId;
        input.fulfillmentType = 'warehouse';

        List<ConnectApi.FulfillmentGroupInputRepresentation> groups =
            new List<ConnectApi.FulfillmentGroupInputRepresentation>();

        ConnectApi.FulfillmentGroupInputRepresentation group =
            new ConnectApi.FulfillmentGroupInputRepresentation();
        group.fulfilledFromLocationId = fulfillmentLocationId;
        group.fulfillmentType = 'warehouse';

        List<ConnectApi.OrderItemSummaryInputRepresentation> items =
            new List<ConnectApi.OrderItemSummaryInputRepresentation>();

        for (OrderItemSummary ois : lineItems) {
            ConnectApi.OrderItemSummaryInputRepresentation item =
                new ConnectApi.OrderItemSummaryInputRepresentation();
            item.orderItemSummaryId = ois.Id;
            item.quantity = ois.QuantityAvailableToFulfill;
            items.add(item);
        }
        group.orderItemSummaries = items;
        groups.add(group);
        input.fulfillmentGroups = groups;

        ConnectApi.FulfillmentOrderOutputRepresentation output =
            ConnectApi.FulfillmentOrder.createFulfillmentOrders(input);

        return output.fulfillmentOrderIds[0];
    }
}
```

### Fulfillment Status Lifecycle

```
Draft → Assigned → Picking → Packed → Shipped → Fulfilled
```

## Invoice Generation

Generate invoices from fulfilled orders:

```apex
public class InvoiceService {

    public static Id createInvoice(Id orderSummaryId) {
        ConnectApi.EnsureFundsAsyncInputRepresentation input =
            new ConnectApi.EnsureFundsAsyncInputRepresentation();
        input.orderSummaryId = orderSummaryId;

        ConnectApi.EnsureFundsAsyncOutputRepresentation output =
            ConnectApi.OrderSummary.ensureFundsAsync(
                orderSummaryId, input
            );

        return output.backgroundOperationId;
    }
}
```

## Shipment Tracking Integration

Track shipments by storing carrier and tracking data on the fulfillment:

```apex
public class ShipmentTrackingService {

    @AuraEnabled
    public static void addTrackingInfo(
        Id fulfillmentOrderId,
        String carrier,
        String trackingNumber,
        String trackingUrl
    ) {
        Shipment shipment = new Shipment(
            FulfillmentOrderId = fulfillmentOrderId,
            TrackingNumber = trackingNumber,
            TrackingUrl = trackingUrl,
            Provider = carrier,
            Status = 'Shipped',
            ShipToName = getShipToName(fulfillmentOrderId)
        );
        insert Security.stripInaccessible(AccessType.CREATABLE,
            new List<Shipment>{ shipment }).getRecords();

        FulfillmentOrder fo = new FulfillmentOrder(
            Id = fulfillmentOrderId,
            Status = 'Fulfilled'
        );
        update Security.stripInaccessible(AccessType.UPDATABLE,
            new List<FulfillmentOrder>{ fo }).getRecords();
    }

    private static String getShipToName(Id fulfillmentOrderId) {
        return [
            SELECT FulfilledToName FROM FulfillmentOrder
            WHERE Id = :fulfillmentOrderId
            WITH SECURITY_ENFORCED
        ].FulfilledToName;
    }
}
```

## Order Amendment / Modification

Orders can only be amended before activation. After activation, use cancel
and re-create, or use OrderSummary change orders in OMS:

```apex
public class OrderAmendmentService {

    @AuraEnabled
    public static void updateDraftOrderItem(
        Id orderItemId, Decimal newQuantity, Decimal newUnitPrice
    ) {
        OrderItem item = [
            SELECT Id, OrderId, Quantity, UnitPrice, Order.Status
            FROM OrderItem
            WHERE Id = :orderItemId
            WITH SECURITY_ENFORCED
        ];

        if (item.Order.Status != 'Draft') {
            throw new AuraHandledException(
                'Cannot modify items on an activated order. '
                + 'Use order cancellation and re-creation instead.'
            );
        }

        item.Quantity = newQuantity;
        item.UnitPrice = newUnitPrice;
        item.TotalLineAmount = newQuantity * newUnitPrice;
        update Security.stripInaccessible(AccessType.UPDATABLE,
            new List<OrderItem>{ item }).getRecords();
    }
}
```

## Bulk Order Processing

Process large volumes of orders using Batch Apex:

```apex
public class BulkOrderActivationBatch implements
    Database.Batchable<SObject>, Database.Stateful {

    private Integer successCount = 0;
    private Integer failureCount = 0;
    private List<String> errors = new List<String>();

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, Status, AccountId, OrderNumber
            FROM Order
            WHERE Status = 'Draft'
              AND CreatedDate = TODAY
            WITH SECURITY_ENFORCED
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Order> orders) {
        for (Order ord : orders) {
            ord.Status = 'Activated';
        }
        List<Database.SaveResult> results = Database.update(
            Security.stripInaccessible(AccessType.UPDATABLE, orders).getRecords(),
            false
        );
        for (Integer i = 0; i < results.size(); i++) {
            if (results[i].isSuccess()) {
                successCount++;
            } else {
                failureCount++;
                errors.add(orders[i].OrderNumber + ': '
                    + results[i].getErrors()[0].getMessage());
            }
        }
    }

    public void finish(Database.BatchableContext bc) {
        Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
        mail.setToAddresses(new List<String>{ 'admin@example.com' });
        mail.setSubject('Bulk Order Activation Complete');
        mail.setPlainTextBody(
            'Success: ' + successCount + '\n'
            + 'Failures: ' + failureCount + '\n'
            + String.join(errors, '\n')
        );
        Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ mail });
    }
}
```

## Order History LWC

Display order history for the logged-in buyer:

```javascript
// orderHistory.js
import { LightningElement, wire } from 'lwc';
import getOrders from '@salesforce/apex/OrderHistoryController.getOrders';
import { NavigationMixin } from 'lightning/navigation';

const COLUMNS = [
    { label: 'Order Number', fieldName: 'OrderNumber', type: 'text' },
    { label: 'Date', fieldName: 'EffectiveDate', type: 'date' },
    { label: 'Status', fieldName: 'Status', type: 'text' },
    { label: 'Total', fieldName: 'TotalAmount', type: 'currency' },
    {
        label: 'Actions',
        type: 'button',
        typeAttributes: {
            label: 'View',
            name: 'view',
            variant: 'base'
        }
    },
    {
        type: 'button',
        typeAttributes: {
            label: 'Reorder',
            name: 'reorder',
            variant: 'brand-outline'
        }
    }
];

export default class OrderHistory extends NavigationMixin(LightningElement) {
    columns = COLUMNS;
    orders = [];
    error;

    @wire(getOrders)
    wiredOrders({ data, error }) {
        if (data) {
            this.orders = data;
            this.error = undefined;
        } else if (error) {
            this.error = error;
            this.orders = [];
        }
    }

    handleRowAction(event) {
        const action = event.detail.action.name;
        const row = event.detail.row;
        if (action === 'view') {
            this[NavigationMixin.Navigate]({
                type: 'standard__recordPage',
                attributes: {
                    recordId: row.Id,
                    objectApiName: 'Order',
                    actionName: 'view'
                }
            });
        } else if (action === 'reorder') {
            this.dispatchEvent(new CustomEvent('reorder', {
                detail: { orderId: row.Id }
            }));
        }
    }
}
```

```html
<!-- orderHistory.html -->
<template>
    <lightning-card title="Order History" icon-name="standard:orders">
        <template if:true={error}>
            <div class="slds-p-around_medium slds-text-color_error">
                {error.body.message}
            </div>
        </template>
        <lightning-datatable
            key-field="Id"
            data={orders}
            columns={columns}
            onrowaction={handleRowAction}
            hide-checkbox-column>
        </lightning-datatable>
    </lightning-card>
</template>
```

### Order History Controller

```apex
public with sharing class OrderHistoryController {

    @AuraEnabled(cacheable=true)
    public static List<Order> getOrders() {
        Id userId = UserInfo.getUserId();
        return [
            SELECT Id, OrderNumber, EffectiveDate, Status, TotalAmount,
                   AccountId, Account.Name, CurrencyIsoCode
            FROM Order
            WHERE OwnerId = :userId
            WITH SECURITY_ENFORCED
            ORDER BY EffectiveDate DESC
            LIMIT 200
        ];
    }
}
```

## Reorder Functionality

Clone a previous order's items into a new cart for quick reordering:

```apex
public class ReorderService {

    @AuraEnabled
    public static Id reorderToCart(Id orderId, Id webStoreId, Id accountId) {
        Order originalOrder = [
            SELECT Id,
                   (SELECT Product2Id, Quantity, UnitPrice
                    FROM OrderItems
                    WHERE Type = 'Order Product')
            FROM Order
            WHERE Id = :orderId
            WITH SECURITY_ENFORCED
        ];

        WebCart cart = new WebCart(
            WebStoreId = webStoreId,
            AccountId = accountId,
            OwnerId = UserInfo.getUserId(),
            Status = 'Active',
            Name = 'Reorder from ' + orderId
        );
        insert Security.stripInaccessible(AccessType.CREATABLE,
            new List<WebCart>{ cart }).getRecords();
        cart = [SELECT Id FROM WebCart WHERE Id = :cart.Id WITH SECURITY_ENFORCED];

        CartDeliveryGroup cdg = new CartDeliveryGroup(
            CartId = cart.Id,
            Name = 'Default Delivery Group'
        );
        insert Security.stripInaccessible(AccessType.CREATABLE,
            new List<CartDeliveryGroup>{ cdg }).getRecords();
        cdg = [SELECT Id FROM CartDeliveryGroup
               WHERE Id = :cdg.Id WITH SECURITY_ENFORCED];

        List<CartItem> cartItems = new List<CartItem>();
        for (OrderItem oi : originalOrder.OrderItems) {
            cartItems.add(new CartItem(
                CartId = cart.Id,
                Product2Id = oi.Product2Id,
                Quantity = oi.Quantity,
                ListPrice = oi.UnitPrice,
                SalesPrice = oi.UnitPrice,
                CartDeliveryGroupId = cdg.Id,
                Type = 'Product',
                Name = 'Reorder Item'
            ));
        }
        insert Security.stripInaccessible(AccessType.CREATABLE,
            cartItems).getRecords();

        return cart.Id;
    }
}
```

## Order Event Notifications

Fire platform events for downstream integrations (ERP, WMS, email):

```apex
public class OrderEventService {

    public static void publishOrderEvent(Id orderId, String eventType) {
        Order ord = [
            SELECT Id, OrderNumber, AccountId, TotalAmount, Status
            FROM Order
            WHERE Id = :orderId
            WITH SECURITY_ENFORCED
        ];

        OrderStatusChange__e event = new OrderStatusChange__e(
            OrderId__c = ord.Id,
            OrderNumber__c = ord.OrderNumber,
            AccountId__c = ord.AccountId,
            NewStatus__c = ord.Status,
            EventType__c = eventType,
            Timestamp__c = Datetime.now()
        );
        Database.SaveResult sr = EventBus.publish(event);
        if (!sr.isSuccess()) {
            System.debug(LoggingLevel.ERROR,
                'Failed to publish order event: ' + sr.getErrors());
        }
    }
}
```
