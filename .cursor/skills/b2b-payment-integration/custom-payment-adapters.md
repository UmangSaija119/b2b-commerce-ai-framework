# Custom Payment Adapters Reference

## PaymentGatewayAdapter Interface

The `commercepayments.PaymentGatewayAdapter` interface is the extension point
for integrating any payment gateway with Salesforce B2B Commerce. The platform
routes all payment operations through your adapter class.

### Interface Contract

```apex
global interface PaymentGatewayAdapter {
    commercepayments.GatewayResponse processRequest(
        commercepayments.paymentGatewayContext gatewayContext
    );
}
```

The `gatewayContext` provides:

| Method | Returns | Description |
|---|---|---|
| `getPaymentRequestType()` | `commercepayments.RequestType` | `Authorize`, `Capture`, `Sale`, `ReferencedRefund`, `Void`, `Tokenize` |
| `getPaymentRequest()` | `commercepayments.PaymentGatewayRequest` | Cast to specific type based on request type |
| `getGatewayId()` | `Id` | The `PaymentGateway` record Id |
| `getMerchantCredentialId()` | `Id` | The `NamedCredential` Id for authentication |

## Full Adapter Implementation Template

```apex
global class CustomPaymentGateway implements commercepayments.PaymentGatewayAdapter {

    private static final String GATEWAY_API_PATH = '/v1/payments';

    global commercepayments.GatewayResponse processRequest(
        commercepayments.paymentGatewayContext gatewayContext
    ) {
        commercepayments.RequestType requestType =
            gatewayContext.getPaymentRequestType();

        switch on requestType {
            when Authorize {
                return processAuthorize(gatewayContext);
            }
            when Capture {
                return processCapture(gatewayContext);
            }
            when Sale {
                return processSale(gatewayContext);
            }
            when ReferencedRefund {
                return processRefund(gatewayContext);
            }
            when Void {
                return processVoid(gatewayContext);
            }
            when Tokenize {
                return processTokenize(gatewayContext);
            }
            when else {
                return new commercepayments.GatewayErrorResponse(
                    '400', 'Unsupported request type: ' + requestType
                );
            }
        }
    }

    // ── Authorization ────────────────────────────────────────────────

    private commercepayments.GatewayResponse processAuthorize(
        commercepayments.paymentGatewayContext ctx
    ) {
        commercepayments.AuthorizationRequest authReq =
            (commercepayments.AuthorizationRequest) ctx.getPaymentRequest();

        Decimal amount = authReq.amount;
        String currencyCode = authReq.currencyIsoCode;
        commercepayments.CardPaymentMethodRequest cardData = authReq.cardPaymentMethod;

        Map<String, Object> payload = new Map<String, Object>{
            'amount' => (amount * 100).intValue(), // cents
            'currency' => currencyCode,
            'payment_method' => cardData.GatewayToken,
            'capture' => false
        };

        HttpResponse res = callGateway(ctx, 'POST', GATEWAY_API_PATH,
            JSON.serialize(payload));

        Map<String, Object> body = (Map<String, Object>)
            JSON.deserializeUntyped(res.getBody());

        commercepayments.AuthorizationResponse response =
            new commercepayments.AuthorizationResponse();

        if (res.getStatusCode() == 200 && body.get('status') == 'authorized') {
            response.setGatewayResultCode('00');
            response.setGatewayResultCodeDescription('Approved');
            response.setGatewayAuthCode((String) body.get('auth_code'));
            response.setGatewayReferenceNumber((String) body.get('transaction_id'));
            response.setAmount(amount);
            response.setSalesforceResultCodeInfo(
                new commercepayments.SalesforceResultCodeInfo(
                    commercepayments.SalesforceResultCode.Success
                )
            );
        } else {
            response.setGatewayResultCode((String) body.get('error_code'));
            response.setGatewayResultCodeDescription((String) body.get('error_message'));
            response.setSalesforceResultCodeInfo(
                new commercepayments.SalesforceResultCodeInfo(
                    commercepayments.SalesforceResultCode.Decline
                )
            );
        }
        return response;
    }

    // ── Capture ──────────────────────────────────────────────────────

    private commercepayments.GatewayResponse processCapture(
        commercepayments.paymentGatewayContext ctx
    ) {
        commercepayments.CaptureRequest captureReq =
            (commercepayments.CaptureRequest) ctx.getPaymentRequest();

        Decimal amount = captureReq.amount;
        String gatewayRef = captureReq.gatewayReferenceNumber;

        Map<String, Object> payload = new Map<String, Object>{
            'amount' => (amount * 100).intValue(),
            'transaction_id' => gatewayRef
        };

        HttpResponse res = callGateway(ctx, 'POST',
            GATEWAY_API_PATH + '/' + gatewayRef + '/capture',
            JSON.serialize(payload));

        Map<String, Object> body = (Map<String, Object>)
            JSON.deserializeUntyped(res.getBody());

        commercepayments.CaptureResponse response =
            new commercepayments.CaptureResponse();

        if (res.getStatusCode() == 200) {
            response.setGatewayResultCode('00');
            response.setGatewayResultCodeDescription('Captured');
            response.setGatewayReferenceNumber((String) body.get('capture_id'));
            response.setAmount(amount);
            response.setSalesforceResultCodeInfo(
                new commercepayments.SalesforceResultCodeInfo(
                    commercepayments.SalesforceResultCode.Success
                )
            );
        } else {
            response.setGatewayResultCode((String) body.get('error_code'));
            response.setGatewayResultCodeDescription((String) body.get('error_message'));
            response.setSalesforceResultCodeInfo(
                new commercepayments.SalesforceResultCodeInfo(
                    commercepayments.SalesforceResultCode.SystemError
                )
            );
        }
        return response;
    }

    // ── Sale (Auth + Capture) ────────────────────────────────────────

    private commercepayments.GatewayResponse processSale(
        commercepayments.paymentGatewayContext ctx
    ) {
        commercepayments.SaleRequest saleReq =
            (commercepayments.SaleRequest) ctx.getPaymentRequest();

        Map<String, Object> payload = new Map<String, Object>{
            'amount' => (saleReq.amount * 100).intValue(),
            'currency' => saleReq.currencyIsoCode,
            'payment_method' => saleReq.cardPaymentMethod.GatewayToken,
            'capture' => true
        };

        HttpResponse res = callGateway(ctx, 'POST', GATEWAY_API_PATH,
            JSON.serialize(payload));

        Map<String, Object> body = (Map<String, Object>)
            JSON.deserializeUntyped(res.getBody());

        commercepayments.SaleResponse response =
            new commercepayments.SaleResponse();

        if (res.getStatusCode() == 200) {
            response.setGatewayResultCode('00');
            response.setGatewayReferenceNumber((String) body.get('transaction_id'));
            response.setAmount(saleReq.amount);
            response.setSalesforceResultCodeInfo(
                new commercepayments.SalesforceResultCodeInfo(
                    commercepayments.SalesforceResultCode.Success
                )
            );
        } else {
            response.setGatewayResultCode((String) body.get('error_code'));
            response.setSalesforceResultCodeInfo(
                new commercepayments.SalesforceResultCodeInfo(
                    commercepayments.SalesforceResultCode.Decline
                )
            );
        }
        return response;
    }

    // ── Refund ───────────────────────────────────────────────────────

    private commercepayments.GatewayResponse processRefund(
        commercepayments.paymentGatewayContext ctx
    ) {
        commercepayments.ReferencedRefundRequest refundReq =
            (commercepayments.ReferencedRefundRequest) ctx.getPaymentRequest();

        Map<String, Object> payload = new Map<String, Object>{
            'amount' => (refundReq.amount * 100).intValue(),
            'transaction_id' => refundReq.gatewayReferenceNumber
        };

        HttpResponse res = callGateway(ctx, 'POST',
            GATEWAY_API_PATH + '/' + refundReq.gatewayReferenceNumber + '/refund',
            JSON.serialize(payload));

        Map<String, Object> body = (Map<String, Object>)
            JSON.deserializeUntyped(res.getBody());

        commercepayments.ReferencedRefundResponse response =
            new commercepayments.ReferencedRefundResponse();

        if (res.getStatusCode() == 200) {
            response.setGatewayResultCode('00');
            response.setGatewayReferenceNumber((String) body.get('refund_id'));
            response.setAmount(refundReq.amount);
            response.setSalesforceResultCodeInfo(
                new commercepayments.SalesforceResultCodeInfo(
                    commercepayments.SalesforceResultCode.Success
                )
            );
        } else {
            response.setGatewayResultCode((String) body.get('error_code'));
            response.setSalesforceResultCodeInfo(
                new commercepayments.SalesforceResultCodeInfo(
                    commercepayments.SalesforceResultCode.SystemError
                )
            );
        }
        return response;
    }

    // ── Void ─────────────────────────────────────────────────────────

    private commercepayments.GatewayResponse processVoid(
        commercepayments.paymentGatewayContext ctx
    ) {
        commercepayments.VoidRequest voidReq =
            (commercepayments.VoidRequest) ctx.getPaymentRequest();

        HttpResponse res = callGateway(ctx, 'POST',
            GATEWAY_API_PATH + '/' + voidReq.gatewayReferenceNumber + '/void',
            '{}');

        commercepayments.GatewayResponse response;
        if (res.getStatusCode() == 200) {
            // Void responses vary by gateway — return a generic success
            response = new commercepayments.AuthorizationResponse();
            ((commercepayments.AuthorizationResponse) response).setGatewayResultCode('00');
            ((commercepayments.AuthorizationResponse) response).setSalesforceResultCodeInfo(
                new commercepayments.SalesforceResultCodeInfo(
                    commercepayments.SalesforceResultCode.Success
                )
            );
        } else {
            response = new commercepayments.GatewayErrorResponse(
                '500', 'Void failed'
            );
        }
        return response;
    }

    // ── Tokenize ─────────────────────────────────────────────────────

    private commercepayments.GatewayResponse processTokenize(
        commercepayments.paymentGatewayContext ctx
    ) {
        commercepayments.PaymentMethodTokenizationRequest tokenReq =
            (commercepayments.PaymentMethodTokenizationRequest) ctx.getPaymentRequest();

        commercepayments.CardPaymentMethodRequest card = tokenReq.cardPaymentMethod;
        Map<String, Object> payload = new Map<String, Object>{
            'card_number' => card.cardNumber,
            'exp_month' => card.expiryMonth,
            'exp_year' => card.expiryYear,
            'cvv' => card.cvv
        };

        HttpResponse res = callGateway(ctx, 'POST', '/v1/tokens',
            JSON.serialize(payload));

        Map<String, Object> body = (Map<String, Object>)
            JSON.deserializeUntyped(res.getBody());

        commercepayments.PaymentMethodTokenizationResponse response =
            new commercepayments.PaymentMethodTokenizationResponse();

        if (res.getStatusCode() == 200) {
            response.setGatewayToken((String) body.get('token'));
            response.setGatewayTokenDetails(JSON.serialize(body.get('token_details')));
            response.setGatewayResultCode('00');
            response.setSalesforceResultCodeInfo(
                new commercepayments.SalesforceResultCodeInfo(
                    commercepayments.SalesforceResultCode.Success
                )
            );
        } else {
            response.setGatewayResultCode('TOKENIZE_FAIL');
            response.setSalesforceResultCodeInfo(
                new commercepayments.SalesforceResultCodeInfo(
                    commercepayments.SalesforceResultCode.SystemError
                )
            );
        }
        return response;
    }

    // ── HTTP Helper ──────────────────────────────────────────────────

    private HttpResponse callGateway(
        commercepayments.paymentGatewayContext ctx,
        String method, String path, String body
    ) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:PaymentGateway_Credential' + path);
        req.setMethod(method);
        req.setHeader('Content-Type', 'application/json');
        req.setHeader('Idempotency-Key', generateIdempotencyKey(ctx));
        req.setBody(body);
        req.setTimeout(30000);

        Http http = new Http();
        return http.send(req);
    }

    private String generateIdempotencyKey(
        commercepayments.paymentGatewayContext ctx
    ) {
        return EncodingUtil.convertToHex(
            Crypto.generateDigest('SHA-256',
                Blob.valueOf(ctx.getGatewayId() + '-' + System.currentTimeMillis())
            )
        );
    }
}
```

## PaymentGatewayLog for Debugging

The platform automatically creates `PaymentGatewayLog` records for each
adapter invocation. Use these for debugging and audit trails.

### Querying Logs for a Specific Transaction

```apex
List<PaymentGatewayLog> logs = [
    SELECT Id, InteractionType, InteractionStatus,
           GatewayResultCode, GatewayMessage,
           Request, Response,
           ReferencedEntityId, CreatedDate
    FROM PaymentGatewayLog
    WHERE ReferencedEntityId = :paymentAuthorizationId
    WITH SECURITY_ENFORCED
    ORDER BY CreatedDate ASC
];
```

### Custom Logging for Additional Context

```apex
public static void logGatewayInteraction(
    Id gatewayId, String interactionType, String requestBody,
    String responseBody, String resultCode, Boolean success
) {
    PaymentGatewayLog logEntry = new PaymentGatewayLog(
        PaymentGatewayId = gatewayId,
        InteractionType = interactionType,
        InteractionStatus = success ? 'Success' : 'Failed',
        GatewayResultCode = resultCode,
        Request = requestBody.left(131072),  // field max length
        Response = responseBody.left(131072)
    );
    insert Security.stripInaccessible(AccessType.CREATABLE,
        new List<PaymentGatewayLog>{ logEntry }).getRecords();
}
```

## Token-Based Payment Flow

### Credit Card Tokenization Sequence

```
1. Buyer enters card details in checkout LWC
2. LWC calls gateway's client-side SDK (via iframe / JS)
   └── Card data goes directly to gateway (never touches Salesforce)
   └── Gateway returns a single-use token
3. LWC passes token to Apex controller
4. Apex creates CardPaymentMethod with GatewayToken
5. Checkout triggers Authorize → adapter uses GatewayToken
6. Gateway converts single-use token to permanent token (for reuse)
```

### LWC Tokenization Component Pattern

```javascript
// paymentTokenizer.js
import { LightningElement, api } from 'lwc';
import createPaymentMethod from '@salesforce/apex/PaymentMethodController.createPaymentMethod';

export default class PaymentTokenizer extends LightningElement {
    @api cartId;
    @api accountId;

    async handleTokenReceived(event) {
        const token = event.detail.token;
        const cardData = event.detail.cardData;

        try {
            const result = await createPaymentMethod({
                accountId: this.accountId,
                token: token,
                cardLastFour: cardData.last4,
                cardType: cardData.brand,
                expiryMonth: cardData.expMonth,
                expiryYear: cardData.expYear,
                holderName: cardData.holderName
            });
            this.dispatchEvent(new CustomEvent('paymentsaved', {
                detail: { paymentMethodId: result }
            }));
        } catch (error) {
            this.dispatchEvent(new CustomEvent('paymenterror', {
                detail: { message: error.body.message }
            }));
        }
    }
}
```

### Apex Controller for Token Storage

```apex
public with sharing class PaymentMethodController {

    @AuraEnabled
    public static Id createPaymentMethod(
        Id accountId, String token, String cardLastFour,
        String cardType, Integer expiryMonth, Integer expiryYear,
        String holderName
    ) {
        CardPaymentMethod cpm = new CardPaymentMethod(
            AccountId = accountId,
            GatewayToken = token,
            CardLastFour = cardLastFour,
            CardType = cardType,
            CardCategory = 'CreditCard',
            ExpiryMonth = expiryMonth,
            ExpiryYear = expiryYear,
            CardHolderName = holderName,
            Status = 'Active',
            ProcessingMode = 'External'
        );

        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.CREATABLE, new List<CardPaymentMethod>{ cpm });
        insert decision.getRecords();
        return decision.getRecords()[0].Id;
    }
}
```

## 3D Secure / SCA Compliance

Strong Customer Authentication (SCA) is required for European transactions
under PSD2. Implement 3D Secure challenge flows in your adapter.

### 3DS Flow in the Adapter

```
1. Authorize request → Gateway returns '3ds_required' status
2. Adapter returns AuthorizationResponse with:
   └── GatewayResultCode = '3DS_CHALLENGE'
   └── GatewayAvsCode = challengeUrl (repurposed field or custom field)
3. LWC detects 3DS challenge → opens iframe/redirect to challengeUrl
4. Buyer completes challenge at issuer bank
5. Gateway sends challenge result to callback URL
6. LWC retries authorization with 3DS authentication data
7. Adapter sends authenticated authorize → Gateway approves
```

### Handling 3DS in Apex

```apex
private commercepayments.GatewayResponse handle3DSChallenge(
    Map<String, Object> gatewayBody
) {
    commercepayments.AuthorizationResponse response =
        new commercepayments.AuthorizationResponse();

    String challengeUrl = (String) gatewayBody.get('redirect_url');
    String transactionId = (String) gatewayBody.get('transaction_id');

    response.setGatewayResultCode('3DS_CHALLENGE');
    response.setGatewayResultCodeDescription(challengeUrl);
    response.setGatewayReferenceNumber(transactionId);
    response.setSalesforceResultCodeInfo(
        new commercepayments.SalesforceResultCodeInfo(
            commercepayments.SalesforceResultCode.RequiresReview
        )
    );
    return response;
}
```

## Alternative Payment Methods

### ACH / Bank Transfer

Use `AlternativePaymentMethod` for non-card payments:

```apex
AlternativePaymentMethod apm = new AlternativePaymentMethod(
    AccountId = buyerAccountId,
    GatewayToken = achTokenFromGateway,
    ProcessingMode = 'External',
    Status = 'Active',
    Label = 'Business Checking ****6789'
);
insert Security.stripInaccessible(AccessType.CREATABLE,
    new List<AlternativePaymentMethod>{ apm }).getRecords();
```

### Digital Wallets (Apple Pay, Google Pay)

Digital wallets produce a payment token similar to card tokenization. The
gateway translates the wallet token into a charge:

```apex
// In the adapter, detect wallet payment type from the request
// and include wallet-specific parameters in the gateway callout
Map<String, Object> payload = new Map<String, Object>{
    'amount' => (amount * 100).intValue(),
    'payment_method_type' => 'wallet',
    'wallet_token' => walletToken,
    'wallet_type' => 'apple_pay'  // or 'google_pay'
};
```

## Gateway Response Mapping

Map gateway-specific response codes to Salesforce `SalesforceResultCode`:

| Salesforce Result Code | When to Use | Typical Gateway Codes |
|---|---|---|
| `Success` | Transaction approved | `00`, `approved`, `200` |
| `Decline` | Card declined by issuer | `05`, `51`, `declined` |
| `SystemError` | Gateway infrastructure failure | `500`, `timeout`, `connection_error` |
| `RequiresReview` | Pending manual review or 3DS | `3ds_required`, `pending_review` |
| `Indeterminate` | Unknown outcome; query status later | `unknown`, `processing` |
| `ValidationError` | Bad request data | `400`, `invalid_card`, `invalid_amount` |

## Error Handling Patterns

### Structured Error Response

```apex
private commercepayments.GatewayResponse buildErrorResponse(
    String code, String message
) {
    return new commercepayments.GatewayErrorResponse(code, message);
}
```

### Retry with Exponential Backoff (via Queueable)

For async retry scenarios where the synchronous adapter can't wait:

```apex
public class PaymentRetryQueueable implements Queueable, Database.AllowsCallouts {
    private Id paymentAuthId;
    private Integer attempt;

    public PaymentRetryQueueable(Id paymentAuthId, Integer attempt) {
        this.paymentAuthId = paymentAuthId;
        this.attempt = attempt;
    }

    public void execute(QueueableContext qc) {
        // Re-attempt the gateway callout
        // If still failing and attempt < MAX_RETRIES, enqueue again
        if (attempt < 3) {
            System.enqueueJob(
                new PaymentRetryQueueable(paymentAuthId, attempt + 1)
            );
        }
    }
}
```

## Testing Custom Adapters

### Mock Callout Test Class

```apex
@IsTest
private class CustomPaymentGatewayTest {

    @IsTest
    static void testAuthorizeSuccess() {
        Test.setMock(HttpCalloutMock.class, new PaymentGatewayMock(200,
            '{"status":"authorized","auth_code":"AUTH123","transaction_id":"TXN456"}'));

        commercepayments.AuthorizationRequest authReq =
            new commercepayments.AuthorizationRequest(100.00);
        authReq.currencyIsoCode = 'USD';

        // Build gateway context (test utility)
        CustomPaymentGateway adapter = new CustomPaymentGateway();
        // In tests, call the individual handler methods directly
        // or use commercepayments test utilities

        Test.startTest();
        // Assert authorization response
        Test.stopTest();
    }

    @IsTest
    static void testAuthorizeDecline() {
        Test.setMock(HttpCalloutMock.class, new PaymentGatewayMock(400,
            '{"error_code":"declined","error_message":"Card declined"}'));

        Test.startTest();
        // Assert decline response
        Test.stopTest();
    }

    private class PaymentGatewayMock implements HttpCalloutMock {
        private Integer statusCode;
        private String body;

        PaymentGatewayMock(Integer statusCode, String body) {
            this.statusCode = statusCode;
            this.body = body;
        }

        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(statusCode);
            res.setBody(body);
            return res;
        }
    }
}
```

### Test Data Factory for Payment Objects

```apex
@IsTest
public class PaymentTestDataFactory {

    public static CardPaymentMethod createTestCard(Id accountId) {
        CardPaymentMethod cpm = new CardPaymentMethod(
            AccountId = accountId,
            CardHolderName = 'Test Buyer',
            CardType = 'Visa',
            CardCategory = 'CreditCard',
            CardLastFour = '4242',
            ExpiryMonth = 12,
            ExpiryYear = 2030,
            GatewayToken = 'tok_test_' + Crypto.getRandomLong(),
            Status = 'Active',
            ProcessingMode = 'External'
        );
        insert cpm;
        return cpm;
    }

    public static PaymentGateway createTestGateway() {
        // Insert PaymentGatewayProvider + PaymentGateway for tests
        // Note: These may require SeeAllData or mock setup depending on org config
        return null; // placeholder — implement per org
    }
}
```
