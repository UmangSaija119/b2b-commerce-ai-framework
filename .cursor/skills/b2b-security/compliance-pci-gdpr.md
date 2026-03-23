# PCI DSS & GDPR Compliance Reference

## PCI DSS Compliance for B2B Commerce

### PCI DSS Scope in Salesforce

Salesforce is a **PCI DSS Level 1** certified service provider. However, custom code and integrations can bring your implementation into PCI scope. The goal is to minimize scope by never handling raw cardholder data.

### Cardholder Data Elements

| Data Element | Can Store? | Can Display? | Must Protect? |
|---|---|---|---|
| Primary Account Number (PAN) | **Never** in Salesforce | Masked only (last 4) | Tokenize |
| Cardholder Name | Avoid | If needed, with FLS | Encrypt |
| Expiration Date | Avoid | If needed, with FLS | Encrypt |
| CVV / CVC | **Never** — anywhere | **Never** | N/A |
| Service Code | **Never** | **Never** | N/A |

### Tokenization Architecture

All payment integrations must use tokenization. The payment gateway holds the real card data; Salesforce stores only opaque tokens.

```
┌──────────┐     ┌───────────────┐     ┌─────────────────┐
│  Buyer   │────>│  LWC Payment  │────>│ Payment Gateway  │
│ Browser  │     │  Component    │     │ (Stripe/Cybersrc) │
└──────────┘     └──────┬────────┘     └────────┬──────────┘
                        │                        │
                  iframe/SDK                     │
                  collects card                  │
                        │                        │
                        └──────── token ─────────┘
                                   │
                        ┌──────────▼──────────┐
                        │  Salesforce stores   │
                        │  token only — no PAN │
                        └─────────────────────┘
```

### Payment Component Security

In LWC, capture card data via a gateway-hosted iframe or SDK. The browser sends card details directly to the payment gateway, which returns a token. Only this opaque token is sent to Apex via `@AuraEnabled` methods.

```apex
public with sharing class PaymentTokenService {

    @AuraEnabled
    public static PaymentResult processPaymentToken(
        String paymentToken, Id cartId
    ) {
        WebCart cart = [
            SELECT Id, GrandTotalAmount, CurrencyIsoCode
            FROM WebCart WHERE Id = :cartId
            WITH SECURITY_ENFORCED
        ];

        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:Payment_Gateway/charges');
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setBody(JSON.serialize(new Map<String, Object>{
            'token' => paymentToken,
            'amount' => cart.GrandTotalAmount,
            'currency' => cart.CurrencyIsoCode
        }));

        HttpResponse res = new Http().send(req);
        PaymentResult result = new PaymentResult();
        if (res.getStatusCode() == 200) {
            Map<String, Object> body =
                (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
            result.success = true;
            result.transactionId = (String) body.get('transactionId');
        } else {
            result.success = false;
            result.errorMessage = 'Payment processing failed';
        }
        return result;
    }

    public class PaymentResult {
        @AuraEnabled public Boolean success;
        @AuraEnabled public String transactionId;
        @AuraEnabled public String errorMessage;
    }
}
```

### PCI Logging Rules

```apex
public class SecureLogger {

    public static void logPaymentEvent(
        String eventType,
        Id orderId,
        Boolean success
    ) {
        // Log the event type and outcome — NEVER log card data or full tokens
        PaymentAuditLog__c logEntry = new PaymentAuditLog__c(
            EventType__c     = eventType,
            Order__c         = orderId,
            Success__c       = success,
            Timestamp__c     = Datetime.now(),
            UserId__c        = UserInfo.getUserId()
        );

        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.CREATABLE, new List<PaymentAuditLog__c>{ logEntry }
        );
        insert decision.getRecords();
    }
}
```

Prohibited in logs:
- Full PAN or masked PAN beyond last 4 digits
- CVV/CVC values
- Full payment tokens (use truncated reference IDs)
- Gateway credentials or API keys

## GDPR Compliance for B2B Commerce

### Data Subject Rights

GDPR grants data subjects the following rights that B2B Commerce implementations must support:

| Right | Description | Implementation |
|---|---|---|
| Right of Access | Subject can request all data held about them | Data export utility |
| Right to Rectification | Subject can request corrections | Standard edit functionality |
| Right to Erasure | Subject can request deletion ("right to be forgotten") | Anonymization/deletion process |
| Right to Restriction | Subject can limit processing | Consent field + processing checks |
| Right to Portability | Subject can receive data in machine-readable format | Export as CSV/JSON |
| Right to Object | Subject can object to processing | Opt-out flags on Contact |

### PII Fields in B2B Commerce

| Object | PII Fields | Classification |
|---|---|---|
| `Contact` | FirstName, LastName, Email, Phone, MailingAddress | Medium |
| `Account` | BillingAddress, ShippingAddress, Phone | Medium |
| `User` | Username, Email, FirstName, LastName | Medium |
| `Order` | BillingAddress, ShippingAddress | Medium |
| `ContactPointAddress` | All fields | Medium |
| `WebCart` | Associated buyer info via Account | Low |
| Custom fields | Tax ID, company registration numbers | High |

### Consent Management

Track consent per contact using a `ConsentRecord__c` custom object with fields: `Contact__c`, `ConsentType__c` (marketing, analytics, etc.), `Granted__c` (checkbox), `Source__c`, and `Timestamp__c`. Check consent before processing with a query using `WITH SECURITY_ENFORCED`, and record new consent via `Security.stripInaccessible(AccessType.CREATABLE, ...)`.

### Right to Erasure Implementation

Anonymize rather than delete records to preserve referential integrity and financial audit trails:

```apex
public class DataErasureService {

    public static void anonymizeContact(Id contactId) {
        if (!Schema.sObjectType.Contact.isUpdateable()) {
            throw new SecurityException('Cannot update Contact records');
        }

        Contact c = new Contact(
            Id        = contactId,
            FirstName = 'Anonymized',
            LastName  = 'User-' + generateAnonymousId(),
            Email     = generateAnonymousId() + '@anonymized.invalid',
            Phone     = null,
            MailingStreet  = null,
            MailingCity    = null,
            MailingState   = null,
            MailingPostalCode = null,
            MailingCountry = null
        );

        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.UPDATABLE, new List<Contact>{ c }
        );
        update decision.getRecords();

        anonymizeRelatedOrders(contactId);
        deleteConsentRecords(contactId);
        logErasureEvent(contactId);
    }

    private static void anonymizeRelatedOrders(Id contactId) {
        // Query orders by account, set address fields to 'Anonymized',
        // apply stripInaccessible(UPDATABLE) before update
    }

    private static void deleteConsentRecords(Id contactId) {
        // Query and delete ConsentRecord__c after isDeletable() check
    }

    private static void logErasureEvent(Id contactId) {
        // Insert ErasureLog__c with date, userId, and status
    }

    private static String generateAnonymousId() {
        return EncodingUtil.convertToHex(Crypto.generateAesKey(128)).substring(0, 12);
    }
}
```

## Data Retention Policies

### Retention Schedule

| Data Category | Retention Period | Action After Expiry |
|---|---|---|
| Order records | 7 years (financial compliance) | Archive, anonymize PII |
| Cart records (abandoned) | 90 days | Delete |
| Cart records (converted) | 7 years (linked to order) | Archive with order |
| Payment tokens | Until subscription/contract end | Revoke at gateway + delete |
| Consent records | Duration of consent + 1 year | Delete after erasure |
| Audit logs | 7 years | Archive to external storage |
| User login history | 1 year | Platform auto-purge |
| Debug logs | 24 hours (platform default) | Platform auto-purge |

### Automated Retention Enforcement

Implement `Database.Batchable<SObject>` to purge expired data. Query closed/abandoned `WebCart` records older than the retention cutoff, delete child `CartItem` records first (with `isDeletable()` check), then delete the carts. Schedule via `System.schedule()` on a weekly cron expression.

## Data Masking for Non-Production Environments

Production PII must never exist in sandboxes or scratch orgs. Use data masking or synthetic data.

### Sandbox Data Masking (Post-Copy Apex)

Implement `SandboxPostCopy` interface to run automatically after sandbox refresh:

```apex
global class SandboxPostCopy implements SandboxPostCopy {

    global void runApexClass(SandboxContext context) {
        List<Contact> contacts = [
            SELECT Id, FirstName, LastName, Email, Phone FROM Contact LIMIT 50000
        ];
        Integer i = 0;
        for (Contact c : contacts) {
            i++;
            c.FirstName = 'TestFirst' + i;
            c.LastName = 'TestLast' + i;
            c.Email = 'test.user' + i + '@sandbox.example.com';
            c.Phone = '555-000-' + String.valueOf(i).leftPad(4, '0');
        }
        update contacts;
        // Repeat pattern for Account, masking Phone, BillingStreet, BillingCity
    }
}
```

## Audit Trail and Monitoring

### Field Audit Trail

Enable Field Audit Trail for sensitive objects to retain field history beyond the standard 18-month limit:

| Object | Fields to Track |
|---|---|
| `Order` | Status, TotalAmount, BillingAddress |
| `Account` | OwnerId, BillingAddress, Name |
| `Contact` | Email, Phone, OwnerId |
| `WebCart` | Status, GrandTotalAmount |
| Custom payment objects | All fields |

### Event Monitoring

Salesforce Event Monitoring (Shield add-on) provides detailed security event data:

| Event Type | Use Case |
|---|---|
| Login Event | Detect brute-force attempts, unusual login locations |
| API Event | Monitor high-volume API access, detect data exfiltration |
| Report Export | Alert on large data exports from B2B-related reports |
| URI Event | Track page access patterns in Experience Cloud |
| Lightning Interaction | Monitor component usage and errors |

### Custom Audit Logging

Create a `SecurityAuditLog__c` custom object with fields for `EventType__c`, `ObjectName__c`, `RecordId__c`, `Details__c`, `UserId__c`, and `Timestamp__c`. Insert audit records via `Security.stripInaccessible(AccessType.CREATABLE, ...)` in a dedicated service class.

### Platform Event for Real-Time Alerts

Publish `SecurityAlert__e` platform events for critical security events. Subscribe via Flow or Apex triggers to send notifications to security teams in real time.

## Compliance Checklist

### PCI DSS Checklist

- [ ] No raw cardholder data (PAN, CVV) stored in any Salesforce object or field
- [ ] Payment forms use gateway-hosted iframes or SDK for card capture
- [ ] Only opaque tokens stored in Salesforce after payment processing
- [ ] Named Credentials used for all payment gateway callouts
- [ ] Payment-related Apex never logs card numbers, CVVs, or full tokens
- [ ] Payment token fields are encrypted at rest (Shield Platform Encryption)
- [ ] Access to payment objects restricted to payment admin permission set
- [ ] Payment audit trail enabled and retained for required period
- [ ] Sandbox environments contain no real payment tokens or card references
- [ ] Quarterly access review for users with payment object permissions

### GDPR Checklist

- [ ] PII fields identified and documented across all B2B Commerce objects
- [ ] Consent fields and tracking implemented on Contact/Account
- [ ] Data subject access request (DSAR) process documented and testable
- [ ] Right to erasure implemented via anonymization service
- [ ] Data retention policies defined and enforced via scheduled batch jobs
- [ ] Sandbox/scratch org data masking configured (post-copy Apex or synthetic data)
- [ ] Privacy policy linked in Experience Cloud site footer
- [ ] Cookie consent banner configured for storefront
- [ ] Data Processing Agreement (DPA) in place with Salesforce
- [ ] Cross-border data transfer mechanisms documented (SCCs, adequacy decisions)
- [ ] Breach notification process defined (72-hour GDPR window)
- [ ] Data Protection Impact Assessment (DPIA) completed for B2B Commerce implementation

### General Security Compliance

- [ ] MFA enabled for all admin and buyer admin accounts
- [ ] Session timeout configured appropriately for B2B storefront
- [ ] Login IP restrictions applied where buyer IP ranges are predictable
- [ ] Password policies meet organizational security standards
- [ ] Field-level encryption enabled for high-sensitivity fields
- [ ] Shield Event Monitoring enabled for login and API events
- [ ] Security Health Check score above 80% in production org
- [ ] Annual penetration test scope includes Experience Cloud storefront
