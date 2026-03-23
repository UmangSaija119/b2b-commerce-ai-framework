# ERP Integration Patterns for B2B Commerce

## SAP Integration Patterns

### IDoc-Based Integration (Batch/Near-Real-Time)

IDocs (Intermediate Documents) are SAP's standard format for asynchronous data exchange.

```
SAP ERP                    Middleware                  Salesforce
┌──────────┐   IDoc     ┌──────────────┐  REST/Bulk  ┌──────────────┐
│ Material │──────────▸ │  MuleSoft /  │───────────▸ │  Product2    │
│ Master   │  (ALE/EDI) │  SAP CPI     │             │  Pricebook   │
│ Pricing  │            │              │             │  Inventory   │
└──────────┘            └──────────────┘             └──────────────┘
```

**Common IDoc Types for B2B Commerce:**

| IDoc Type | SAP Data | Salesforce Target |
|---|---|---|
| `MATMAS` | Material master | Product2, custom attributes |
| `PRICAT` | Pricing conditions | PricebookEntry |
| `ORDERS` | Sales order | Order (inbound confirmation) |
| `ORDRSP` | Order response | Order status update |
| `DESADV` | Delivery/shipment | Fulfillment records |
| `INVOIC` | Invoice | Invoice custom object |
| `WMMBXY` | Inventory movement | Inventory levels |

### BAPI/RFC Integration (Real-Time)

BAPIs (Business Application Programming Interfaces) enable synchronous calls into SAP.

```
Salesforce Apex          MuleSoft SAP Connector       SAP ERP
┌──────────────┐  HTTP  ┌──────────────────────┐ RFC ┌──────────────┐
│ CartPricing  │──────▸ │ BAPI_PRICE_          │────▸│ Pricing      │
│ Extension    │◂────── │ GETDETAIL            │◂────│ Engine       │
│              │  JSON  │                      │     │              │
└──────────────┘        └──────────────────────┘     └──────────────┘
```

**Key BAPIs for B2B Commerce:**

| BAPI | Purpose | Integration Use |
|---|---|---|
| `BAPI_MATERIAL_GETLIST` | Search materials | Product search validation |
| `BAPI_MATERIAL_GET_DETAIL` | Material details | Product detail enrichment |
| `BAPI_SALESORDER_CREATEFROMDAT2` | Create sales order | Order push |
| `BAPI_SALESORDER_GETSTATUS` | Order status | Order status sync |
| `BAPI_PRICING_GETDETAIL` | Pricing conditions | Real-time price lookup |
| `ATP_CHECK` / `BAPI_MATERIAL_AVAILABILITY` | Stock check | Inventory validation |

### SAP Integration via MuleSoft

MuleSoft provides a certified SAP Connector supporting RFC, BAPI, and IDoc:

```
MuleSoft Flow:
  Listener (HTTP / Scheduler / SAP IDoc)
    → SAP Connector (BAPI call or IDoc parse)
    → DataWeave transformation (SAP → Canonical → Salesforce)
    → Salesforce Connector (upsert / create / Bulk API)
    → Error handler → Dead letter queue
```

### Direct SAP Integration (Without Middleware)

For lightweight integrations, SAP Cloud Platform Integration (CPI) or SAP BTP can
call Salesforce REST APIs directly:

- SAP CPI iFlow → HTTP adapter → Salesforce REST API (with OAuth 2.0)
- Requires Salesforce Connected App for auth
- Use Named Credentials on the Salesforce side for outbound calls to SAP OData

---

## Oracle EBS / Fusion Integration

### Oracle EBS (On-Premise)

```
Oracle EBS                Middleware               Salesforce
┌──────────┐   SOA/    ┌──────────────┐  REST   ┌──────────────┐
│ Item     │  SOAP   ▸ │  MuleSoft /  │───────▸ │  Product2    │
│ Master   │◂─────────│  Oracle IC   │◂───────│  Order       │
│ Orders   │           │              │         │              │
└──────────┘           └──────────────┘         └──────────────┘
```

**Key Oracle EBS Interfaces:**

| Interface | Direction | Salesforce Object |
|---|---|---|
| Item Master (INV) | Inbound | Product2 |
| Price Lists (QP) | Inbound | PricebookEntry |
| On-Hand Quantities (INV) | Inbound | Inventory custom object |
| Sales Orders (ONT) | Outbound | Order → Oracle Order |
| Invoices (AR) | Inbound | Invoice custom object |

### Oracle Fusion Cloud

Oracle Fusion provides REST APIs that simplify integration:

```
Salesforce → Named Credential → Oracle Fusion REST API
  POST /fscmRestApi/resources/latest/salesOrders
  GET  /fscmRestApi/resources/latest/itemsV2?q=ItemNumber='{sku}'
```

- Use Oracle Fusion REST API v2 for items, orders, and pricing
- Authenticate via OAuth 2.0 or Basic Auth through Named Credentials
- Batch operations via Oracle Fusion Bulk Import/Export

---

## NetSuite Integration

### SuiteTalk (SOAP) API

NetSuite's SuiteTalk SOAP API is the traditional integration method:

```apex
public class NetSuiteOrderService {
    private static final String NAMED_CRED = 'callout:NetSuite_SuiteTalk';

    public static HttpResponse createSalesOrder(Order sfOrder) {
        String soapBody = buildSalesOrderXml(sfOrder);

        HttpRequest req = new HttpRequest();
        req.setEndpoint(NAMED_CRED);
        req.setMethod('POST');
        req.setHeader('Content-Type', 'text/xml; charset=utf-8');
        req.setHeader('SOAPAction', 'add');
        req.setBody(soapBody);
        req.setTimeout(60000);

        Http http = new Http();
        return http.send(req);
    }
}
```

### RESTlet Integration (Recommended)

RESTlets are custom NetSuite scripts that expose REST endpoints:

```
Salesforce                              NetSuite
┌──────────────┐    HTTPS/JSON     ┌──────────────────┐
│ Apex HTTP    │──────────────────▸│ RESTlet Script   │
│ Callout      │◂──────────────────│ (SuiteScript 2.x)│
│              │  Named Credential │                  │
└──────────────┘  + Token-Based    └──────────────────┘
                    Auth (TBA)
```

**NetSuite Authentication:** Use Token-Based Authentication (TBA) configured
via Named Credentials with OAuth 1.0 header generation.

### SuiteQL for Data Queries

NetSuite supports SuiteQL (SQL-like) for querying records via REST:

```
POST /services/rest/query/v1/suiteql
Body: { "q": "SELECT id, itemid, displayname FROM item WHERE isinactive = 'F'" }
```

---

## Microsoft Dynamics 365 Integration

### Dynamics 365 Finance & Operations

```
Salesforce                      Dynamics 365 F&O
┌──────────────┐   OData v4   ┌──────────────────┐
│ Apex HTTP    │─────────────▸│ Data Entities    │
│ Callout      │◂─────────────│ (REST)           │
│              │  Named Cred  │                  │
└──────────────┘  + OAuth 2.0 └──────────────────┘
```

**Key Dynamics 365 Data Entities:**

| Entity | Use |
|---|---|
| `ReleasedProductsV2` | Product master sync |
| `SalesOrderHeadersV2` | Order creation |
| `SalesOrderLinesV2` | Order line items |
| `InventItemPrices` | Price sync |
| `InventOnHandEntities` | Inventory levels |

### Dynamics 365 Business Central

Business Central provides REST APIs with OData v4:

```
Base URL: https://{tenant}.api.businesscentral.dynamics.com/v2.0/{env}/api/v2.0
Endpoints:
  /companies({id})/items          → Product sync
  /companies({id})/salesOrders    → Order push
  /companies({id})/customers      → Account sync
```

---

## Common Sync Scenarios

### Product Master Sync

```
ERP (source of truth)
  │
  ▼
Middleware (transform + validate)
  │
  ▼ Upsert via ExternalId
Product2
  │
  ├── ProductCategoryProduct (category mapping)
  ├── PricebookEntry (pricing)
  ├── ProductMedia (images)
  └── CommerceEntitlementProduct (visibility)
```

**Apex Upsert Pattern:**

```apex
public class ProductSyncService {
    public static void upsertProducts(List<Product2> products) {
        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.UPSERTABLE, products
        );
        List<Database.UpsertResult> results = Database.upsert(
            decision.getRecords(),
            Product2.StockKeepingUnit,
            false
        );
        logResults(results);
    }

    private static void logResults(List<Database.UpsertResult> results) {
        List<Integration_Log__c> logs = new List<Integration_Log__c>();
        for (Integer i = 0; i < results.size(); i++) {
            if (!results[i].isSuccess()) {
                logs.add(new Integration_Log__c(
                    Object_Type__c = 'Product2',
                    Status__c = 'Failed',
                    Error_Message__c = results[i].getErrors()[0].getMessage(),
                    Timestamp__c = Datetime.now()
                ));
            }
        }
        if (!logs.isEmpty()) {
            insert logs;
        }
    }
}
```

### Inventory Level Sync

```apex
public class InventorySyncService {
    @future(callout=true)
    public static void syncInventoryFromERP(Set<String> skus) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:ERP_Inventory/api/stock?skus=' +
            String.join(new List<String>(skus), ','));
        req.setMethod('GET');
        req.setTimeout(30000);

        Http http = new Http();
        HttpResponse res = http.send(req);

        if (res.getStatusCode() == 200) {
            List<Object> stockData = (List<Object>) JSON.deserializeUntyped(res.getBody());
            updateInventoryRecords(stockData);
        }
    }

    private static void updateInventoryRecords(List<Object> stockData) {
        // Map ERP response to Salesforce inventory records and upsert
    }
}
```

---

## Data Mapping Templates

### SAP Material → Salesforce Product2

| SAP Field | SAP Table | Salesforce Field | Transform |
|---|---|---|---|
| `MATNR` | MARA | `StockKeepingUnit` | Remove leading zeros |
| `MAKTX` | MAKT | `Name` | Direct |
| `MEINS` | MARA | `QuantityUnitOfMeasure` | Map ISO UOM code |
| `MTART` | MARA | `Family` | Map material type → family picklist |
| `MSTAE` | MARA | `IsActive` | `MSTAE != '02'` (blocked) |
| `NTGEW` | MARA | `Weight__c` | Direct (decimal) |
| `SPART` | MARA | `Division__c` | Map division code |

### NetSuite Item → Salesforce Product2

| NetSuite Field | Salesforce Field | Transform |
|---|---|---|
| `itemId` | `StockKeepingUnit` | Direct |
| `displayName` | `Name` | Direct |
| `salesDescription` | `Description` | Direct |
| `isInactive` | `IsActive` | Invert boolean |
| `basePrice` | Standard PricebookEntry `UnitPrice` | Direct |
| `weight` | `Weight__c` | Direct |
| `upcCode` | `UPC_Code__c` | Direct |

---

## Conflict Resolution Strategies

### Master Data Ownership

| Object | Source of Truth | Conflict Rule |
|---|---|---|
| Product master | ERP | ERP always wins; Salesforce is read replica |
| Pricing | ERP or Salesforce | Per-customer: ERP contract price overrides |
| Inventory | ERP/WMS | ERP always wins; Salesforce caches |
| Orders | Salesforce (origin) | Salesforce creates; ERP confirms/rejects |
| Accounts/Contacts | Salesforce (CRM) | Salesforce wins; sync name/address to ERP |

### Last-Writer-Wins with Timestamps

```apex
if (erpRecord.lastModified > sfRecord.Last_Synced__c) {
    // ERP has newer data — update Salesforce
} else {
    // Salesforce has newer data — skip or flag for review
}
```

### Conflict Detection Queue

Create a `Sync_Conflict__c` custom object to log conflicts for manual review:

| Field | Type | Purpose |
|---|---|---|
| `Object_Type__c` | Text | Product2, Order, etc. |
| `Record_Id__c` | Text | Salesforce record ID |
| `External_Id__c` | Text | ERP record ID |
| `Field_Name__c` | Text | Conflicting field |
| `SF_Value__c` | Text | Current Salesforce value |
| `ERP_Value__c` | Text | Incoming ERP value |
| `Resolution__c` | Picklist | Pending, ERP Wins, SF Wins, Manual |

---

## Error Handling and Dead-Letter Queue

### Integration Log Object

```
Integration_Log__c
 ├── Object_Type__c (Text)        — e.g., Product2, Order
 ├── Operation__c (Picklist)      — Create, Update, Delete, Upsert
 ├── Direction__c (Picklist)      — Inbound, Outbound
 ├── Status__c (Picklist)         — Success, Failed, Retrying, Dead
 ├── Error_Message__c (Long Text) — Full error details
 ├── Payload__c (Long Text)       — Request/response body (sanitized)
 ├── External_Id__c (Text)        — ERP record identifier
 ├── Retry_Count__c (Number)      — Times retried
 ├── Timestamp__c (DateTime)      — When the operation occurred
 └── Correlation_Id__c (Text)     — Trace ID across systems
```

### Retry and Circuit Breaker Pattern

```apex
public class IntegrationRetryService implements Queueable, Database.AllowsCallouts {
    private Integration_Log__c logRecord;
    private Integer maxRetries = 3;

    public IntegrationRetryService(Integration_Log__c log) {
        this.logRecord = log;
    }

    public void execute(QueueableContext ctx) {
        if (logRecord.Retry_Count__c >= maxRetries) {
            logRecord.Status__c = 'Dead';
            update logRecord;
            return;
        }

        try {
            // Re-attempt the integration call using logRecord.Payload__c
            HttpResponse res = makeCallout(logRecord.Payload__c);
            if (res.getStatusCode() >= 200 && res.getStatusCode() < 300) {
                logRecord.Status__c = 'Success';
            } else {
                throw new CalloutException('HTTP ' + res.getStatusCode());
            }
        } catch (Exception e) {
            logRecord.Retry_Count__c += 1;
            logRecord.Status__c = 'Retrying';
            logRecord.Error_Message__c = e.getMessage();
            if (logRecord.Retry_Count__c < maxRetries) {
                System.enqueueJob(new IntegrationRetryService(logRecord));
            } else {
                logRecord.Status__c = 'Dead';
            }
        }
        update logRecord;
    }

    private HttpResponse makeCallout(String payload) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:ERP_System/api/orders');
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setBody(payload);
        req.setTimeout(60000);
        return new Http().send(req);
    }
}
```

### Circuit Breaker Using Custom Metadata

```apex
public class CircuitBreaker {
    public static Boolean isOpen(String integrationName) {
        Integration_Circuit__mdt circuit = Integration_Circuit__mdt.getInstance(integrationName);
        if (circuit == null) return false;

        Integer recentFailures = [
            SELECT COUNT()
            FROM Integration_Log__c
            WHERE Direction__c = 'Outbound'
              AND Status__c = 'Failed'
              AND Timestamp__c >= :Datetime.now().addMinutes(-circuit.Window_Minutes__c.intValue())
            WITH SECURITY_ENFORCED
        ];

        return recentFailures >= circuit.Failure_Threshold__c;
    }
}
```

---

## Integration Monitoring and Alerting

### Key Metrics to Track

| Metric | Source | Alert Threshold |
|---|---|---|
| Sync failure rate | `Integration_Log__c` | > 5% failure rate |
| Dead-letter queue depth | `Integration_Log__c` WHERE Status = Dead | > 0 records |
| Average callout latency | Custom logging | > 10 seconds |
| Daily sync volume | `Integration_Log__c` count | Deviation > 20% from baseline |
| Circuit breaker open | `Integration_Circuit__mdt` state | Any circuit open |

### Monitoring Dashboard SOQL

```sql
-- Failed integrations in last 24 hours
SELECT Object_Type__c, COUNT(Id) failCount
FROM Integration_Log__c
WHERE Status__c = 'Failed'
  AND Timestamp__c >= LAST_N_DAYS:1
WITH SECURITY_ENFORCED
GROUP BY Object_Type__c

-- Dead-letter queue items needing attention
SELECT Id, Object_Type__c, External_Id__c, Error_Message__c, Retry_Count__c
FROM Integration_Log__c
WHERE Status__c = 'Dead'
WITH SECURITY_ENFORCED
ORDER BY Timestamp__c DESC
LIMIT 50
```

### Flow-Based Alerting

Create a scheduled Flow that queries `Integration_Log__c` for dead-letter items
and sends email alerts to the integration admin team when the count exceeds zero.
