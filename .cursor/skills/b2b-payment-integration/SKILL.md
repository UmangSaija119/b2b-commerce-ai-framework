---
name: b2b-payment-integration
description: >
  Integrate payment gateways with Salesforce B2B Commerce including Salesforce
  Payments, custom gateway adapters, Purchase Order payments, and tokenization.
  Use when setting up payment processing, building custom payment adapters, or
  configuring PO-based payments.
---

# B2B Commerce Payment Integration Skill

## Payment Object Model

Salesforce B2B Commerce payment processing is built on these core objects:

```
PaymentGateway
 ├── PaymentGatewayProvider (Apex adapter class reference)
 ├── MerchantCredentialId → NamedCredential
 └── Status (Active / Inactive)

PaymentAuthorization
 ├── Amount, CurrencyIsoCode
 ├── GatewayRefNumber (external reference)
 ├── Status (Pending, Processed, Canceled, Draft)
 ├── PaymentGroupId → PaymentGroup
 └── PaymentMethodId → CardPaymentMethod / AlternativePaymentMethod

Payment (capture record)
 ├── Amount
 ├── PaymentAuthorizationId → PaymentAuthorization
 ├── Status (Pending, Processed)
 └── GatewayRefNumber

PaymentGatewayLog
 ├── InteractionType (Authorization, Capture, Refund, Sale, Void)
 ├── InteractionStatus (Success, Failed, Timeout, ValidationError)
 ├── Request / Response (JSON payloads)
 ├── ReferencedEntityId → PaymentAuthorization / Payment / Refund
 └── GatewayResultCode, GatewayMessage
```

### Key Payment Fields

| Object | Field | Description |
|---|---|---|
| `PaymentGateway` | `PaymentGatewayProviderId` | Links to the Apex adapter class |
| `PaymentGateway` | `MerchantCredentialId` | Named Credential for authentication |
| `PaymentAuthorization` | `GatewayAuthCode` | Auth code returned by gateway |
| `PaymentAuthorization` | `ExpirationDate` | Authorization hold expiry |
| `CardPaymentMethod` | `GatewayToken` | Tokenized card reference |
| `CardPaymentMethod` | `CardCategory` | `CreditCard` or `DebitCard` |
| `AlternativePaymentMethod` | `GatewayToken` | Token for ACH, wallet, etc. |

## Payment Flow Lifecycle

```
1. Buyer enters payment info in checkout
   └── CardPaymentMethod or AlternativePaymentMethod created (tokenized)

2. Checkout triggers Authorize
   └── PaymentGatewayAdapter.processRequest() called
   └── PaymentAuthorization record created (Status: Processed)
   └── PaymentGatewayLog entry written

3. Order is placed (cart-to-order conversion)
   └── PaymentGroup linked to Order
   └── Authorization holds the funds

4. Fulfillment triggers Capture
   └── Payment record created from PaymentAuthorization
   └── Funds transferred

5. Returns trigger Refund (if needed)
   └── Refund record created against Payment
```

## Decision Tree

```
What payment method do you need?

├── Credit/Debit Card
│   ├── Want a managed solution with minimal code?
│   │   └── Salesforce Payments (Stripe-based)
│   │       → See gateway-setup.md § Salesforce Payments
│   │
│   └── Need a specific gateway (Adyen, Cybersource, Authorize.net, etc.)?
│       └── Custom PaymentGatewayAdapter
│           → See custom-payment-adapters.md
│
├── Purchase Order (PO)
│   └── → See po-payments.md
│
├── ACH / Bank Transfer
│   └── Custom PaymentGatewayAdapter with AlternativePaymentMethod
│       → See custom-payment-adapters.md § Alternative Payment Methods
│
└── Digital Wallet (Apple Pay, Google Pay)
    └── Salesforce Payments or custom adapter
        → See gateway-setup.md § Salesforce Payments
        → See custom-payment-adapters.md § Alternative Payment Methods
```

## Integration Checklist

### Minimum Viable Payment Setup

- [ ] Choose payment strategy (Salesforce Payments, custom gateway, or PO)
- [ ] Create or configure a `NamedCredential` for gateway authentication
- [ ] Register a `PaymentGatewayProvider` record pointing to your Apex adapter
- [ ] Create a `PaymentGateway` record linked to the provider and credential
- [ ] Associate the gateway with your `WebStore` via **Store Administration → Payment**
- [ ] Test authorization flow in sandbox with test card numbers
- [ ] Verify `PaymentGatewayLog` entries for successful and failed transactions
- [ ] Test capture and refund flows

### Production Readiness

- [ ] Switch Named Credential from sandbox/test to production API keys
- [ ] Enable 3D Secure / SCA if serving EU buyers
- [ ] Implement retry logic for transient gateway failures
- [ ] Configure payment error messaging in checkout LWC
- [ ] Set up `PaymentGatewayLog` monitoring and alerting
- [ ] Verify PCI compliance (tokenization, no raw card data in Apex/logs)
- [ ] Load-test payment flow for peak transaction volumes

## Reference Files

| Topic | File |
|---|---|
| Gateway setup, Salesforce Payments, auth/capture flows | [gateway-setup.md](./gateway-setup.md) |
| Custom payment adapters, tokenization, 3D Secure | [custom-payment-adapters.md](./custom-payment-adapters.md) |
| Purchase Order payments, PO validation, credit limits | [po-payments.md](./po-payments.md) |

## Common SOQL Patterns

### Get payment authorizations for an order

```apex
List<PaymentAuthorization> auths = [
    SELECT Id, Amount, Status, GatewayAuthCode, GatewayRefNumber,
           PaymentMethodId, ExpirationDate, CreatedDate
    FROM PaymentAuthorization
    WHERE PaymentGroupId IN (
        SELECT PaymentGroupId FROM OrderPaymentSummary
        WHERE OrderSummaryId = :orderSummaryId
    )
    WITH SECURITY_ENFORCED
];
```

### Get gateway logs for debugging

```apex
List<PaymentGatewayLog> logs = [
    SELECT Id, InteractionType, InteractionStatus,
           GatewayResultCode, GatewayMessage,
           Request, Response, CreatedDate
    FROM PaymentGatewayLog
    WHERE PaymentGatewayId = :gatewayId
    ORDER BY CreatedDate DESC
    WITH SECURITY_ENFORCED
    LIMIT 50
];
```

### Get card payment methods for an account

```apex
List<CardPaymentMethod> cards = [
    SELECT Id, CardHolderName, CardCategory, CardType,
           CardLastFour, ExpiryMonth, ExpiryYear, GatewayToken,
           Status, AccountId
    FROM CardPaymentMethod
    WHERE AccountId = :accountId AND Status = 'Active'
    WITH SECURITY_ENFORCED
];
```

## Troubleshooting

| Symptom | Likely Cause |
|---|---|
| "Payment gateway not found" at checkout | `PaymentGateway` not linked to WebStore or Status is Inactive |
| Authorization always declined | Wrong Named Credential (test vs prod keys), or invalid gateway config |
| Capture fails after successful auth | Authorization expired; check `ExpirationDate` on `PaymentAuthorization` |
| No `PaymentGatewayLog` entries | Adapter class not throwing/catching correctly; verify `PaymentGatewayProvider` registration |
| Duplicate charges | Missing idempotency key; implement `GatewayRefNumber` deduplication |
| Tokenization fails | Named Credential endpoint wrong or CSP Trusted Site not registered |
| PO payment not showing in checkout | Alternative payment method not enabled on store; see po-payments.md |

## Platform Limitations & Workarounds

### Hard Limits

| Limit | Value | Workaround |
|---|---|---|
| Gateway callout timeout | 120s per transaction | Keep callouts under 10s; implement async capture via Queueable for slow gateways |
| Max payment methods per account | No hard limit, but UI degrades beyond ~20 | Archive inactive methods; paginate in custom LWC |
| Authorization hold expiry | 7–30 days (varies by gateway/card network) | Track `PaymentAuthorization.ExpirationDate`; re-authorize before capture if expired |
| Max refund amount | Cannot exceed original payment amount | Validate refund amount in Apex before submitting to gateway |

### Feature Limitations

| Missing Feature | Impact | Workaround |
|---|---|---|
| No native PO payment method | Buyers cannot pay by Purchase Order out-of-box | Build custom `PurchaseOrder__c` object + custom payment component; see `po-payments.md` |
| No native split payment | Cannot split payment across multiple methods | Build custom Apex to authorize multiple payment methods and reconcile totals |
| No native payment terms management | No net-30/60/90 terms tracking | Build custom `PaymentTerms__c` object on Account with scheduled billing flows |
| No native saved payment methods UI | Buyers cannot manage stored cards in storefront | Build custom LWC using `CardPaymentMethod` queries + gateway tokenization API |
| 3D Secure not natively supported | EU/SCA compliance requires 3DS | Implement 3DS challenge flow in custom `PaymentGatewayAdapter`; handle redirect/iframe |
| No native payment retry | Failed payments require manual re-attempt | Implement retry logic with exponential backoff in Apex; log attempts in `PaymentGatewayLog` |
| No native partial authorization | Gateway partial auth not handled automatically | Build custom adapter logic to detect partial auth, prompt buyer for remaining amount |

### Cross-Reference

- **Known issues & extended workarounds:** See `b2b-limitations-bestpractices` skill (`.cursor/skills/b2b-limitations-bestpractices/SKILL.md`)
- **Multi-gateway & enterprise payment patterns:** See `b2b-complex-scenarios` skill (`.cursor/skills/b2b-complex-scenarios/SKILL.md`)

## API Version

All metadata and Apex in this skill targets **API version 59.0+** (Winter '24 and later). Use `sourceApiVersion: "62.0"` in `sfdx-project.json` for new projects.
