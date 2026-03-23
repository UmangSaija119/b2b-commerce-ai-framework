# Approval Workflows Reference

## Approval Process Setup

### Step-by-Step: Approval Process Builder

1. Navigate to **Setup → Approval Processes**.
2. Select the **Order** object.
3. Click **Create New Approval Process → Use Standard Setup Wizard**.
4. Configure the process:

| Setting | Value |
|---|---|
| Process Name | `B2B_Order_Approval` |
| Unique Name | `B2B_Order_Approval` |
| Entry Criteria | `Order.TotalAmount > 5000` (or custom criteria) |
| Record Editability | Administrators only |
| Approver Field | `Order.OwnerId` → Manager |

5. Define **Initial Submission Actions**:
   - Field Update: Set `CustomOrderStatus__c` = `Pending Approval`
   - Email Alert: Send "Order Submitted for Approval" template

6. Define **Approval Steps** (see Multi-Level section below).

7. Define **Final Approval Actions**:
   - Field Update: Set `CustomOrderStatus__c` = `Approved`
   - Email Alert: Send "Order Approved" template
   - Outbound Message (optional): Notify ERP

8. Define **Final Rejection Actions**:
   - Field Update: Set `CustomOrderStatus__c` = `Rejected`
   - Email Alert: Send "Order Rejected" template

9. **Activate** the approval process.

### Entry Criteria Configuration

| Criteria | Formula Example |
|---|---|
| Amount threshold | `Order.TotalAmount > 5000` |
| Buyer role | `Order.Account.BuyerType__c = 'Enterprise'` |
| Product type | `EXISTS(OrderItem WHERE Product2.Family = 'Restricted')` |
| Region-based | `Order.BillingCountry NOT IN ('US', 'CA')` |
| First-time buyer | `Order.Account.OrderCount__c = 0` |

For complex entry criteria, use a formula field on Order:

```
RequiresApproval__c (Formula, Checkbox):
IF(
  OR(
    TotalAmount > 5000,
    Account.BuyerTier__c = 'New',
    CONTAINS(ApprovalFlags__c, 'RESTRICTED_PRODUCT')
  ),
  TRUE,
  FALSE
)
```

## Multi-Level Approval Chains

### Tiered Approval by Amount

| Amount Range | Approver Level | Approver |
|---|---|---|
| $5,001 – $25,000 | Level 1 | Sales Manager |
| $25,001 – $100,000 | Level 2 | Regional Director |
| > $100,000 | Level 3 | VP of Sales |

### Approval Step Configuration

**Step 1 – Manager Approval:**

| Setting | Value |
|---|---|
| Step Name | `Manager_Approval` |
| Step Criteria | `Order.TotalAmount > 5000` |
| Assigned Approver | Related user: `Owner.ManagerId` |
| Reject Behavior | Final Rejection |

**Step 2 – Director Approval:**

| Setting | Value |
|---|---|
| Step Name | `Director_Approval` |
| Step Criteria | `Order.TotalAmount > 25000` |
| Assigned Approver | Related user: `Owner.Manager.ManagerId` |
| Reject Behavior | Final Rejection |

**Step 3 – VP Approval:**

| Setting | Value |
|---|---|
| Step Name | `VP_Approval` |
| Step Criteria | `Order.TotalAmount > 100000` |
| Assigned Approver | User: VP of Sales (named user or queue) |
| Reject Behavior | Final Rejection |

### Parallel Approval Configuration

For orders requiring approval from multiple departments simultaneously:

| Setting | Value |
|---|---|
| Unanimous/First Response | Unanimous (all must approve) |
| Assigned Approvers | Queue: `Finance_Approvers` AND Queue: `Legal_Approvers` |

## Delegated Approver Configuration

Allow approvers to delegate authority during absence:

1. Navigate to **Setup → Delegated Approvers**.
2. For each user, assign a **Delegated Approver** in their user record.
3. Set the delegation date range.

```apex
public class DelegatedApproverService {

    @AuraEnabled
    public static void setDelegatedApprover(
        Id userId, Id delegateId, Date startDate, Date endDate
    ) {
        User u = [
            SELECT Id, DelegatedApproverId FROM User
            WHERE Id = :userId
            WITH SECURITY_ENFORCED
        ];
        u.DelegatedApproverId = delegateId;
        update Security.stripInaccessible(AccessType.UPDATABLE,
            new List<User>{ u }).getRecords();
    }
}
```

## Email Notifications

### Approval Email Templates

**Submission Notification:**

```html
Subject: Order {!Order.OrderNumber} Submitted for Approval

<p>An order requires your approval:</p>

<table>
  <tr><td><b>Order Number:</b></td><td>{!Order.OrderNumber}</td></tr>
  <tr><td><b>Account:</b></td><td>{!Order.Account}</td></tr>
  <tr><td><b>Total Amount:</b></td><td>{!Order.TotalAmount}</td></tr>
  <tr><td><b>Submitted By:</b></td><td>{!Order.OwnerFullName}</td></tr>
  <tr><td><b>Date:</b></td><td>{!Order.EffectiveDate}</td></tr>
</table>

<p>
  <a href="{!Instance_URL}/{!Order.Id}">View Order</a> |
  <a href="{!Instance_URL}/p/process/ProcessInstanceWorkitemWizardStageManager
     ?id={!ApprovalRequest.Id}">Approve/Reject</a>
</p>
```

**Approval Notification:**

```html
Subject: Order {!Order.OrderNumber} Approved

<p>Your order has been approved and is now being processed.</p>

<table>
  <tr><td><b>Order Number:</b></td><td>{!Order.OrderNumber}</td></tr>
  <tr><td><b>Total Amount:</b></td><td>{!Order.TotalAmount}</td></tr>
  <tr><td><b>Approved By:</b></td><td>{!Approver.Name}</td></tr>
</table>
```

**Rejection Notification:**

```html
Subject: Order {!Order.OrderNumber} Rejected

<p>Your order has been rejected.</p>

<table>
  <tr><td><b>Order Number:</b></td><td>{!Order.OrderNumber}</td></tr>
  <tr><td><b>Rejected By:</b></td><td>{!Approver.Name}</td></tr>
  <tr><td><b>Reason:</b></td><td>{!ApprovalRequest.Comments}</td></tr>
</table>

<p><a href="{!Instance_URL}/{!Order.Id}">View Order</a></p>
```

## Apex-Triggered Approval Submission

Submit orders for approval programmatically:

```apex
public class OrderApprovalService {

    @AuraEnabled
    public static String submitForApproval(Id orderId, String comments) {
        Approval.ProcessSubmitRequest req = new Approval.ProcessSubmitRequest();
        req.setObjectId(orderId);
        req.setSubmitterId(UserInfo.getUserId());
        req.setComments(comments);
        req.setProcessDefinitionNameOrId('B2B_Order_Approval');
        req.setSkipEntryCriteria(false);

        Approval.ProcessResult result = Approval.process(req);

        if (result.isSuccess()) {
            return 'Submitted for approval. Instance ID: '
                + result.getInstanceId();
        } else {
            throw new AuraHandledException(
                'Approval submission failed: '
                + String.join(getErrorMessages(result), ', ')
            );
        }
    }

    @AuraEnabled
    public static String approveOrReject(
        Id workItemId, String action, String comments
    ) {
        Approval.ProcessWorkitemRequest req =
            new Approval.ProcessWorkitemRequest();
        req.setWorkitemId(workItemId);
        req.setAction(action); // 'Approve' or 'Reject'
        req.setComments(comments);

        Approval.ProcessResult result = Approval.process(req);

        if (result.isSuccess()) {
            return action + 'd successfully';
        } else {
            throw new AuraHandledException(
                action + ' failed: '
                + String.join(getErrorMessages(result), ', ')
            );
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<ProcessInstanceWorkitem> getPendingApprovals() {
        return [
            SELECT Id, ProcessInstance.TargetObjectId,
                   ProcessInstance.TargetObject.Name,
                   ProcessInstance.Status,
                   ProcessInstance.CreatedDate,
                   ProcessInstance.CreatedBy.Name,
                   Actor.Name, ActorId
            FROM ProcessInstanceWorkitem
            WHERE ActorId = :UserInfo.getUserId()
            WITH SECURITY_ENFORCED
            ORDER BY CreatedDate DESC
        ];
    }

    private static List<String> getErrorMessages(Approval.ProcessResult result) {
        List<String> msgs = new List<String>();
        for (Database.Error err : result.getErrors()) {
            msgs.add(err.getMessage());
        }
        return msgs;
    }
}
```

## Custom Approval LWC for Buyer Portal

### Pending Approvals Component

```javascript
// pendingOrderApprovals.js
import { LightningElement, wire } from 'lwc';
import getPendingApprovals from
    '@salesforce/apex/OrderApprovalService.getPendingApprovals';
import approveOrReject from
    '@salesforce/apex/OrderApprovalService.approveOrReject';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';

export default class PendingOrderApprovals extends LightningElement {
    approvals = [];
    error;
    wiredResult;
    selectedWorkItemId;
    showModal = false;
    modalAction = '';
    comments = '';

    @wire(getPendingApprovals)
    wiredApprovals(result) {
        this.wiredResult = result;
        if (result.data) {
            this.approvals = result.data.map(item => ({
                ...item,
                orderName: item.ProcessInstance.TargetObject.Name,
                submittedBy: item.ProcessInstance.CreatedBy.Name,
                submittedDate: item.ProcessInstance.CreatedDate
            }));
            this.error = undefined;
        } else if (result.error) {
            this.error = result.error;
        }
    }

    get hasApprovals() {
        return this.approvals.length > 0;
    }

    handleApprove(event) {
        this.selectedWorkItemId = event.target.dataset.id;
        this.modalAction = 'Approve';
        this.showModal = true;
    }

    handleReject(event) {
        this.selectedWorkItemId = event.target.dataset.id;
        this.modalAction = 'Reject';
        this.showModal = true;
    }

    handleCommentsChange(event) {
        this.comments = event.target.value;
    }

    async handleConfirm() {
        try {
            const result = await approveOrReject({
                workItemId: this.selectedWorkItemId,
                action: this.modalAction,
                comments: this.comments
            });
            this.dispatchEvent(new ShowToastEvent({
                title: 'Success',
                message: result,
                variant: 'success'
            }));
            this.closeModal();
            await refreshApex(this.wiredResult);
        } catch (error) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Error',
                message: error.body.message,
                variant: 'error'
            }));
        }
    }

    closeModal() {
        this.showModal = false;
        this.comments = '';
        this.selectedWorkItemId = null;
    }
}
```

```html
<!-- pendingOrderApprovals.html -->
<template>
    <lightning-card title="Pending Order Approvals" icon-name="standard:approval">
        <template if:false={hasApprovals}>
            <div class="slds-p-around_medium slds-text-align_center">
                No pending approvals.
            </div>
        </template>
        <template if:true={hasApprovals}>
            <template for:each={approvals} for:item="item">
                <div key={item.Id}
                     class="slds-p-around_medium slds-border_bottom">
                    <div class="slds-grid slds-gutters">
                        <div class="slds-col slds-size_1-of-2">
                            <p class="slds-text-heading_small">
                                {item.orderName}
                            </p>
                            <p class="slds-text-body_small slds-text-color_weak">
                                Submitted by {item.submittedBy} on
                                <lightning-formatted-date-time
                                    value={item.submittedDate}>
                                </lightning-formatted-date-time>
                            </p>
                        </div>
                        <div class="slds-col slds-size_1-of-2 slds-text-align_right">
                            <lightning-button
                                label="Approve"
                                variant="success"
                                data-id={item.Id}
                                onclick={handleApprove}
                                class="slds-m-right_x-small">
                            </lightning-button>
                            <lightning-button
                                label="Reject"
                                variant="destructive"
                                data-id={item.Id}
                                onclick={handleReject}>
                            </lightning-button>
                        </div>
                    </div>
                </div>
            </template>
        </template>
    </lightning-card>

    <template if:true={showModal}>
        <section class="slds-modal slds-fade-in-open">
            <div class="slds-modal__container">
                <header class="slds-modal__header">
                    <h2 class="slds-text-heading_medium">
                        {modalAction} Order
                    </h2>
                </header>
                <div class="slds-modal__content slds-p-around_medium">
                    <lightning-textarea
                        label="Comments"
                        value={comments}
                        onchange={handleCommentsChange}>
                    </lightning-textarea>
                </div>
                <footer class="slds-modal__footer">
                    <lightning-button
                        label="Cancel"
                        onclick={closeModal}
                        class="slds-m-right_x-small">
                    </lightning-button>
                    <lightning-button
                        label={modalAction}
                        variant="brand"
                        onclick={handleConfirm}>
                    </lightning-button>
                </footer>
            </div>
        </section>
        <div class="slds-backdrop slds-backdrop_open"></div>
    </template>
</template>
```

## Approval History Tracking

Query the full approval history for display:

```apex
public with sharing class ApprovalHistoryController {

    @AuraEnabled(cacheable=true)
    public static List<ApprovalHistoryItem> getApprovalHistory(Id orderId) {
        List<ApprovalHistoryItem> history = new List<ApprovalHistoryItem>();

        List<ProcessInstance> instances = [
            SELECT Id, Status, CreatedDate, CompletedDate,
                   (SELECT Id, StepStatus, Comments, Actor.Name,
                           OriginalActor.Name, CreatedDate
                    FROM StepsAndWorkitems
                    ORDER BY CreatedDate ASC)
            FROM ProcessInstance
            WHERE TargetObjectId = :orderId
            WITH SECURITY_ENFORCED
            ORDER BY CreatedDate DESC
        ];

        for (ProcessInstance pi : instances) {
            for (ProcessInstanceHistory step : pi.StepsAndWorkitems) {
                history.add(new ApprovalHistoryItem(
                    step.Actor?.Name,
                    step.StepStatus,
                    step.Comments,
                    step.CreatedDate
                ));
            }
        }
        return history;
    }

    public class ApprovalHistoryItem {
        @AuraEnabled public String approverName;
        @AuraEnabled public String status;
        @AuraEnabled public String comments;
        @AuraEnabled public Datetime actionDate;

        public ApprovalHistoryItem(
            String approverName, String status,
            String comments, Datetime actionDate
        ) {
            this.approverName = approverName;
            this.status = status;
            this.comments = comments;
            this.actionDate = actionDate;
        }
    }
}
```

## Recall and Reassignment

### Recalling a Submitted Approval

```apex
public class ApprovalRecallService {

    @AuraEnabled
    public static void recallApproval(Id orderId) {
        ProcessInstanceWorkitem workItem = [
            SELECT Id FROM ProcessInstanceWorkitem
            WHERE ProcessInstance.TargetObjectId = :orderId
              AND ProcessInstance.Status = 'Pending'
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];

        Approval.ProcessWorkitemRequest req =
            new Approval.ProcessWorkitemRequest();
        req.setWorkitemId(workItem.Id);
        req.setAction('Removed');
        req.setComments('Recalled by submitter');

        Approval.process(req);
    }

    @AuraEnabled
    public static void reassignApproval(Id workItemId, Id newApproverId) {
        ProcessInstanceWorkitem workItem = new ProcessInstanceWorkitem(
            Id = workItemId,
            ActorId = newApproverId
        );
        update Security.stripInaccessible(AccessType.UPDATABLE,
            new List<ProcessInstanceWorkitem>{ workItem }).getRecords();
    }
}
```

## Escalation Rules for Stale Approvals

Use a scheduled Apex job to escalate approvals not actioned within SLA:

```apex
public class ApprovalEscalationSchedulable implements Schedulable {

    private static final Integer ESCALATION_HOURS = 48;

    public void execute(SchedulableContext sc) {
        Datetime threshold = Datetime.now().addHours(-ESCALATION_HOURS);

        List<ProcessInstanceWorkitem> staleItems = [
            SELECT Id, ActorId, Actor.ManagerId, ProcessInstance.TargetObjectId,
                   ProcessInstance.TargetObject.Name, CreatedDate
            FROM ProcessInstanceWorkitem
            WHERE ProcessInstance.Status = 'Pending'
              AND CreatedDate < :threshold
            WITH SECURITY_ENFORCED
        ];

        List<ProcessInstanceWorkitem> toReassign =
            new List<ProcessInstanceWorkitem>();
        List<Messaging.SingleEmailMessage> notifications =
            new List<Messaging.SingleEmailMessage>();

        for (ProcessInstanceWorkitem item : staleItems) {
            if (item.Actor.ManagerId != null) {
                item.ActorId = item.Actor.ManagerId;
                toReassign.add(item);

                Messaging.SingleEmailMessage mail =
                    new Messaging.SingleEmailMessage();
                mail.setTargetObjectId(item.Actor.ManagerId);
                mail.setSubject('Escalated: Order Approval Overdue');
                mail.setPlainTextBody(
                    'The approval for "'
                    + item.ProcessInstance.TargetObject.Name
                    + '" has been pending for over '
                    + ESCALATION_HOURS + ' hours and has been '
                    + 'escalated to you.'
                );
                mail.setSaveAsActivity(false);
                notifications.add(mail);
            }
        }

        if (!toReassign.isEmpty()) {
            update Security.stripInaccessible(AccessType.UPDATABLE,
                toReassign).getRecords();
        }
        if (!notifications.isEmpty()) {
            Messaging.sendEmail(notifications);
        }
    }
}
```

Schedule the job:

```apex
ApprovalEscalationSchedulable job = new ApprovalEscalationSchedulable();
String cronExp = '0 0 */4 * * ?'; // every 4 hours
System.schedule('Order Approval Escalation', cronExp, job);
```

## Integration with Slack/Teams for Approval Notifications

Use a Platform Event subscriber to post approval notifications to Slack
or Microsoft Teams via webhook:

```apex
public class ApprovalSlackNotifier {

    private static final String SLACK_WEBHOOK_NAMED_CRED = 'callout:Slack_Webhook';

    @InvocableMethod(label='Notify Slack on Approval Event')
    public static void notifySlack(List<ApprovalNotificationRequest> requests) {
        for (ApprovalNotificationRequest req : requests) {
            postToSlack(req);
        }
    }

    @future(callout=true)
    private static void postToSlack(String orderNumber, String status,
                                     Decimal amount, String submitter) {
        Map<String, Object> payload = new Map<String, Object>{
            'text' => ':clipboard: *Order Approval Update*',
            'blocks' => new List<Object>{
                new Map<String, Object>{
                    'type' => 'section',
                    'text' => new Map<String, Object>{
                        'type' => 'mrkdwn',
                        'text' => '*Order:* ' + orderNumber + '\n'
                                + '*Status:* ' + status + '\n'
                                + '*Amount:* $' + String.valueOf(amount) + '\n'
                                + '*Submitted by:* ' + submitter
                    }
                }
            }
        };

        HttpRequest httpReq = new HttpRequest();
        httpReq.setEndpoint(SLACK_WEBHOOK_NAMED_CRED);
        httpReq.setMethod('POST');
        httpReq.setHeader('Content-Type', 'application/json');
        httpReq.setBody(JSON.serialize(payload));

        Http http = new Http();
        HttpResponse res = http.send(httpReq);

        if (res.getStatusCode() != 200) {
            System.debug(LoggingLevel.ERROR,
                'Slack notification failed: ' + res.getBody());
        }
    }

    private static void postToSlack(ApprovalNotificationRequest req) {
        postToSlack(req.orderNumber, req.status, req.amount, req.submitter);
    }

    public class ApprovalNotificationRequest {
        @InvocableVariable(required=true) public String orderNumber;
        @InvocableVariable(required=true) public String status;
        @InvocableVariable public Decimal amount;
        @InvocableVariable public String submitter;
    }
}
```

Configure a **Named Credential** for the Slack/Teams webhook URL to keep
the endpoint secret out of code. Register the invocable method in a
Flow triggered by the approval process final actions.
