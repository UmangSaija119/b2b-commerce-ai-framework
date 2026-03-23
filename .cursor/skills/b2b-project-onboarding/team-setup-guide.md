# Team Setup Guide for B2B Commerce Projects

## Team Role Definitions

### Solution Architect

| Attribute | Detail |
|---|---|
| Responsibilities | Platform selection, integration architecture, data model design, technical risk management |
| Certifications (recommended) | Salesforce B2B Commerce Architect, Integration Architecture Designer |
| Primary agent skills | `b2b-store-setup`, `b2b-integration-architect`, `b2b-complex-scenarios` |
| Key deliverables | Architecture Decision Records, Integration Design Document, Risk Register |
| Sprint involvement | Sprint planning (story sizing), design reviews, architecture spikes |

### Technical Lead

| Attribute | Detail |
|---|---|
| Responsibilities | Code standards enforcement, PR reviews, performance governance, sprint technical guidance |
| Certifications (recommended) | Platform Developer II, B2B Commerce Developer |
| Primary agent skills | `b2b-apex-development`, `b2b-devops`, `b2b-performance` |
| Key deliverables | Code review standards, CI/CD pipeline, performance benchmarks |
| Sprint involvement | Daily standups, PR approvals, blocker resolution, technical debt backlog |

### Apex Developer

| Attribute | Detail |
|---|---|
| Responsibilities | Service layer implementation, trigger handlers, checkout extensions, integration callouts |
| Certifications (recommended) | Platform Developer I |
| Primary agent skills | `b2b-apex-development`, `b2b-cart-checkout`, `b2b-pricing` |
| Key deliverables | Apex classes, test classes (85%+ coverage), checkout extension implementations |
| Sprint involvement | Story implementation, unit testing, code reviews |

### LWC Developer

| Attribute | Detail |
|---|---|
| Responsibilities | Storefront components, Experience Builder configuration, client-side logic |
| Certifications (recommended) | JavaScript Developer I, Platform Developer I |
| Primary agent skills | `b2b-lwc-development`, `b2b-product-catalog`, `b2b-cart-checkout` |
| Key deliverables | LWC components, Jest tests (80%+ coverage), Experience Builder page layouts |
| Sprint involvement | Story implementation, component demos, accessibility testing |

### QA Engineer

| Attribute | Detail |
|---|---|
| Responsibilities | Test strategy, test execution, performance testing, defect triage |
| Certifications (recommended) | ISTQB, Salesforce Certified Administrator |
| Primary agent skills | `b2b-testing`, `b2b-performance` |
| Key deliverables | Test plan, test cases, defect reports, load test results |
| Sprint involvement | Test case authoring (during sprint), execution (end of sprint), regression |

### Salesforce Administrator

| Attribute | Detail |
|---|---|
| Responsibilities | Store configuration, user setup, permission sets, flows, data management |
| Certifications (recommended) | Salesforce Administrator, Advanced Administrator |
| Primary agent skills | `b2b-store-setup`, `b2b-user-access`, `b2b-flow-automation` |
| Key deliverables | Store configuration, buyer group setup, permission set assignments, flow automations |
| Sprint involvement | Configuration stories, data setup, UAT support |

### Business Analyst

| Attribute | Detail |
|---|---|
| Responsibilities | Requirements gathering, user story authoring, acceptance criteria, stakeholder communication |
| Certifications (recommended) | Salesforce Business Analyst |
| Primary agent skills | `b2b-product-catalog`, `b2b-pricing`, `b2b-analytics` |
| Key deliverables | User stories with acceptance criteria, process flow diagrams, analytics requirements |
| Sprint involvement | Backlog refinement, sprint review demos, UAT coordination |

## Agent-to-Role Mapping Matrix

The following matrix shows which agent skills each role should actively use (P = Primary, S = Secondary).

| Agent Skill | Sol. Architect | Tech Lead | Apex Dev | LWC Dev | QA | Admin | BA |
|---|---|---|---|---|---|---|---|
| `b2b-store-setup` | P | S | — | S | — | P | — |
| `b2b-product-catalog` | S | — | — | P | — | S | P |
| `b2b-pricing` | S | — | P | — | — | S | P |
| `b2b-cart-checkout` | — | S | P | P | S | — | — |
| `b2b-payment-integration` | S | S | P | — | — | — | — |
| `b2b-shipping-tax` | S | — | P | — | — | — | — |
| `b2b-order-management` | — | — | P | — | S | S | P |
| `b2b-integration-architect` | P | S | S | — | — | — | — |
| `b2b-user-access` | S | — | — | — | — | P | S |
| `b2b-lwc-development` | — | S | — | P | — | — | — |
| `b2b-apex-development` | — | P | P | — | — | — | — |
| `b2b-flow-automation` | — | — | — | — | — | P | S |
| `b2b-testing` | — | P | S | S | P | — | — |
| `b2b-devops` | S | P | S | S | S | — | — |
| `b2b-data-migration` | S | — | — | — | — | P | S |
| `b2b-security` | P | P | S | S | — | — | — |
| `b2b-performance` | S | P | S | — | P | — | — |
| `b2b-email-notifications` | — | — | S | S | — | P | S |
| `b2b-localization` | S | — | — | P | — | S | S |
| `b2b-analytics` | — | — | — | — | — | S | P |
| `b2b-project-onboarding` | P | P | — | — | — | S | S |
| `b2b-complex-scenarios` | P | S | — | — | — | — | — |
| `b2b-limitations-bestpractices` | P | P | S | S | S | S | — |

## Environment Setup Checklist

### All Roles

- [ ] VS Code installed (latest stable)
- [ ] Salesforce Extension Pack installed (Apex, LWC, SOQL, Aura extensions)
- [ ] Salesforce CLI (`sf`) installed and authenticated to target orgs
- [ ] Git installed and configured (name, email, default branch = `main`)
- [ ] Access to the project repository (clone, branch, push permissions)
- [ ] `.cursor/rules/` and `.cursor/skills/` present in local clone
- [ ] Authenticated to at least one dev sandbox or scratch org

### Apex Developer (additional)

- [ ] Apex PMD extension installed (static analysis)
- [ ] Apex Replay Debugger configured
- [ ] Java JDK 11+ installed (required for Apex Language Server)
- [ ] Test runner configured (`sf apex run test` working)
- [ ] HttpCalloutMock templates from `b2b-testing` skill reviewed

### LWC Developer (additional)

- [ ] Node.js LTS installed (18.x or 20.x)
- [ ] `npm install` run in project root (installs Jest, ESLint, lwc-jest)
- [ ] ESLint with `@salesforce/eslint-config-lwc` configured
- [ ] Lightning Web Components Dev Server (optional, for local preview)
- [ ] Chrome DevTools LWC extension installed

### QA Engineer (additional)

- [ ] Postman or Insomnia installed (API testing)
- [ ] JMeter or k6 installed (load testing)
- [ ] Access to all test sandboxes
- [ ] Test data factory scripts from `b2b-testing` skill reviewed

### DevOps Engineer (additional)

- [ ] GitHub Actions / Azure DevOps / GitLab CI access configured
- [ ] Scratch org definition file validated (`config/project-scratch-def.json`)
- [ ] Package version creation tested in dev hub
- [ ] Deployment pipeline template from `b2b-devops` skill reviewed

## Communication Protocols

### Escalation Matrix

| Severity | Example | Response Time | Escalation Path |
|---|---|---|---|
| P1 (Critical) | Production checkout broken, payment failures | 30 min | Dev → Tech Lead → Solution Architect → Client PM |
| P2 (High) | Cart calculation error, search index stale | 2 hours | Dev → Tech Lead → Solution Architect |
| P3 (Medium) | UI cosmetic issue, non-blocking validation | 1 business day | Dev → Tech Lead |
| P4 (Low) | Enhancement request, documentation gap | Next sprint | Dev → Backlog |

### Decision Documentation

All architecture and design decisions must be documented as Architecture Decision Records (ADRs):

```
Decision: [Title]
Date: [YYYY-MM-DD]
Status: [Proposed | Accepted | Deprecated | Superseded]
Context: [Why is this decision needed?]
Decision: [What was decided?]
Consequences: [What are the trade-offs?]
Alternatives Considered: [What was rejected and why?]
Agent Skill Reference: [Which skill informed this decision?]
```

### Code Review Checklist

Every pull request must pass this checklist before merge:

- [ ] CRUD/FLS enforced on all SOQL/DML (`WITH SECURITY_ENFORCED`, `Security.stripInaccessible`)
- [ ] No hardcoded IDs, credentials, or org-specific values
- [ ] Apex test coverage ≥ 85% with meaningful assertions (not just coverage)
- [ ] LWC Jest tests present for new/modified components (≥ 80% coverage)
- [ ] SOQL queries are selective (indexed fields in WHERE, no unbounded queries)
- [ ] Bulk-safe (no SOQL/DML in loops, handles 200+ record batches)
- [ ] Error handling follows framework patterns (try/catch, AuraHandledException)
- [ ] No `System.debug` statements left in production code
- [ ] Custom labels used for user-facing strings (localization-ready)
- [ ] Component accessibility (ARIA attributes, keyboard navigation)
- [ ] `b2b-limitations-workarounds.mdc` checked for applicable limits

## Sprint Planning Guide for B2B Commerce

### Typical Story Types and Estimates

| Story Type | Example | Typical Size | Sprint Fit |
|---|---|---|---|
| Store Configuration | Set up buyer groups, entitlement policies | 3 SP | 1 sprint |
| Product Catalog Setup | Category tree, product import, search config | 5-8 SP | 1-2 sprints |
| Custom LWC Component | Product card, cart summary, quick order | 5 SP | 1 sprint |
| Checkout Extension | Custom pricing calculator, tax integration | 8 SP | 1 sprint |
| Integration (Inbound) | ERP product sync via Platform Events | 8-13 SP | 1-2 sprints |
| Integration (Outbound) | Order sync to ERP, real-time inventory check | 8-13 SP | 1-2 sprints |
| Payment Gateway | Gateway adapter + tokenization + error handling | 13 SP | 2 sprints |
| Flow Automation | Approval workflow, order status notifications | 3-5 SP | 1 sprint |
| Data Migration | Product + pricing + account import | 8-13 SP | 1-2 sprints |
| Performance Optimization | Cache implementation, query tuning | 5 SP | 1 sprint |

### Sprint Ceremony Guidance

| Ceremony | Duration | B2B-Specific Focus |
|---|---|---|
| Sprint Planning | 2 hours | Check `b2b-limitations-workarounds.mdc` for every story touching cart/checkout/search |
| Daily Standup | 15 min | Report integration callout status, scratch org issues, deployment blockers |
| Sprint Review | 1 hour | Demo buyer journeys end-to-end; include stakeholders for checkout/payment flows |
| Retrospective | 1 hour | Review governor limit incidents, framework skill gaps, automation opportunities |
| Backlog Refinement | 1 hour | Size stories using B2B-specific complexity factors (integrations, limits, multi-currency) |

## Knowledge Transfer Plan

### Week 1: Foundation

| Day | Topic | Resource | Audience |
|---|---|---|---|
| Day 1 | B2B Commerce Object Model | `salesforce-b2b-general.mdc` | All |
| Day 1 | Platform Limitations | `b2b-limitations-workarounds.mdc` | All |
| Day 2 | Store Setup & Configuration | `b2b-store-setup` skill | Architect, Admin |
| Day 2 | Security Standards | `security-standards.mdc` | All devs |
| Day 3 | Apex Standards & Patterns | `apex-standards.mdc`, `b2b-apex-development` | Apex devs |
| Day 3 | LWC Standards & Patterns | `lwc-standards.mdc`, `b2b-lwc-development` | LWC devs |
| Day 4 | Testing Framework | `testing-standards.mdc`, `b2b-testing` | All devs, QA |
| Day 5 | DevOps & CI/CD | `deployment-standards.mdc`, `b2b-devops` | Tech Lead, DevOps |

### Week 2: Domain Deep Dives

| Day | Topic | Resource | Audience |
|---|---|---|---|
| Day 6 | Product Catalog & Search | `b2b-product-catalog` skill | LWC devs, Admin, BA |
| Day 6 | Pricing & Promotions | `b2b-pricing` skill | Apex devs, BA |
| Day 7 | Cart & Checkout | `b2b-cart-checkout` skill | All devs |
| Day 7 | Payment Integration | `b2b-payment-integration` skill | Integration devs |
| Day 8 | Order Management | `b2b-order-management` skill | Apex devs, Admin |
| Day 8 | Shipping & Tax | `b2b-shipping-tax` skill | Integration devs |
| Day 9 | Integration Patterns | `b2b-integration-architect` skill | Architect, Integration devs |
| Day 9 | Performance Optimization | `b2b-performance` skill | Tech Lead, all devs |
| Day 10 | Vertical Spike | All relevant skills | All |

## Team Skill Matrix Template

Rate each team member's readiness (1 = Novice, 2 = Basic, 3 = Intermediate, 4 = Advanced, 5 = Expert).

| Skill Area | Team Member 1 | Team Member 2 | Team Member 3 | Team Member 4 |
|---|---|---|---|---|
| Salesforce Platform (general) | | | | |
| Apex Development | | | | |
| LWC Development | | | | |
| B2B Commerce Object Model | | | | |
| SOQL / SOSL | | | | |
| Integration (REST / SOAP) | | | | |
| Salesforce DX / CI-CD | | | | |
| Experience Cloud / LWR | | | | |
| Flow Builder | | | | |
| Security (CRUD/FLS/Sharing) | | | | |
| Testing (Apex + Jest) | | | | |
| B2B Checkout Extensions | | | | |
| Payment Gateway Integration | | | | |
| Data Migration | | | | |

**Assessment thresholds:**
- Average < 2.0 → Team needs foundational Trailhead training before project starts
- Average 2.0-3.0 → Team can start with mentoring; pair junior members with senior
- Average 3.0-4.0 → Team is ready; use the framework skills for knowledge gaps
- Average > 4.0 → Expert team; framework provides consistency and acceleration

## Onboarding Timeline

### 2-Week Onboarding Plan

```
WEEK 1: Foundation & Setup
─────────────────────────────────────────────
Day 1:  ● Project kickoff & framework overview
        ● Clone repo, verify .cursor/ directory
        ● Environment setup (VS Code, SFDX, Git)
        
Day 2:  ● Authenticate to dev sandbox/scratch org
        ● Review salesforce-b2b-general.mdc
        ● Review b2b-limitations-workarounds.mdc
        
Day 3:  ● Role-specific skill deep dive (see KT plan)
        ● Run first SFDX deploy to scratch org
        ● Create first test class using data factory
        
Day 4:  ● CI/CD pipeline walkthrough
        ● First PR submission and review
        ● Code review standards training
        
Day 5:  ● Sprint planning simulation
        ● Story estimation exercise (B2B-specific)
        ● Week 1 retrospective

WEEK 2: Domain Knowledge & Vertical Spike
─────────────────────────────────────────────
Day 6:  ● Domain deep dives (per KT plan)
        ● Begin vertical spike planning
        
Day 7:  ● Vertical spike: Apex service + trigger
        ● Vertical spike: LWC component
        
Day 8:  ● Vertical spike: Flow automation
        ● Vertical spike: Integration callout
        
Day 9:  ● Vertical spike: End-to-end testing
        ● Vertical spike: Deployment to QA
        
Day 10: ● Vertical spike demo to team
        ● Gap assessment and remediation plan
        ● Onboarding sign-off
```

## Code Review Standards for B2B Commerce

### Mandatory Review Points

1. **Governor Limit Safety**: Every Apex class must demonstrate bulk safety. Reviewers should verify no SOQL/DML inside loops, no unbounded queries, and adherence to the safe thresholds in `b2b-limitations-workarounds.mdc`.

2. **Security Compliance**: Every SOQL uses `WITH SECURITY_ENFORCED`. Every DML uses `Security.stripInaccessible()`. Every delete operation checks `isDeletable()`. No hardcoded credentials.

3. **B2B Commerce Patterns**: Checkout extensions implement the correct interface (`CartPricing`, `CartInventoryValidation`, etc.). Cart operations use Connect API correctly (max 10 calls per transaction). Order creation defers post-processing to Platform Events.

4. **Test Quality**: Tests contain meaningful assertions (not just `System.assert(true)`). Negative test cases exist. Bulk test cases use 200+ records. Mock callouts are used for all external integrations.

5. **LWC Standards**: Components use `lightning-*` base components where possible. No direct DOM manipulation outside the component shadow. Wire adapters follow B2B commerce patterns. Error states are handled and displayed.

## Documentation Requirements

| Deliverable | Required Documentation | Owner |
|---|---|---|
| Apex Class | JSDoc-style header comment (purpose, author, date) | Developer |
| LWC Component | `README.md` in component folder (props, events, usage) | Developer |
| Integration | Integration Design Document (endpoints, auth, error handling, retry) | Architect |
| Checkout Extension | Extension specification (trigger, input, output, error scenarios) | Tech Lead |
| Flow | Flow description in metadata + decision documentation | Admin |
| Data Migration | Migration plan (source mapping, transformation rules, validation) | DevOps |
| Deployment | Release notes (changes, rollback steps, validation queries) | Tech Lead |
| Security Review | CRUD/FLS audit log, sharing model diagram | Architect |
