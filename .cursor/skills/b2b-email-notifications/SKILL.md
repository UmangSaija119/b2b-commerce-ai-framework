---
name: b2b-email-notifications
description: Configure email notifications and templates for Salesforce B2B Commerce including order confirmations, shipping notifications, approval emails, and custom notification types. Use when setting up transactional emails, creating email templates, or configuring notification triggers.
---

# B2B Commerce Email Notifications Skill

## Notification Architecture Overview

Salesforce B2B Commerce notification delivery relies on several platform capabilities working together:

```
Trigger Event (Order placed, Shipped, Approved, etc.)
 │
 ├── Apex Trigger / Flow / Platform Event
 │    └── Notification Dispatcher
 │         ├── Messaging.SingleEmailMessage   → Transactional email
 │         ├── Messaging.MassEmailMessage      → Bulk notifications
 │         ├── CustomNotificationType          → Bell / push notification
 │         └── Platform Event (OrderEvent__e)  → External subscriber
 │
 ├── Email Template (Lightning or Visualforce)
 │    ├── Merge fields from WhatId / TargetObjectId
 │    ├── Branding via EnhancedLetterhead
 │    └── Multi-language via Translation Workbench
 │
 └── Delivery Configuration
      ├── OrgWideEmailAddress (branded From address)
      ├── Email Relay (SMTP gateway)
      └── Deliverability Settings (access level)
```

### Core Platform Objects

| Object / API | Purpose |
|---|---|
| `Messaging.SingleEmailMessage` | Send one email to one or more recipients with template or inline body |
| `Messaging.MassEmailMessage` | Send bulk emails to up to 5 000 recipients using a template |
| `EmailTemplate` | Reusable email body with merge fields; Lightning or Visualforce format |
| `OrgWideEmailAddress` | Verified sender address (e.g., orders@acme.com) |
| `CustomNotificationType` | In-app bell notification type for desktop and mobile |
| `Messaging.CustomNotification` | Apex API to send custom bell/push notifications |

### Notification Types in B2B Commerce

| Event | Typical Channel | Trigger Mechanism |
|---|---|---|
| Order confirmation | Email | Apex trigger on `Order` (Status = 'Activated') |
| Shipping / tracking update | Email | Flow or Apex on `Shipment` or `OrderDeliveryGroup` update |
| Invoice ready | Email | Apex trigger on custom `Invoice__c` or `Order` field update |
| Approval request | Email + Bell | Apex Approval Process or custom approval flow |
| Approval granted / rejected | Email + Bell | Approval Process final action |
| Password reset | Email | Platform standard (Login Flow) |
| Welcome / onboarding | Email | Flow on `Contact` / `User` creation |
| Low stock alert | Email + Bell | Scheduled Apex or Platform Event |
| Quote ready for review | Email + Bell | Apex trigger on `Quote` status change |
| Reorder reminder | Email | Scheduled Flow based on last order date |

## Email Template Strategy

### Template Selection Guide

| Scenario | Recommended Template Type | Why |
|---|---|---|
| Simple transactional emails | Lightning Email Template | Drag-and-drop builder, merge fields, letterhead support |
| Complex layouts with tables | Visualforce Email Template | Full HTML control, iteration over child records |
| Multi-language stores | Lightning + Translation Workbench | Per-locale template variants |
| High-volume bulk sends | Lightning Email Template | Better performance with `MassEmailMessage` |

### Template Organization

Adopt a naming convention that scales:

```
B2B_{Category}_{EventName}_{Locale}

Examples:
  B2B_Order_Confirmation_en_US
  B2B_Order_Confirmation_de_DE
  B2B_Shipping_Dispatched_en_US
  B2B_Approval_Request_en_US
  B2B_Welcome_NewBuyer_en_US
  B2B_Account_PasswordReset_en_US
```

### Merge Field Mapping for B2B Objects

| Template WhatId | Available Merge Fields |
|---|---|
| `Order` | `{!Order.OrderNumber}`, `{!Order.TotalAmount}`, `{!Order.Status}`, `{!Order.EffectiveDate}` |
| `Account` | `{!Account.Name}`, `{!Account.BillingCity}`, `{!Account.ShippingAddress}` |
| `Contact` (TargetObjectId) | `{!Contact.FirstName}`, `{!Contact.LastName}`, `{!Contact.Email}` |
| `Quote` | `{!Quote.QuoteNumber}`, `{!Quote.TotalPrice}`, `{!Quote.ExpirationDate}` |

> For child record iteration (e.g., OrderItems), use Visualforce templates with `<apex:repeat>`.

## Trigger Points for B2B Notifications

### 1. Order Lifecycle Notifications

```
Order Created (Draft)
 └── Internal: notify sales rep (bell)

Order Activated
 └── Customer: order confirmation email
 └── Internal: notify fulfillment team

Order Shipped (custom status or Shipment record)
 └── Customer: shipping notification with tracking
 └── Internal: update dashboards

Order Delivered
 └── Customer: delivery confirmation + feedback request

Order Cancelled
 └── Customer: cancellation confirmation + refund info
 └── Internal: notify finance
```

### 2. Approval Workflow Notifications

```
Approval Submitted
 └── Approver: approval request email + bell notification

Approved
 └── Requester: approval granted email
 └── Next step: trigger order processing

Rejected
 └── Requester: rejection email with reason
```

### 3. Account & Access Notifications

```
New Buyer Account Created
 └── Contact: welcome email with store link

User Activated
 └── User: credentials / login instructions

Password Reset
 └── User: reset link (platform standard)
```

## Quick Setup Checklist

### Email Infrastructure

- [ ] Verify `OrgWideEmailAddress` records for branded sender addresses
- [ ] Configure email relay if using corporate SMTP gateway
- [ ] Set Deliverability to **All email** in Setup → Deliverability
- [ ] Register email domains in SPF/DKIM for deliverability
- [ ] Test email delivery in sandbox before production

### Templates

- [ ] Create Lightning email templates for each notification event
- [ ] Create Visualforce templates for complex layouts (order line items table)
- [ ] Apply `EnhancedLetterhead` for consistent branding
- [ ] Add merge fields for relevant B2B objects
- [ ] Test templates with sample records using Preview

### Notification Triggers

- [ ] Build Apex triggers or Flows for order lifecycle events
- [ ] Configure Approval Process email alerts for approval workflows
- [ ] Create `CustomNotificationType` records for bell notifications
- [ ] Set up scheduled Flows for reminder emails (reorder, expiring quotes)
- [ ] Add error handling and logging for failed sends

### Multi-Language

- [ ] Create locale-specific template variants
- [ ] Use Translation Workbench for label translations
- [ ] Map user locale to correct template at send time

## Reference Files

| Topic | File |
|---|---|
| Transactional email setup, notification sending patterns, custom notification types | [transactional-emails.md](./transactional-emails.md) |
| Email template design, Visualforce & Lightning templates, merge fields, multi-language | [notification-templates.md](./notification-templates.md) |

## Common SOQL Patterns

### Get email templates by category

```sql
SELECT Id, Name, DeveloperName, Subject, FolderId, TemplateType
FROM EmailTemplate
WHERE DeveloperName LIKE 'B2B_%'
WITH SECURITY_ENFORCED
ORDER BY Name
```

### Get OrgWideEmailAddress for sending

```sql
SELECT Id, Address, DisplayName, IsAllowAllProfiles
FROM OrgWideEmailAddress
WHERE Address = 'orders@acme.com'
WITH SECURITY_ENFORCED
```

### Query CustomNotificationType

```sql
SELECT Id, DeveloperName, CustomNotifTypeName
FROM CustomNotificationType
WHERE DeveloperName = 'B2B_Order_Update'
```

## Troubleshooting

| Symptom | Likely Cause |
|---|---|
| Email not received | Deliverability set to "System email only"; change to "All email" |
| Merge fields blank | `setWhatId()` not set, or user lacks FLS on merged fields |
| Template not found in Apex | Using `Name` instead of `DeveloperName`; query by `DeveloperName` |
| Bell notification not appearing | `CustomNotificationType` not active, or user not in target audience |
| Email sent from noreply@salesforce.com | `OrgWideEmailAddress` not set on the `SingleEmailMessage` |
| Approval email missing context | Approval email alert not configured; use custom template |
| Emails queued but not sent | Daily email limit reached (5 000 single / 1 000 mass per org per day) |

## Governor Limits

| Limit | Value |
|---|---|
| `Messaging.sendEmail()` invocations per transaction | 10 |
| Total recipients per `SingleEmailMessage` | 150 (combined to + cc + bcc) |
| Daily single email limit (per org) | 5 000 |
| Daily mass email limit | 1 000 (Enterprise) / 5 000 (Unlimited) |
| `CustomNotification.send()` per transaction | 6 000 000 characters total payload |

## Platform Limitations & Workarounds

### Hard Limits
| Limit | Value | Workaround |
|-------|-------|------------|
| Daily single email limit | 5,000 per org | Batch non-urgent notifications; use Marketing Cloud or external ESP for high-volume sends |
| Max email template merge fields | Varies by template type (Lightning templates have fewer merge field options) | Use Visualforce email templates for complex merge requirements; use `<apex:repeat>` for child records |
| Max email attachment size | 25 MB per email | Compress attachments; host large files on Salesforce Files or external storage and include download links |
| Mass email limits | 1,000 (Enterprise) / 5,000 (Unlimited) per day | Stagger sends across days; use Marketing Cloud for large campaigns |

### Feature Limitations
| Missing Feature | Impact | Workaround |
|----------------|--------|------------|
| No native order confirmation email out-of-box | Orders are placed without automatic buyer notification | Build Apex trigger on Order (Status = 'Activated') or Flow to send confirmation via `Messaging.SingleEmailMessage` |
| No native shipping notification trigger | Buyers are not notified when orders ship | Build Apex trigger or Flow on Shipment / OrderDeliveryGroup status update to send tracking email |
| Lightning email templates have limited merge field support for custom objects | Cannot merge fields from deeply related custom objects | Use Visualforce email templates with `<messaging:emailTemplate>` for full relational merge capability |
| No native email preference center for buyers | Cannot let buyers manage notification opt-in/opt-out | Build custom LWC preference component backed by custom `EmailPreference__c` object on Contact |
| No native email analytics in B2B Commerce | No tracking of open rates, click rates, or delivery metrics | Integrate Marketing Cloud for full analytics; or use third-party ESP with tracking pixels |

### Cross-Reference
- For complete limits, see `b2b-limitations-bestpractices` skill → `platform-limits.md`
- For known issues, see `b2b-limitations-bestpractices` skill → `known-issues-workarounds.md`

## API Version

All metadata and Apex in this skill targets **API version 59.0+** (Winter '24 and later). Use `sourceApiVersion: "62.0"` in `sfdx-project.json` for new projects.
