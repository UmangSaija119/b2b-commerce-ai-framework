---
name: b2b-project-onboarding
description: >
  Onboard new teams and projects to the Salesforce B2B Commerce AI Automation
  framework. Use when starting a new B2B Commerce project, setting up a new team,
  configuring the framework for a specific project, or preparing for go-live.
---

# B2B Commerce Project Onboarding Skill

## Framework Overview

The B2B AI Automation Framework is a comprehensive, team-portable knowledge base for building Salesforce B2B Commerce solutions. It codifies architecture decisions, platform limitations, code standards, and implementation patterns into machine-readable skills and rules that any AI coding assistant can follow.

### What the Framework Provides

| Asset Type | Count | Purpose |
|---|---|---|
| Agent skills | 23 | Domain-specific implementation guides (pricing, cart, checkout, etc.) |
| Workspace rules | 8 | Always-enforced standards (security, SOQL, Apex, LWC, testing, deployment, limitations, general) |
| Reference files | 85+ | Detailed how-to documents, templates, checklists, and code patterns |

### Framework Architecture

```
.cursor/
├── rules/                          ← Always-active enforcement rules
│   ├── salesforce-b2b-general.mdc  ← Object model, naming, code org, agent registry
│   ├── b2b-limitations-workarounds.mdc ← Hard limits, known gaps, workarounds
│   ├── apex-standards.mdc          ← Apex coding standards
│   ├── lwc-standards.mdc           ← LWC coding standards
│   ├── soql-standards.mdc          ← Query optimization rules
│   ├── security-standards.mdc      ← CRUD/FLS, XSS, injection prevention
│   ├── testing-standards.mdc       ← Coverage targets, test patterns
│   └── deployment-standards.mdc    ← CI/CD, release management
├── skills/                         ← On-demand domain agents
│   ├── b2b-store-setup/            ← Store configuration (LEX, VF, B2B2C)
│   ├── b2b-product-catalog/        ← Products, categories, search
│   ├── b2b-pricing/                ← Price books, tiered pricing, promotions
│   ├── b2b-cart-checkout/           ← Cart ops, checkout flows, validation
│   ├── b2b-payment-integration/    ← Gateways, PO, tokenization
│   ├── b2b-shipping-tax/           ← Carriers, tax engines
│   ├── b2b-order-management/       ← Order lifecycle, approvals, returns
│   ├── b2b-integration-architect/  ← ERP, middleware, APIs, events
│   ├── b2b-user-access/            ← Buyer accounts, permissions, registration
│   ├── b2b-lwc-development/        ← Storefront components, wire adapters
│   ├── b2b-apex-development/       ← Services, triggers, batch processing
│   ├── b2b-flow-automation/        ← Flows, approval processes
│   ├── b2b-testing/                ← Test classes, Jest, data factories
│   ├── b2b-devops/                 ← CI/CD, SFDX, scratch orgs
│   ├── b2b-data-migration/         ← Import/export, data quality
│   ├── b2b-security/               ← FLS/CRUD, sharing, PCI/GDPR
│   ├── b2b-performance/            ← SOQL, caching, governor limits
│   ├── b2b-email-notifications/    ← Emails, templates, alerts
│   ├── b2b-localization/           ← Multi-language, multi-currency
│   ├── b2b-analytics/              ← Reports, dashboards, Einstein
│   ├── b2b-project-onboarding/     ← THIS SKILL — team & project setup
│   ├── b2b-complex-scenarios/      ← Multi-store, enterprise patterns
│   └── b2b-limitations-bestpractices/ ← Platform limits, known issues
```

### How the Framework Works

1. **Rules** are always active — every code generation request is automatically checked against security, SOQL, Apex, LWC, and testing standards.
2. **Skills** are invoked on demand — when a user story touches a specific domain (e.g., pricing), the corresponding skill is read and followed.
3. **Reference files** within each skill provide detailed implementation patterns, code templates, and configuration guides.
4. The **Agent Registry** in `salesforce-b2b-general.mdc` maps every B2B domain to the correct skill, ensuring the right knowledge is applied to every task.

### Project workspace (`project/`)

All **engagement-specific** material (config, org runbooks, docs, backlog, data plans, project scripts)
lives under **`project/`** at the repo root. It is **not** part of the global template when you
share only `.cursor/`. Canonical layout: **`project/README.md`** (local). The committed
skeleton is **`templates/project/`**—copy to `./project/` after clone per root **`README.md`**.

## Team Role Mapping

Each team role should primarily interact with a specific subset of agent skills. This mapping ensures every team member gets the most relevant AI assistance.

| Team Role | Primary Agent Skills | Secondary Skills |
|---|---|---|
| Solution Architect | `b2b-store-setup`, `b2b-integration-architect`, `b2b-complex-scenarios` | `b2b-limitations-bestpractices`, `b2b-performance`, `b2b-security` |
| Technical Lead | `b2b-apex-development`, `b2b-devops`, `b2b-performance` | `b2b-testing`, `b2b-integration-architect`, `b2b-security` |
| Apex Developer | `b2b-apex-development`, `b2b-cart-checkout`, `b2b-pricing` | `b2b-order-management`, `b2b-testing`, `b2b-integration-architect` |
| LWC Developer | `b2b-lwc-development`, `b2b-product-catalog`, `b2b-cart-checkout` | `b2b-store-setup`, `b2b-testing`, `b2b-localization` |
| QA Engineer | `b2b-testing`, `b2b-performance` | `b2b-cart-checkout`, `b2b-order-management` |
| Salesforce Admin | `b2b-store-setup`, `b2b-user-access`, `b2b-flow-automation` | `b2b-email-notifications`, `b2b-product-catalog`, `b2b-pricing` |
| Business Analyst | `b2b-product-catalog`, `b2b-pricing`, `b2b-analytics` | `b2b-order-management`, `b2b-user-access` |
| DevOps Engineer | `b2b-devops`, `b2b-data-migration` | `b2b-testing`, `b2b-performance` |
| Integration Specialist | `b2b-integration-architect`, `b2b-payment-integration`, `b2b-shipping-tax` | `b2b-apex-development`, `b2b-security` |

## Project Setup Workflow

Every B2B Commerce project follows five phases. Each phase has specific agent skills to invoke and deliverables to produce.

```
Phase 1          Phase 2          Phase 3        Phase 4        Phase 5
DISCOVERY   →   ARCHITECTURE  →   BUILD     →    TEST     →   GO-LIVE
(Week 1-2)      (Week 3-4)       (Week 5-N)     (Week N-N+2)  (Week N+3)

Skills:         Skills:          Skills:        Skills:        Skills:
• store-setup   • integration    • apex-dev     • testing      • project-
• product-cat   • payment        • lwc-dev      • performance    onboarding
• pricing       • shipping-tax   • flow-auto    • security       (go-live)
• user-access   • complex-scen   • cart-chkout  • data-migr    • devops
• limitations   • devops         • order-mgmt   • devops       • analytics
```

### Phase 1: Discovery (Weeks 1-2)

| Task | Agent Skill | Output |
|---|---|---|
| Platform selection (LEX vs B2B2C vs VF) | `b2b-store-setup` | Platform decision document |
| Product catalog requirements | `b2b-product-catalog` | Product data model design |
| Pricing model analysis | `b2b-pricing` | Pricing strategy document |
| Buyer access model | `b2b-user-access` | Account hierarchy & permissions plan |
| Limitation impact assessment | `b2b-limitations-bestpractices` | Risk register with workarounds |

### Phase 2: Architecture (Weeks 3-4)

| Task | Agent Skill | Output |
|---|---|---|
| Integration architecture | `b2b-integration-architect` | Integration design document |
| Payment gateway selection | `b2b-payment-integration` | Payment flow diagrams |
| Shipping & tax engine design | `b2b-shipping-tax` | Tax/shipping configuration plan |
| Multi-store / complex patterns | `b2b-complex-scenarios` | Architecture decision records |
| DevOps pipeline setup | `b2b-devops` | CI/CD pipeline, scratch org config |
| Environment strategy | `b2b-project-onboarding` | Environment map (dev → prod) |

### Phase 3: Build (Weeks 5-N)

| Task | Agent Skill | Output |
|---|---|---|
| Apex services & triggers | `b2b-apex-development` | Apex classes following service layer pattern |
| LWC storefront components | `b2b-lwc-development` | Custom components with Jest tests |
| Flow automations | `b2b-flow-automation` | Checkout flows, approval processes |
| Cart & checkout customization | `b2b-cart-checkout` | Cart validation, checkout extensions |
| Order management | `b2b-order-management` | Order lifecycle, approval workflows |
| Email notifications | `b2b-email-notifications` | Transactional email templates |
| Localization | `b2b-localization` | Translations, multi-currency config |

### Phase 4: Test (Weeks N to N+2)

| Task | Agent Skill | Output |
|---|---|---|
| Apex unit & integration tests | `b2b-testing` | 85%+ Apex coverage, test data factory |
| LWC Jest tests | `b2b-testing` | 80%+ LWC coverage |
| Performance testing | `b2b-performance` | Load test results, optimization report |
| Security review | `b2b-security` | CRUD/FLS audit, sharing model review |
| Data migration dry run | `b2b-data-migration` | Migration validation report |
| Deployment rehearsal | `b2b-devops` | Deployment runbook |

### Phase 5: Go-Live (Week N+3)

| Task | Agent Skill | Output |
|---|---|---|
| Go-live checklist execution | `b2b-project-onboarding` | Completed go-live checklist |
| Production deployment | `b2b-devops` | Deployment log, smoke test results |
| Analytics setup | `b2b-analytics` | Dashboards, KPI tracking |
| Hypercare plan | `b2b-project-onboarding` | Support model & escalation matrix |

## Quick Start Guide for New Teams

Follow these 10 steps to adopt the framework for your project.

### Step 1: Copy the Framework

Copy the `.cursor/rules/` and `.cursor/skills/` directories into your project repository root. The framework is self-contained — no external dependencies.

### Step 2: Verify Project Structure

Ensure your repository has the standard Salesforce DX structure. See `project-template.md` for the complete `sfdx-project.json` and folder layout.

### Step 3: Customize Custom Metadata Configuration

Open `project-template.md` and update the Custom Metadata configuration map with your project-specific values: integration endpoints, store name, buyer groups, and feature flags.

### Step 4: Set Up Environments

Configure your environment strategy (dev → QA → UAT → prod) using the environment template in `project-template.md`. Create scratch org definitions per `b2b-devops` skill.

### Step 5: Assign Team Roles

Map each team member to their primary agent skills using the Team Role Mapping table above. Share the detailed `team-setup-guide.md` with the team.

### Step 6: Configure Development Tooling

Each developer should set up their local environment following the per-role checklist in `team-setup-guide.md`: VS Code, SFDX CLI, extensions, Git configuration.

### Step 7: Run the Limitation Assessment

Before writing any code, review `b2b-limitations-workarounds.mdc` with the Solution Architect. Document which limitations apply to your project and which workarounds you will implement.

### Step 8: Initialize CI/CD Pipeline

Set up your deployment pipeline using the `b2b-devops` skill. Configure scratch org pools, run automated tests on every PR, and enforce code quality gates.

### Step 9: Create Test Data Factory

Build your project-specific test data factory following the `b2b-testing` skill. This factory must cover all custom objects and B2B Commerce standard objects used in your project.

### Step 10: Validate with a Spike

Pick one end-to-end buyer journey (e.g., browse → add to cart → checkout → order) and implement it as a thin vertical slice. This validates that all layers (Apex, LWC, Flow, integrations) work together.

## Framework Customization Guide

### Adding Project-Specific Rules

Create additional `.mdc` files in `.cursor/rules/` for project-specific enforcement:

```
.cursor/rules/
├── (8 standard framework rules)
└── project-custom.mdc   ← Your project-specific rules
```

Project-specific rules can enforce:
- Custom naming conventions beyond the standard
- Project-specific forbidden patterns (e.g., "never use feature X")
- Client-mandated coding standards
- Org-specific object naming prefixes

### Extending Existing Skills

Do not modify framework skill files directly. Instead, add project-specific reference files alongside them:

```
.cursor/skills/b2b-pricing/
├── SKILL.md              ← Framework standard (do not modify)
├── price-books.md        ← Framework standard (do not modify)
├── tiered-pricing.md     ← Framework standard (do not modify)
├── promotions-coupons.md ← Framework standard (do not modify)
└── project-pricing.md    ← YOUR project-specific pricing rules
```

### Disabling Unused Skills

If your project does not use certain domains (e.g., no localization needed), you can remove the corresponding skill directory. The framework degrades gracefully — other skills have no hard dependencies on removed skills.

### Overriding Framework Defaults

To override a framework default (e.g., different API version, different test coverage target):

1. Do NOT edit framework rule files
2. Create a project-specific rule file with higher specificity
3. Document the override reason in the rule file header

## Reference Files

| File | Purpose |
|---|---|
| [team-setup-guide.md](team-setup-guide.md) | Team roles, environment setup, sprint planning, onboarding timeline |
| [project-template.md](project-template.md) | SFDX config, metadata map, folder structure, release plan templates |
| [go-live-checklist.md](go-live-checklist.md) | Comprehensive go-live readiness checklist with rollback procedures |

## Frequently Asked Questions

### How long does framework adoption take?

A team of 4-6 developers can fully adopt the framework in **2 weeks**. Week 1 focuses on environment setup and skill familiarization. Week 2 focuses on the vertical spike and customization. See the onboarding timeline in `team-setup-guide.md`.

### Can we use this framework with an existing B2B Commerce org?

Yes. The framework is additive — it does not require any org changes. Copy the `.cursor/` directory into your existing repo and begin using the skills immediately. Existing code will benefit from the rules enforcement on all new code.

### Do all team members need to understand every skill?

No. Each role only needs to know their primary agent skills (see Team Role Mapping). The AI assistant handles skill selection and invocation automatically based on the task at hand.

### How do we handle framework updates?

Treat the framework as an upstream dependency. When updates are released:
1. Merge the updated `.cursor/rules/` and `.cursor/skills/` into your repo
2. Review the changelog for breaking changes
3. Validate that project-specific customizations still apply
4. Run your test suite to confirm no regressions

### Can we use this for B2B2C projects?

Yes. The framework covers B2B, B2B2C, and legacy Visualforce (CloudCraze) platforms. The `b2b-store-setup` skill includes a platform decision tree that guides you to the correct setup path.

### What if our project does not use ERP integration?

Remove or ignore the `b2b-integration-architect` skill. Reference the `b2b-limitations-workarounds.mdc` rule for any implications (e.g., inventory management without ERP requires custom `Inventory__c` object).

### How does the framework handle governor limits?

The `b2b-limitations-workarounds.mdc` rule is always active and contains hard limits, safe thresholds, and danger zones for every common B2B operation. The `b2b-performance` skill provides caching strategies, SOQL optimization, and governor limit management patterns.

### Can multiple teams share the same framework instance?

Yes. Each team copies the framework into their own repo and customizes the `project/` folder. Framework skill files remain identical across teams — only project-specific configuration changes.

---

## Project Workspace Layer

The framework has two layers: **Global Template** (shared) and **Project Workspace** (private).

### Global Template (`.cursor/` folder)
- 9 Cursor rules (auto-applied coding standards)
- 23 agent skills with 87+ reference files
- Shareable — any team can adopt this without modification

### Project Workspace (`project/` folder)
- Created per-project, never shared
- Contains org details, environment configs, integration endpoints, store config
- Contains project docs (ADRs, data model, release notes)
- Contains backlog (user stories, tech debt)
- Contains data migration plans and sample data

### Setting Up the Project Workspace

```
1. Create the project/ folder structure:
   project/config/    — project-info.md, environments.md, integrations.md, store-config.md
   project/orgs/      — dev-sandbox.md, qa-sandbox.md, uat-sandbox.md, production.md
   project/docs/      — architecture-decisions.md, data-model.md, integration-specs.md, release-notes.md
   project/backlog/   — user-stories.md, tech-debt.md
   project/data/      — sample-data.md, migration-plan.md
   project/rules/     — README.md (instructions for project-specific rule overrides)

2. Fill in project/config/project-info.md with project and team details
3. Fill in project/config/environments.md with all org URLs and SFDX aliases
4. Fill in project/config/store-config.md with WebStore, buyer groups, price books
5. Fill in project/config/integrations.md with ERP, payment, tax, shipping details
```

### Project-Specific Rule Overrides

To override a global rule for this project only:

1. Create `.cursor/rules/project-[rule-name].mdc`
2. Set the same `globs` as the global rule you want to override
3. The project override takes precedence for matching files
4. Security rules cannot be overridden

Example: to require 90% test coverage instead of the global 85%:

```
File: .cursor/rules/project-testing-overrides.mdc

---
description: Project-specific testing overrides requiring 90% coverage
globs: "**/*Test.cls,**/*.test.js"
alwaysApply: false
---

# Project Testing Overrides

Override: Minimum code coverage is 90% for this project (global default is 85%).
```

### Sharing the Template vs Project

| What | Where | Share? |
|------|-------|--------|
| Global rules | `.cursor/rules/*.mdc` (non-project-*) | YES |
| Global skills | `.cursor/skills/` | YES |
| Project config | `project/` | NO |
| Project rule overrides | `.cursor/rules/project-*.mdc` | NO |

See `.templateignore` at the workspace root for the complete exclusion list.
