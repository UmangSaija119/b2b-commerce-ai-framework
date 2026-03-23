# Approval Processes Reference

## Order Approval Process Configuration

### Step-by-Step Setup in Salesforce Setup

```
Setup → Approval Processes → Manage Approval Processes For: Order

1. Create New Approval Process (use Standard Setup Wizard)

   Process Name: B2B Order Approval
   API Name: B2B_Order_Approval
   Entry Criteria:
     - Order.TotalAmount > 10000
     - Order.Status = 'Draft'
     - Order.Account.RequiresApproval__c = true

2. Specify Approver
   Step 1: Manager Approval
     - Approver: Related User → Order Owner's Manager
     - Reject Behavior: Final Rejection

   Step 2: Finance Approval (if TotalAmount > 50000)
     - Approver: Queue → Finance Approval Queue
     - Filter: TotalAmount > 50000

3. Initial Submission Actions
   - Field Update: Order.Status = 'Pending Approval'
   - Email Alert: Send "Order Submitted for Approval" template
   - Outbound Message (optional): Notify ERP of pending order

4. Final Approval Actions
   - Field Update: Order.Status = 'Activated'
   - Email Alert: Send "Order Approved" template to submitter
   - Field Update: Order.ApprovedDate__c = NOW()

5. Final Rejection Actions
   - Field Update: Order.Status = 'Rejected'
   - Email Alert: Send "Order Rejected" template to submitter
   - Field Update: Order.RejectionReason__c = {!ApprovalComments}

6. Recall Actions
   - Field Update: Order.Status = 'Draft'
   - Email Alert: Send "Order Recalled" template
```

### Approval Process Fields

| Field | Type | Purpose |
|---|---|---|
| `Order.ApprovalStatus__c` | Picklist | Tracks current approval state |
| `Order.ApprovedDate__c` | DateTime | Timestamp of final approval |
| `Order.ApprovedBy__c` | Lookup(User) | User who gave final approval |
| `Order.RejectionReason__c` | Text Area | Comments from rejecting approver |
| `Order.RequiresApproval__c` | Formula | Determines if approval is needed |

## Quote Approval Process for CPQ Integration

### Quote-to-Order Approval Flow

```
Quote (CPQ) → Approval Process → Approved Quote → Order Generation

Entry Criteria:
  - Quote.Discount__c > 15%    OR
  - Quote.TotalAmount > 25000  OR
  - Quote.HasNonStandardTerms__c = true

Step 1: Sales Manager
  - Approver: Quote Owner's Manager
  - Criteria: All quotes meeting entry criteria

Step 2: VP Sales (escalation)
  - Approver: Role → VP Sales
  - Criteria: Discount__c > 30% OR TotalAmount > 100000

Step 3: Legal (conditional)
  - Approver: Queue → Legal Review Queue
  - Criteria: HasNonStandardTerms__c = true
```

### CPQ Approval Invocable Action

```apex
public class QuoteApprovalFlowAction {

    @InvocableMethod(
        label='Submit Quote for Approval'
        description='Submits a CPQ quote into the approval process'
        category='B2B Commerce'
    )
    public static List<ApprovalResult> submitForApproval(
        List<ApprovalInput> inputs
    ) {
        List<ApprovalResult> results = new List<ApprovalResult>();

        for (ApprovalInput input : inputs) {
            ApprovalResult result = new ApprovalResult();

            Approval.ProcessSubmitRequest req =
                new Approval.ProcessSubmitRequest();
            req.setObjectId(input.quoteId);
            req.setSubmitterId(input.submitterId);
            req.setComments(input.comments);
            req.setProcessDefinitionNameOrId('B2B_Quote_Approval');
            req.setSkipEntryCriteria(false);

            Approval.ProcessResult processResult =
                Approval.process(req);

            result.isSuccess = processResult.isSuccess();
            result.instanceId = processResult.getInstanceId();
            result.errors = processResult.isSuccess()
                ? '' : String.valueOf(processResult.getErrors());

            results.add(result);
        }
        return results;
    }

    public class ApprovalInput {
        @InvocableVariable(required=true label='Quote ID')
        public Id quoteId;
        @InvocableVariable(required=true label='Submitter ID')
        public Id submitterId;
        @InvocableVariable(label='Comments')
        public String comments;
    }

    public class ApprovalResult {
        @InvocableVariable(label='Success')
        public Boolean isSuccess;
        @InvocableVariable(label='Instance ID')
        public Id instanceId;
        @InvocableVariable(label='Errors')
        public String errors;
    }
}
```

## Budget Approval Flow

### Budget Check Before Order Submission

```
Flow: Budget Approval
 Type: Autolaunched (called before checkout completes)

 Steps:
   1. Get Records: Account where Id = {!accountId}
      → Retrieve AnnualBudget__c, BudgetUsed__c
   2. Formula: remainingBudget = AnnualBudget__c - BudgetUsed__c
   3. Decision:
      ├── orderTotal <= remainingBudget
      │    → Auto-approve, update BudgetUsed__c
      ├── orderTotal <= remainingBudget × 1.1 (within 10% overage)
      │    → Submit for manager approval
      └── orderTotal > remainingBudget × 1.1
           → Reject with budget exceeded message
```

### Budget Approval Apex Action

```apex
public class BudgetApprovalFlowAction {

    @InvocableMethod(
        label='Check Budget and Route Approval'
        description='Validates order against buyer budget and routes accordingly'
        category='B2B Commerce'
    )
    public static List<BudgetResult> checkBudget(
        List<BudgetInput> inputs
    ) {
        List<BudgetResult> results = new List<BudgetResult>();

        for (BudgetInput input : inputs) {
            BudgetResult result = new BudgetResult();

            Account acct = [
                SELECT Id, AnnualBudget__c, BudgetUsed__c
                FROM Account
                WHERE Id = :input.accountId
                WITH SECURITY_ENFORCED
            ];

            Decimal remaining = (acct.AnnualBudget__c != null
                ? acct.AnnualBudget__c : 0)
                - (acct.BudgetUsed__c != null ? acct.BudgetUsed__c : 0);

            if (input.orderTotal <= remaining) {
                result.action = 'AUTO_APPROVE';
                result.message = 'Within budget. Auto-approved.';
            } else if (input.orderTotal <= remaining * 1.10) {
                result.action = 'SUBMIT_APPROVAL';
                result.message = 'Exceeds remaining budget by less than 10%. '
                    + 'Requires manager approval.';
            } else {
                result.action = 'REJECT';
                result.message = 'Order exceeds available budget. '
                    + 'Remaining: ' + remaining;
            }

            results.add(result);
        }
        return results;
    }

    public class BudgetInput {
        @InvocableVariable(required=true label='Account ID')
        public Id accountId;
        @InvocableVariable(required=true label='Order Total')
        public Decimal orderTotal;
    }

    public class BudgetResult {
        @InvocableVariable(label='Action')
        public String action;
        @InvocableVariable(label='Message')
        public String message;
    }
}
```

## Custom Approval Component (LWC + Flow Hybrid)

### LWC Component for Buyer Portal Approval

```javascript
// approvalActions.js
import { LightningElement, api, wire } from 'lwc';
import getPendingApprovals from
    '@salesforce/apex/ApprovalPortalController.getPendingApprovals';
import processApproval from
    '@salesforce/apex/ApprovalPortalController.processApproval';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

export default class ApprovalActions extends LightningElement {
    @api recordId;
    pendingApprovals = [];
    isLoading = true;
    comments = '';

    @wire(getPendingApprovals)
    wiredApprovals({ data, error }) {
        this.isLoading = false;
        if (data) {
            this.pendingApprovals = data;
        } else if (error) {
            this.showToast('Error', 'Failed to load approvals', 'error');
        }
    }

    handleApprove(event) {
        const workItemId = event.target.dataset.id;
        this.handleAction(workItemId, 'Approve');
    }

    handleReject(event) {
        const workItemId = event.target.dataset.id;
        this.handleAction(workItemId, 'Reject');
    }

    handleAction(workItemId, action) {
        this.isLoading = true;
        processApproval({
            workItemId: workItemId,
            action: action,
            comments: this.comments
        })
        .then(() => {
            this.showToast('Success', `Order ${action}d`, 'success');
            return getPendingApprovals();
        })
        .then(data => {
            this.pendingApprovals = data;
        })
        .finally(() => {
            this.isLoading = false;
            this.comments = '';
        });
    }

    handleCommentsChange(event) {
        this.comments = event.target.value;
    }

    showToast(title, message, variant) {
        this.dispatchEvent(
            new ShowToastEvent({ title, message, variant })
        );
    }
}
```

### Approval Portal Apex Controller

```apex
public with sharing class ApprovalPortalController {

    @AuraEnabled(cacheable=true)
    public static List<ApprovalWorkItem> getPendingApprovals() {
        Id currentUserId = UserInfo.getUserId();

        List<ProcessInstanceWorkitem> workItems = [
            SELECT Id, ProcessInstanceId, ActorId,
                   ProcessInstance.TargetObjectId,
                   ProcessInstance.TargetObject.Name,
                   ProcessInstance.Status,
                   ProcessInstance.CreatedDate,
                   ProcessInstance.SubmittedById,
                   ProcessInstance.SubmittedBy.Name
            FROM ProcessInstanceWorkitem
            WHERE ActorId = :currentUserId
            WITH SECURITY_ENFORCED
            ORDER BY ProcessInstance.CreatedDate DESC
        ];

        List<ApprovalWorkItem> items = new List<ApprovalWorkItem>();
        for (ProcessInstanceWorkitem wi : workItems) {
            ApprovalWorkItem item = new ApprovalWorkItem();
            item.workItemId = wi.Id;
            item.targetObjectId = wi.ProcessInstance.TargetObjectId;
            item.targetObjectName = wi.ProcessInstance.TargetObject.Name;
            item.submittedBy = wi.ProcessInstance.SubmittedBy.Name;
            item.submittedDate = wi.ProcessInstance.CreatedDate;
            items.add(item);
        }
        return items;
    }

    @AuraEnabled
    public static void processApproval(
        Id workItemId, String action, String comments
    ) {
        Approval.ProcessWorkitemRequest req =
            new Approval.ProcessWorkitemRequest();
        req.setWorkitemId(workItemId);
        req.setAction(action);
        req.setComments(comments);

        Approval.ProcessResult result = Approval.process(req);
        if (!result.isSuccess()) {
            throw new AuraHandledException(
                'Approval processing failed: ' +
                String.valueOf(result.getErrors())
            );
        }
    }

    public class ApprovalWorkItem {
        @AuraEnabled public Id workItemId;
        @AuraEnabled public Id targetObjectId;
        @AuraEnabled public String targetObjectName;
        @AuraEnabled public String submittedBy;
        @AuraEnabled public DateTime submittedDate;
    }
}
```

## Approval Email Templates

### Submission Template

```html
Subject: Order {!Order.OrderNumber} Submitted for Approval

<p>Hello {!ApprovalRequest.Process_Approver},</p>

<p>A new order requires your approval:</p>

<table>
  <tr><td><strong>Order Number:</strong></td>
      <td>{!Order.OrderNumber}</td></tr>
  <tr><td><strong>Account:</strong></td>
      <td>{!Order.Account.Name}</td></tr>
  <tr><td><strong>Total Amount:</strong></td>
      <td>{!Order.TotalAmount}</td></tr>
  <tr><td><strong>Submitted By:</strong></td>
      <td>{!Order.CreatedBy.FirstName} {!Order.CreatedBy.LastName}</td></tr>
  <tr><td><strong>Date:</strong></td>
      <td>{!Order.EffectiveDate}</td></tr>
</table>

<p>
  <a href="{!Instance_URL}/{!Order.Id}">Review Order</a>
</p>

<p>Please approve or reject this order at your earliest convenience.</p>
```

### Approved Template

```html
Subject: Order {!Order.OrderNumber} Has Been Approved

<p>Hello {!Order.CreatedBy.FirstName},</p>

<p>Your order has been approved and is now being processed:</p>

<table>
  <tr><td><strong>Order Number:</strong></td>
      <td>{!Order.OrderNumber}</td></tr>
  <tr><td><strong>Total Amount:</strong></td>
      <td>{!Order.TotalAmount}</td></tr>
  <tr><td><strong>Approved By:</strong></td>
      <td>{!ApprovalRequest.Process_Approver}</td></tr>
</table>

<p>
  <a href="{!Instance_URL}/{!Order.Id}">View Order</a>
</p>
```

### Rejected Template

```html
Subject: Order {!Order.OrderNumber} Has Been Rejected

<p>Hello {!Order.CreatedBy.FirstName},</p>

<p>Your order has been rejected:</p>

<table>
  <tr><td><strong>Order Number:</strong></td>
      <td>{!Order.OrderNumber}</td></tr>
  <tr><td><strong>Rejection Reason:</strong></td>
      <td>{!ApprovalRequest.Comments}</td></tr>
</table>

<p>Please review the feedback and resubmit if needed.</p>
<p>
  <a href="{!Instance_URL}/{!Order.Id}">View Order</a>
</p>
```

## Escalation Rules for Overdue Approvals

### Time-Based Escalation Configuration

```
Escalation Rule: Overdue Order Approvals
 Object: ProcessInstanceWorkitem

 Criteria: CreatedDate < NOW() - 48 hours
           AND ProcessInstance.Status = 'Pending'

 Actions:
   1. Reassign to: Approver's Manager (or escalation queue)
   2. Email Alert: "Approval overdue — escalated" to original approver
   3. Email Alert: "Approval requires attention" to new approver
```

### Scheduled Flow for Escalation

```
Flow: Approval Escalation Check
 Type: Schedule-Triggered Flow
 Schedule: Daily at 9:00 AM
 Object: ProcessInstanceWorkitem
 Filter: CreatedDate < LAST_N_DAYS:2 AND ElapsedTimeInHours > 48

 Actions:
   1. Get Records: User where Id = {!$Record.ActorId}
   2. Get Records: User where Id = {!approverUser.ManagerId}
   3. Send Email: Escalation notification to manager
   4. (Optional) Call Apex Action: Reassign work item to manager
```

## Parallel vs Sequential Approval Steps

### Sequential (Default)

```
Step 1: Line Manager → Approve/Reject
  ↓ (only if approved)
Step 2: Finance → Approve/Reject
  ↓ (only if approved)
Step 3: VP → Approve/Reject (conditional: amount > 100k)
```

Each step must complete before the next begins. A rejection at any step terminates the process.

### Parallel Approval (Unanimous or First Response)

Salesforce approval processes support parallel approvals within a single step:

```
Step 1 (parallel):
  ├── Approver A: Regional Manager
  ├── Approver B: Product Specialist
  └── Approver C: Compliance Officer

  Approval behavior:
    - Unanimous: ALL must approve to proceed
    - First Response: First approve/reject determines outcome
```

Configure in the approval step:
- **Number of approvers**: Multiple
- **Unanimity**: "Unanimous" or "First Response"
- **Assigned approvers**: Specific users, queue, or related user field

## Recall and Reassignment Configuration

### Recall Settings

```
Approval Process Settings:
  Allow submitters to recall:  ✓ Enabled
  Recall Actions:
    - Field Update: Order.Status = 'Draft'
    - Email Alert: Notify assigned approver of recall
```

### Reassignment via Apex

```apex
public class ApprovalReassignmentService {

    public static void reassignApproval(
        Id workItemId, Id newApproverId
    ) {
        ProcessInstanceWorkitem workItem = [
            SELECT Id, ActorId
            FROM ProcessInstanceWorkitem
            WHERE Id = :workItemId
            WITH SECURITY_ENFORCED
        ];

        workItem.ActorId = newApproverId;

        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.UPDATABLE, new List<ProcessInstanceWorkitem>{ workItem }
        );
        update decision.getRecords();
    }
}
```

## Dynamic Approver Assignment via Apex

### Custom Approver Resolver

```apex
public class DynamicApproverResolver {

    public static Id getApprover(Order order) {
        if (order.TotalAmount > 100000) {
            return getVPSales();
        }

        if (order.Account.Region__c == 'EMEA') {
            return getRegionalManager('EMEA');
        }

        return getDirectManager(order.OwnerId);
    }

    private static Id getDirectManager(Id userId) {
        return [
            SELECT ManagerId FROM User
            WHERE Id = :userId
            WITH SECURITY_ENFORCED
        ].ManagerId;
    }

    private static Id getRegionalManager(String region) {
        List<User> managers = [
            SELECT Id FROM User
            WHERE UserRole.Name = :region + ' Sales Manager'
              AND IsActive = true
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];
        return managers.isEmpty() ? null : managers[0].Id;
    }

    private static Id getVPSales() {
        List<User> vps = [
            SELECT Id FROM User
            WHERE UserRole.Name = 'VP Sales'
              AND IsActive = true
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];
        return vps.isEmpty() ? null : vps[0].Id;
    }
}
```

### Using Dynamic Approver in Approval Process

Set the approver field in your approval step to a formula or Apex-populated field:

```
Option A: Custom field on Order
  Order.DynamicApprover__c (Lookup to User)
  → Populated by before-save record-triggered flow or Apex trigger
  → Approval step uses "Related User" = Order.DynamicApprover__c

Option B: Apex Process.Plugin (legacy)
  → Implement Process.Plugin interface
  → Reference in approval step's custom approver lookup
```

## Approval Process with Multiple Entry Criteria

### Entry Criteria Patterns

```
Pattern 1: Amount-based routing
  Entry Criteria: TotalAmount > 5000
  Step 1: Manager (if TotalAmount <= 25000)
  Step 2: Director (if TotalAmount > 25000 AND <= 100000)
  Step 3: VP (if TotalAmount > 100000)

Pattern 2: Product-category based
  Entry Criteria: HasRestrictedProducts__c = true
  Step 1: Product Compliance team
  Step 2: Legal review (if international shipping)

Pattern 3: Buyer-type based
  Entry Criteria: Account.Type = 'New Customer'
     OR Account.CreditStatus__c = 'On Hold'
  Step 1: Credit review
  Step 2: Sales manager sign-off
```

### Multiple Approval Processes on the Same Object

You can define multiple approval processes for Order. The first one whose entry criteria match will be used:

| Process | Entry Criteria | Priority |
|---|---|---|
| High-Value Order | TotalAmount > 100000 | 1 |
| International Order | ShippingCountry != 'US' | 2 |
| New Customer Order | Account.Type = 'New Customer' | 3 |
| Standard Order | TotalAmount > 5000 | 4 |

Processes evaluate in order of their **Order** field (set in Setup). The first matching process is applied.

## Approval History and Audit Trail

### Query Approval History

```apex
public class ApprovalHistoryService {

    public static List<ApprovalStep> getApprovalHistory(Id recordId) {
        List<ApprovalStep> history = new List<ApprovalStep>();

        List<ProcessInstance> instances = [
            SELECT Id, Status, CreatedDate, CompletedDate,
                (SELECT Id, StepStatus, Comments, ActorId, Actor.Name,
                        CreatedDate, OriginalActorId, OriginalActor.Name
                 FROM StepsAndWorkitems
                 ORDER BY CreatedDate ASC)
            FROM ProcessInstance
            WHERE TargetObjectId = :recordId
            WITH SECURITY_ENFORCED
            ORDER BY CreatedDate DESC
        ];

        for (ProcessInstance pi : instances) {
            for (ProcessInstanceHistory step : pi.StepsAndWorkitems) {
                ApprovalStep as2 = new ApprovalStep();
                as2.stepStatus = step.StepStatus;
                as2.comments = step.Comments;
                as2.approverName = step.Actor.Name;
                as2.originalApprover = step.OriginalActor.Name;
                as2.actionDate = step.CreatedDate;
                history.add(as2);
            }
        }
        return history;
    }

    public class ApprovalStep {
        @AuraEnabled public String stepStatus;
        @AuraEnabled public String comments;
        @AuraEnabled public String approverName;
        @AuraEnabled public String originalApprover;
        @AuraEnabled public DateTime actionDate;
    }
}
```

### Display Approval History in LWC

```javascript
// approvalHistory.js
import { LightningElement, api, wire } from 'lwc';
import getApprovalHistory from
    '@salesforce/apex/ApprovalHistoryService.getApprovalHistory';

export default class ApprovalHistory extends LightningElement {
    @api recordId;
    historyData = [];

    columns = [
        { label: 'Status', fieldName: 'stepStatus' },
        { label: 'Approver', fieldName: 'approverName' },
        { label: 'Date', fieldName: 'actionDate', type: 'date' },
        { label: 'Comments', fieldName: 'comments' }
    ];

    @wire(getApprovalHistory, { recordId: '$recordId' })
    wiredHistory({ data, error }) {
        if (data) {
            this.historyData = data;
        }
    }
}
```

## Integration with External Approval Systems

### External Approval via Platform Events

```
Salesforce Approval Process → Platform Event → Middleware → External System

Flow:
  1. Approval submitted in Salesforce
  2. Initial Submission Action: Publish platform event OrderApproval__e
  3. Middleware (MuleSoft / custom) subscribes to the event
  4. External system processes approval (e.g., SAP budget check)
  5. External system calls Salesforce REST API to approve/reject

Platform Event:
  OrderApproval__e
    - OrderId__c (Text)
    - Action__c (Text: 'Submit', 'Approve', 'Reject')
    - ApproverEmail__c (Text)
    - Comments__c (Long Text)
```

### Approve/Reject via REST API from External System

```
POST /services/data/v62.0/process/approvals

{
  "requests": [{
    "actionType": "Approve",
    "contextId": "<ProcessInstanceWorkitemId>",
    "comments": "Approved by SAP budget system",
    "contextActorId": "<UserId>"
  }]
}
```

### Apex Callback for External Approval

```apex
@RestResource(urlMapping='/approvals/external/*')
global class ExternalApprovalCallback {

    @HttpPost
    global static ApprovalResponse processExternalApproval() {
        RestRequest req = RestContext.request;
        Map<String, Object> body = (Map<String, Object>)
            JSON.deserializeUntyped(req.requestBody.toString());

        String orderId = (String) body.get('orderId');
        String action = (String) body.get('action');
        String comments = (String) body.get('comments');

        List<ProcessInstanceWorkitem> workItems = [
            SELECT Id
            FROM ProcessInstanceWorkitem
            WHERE ProcessInstance.TargetObjectId = :orderId
              AND ProcessInstance.Status = 'Pending'
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];

        if (workItems.isEmpty()) {
            ApprovalResponse resp = new ApprovalResponse();
            resp.success = false;
            resp.message = 'No pending approval found for this order.';
            return resp;
        }

        Approval.ProcessWorkitemRequest pwr =
            new Approval.ProcessWorkitemRequest();
        pwr.setWorkitemId(workItems[0].Id);
        pwr.setAction(action);
        pwr.setComments(comments);

        Approval.ProcessResult result = Approval.process(pwr);

        ApprovalResponse resp = new ApprovalResponse();
        resp.success = result.isSuccess();
        resp.message = result.isSuccess()
            ? 'Approval processed successfully.'
            : String.valueOf(result.getErrors());
        return resp;
    }

    global class ApprovalResponse {
        public Boolean success;
        public String message;
    }
}
```
