---
name: b2b-security
description: Implement security best practices for Salesforce B2B Commerce including CRUD/FLS enforcement, sharing model configuration, PCI compliance, and GDPR data protection. Use when reviewing security, configuring sharing rules, or ensuring compliance.
---

# B2B Commerce Security Skill

## Security Model Overview

Salesforce B2B Commerce security operates across multiple enforcement layers:

```
┌─────────────────────────────────────────────────────┐
│  Layer 1: Authentication & Identity                 │
│  SSO / MFA / Login Flows / Experience Cloud Login   │
├─────────────────────────────────────────────────────┤
│  Layer 2: Object & Field-Level Security (CRUD/FLS)  │
│  Profiles / Permission Sets / Permission Set Groups │
├─────────────────────────────────────────────────────┤
│  Layer 3: Record-Level Security (Sharing)           │
│  OWD / Sharing Rules / Apex Managed Sharing         │
├─────────────────────────────────────────────────────┤
│  Layer 4: Data Protection & Compliance              │
│  Encryption / PCI DSS / GDPR / Audit Trail          │
├─────────────────────────────────────────────────────┤
│  Layer 5: Code-Level Security                       │
│  SOQL Injection / XSS / CSRF / CSP                  │
└─────────────────────────────────────────────────────┘
```

### B2B Commerce Security Objects

| Object | Security Concern |
|---|---|
| `WebStore` | Store access controlled via Experience Cloud membership |
| `BuyerGroup` / `BuyerGroupMember` | Entitlement boundary — controls product and price visibility |
| `CommerceEntitlementPolicy` | Restricts catalog/pricing access per buyer group |
| `WebCart` / `CartItem` | Buyer-specific data — must not leak across accounts |
| `Order` / `OrderItem` | PII and financial data — strict CRUD/FLS + sharing |
| `Payment` / `PaymentAuthorization` | PCI-scoped — tokenization required, no raw PAN storage |
| `ContactPointAddress` | PII — GDPR subject data, sharing must be restricted |

### Experience Cloud External User Model

B2B Commerce buyers are external users authenticated through Experience Cloud. Key security characteristics:

```
External User (Customer Community Plus license)
 ├── Profile: limited baseline permissions
 ├── Permission Set: B2B_Commerce_Buyer (additive access)
 ├── Account: defines record-level sharing boundary
 ├── Contact: identity record linked to User
 └── BuyerGroupMember: entitlement scope
```

External users operate under a restricted sharing model. The `External Organization-Wide Defaults` control baseline access, separate from internal OWD settings.

## Security Review Checklist

### Pre-Deployment Security Gate

#### CRUD/FLS Enforcement

- [ ] All SOQL queries use `WITH SECURITY_ENFORCED` or equivalent
- [ ] All DML insert operations use `Security.stripInaccessible(AccessType.CREATABLE, records)`
- [ ] All DML update operations use `Security.stripInaccessible(AccessType.UPDATABLE, records)`
- [ ] All record reads returned to users pass through `Security.stripInaccessible(AccessType.READABLE, records)`
- [ ] All delete operations check `Schema.sObjectType.MyObj__c.isDeletable()` first
- [ ] No `without sharing` class used unless explicitly justified and documented
- [ ] LWC components use Lightning Data Service or wire adapters (automatic FLS)

#### Sharing & Record Access

- [ ] OWD for B2B objects set to `Private` for external users
- [ ] Sharing rules configured per buyer group or account hierarchy
- [ ] No `without sharing` Apex exposes records across account boundaries
- [ ] Experience Cloud sharing sets configured for portal object access
- [ ] Implicit sharing via account hierarchy verified for child objects

#### Code-Level Security

- [ ] No SOQL injection — all dynamic queries use bind variables or `String.escapeSingleQuotes()`
- [ ] No XSS — LWC auto-escaping relied upon; `lwc:inner-html-directive` not used with user input
- [ ] No hardcoded credentials, API keys, or tokens in Apex/LWC/metadata
- [ ] All external callouts use Named Credentials
- [ ] CSP Trusted Sites registered for any external script domains
- [ ] No `eval()` or inline `<script>` usage in LWC

#### Data Protection & Compliance

- [ ] Payment data tokenized — no raw PAN stored in Salesforce
- [ ] PII fields identified and encrypted where required (Shield Platform Encryption)
- [ ] GDPR consent fields present on Contact / Account
- [ ] Data retention policy implemented via scheduled purge jobs
- [ ] Audit trail enabled for sensitive object changes
- [ ] Non-production orgs use masked/synthetic data — no production PII
- [ ] Logs do not contain sensitive data (tokens, passwords, card numbers)

## Common Vulnerability Patterns

### 1. SOQL Injection

```apex
// VULNERABLE — user input concatenated into query
String query = 'SELECT Id FROM Product2 WHERE Name = \'' + userInput + '\'';
List<Product2> products = Database.query(query);

// SAFE — bind variable
String safeName = userInput;
List<Product2> products = [
    SELECT Id FROM Product2 WHERE Name = :safeName WITH SECURITY_ENFORCED
];

// SAFE — dynamic SOQL with escaping
String query = 'SELECT Id FROM Product2 WHERE Name = \''
    + String.escapeSingleQuotes(userInput) + '\'';
List<Product2> products = Database.query(query);
```

### 2. Missing CRUD/FLS

```apex
// VULNERABLE — no FLS check
List<Order> orders = [SELECT Id, TotalAmount FROM Order WHERE AccountId = :acctId];

// SAFE — WITH SECURITY_ENFORCED
List<Order> orders = [
    SELECT Id, TotalAmount FROM Order
    WHERE AccountId = :acctId
    WITH SECURITY_ENFORCED
];
```

### 3. Cross-Account Data Leakage

```apex
// VULNERABLE — no account scoping; buyer could see other accounts' carts
public class CartController {
    @AuraEnabled
    public static List<WebCart> getCarts() {
        return [SELECT Id, Name, GrandTotalAmount FROM WebCart]; // all carts!
    }
}

// SAFE — scoped to the current user's account
public with sharing class CartController {
    @AuraEnabled(cacheable=true)
    public static List<WebCart> getCarts() {
        Id accountId = [
            SELECT AccountId FROM User WHERE Id = :UserInfo.getUserId()
        ].AccountId;

        return [
            SELECT Id, Name, GrandTotalAmount
            FROM WebCart
            WHERE AccountId = :accountId
            WITH SECURITY_ENFORCED
        ];
    }
}
```

### 4. Credential Exposure

```apex
// VULNERABLE — hardcoded API key
HttpRequest req = new HttpRequest();
req.setHeader('Authorization', 'Bearer sk-abc123secretkey');

// SAFE — Named Credential handles auth automatically
HttpRequest req = new HttpRequest();
req.setEndpoint('callout:ERP_Payment_API/charge');
req.setMethod('POST');
```

### 5. XSS in LWC

```html
<!-- SAFE: auto-escaped by LWC framework -->
<p>{userProvidedName}</p>

<!-- DANGEROUS: bypasses escaping — only use with trusted, sanitized content -->
<div lwc:inner-html-directive={rawHtml}></div>
```

## Permission Set Design for B2B Commerce

### Recommended Permission Set Structure

| Permission Set | Purpose | Assigned To |
|---|---|---|
| `B2B_Commerce_Buyer` | Read products, manage own cart/orders | Buyer community users |
| `B2B_Commerce_Buyer_Admin` | Manage account users, view all account orders | Delegated buyer admins |
| `B2B_Commerce_Store_Admin` | Store configuration, product management | Internal store admins |
| `B2B_Commerce_Integration` | API access for ERP/middleware integration users | Integration users |

### Buyer Permission Set — Minimum Object Access

| Object | Read | Create | Edit | Delete |
|---|---|---|---|---|
| `Product2` | Yes | No | No | No |
| `WebCart` | Yes | Yes | Yes | No |
| `CartItem` | Yes | Yes | Yes | Yes |
| `Order` | Yes | No | No | No |
| `OrderItem` | Yes | No | No | No |
| `ContactPointAddress` | Yes | Yes | Yes | No |

## Session Security for B2B Storefront

### Session Settings

| Setting | Recommended Value |
|---|---|
| Session timeout | 2 hours (or shorter for high-value transactions) |
| Lock session to IP | Enable for internal users; evaluate for buyers with dynamic IPs |
| Require HTTPS | Always enforced (platform default) |
| CSRF protection | Enabled (platform default for Aura/LWC) |
| Clickjack protection | Enable `X-Frame-Options` for Experience Cloud pages |

### Login Flow Security

- Require MFA for buyer admin accounts
- Implement login rate limiting via Login Flows
- Configure IP range restrictions per profile where buyer IPs are predictable
- Enable login forensics for anomaly detection

## Sensitive Data Classification

Classify fields to drive encryption, masking, and retention policies:

| Classification | Examples | Encryption | Masking | Retention |
|---|---|---|---|---|
| **PCI** | Card number, CVV, expiry | N/A (never store) | N/A | Never stored |
| **PII - High** | SSN, Tax ID | Shield Encryption | Full mask in sandbox | Per regulation |
| **PII - Medium** | Email, phone, address | Shield (optional) | Partial mask | Per retention policy |
| **Financial** | Order totals, invoices | Shield (optional) | No | 7+ years |
| **Business** | Product names, SKUs | No | No | Indefinite |

## Reference Files

| Topic | File |
|---|---|
| CRUD/FLS enforcement patterns, stripInaccessible, schema checks | [fls-crud-enforcement.md](./fls-crud-enforcement.md) |
| Sharing model, OWD, sharing rules, Apex managed sharing | [sharing-model.md](./sharing-model.md) |
| PCI DSS compliance, GDPR, data protection, audit trail | [compliance-pci-gdpr.md](./compliance-pci-gdpr.md) |

## Quick-Reference: Security Enforcement by Operation

| Operation | Enforcement Method | When to Use |
|---|---|---|
| SOQL query | `WITH SECURITY_ENFORCED` | All queries returning data to users |
| Record create | `Security.stripInaccessible(AccessType.CREATABLE, records)` | Before `insert` DML |
| Record update | `Security.stripInaccessible(AccessType.UPDATABLE, records)` | Before `update` DML |
| Record read | `Security.stripInaccessible(AccessType.READABLE, records)` | Before returning to LWC/API |
| Record delete | `Schema.sObjectType.Obj__c.isDeletable()` | Before `delete` DML |
| LWC data | Lightning Data Service / wire adapters | All component data binding |
| External callout | Named Credentials | All HTTP requests to external systems |
| Dynamic SOQL | `String.escapeSingleQuotes()` + bind variables | When SOQL must be built dynamically |

## Troubleshooting

| Symptom | Likely Cause |
|---|---|
| Buyer sees "Insufficient Privileges" | Missing CRUD/FLS in permission set, or sharing rule not granting access |
| Buyer sees another account's orders | `without sharing` Apex or missing OWD restriction on Order |
| "No access" on cart operations | WebCart sharing not configured for external users |
| Payment fields visible in API response | `stripInaccessible` not applied to payment-related objects |
| Security review rejection | Missing `WITH SECURITY_ENFORCED` or hardcoded credentials |
| CSP violation in browser console | External resource domain not in CSP Trusted Sites |

## Platform Limitations & Workarounds

### Hard Limits
| Limit | Value | Workaround |
|-------|-------|------------|
| Criteria-based sharing rules per object | 300 | Consolidate rules using formula fields or broader criteria; use Apex managed sharing for complex scenarios |
| Max permission sets per user | 100 | Use Permission Set Groups to bundle related permissions; consolidate overlapping permission sets |
| Shield Platform Encryption field type restrictions | Cannot encrypt some field types (auto-number, formula, rich text) | Use deterministic encryption for filterable fields; redesign data model to use supported field types |
| Event Monitoring | Requires additional license (Shield or Event Monitoring add-on) | Budget for Shield license; use debug logs as a partial alternative for development/troubleshooting |

### Feature Limitations
| Missing Feature | Impact | Workaround |
|----------------|--------|------------|
| No native GDPR right-to-erasure automation | Manual effort to locate and delete/anonymize all PII for a data subject | Build custom Apex batch that queries all PII-bearing objects by Contact/Account and anonymizes fields |
| No native data classification labels on fields | Cannot tag fields as PII, PCI, or confidential out-of-box | Use custom metadata (`DataClassification__mdt`) to map object + field → classification level |
| No native PCI compliance scanner | No automated scan to verify PCI-scoped data is properly handled | Use third-party tools (Checkmarx, Clayton); add PMD rules for payment-related patterns |
| Guest user security is default-open | Guest users may access objects/fields unless explicitly restricted | Review and lock down guest user profile; remove all object permissions not explicitly needed; audit quarterly |
| CRUD/FLS is not enforced by default in Apex | Developers can accidentally bypass field-level security | Enforce `WITH SECURITY_ENFORCED` and `stripInaccessible` in all Apex; add PMD rules to catch violations |
| No native API rate limiting for custom REST endpoints | Custom REST APIs can be called without throttling | Build custom rate limiter using Platform Cache counters; return HTTP 429 when threshold exceeded |

### Cross-Reference
- For complete limits, see `b2b-limitations-bestpractices` skill → `platform-limits.md`
- For known issues, see `b2b-limitations-bestpractices` skill → `known-issues-workarounds.md`

## API Version

All metadata and Apex in this skill targets **API version 59.0+** (Winter '24 and later). Use `sourceApiVersion: "62.0"` in `sfdx-project.json` for new projects.
