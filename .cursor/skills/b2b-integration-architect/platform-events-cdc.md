# Platform Events and Change Data Capture for B2B Commerce

## Platform Event Definition

Platform Events use the `__e` suffix and are defined like custom objects but
behave as publish-subscribe messages on the Salesforce event bus.

### Creating a Platform Event

**Setup UI:** Setup → Platform Events → New Platform Event

**Metadata API (XML):**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<CustomObject xmlns="http://soap.sforce.com/2006/04/metadata">
    <label>Order Sync Event</label>
    <pluralLabel>Order Sync Events</pluralLabel>
    <publishBehavior>PublishAfterCommit</publishBehavior>
    <fields>
        <fullName>Order_Id__c</fullName>
        <label>Order Id</label>
        <length>18</length>
        <type>Text</type>
    </fields>
    <fields>
        <fullName>Action__c</fullName>
        <label>Action</label>
        <length>20</length>
        <type>Text</type>
    </fields>
    <fields>
        <fullName>Payload__c</fullName>
        <label>Payload</label>
        <length>131072</length>
        <type>LongTextArea</type>
        <visibleLines>5</visibleLines>
    </fields>
    <fields>
        <fullName>Correlation_Id__c</fullName>
        <label>Correlation Id</label>
        <length>100</length>
        <type>Text</type>
    </fields>
</CustomObject>
```

### Publish Behavior Options

| Behavior | Description | Use When |
|---|---|---|
| `PublishAfterCommit` | Event published after DML transaction commits | Default; ensures data consistency |
| `PublishImmediately` | Event published regardless of transaction outcome | Fire-and-forget; logging/notifications |

### Field Types Supported

Platform Event fields support: Text, Number, Date, DateTime, Checkbox, and
LongTextArea. They do **not** support: Lookup, Master-Detail, Formula, Roll-Up
Summary, or Picklist.

---

## Publishing Platform Events from Apex

### Single Event

```apex
Order_Sync__e event = new Order_Sync__e(
    Order_Id__c = orderId,
    Action__c = 'CREATE',
    Payload__c = JSON.serialize(orderData),
    Correlation_Id__c = generateCorrelationId()
);

Database.SaveResult sr = EventBus.publish(event);
if (!sr.isSuccess()) {
    for (Database.Error err : sr.getErrors()) {
        System.debug(LoggingLevel.ERROR,
            'Event publish failed: ' + err.getStatusCode() + ' - ' + err.getMessage()
        );
    }
}
```

### Bulk Publishing

```apex
List<Order_Sync__e> events = new List<Order_Sync__e>();
for (Order ord : orders) {
    events.add(new Order_Sync__e(
        Order_Id__c = ord.Id,
        Action__c = 'CREATE',
        Payload__c = JSON.serialize(buildOrderPayload(ord)),
        Correlation_Id__c = generateCorrelationId()
    ));
}

List<Database.SaveResult> results = EventBus.publish(events);
for (Integer i = 0; i < results.size(); i++) {
    if (!results[i].isSuccess()) {
        // Log individual failures
    }
}
```

### Publishing Limits

| Limit | Value |
|---|---|
| Events per `EventBus.publish()` call | No hard limit (DML row limit applies) |
| Events per transaction | Counted against DML rows limit (10,000) |
| Event payload max size | 1 MB per event |
| Events per hour (standard) | 150,000 (varies by edition) |

---

## Subscribing to Platform Events from Apex Triggers

### Apex Trigger Subscription

```apex
trigger OrderSyncEventTrigger on Order_Sync__e (after insert) {
    List<Order_Sync__e> events = Trigger.new;

    for (Order_Sync__e event : events) {
        try {
            processOrderEvent(event);
        } catch (Exception e) {
            // Retry strategy: set replay checkpoint before the failed event
            // so it can be redelivered
            logEventProcessingError(event, e);
        }
    }
}
```

### Setting Replay Checkpoints

Use `EventBus.TriggerContext` to manage event processing:

```apex
trigger OrderSyncEventTrigger on Order_Sync__e (after insert) {
    for (Order_Sync__e event : Trigger.new) {
        try {
            processOrderEvent(event);
        } catch (Exception e) {
            // Set the replay ID to the last successfully processed event
            // Failed events will be retried from this point
            EventBus.TriggerContext.currentContext().setResumeCheckpoint(
                event.ReplayId
            );
            break;
        }
    }
}
```

### Trigger Behavior Notes

- Platform Event triggers run under the Automated Process user
- They execute asynchronously from the publishing transaction
- Governor limits apply per trigger execution batch (up to 2,000 events per batch)
- If unhandled exceptions occur, the trigger retries up to 9 times with
  exponential backoff (10s, 20s, 40s, ...)
- After all retries exhausted, events are dropped — implement dead-letter logging

---

## Subscribing from Flows

### Platform Event-Triggered Flow

1. **New Flow:** Record-Triggered Flow → Platform Event
2. **Object:** Select the Platform Event (e.g., `Order_Sync__e`)
3. **Trigger:** "A platform event message is received"
4. **Add Actions:**
   - Get Records (query related data)
   - Decision (route by Action__c field)
   - Create/Update Records
   - Send Email / Custom Notification
   - Invoke Apex (for complex logic)

### Flow Best Practices for Platform Events

- Use a Decision element to route by event action type (CREATE, UPDATE, DELETE)
- Avoid SOQL queries inside loops — batch process where possible
- Use fault paths to handle errors and create Integration_Log__c records
- Set the Flow to run in System Context if processing integration data

---

## Subscribing from LWC via empApi

### LWC Component for Real-Time Event Listening

```javascript
import { LightningElement, api } from 'lwc';
import { subscribe, unsubscribe, onError, setDebugFlag } from 'lightning/empApi';

export default class OrderStatusListener extends LightningElement {
    @api recordId;
    subscription = {};
    channelName = '/event/Order_Status_Update__e';

    connectedCallback() {
        this.handleSubscribe();
        this.registerErrorListener();
    }

    disconnectedCallback() {
        this.handleUnsubscribe();
    }

    handleSubscribe() {
        const messageCallback = (response) => {
            const eventData = response.data.payload;
            if (eventData.Order_Id__c === this.recordId) {
                this.handleStatusUpdate(eventData);
            }
        };

        subscribe(this.channelName, -1, messageCallback).then((response) => {
            this.subscription = response;
        });
    }

    handleUnsubscribe() {
        unsubscribe(this.subscription, (response) => {
            // Unsubscribed successfully
        });
    }

    handleStatusUpdate(eventData) {
        this.dispatchEvent(new CustomEvent('statuschange', {
            detail: {
                orderId: eventData.Order_Id__c,
                newStatus: eventData.New_Status__c,
                message: eventData.Message__c
            }
        }));
    }

    registerErrorListener() {
        onError((error) => {
            console.error('empApi error: ', JSON.stringify(error));
        });
    }
}
```

### empApi Channel Names

| Event Type | Channel Format |
|---|---|
| Platform Event | `/event/MyEvent__e` |
| Change Data Capture | `/data/MyObject__ChangeEvent` |
| Standard CDC | `/data/AccountChangeEvent` |
| Generic Event (legacy) | `/u/events/MyChannel` |

### empApi Subscribe Parameters

| Parameter | Description |
|---|---|
| `channel` | The event channel name |
| `replayId` | `-1` = new events only, `-2` = all retained events, or specific replay ID |
| `callback` | Function called when event received |

---

## Change Data Capture (CDC)

### Enabling CDC

**Setup → Change Data Capture → Select Objects:**

B2B Commerce objects commonly enabled for CDC:

| Object | Change Event Name | Use Case |
|---|---|---|
| `Order` | `OrderChangeEvent` | Sync order changes to ERP |
| `OrderItem` | `OrderItemChangeEvent` | Sync line item changes |
| `Product2` | `Product2ChangeEvent` | Sync product updates to PIM |
| `Account` | `AccountChangeEvent` | Sync account updates to ERP |
| `Contact` | `ContactChangeEvent` | Sync contact updates |
| Custom objects | `MyObject__ChangeEvent` | Custom sync scenarios |

### CDC Event Structure

```json
{
    "data": {
        "schema": "...",
        "payload": {
            "ChangeEventHeader": {
                "entityName": "Order",
                "recordIds": ["801xx0000001234AAA"],
                "changeType": "UPDATE",
                "changedFields": ["Status", "TotalAmount"],
                "changeOrigin": "com/salesforce/api/soap/62.0",
                "transactionKey": "abc-123",
                "sequenceNumber": 1,
                "commitTimestamp": 1710849600000,
                "commitUser": "005xx000000xxxAAA",
                "commitNumber": 12345
            },
            "Status": "Activated",
            "TotalAmount": 1500.00
        }
    },
    "channel": "/data/OrderChangeEvent"
}
```

### CDC Change Types

| Change Type | Meaning |
|---|---|
| `CREATE` | New record inserted |
| `UPDATE` | Fields modified (only changed fields in payload) |
| `DELETE` | Record deleted |
| `UNDELETE` | Record restored from recycle bin |
| `GAP_CREATE` / `GAP_UPDATE` / `GAP_DELETE` | Gap events (see replay section) |

---

## CDC Subscription and Processing

### Apex Trigger on Change Event

```apex
trigger OrderChangeEventTrigger on OrderChangeEvent (after insert) {
    List<OrderChangeEvent> events = Trigger.new;

    for (OrderChangeEvent event : events) {
        EventBus.ChangeEventHeader header = event.ChangeEventHeader;
        String changeType = header.getChangeType();
        List<String> recordIds = header.getRecordIds();

        if (changeType == 'UPDATE' && header.getChangedFields().contains('Status')) {
            String newStatus = event.Status;
            if (newStatus == 'Activated') {
                for (String recordId : recordIds) {
                    publishOrderToERP(recordId);
                }
            }
        }
    }
}

private void publishOrderToERP(String orderId) {
    Order_Sync__e syncEvent = new Order_Sync__e(
        Order_Id__c = orderId,
        Action__c = 'CREATE'
    );
    EventBus.publish(syncEvent);
}
```

### CDC Processing Best Practices

- Only subscribe to objects that truly need external sync
- Filter on `changedFields` to avoid processing irrelevant updates
- Use `changeOrigin` to skip changes made by the integration user itself (prevent loops)
- Handle `GAP_*` events by re-querying the full record state
- Batch related changes using `transactionKey` for atomicity

---

## Event Replay and Gap Detection

### Replay ID Concepts

| Replay ID | Behavior |
|---|---|
| `-1` | Receive only new events after subscription |
| `-2` | Receive all stored events (up to 72 hours retention) |
| Specific ID | Resume from a known point |

### Event Retention

| Event Type | Retention |
|---|---|
| Standard Platform Events | 72 hours (3 days) |
| High-Volume Platform Events | 72 hours |
| Change Data Capture events | 72 hours |

### Gap Detection

Gaps occur when the event bus cannot deliver events in sequence. Gap events
have change types prefixed with `GAP_`:

```apex
trigger OrderChangeEventTrigger on OrderChangeEvent (after insert) {
    for (OrderChangeEvent event : Trigger.new) {
        String changeType = event.ChangeEventHeader.getChangeType();

        if (changeType.startsWith('GAP_')) {
            // Gap detected — re-query the full record state
            List<String> recordIds = event.ChangeEventHeader.getRecordIds();
            handleGapRecovery(recordIds);
        } else {
            processNormalChange(event);
        }
    }
}

private void handleGapRecovery(List<String> recordIds) {
    List<Order> orders = [
        SELECT Id, Status, TotalAmount, AccountId
        FROM Order
        WHERE Id IN :recordIds
        WITH SECURITY_ENFORCED
    ];
    // Re-sync full state to downstream systems
}
```

### Storing Replay Position

```apex
public class ReplayPositionStore {
    public static void savePosition(String channel, String replayId) {
        Event_Replay_Position__c pos = new Event_Replay_Position__c(
            Channel__c = channel,
            Replay_Id__c = replayId,
            Updated_At__c = Datetime.now()
        );
        upsert pos Channel__c;
    }

    public static String getLastPosition(String channel) {
        List<Event_Replay_Position__c> positions = [
            SELECT Replay_Id__c
            FROM Event_Replay_Position__c
            WHERE Channel__c = :channel
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];
        return positions.isEmpty() ? '-1' : positions[0].Replay_Id__c;
    }
}
```

---

## High-Volume Platform Events (HVPE)

### Standard vs High-Volume

| Feature | Standard Platform Events | High-Volume Platform Events |
|---|---|---|
| Delivery | CometD (Streaming API) | Pub/Sub API (gRPC) |
| Throughput | 150,000 events/hour | Millions of events/hour |
| Retention | 72 hours | 72 hours |
| Subscriber type | Apex trigger, Flow, empApi, CometD | Apex trigger, Flow, Pub/Sub API |
| Publish method | `EventBus.publish()` | `EventBus.publish()` |
| Ordering | Best effort | Per-partition ordering |

### Enabling HVPE

Set `publishBehavior` to `PublishAfterCommit` or `PublishImmediately` — HVPE is
automatically used when the event volume warrants it (platform-managed).

For dedicated HVPE with guaranteed high throughput, contact Salesforce to enable
the High-Volume Platform Events add-on.

### HVPE Considerations

- External subscribers must use the **Pub/Sub API** (gRPC), not CometD
- Partition keys can be used for ordered delivery within a partition
- Monitor event delivery metrics in Setup → Platform Events → Usage

---

## Custom Notification Events for Real-Time UI Updates

### Pattern: Backend Process → UI Notification

```
Apex (backend process completes)
  → Publish Platform Event (Order_Status_Update__e)
    → LWC subscribes via empApi
      → Toast notification / UI refresh
```

### Apex Publisher

```apex
public class OrderNotificationService {
    public static void notifyStatusChange(Id orderId, String newStatus, String message) {
        Order_Status_Update__e notification = new Order_Status_Update__e(
            Order_Id__c = orderId,
            New_Status__c = newStatus,
            Message__c = message
        );
        EventBus.publish(notification);
    }
}
```

### LWC Toast on Event

```javascript
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

handleStatusUpdate(eventData) {
    this.dispatchEvent(new ShowToastEvent({
        title: 'Order Updated',
        message: `Order status changed to ${eventData.New_Status__c}`,
        variant: 'success'
    }));
    // Refresh component data
    return refreshApex(this.wiredOrderResult);
}
```

---

## Pub/Sub API for External Subscribers (gRPC)

### Architecture

```
Salesforce Event Bus              External Subscriber
┌──────────────────┐   gRPC     ┌──────────────────────┐
│ Platform Events  │◂─────────▸│  Pub/Sub API Client  │
│ Change Data      │  (bidirect)│  (Java, Python, Go,  │
│ Capture events   │           │   Node.js, etc.)     │
└──────────────────┘           └──────────────────────┘
```

### Pub/Sub API Endpoint

```
Host:  api.pubsub.salesforce.com
Port:  7443
Proto: gRPC (HTTP/2)
Auth:  OAuth 2.0 access token + tenant ID (org ID)
```

### Python Pub/Sub API Client (Subscribing)

```python
import grpc
import pubsub_api_pb2 as pb2
import pubsub_api_pb2_grpc as pb2_grpc

def subscribe_to_events(access_token, instance_url, tenant_id, topic):
    channel = grpc.secure_channel(
        'api.pubsub.salesforce.com:7443',
        grpc.ssl_channel_credentials()
    )
    stub = pb2_grpc.PubSubStub(channel)

    metadata = (
        ('accesstoken', access_token),
        ('instanceurl', instance_url),
        ('tenantid', tenant_id),
    )

    def fetch_request_stream():
        while True:
            yield pb2.FetchRequest(
                topic_name=topic,
                replay_preset=pb2.ReplayPreset.LATEST,
                num_requested=100
            )

    for response in stub.Subscribe(fetch_request_stream(), metadata=metadata):
        for event in response.events:
            payload = deserialize_event(event, stub, metadata)
            process_event(payload)
```

### Pub/Sub API Topics

| Topic Format | Description |
|---|---|
| `/event/MyEvent__e` | Platform Event |
| `/data/OrderChangeEvent` | Change Data Capture |
| `/data/Product2ChangeEvent` | Standard object CDC |

### Pub/Sub API vs CometD

| Feature | Pub/Sub API | CometD (Legacy) |
|---|---|---|
| Protocol | gRPC (HTTP/2) | Long polling (HTTP/1.1) |
| Performance | High throughput | Limited throughput |
| Language support | Any gRPC-compatible language | JavaScript, Java |
| Event types | Platform Events, CDC | Platform Events, CDC, PushTopic |
| Binary payload | Avro schema | JSON |
| Bidirectional | Yes | No (subscribe only) |
| Recommended for | New integrations | Legacy compatibility only |

---

## Error Handling and Event Processing Guarantees

### Delivery Guarantees

| Component | Guarantee |
|---|---|
| `EventBus.publish()` | At-least-once within Salesforce |
| Apex trigger subscriber | At-least-once with retry (up to 9 retries) |
| Flow subscriber | At-least-once |
| empApi (LWC) | Best-effort (browser must be open) |
| Pub/Sub API | At-least-once with replay |
| CometD | At-least-once with replay |

### Implementing Exactly-Once Semantics

Since the platform guarantees at-least-once, implement idempotency in consumers:

```apex
trigger OrderSyncEventTrigger on Order_Sync__e (after insert) {
    Set<String> correlationIds = new Set<String>();
    for (Order_Sync__e event : Trigger.new) {
        correlationIds.add(event.Correlation_Id__c);
    }

    Set<String> alreadyProcessed = new Set<String>();
    for (Integration_Log__c log : [
        SELECT Correlation_Id__c FROM Integration_Log__c
        WHERE Correlation_Id__c IN :correlationIds
          AND Status__c = 'Success'
        WITH SECURITY_ENFORCED
    ]) {
        alreadyProcessed.add(log.Correlation_Id__c);
    }

    for (Order_Sync__e event : Trigger.new) {
        if (alreadyProcessed.contains(event.Correlation_Id__c)) {
            continue; // Skip already-processed events
        }

        try {
            processEvent(event);
            createSuccessLog(event);
        } catch (Exception e) {
            createErrorLog(event, e);
            EventBus.TriggerContext.currentContext().setResumeCheckpoint(
                event.ReplayId
            );
            break;
        }
    }
}
```

### Dead-Letter Logging for Events

```apex
private static void createErrorLog(Order_Sync__e event, Exception e) {
    Integration_Log__c log = new Integration_Log__c(
        Object_Type__c = 'Order',
        Operation__c = event.Action__c,
        Direction__c = 'Event',
        Status__c = 'Failed',
        Error_Message__c = e.getMessage(),
        Payload__c = event.Payload__c,
        Correlation_Id__c = event.Correlation_Id__c,
        Timestamp__c = Datetime.now()
    );
    insert log;
}
```

### Event Processing Architecture for B2B Commerce

```
┌─────────────────────────────────────────────────────────┐
│                    Salesforce Org                        │
│                                                         │
│  Order Created ──▸ Platform Event ──▸ Apex Trigger      │
│                    (Order_Sync__e)      │                │
│                                        ├── Queueable    │
│                                        │   (callout to  │
│                                        │    ERP)        │
│                                        │                │
│  Product Changed ──▸ CDC ──▸ Flow     │                │
│  (Product2ChangeEvent)   (notify PIM) │                │
│                                        │                │
│  ERP Status Update ──▸ @RestResource  │                │
│                         (inbound API)  │                │
│                         ├── Update     │                │
│                         │   Order      │                │
│                         └── Publish    │                │
│                             Platform   │                │
│                             Event      │                │
│                             (UI notify)│                │
│                                        ▼                │
│  LWC ◂── empApi ◂── Order_Status_Update__e             │
│  (real-time toast / refresh)                            │
└─────────────────────────────────────────────────────────┘
```

### Monitoring Event Delivery

```sql
-- Query EventBusSubscriber for subscriber status
SELECT Name, Position, Retries, LastError, Status, Topic, Type
FROM EventBusSubscriber
WHERE Topic = 'Order_Sync__e'

-- Check event publishing metrics
SELECT Name, Value
FROM PlatformEventUsageMetric
WHERE Name = 'Order_Sync__e'
  AND TimeFrame = 'Since_Last_Hour'
```

### Recommended Event Architecture for B2B Commerce

| Scenario | Event Type | Subscriber | Pattern |
|---|---|---|---|
| Order → ERP push | Platform Event | Apex trigger → Queueable | Async, retryable |
| Product updates → PIM | CDC (Product2) | Flow or Apex trigger | Event-driven |
| Price changes → cache invalidation | CDC (PricebookEntry) | Flow | Refresh cache |
| ERP status → Salesforce | Inbound REST API | N/A (direct update) | Synchronous |
| Status → UI notification | Platform Event | LWC empApi | Real-time push |
| Full catalog → ERP | Bulk API 2.0 | N/A (batch) | Scheduled batch |
