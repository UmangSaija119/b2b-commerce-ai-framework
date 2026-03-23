# Purchase Order Payments Reference

## PO Payment Overview

Purchase Order (PO) payments allow B2B buyers to place orders against an
approved PO number rather than paying by credit card. This is the most common
payment method in B2B commerce.

```
Buyer submits PO number at checkout
 └── PO validation (format, uniqueness, credit limit)
      └── Order created with PO reference
           └── Invoice generated
                └── Buyer pays invoice within payment terms (Net 30/60/90)
```

## PO Payment Method Setup

### Option 1: Alternative Payment Method (Standard Object)

Use `AlternativePaymentMethod` to represent PO payments:

```apex
AlternativePaymentMethod poMethod = new AlternativePaymentMethod(
    AccountId = buyerAccountId,
    Label = 'Purchase Order',
    ProcessingMode = 'External',
    Status = 'Active'
);
insert Security.stripInaccessible(AccessType.CREATABLE,
    new List<AlternativePaymentMethod>{ poMethod }).getRecords();
```

### Option 2: Custom Object for PO Tracking

For advanced PO lifecycle management, create a custom object:

```
PurchaseOrder__c
 ├── PONumber__c (Text, Unique, External ID)
 ├── BuyerAccount__c (Lookup → Account)
 ├── Amount__c (Currency)
 ├── RemainingBalance__c (Currency, Formula or Roll-Up)
 ├── Status__c (Picklist: Draft, Submitted, Approved, Rejected, Closed, Expired)
 ├── PaymentTerms__c (Picklist: Net30, Net60, Net90, DueOnReceipt)
 ├── ExpirationDate__c (Date)
 ├── ApprovalDate__c (Date)
 ├── ApprovedBy__c (Lookup → User)
 ├── Notes__c (Long Text Area)
 └── Orders (related list of Order records via custom lookup)
```

### Custom Fields on Order for PO Reference

```
Order
 ├── PONumber__c (Text) — the buyer's PO number
 ├── PurchaseOrder__c (Lookup → PurchaseOrder__c) — link to PO record
 └── PaymentTerms__c (Picklist) — copied from PO at order creation
```

## PO Number Capture in Checkout LWC

### Custom Checkout Step Component

```html
<!-- poPaymentStep.html -->
<template>
    <div class="slds-card slds-p-around_medium">
        <h2 class="slds-text-heading_medium slds-m-bottom_medium">
            Purchase Order Payment
        </h2>

        <lightning-input
            label="PO Number"
            value={poNumber}
            onchange={handlePOChange}
            required
            pattern="^PO-\d{6,10}$"
            message-when-pattern-mismatch="PO number must be in format PO-XXXXXX"
            placeholder="PO-123456">
        </lightning-input>

        <lightning-combobox
            label="Payment Terms"
            value={paymentTerms}
            options={paymentTermsOptions}
            onchange={handleTermsChange}
            class="slds-m-top_small">
        </lightning-combobox>

        <lightning-textarea
            label="PO Notes (Optional)"
            value={poNotes}
            onchange={handleNotesChange}
            max-length="500"
            class="slds-m-top_small">
        </lightning-textarea>

        <div class="slds-m-top_medium">
            <lightning-button
                label="Validate PO"
                variant="brand"
                onclick={handleValidatePO}>
            </lightning-button>
        </div>

        <template if:true={validationError}>
            <div class="slds-notify slds-notify_alert slds-alert_error slds-m-top_small">
                <p>{validationError}</p>
            </div>
        </template>

        <template if:true={isValid}>
            <div class="slds-notify slds-notify_alert slds-alert_success slds-m-top_small">
                <p>PO validated successfully. Available balance: {availableBalance}</p>
            </div>
        </template>
    </div>
</template>
```

```javascript
// poPaymentStep.js
import { LightningElement, api, track } from 'lwc';
import validatePO from '@salesforce/apex/POPaymentController.validatePurchaseOrder';
import savePOToCart from '@salesforce/apex/POPaymentController.savePOToCart';

export default class PoPaymentStep extends LightningElement {
    @api cartId;
    @api accountId;

    @track poNumber = '';
    @track paymentTerms = 'Net30';
    @track poNotes = '';
    @track validationError = '';
    @track isValid = false;
    @track availableBalance = '';

    get paymentTermsOptions() {
        return [
            { label: 'Net 30', value: 'Net30' },
            { label: 'Net 60', value: 'Net60' },
            { label: 'Net 90', value: 'Net90' },
            { label: 'Due on Receipt', value: 'DueOnReceipt' }
        ];
    }

    handlePOChange(event) {
        this.poNumber = event.target.value;
        this.isValid = false;
        this.validationError = '';
    }

    handleTermsChange(event) {
        this.paymentTerms = event.detail.value;
    }

    handleNotesChange(event) {
        this.poNotes = event.target.value;
    }

    async handleValidatePO() {
        this.validationError = '';
        this.isValid = false;

        try {
            const result = await validatePO({
                poNumber: this.poNumber,
                accountId: this.accountId,
                cartId: this.cartId
            });

            if (result.isValid) {
                this.isValid = true;
                this.availableBalance = result.availableBalance;
                await savePOToCart({
                    cartId: this.cartId,
                    poNumber: this.poNumber,
                    paymentTerms: this.paymentTerms,
                    poNotes: this.poNotes
                });
                this.dispatchEvent(new CustomEvent('postcomplete'));
            } else {
                this.validationError = result.errorMessage;
            }
        } catch (error) {
            this.validationError = error.body?.message || 'Validation failed';
        }
    }
}
```

## PO Validation Rules

### Apex Validation Service

```apex
public with sharing class POPaymentController {

    @AuraEnabled
    public static Map<String, Object> validatePurchaseOrder(
        String poNumber, Id accountId, Id cartId
    ) {
        Map<String, Object> result = new Map<String, Object>();

        // Format validation
        if (String.isBlank(poNumber) || !Pattern.matches('^PO-\\d{6,10}$', poNumber)) {
            result.put('isValid', false);
            result.put('errorMessage', 'PO number must match format PO-XXXXXX (6-10 digits).');
            return result;
        }

        // Uniqueness check — prevent duplicate PO usage
        List<Order> existingOrders = [
            SELECT Id, OrderNumber
            FROM Order
            WHERE PONumber__c = :poNumber AND AccountId = :accountId
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];
        if (!existingOrders.isEmpty()) {
            result.put('isValid', false);
            result.put('errorMessage',
                'PO number already used on order ' + existingOrders[0].OrderNumber);
            return result;
        }

        // PO record validation (if using custom PurchaseOrder__c)
        List<PurchaseOrder__c> pos = [
            SELECT Id, PONumber__c, Amount__c, RemainingBalance__c,
                   Status__c, ExpirationDate__c, PaymentTerms__c
            FROM PurchaseOrder__c
            WHERE PONumber__c = :poNumber AND BuyerAccount__c = :accountId
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];

        if (pos.isEmpty()) {
            result.put('isValid', false);
            result.put('errorMessage', 'PO number not found for this account.');
            return result;
        }

        PurchaseOrder__c po = pos[0];

        // Status check
        if (po.Status__c != 'Approved') {
            result.put('isValid', false);
            result.put('errorMessage', 'PO is not in Approved status. Current status: ' + po.Status__c);
            return result;
        }

        // Expiration check
        if (po.ExpirationDate__c != null && po.ExpirationDate__c < Date.today()) {
            result.put('isValid', false);
            result.put('errorMessage', 'PO has expired on ' + po.ExpirationDate__c.format());
            return result;
        }

        // Balance check against cart total
        Decimal cartTotal = [
            SELECT TotalAmount FROM WebCart
            WHERE Id = :cartId
            WITH SECURITY_ENFORCED
        ].TotalAmount;

        if (po.RemainingBalance__c < cartTotal) {
            result.put('isValid', false);
            result.put('errorMessage',
                'Insufficient PO balance. Available: $' +
                po.RemainingBalance__c.setScale(2) +
                ', Cart total: $' + cartTotal.setScale(2));
            return result;
        }

        result.put('isValid', true);
        result.put('availableBalance', '$' + po.RemainingBalance__c.setScale(2));
        result.put('paymentTerms', po.PaymentTerms__c);
        return result;
    }

    @AuraEnabled
    public static void savePOToCart(
        Id cartId, String poNumber, String paymentTerms, String poNotes
    ) {
        WebCart cart = [
            SELECT Id FROM WebCart
            WHERE Id = :cartId
            WITH SECURITY_ENFORCED
        ];
        cart.put('PONumber__c', poNumber);
        cart.put('PaymentTerms__c', paymentTerms);
        cart.put('PONotes__c', poNotes);

        update Security.stripInaccessible(AccessType.UPDATABLE,
            new List<WebCart>{ cart }).getRecords();
    }
}
```

### Validation Rules Summary

| Rule | Implementation | Error Message |
|---|---|---|
| Format check | Regex `^PO-\d{6,10}$` | "PO number must match format PO-XXXXXX" |
| Uniqueness | SOQL on `Order.PONumber__c` | "PO number already used on order ORD-XXX" |
| PO exists | SOQL on `PurchaseOrder__c` | "PO number not found for this account" |
| Status = Approved | Field check | "PO is not in Approved status" |
| Not expired | Date comparison | "PO has expired" |
| Sufficient balance | Balance vs cart total | "Insufficient PO balance" |

## Payment Terms Configuration

### Supported Payment Terms

| Term | Description | Due Date Calculation |
|---|---|---|
| `DueOnReceipt` | Payment due immediately upon invoice | Invoice date |
| `Net30` | Payment due 30 days after invoice | Invoice date + 30 |
| `Net60` | Payment due 60 days after invoice | Invoice date + 60 |
| `Net90` | Payment due 90 days after invoice | Invoice date + 90 |
| `2/10Net30` | 2% discount if paid within 10 days, else net 30 | Invoice date + 30 (discount before +10) |

### Applying Terms to Orders

```apex
public class PaymentTermsService {

    public static Date calculateDueDate(String terms, Date invoiceDate) {
        switch on terms {
            when 'DueOnReceipt' { return invoiceDate; }
            when 'Net30' { return invoiceDate.addDays(30); }
            when 'Net60' { return invoiceDate.addDays(60); }
            when 'Net90' { return invoiceDate.addDays(90); }
            when '2/10Net30' { return invoiceDate.addDays(30); }
            when else { return invoiceDate.addDays(30); }
        }
    }

    public static Decimal calculateEarlyPayDiscount(
        String terms, Decimal amount, Date invoiceDate, Date paymentDate
    ) {
        if (terms == '2/10Net30' && paymentDate <= invoiceDate.addDays(10)) {
            return amount * 0.02;
        }
        return 0;
    }
}
```

## PO Approval Workflow

### Salesforce Approval Process Setup

1. **Create Approval Process** on `PurchaseOrder__c`:
   - Entry criteria: `Status__c = 'Submitted'`
   - Approver: Account manager or PO amount-based routing

2. **Approval Steps**:

```
Step 1: Amount < $10,000
 └── Auto-approve (or single approver: Account Manager)

Step 2: Amount $10,000 – $50,000
 └── Approver: Regional Sales Manager

Step 3: Amount > $50,000
 └── Approver: VP of Sales
```

3. **Final Approval Actions**:
   - Field Update: `Status__c` → `Approved`
   - Field Update: `ApprovalDate__c` → `TODAY()`
   - Field Update: `ApprovedBy__c` → `$User.Id`
   - Email Alert: Notify buyer of approval

4. **Final Rejection Actions**:
   - Field Update: `Status__c` → `Rejected`
   - Email Alert: Notify buyer with rejection reason

### Submitting PO for Approval via Apex

```apex
public class POApprovalService {

    @AuraEnabled
    public static String submitPOForApproval(Id purchaseOrderId) {
        Approval.ProcessSubmitRequest req = new Approval.ProcessSubmitRequest();
        req.setObjectId(purchaseOrderId);
        req.setSubmitterId(UserInfo.getUserId());
        req.setComments('PO submitted for approval via B2B storefront.');

        Approval.ProcessResult result = Approval.process(req);

        if (result.isSuccess()) {
            return 'PO submitted for approval. Approval ID: ' + result.getInstanceId();
        } else {
            throw new AuraHandledException(
                'Failed to submit PO: ' + result.getErrors()[0].getMessage()
            );
        }
    }

    @AuraEnabled
    public static String getPOApprovalStatus(Id purchaseOrderId) {
        List<ProcessInstance> instances = [
            SELECT Id, Status, CreatedDate,
                (SELECT Id, StepStatus, Comments, Actor.Name
                 FROM StepsAndWorkitems
                 ORDER BY CreatedDate DESC)
            FROM ProcessInstance
            WHERE TargetObjectId = :purchaseOrderId
            WITH SECURITY_ENFORCED
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];

        if (instances.isEmpty()) {
            return 'No approval process found.';
        }
        return instances[0].Status;
    }
}
```

## PO-to-Invoice Reconciliation

### Invoice Generation Pattern

```apex
public class POInvoiceService {

    public static Invoice__c generateInvoice(Order ord) {
        Invoice__c invoice = new Invoice__c(
            Order__c = ord.Id,
            Account__c = ord.AccountId,
            PONumber__c = ord.PONumber__c,
            Amount__c = ord.TotalAmount,
            PaymentTerms__c = ord.PaymentTerms__c,
            InvoiceDate__c = Date.today(),
            DueDate__c = PaymentTermsService.calculateDueDate(
                ord.PaymentTerms__c, Date.today()
            ),
            Status__c = 'Open'
        );
        insert Security.stripInaccessible(AccessType.CREATABLE,
            new List<Invoice__c>{ invoice }).getRecords();
        return invoice;
    }

    public static void reconcilePayment(Id invoiceId, Decimal paymentAmount) {
        Invoice__c invoice = [
            SELECT Id, Amount__c, PaidAmount__c, Status__c, PaymentTerms__c,
                   InvoiceDate__c
            FROM Invoice__c
            WHERE Id = :invoiceId
            WITH SECURITY_ENFORCED
        ];

        Decimal totalPaid = (invoice.PaidAmount__c == null ? 0 : invoice.PaidAmount__c)
            + paymentAmount;

        Decimal discount = PaymentTermsService.calculateEarlyPayDiscount(
            invoice.PaymentTerms__c, invoice.Amount__c,
            invoice.InvoiceDate__c, Date.today()
        );

        invoice.PaidAmount__c = totalPaid;
        if (totalPaid >= (invoice.Amount__c - discount)) {
            invoice.Status__c = 'Paid';
        } else {
            invoice.Status__c = 'Partially Paid';
        }

        update Security.stripInaccessible(AccessType.UPDATABLE,
            new List<Invoice__c>{ invoice }).getRecords();
    }
}
```

### Reconciliation Object Model

```
PurchaseOrder__c
 └── Order (via PurchaseOrder__c lookup)
      └── Invoice__c (via Order__c lookup)
           └── Payment__c (via Invoice__c lookup)
                ├── Amount__c
                ├── PaymentDate__c
                ├── PaymentMethod__c (Check, Wire, ACH)
                └── ReferenceNumber__c
```

## Credit Limit Enforcement

### Custom Fields on Account

```
Account
 ├── CreditLimit__c (Currency) — maximum allowed outstanding balance
 ├── OutstandingBalance__c (Currency, Roll-Up Summary or Apex-calculated)
 ├── AvailableCredit__c (Formula: CreditLimit__c - OutstandingBalance__c)
 └── CreditHoldStatus__c (Checkbox) — blocks checkout when true
```

### Credit Check Service

```apex
public with sharing class CreditLimitService {

    @AuraEnabled(cacheable=true)
    public static Map<String, Object> checkCreditAvailability(
        Id accountId, Decimal orderAmount
    ) {
        Account acct = [
            SELECT Id, CreditLimit__c, OutstandingBalance__c,
                   AvailableCredit__c, CreditHoldStatus__c
            FROM Account
            WHERE Id = :accountId
            WITH SECURITY_ENFORCED
        ];

        Map<String, Object> result = new Map<String, Object>();

        if (acct.CreditHoldStatus__c == true) {
            result.put('approved', false);
            result.put('reason', 'Account is on credit hold. Please contact your sales representative.');
            return result;
        }

        Decimal available = acct.AvailableCredit__c != null
            ? acct.AvailableCredit__c : 0;

        if (orderAmount > available) {
            result.put('approved', false);
            result.put('reason',
                'Order amount ($' + orderAmount.setScale(2) +
                ') exceeds available credit ($' + available.setScale(2) + ').');
            result.put('availableCredit', available);
            return result;
        }

        result.put('approved', true);
        result.put('availableCredit', available);
        result.put('remainingAfterOrder', available - orderAmount);
        return result;
    }

    public static void updateOutstandingBalance(Id accountId) {
        Decimal totalOutstanding = 0;
        for (AggregateResult ar : [
            SELECT SUM(Amount__c) total
            FROM Invoice__c
            WHERE Account__c = :accountId
              AND Status__c IN ('Open', 'Partially Paid', 'Overdue')
            WITH SECURITY_ENFORCED
        ]) {
            totalOutstanding = (Decimal) ar.get('total');
        }

        Account acct = new Account(
            Id = accountId,
            OutstandingBalance__c = totalOutstanding != null ? totalOutstanding : 0
        );
        update Security.stripInaccessible(AccessType.UPDATABLE,
            new List<Account>{ acct }).getRecords();
    }
}
```

### Enforcing Credit Check in Checkout

Register a checkout validation extension that runs the credit check:

```apex
global class CreditCheckValidation implements sfdc_checkout.CartValidation {

    global sfdc_checkout.IntegrationStatus startCartProcessAsync(
        sfdc_checkout.IntegrationInfo jobInfo, Id cartId
    ) {
        sfdc_checkout.IntegrationStatus integStatus = new sfdc_checkout.IntegrationStatus();

        WebCart cart = [
            SELECT Id, AccountId, TotalAmount
            FROM WebCart WHERE Id = :cartId
            WITH SECURITY_ENFORCED
        ];

        Map<String, Object> creditResult =
            CreditLimitService.checkCreditAvailability(
                cart.AccountId, cart.TotalAmount
            );

        if (!(Boolean) creditResult.get('approved')) {
            CartValidationOutput cvo = new CartValidationOutput(
                CartId = cartId,
                Name = 'Credit Limit Exceeded',
                Message = (String) creditResult.get('reason'),
                Type = 'Error',
                Level = 'Error'
            );
            insert cvo;
            integStatus.status = sfdc_checkout.IntegrationStatus.Status.FAILED;
            return integStatus;
        }

        integStatus.status = sfdc_checkout.IntegrationStatus.Status.SUCCESS;
        return integStatus;
    }
}
```

## PO History and Tracking

### PO Activity Timeline Query

```apex
List<PurchaseOrder__c> poHistory = [
    SELECT Id, PONumber__c, Amount__c, RemainingBalance__c,
           Status__c, PaymentTerms__c, ExpirationDate__c,
           ApprovalDate__c, ApprovedBy__r.Name,
           CreatedDate, LastModifiedDate,
           (SELECT Id, OrderNumber, TotalAmount, Status, CreatedDate
            FROM Orders__r
            ORDER BY CreatedDate DESC),
           (SELECT Id, Amount__c, Status__c, InvoiceDate__c, DueDate__c
            FROM Invoices__r
            ORDER BY InvoiceDate__c DESC)
    FROM PurchaseOrder__c
    WHERE BuyerAccount__c = :accountId
    WITH SECURITY_ENFORCED
    ORDER BY CreatedDate DESC
    LIMIT 50
];
```

### PO Dashboard LWC

```javascript
// poHistoryDashboard.js
import { LightningElement, api, wire } from 'lwc';
import getPOHistory from '@salesforce/apex/POHistoryController.getPOHistory';

export default class PoHistoryDashboard extends LightningElement {
    @api accountId;
    purchaseOrders = [];

    columns = [
        { label: 'PO Number', fieldName: 'PONumber__c', type: 'text' },
        { label: 'Amount', fieldName: 'Amount__c', type: 'currency' },
        { label: 'Balance', fieldName: 'RemainingBalance__c', type: 'currency' },
        { label: 'Status', fieldName: 'Status__c', type: 'text' },
        { label: 'Terms', fieldName: 'PaymentTerms__c', type: 'text' },
        { label: 'Expires', fieldName: 'ExpirationDate__c', type: 'date' }
    ];

    @wire(getPOHistory, { accountId: '$accountId' })
    wiredPOs({ data, error }) {
        if (data) {
            this.purchaseOrders = data;
        }
    }
}
```

```html
<!-- poHistoryDashboard.html -->
<template>
    <lightning-card title="Purchase Order History">
        <lightning-datatable
            key-field="Id"
            data={purchaseOrders}
            columns={columns}
            hide-checkbox-column>
        </lightning-datatable>

        <template if:false={purchaseOrders.length}>
            <div class="slds-align_absolute-center slds-p-around_medium">
                <p class="slds-text-color_weak">No purchase orders found.</p>
            </div>
        </template>
    </lightning-card>
</template>
```

### PO Status Transition Enforcement

```apex
public class POStatusService {

    private static final Map<String, Set<String>> VALID_TRANSITIONS = new Map<String, Set<String>>{
        'Draft' => new Set<String>{ 'Submitted', 'Closed' },
        'Submitted' => new Set<String>{ 'Approved', 'Rejected' },
        'Approved' => new Set<String>{ 'Closed', 'Expired' },
        'Rejected' => new Set<String>{ 'Draft' },
        'Closed' => new Set<String>(),
        'Expired' => new Set<String>()
    };

    public static void validateTransition(String currentStatus, String newStatus) {
        Set<String> allowed = VALID_TRANSITIONS.get(currentStatus);
        if (allowed == null || !allowed.contains(newStatus)) {
            throw new AuraHandledException(
                'Invalid status transition: ' + currentStatus + ' → ' + newStatus
            );
        }
    }
}
```
