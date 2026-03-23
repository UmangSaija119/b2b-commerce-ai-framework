---
name: b2b-flow-automation
description: Build Salesforce Flows for B2B Commerce automation including checkout flows, order processing, buyer onboarding, approval processes, and scheduled tasks. Use when creating flows for B2B Commerce, customizing checkout with Flow Builder, or building approval processes.
---

# B2B Commerce Flow Automation Skill

## Flow Types for B2B Commerce

Salesforce Flow Builder supports several flow types, each suited to different B2B automation needs:

```
Flow Types in B2B Commerce
├── Screen Flow
│    └── Interactive, embedded in Experience Builder pages
│    └── Self-service: returns, support requests, account updates
│    └── Guided selling, product configuration
│
├── Record-Triggered Flow
│    └── Fires on DML events (create, update, delete)
│    └── Before-save (fast, no DML limits for same record)
│    └── After-save (cross-object updates, callouts via async)
│    └── Objects: Order, WebCart, CartItem, Account, Case
│
├── Scheduled Flow (Schedule-Triggered)
│    └── Runs on a schedule against a batch of records
│    └── Cart cleanup, price sync, report generation
│    └── Hourly, daily, weekly cadence
│
├── Autolaunched Flow (No Trigger)
│    └── Invoked from Apex, REST API, other flows, or Process Builder
│    └── Utility subflows, integration orchestration
│    └── No UI — purely logic
│
└── Checkout Flow
     └── Special commerce flow type for B2B/B2B2C checkout
     └── Built-in steps: shipping, payment, order summary
     └── Extensible with custom Flow components
```

### Commerce Checkout Flow Architecture

The B2B Commerce checkout is a multi-step flow managed by the platform:

```
Checkout Flow (WebStore)
 ├── Step 1: Shipping Address
 │    └── CartDeliveryGroup.DeliverToAddress
 ├── Step 2: Shipping Method
 │    └── CartDeliveryGroupMethod selection
 │    └── Custom shipping calculator integration
 ├── Step 3: Payment
 │    └── Payment gateway or Purchase Order
 │    └── Custom payment component (LWC)
 ├── Step 4: Order Review
 │    └── Cart summary, promotions, totals
 │    └── Custom validation logic
 └── Step 5: Place Order
      └── Cart-to-Order conversion
      └── OrderSummary creation
      └── Post-checkout automation triggers
```

### Commerce-Specific Flow Templates

Salesforce provides several out-of-the-box flow templates for B2B Commerce:

| Template | Type | Purpose |
|---|---|---|
| Checkout Flow | Checkout | Multi-step checkout process |
| Cart Calculation | Autolaunched | Pricing, tax, shipping calculations |
| Inventory Check | Autolaunched | Real-time stock validation during checkout |
| Order Confirmation | Record-Triggered | Post-order notifications and processing |
| Buyer Registration | Screen | New buyer account self-registration |
| Reorder | Screen | Clone previous order into new cart |

### B2B Commerce Objects Commonly Used in Flows

| Object | Common Triggers / Actions |
|---|---|
| `WebCart` | Cart creation, status change, abandonment |
| `CartItem` | Item added, quantity change, removal |
| `Order` | Status transitions, approval submission |
| `OrderItem` | Line-level fulfillment tracking |
| `Account` | Buyer onboarding, profile updates |
| `CartDeliveryGroup` | Shipping address validation |
| `CartDeliveryGroupMethod` | Shipping method assignment |
| `Case` | Return requests, support tickets |
| `BuyerGroupMember` | Entitlement changes, group assignment |

## Flow vs Apex Decision Guide

Use this decision tree to determine whether Flow or Apex is the right tool:

```
Is there a UI involved?
├── YES → Screen Flow (embed in Experience Builder)
│    Unless: complex UI logic → LWC + Apex controller
└── NO → Is it triggered by a record change?
     ├── YES → Record-Triggered Flow
     │    Unless: complex cross-object logic or >50k records → Apex trigger
     └── NO → Is it scheduled?
          ├── YES → Scheduled Flow
          │    Unless: >250k records per batch → Scheduled Apex
          └── NO → Is it called from code or API?
               ├── YES → Autolaunched Flow (subflow)
               │    Unless: heavy computation or callouts → Apex
               └── NO → Is it an approval process?
                    ├── YES → Approval Process + Flow hybrid
                    └── NO → Evaluate case-by-case
```

### When to Choose Flow

| Scenario | Why Flow |
|---|---|
| Simple field updates on record change | No code deployment needed |
| Email/notification on status change | Declarative email actions |
| Guided buyer onboarding wizard | Screen Flow in Experience Builder |
| Scheduled cart cleanup | No Apex scheduling boilerplate |
| Simple approval routing | Declarative approval + flow actions |
| Admin-maintainable business rules | Admins can modify without deployment |

### When to Choose Apex

| Scenario | Why Apex |
|---|---|
| Complex pricing calculations | Performance, math precision |
| External API callouts (ERP, tax, shipping) | Named Credentials, error handling |
| Bulk data processing (>50k records) | Governor limit control |
| Custom checkout extensions | Commerce extension point interfaces |
| Complex approval routing logic | Dynamic approver resolution |
| Transaction control (savepoints, rollback) | Full DML control |
| Reusable across multiple automation types | Shared service classes |

### Hybrid Patterns

Many B2B implementations combine Flow and Apex:

```
Screen Flow (UI)
 └── Invokes Apex Action (complex logic)
      └── Returns result to Flow (decision routing)

Record-Triggered Flow (event)
 └── Calls Autolaunched Subflow (reusable logic)
      └── Invokes Apex Action (callout / bulk processing)

Checkout Flow (commerce)
 └── Custom LWC component (UI)
      └── Apex controller (validation / integration)
```

## Quick Setup Checklist

### Minimum Viable Flow Automation

- [ ] Identify the automation need (checkout, order processing, onboarding, approval)
- [ ] Choose the correct flow type (screen, record-triggered, scheduled, autolaunched)
- [ ] Build the flow in Flow Builder with proper error handling
- [ ] Add fault connectors for every action element
- [ ] Test in sandbox with B2B buyer user profile
- [ ] Verify CRUD/FLS compliance (flow runs in user context by default)
- [ ] Activate the flow and monitor via Flow Debug Logs

### Advanced Flow Automation

- [ ] Build reusable subflows for common B2B patterns
- [ ] Implement Apex invocable actions for complex logic
- [ ] Add custom LWC flow components for buyer-facing screens
- [ ] Configure approval processes with flow-based post-actions
- [ ] Set up scheduled flows for periodic maintenance tasks
- [ ] Create flow error notification alerts for admins
- [ ] Document flow architecture for team maintenance

## Reference Files

| Topic | File |
|---|---|
| Commerce flows: checkout, cart, inventory, onboarding, reorder, record-triggered, scheduled, subflows, best practices | [commerce-flows.md](./commerce-flows.md) |
| Approval processes: order/quote/budget approvals, email templates, escalation, dynamic routing, audit trails | [approval-processes.md](./approval-processes.md) |

## Common Flow Patterns

### Invoke Apex from Flow (Invocable Action)

```apex
public class FlowCartValidationAction {

    @InvocableMethod(
        label='Validate Cart for Checkout'
        description='Checks cart items for stock availability and price validity'
        category='B2B Commerce'
    )
    public static List<FlowOutput> validateCart(List<FlowInput> inputs) {
        List<FlowOutput> results = new List<FlowOutput>();
        for (FlowInput input : inputs) {
            FlowOutput output = new FlowOutput();
            output.isValid = true;
            output.errorMessage = '';

            List<CartItem> items = [
                SELECT Id, Product2Id, Quantity, SalesPrice
                FROM CartItem
                WHERE CartId = :input.cartId AND Type = 'Product'
                WITH SECURITY_ENFORCED
            ];

            for (CartItem item : items) {
                if (item.SalesPrice == null || item.SalesPrice <= 0) {
                    output.isValid = false;
                    output.errorMessage = 'One or more items have invalid pricing.';
                    break;
                }
            }
            results.add(output);
        }
        return results;
    }

    public class FlowInput {
        @InvocableVariable(required=true label='Cart ID')
        public Id cartId;
    }

    public class FlowOutput {
        @InvocableVariable(label='Is Valid')
        public Boolean isValid;
        @InvocableVariable(label='Error Message')
        public String errorMessage;
    }
}
```

### Get Records Pattern (Flow-Friendly SOQL)

When building flows, use Get Records elements with these filter patterns:

```
Get Records: Active Cart Items
 Object: CartItem
 Filter: CartId = {!cartId} AND Type = 'Product'
 Sort: CreatedDate, Ascending
 Store: All records → {!cartItemCollection}

Get Records: Buyer's Orders (Last 90 Days)
 Object: Order
 Filter: AccountId = {!accountId} AND Status = 'Activated'
         AND EffectiveDate >= {!ninetyDaysAgo}
 Sort: EffectiveDate, Descending
 Store: All records → {!recentOrderCollection}
```

## Troubleshooting

| Symptom | Likely Cause |
|---|---|
| Flow not triggering on Order status change | Record-triggered flow not configured for the correct field/value |
| Screen Flow not visible in Experience Builder | Flow not activated, or wrong flow type selected |
| Scheduled Flow processing no records | Filter criteria too restrictive, or no matching records |
| Flow hitting governor limits | Too many Get Records in a loop — use collections and batch patterns |
| Checkout flow custom step not appearing | Custom component not registered in the checkout flow metadata |
| Approval process not starting | Entry criteria not met, or process not active |
| Flow error: "INSUFFICIENT_ACCESS" | Flow running in user context without required object permissions |

## Governor Limits Awareness

| Limit | Value | Flow Impact |
|---|---|---|
| SOQL queries per transaction | 100 | Each Get Records = 1 query; avoid loops with Get Records |
| DML statements per transaction | 150 | Each Create/Update/Delete Records = 1 DML |
| Records per scheduled flow batch | 250,000 | Use filters to keep batch sizes manageable |
| Flow interviews per 24 hours | 250,000 | High-volume triggers can exhaust this limit |
| Callouts per transaction | 100 | Apex actions with callouts count toward this |

## Platform Limitations & Workarounds

### Hard Limits

| Limit | Value | Workaround |
|---|---|---|
| Flow interview element limit | 2,000 elements per interview | Break complex flows into subflows; keep each flow focused on a single concern |
| DML/SOQL limits shared with calling transaction | Standard governor limits apply (100 SOQL, 150 DML) | Minimize Get Records in loops; use collection variables and bulk operations |
| Flow scheduled paths run asynchronously | Not instant — may be delayed minutes to hours | Use record-triggered flows for immediate actions; scheduled paths for non-urgent follow-ups |
| Max flow versions | 50 versions per flow | Delete obsolete versions; archive old flows; create new flow definitions for major redesigns |

### Feature Limitations

| Missing Feature | Impact | Workaround |
|---|---|---|
| Flows cannot make HTTP callouts natively | Cannot call external APIs directly from Flow | Use Apex `@InvocableMethod` with `callout=true` as a flow action; wrap callout in service class |
| Checkout Flow customization is limited | Can only extend at predefined extension points | Use Apex extensions registered via `StoreIntegratedService` for custom checkout logic |
| Flows run in system mode by default | All records accessible regardless of user permissions | Enable "Run flow in user context" in flow settings; or add explicit permission checks |
| No native error handling UI in Screen Flows | Fault paths have no built-in user-facing error display | Build custom `errorDisplay` LWC flow component; use output variables to pass error messages |
| Flow debugging in production is limited | Cannot use Debug mode on live flows | Use Custom Metadata flags (`Debug_Mode__mdt`) to toggle verbose logging in invocable actions |

### Cross-Reference

- **Known issues & extended workarounds:** See `b2b-limitations-bestpractices` skill (`.cursor/skills/b2b-limitations-bestpractices/SKILL.md`)
- **Enterprise flow orchestration & cross-domain automation:** See `b2b-complex-scenarios` skill (`.cursor/skills/b2b-complex-scenarios/SKILL.md`)

## API Version

All metadata and Apex in this skill targets **API version 59.0+** (Winter '24 and later). Use `sourceApiVersion: "62.0"` in `sfdx-project.json` for new projects.
