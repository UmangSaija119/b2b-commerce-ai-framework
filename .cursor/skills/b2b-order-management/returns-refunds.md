# Returns & Refunds Reference

## Return Merchandise Authorization (RMA) Flow

```
Buyer Requests Return
  → Create ReturnOrder (Draft)
  → Validate return eligibility (return window, item condition)
  → Submit for approval (if required)
  → ReturnOrder (Approved)
  → Generate return shipping label
  → Buyer ships items back
  → Warehouse receives items
  → Inspect and update ReturnOrderLineItem status
  → Create CreditMemo
  → Process Refund via payment gateway
  → Close ReturnOrder
  → Adjust inventory (restock or write-off)
```

## ReturnOrder Object Model

```
OrderSummary
 └── ReturnOrder
      ├── ReturnOrderLineItem
      │    ├── OrderItemSummaryId → OrderItemSummary
      │    ├── QuantityReturned
      │    ├── ReasonForReturn
      │    └── RepaymentMethod
      ├── Status: Draft → Submitted → Approved → Closed
      ├── ReturnedById → User
      ├── ReturnOrderNumber
      └── Description
```

### Key ReturnOrder Fields

| Field | Description |
|---|---|
| `OrderSummaryId` | Parent order summary |
| `ReturnOrderNumber` | Auto-generated return number |
| `Status` | `Draft`, `Submitted`, `Approved`, `Closed`, `Cancelled` |
| `ReturnedById` | User who initiated the return |
| `Description` | Return reason/notes |
| `TotalAmount` | Total value of returned items |
| `LifeCycleType` | `Managed` (OMS) or `Unmanaged` |

### Key ReturnOrderLineItem Fields

| Field | Description |
|---|---|
| `ReturnOrderId` | Parent return order |
| `OrderItemSummaryId` | Original order line reference |
| `QuantityReturned` | Number of units being returned |
| `QuantityReceived` | Units received at warehouse |
| `ReasonForReturn` | Picklist: Defective, Wrong Item, No Longer Needed, etc. |
| `RepaymentMethod` | `Original Payment`, `Store Credit`, `Replacement` |
| `TotalPrice` | Line-level refund amount |
| `Description` | Item-level return notes |

## Return Reason Tracking

Define a standard picklist for categorization and analytics:

| API Value | Label | Category |
|---|---|---|
| `DEFECTIVE` | Defective / Damaged | Quality |
| `WRONG_ITEM` | Wrong Item Received | Fulfillment Error |
| `NOT_AS_DESCRIBED` | Not As Described | Catalog Accuracy |
| `NO_LONGER_NEEDED` | No Longer Needed | Buyer Change |
| `ARRIVED_LATE` | Arrived Too Late | Shipping |
| `DUPLICATE_ORDER` | Duplicate Order | Order Error |
| `BETTER_PRICE` | Found Better Price | Pricing |
| `OTHER` | Other | Miscellaneous |

## Creating a Return Order

### Apex Service for Return Creation

```apex
public class ReturnOrderService {

    @AuraEnabled
    public static Id createReturnOrder(
        Id orderSummaryId,
        List<ReturnLineInput> lineInputs
    ) {
        OrderSummary os = [
            SELECT Id, OrderNumber, AccountId
            FROM OrderSummary
            WHERE Id = :orderSummaryId
            WITH SECURITY_ENFORCED
        ];

        validateReturnEligibility(orderSummaryId, lineInputs);

        ReturnOrder ro = new ReturnOrder(
            OrderSummaryId = orderSummaryId,
            Status = 'Draft',
            ReturnedById = UserInfo.getUserId(),
            Description = 'Return request for order ' + os.OrderNumber
        );
        insert Security.stripInaccessible(AccessType.CREATABLE,
            new List<ReturnOrder>{ ro }).getRecords();
        ro = [SELECT Id FROM ReturnOrder
              WHERE Id = :ro.Id WITH SECURITY_ENFORCED];

        List<ReturnOrderLineItem> roLines = new List<ReturnOrderLineItem>();
        for (ReturnLineInput input : lineInputs) {
            roLines.add(new ReturnOrderLineItem(
                ReturnOrderId = ro.Id,
                OrderItemSummaryId = input.orderItemSummaryId,
                QuantityReturned = input.quantity,
                ReasonForReturn = input.reason,
                RepaymentMethod = input.repaymentMethod,
                Description = input.notes
            ));
        }
        insert Security.stripInaccessible(AccessType.CREATABLE,
            roLines).getRecords();

        return ro.Id;
    }

    private static void validateReturnEligibility(
        Id orderSummaryId,
        List<ReturnLineInput> lineInputs
    ) {
        Integer returnWindowDays = Integer.valueOf(
            ReturnPolicy__mdt.getInstance('Default').ReturnWindowDays__c
        );
        OrderSummary os = [
            SELECT OrderedDate FROM OrderSummary
            WHERE Id = :orderSummaryId
            WITH SECURITY_ENFORCED
        ];

        if (os.OrderedDate.addDays(returnWindowDays) < Date.today()) {
            throw new AuraHandledException(
                'Return window of ' + returnWindowDays + ' days has expired.'
            );
        }

        Set<Id> requestedItemIds = new Set<Id>();
        Map<Id, Decimal> requestedQty = new Map<Id, Decimal>();
        for (ReturnLineInput input : lineInputs) {
            requestedItemIds.add(input.orderItemSummaryId);
            requestedQty.put(input.orderItemSummaryId, input.quantity);
        }

        List<OrderItemSummary> items = [
            SELECT Id, Quantity, QuantityReturned
            FROM OrderItemSummary
            WHERE Id IN :requestedItemIds
            WITH SECURITY_ENFORCED
        ];

        for (OrderItemSummary ois : items) {
            Decimal available = ois.Quantity - ois.QuantityReturned;
            Decimal requested = requestedQty.get(ois.Id);
            if (requested > available) {
                throw new AuraHandledException(
                    'Cannot return ' + requested + ' units. '
                    + 'Only ' + available + ' eligible for return.'
                );
            }
        }
    }

    public class ReturnLineInput {
        @AuraEnabled public Id orderItemSummaryId;
        @AuraEnabled public Decimal quantity;
        @AuraEnabled public String reason;
        @AuraEnabled public String repaymentMethod;
        @AuraEnabled public String notes;
    }
}
```

## Refund Processing

### Full Refund via ConnectApi

```apex
public class RefundService {

    public static Id processFullRefund(Id orderSummaryId) {
        ConnectApi.EnsureRefundsAsyncInputRepresentation input =
            new ConnectApi.EnsureRefundsAsyncInputRepresentation();
        input.excessFundsAmount = 0;

        ConnectApi.EnsureRefundsAsyncOutputRepresentation output =
            ConnectApi.OrderSummary.ensureRefundsAsync(
                orderSummaryId, input
            );

        return output.backgroundOperationId;
    }
}
```

### Partial Refund

```apex
public class PartialRefundService {

    @AuraEnabled
    public static void processPartialRefund(
        Id orderSummaryId,
        List<RefundLineInput> refundLines
    ) {
        ConnectApi.ChangeInputRepresentation changeInput =
            new ConnectApi.ChangeInputRepresentation();

        List<ConnectApi.ChangeItemInputRepresentation> changeItems =
            new List<ConnectApi.ChangeItemInputRepresentation>();

        for (RefundLineInput line : refundLines) {
            ConnectApi.ChangeItemInputRepresentation item =
                new ConnectApi.ChangeItemInputRepresentation();
            item.orderItemSummaryId = line.orderItemSummaryId;
            item.quantity = line.quantity;
            item.reason = line.reason;
            item.shippingReductionFlag = line.refundShipping;
            changeItems.add(item);
        }

        changeInput.changeItems = changeItems;

        ConnectApi.SubmitReturnOutputRepresentation output =
            ConnectApi.OrderSummary.submitReturn(
                orderSummaryId, changeInput
            );

        if (output.changeOrderId != null) {
            processRefundForChangeOrder(output.changeOrderId);
        }
    }

    private static void processRefundForChangeOrder(Id changeOrderId) {
        ConnectApi.EnsureRefundsAsyncInputRepresentation refundInput =
            new ConnectApi.EnsureRefundsAsyncInputRepresentation();
        refundInput.excessFundsAmount = 0;

        Order changeOrder = [
            SELECT OrderSummaryId FROM Order
            WHERE Id = :changeOrderId
            WITH SECURITY_ENFORCED
        ];

        ConnectApi.OrderSummary.ensureRefundsAsync(
            changeOrder.OrderSummaryId, refundInput
        );
    }

    public class RefundLineInput {
        @AuraEnabled public Id orderItemSummaryId;
        @AuraEnabled public Decimal quantity;
        @AuraEnabled public String reason;
        @AuraEnabled public Boolean refundShipping;
    }
}
```

## Credit Memo Generation

Credit memos are created automatically when a return is processed via OMS.
For custom credit memo generation:

```apex
public class CreditMemoService {

    public static Id createCreditMemo(
        Id orderSummaryId, Decimal creditAmount, String reason
    ) {
        CreditMemo memo = new CreditMemo(
            ReferenceEntityId = orderSummaryId,
            CreditDate = Date.today(),
            Description = reason,
            Status = 'Draft'
        );
        insert Security.stripInaccessible(AccessType.CREATABLE,
            new List<CreditMemo>{ memo }).getRecords();
        memo = [SELECT Id FROM CreditMemo
                WHERE Id = :memo.Id WITH SECURITY_ENFORCED];

        CreditMemoLine line = new CreditMemoLine(
            CreditMemoId = memo.Id,
            Amount = creditAmount,
            Description = reason,
            Type = 'Charge'
        );
        insert Security.stripInaccessible(AccessType.CREATABLE,
            new List<CreditMemoLine>{ line }).getRecords();

        memo.Status = 'Posted';
        update Security.stripInaccessible(AccessType.UPDATABLE,
            new List<CreditMemo>{ memo }).getRecords();

        return memo.Id;
    }
}
```

## Restocking Logic and Inventory Adjustment

After receiving returned items, update inventory and determine disposition:

```apex
public class RestockingService {

    @AuraEnabled
    public static void processReceivedReturn(
        Id returnOrderId,
        List<ReceivedItemInput> receivedItems
    ) {
        ReturnOrder ro = [
            SELECT Id, Status FROM ReturnOrder
            WHERE Id = :returnOrderId
            WITH SECURITY_ENFORCED
        ];

        List<ReturnOrderLineItem> lineItems = [
            SELECT Id, QuantityReturned, QuantityReceived,
                   OrderItemSummary.Product2Id
            FROM ReturnOrderLineItem
            WHERE ReturnOrderId = :returnOrderId
            WITH SECURITY_ENFORCED
        ];

        Map<Id, ReceivedItemInput> inputMap = new Map<Id, ReceivedItemInput>();
        for (ReceivedItemInput item : receivedItems) {
            inputMap.put(item.returnOrderLineItemId, item);
        }

        List<ReturnOrderLineItem> toUpdate = new List<ReturnOrderLineItem>();
        for (ReturnOrderLineItem roli : lineItems) {
            ReceivedItemInput input = inputMap.get(roli.Id);
            if (input != null) {
                roli.QuantityReceived = input.quantityReceived;
                toUpdate.add(roli);

                if (input.disposition == 'Restock') {
                    adjustInventory(
                        roli.OrderItemSummary.Product2Id,
                        input.quantityReceived,
                        'Return Restock'
                    );
                }
            }
        }
        update Security.stripInaccessible(AccessType.UPDATABLE,
            toUpdate).getRecords();
    }

    private static void adjustInventory(
        Id productId, Decimal quantity, String reason
    ) {
        // Placeholder – integrate with your inventory management system.
        // For Salesforce Omnichannel Inventory, use ConnectApi.OciUpdateInventory
        System.debug('Restock ' + quantity + ' of product '
            + productId + ' – ' + reason);
    }

    public class ReceivedItemInput {
        @AuraEnabled public Id returnOrderLineItemId;
        @AuraEnabled public Decimal quantityReceived;
        @AuraEnabled public String disposition; // 'Restock', 'Damaged', 'Dispose'
        @AuraEnabled public String inspectionNotes;
    }
}
```

## Self-Service Return Portal (LWC)

### Return Request Component

```javascript
// returnRequest.js
import { LightningElement, api, wire } from 'lwc';
import getEligibleItems from
    '@salesforce/apex/ReturnPortalController.getEligibleItems';
import createReturnOrder from
    '@salesforce/apex/ReturnOrderService.createReturnOrder';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

const REASON_OPTIONS = [
    { label: 'Defective / Damaged', value: 'DEFECTIVE' },
    { label: 'Wrong Item Received', value: 'WRONG_ITEM' },
    { label: 'Not As Described', value: 'NOT_AS_DESCRIBED' },
    { label: 'No Longer Needed', value: 'NO_LONGER_NEEDED' },
    { label: 'Arrived Too Late', value: 'ARRIVED_LATE' },
    { label: 'Other', value: 'OTHER' }
];

export default class ReturnRequest extends LightningElement {
    @api orderSummaryId;
    eligibleItems = [];
    selectedItems = [];
    reasonOptions = REASON_OPTIONS;
    isLoading = false;
    error;

    @wire(getEligibleItems, { orderSummaryId: '$orderSummaryId' })
    wiredItems({ data, error }) {
        if (data) {
            this.eligibleItems = data.map(item => ({
                ...item,
                selectedQuantity: 0,
                selectedReason: '',
                isSelected: false
            }));
            this.error = undefined;
        } else if (error) {
            this.error = error;
        }
    }

    handleItemSelect(event) {
        const itemId = event.target.dataset.id;
        this.eligibleItems = this.eligibleItems.map(item => {
            if (item.Id === itemId) {
                return { ...item, isSelected: event.target.checked };
            }
            return item;
        });
    }

    handleQuantityChange(event) {
        const itemId = event.target.dataset.id;
        this.eligibleItems = this.eligibleItems.map(item => {
            if (item.Id === itemId) {
                return { ...item, selectedQuantity: event.target.value };
            }
            return item;
        });
    }

    handleReasonChange(event) {
        const itemId = event.target.dataset.id;
        this.eligibleItems = this.eligibleItems.map(item => {
            if (item.Id === itemId) {
                return { ...item, selectedReason: event.target.value };
            }
            return item;
        });
    }

    async handleSubmitReturn() {
        this.isLoading = true;
        const lineInputs = this.eligibleItems
            .filter(item => item.isSelected && item.selectedQuantity > 0)
            .map(item => ({
                orderItemSummaryId: item.Id,
                quantity: item.selectedQuantity,
                reason: item.selectedReason,
                repaymentMethod: 'Original Payment',
                notes: ''
            }));

        if (lineInputs.length === 0) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Error',
                message: 'Please select at least one item to return.',
                variant: 'error'
            }));
            this.isLoading = false;
            return;
        }

        try {
            const returnId = await createReturnOrder({
                orderSummaryId: this.orderSummaryId,
                lineInputs
            });
            this.dispatchEvent(new ShowToastEvent({
                title: 'Return Submitted',
                message: 'Your return request has been submitted.',
                variant: 'success'
            }));
            this.dispatchEvent(new CustomEvent('returncreated', {
                detail: { returnOrderId: returnId }
            }));
        } catch (error) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Error',
                message: error.body.message,
                variant: 'error'
            }));
        } finally {
            this.isLoading = false;
        }
    }
}
```

```html
<!-- returnRequest.html -->
<template>
    <lightning-card title="Request a Return" icon-name="standard:return_order">
        <template if:true={error}>
            <div class="slds-p-around_medium slds-text-color_error">
                {error.body.message}
            </div>
        </template>

        <div class="slds-p-around_medium">
            <table class="slds-table slds-table_bordered">
                <thead>
                    <tr>
                        <th scope="col">Select</th>
                        <th scope="col">Product</th>
                        <th scope="col">Ordered Qty</th>
                        <th scope="col">Returnable Qty</th>
                        <th scope="col">Return Qty</th>
                        <th scope="col">Reason</th>
                    </tr>
                </thead>
                <tbody>
                    <template for:each={eligibleItems} for:item="item">
                        <tr key={item.Id}>
                            <td>
                                <lightning-input
                                    type="checkbox"
                                    data-id={item.Id}
                                    onchange={handleItemSelect}>
                                </lightning-input>
                            </td>
                            <td>{item.Product2.Name}</td>
                            <td>{item.Quantity}</td>
                            <td>{item.QuantityAvailableToReturn}</td>
                            <td>
                                <lightning-input
                                    type="number"
                                    min="1"
                                    max={item.QuantityAvailableToReturn}
                                    data-id={item.Id}
                                    onchange={handleQuantityChange}
                                    disabled={item.isNotSelected}>
                                </lightning-input>
                            </td>
                            <td>
                                <lightning-combobox
                                    options={reasonOptions}
                                    data-id={item.Id}
                                    onchange={handleReasonChange}
                                    placeholder="Select reason...">
                                </lightning-combobox>
                            </td>
                        </tr>
                    </template>
                </tbody>
            </table>

            <div class="slds-m-top_medium slds-text-align_right">
                <lightning-button
                    label="Submit Return"
                    variant="brand"
                    onclick={handleSubmitReturn}
                    disabled={isLoading}>
                </lightning-button>
            </div>
        </div>
    </lightning-card>
</template>
```

### Return Portal Controller

```apex
public with sharing class ReturnPortalController {

    @AuraEnabled(cacheable=true)
    public static List<OrderItemSummary> getEligibleItems(Id orderSummaryId) {
        return [
            SELECT Id, Product2Id, Product2.Name, Quantity,
                   QuantityReturned, QuantityAvailableToReturn,
                   UnitPrice, TotalPrice
            FROM OrderItemSummary
            WHERE OrderSummaryId = :orderSummaryId
              AND QuantityAvailableToReturn > 0
              AND Type = 'Order Product'
            WITH SECURITY_ENFORCED
        ];
    }
}
```

## Return Approval Workflow

For high-value returns or specific product categories, require approval:

```apex
public class ReturnApprovalService {

    @AuraEnabled
    public static String submitReturnForApproval(Id returnOrderId) {
        ReturnOrder ro = [
            SELECT Id, TotalAmount, OrderSummaryId
            FROM ReturnOrder
            WHERE Id = :returnOrderId
            WITH SECURITY_ENFORCED
        ];

        Approval.ProcessSubmitRequest req = new Approval.ProcessSubmitRequest();
        req.setObjectId(returnOrderId);
        req.setSubmitterId(UserInfo.getUserId());
        req.setComments('Return approval request. Amount: $' + ro.TotalAmount);
        req.setProcessDefinitionNameOrId('B2B_Return_Approval');

        Approval.ProcessResult result = Approval.process(req);
        if (result.isSuccess()) {
            ro.Status = 'Submitted';
            update Security.stripInaccessible(AccessType.UPDATABLE,
                new List<ReturnOrder>{ ro }).getRecords();
            return 'Return submitted for approval';
        } else {
            throw new AuraHandledException('Return approval submission failed');
        }
    }
}
```

## Return Shipping Label Generation

Integrate with a shipping provider to generate prepaid return labels:

```apex
public class ReturnShippingLabelService {

    @AuraEnabled
    public static ReturnLabelResult generateReturnLabel(Id returnOrderId) {
        ReturnOrder ro = [
            SELECT Id, OrderSummary.Account.ShippingStreet,
                   OrderSummary.Account.ShippingCity,
                   OrderSummary.Account.ShippingState,
                   OrderSummary.Account.ShippingPostalCode,
                   OrderSummary.Account.ShippingCountry
            FROM ReturnOrder
            WHERE Id = :returnOrderId
            WITH SECURITY_ENFORCED
        ];

        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:ShippingProvider/v1/return-labels');
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');

        Map<String, Object> body = new Map<String, Object>{
            'returnOrderId' => ro.Id,
            'shipFrom' => new Map<String, String>{
                'street' => ro.OrderSummary.Account.ShippingStreet,
                'city' => ro.OrderSummary.Account.ShippingCity,
                'state' => ro.OrderSummary.Account.ShippingState,
                'postalCode' => ro.OrderSummary.Account.ShippingPostalCode,
                'country' => ro.OrderSummary.Account.ShippingCountry
            },
            'shipTo' => getWarehouseAddress()
        };
        req.setBody(JSON.serialize(body));

        Http http = new Http();
        HttpResponse res = http.send(req);

        if (res.getStatusCode() == 200) {
            Map<String, Object> responseBody =
                (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
            ReturnLabelResult result = new ReturnLabelResult();
            result.trackingNumber = (String) responseBody.get('trackingNumber');
            result.labelUrl = (String) responseBody.get('labelUrl');
            result.carrier = (String) responseBody.get('carrier');
            return result;
        } else {
            throw new AuraHandledException(
                'Failed to generate return label: ' + res.getBody()
            );
        }
    }

    private static Map<String, String> getWarehouseAddress() {
        ReturnPolicy__mdt policy = ReturnPolicy__mdt.getInstance('Default');
        return new Map<String, String>{
            'street' => policy.WarehouseStreet__c,
            'city' => policy.WarehouseCity__c,
            'state' => policy.WarehouseState__c,
            'postalCode' => policy.WarehousePostalCode__c,
            'country' => policy.WarehouseCountry__c
        };
    }

    public class ReturnLabelResult {
        @AuraEnabled public String trackingNumber;
        @AuraEnabled public String labelUrl;
        @AuraEnabled public String carrier;
    }
}
```

## Return Analytics

### SOQL for Return Reason Analysis

```apex
public with sharing class ReturnAnalyticsController {

    @AuraEnabled(cacheable=true)
    public static List<AggregateResult> getReturnsByReason(
        Date startDate, Date endDate
    ) {
        return [
            SELECT ReasonForReturn, COUNT(Id) returnCount,
                   SUM(TotalPrice) totalValue
            FROM ReturnOrderLineItem
            WHERE CreatedDate >= :startDate
              AND CreatedDate <= :endDate
            WITH SECURITY_ENFORCED
            GROUP BY ReasonForReturn
            ORDER BY COUNT(Id) DESC
        ];
    }

    @AuraEnabled(cacheable=true)
    public static List<AggregateResult> getReturnsByProduct(
        Date startDate, Date endDate
    ) {
        return [
            SELECT OrderItemSummary.Product2.Name productName,
                   COUNT(Id) returnCount,
                   SUM(QuantityReturned) totalQuantity,
                   SUM(TotalPrice) totalValue
            FROM ReturnOrderLineItem
            WHERE CreatedDate >= :startDate
              AND CreatedDate <= :endDate
            WITH SECURITY_ENFORCED
            GROUP BY OrderItemSummary.Product2.Name
            ORDER BY SUM(QuantityReturned) DESC
            LIMIT 20
        ];
    }

    @AuraEnabled(cacheable=true)
    public static ReturnMetrics getReturnMetrics(
        Date startDate, Date endDate
    ) {
        AggregateResult[] results = [
            SELECT COUNT(Id) totalReturns,
                   SUM(TotalAmount) totalRefundValue,
                   AVG(TotalAmount) avgRefundValue
            FROM ReturnOrder
            WHERE CreatedDate >= :startDate
              AND CreatedDate <= :endDate
              AND Status != 'Cancelled'
            WITH SECURITY_ENFORCED
        ];

        ReturnMetrics metrics = new ReturnMetrics();
        if (!results.isEmpty()) {
            metrics.totalReturns = (Integer) results[0].get('totalReturns');
            metrics.totalRefundValue = (Decimal) results[0].get('totalRefundValue');
            metrics.avgRefundValue = (Decimal) results[0].get('avgRefundValue');
        }
        return metrics;
    }

    public class ReturnMetrics {
        @AuraEnabled public Integer totalReturns = 0;
        @AuraEnabled public Decimal totalRefundValue = 0;
        @AuraEnabled public Decimal avgRefundValue = 0;
    }
}
```
