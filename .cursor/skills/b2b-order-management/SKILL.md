---
name: b2b-order-management
description: >
  Manage Salesforce B2B Commerce orders including order lifecycle, status
  transitions, approval workflows, fulfillment, returns and refunds, and
  reorder functionality. Use when implementing order processing, building
  approval workflows, or handling returns.
---

# B2B Commerce Order Management Skill

## Order Object Model

B2B Commerce orders are built on a hierarchy of standard objects that mirror
the cart structure after checkout conversion:

```
Order (the order container)
 ├── OrderItem (individual line items)
 │    ├── Type: Order Product / Delivery Charge
 │    ├── Product2Id → Product2
 │    ├── Quantity, UnitPrice, ListPrice, TotalLineAmount
 │    └── OrderDeliveryGroupId → OrderDeliveryGroup
 ├── OrderDeliveryGroup (shipping groups)
 │    ├── DeliverToName, DeliverToStreet, DeliverToCity, etc.
 │    └── OrderDeliveryMethod (selected shipping option)
 ├── OrderSummary (Salesforce OMS aggregate view)
 │    ├── OriginalOrderId → Order
 │    ├── OrderNumber, GrandTotalAmount, TotalTaxAmount
 │    ├── Status (Approved, Fulfilled, Cancelled)
 │    └── FulfillmentOrder (fulfillment units)
 │         ├── FulfillmentOrderLineItem
 │         ├── Status: Draft → Assigned → Fulfilled
 │         └── FulfilledToName, FulfilledToStreet, etc.
 └── ReturnOrder (post-fulfillment returns)
      ├── ReturnOrderLineItem
      ├── Status: Draft → Submitted → Approved → Closed
      └── ReturnedById, OrderSummaryId
```

### Key Order Fields

| Field | Description |
|---|---|
| `AccountId` | Buyer account that placed the order |
| `OwnerId` | User who owns the order record |
| `Status` | `Draft`, `Activated`, `Fulfilled`, `Cancelled` |
| `EffectiveDate` | Date the order takes effect |
| `TotalAmount` | Grand total including tax and shipping |
| `OrderNumber` | Auto-generated order number |
| `Pricebook2Id` | Price book used for line item pricing |
| `CurrencyIsoCode` | Order currency (multi-currency orgs) |
| `WebStoreId` | Store where order originated |
| `BillingStreet/City/State/PostalCode/Country` | Billing address fields |

### Key OrderItem Fields

| Field | Description |
|---|---|
| `Product2Id` | Product reference |
| `Quantity` | Ordered quantity |
| `UnitPrice` | Price per unit |
| `ListPrice` | Original list price |
| `TotalLineAmount` | Line total (Quantity × UnitPrice) |
| `Type` | `Order Product` or `Delivery Charge` |
| `OrderDeliveryGroupId` | Delivery group assignment |
| `Description` | Line item description |

## Order Status Lifecycle

```
┌───────┐    ┌───────────┐    ┌───────────┐    ┌───────────┐
│ Draft │───▸│ Activated │───▸│ Fulfilled │    │ Cancelled │
└───────┘    └───────────┘    └───────────┘    └───────────┘
                  │                                  ▲
                  └──────────────────────────────────┘
```

- **Draft** – order created but not yet confirmed; editable
- **Activated** – order confirmed and submitted for processing; locked for edits
- **Fulfilled** – all fulfillment orders completed and shipped
- **Cancelled** – order cancelled before or after activation

### Extended Lifecycle with OMS

When Salesforce Order Management is enabled, additional statuses apply:

```
Order (Activated) → OrderSummary (Created)
  ├── FulfillmentOrder (Draft → Assigned → Fulfilled)
  ├── ReturnOrder (Draft → Submitted → Approved → Closed)
  └── CreditMemo / RefundSummary
```

## Key Workflows

### 1. Create Order

```
WebCart (Checkout) → Cart-to-Order Conversion → Order (Draft)
  → Activate Order → OrderSummary creation (OMS)
```

The cart-to-order conversion maps:

| Cart Object | Order Object |
|---|---|
| `WebCart` | `Order` |
| `CartItem` | `OrderItem` |
| `CartDeliveryGroup` | `OrderDeliveryGroup` |
| `CartDeliveryGroupMethod` | `OrderDeliveryMethod` |

### 2. Approve Order

```
Order (Activated) → Approval Submitted
  → Manager Approval → Director Approval (if threshold met)
  → Approved / Rejected
```

Approval processes can gate orders based on total amount, buyer role,
product category, or custom criteria.

### 3. Fulfill Order

```
OrderSummary → Create FulfillmentOrder
  → Assign to Location/Warehouse
  → Pick/Pack/Ship → Mark Fulfilled
  → Create Shipment record with tracking
```

### 4. Return & Refund

```
OrderSummary → Create ReturnOrder
  → Return Approval → Receive Items
  → Create CreditMemo → Process Refund
  → Close ReturnOrder
```

## Reference Files

| Topic | File |
|---|---|
| Order lifecycle, fulfillment, reorder, bulk processing | [order-lifecycle.md](./order-lifecycle.md) |
| Approval workflows and configuration | [approval-workflows.md](./approval-workflows.md) |
| Returns, refunds, and RMA processing | [returns-refunds.md](./returns-refunds.md) |

## Quick Decision Guide

```
Need to create or convert orders from cart?
 → See order-lifecycle.md § Order Creation from Cart

Need to customize order status transitions?
 → See order-lifecycle.md § Custom Status Transitions

Need to set up order approval workflows?
 → See approval-workflows.md § Approval Process Setup

Need to build multi-level approval chains?
 → See approval-workflows.md § Multi-Level Approval Chains

Need to process fulfillment orders?
 → See order-lifecycle.md § Fulfillment Order Creation

Need to handle returns or refunds?
 → See returns-refunds.md

Need to implement reorder functionality?
 → See order-lifecycle.md § Reorder Functionality

Need to display order history to buyers?
 → See order-lifecycle.md § Order History LWC
```

## Platform Limitations & Workarounds

### Hard Limits

| Limit | Value | Workaround |
|---|---|---|
| Order status transitions are restricted | Cannot go backwards (e.g., Activated → Draft) | Use order cancellation + re-creation; or build custom amendment flow |
| Max order items | Governor limits apply; ~200+ items requires batching | Split large orders into multiple Order records; use Batch Apex for post-processing |

### Feature Limitations

| Missing Feature | Impact | Workaround |
|---|---|---|
| No native reorder button | Buyers cannot one-click reorder from order history | Build custom LWC + Apex that clones OrderItems to a new WebCart |
| No native order amendment after activation | Cannot modify activated orders | Build custom process: cancel original order → create new order with changes |
| No native order tracking UI | No shipment tracking in storefront | Build custom LWC displaying `FulfillmentOrder` tracking fields + carrier API data |
| No native RMA/returns portal | No self-service returns for buyers | Build custom Screen Flow or LWC for return requests; create `ReturnOrder` records |
| No native order splitting | Cannot split an order into multiple shipments post-creation | Build custom Apex to create child `FulfillmentOrder` records per warehouse/location |
| No native backorder management | No automatic backorder handling for out-of-stock items | Build custom `Backorder__c` object; integrate with inventory sync for auto-fulfillment |
| No native order export to PDF | Cannot generate PDF invoices/packing slips | Build custom Visualforce page rendered as PDF, or integrate Conga/Drawloop/similar |

### Cross-Reference

- **Known issues & extended workarounds:** See `b2b-limitations-bestpractices` skill (`.cursor/skills/b2b-limitations-bestpractices/SKILL.md`)
- **Enterprise order orchestration & multi-store patterns:** See `b2b-complex-scenarios` skill (`.cursor/skills/b2b-complex-scenarios/SKILL.md`)

## Common Pitfalls

1. **Order locking after Activation** – Once Status = `Activated`, the order is
   immutable. Use order amendments or cancellation + re-creation instead of
   direct field edits.
2. **Missing OrderDeliveryGroup** – Every OrderItem must reference an
   OrderDeliveryGroup. Items without one fail during activation.
3. **OrderSummary requires OMS license** – `OrderSummary`, `FulfillmentOrder`,
   and `ReturnOrder` objects require the Salesforce Order Management license.
4. **CRUD/FLS enforcement** – All Apex operating on order data must use
   `WITH SECURITY_ENFORCED` and `Security.stripInaccessible`.
5. **Pricebook mismatch** – The Order's `Pricebook2Id` must match the store's
   active price book, or OrderItem creation fails.
6. **Governor limits in bulk orders** – Batch order processing must bulkify
   all SOQL/DML. Use `Database.Stateful` for cross-batch state.
7. **Return quantity validation** – ReturnOrderLineItem quantity must not exceed
   the original OrderItem quantity minus previously returned quantities.
