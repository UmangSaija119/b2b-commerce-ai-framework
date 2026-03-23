# API Development for B2B Commerce

## REST API Development with @RestResource

### Full REST API Template

```apex
@RestResource(urlMapping='/commerce/v1/orders/*')
global with sharing class OrderRestApi {

    @HttpGet
    global static void getOrder() {
        RestRequest req = RestContext.request;
        RestResponse res = RestContext.response;

        String orderId = req.requestURI.substringAfterLast('/');

        try {
            List<Order> orders = [
                SELECT Id, OrderNumber, Status, TotalAmount, EffectiveDate,
                       Account.Name, CurrencyIsoCode,
                       (SELECT Id, Product2.StockKeepingUnit, Quantity,
                               UnitPrice, TotalPrice
                        FROM OrderItems)
                FROM Order
                WHERE Id = :orderId
                WITH SECURITY_ENFORCED
                LIMIT 1
            ];

            if (orders.isEmpty()) {
                res.statusCode = 404;
                res.responseBody = Blob.valueOf(
                    buildErrorResponse('NOT_FOUND', 'Order not found: ' + orderId)
                );
                return;
            }

            res.statusCode = 200;
            res.responseBody = Blob.valueOf(JSON.serialize(orders[0]));
        } catch (Exception e) {
            res.statusCode = 500;
            res.responseBody = Blob.valueOf(
                buildErrorResponse('INTERNAL_ERROR', e.getMessage())
            );
        }
    }

    @HttpPost
    global static void createOrder() {
        RestRequest req = RestContext.request;
        RestResponse res = RestContext.response;

        try {
            Map<String, Object> payload = (Map<String, Object>)
                JSON.deserializeUntyped(req.requestBody.toString());

            Order newOrder = mapPayloadToOrder(payload);
            SObjectAccessDecision decision = Security.stripInaccessible(
                AccessType.CREATABLE, new List<Order>{ newOrder }
            );
            insert decision.getRecords();

            Order created = (Order) decision.getRecords()[0];
            res.statusCode = 201;
            res.addHeader('Location', '/services/apexrest/commerce/v1/orders/' + created.Id);
            res.responseBody = Blob.valueOf(JSON.serialize(new Map<String, Object>{
                'id' => created.Id,
                'success' => true
            }));
        } catch (DmlException e) {
            res.statusCode = 400;
            res.responseBody = Blob.valueOf(
                buildErrorResponse('VALIDATION_ERROR', e.getDmlMessage(0))
            );
        } catch (Exception e) {
            res.statusCode = 500;
            res.responseBody = Blob.valueOf(
                buildErrorResponse('INTERNAL_ERROR', e.getMessage())
            );
        }
    }

    @HttpPut
    global static void updateOrder() {
        RestRequest req = RestContext.request;
        RestResponse res = RestContext.response;

        String orderId = req.requestURI.substringAfterLast('/');

        try {
            Map<String, Object> payload = (Map<String, Object>)
                JSON.deserializeUntyped(req.requestBody.toString());

            Order existing = [
                SELECT Id, Status FROM Order
                WHERE Id = :orderId
                WITH SECURITY_ENFORCED
                LIMIT 1
            ];

            if (existing == null) {
                res.statusCode = 404;
                res.responseBody = Blob.valueOf(
                    buildErrorResponse('NOT_FOUND', 'Order not found')
                );
                return;
            }

            Order updated = mapPayloadToOrder(payload);
            updated.Id = orderId;

            SObjectAccessDecision decision = Security.stripInaccessible(
                AccessType.UPDATABLE, new List<Order>{ updated }
            );
            update decision.getRecords();

            res.statusCode = 200;
            res.responseBody = Blob.valueOf(JSON.serialize(new Map<String, Object>{
                'id' => orderId,
                'success' => true
            }));
        } catch (Exception e) {
            res.statusCode = 500;
            res.responseBody = Blob.valueOf(
                buildErrorResponse('INTERNAL_ERROR', e.getMessage())
            );
        }
    }

    @HttpDelete
    global static void deleteOrder() {
        RestRequest req = RestContext.request;
        RestResponse res = RestContext.response;

        String orderId = req.requestURI.substringAfterLast('/');

        try {
            if (!Schema.sObjectType.Order.isDeletable()) {
                res.statusCode = 403;
                res.responseBody = Blob.valueOf(
                    buildErrorResponse('FORBIDDEN', 'Insufficient privileges to delete Order')
                );
                return;
            }

            delete [SELECT Id FROM Order WHERE Id = :orderId LIMIT 1];
            res.statusCode = 204;
        } catch (Exception e) {
            res.statusCode = 500;
            res.responseBody = Blob.valueOf(
                buildErrorResponse('INTERNAL_ERROR', e.getMessage())
            );
        }
    }

    private static Order mapPayloadToOrder(Map<String, Object> payload) {
        Order o = new Order();
        if (payload.containsKey('accountId'))
            o.AccountId = (String) payload.get('accountId');
        if (payload.containsKey('effectiveDate'))
            o.EffectiveDate = Date.valueOf((String) payload.get('effectiveDate'));
        if (payload.containsKey('status'))
            o.Status = (String) payload.get('status');
        return o;
    }

    private static String buildErrorResponse(String code, String message) {
        return JSON.serialize(new Map<String, Object>{
            'error' => new Map<String, String>{
                'code' => code,
                'message' => message
            }
        });
    }
}
```

### REST API Design Best Practices

| Practice | Implementation |
|---|---|
| Use plural nouns for resources | `/commerce/v1/orders`, `/commerce/v1/products` |
| Version the URL | `/commerce/v1/...`, `/commerce/v2/...` |
| Use HTTP status codes correctly | 200 OK, 201 Created, 204 No Content, 400 Bad Request, 404 Not Found |
| Return consistent error format | `{ "error": { "code": "...", "message": "..." } }` |
| Support filtering via query params | `?status=Activated&accountId=001xxx` |
| Enforce CRUD/FLS | `WITH SECURITY_ENFORCED`, `Security.stripInaccessible` |
| Set Content-Type header | `application/json` |
| Validate input before DML | Check required fields, valid picklist values |

---

## SOAP API with Apex webService Methods

```apex
global class OrderSoapService {
    webService static String createOrder(
        String accountId,
        Date effectiveDate,
        List<OrderLineItem> lineItems
    ) {
        Order newOrder = new Order(
            AccountId = accountId,
            EffectiveDate = effectiveDate,
            Status = 'Draft',
            Pricebook2Id = getPricebookId()
        );

        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.CREATABLE, new List<Order>{ newOrder }
        );
        insert decision.getRecords();

        String orderId = decision.getRecords()[0].Id;

        List<OrderItem> items = new List<OrderItem>();
        for (OrderLineItem li : lineItems) {
            items.add(new OrderItem(
                OrderId = orderId,
                Product2Id = li.productId,
                Quantity = li.quantity,
                UnitPrice = li.unitPrice,
                PricebookEntryId = li.pricebookEntryId
            ));
        }

        SObjectAccessDecision itemDecision = Security.stripInaccessible(
            AccessType.CREATABLE, items
        );
        insert itemDecision.getRecords();

        return orderId;
    }

    global class OrderLineItem {
        webService String productId;
        webService Decimal quantity;
        webService Decimal unitPrice;
        webService String pricebookEntryId;
    }

    private static Id getPricebookId() {
        return [
            SELECT Id FROM Pricebook2
            WHERE IsStandard = true
            WITH SECURITY_ENFORCED
            LIMIT 1
        ].Id;
    }
}
```

**When to use SOAP vs REST:**

| Factor | REST | SOAP |
|---|---|---|
| Modern integrations | Preferred | Legacy compatibility |
| External partners | Standard choice | When partner requires WSDL |
| Salesforce-to-Salesforce | REST | SOAP (Enterprise WSDL) |
| Complex type support | JSON schema | WSDL with XSD |
| Tooling ecosystem | Broad (Postman, curl) | Narrow (SoapUI) |

---

## Connect API for Commerce Operations

The Connect API (`ConnectApi`) provides native methods for B2B Commerce operations.

### Cart Operations

```apex
// Add item to cart
ConnectApi.CartItemInput cartInput = new ConnectApi.CartItemInput();
cartInput.productId = productId;
cartInput.quantity = '2';
cartInput.type = ConnectApi.CartItemType.PRODUCT;

ConnectApi.CartItem result = ConnectApi.CommerceCart.addItemToCart(
    webstoreId, null, cartId, cartInput
);

// Get cart summary
ConnectApi.CartSummary summary = ConnectApi.CommerceCart.getCartSummary(
    webstoreId, null, cartId
);
```

### Product Search

```apex
ConnectApi.ProductSearchInput searchInput = new ConnectApi.ProductSearchInput();
searchInput.searchTerm = 'industrial valve';
searchInput.categoryId = categoryId;

ConnectApi.ProductSearchResults results = ConnectApi.CommerceSearch.searchProducts(
    webstoreId, null, searchInput
);
```

### Pricing

```apex
ConnectApi.PricingInput pricingInput = new ConnectApi.PricingInput();
pricingInput.pricingLineItems = new List<ConnectApi.PricingLineItemInput>();

ConnectApi.PricingLineItemInput lineItem = new ConnectApi.PricingLineItemInput();
lineItem.productId = productId;
pricingInput.pricingLineItems.add(lineItem);

ConnectApi.PricingResult pricingResult = ConnectApi.CommerceStorePricing.getProductPrices(
    webstoreId, null, pricingInput
);
```

### Key ConnectApi Namespaces for B2B Commerce

| Namespace | Purpose |
|---|---|
| `ConnectApi.CommerceCart` | Cart CRUD, add/remove items |
| `ConnectApi.CommerceSearch` | Product search and filtering |
| `ConnectApi.CommerceStorePricing` | Price calculation |
| `ConnectApi.CommerceCatalog` | Category and product browsing |
| `ConnectApi.CommerceCheckout` | Checkout flow operations |

---

## Composite API and Batch Patterns

### Composite API (up to 25 subrequests)

Use Composite API to chain dependent operations in a single HTTP call:

```json
{
  "compositeRequest": [
    {
      "method": "POST",
      "url": "/services/data/v62.0/sobjects/Order",
      "referenceId": "newOrder",
      "body": {
        "AccountId": "001xxx",
        "EffectiveDate": "2026-03-19",
        "Status": "Draft",
        "Pricebook2Id": "01sxxx"
      }
    },
    {
      "method": "POST",
      "url": "/services/data/v62.0/sobjects/OrderItem",
      "referenceId": "lineItem1",
      "body": {
        "OrderId": "@{newOrder.id}",
        "Product2Id": "01txxx",
        "Quantity": 10,
        "UnitPrice": 25.00,
        "PricebookEntryId": "01uxxx"
      }
    }
  ]
}
```

### Batch Request (up to 25 independent subrequests)

```json
{
  "batchRequests": [
    {
      "method": "PATCH",
      "url": "v62.0/sobjects/Product2/SKU-001",
      "richInput": { "IsActive": true }
    },
    {
      "method": "PATCH",
      "url": "v62.0/sobjects/Product2/SKU-002",
      "richInput": { "IsActive": false }
    }
  ]
}
```

### When to Use Each

| API | Subrequest Limit | Dependencies | Use Case |
|---|---|---|---|
| Composite | 25 | Yes (reference IDs) | Create Order + OrderItems in one call |
| Batch | 25 | No (independent) | Update multiple products in parallel |
| SObject Tree | 200 | Parent-child only | Insert Account + Contacts + Orders |
| Composite Graph | 500 | Yes (graph nodes) | Complex multi-object creation |

---

## API Versioning Strategy

### URL-Based Versioning (Recommended)

```
/services/apexrest/commerce/v1/orders
/services/apexrest/commerce/v2/orders
```

### Apex Implementation

```apex
@RestResource(urlMapping='/commerce/v2/orders/*')
global with sharing class OrderRestApiV2 {
    // V2 includes additional fields and pagination support
}
```

### Versioning Rules

1. **Never break v1** when releasing v2 — keep v1 class deployed and functional
2. **Deprecation timeline** — announce v1 deprecation 6 months before removal
3. **Version in response** — include API version in response headers
4. **Document changes** — maintain a changelog per API version

---

## Rate Limiting and Throttling

### Salesforce API Limits

| Limit | Value | Notes |
|---|---|---|
| REST API calls (per 24h) | Org-dependent (15,000 × licenses) | Check `System.OrgLimits` |
| Concurrent API requests | 25 long-running | Per org |
| Bulk API 2.0 batches | 15,000/day | Separate from REST limit |
| Apex callout timeout | 120 seconds | Per callout |
| Apex callouts per transaction | 100 | Per transaction |
| Event publishing | 150,000/hour (standard) | Higher with HVPE |

### Monitoring API Usage

```apex
Map<String, System.OrgLimit> limitsMap = OrgLimits.getMap();
System.OrgLimit apiLimit = limitsMap.get('DailyApiRequests');
System.debug('API calls used: ' + apiLimit.getValue() +
             ' / ' + apiLimit.getLimit());
```

### Client-Side Throttling (for Outbound Calls)

```apex
public class ThrottledCallout {
    private static final Integer MAX_CALLS_PER_MINUTE = 30;

    public static HttpResponse makeThrottledCall(HttpRequest req) {
        Integer recentCalls = [
            SELECT COUNT() FROM Integration_Log__c
            WHERE Direction__c = 'Outbound'
              AND Timestamp__c >= :Datetime.now().addMinutes(-1)
            WITH SECURITY_ENFORCED
        ];

        if (recentCalls >= MAX_CALLS_PER_MINUTE) {
            throw new CalloutException(
                'Rate limit exceeded. ' + recentCalls + ' calls in last minute.'
            );
        }

        return new Http().send(req);
    }
}
```

---

## Bulk API 2.0 for Large Data Volumes

### When to Use Bulk API

- Volume > 2,000 records per operation
- Nightly/scheduled batch loads
- Initial data migration
- Full catalog refresh

### Bulk API 2.0 Flow

```
1. Create Job    → POST /services/data/v62.0/jobs/ingest
2. Upload Data   → PUT  /services/data/v62.0/jobs/ingest/{jobId}/batches (CSV)
3. Close Job     → PATCH /services/data/v62.0/jobs/ingest/{jobId} (state: UploadComplete)
4. Poll Status   → GET  /services/data/v62.0/jobs/ingest/{jobId}
5. Get Results   → GET  /services/data/v62.0/jobs/ingest/{jobId}/successfulResults
                 → GET  /services/data/v62.0/jobs/ingest/{jobId}/failedResults
```

### Apex Bulk API Client

```apex
public class BulkApiClient {
    private static final String BASE = '/services/data/v62.0/jobs/ingest';

    public static String createJob(String objectName, String operation, String externalIdField) {
        Map<String, String> jobRequest = new Map<String, String>{
            'object' => objectName,
            'operation' => operation,
            'contentType' => 'CSV',
            'lineEnding' => 'LF'
        };
        if (String.isNotBlank(externalIdField)) {
            jobRequest.put('externalIdFieldName', externalIdField);
        }

        HttpRequest req = new HttpRequest();
        req.setEndpoint(URL.getOrgDomainUrl().toExternalForm() + BASE);
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setHeader('Authorization', 'Bearer ' + UserInfo.getSessionId());
        req.setBody(JSON.serialize(jobRequest));

        HttpResponse res = new Http().send(req);
        Map<String, Object> result = (Map<String, Object>)
            JSON.deserializeUntyped(res.getBody());
        return (String) result.get('id');
    }
}
```

---

## OAuth 2.0 Connected App Setup (Inbound Auth)

### Connected App Configuration

| Setting | Value |
|---|---|
| Enable OAuth Settings | Checked |
| Callback URL | `https://login.salesforce.com/services/oauth2/callback` (or custom) |
| Selected OAuth Scopes | `api`, `refresh_token`, `offline_access` |
| Require Secret for Web Server Flow | Checked |
| Require Secret for Refresh Token Flow | Checked |
| Certificate | Upload X.509 cert for JWT Bearer flow |

### OAuth Flows for B2B Integration

| Flow | Use Case |
|---|---|
| JWT Bearer | Server-to-server (no user interaction), recommended for integrations |
| Client Credentials | Machine-to-machine, simpler than JWT (API v59.0+) |
| Web Server (Authorization Code) | User-facing apps that need delegated access |
| Refresh Token | Long-lived access for scheduled jobs |

### JWT Bearer Token Request

```http
POST /services/oauth2/token HTTP/1.1
Host: login.salesforce.com
Content-Type: application/x-www-form-urlencoded

grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer
&assertion={signed_jwt}
```

---

## Named Credentials for Outbound Authentication

### Legacy Named Credential (Setup UI)

```
Named Credential: ERP_API
  URL: https://erp.example.com/api
  Identity Type: Named Principal
  Authentication Protocol: Password Authentication
  Username: integration_user
  Password: (stored encrypted)
```

### Enhanced Named Credential (API v59.0+)

```
External Credential: ERP_External_Cred
  Authentication Protocol: OAuth 2.0
  Auth Provider: ERP_Auth_Provider

Named Credential: ERP_Named_Cred
  URL: https://erp.example.com
  External Credential: ERP_External_Cred

Principal: ERP_Principal
  Sequence Number: 1
  Identity Type: Named Principal
  Parameter: Client ID, Client Secret (stored encrypted)
```

### Using Named Credentials in Apex

```apex
HttpRequest req = new HttpRequest();
req.setEndpoint('callout:ERP_Named_Cred/api/v2/products');
req.setMethod('GET');

// Auth header is automatically injected by the platform
HttpResponse res = new Http().send(req);
```

---

## API Documentation with OpenAPI Spec

### OpenAPI 3.0 Template for Apex REST API

```yaml
openapi: 3.0.3
info:
  title: B2B Commerce Order API
  version: "1.0"
  description: REST API for B2B Commerce order management
servers:
  - url: https://{instance}.my.salesforce.com/services/apexrest
paths:
  /commerce/v1/orders/{orderId}:
    get:
      summary: Get order by ID
      parameters:
        - name: orderId
          in: path
          required: true
          schema:
            type: string
      responses:
        "200":
          description: Order found
          content:
            application/json:
              schema:
                $ref: "#/components/schemas/Order"
        "404":
          description: Order not found
          content:
            application/json:
              schema:
                $ref: "#/components/schemas/Error"
components:
  schemas:
    Order:
      type: object
      properties:
        Id:
          type: string
        OrderNumber:
          type: string
        Status:
          type: string
        TotalAmount:
          type: number
    Error:
      type: object
      properties:
        error:
          type: object
          properties:
            code:
              type: string
            message:
              type: string
  securitySchemes:
    oauth2:
      type: oauth2
      flows:
        clientCredentials:
          tokenUrl: https://login.salesforce.com/services/oauth2/token
          scopes:
            api: Full API access
```

---

## API Error Response Standardization

### Standard Error Response Format

All APIs should return errors in this consistent format:

```json
{
  "error": {
    "code": "VALIDATION_ERROR",
    "message": "AccountId is required",
    "details": [
      {
        "field": "accountId",
        "issue": "REQUIRED_FIELD_MISSING"
      }
    ],
    "traceId": "abc-123-def-456"
  }
}
```

### Error Code Reference

| HTTP Status | Error Code | Meaning |
|---|---|---|
| 400 | `VALIDATION_ERROR` | Request body failed validation |
| 400 | `MALFORMED_REQUEST` | Cannot parse request body |
| 401 | `UNAUTHORIZED` | Missing or invalid auth token |
| 403 | `FORBIDDEN` | Authenticated but lacks permission |
| 404 | `NOT_FOUND` | Resource does not exist |
| 409 | `CONFLICT` | Duplicate or version conflict |
| 422 | `BUSINESS_RULE_VIOLATION` | Valid request but fails business rule |
| 429 | `RATE_LIMIT_EXCEEDED` | Too many requests |
| 500 | `INTERNAL_ERROR` | Unexpected server error |
| 503 | `SERVICE_UNAVAILABLE` | Downstream dependency unavailable |

### Apex Error Response Utility

```apex
public class ApiErrorResponse {
    public static String build(Integer statusCode, String code, String message) {
        return JSON.serialize(new Map<String, Object>{
            'error' => new Map<String, Object>{
                'code' => code,
                'message' => message,
                'traceId' => generateTraceId()
            }
        });
    }

    public static String buildWithDetails(
        Integer statusCode, String code, String message,
        List<Map<String, String>> details
    ) {
        return JSON.serialize(new Map<String, Object>{
            'error' => new Map<String, Object>{
                'code' => code,
                'message' => message,
                'details' => details,
                'traceId' => generateTraceId()
            }
        });
    }

    private static String generateTraceId() {
        Blob b = Crypto.generateAesKey(128);
        return EncodingUtil.convertToHex(b).substring(0, 32);
    }
}
```
