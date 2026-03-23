# Email Templates for B2B Commerce Notifications

## Visualforce Email Templates

### Order Confirmation with Line Items

Visualforce templates provide full control over HTML layout and can iterate over child records:

```html
<messaging:emailTemplate
    subject="Order Confirmation — {!relatedTo.OrderNumber}"
    recipientType="Contact"
    relatedToType="Order"
    replyTo="orders@acme.com">

    <messaging:htmlEmailBody>
        <html>
        <body style="font-family: Arial, sans-serif; color: #333;">
            <table width="600" align="center" cellpadding="0" cellspacing="0"
                   style="border: 1px solid #e0e0e0;">
                <!-- Header -->
                <tr>
                    <td style="background-color: #003366; color: #fff; padding: 20px;">
                        <h1 style="margin: 0; font-size: 22px;">Order Confirmation</h1>
                    </td>
                </tr>

                <!-- Greeting -->
                <tr>
                    <td style="padding: 20px;">
                        <p>Dear {!recipient.FirstName},</p>
                        <p>Thank you for your order. Here are the details:</p>
                    </td>
                </tr>

                <!-- Order Summary -->
                <tr>
                    <td style="padding: 0 20px;">
                        <table width="100%" cellpadding="8" cellspacing="0"
                               style="border-collapse: collapse;">
                            <tr style="background-color: #f5f5f5;">
                                <td><strong>Order Number</strong></td>
                                <td>{!relatedTo.OrderNumber}</td>
                            </tr>
                            <tr>
                                <td><strong>Order Date</strong></td>
                                <td>
                                    <apex:outputText value="{0,date,MMMM d, yyyy}">
                                        <apex:param value="{!relatedTo.EffectiveDate}" />
                                    </apex:outputText>
                                </td>
                            </tr>
                            <tr style="background-color: #f5f5f5;">
                                <td><strong>Total Amount</strong></td>
                                <td>
                                    <apex:outputText value="{0, number, $#,##0.00}">
                                        <apex:param value="{!relatedTo.TotalAmount}" />
                                    </apex:outputText>
                                </td>
                            </tr>
                        </table>
                    </td>
                </tr>

                <!-- Line Items -->
                <tr>
                    <td style="padding: 20px;">
                        <h3>Items Ordered</h3>
                        <table width="100%" cellpadding="8" cellspacing="0"
                               style="border-collapse: collapse; border: 1px solid #ddd;">
                            <tr style="background-color: #003366; color: #fff;">
                                <th align="left">Product</th>
                                <th align="right">Qty</th>
                                <th align="right">Unit Price</th>
                                <th align="right">Total</th>
                            </tr>
                            <apex:repeat value="{!relatedTo.OrderItems}" var="item">
                                <tr style="border-bottom: 1px solid #eee;">
                                    <td>{!item.Product2.Name}</td>
                                    <td align="right">{!item.Quantity}</td>
                                    <td align="right">
                                        <apex:outputText value="{0, number, $#,##0.00}">
                                            <apex:param value="{!item.UnitPrice}" />
                                        </apex:outputText>
                                    </td>
                                    <td align="right">
                                        <apex:outputText value="{0, number, $#,##0.00}">
                                            <apex:param value="{!item.TotalPrice}" />
                                        </apex:outputText>
                                    </td>
                                </tr>
                            </apex:repeat>
                        </table>
                    </td>
                </tr>

                <!-- Footer -->
                <tr>
                    <td style="background-color: #f5f5f5; padding: 15px; text-align: center;
                               font-size: 12px; color: #999;">
                        &copy; {!TODAY()} ACME Corp. All rights reserved.
                    </td>
                </tr>
            </table>
        </body>
        </html>
    </messaging:htmlEmailBody>

    <messaging:plainTextEmailBody>
Dear {!recipient.FirstName},

Thank you for your order {!relatedTo.OrderNumber}.
Total: {!relatedTo.TotalAmount}

Please log in to your account to view full details.
    </messaging:plainTextEmailBody>

</messaging:emailTemplate>
```

### Key Visualforce Template Tags

| Tag | Purpose |
|---|---|
| `<messaging:emailTemplate>` | Root element; defines subject, recipientType, relatedToType |
| `<messaging:htmlEmailBody>` | HTML version of the email |
| `<messaging:plainTextEmailBody>` | Plain text fallback |
| `<messaging:attachment>` | Inline attachment (e.g., PDF) |
| `<apex:repeat>` | Iterate over child collections (OrderItems, etc.) |
| `<apex:outputText>` | Format numbers, dates, currencies |

### Merge Field Syntax

| Context | Syntax | Example |
|---|---|---|
| Recipient (Contact) | `{!recipient.FieldName}` | `{!recipient.FirstName}` |
| Related record (WhatId) | `{!relatedTo.FieldName}` | `{!relatedTo.OrderNumber}` |
| Child records | `<apex:repeat value="{!relatedTo.ChildRelation}" var="c">` | OrderItems |
| Formatting | `<apex:outputText>` with `<apex:param>` | Currency, date formatting |

## Lightning Email Templates

### Creating in Setup

1. Navigate to Setup → **Email Templates**
2. Click **New Email Template**
3. Choose **Lightning** template type
4. Select or create an **Enhanced Letterhead** for branding
5. Use the drag-and-drop builder to design the layout
6. Insert merge fields from the **Insert Merge Field** button

### Enhanced Letterhead

Create brand-consistent headers and footers shared across templates:

1. Setup → **Enhanced Letterheads** → New
2. Add logo image (upload as Document or Content Asset)
3. Set header background color, font, and footer text
4. Apply the letterhead when creating Lightning email templates

### Merge Field Usage in Lightning Templates

Lightning templates support merge fields via the Handlebars syntax:

```
{{Recipient.FirstName}}
{{Order.OrderNumber}}
{{Order.TotalAmount}}
{{Order.Account.Name}}
{{Sender.Name}}
{{Org.Name}}
```

> Lightning templates do **not** support `<apex:repeat>` for child record iteration. For line-item tables, use Visualforce templates or build the HTML body in Apex.

## Merge Field Reference for B2B Objects

### Order Fields

| Merge Field | Description |
|---|---|
| `{!relatedTo.OrderNumber}` | Auto-generated order number |
| `{!relatedTo.TotalAmount}` | Order total |
| `{!relatedTo.Status}` | Current order status |
| `{!relatedTo.EffectiveDate}` | Order date |
| `{!relatedTo.PoNumber}` | Purchase order number (B2B-specific) |
| `{!relatedTo.Account.Name}` | Buyer account name |
| `{!relatedTo.BillingAddress}` | Billing address composite |
| `{!relatedTo.ShippingAddress}` | Shipping address composite |

### OrderItem Fields (via `apex:repeat`)

| Merge Field | Description |
|---|---|
| `{!item.Product2.Name}` | Product name |
| `{!item.Product2.StockKeepingUnit}` | SKU |
| `{!item.Quantity}` | Ordered quantity |
| `{!item.UnitPrice}` | Unit price |
| `{!item.TotalPrice}` | Line total |
| `{!item.Description}` | Line item description |

### Account & Contact Fields

| Merge Field | Description |
|---|---|
| `{!recipient.FirstName}` | Contact first name |
| `{!recipient.LastName}` | Contact last name |
| `{!recipient.Email}` | Contact email |
| `{!relatedTo.Account.Name}` | Account name |
| `{!relatedTo.Account.AccountNumber}` | Account number |

## HTML Email Template Design Patterns

### Responsive Table Layout

Use a single-column table layout for reliable rendering across email clients:

```html
<table width="100%" cellpadding="0" cellspacing="0" role="presentation">
    <tr>
        <td align="center">
            <table width="600" cellpadding="0" cellspacing="0"
                   style="max-width: 600px; width: 100%;">
                <!-- Content rows here -->
            </table>
        </td>
    </tr>
</table>
```

### Inline CSS

Email clients strip `<style>` blocks. Always use inline styles:

```html
<!-- Correct -->
<td style="padding: 16px; font-family: Arial, sans-serif; font-size: 14px;">

<!-- Incorrect (won't render in many clients) -->
<td class="content-cell">
```

### Image Hosting

Host images in Salesforce via **Content Assets** or **Documents**:

```html
<img src="{!$Resource.CompanyLogo}" alt="ACME Corp"
     width="150" style="display: block;" />
```

For Experience Cloud sites, use the content delivery URL:

```html
<img src="https://yoursite.my.site.com/resource/CompanyLogo" alt="ACME Corp" />
```

## Brand-Consistent Template Structure

### Standard Template Sections

```
┌─────────────────────────────────┐
│ HEADER                          │
│ Logo | Company Name             │
├─────────────────────────────────┤
│ HERO / TITLE                    │
│ "Order Confirmation"            │
├─────────────────────────────────┤
│ GREETING                        │
│ "Dear {FirstName},"             │
├─────────────────────────────────┤
│ MAIN CONTENT                    │
│ Order details, line items, etc. │
├─────────────────────────────────┤
│ CALL TO ACTION                  │
│ [View Order] button             │
├─────────────────────────────────┤
│ FOOTER                          │
│ Legal, unsubscribe, social      │
└─────────────────────────────────┘
```

### CTA Button Pattern

```html
<table cellpadding="0" cellspacing="0" role="presentation">
    <tr>
        <td align="center"
            style="background-color: #003366; border-radius: 4px;">
            <a href="{!relatedTo.StoreUrl__c}/order/{!relatedTo.OrderNumber}"
               style="display: inline-block; padding: 12px 24px;
                      color: #ffffff; text-decoration: none;
                      font-weight: bold; font-size: 14px;">
                View Your Order
            </a>
        </td>
    </tr>
</table>
```

## Multi-Language Email Templates

### Strategy: Locale-Based Template Selection

Create one template per language, selected at send time based on the recipient's locale:

```apex
public class LocalizedTemplateSelector {

    private static final Map<String, String> TEMPLATE_MAP = new Map<String, String>{
        'en_US' => 'B2B_Order_Confirmation_en_US',
        'de_DE' => 'B2B_Order_Confirmation_de_DE',
        'fr_FR' => 'B2B_Order_Confirmation_fr_FR',
        'es_ES' => 'B2B_Order_Confirmation_es_ES'
    };

    public static Id getTemplateId(String baseName, String locale) {
        String templateDevName = TEMPLATE_MAP.get(locale);
        if (templateDevName == null) {
            templateDevName = baseName + '_en_US';
        }

        List<EmailTemplate> templates = [
            SELECT Id FROM EmailTemplate
            WHERE DeveloperName = :templateDevName
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];

        return templates.isEmpty() ? null : templates[0].Id;
    }

    public static String getUserLocale(Id contactId) {
        List<User> users = [
            SELECT LanguageLocaleKey
            FROM User
            WHERE ContactId = :contactId
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];
        return users.isEmpty() ? 'en_US' : users[0].LanguageLocaleKey;
    }
}
```

### Translation Workbench for Template Labels

For Lightning templates, translate the subject and body content via Translation Workbench:

1. Setup → **Translation Workbench** → Enable
2. Add target languages
3. Navigate to **Translate** → select **Email Template** category
4. Translate subject lines and body text for each locale

### Right-to-Left (RTL) Support

For Arabic, Hebrew, and other RTL locales, add a `dir` attribute:

```html
<table dir="rtl" width="600" style="text-align: right;">
    <!-- RTL content -->
</table>
```

Detect locale and conditionally set direction:

```apex
String direction = (locale == 'ar' || locale == 'he') ? 'rtl' : 'ltr';
```

## Template Testing & Preview

### Preview in Setup

1. Navigate to Setup → Email Templates
2. Open the template and click **Preview**
3. Select a sample **Recipient** (Contact) and **Related To** (Order) record
4. Verify merge fields populate correctly
5. Send a test email to yourself

### Apex-Based Test Send

```apex
@IsTest
private class OrderConfirmationEmailTest {

    @IsTest
    static void testOrderConfirmationSend() {
        Account acct = new Account(Name = 'Test Corp');
        insert acct;

        Contact con = new Contact(
            FirstName = 'Test', LastName = 'Buyer',
            Email = 'test@example.com', AccountId = acct.Id
        );
        insert con;

        Order testOrder = new Order(
            AccountId = acct.Id,
            BillToContactId = con.Id,
            Status = 'Draft',
            EffectiveDate = Date.today(),
            Pricebook2Id = Test.getStandardPricebookId()
        );
        insert testOrder;

        Test.startTest();
        Integer emailsBefore = Limits.getEmailInvocations();
        OrderNotificationHandler.sendOrderConfirmations(
            new List<Id>{ testOrder.Id }
        );
        Integer emailsAfter = Limits.getEmailInvocations();
        Test.stopTest();

        System.assert(emailsAfter > emailsBefore,
            'At least one email should have been sent');
    }
}
```

## Email Template Deployment

### Metadata API Structure

```
force-app/main/default/
├── email/
│   └── B2B_Notifications/
│       ├── B2B_Order_Confirmation.email
│       ├── B2B_Order_Confirmation.email-meta.xml
│       ├── B2B_Shipping_Dispatched.email
│       ├── B2B_Shipping_Dispatched.email-meta.xml
│       ├── B2B_Welcome_NewBuyer.email
│       └── B2B_Welcome_NewBuyer.email-meta.xml
├── emailTemplates/       (Visualforce templates)
│   ├── B2B_Order_Confirmation_VF.email
│   └── B2B_Order_Confirmation_VF.email-meta.xml
└── letterhead/
    ├── B2B_Brand_Letterhead.letter
    └── B2B_Brand_Letterhead.letter-meta.xml
```

### Metadata XML Example

```xml
<?xml version="1.0" encoding="UTF-8"?>
<EmailTemplate xmlns="http://soap.sforce.com/2006/04/metadata">
    <available>true</available>
    <description>B2B order confirmation email</description>
    <encodingKey>UTF-8</encodingKey>
    <name>B2B Order Confirmation</name>
    <style>none</style>
    <subject>Order Confirmation — {!Order.OrderNumber}</subject>
    <type>custom</type>
    <uiType>SFX</uiType>
</EmailTemplate>
```

### Deployment Best Practices

| Practice | Rationale |
|---|---|
| Store templates in source control | Version history, code review for template changes |
| Use folder-based organization | `B2B_Notifications` folder keeps templates grouped |
| Include plain text fallback | Accessibility and spam-filter compliance |
| Test in sandbox first | Verify merge fields and rendering before production |
| Use Enhanced Letterhead | Single place to update branding across all templates |
| Avoid hardcoded URLs | Use merge fields or Custom Metadata for store URLs |
| Keep email width ≤ 600px | Maximum compatible width across email clients |
