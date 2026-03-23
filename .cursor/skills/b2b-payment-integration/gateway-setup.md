# Gateway Setup Reference

## Salesforce Payments (Stripe-Based)

Salesforce Payments is the managed payment solution built on Stripe. It handles
card tokenization, PCI compliance, 3D Secure, and supports Apple Pay / Google
Pay out of the box.

### Setup Steps

1. **Enable Salesforce Payments** in Setup → Payments → Salesforce Payments.
2. **Connect Stripe Account** – follow the OAuth flow to link your Stripe
   account (test mode first).
3. **Configure Payment Component** – add the `commerce_checkout-payment`
   component to your checkout page in Experience Builder.
4. **Set Store Payment** – in Store Administration → Payment, select
   "Salesforce Payments" as the gateway.
5. **Test** – use Stripe test card numbers (`4242 4242 4242 4242`) to verify.

### Switching to Production

1. In Setup → Payments, click **Go Live** on your Salesforce Payments config.
2. Complete the Stripe account verification (business details, bank account).
3. Salesforce automatically swaps test keys for live keys.
4. Verify with a real card transaction (authorize + void for cost-free test).

### Salesforce Payments Limitations

| Limitation | Detail |
|---|---|
| Gateway choice | Stripe only; cannot swap to another processor |
| Regions | Check Stripe availability for your buyer countries |
| Customization | Limited adapter customization; use custom adapter for full control |
| Fees | Standard Stripe processing fees apply |

## Named Credential Configuration

All custom gateways authenticate through Named Credentials. Never hardcode
API keys in Apex.

### Creating a Named Credential (External Credential Pattern)

```
Setup → Named Credentials → External Credentials → New

External Credential:
  Label: PaymentGateway_ExternalCred
  Authentication Protocol: Custom
  └── Principal:
        Parameter Name       | Value
        ────────────────────────────────────
        API_Key              | sk_test_xxxxx  (stored encrypted)
        API_Secret           | (if required)

Named Credential:
  Label: PaymentGateway_Credential
  URL: https://api.yourgateway.com
  External Credential: PaymentGateway_ExternalCred
  Generate Authorization Header: false  (handle manually in Apex)
```

### Using Named Credentials in Apex Callouts

```apex
HttpRequest req = new HttpRequest();
req.setEndpoint('callout:PaymentGateway_Credential/v1/charges');
req.setMethod('POST');
req.setHeader('Content-Type', 'application/json');
req.setBody(JSON.serialize(paymentPayload));

Http http = new Http();
HttpResponse res = http.send(req);
```

### Rotating API Keys

1. Generate new keys in the gateway provider dashboard.
2. Update the External Credential principal parameter values in Setup.
3. No Apex code changes required — the Named Credential resolves at runtime.

## PaymentGateway Record Configuration

The `PaymentGateway` record links your Apex adapter to the store.

### Required Records

```
PaymentGatewayProvider
 ├── DeveloperName: 'MyGateway_Provider'
 ├── ApexAdapterId: [Id of your Apex class implementing PaymentGatewayAdapter]
 └── IdempotencySupported: true | false

PaymentGateway
 ├── PaymentGatewayName: 'My Gateway - Production'
 ├── PaymentGatewayProviderId: [Id of PaymentGatewayProvider above]
 ├── MerchantCredentialId: [Id of NamedCredential]
 ├── Status: 'Active'
 └── Comments: 'Production gateway for B2B store'
```

### Creating Records via Apex (deployment script)

```apex
// Query the Apex class Id for your adapter
ApexClass adapterClass = [
    SELECT Id FROM ApexClass
    WHERE Name = 'CustomPaymentGateway'
    WITH SECURITY_ENFORCED
    LIMIT 1
];

PaymentGatewayProvider provider = new PaymentGatewayProvider(
    DeveloperName = 'CustomGateway_Provider',
    MasterLabel = 'Custom Gateway Provider',
    ApexAdapterId = adapterClass.Id,
    IdempotencySupported = 'Yes'
);
insert provider;

NamedCredential cred = [
    SELECT Id FROM NamedCredential
    WHERE DeveloperName = 'PaymentGateway_Credential'
    WITH SECURITY_ENFORCED
    LIMIT 1
];

PaymentGateway gateway = new PaymentGateway(
    PaymentGatewayName = 'Custom Gateway - Sandbox',
    PaymentGatewayProviderId = provider.Id,
    MerchantCredentialId = cred.Id,
    Status = 'Active',
    Comments = 'Sandbox testing gateway'
);
insert gateway;
```

### Associating Gateway with WebStore

In **Store Administration → Payment**, select your `PaymentGateway` record.
Alternatively, use metadata API or the `StoreIntegratedService` relationship:

```apex
StoreIntegratedService paymentService = new StoreIntegratedService(
    StoreId = webStoreId,
    IntegrationId = registeredServiceId,
    ServiceProviderType = 'Payment'
);
insert paymentService;
```

## Card Payment Method Registration

When a buyer enters card details, the card is tokenized and stored as a
`CardPaymentMethod` record.

### CardPaymentMethod Fields

| Field | Description |
|---|---|
| `CardHolderName` | Name on card |
| `CardType` | `Visa`, `Mastercard`, `Amex`, etc. |
| `CardCategory` | `CreditCard` or `DebitCard` |
| `CardLastFour` | Last 4 digits (never store full PAN) |
| `ExpiryMonth` / `ExpiryYear` | Card expiration |
| `GatewayToken` | Tokenized reference from gateway |
| `GatewayTokenDetails` | Additional token metadata (JSON) |
| `AccountId` | Buyer account |
| `Status` | `Active`, `InActive`, `Canceled` |
| `PaymentGatewayId` | Which gateway issued the token |

### Creating a CardPaymentMethod (after tokenization)

```apex
CardPaymentMethod cpm = new CardPaymentMethod(
    CardHolderName = 'Jane Buyer',
    CardType = 'Visa',
    CardCategory = 'CreditCard',
    CardLastFour = '4242',
    ExpiryMonth = 12,
    ExpiryYear = 2027,
    GatewayToken = tokenFromGateway,
    GatewayTokenDetails = '{"token_type":"reusable"}',
    AccountId = buyerAccountId,
    Status = 'Active',
    PaymentGatewayId = gatewayId,
    ProcessingMode = 'External'
);
insert Security.stripInaccessible(AccessType.CREATABLE,
    new List<CardPaymentMethod>{ cpm }).getRecords();
```

## Test vs Production Gateway Modes

| Aspect | Sandbox / Test | Production |
|---|---|---|
| Named Credential URL | `https://sandbox.gateway.com` | `https://api.gateway.com` |
| API Keys | Test/sandbox keys | Live/production keys |
| Card numbers | Test cards only (e.g., `4242...`) | Real card numbers |
| Transactions | No real charges | Real money movement |
| 3D Secure | Simulated challenge flows | Real issuer challenges |
| PaymentGatewayLog | Full request/response logged | Mask sensitive fields |

### Recommended Approach

1. Develop and test in a **sandbox org** with test Named Credentials.
2. Use **Change Sets** or **SFDX** to deploy Apex + metadata to production.
3. Create production Named Credentials **manually** in production Setup
   (credentials should never travel through version control).
4. Update `PaymentGateway.MerchantCredentialId` to point to the production
   Named Credential.

## Payment Authorization vs Capture Flows

### Auth-Only (Authorize Then Capture Later)

Best for fulfillment-based businesses where you charge at shipment:

```
Checkout → Authorize → [Hold funds] → Ship → Capture → [Transfer funds]
```

```apex
// Authorization happens at checkout via the adapter
// Capture happens post-fulfillment:
PaymentAuthorization auth = [
    SELECT Id, Amount, GatewayRefNumber
    FROM PaymentAuthorization
    WHERE Id = :authId
    WITH SECURITY_ENFORCED
];

// Trigger capture via ConnectApi or direct gateway callout
commercepayments.CaptureRequest captureReq =
    new commercepayments.CaptureRequest(auth.Amount);
// The platform routes this through your PaymentGatewayAdapter.processRequest()
```

### Sale (Auth + Capture in One Step)

Best for digital goods or immediate-delivery scenarios:

```
Checkout → Sale (Authorize + Capture) → [Funds transferred immediately]
```

The adapter receives `RequestType.Sale` and should authorize + capture
in a single gateway API call.

### Partial Capture

For split-shipment scenarios:

```apex
// Capture $50 of a $200 authorization
commercepayments.CaptureRequest partialCapture =
    new commercepayments.CaptureRequest(50.00);
// Remaining $150 stays authorized until captured or voided
```

## Refund Processing

### Full Refund

```apex
Refund refund = new Refund(
    PaymentId = paymentId,
    Amount = originalAmount,
    Type = 'Referenced',
    Status = 'Pending',
    ProcessingMode = 'External'
);
insert refund;
// Platform triggers PaymentGatewayAdapter with RequestType.ReferencedRefund
```

### Partial Refund

```apex
Refund partialRefund = new Refund(
    PaymentId = paymentId,
    Amount = 25.00,  // partial amount
    Type = 'Referenced',
    Status = 'Pending',
    ProcessingMode = 'External'
);
insert partialRefund;
```

### Void (Cancel Authorization Before Capture)

```apex
// Void releases the authorization hold without capturing funds
// Triggered via RequestType.Void in the adapter
```

## Error Handling and Retry Logic

### Transient Failure Retry Pattern

```apex
public class PaymentRetryService {

    private static final Integer MAX_RETRIES = 3;
    private static final Integer RETRY_DELAY_MS = 1000;

    public static HttpResponse callGatewayWithRetry(HttpRequest req) {
        Http http = new Http();
        HttpResponse res;
        Integer attempt = 0;

        while (attempt < MAX_RETRIES) {
            try {
                res = http.send(req);
                Integer statusCode = res.getStatusCode();

                if (statusCode >= 200 && statusCode < 300) {
                    return res;
                }
                if (statusCode == 429 || statusCode >= 500) {
                    attempt++;
                    if (attempt < MAX_RETRIES) {
                        Long waitUntil = System.currentTimeMillis() +
                            (RETRY_DELAY_MS * attempt);
                        while (System.currentTimeMillis() < waitUntil) {
                            // busy-wait (limited options in Apex)
                        }
                    }
                    continue;
                }
                return res; // 4xx client error — don't retry
            } catch (CalloutException e) {
                attempt++;
                if (attempt >= MAX_RETRIES) {
                    throw e;
                }
            }
        }
        return res;
    }
}
```

### Gateway Error to CartValidationOutput Mapping

```apex
private void handlePaymentError(Id cartId, String gatewayCode, String message) {
    String userMessage;
    if (gatewayCode == '05' || gatewayCode == 'declined') {
        userMessage = 'Your card was declined. Please try a different payment method.';
    } else if (gatewayCode == '51') {
        userMessage = 'Insufficient funds. Please try a different card.';
    } else if (gatewayCode == 'expired_card') {
        userMessage = 'Your card has expired. Please update your payment method.';
    } else {
        userMessage = 'Payment processing failed. Please try again or contact support.';
    }

    CartValidationOutput cvo = new CartValidationOutput(
        CartId = cartId,
        Name = 'Payment Error',
        Message = userMessage,
        Type = 'Error',
        Level = 'Error'
    );
    insert cvo;
}
```

## PaymentGatewayLog Monitoring

All gateway interactions are automatically logged to `PaymentGatewayLog`.
Use these queries for monitoring:

### Failed Transactions in the Last 24 Hours

```apex
List<PaymentGatewayLog> failures = [
    SELECT Id, InteractionType, InteractionStatus,
           GatewayResultCode, GatewayMessage, CreatedDate,
           ReferencedEntityId
    FROM PaymentGatewayLog
    WHERE InteractionStatus IN ('Failed', 'Timeout', 'ValidationError')
      AND CreatedDate = LAST_N_DAYS:1
    WITH SECURITY_ENFORCED
    ORDER BY CreatedDate DESC
];
```

### Transaction Volume by Gateway

```apex
List<AggregateResult> volume = [
    SELECT PaymentGatewayId, InteractionType,
           COUNT(Id) txnCount, SUM(GatewayResultCode) codes
    FROM PaymentGatewayLog
    WHERE CreatedDate = TODAY
    GROUP BY PaymentGatewayId, InteractionType
    WITH SECURITY_ENFORCED
];
```
