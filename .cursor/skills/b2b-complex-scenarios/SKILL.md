---
name: b2b-complex-scenarios
description: >
  Handle complex Salesforce B2B Commerce scenarios including multi-store architectures,
  enterprise-scale patterns, cross-domain user stories, and systematic troubleshooting.
  Use when facing complex user stories that span multiple domains, designing enterprise-scale
  B2B architectures, handling multi-store or multi-org setups, or troubleshooting production issues.
---

# B2B Commerce Complex Scenarios Skill

## Complex Scenario Classification

Every complex B2B Commerce request falls into one or more of these categories.
Classify first, then route to the appropriate agents and reference files.

```
What type of complex scenario is this?
│
├── MULTI-STORE — Multiple WebStores, brands, regions, or orgs
│   Signals: "multi-store", "multi-brand", "multi-region", "separate storefronts"
│   → See multi-store-architecture.md
│   → Agents: Store Architect, Integration Architect, User & Access Manager
│
├── ENTERPRISE-SCALE — High volume, distributed systems, advanced patterns
│   Signals: "100K+ products", "high throughput", "global", "microservices"
│   → See enterprise-patterns.md
│   → Agents: Performance Optimizer, Integration Architect, Apex Developer
│
├── CROSS-DOMAIN — Story spans 3+ functional domains
│   Signals: user story mentions pricing + shipping + payment + ERP
│   → Use the decomposition framework below
│   → Agents: determined by decomposition output
│
├── MIGRATION — Platform or version migration
│   Signals: "CloudCraze to LEX", "migrate", "upgrade", "replatform"
│   → Agents: Store Architect, Data Migration, DevOps Engineer
│   → Check b2b-limitations-workarounds.mdc for target platform limits
│
└── PRODUCTION CRISIS — Live system failure or degradation
    Signals: "down", "broken", "500 error", "customers can't order"
    → See troubleshooting-playbook.md
    → Agents: Performance Optimizer, Apex Developer
    → Priority: Observe → Hypothesize → Test → Fix → Verify → Document
```

## User Story Decomposition Framework

Complex user stories must be broken into agent-addressable tasks before implementation.
Follow this systematic process:

### Step 1: Extract Domains

Read the user story and tag every B2B Commerce domain it touches:

| Domain Tag | Examples of Triggers in Story |
|---|---|
| `CATALOG` | products, categories, search, attributes, variations |
| `PRICING` | prices, discounts, promotions, coupons, tiered pricing |
| `CART` | add to cart, cart validation, cart rules, saved cart |
| `CHECKOUT` | checkout flow, checkout steps, validation |
| `PAYMENT` | payment, PO, credit card, tokenization, authorization |
| `SHIPPING` | shipping, delivery, carrier, multi-address, freight |
| `TAX` | tax, tax-exempt, Avalara, Vertex, tax calculation |
| `ORDER` | order, fulfillment, approval, returns, reorder |
| `INVENTORY` | stock, availability, backorder, ATP |
| `INTEGRATION` | ERP, sync, middleware, API, real-time |
| `USER-ACCESS` | buyer, account, permission, registration, hierarchy |
| `STORE` | store setup, Experience Builder, theme, navigation |
| `ANALYTICS` | report, dashboard, KPI, metrics |
| `NOTIFICATION` | email, alert, notification |
| `LOCALIZATION` | language, currency, translation, region |

### Step 2: Identify Dependencies

Build a dependency graph between extracted domains:

```
CATALOG ──→ PRICING ──→ CART ──→ CHECKOUT ──→ ORDER
                │                    │            │
                ▼                    ▼            ▼
            PROMOTION           SHIPPING     INTEGRATION
                                    │
                                    ▼
                                   TAX
```

### Step 3: Create Ordered Task List

For each domain, create a task with:
- **Task ID**: Sequential identifier
- **Domain**: The domain tag
- **Agent**: Which skill agent handles it (from the Agent Registry)
- **Description**: What specifically needs to be done
- **Depends On**: Which task IDs must complete first
- **Acceptance Criteria**: How to verify the task is complete

### Step 4: Execute in Dependency Order

Process tasks in topological order. Tasks with no unmet dependencies
can run in parallel.

## Architecture Decision Record (ADR) Template

Use this template for any significant B2B Commerce architecture decision:

```markdown
# ADR-{NUMBER}: {TITLE}

## Status
Proposed | Accepted | Deprecated | Superseded by ADR-{N}

## Context
What is the business or technical problem? What constraints exist?
Include relevant B2B Commerce platform limits from b2b-limitations-workarounds.mdc.

## Decision Drivers
- Governor limits (specify which)
- Buyer experience requirements
- Integration complexity
- Data volume expectations
- Multi-store / multi-org requirements
- Compliance (PCI, GDPR, SOX)

## Options Considered

### Option A: {Name}
- Description
- Pros
- Cons
- Platform limits impact

### Option B: {Name}
- Description
- Pros
- Cons
- Platform limits impact

## Decision
Which option was chosen and why.

## Consequences
### Positive
- What improves

### Negative
- What trade-offs are accepted

### Risks
- What could go wrong; mitigation plan

## Related
- Link to related ADRs, skills, or platform limits
```

## Cross-Domain Dependency Map

This map shows which skill agents depend on outputs from other agents.
Use it to determine execution order when composing multi-domain solutions.

```
                    ┌──────────────┐
                    │ Store Setup  │
                    └──────┬───────┘
                           │ WebStore, Experience Site
              ┌────────────┼────────────┐
              ▼            ▼            ▼
       ┌────────────┐ ┌──────────┐ ┌───────────────┐
       │  Product   │ │  User &  │ │ Localization  │
       │  Catalog   │ │  Access  │ │               │
       └─────┬──────┘ └────┬─────┘ └───────┬───────┘
             │              │               │
             ▼              │               │
       ┌──────────┐         │               │
       │ Pricing  │◀────────┘               │
       └─────┬────┘                         │
             │                              │
             ▼                              │
       ┌──────────┐                         │
       │   Cart   │◀────────────────────────┘
       └─────┬────┘
             │
             ▼
       ┌──────────────┐
       │   Checkout   │
       └──┬──┬──┬──┬──┘
          │  │  │  │
          ▼  ▼  ▼  ▼
    ┌────┐ ┌───┐ ┌────┐ ┌─────────┐
    │Ship│ │Tax│ │Pay │ │Inventory│
    └────┘ └───┘ └──┬─┘ └─────────┘
                    │
                    ▼
              ┌───────────┐
              │   Order   │
              └─────┬─────┘
                    │
          ┌─────────┼──────────┐
          ▼         ▼          ▼
    ┌───────────┐ ┌──────┐ ┌──────────────┐
    │Integration│ │Email │ │  Analytics   │
    └───────────┘ └──────┘ └──────────────┘
```

### Dependency Rules

| Agent | Requires First | Produces |
|---|---|---|
| Store Architect | — | WebStore, Experience Site |
| Product Manager | WebStore | ProductCatalog, Categories, Products |
| User & Access Manager | WebStore | BuyerGroups, Accounts, Permissions |
| Pricing Strategist | Products, BuyerGroups | Pricebooks, Entries, Promotions |
| Localization Specialist | WebStore, Products | Translations, Currency Config |
| Cart & Checkout Engineer | Products, Prices, BuyerGroups | Cart logic, Checkout flow |
| Shipping Specialist | Checkout flow | Shipping calculation extension |
| Tax Specialist | Checkout flow | Tax calculation extension |
| Payment Specialist | Checkout flow | Payment gateway integration |
| Order Management | Checkout flow | Order lifecycle, approvals |
| Integration Architect | Orders, Products, Prices | ERP sync, middleware |
| Notification Specialist | Orders | Email templates, alerts |
| Analytics Specialist | All operational data | Reports, dashboards |

## Scenario Routing Guide

| Scenario | Primary Agents | Secondary Agents | Reference |
|---|---|---|---|
| Multi-store with shared catalog | Store Architect, Product Manager | User & Access, Pricing | multi-store-architecture.md |
| Multi-store with isolated catalogs | Store Architect, Product Manager | Integration Architect | multi-store-architecture.md |
| Multi-org B2B deployment | Store Architect, Integration Architect | DevOps, Data Migration | multi-store-architecture.md |
| 100K+ product catalog | Product Manager, Performance Optimizer | Apex Developer | enterprise-patterns.md |
| High-throughput order processing | Order Management, Integration Architect | Performance Optimizer | enterprise-patterns.md |
| Complex pricing (contract + volume + promo) | Pricing Strategist, Apex Developer | Cart & Checkout | enterprise-patterns.md |
| Multi-currency, multi-language store | Localization Specialist, Store Architect | Pricing, Product Manager | enterprise-patterns.md |
| Complex approval chains | Order Management, Flow Specialist | User & Access | enterprise-patterns.md |
| Store not loading / 500 errors | Performance Optimizer, Apex Developer | Store Architect | troubleshooting-playbook.md |
| Checkout failures | Cart & Checkout, Payment Specialist | Apex Developer | troubleshooting-playbook.md |
| Integration sync failures | Integration Architect, Apex Developer | Performance Optimizer | troubleshooting-playbook.md |
| CloudCraze to LEX migration | Store Architect, Data Migration | All agents | multi-store-architecture.md |

## Reference Files

| Topic | File |
|---|---|
| Multi-store and multi-org architecture patterns | [multi-store-architecture.md](./multi-store-architecture.md) |
| Enterprise-scale patterns and advanced architectures | [enterprise-patterns.md](./enterprise-patterns.md) |
| Systematic troubleshooting for production issues | [troubleshooting-playbook.md](./troubleshooting-playbook.md) |

## Quick Decision Guide

```
Designing a multi-store or multi-org B2B deployment?
 → See multi-store-architecture.md

Building for enterprise scale (100K+ products, high throughput)?
 → See enterprise-patterns.md

Troubleshooting a production issue?
 → See troubleshooting-playbook.md

Facing a user story that spans 3+ domains?
 → Use the decomposition framework above

Need to document an architecture decision?
 → Use the ADR template above

Not sure which agents to involve?
 → Use the scenario routing guide above
```

## Worked Example: Decomposing a Complex User Story

**User Story**: "As a buyer, I want to place a multi-address, multi-currency
order with PO payment and ERP sync."

### Step 1: Extract Domains

| Domain | Trigger in Story |
|---|---|
| `CART` | "place...order" (starts at cart) |
| `SHIPPING` | "multi-address" |
| `LOCALIZATION` | "multi-currency" |
| `PAYMENT` | "PO payment" |
| `ORDER` | "place...order" |
| `INTEGRATION` | "ERP sync" |
| `CHECKOUT` | implied by order placement |

### Step 2: Dependencies

```
LOCALIZATION (currency config must exist first)
     │
     ▼
CART ──→ CHECKOUT ──→ ORDER ──→ INTEGRATION
              │
         ┌────┴────┐
         ▼         ▼
     SHIPPING   PAYMENT
```

### Step 3: Ordered Task List

| ID | Domain | Agent | Description | Depends On |
|---|---|---|---|---|
| T1 | LOCALIZATION | Localization Specialist | Configure multi-currency; enable required CurrencyIsoCode values | — |
| T2 | SHIPPING | Shipping Specialist | Build custom checkout LWC for multi-address shipping; create multiple CartDeliveryGroups per cart | — |
| T3 | PAYMENT | Payment Specialist | Build PO payment component (`PurchaseOrder__c` custom object, custom checkout payment step) | — |
| T4 | CART | Cart & Checkout Engineer | Validate cart supports multi-currency line items; validate CartDeliveryGroup assignment | T1, T2 |
| T5 | CHECKOUT | Cart & Checkout Engineer | Assemble custom checkout flow integrating multi-address shipping + PO payment steps | T2, T3, T4 |
| T6 | ORDER | Order Management | Configure cart-to-order conversion handling multiple delivery groups and PO reference | T5 |
| T7 | INTEGRATION | Integration Architect | Build async order-to-ERP sync via Platform Events; map multi-address + PO fields to ERP schema | T6 |

### Step 4: Execution

- **Parallel**: T1, T2, T3 (no inter-dependencies)
- **Sequential**: T4 → T5 → T6 → T7

## Common Pitfalls in Complex Scenarios

1. **Skipping decomposition** — Attempting to build a cross-domain feature in one
   monolithic class leads to governor limit violations and unmaintainable code.

2. **Ignoring platform limits** — Always check `b2b-limitations-workarounds.mdc`
   before designing. Limits like 500 cart items, 100 buyer groups, and 100 price
   books per store shape architecture decisions.

3. **Not creating ADRs** — Complex decisions made without documentation become
   tribal knowledge that is lost on team turnover.

4. **Sequential when parallel is possible** — Identify independent tasks in the
   decomposition and run them concurrently to reduce delivery time.

5. **Over-engineering for future scale** — Design for 10x current volume, not
   100x. Use the enterprise-patterns.md only when scale genuinely demands it.

## Usage Notes

- Always confirm the scenario classification before diving into implementation.
- Follow the security standards in `.cursor/rules/security-standards.mdc` for all Apex code.
- Follow the naming conventions in `.cursor/rules/salesforce-b2b-general.mdc`.
- When generating Apex code, use API version 62.0 unless the org explicitly requires older.
- For any architecture decision, fill out an ADR and include it in project documentation.
