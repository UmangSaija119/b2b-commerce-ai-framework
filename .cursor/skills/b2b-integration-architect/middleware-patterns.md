# Middleware Integration Patterns for B2B Commerce

## MuleSoft Anypoint Platform

### Architecture Overview

```
Salesforce B2B Commerce         MuleSoft Anypoint          Backend Systems
┌──────────────────┐          ┌──────────────────┐       ┌──────────────┐
│  Platform Events │──CDC───▸ │  Experience API  │──────▸│  SAP ERP     │
│  REST API        │◂──────── │  Process API     │◂──────│  NetSuite    │
│  Bulk API 2.0    │          │  System API      │       │  WMS         │
│  Connect API     │          │  (3-tier)        │       │  PIM         │
└──────────────────┘          └──────────────────┘       └──────────────┘
```

### MuleSoft 3-Tier API Architecture

| Layer | Purpose | Example |
|---|---|---|
| **System API** | Direct connection to a single backend system | `sap-material-sapi` — reads materials from SAP |
| **Process API** | Orchestrates multiple system APIs, applies business logic | `product-sync-papi` — enriches SAP data, transforms to canonical |
| **Experience API** | Serves a specific channel or consumer | `sfdc-product-sync-eapi` — formats for Salesforce upsert |

### Salesforce Connector Configuration

MuleSoft provides a certified Salesforce Connector:

```xml
<!-- mule-app.xml — Salesforce Connector Config -->
<salesforce:config name="Salesforce_Config">
    <salesforce:oauth-jwt-connection
        consumerKey="${sfdc.consumerKey}"
        keyStorePath="${sfdc.keystore.path}"
        storePassword="${sfdc.keystore.password}"
        principal="${sfdc.username}"
        tokenEndpoint="https://login.salesforce.com/services/oauth2/token"
        audienceUrl="https://login.salesforce.com" />
</salesforce:config>
```

**Key Connector Operations for B2B Commerce:**

| Operation | Use Case |
|---|---|
| `Upsert` | Product sync, price sync (upsert on external ID) |
| `Create` | New records where upsert is not applicable |
| `Query` | Read data from Salesforce (SOQL) |
| `Bulk Upsert (v2)` | Large volume product/price sync |
| `Subscribe Topic/Channel` | Listen for Platform Events or CDC |
| `Replay Topic/Channel` | Re-process missed events from replay ID |

### MuleSoft DataWeave Transformation

Transform ERP format to Salesforce canonical:

```dataweave
%dw 2.0
output application/json
---
payload.materials map (mat) -> {
    Name: mat.description,
    StockKeepingUnit: mat.materialNumber replace /^0+/ with "",
    ProductCode: mat.materialNumber,
    IsActive: mat.status != "blocked",
    QuantityUnitOfMeasure: mat.baseUOM,
    Family: mat.materialType match {
        case "FERT" -> "Finished Goods"
        case "HALB" -> "Semi-Finished"
        case "ROH"  -> "Raw Material"
        else -> "Other"
    }
}
```

### Recommended MuleSoft Flow for Product Sync

```
Scheduler (every 4 hours)
  → HTTP Request: GET ERP products (delta by lastModified)
  → DataWeave: Transform to Salesforce Product2 format
  → Batch: Split into batches of 200
  → For Each batch:
      → Salesforce Connector: Upsert on StockKeepingUnit
      → On Error: Log to dead-letter queue, continue
  → Log sync summary to Integration_Log__c
```

---

## Dell Boomi Integration

### Architecture Overview

```
Salesforce                    Boomi AtomSphere            ERP / WMS
┌──────────┐  Connector  ┌────────────────────┐  Conn  ┌──────────┐
│ REST API │◂──────────▸ │  Boomi Process     │◂─────▸│ SAP      │
│ Bulk API │             │  ┌──────────────┐  │       │ Oracle   │
│ CDC      │             │  │ Map / Route  │  │       │ NetSuite │
└──────────┘             │  └──────────────┘  │       └──────────┘
                         └────────────────────┘
```

### Boomi Process Patterns

| Pattern | Description | Use Case |
|---|---|---|
| **Request/Reply** | Synchronous call-response | Real-time price check |
| **Publish/Subscribe** | Event-driven with queue | Order push, CDC events |
| **Batch** | Scheduled bulk data load | Nightly product sync |
| **Event-Driven** | Trigger on data change | Inventory updates |

### Boomi Salesforce Connector Setup

1. Create a Connected App in Salesforce (OAuth 2.0 JWT Bearer)
2. In Boomi, add a Salesforce connector with:
   - Authentication: OAuth 2.0
   - Action: Upsert / Query / Create / Update
   - Object Type: Product2, PricebookEntry, Order, etc.
3. Configure operation mappings with Boomi Map shape
4. Add error handling with Try/Catch shape

### Boomi Best Practices for B2B Commerce

- Use Boomi Flow Services for real-time lookups (pricing, inventory)
- Use Boomi Batch for nightly product and price syncs
- Enable Boomi Event Streams for CDC subscription
- Use Boomi Master Data Hub for cross-system ID resolution
- Configure Boomi Atom workers for parallel processing

---

## Workato Recipe Patterns

### Architecture

```
Salesforce                     Workato                      ERP
┌──────────┐   Trigger    ┌──────────────┐   Action    ┌──────────┐
│ New Order │──(webhook)─▸│   Recipe     │───(API)───▸ │ Create   │
│           │             │   ┌────────┐ │             │ Sales    │
│           │◂──(update)──│   │ Steps  │ │◂──(poll)────│ Order    │
└──────────┘              │   └────────┘ │             └──────────┘
                          └──────────────┘
```

### Common Recipe Triggers for B2B Commerce

| Trigger | Use Case |
|---|---|
| New/Updated Order in Salesforce | Order push to ERP |
| New Product in ERP (scheduled poll) | Product sync to Salesforce |
| Platform Event received | Real-time event processing |
| Scheduled trigger (cron) | Batch price/inventory sync |

### Recipe Pattern: Order Sync

```
Trigger: New Order in Salesforce (Status = Activated)
  → Step 1: Get Order with OrderItems (SOQL query)
  → Step 2: Transform to ERP order format (field mapping)
  → Step 3: Create Sales Order in ERP (API call)
  → Step 4: If success → Update Order.ExternalOrderId__c in Salesforce
  → Step 5: If error → Create Integration_Log__c with error details
  → Step 6: Send notification to integration team (Slack/email)
```

### Workato Best Practices

- Use Workato Lookup Tables for field value mapping (picklists, UOM codes)
- Enable Workato Recipe Lifecycle Management for dev/staging/prod promotion
- Use Workato Callable Recipes for shared logic (error logging, notifications)
- Configure retry policies on each action step
- Use Workato Secondary Connectors for multi-org Salesforce setups

---

## Informatica Cloud (IICS)

### Integration Patterns

| Pattern | Informatica Tool | B2B Commerce Use |
|---|---|---|
| Batch ETL | Cloud Data Integration (CDI) | Nightly product/price sync |
| Real-time sync | Cloud Application Integration (CAI) | Order push on create |
| Event-driven | Event-driven task in CAI | CDC event processing |
| Master data | Master Data Management (MDM) | Product golden record |
| API management | API Manager | Expose ERP data as managed APIs |

### Informatica Salesforce Connector

- Supports Bulk API 2.0 for large data volumes
- Native support for upsert on external ID fields
- Pre-built mappings for standard Salesforce objects
- Change Data Capture (CDC) support via streaming API listener

---

## Middleware-Less Direct Integration

### Named Credentials + Apex HTTP Callouts

For simple integrations, skip middleware entirely:

```apex
public class DirectERPCallout {
    private static final String NAMED_CRED = 'callout:ERP_REST_API';

    public static String getProductPrice(String sku) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint(NAMED_CRED + '/api/v2/pricing/' + EncodingUtil.urlEncode(sku, 'UTF-8'));
        req.setMethod('GET');
        req.setHeader('Accept', 'application/json');
        req.setTimeout(15000);

        Http http = new Http();
        HttpResponse res = http.send(req);

        if (res.getStatusCode() != 200) {
            throw new CalloutException('ERP pricing API returned HTTP ' + res.getStatusCode());
        }
        return res.getBody();
    }
}
```

### Named Credential Configuration

```
Named Credential: ERP_REST_API
  URL: https://erp.example.com
  Identity Type: Named Principal
  Authentication Protocol: OAuth 2.0
  Auth Provider: ERP_OAuth_Provider
  Scope: api.read api.write
  Generate Authorization Header: true
```

### When to Use Direct Integration

| Factor | Use Direct | Use Middleware |
|---|---|---|
| Number of target systems | 1–2 systems | 3+ systems |
| Data transformation complexity | Simple mapping | Complex transformations |
| Volume per transaction | < 1,000 records | > 1,000 records |
| Need for monitoring dashboard | Salesforce reports suffice | Dedicated monitoring needed |
| Error handling complexity | Simple retry | Complex routing/dead-letter |
| Team expertise | Strong Apex developers | Integration specialists available |
| Reuse across projects | One-off integration | Multi-project reuse |

---

## Message Queue Patterns

### Platform Events as Lightweight Queue

Platform Events act as a message bus within Salesforce:

```
Producer                  Platform Event Bus            Consumer
┌──────────────┐  publish ┌──────────────┐  subscribe ┌──────────────┐
│ Order Trigger│─────────▸│ Order_Sync   │──────────▸│ Queueable    │
│              │          │ __e          │           │ (callout)    │
└──────────────┘          └──────────────┘           └──────────────┘
```

See [platform-events-cdc.md](./platform-events-cdc.md) for full details.

### External Message Queue Integration

For enterprise-grade messaging, integrate with external queues:

| Queue System | Integration Method |
|---|---|
| AWS SQS / SNS | Named Credential + Apex HTTP |
| Azure Service Bus | Named Credential + Apex HTTP |
| Google Pub/Sub | Named Credential + Apex HTTP |
| Apache Kafka | MuleSoft Kafka Connector or Pub/Sub API bridge |
| RabbitMQ | Middleware connector (MuleSoft/Boomi) |

---

## Orchestration vs Choreography

### Orchestration (Centralized Control)

A central process (middleware flow) controls the sequence:

```
Middleware Orchestrator
  ├── Step 1: Create Order in ERP
  ├── Step 2: Reserve Inventory in WMS
  ├── Step 3: Calculate Shipping via TMS
  ├── Step 4: Update Salesforce Order status
  └── Step 5: Send confirmation email
```

**Use when:** Steps must execute in order, compensating transactions needed,
single team owns the flow.

### Choreography (Decentralized Events)

Each system reacts to events independently:

```
Order Created (Platform Event)
  ├── ERP Service listens → Creates sales order
  ├── WMS Service listens → Reserves inventory
  ├── TMS Service listens → Calculates shipping
  └── Notification Service listens → Sends email
```

**Use when:** Systems are independently deployable, loose coupling is critical,
multiple teams own different services.

### Decision Matrix

| Factor | Orchestration | Choreography |
|---|---|---|
| Coupling | Tighter (orchestrator knows all steps) | Looser (services are independent) |
| Visibility | Single flow to monitor | Distributed tracing needed |
| Error handling | Centralized compensation | Each service handles own errors |
| Scalability | Bottleneck at orchestrator | Scales independently |
| Complexity | Simpler for < 5 services | Better for > 5 services |

---

## Idempotency Patterns

### Why Idempotency Matters

Network failures, retries, and event replay can cause duplicate processing.
Every integration operation must be idempotent — executing it multiple times
must produce the same result as executing it once.

### Idempotency Key Pattern

```apex
public class IdempotentOrderSync {
    public static void processOrderEvent(Order_Sync__e event) {
        String idempotencyKey = event.Order_Id__c + '_' + event.Replay_Id__c;

        List<Integration_Log__c> existing = [
            SELECT Id FROM Integration_Log__c
            WHERE Correlation_Id__c = :idempotencyKey
              AND Status__c = 'Success'
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];

        if (!existing.isEmpty()) {
            return; // Already processed
        }

        // Process the event...
    }
}
```

### Upsert on External ID

The most reliable idempotency pattern for data sync:

```apex
Database.upsert(records, Product2.StockKeepingUnit, false);
```

- If record exists with matching `StockKeepingUnit` → update
- If no match → insert
- Safe to replay without creating duplicates

### Idempotency Checklist

- [ ] Every outbound call includes a unique idempotency key header
- [ ] Every inbound upsert uses an external ID field
- [ ] Event handlers check for prior successful processing before executing
- [ ] Database operations use `Database.upsert` instead of conditional insert/update
- [ ] External APIs accept and honor idempotency keys (e.g., `Idempotency-Key` header)

---

## Integration Monitoring, Alerting, and Dashboards

### Monitoring Architecture

```
Integration Logs               Dashboards & Alerts
┌──────────────┐             ┌──────────────────┐
│ Integration  │  Reports  ▸ │ Salesforce       │
│ _Log__c      │────────────│ Dashboard        │
│              │             │ (sync status,    │
│              │  Flow     ▸ │  error rates,    │
│              │────────────│  volume trends)  │
│              │             └──────────────────┘
│              │  Alerts   ▸  Email / Slack / PagerDuty
└──────────────┘
```

### Key Dashboard Components

| Component | Visualization | Data |
|---|---|---|
| Sync Success Rate | Gauge (target > 99%) | Success / Total × 100 |
| Error Trend | Line chart (7-day) | Daily failure count |
| Volume by Object | Bar chart | Records synced per object type |
| Dead Letter Queue | Table | Records with Status = Dead |
| Avg Callout Latency | Line chart | Custom timing logs |

### Middleware Monitoring

| Platform | Monitoring Tool |
|---|---|
| MuleSoft | Anypoint Monitoring, Titanium dashboards |
| Boomi | Boomi Dashboard, AtomSphere process reporting |
| Workato | Workato Dashboard, job history |
| Informatica | IICS Operational Insights |
| Direct (Apex) | Salesforce Reports on Integration_Log__c |

---

## Data Transformation and Canonical Model

### Transformation Strategy

```
Source System Format          Canonical Model           Target System Format
┌──────────────┐   Step 1   ┌──────────────┐  Step 2  ┌──────────────┐
│ SAP IDoc     │──────────▸│ Canonical    │────────▸ │ Salesforce   │
│ Oracle XML   │  Normalize │ JSON/Object  │  Map     │ sObject      │
│ NetSuite JSON│           │              │          │              │
└──────────────┘           └──────────────┘          └──────────────┘
```

Using a canonical model means:
- Adding a new source system requires only one new mapping (Source → Canonical)
- Adding a new target system requires only one new mapping (Canonical → Target)
- Without canonical: N sources × M targets = N×M mappings
- With canonical: N sources + M targets = N+M mappings

### Canonical Model Definition

See the canonical data model tables in [SKILL.md](./SKILL.md) for the standard
field definitions for Product, Price, Inventory, and Order objects.

### Transformation Best Practices

- Define the canonical model before building any integration
- Version the canonical model (v1, v2) and maintain backward compatibility
- Store field mappings in Custom Metadata (`Field_Mapping__mdt`) for runtime configurability
- Validate transformed data against required field rules before upserting
- Log transformation errors separately from transport errors
