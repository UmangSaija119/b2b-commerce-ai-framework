# Transactional Emails & Custom Notifications

## Order Confirmation Email

### Apex Trigger Approach

Fire an order confirmation when an Order is activated:

```apex
trigger OrderTrigger on Order (after update) {
    OrderNotificationHandler.handleStatusChange(Trigger.new, Trigger.oldMap);
}
```

```apex
public class OrderNotificationHandler {

    public static void handleStatusChange(
        List<Order> newOrders,
        Map<Id, Order> oldMap
    ) {
        List<Id> activatedOrderIds = new List<Id>();

        for (Order o : newOrders) {
            Order old = oldMap.get(o.Id);
            if (o.Status == 'Activated' && old.Status != 'Activated') {
                activatedOrderIds.add(o.Id);
            }
        }

        if (!activatedOrderIds.isEmpty()) {
            sendOrderConfirmations(activatedOrderIds);
        }
    }

    @future(callout=false)
    private static void sendOrderConfirmations(List<Id> orderIds) {
        EmailTemplate template = [
            SELECT Id
            FROM EmailTemplate
            WHERE DeveloperName = 'B2B_Order_Confirmation'
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];

        OrgWideEmailAddress owa = [
            SELECT Id
            FROM OrgWideEmailAddress
            WHERE Address = 'orders@acme.com'
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];

        List<Order> orders = [
            SELECT Id, BillToContactId
            FROM Order
            WHERE Id IN :orderIds
            WITH SECURITY_ENFORCED
        ];

        List<Messaging.SingleEmailMessage> emails =
            new List<Messaging.SingleEmailMessage>();

        for (Order o : orders) {
            if (o.BillToContactId == null) continue;

            Messaging.SingleEmailMessage msg = new Messaging.SingleEmailMessage();
            msg.setTemplateId(template.Id);
            msg.setTargetObjectId(o.BillToContactId);
            msg.setWhatId(o.Id);
            msg.setOrgWideEmailAddressId(owa.Id);
            msg.setSaveAsActivity(true);
            emails.add(msg);
        }

        if (!emails.isEmpty()) {
            Messaging.sendEmail(emails);
        }
    }
}
```

### Flow-Based Order Confirmation

For declarative implementations, use a Record-Triggered Flow:

1. **Object**: Order
2. **Trigger**: After Update, when `Status` changes to `Activated`
3. **Action**: Send Email Alert using Lightning Email Template
4. **Recipients**: `BillToContact.Email`

## Shipping Notification

Send tracking information when a shipment record is created or updated:

```apex
public class ShippingNotificationService {

    public static void sendShippingNotification(List<Id> orderIds) {
        EmailTemplate template = [
            SELECT Id FROM EmailTemplate
            WHERE DeveloperName = 'B2B_Shipping_Dispatched'
            WITH SECURITY_ENFORCED LIMIT 1
        ];

        OrgWideEmailAddress owa = [
            SELECT Id FROM OrgWideEmailAddress
            WHERE Address = 'shipping@acme.com'
            WITH SECURITY_ENFORCED LIMIT 1
        ];

        List<Order> orders = [
            SELECT Id, BillToContactId, ShipToContactId,
                   TrackingNumber__c, ExpectedDeliveryDate__c
            FROM Order
            WHERE Id IN :orderIds
            WITH SECURITY_ENFORCED
        ];

        List<Messaging.SingleEmailMessage> emails =
            new List<Messaging.SingleEmailMessage>();

        for (Order o : orders) {
            Id recipientId = o.ShipToContactId != null
                ? o.ShipToContactId
                : o.BillToContactId;
            if (recipientId == null) continue;

            Messaging.SingleEmailMessage msg = new Messaging.SingleEmailMessage();
            msg.setTemplateId(template.Id);
            msg.setTargetObjectId(recipientId);
            msg.setWhatId(o.Id);
            msg.setOrgWideEmailAddressId(owa.Id);
            msg.setSaveAsActivity(true);
            emails.add(msg);
        }

        if (!emails.isEmpty()) {
            Messaging.sendEmail(emails);
        }
    }
}
```

## Invoice Email

Send an invoice PDF as an attachment:

```apex
public class InvoiceEmailService {

    public static void sendInvoiceEmail(Id orderId, Id contactId) {
        PageReference pdfPage = Page.InvoicePDF;
        pdfPage.getParameters().put('id', orderId);

        Blob pdfBody;
        if (!Test.isRunningTest()) {
            pdfBody = pdfPage.getContentAsPDF();
        } else {
            pdfBody = Blob.valueOf('Test PDF');
        }

        Messaging.EmailFileAttachment attachment =
            new Messaging.EmailFileAttachment();
        attachment.setFileName('Invoice.pdf');
        attachment.setBody(pdfBody);
        attachment.setContentType('application/pdf');

        Messaging.SingleEmailMessage msg = new Messaging.SingleEmailMessage();
        msg.setTargetObjectId(contactId);
        msg.setWhatId(orderId);
        msg.setSubject('Your Invoice is Ready');
        msg.setHtmlBody(buildInvoiceHtml(orderId));
        msg.setFileAttachments(new Messaging.EmailFileAttachment[]{ attachment });

        OrgWideEmailAddress owa = [
            SELECT Id FROM OrgWideEmailAddress
            WHERE Address = 'billing@acme.com'
            WITH SECURITY_ENFORCED LIMIT 1
        ];
        msg.setOrgWideEmailAddressId(owa.Id);

        Messaging.sendEmail(new Messaging.SingleEmailMessage[]{ msg });
    }

    private static String buildInvoiceHtml(Id orderId) {
        Order o = [
            SELECT OrderNumber, TotalAmount, EffectiveDate
            FROM Order
            WHERE Id = :orderId
            WITH SECURITY_ENFORCED
        ];
        return '<p>Your invoice for order ' +
               String.valueOf(o.OrderNumber) +
               ' totalling ' +
               String.valueOf(o.TotalAmount) +
               ' is attached.</p>';
    }
}
```

## Password Reset & Welcome Emails

### Welcome Email for New Buyer Contact

```apex
public class BuyerWelcomeService {

    public static void sendWelcomeEmail(List<Id> contactIds) {
        EmailTemplate template = [
            SELECT Id FROM EmailTemplate
            WHERE DeveloperName = 'B2B_Welcome_NewBuyer'
            WITH SECURITY_ENFORCED LIMIT 1
        ];

        List<Messaging.SingleEmailMessage> emails =
            new List<Messaging.SingleEmailMessage>();

        for (Id cId : contactIds) {
            Messaging.SingleEmailMessage msg = new Messaging.SingleEmailMessage();
            msg.setTemplateId(template.Id);
            msg.setTargetObjectId(cId);
            msg.setSaveAsActivity(true);
            emails.add(msg);
        }

        if (!emails.isEmpty()) {
            Messaging.sendEmail(emails);
        }
    }
}
```

### Password Reset

Password reset emails are handled by the Salesforce platform via **Login Flows** and **My Domain** settings. To customize:

1. Navigate to Setup → **Login & Registration**
2. Customize the **Forgot Password** page in Experience Builder
3. Override the default email template in Setup → **Email Templates** → `CommunityForgotPasswordEmailTemplate`

## Approval Request & Response Emails

### Approval Email Alert

Configure via Approval Process setup:

1. Create an **Email Alert** action in Setup → Email Alerts
2. Assign a Lightning or Visualforce email template
3. Add the Email Alert as an **Initial Submission Action** in the Approval Process

### Custom Approval Notification via Apex

```apex
public class ApprovalNotificationService {

    public static void notifyApprover(Id recordId, Id approverId, String recordName) {
        EmailTemplate template = [
            SELECT Id FROM EmailTemplate
            WHERE DeveloperName = 'B2B_Approval_Request'
            WITH SECURITY_ENFORCED LIMIT 1
        ];

        Messaging.SingleEmailMessage msg = new Messaging.SingleEmailMessage();
        msg.setTemplateId(template.Id);
        msg.setTargetObjectId(approverId);
        msg.setWhatId(recordId);
        msg.setSaveAsActivity(true);
        Messaging.sendEmail(new Messaging.SingleEmailMessage[]{ msg });

        sendBellNotification(
            approverId,
            'Approval Required',
            'Please review: ' + recordName,
            recordId
        );
    }

    public static void notifyApprovalResult(
        Id recordId, Id requesterId, Boolean approved, String comments
    ) {
        String templateName = approved
            ? 'B2B_Approval_Granted'
            : 'B2B_Approval_Rejected';

        EmailTemplate template = [
            SELECT Id FROM EmailTemplate
            WHERE DeveloperName = :templateName
            WITH SECURITY_ENFORCED LIMIT 1
        ];

        Messaging.SingleEmailMessage msg = new Messaging.SingleEmailMessage();
        msg.setTemplateId(template.Id);
        msg.setTargetObjectId(requesterId);
        msg.setWhatId(recordId);
        msg.setSaveAsActivity(true);
        Messaging.sendEmail(new Messaging.SingleEmailMessage[]{ msg });
    }

    private static void sendBellNotification(
        Id userId, String title, String body, Id targetId
    ) {
        CustomNotificationType cnt = [
            SELECT Id FROM CustomNotificationType
            WHERE DeveloperName = 'B2B_Approval_Alert'
            LIMIT 1
        ];

        Messaging.CustomNotification notification = new Messaging.CustomNotification();
        notification.setTitle(title);
        notification.setBody(body);
        notification.setNotificationTypeId(cnt.Id);
        notification.setTargetId(targetId);
        notification.send(new Set<String>{ userId });
    }
}
```

## Low Stock Alert Notifications

### Scheduled Apex for Inventory Alerts

```apex
global class LowStockAlertSchedulable implements Schedulable {

    global void execute(SchedulableContext ctx) {
        Database.executeBatch(new LowStockAlertBatch(), 200);
    }
}

global class LowStockAlertBatch implements Database.Batchable<SObject> {

    global Database.QueryLocator start(Database.BatchableContext ctx) {
        return Database.getQueryLocator([
            SELECT Id, Name, StockKeepingUnit,
                   QuantityOnHand__c, ReorderThreshold__c
            FROM Product2
            WHERE QuantityOnHand__c <= ReorderThreshold__c
              AND IsActive = true
        ]);
    }

    global void execute(Database.BatchableContext ctx, List<Product2> products) {
        List<Messaging.SingleEmailMessage> alerts =
            new List<Messaging.SingleEmailMessage>();

        for (Product2 p : products) {
            Messaging.SingleEmailMessage msg = new Messaging.SingleEmailMessage();
            msg.setToAddresses(new String[]{ 'inventory-team@acme.com' });
            msg.setSubject('Low Stock Alert: ' + p.Name);
            msg.setPlainTextBody(
                'Product ' + p.StockKeepingUnit +
                ' has ' + String.valueOf(p.QuantityOnHand__c) +
                ' units remaining (threshold: ' +
                String.valueOf(p.ReorderThreshold__c) + ').'
            );
            alerts.add(msg);
        }

        if (!alerts.isEmpty()) {
            Messaging.sendEmail(alerts);
        }
    }

    global void finish(Database.BatchableContext ctx) {}
}
```

Schedule it:

```apex
String cronExp = '0 0 7 * * ?'; // daily at 7 AM
System.schedule('Low Stock Alerts', cronExp, new LowStockAlertSchedulable());
```

## Custom Notification Types (Bell / Push)

### Create a CustomNotificationType

In Setup → **Custom Notifications** → New:

| Field | Value |
|---|---|
| Custom Notification Name | B2B Order Update |
| API Name | `B2B_Order_Update` |
| Supported Channels | Desktop, Mobile |
| Send via | Apex |

Or deploy via metadata:

```xml
<!-- customNotificationTypes/B2B_Order_Update.customNotificationType-meta.xml -->
<?xml version="1.0" encoding="UTF-8"?>
<CustomNotificationType xmlns="http://soap.sforce.com/2006/04/metadata">
    <customNotifTypeName>B2B Order Update</customNotifTypeName>
    <desktop>true</desktop>
    <masterLabel>B2B Order Update</masterLabel>
    <mobile>true</mobile>
</CustomNotificationType>
```

### Send Bell Notification from Apex

```apex
public class BellNotificationService {

    public static void sendNotification(
        String typeDeveloperName,
        String title,
        String body,
        Id targetId,
        Set<String> recipientIds
    ) {
        CustomNotificationType cnt = [
            SELECT Id FROM CustomNotificationType
            WHERE DeveloperName = :typeDeveloperName
            LIMIT 1
        ];

        Messaging.CustomNotification notification = new Messaging.CustomNotification();
        notification.setTitle(title);
        notification.setBody(body);
        notification.setNotificationTypeId(cnt.Id);
        notification.setTargetId(targetId);

        try {
            notification.send(recipientIds);
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR,
                'Bell notification failed: ' + e.getMessage());
        }
    }
}
```

## OrgWideEmailAddress Setup

### Create via Setup

1. Navigate to Setup → **Organization-Wide Email Addresses**
2. Click **Add** and enter Display Name + Email Address
3. Salesforce sends a verification email — click the link to verify
4. Set **Allow All Profiles** or restrict to specific profiles

### Query and Use in Apex

```apex
OrgWideEmailAddress owa = [
    SELECT Id, Address, DisplayName
    FROM OrgWideEmailAddress
    WHERE Address = :senderAddress
    WITH SECURITY_ENFORCED
    LIMIT 1
];

Messaging.SingleEmailMessage msg = new Messaging.SingleEmailMessage();
msg.setOrgWideEmailAddressId(owa.Id);
```

## Email Relay Configuration

For routing through a corporate SMTP gateway:

1. Setup → **Email Relay** → **Email Domain Filters**
2. Add your domain (e.g., `acme.com`)
3. Configure the relay host, port, and TLS settings
4. Test delivery via Setup → **Test Deliverability**

### SPF / DKIM Configuration

- Add Salesforce IPs to your domain's SPF record
- Configure **DKIM Key** in Setup → Email → DKIM Keys
- Verify with `nslookup -type=txt yourdomain.com`

## Email Deliverability Settings

Navigate to Setup → **Deliverability**:

| Setting | Recommended Value |
|---|---|
| Access Level | **All email** (required for transactional sends) |
| Bounce Management | Activated |
| Compliance BCC | Optional — add compliance@acme.com if audit required |
| Return bounce to sender | Enabled |

> In sandboxes, deliverability defaults to "System email only". Change to "All email" for testing.

## Error Handling Patterns

### Catch and Log Send Failures

```apex
public class EmailSendUtility {

    public static void sendWithErrorHandling(
        List<Messaging.SingleEmailMessage> emails
    ) {
        if (emails.isEmpty()) return;

        List<Messaging.SendEmailResult> results = Messaging.sendEmail(emails, false);

        for (Integer i = 0; i < results.size(); i++) {
            if (!results[i].isSuccess()) {
                for (Messaging.SendEmailError err : results[i].getErrors()) {
                    System.debug(LoggingLevel.ERROR,
                        'Email send failed for index ' + i +
                        ': ' + err.getMessage() +
                        ' | Fields: ' + err.getFields() +
                        ' | StatusCode: ' + err.getStatusCode()
                    );
                }
            }
        }
    }
}
```

### Retry Pattern with Platform Events

For critical notifications that must not be lost:

```apex
public class NotificationRetryService {

    public static void queueRetry(
        String templateName, Id contactId, Id whatId, Integer retryCount
    ) {
        NotificationRetry__e event = new NotificationRetry__e(
            TemplateName__c = templateName,
            ContactId__c    = contactId,
            WhatId__c       = String.valueOf(whatId),
            RetryCount__c   = retryCount
        );
        EventBus.publish(event);
    }
}
```

## Performance Considerations

| Concern | Mitigation |
|---|---|
| SOQL for templates in loops | Query templates once and cache in a static map |
| `sendEmail()` invocation limit (10 per txn) | Batch emails into a single `sendEmail()` call with a list |
| Daily email limits | Monitor via Setup → Email Logs; offload bulk sends to Marketing Cloud |
| Large attachments | Generate PDFs asynchronously; keep under 25 MB per email |
| Sandbox deliverability | Always set to "All email" in sandbox for testing |
