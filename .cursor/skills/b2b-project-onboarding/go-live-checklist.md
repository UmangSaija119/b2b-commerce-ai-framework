# Go-Live Checklist for B2B Commerce

## Checklist Overview

This checklist covers seven phases from T-4 weeks through T+1 month post-go-live. Each item includes the responsible role, verification method, and rollback impact if the item fails.

**Legend:**
- **[GATE]** — Blocking item. Go-live cannot proceed until resolved.
- **[CHECK]** — Verification item. Must be confirmed but does not block.
- **[OPT]** — Optional. Recommended but not required for all projects.

---

## Phase 1: Pre-Go-Live (T-4 Weeks)

### UAT Sign-Off

- [ ] **[GATE]** All critical user stories pass UAT acceptance criteria
- [ ] **[GATE]** UAT sign-off document signed by business stakeholders
- [ ] **[CHECK]** All P1/P2 defects resolved; P3/P4 documented with workarounds
- [ ] **[CHECK]** Buyer journey test matrix completed (browse → search → cart → checkout → order)
- [ ] **[CHECK]** Payment flow tested with real gateway sandbox (authorize, capture, void, refund)
- [ ] **[CHECK]** Multi-buyer-group scenarios validated (different pricing, entitlements)
- [ ] **[OPT]** Accessibility audit completed (WCAG 2.1 AA compliance)

### Performance Testing

- [ ] **[GATE]** Load test executed: 50+ concurrent users, 200+ products browsed per minute
- [ ] **[GATE]** Checkout load test: 20+ simultaneous checkout sessions without timeout
- [ ] **[CHECK]** Page load time < 3 seconds for product listing and detail pages
- [ ] **[CHECK]** Search response time < 500ms under normal load
- [ ] **[CHECK]** Cart operations (add/update/remove) complete in < 2 seconds
- [ ] **[CHECK]** No governor limit violations under load (SOQL, DML, CPU, heap)
- [ ] **[CHECK]** Integration callout response times within SLA (< 10s for checkout extensions)

### Security Review

- [ ] **[GATE]** CRUD/FLS enforced on all Apex classes (`WITH SECURITY_ENFORCED`, `stripInaccessible`)
- [ ] **[GATE]** No hardcoded credentials, tokens, or secrets in codebase
- [ ] **[GATE]** All external callouts use Named Credentials
- [ ] **[CHECK]** Sharing model validated (buyer accounts see only their data)
- [ ] **[CHECK]** Guest user profile reviewed (no access to sensitive objects/fields)
- [ ] **[CHECK]** XSS review: no `lwc:inner-html-directive` with user-supplied content
- [ ] **[CHECK]** SOQL injection review: bind variables used, no string concatenation of user input
- [ ] **[OPT]** Salesforce Security Review submitted (required for AppExchange, recommended otherwise)

### Data Migration Dry Run

- [ ] **[GATE]** Full data migration executed in UAT sandbox
- [ ] **[CHECK]** Product count matches source system (± 0 variance)
- [ ] **[CHECK]** Pricing entries match source (spot-check 10% of SKUs)
- [ ] **[CHECK]** Buyer account hierarchy correct (parent-child relationships)
- [ ] **[CHECK]** Entitlement policies correctly restrict product visibility per buyer group
- [ ] **[CHECK]** Search index rebuilt after migration; all products searchable
- [ ] **[CHECK]** Migration duration documented (estimated production migration window)
- [ ] **[CHECK]** Rollback script tested (can revert migration data in UAT)

---

## Phase 2: Pre-Go-Live (T-2 Weeks)

### Load Testing (Production-Scale)

- [ ] **[GATE]** Load test with production-scale data volume (≥80% of expected catalog size)
- [ ] **[CHECK]** Peak traffic simulation: 2x expected daily peak for 30 minutes
- [ ] **[CHECK]** Sustained load test: expected average traffic for 4 hours
- [ ] **[CHECK]** Cart stress test: 500-item cart (platform maximum) processes without timeout
- [ ] **[CHECK]** Concurrent checkout test: 50+ simultaneous checkouts

### Integration Testing (End-to-End)

- [ ] **[GATE]** ERP product sync validated (create, update, deactivate)
- [ ] **[GATE]** Order-to-ERP push validated (order creation triggers ERP order)
- [ ] **[GATE]** Payment gateway production credentials tested (sandbox → production swap)
- [ ] **[CHECK]** Tax engine returns correct tax for test addresses
- [ ] **[CHECK]** Shipping rate calculation returns expected rates per delivery method
- [ ] **[CHECK]** Inventory check callout responds within SLA
- [ ] **[CHECK]** Error handling tested: what happens when each integration is unavailable?
- [ ] **[CHECK]** Retry logic validated for transient failures

### Disaster Recovery Test

- [ ] **[GATE]** Rollback deployment tested (revert to previous metadata version)
- [ ] **[CHECK]** Data backup procedure documented and tested
- [ ] **[CHECK]** Integration failover tested (ERP down → fallback behavior verified)
- [ ] **[CHECK]** Payment gateway failover tested (primary down → error messaging correct)
- [ ] **[CHECK]** Recovery time objective (RTO) documented: max acceptable downtime
- [ ] **[CHECK]** Recovery point objective (RPO) documented: max acceptable data loss

### DNS and Domain Configuration

- [ ] **[GATE]** Custom domain configured in Salesforce Setup
- [ ] **[CHECK]** SSL certificate provisioned and validated
- [ ] **[CHECK]** DNS TTL lowered to 300 seconds (5 minutes) for cutover flexibility
- [ ] **[CHECK]** CDN configuration validated (Salesforce CDN or third-party)
- [ ] **[CHECK]** CSP Trusted Sites configured for all external domains
- [ ] **[OPT]** Vanity URL redirects configured (old store → new store)

---

## Phase 3: Pre-Go-Live (T-1 Week)

### Production Deployment Rehearsal

- [ ] **[GATE]** Full deployment rehearsal completed in UAT (using production deployment script)
- [ ] **[GATE]** Deployment time measured: total duration < maintenance window
- [ ] **[CHECK]** Deployment sequence validated:
  1. Custom Metadata Types
  2. Custom Objects and Fields
  3. Apex Classes and Triggers
  4. LWC Components
  5. Flows and Process Builder
  6. Permission Sets and Profiles
  7. Experience Site metadata
  8. Data scripts (buyer accounts, products, pricing)
  9. Search index rebuild
- [ ] **[CHECK]** Post-deployment validation queries return expected results
- [ ] **[CHECK]** Smoke tests pass after rehearsal deployment

### Rollback Plan

- [ ] **[GATE]** Rollback plan documented with step-by-step instructions
- [ ] **[GATE]** Rollback decision criteria defined (what triggers rollback?)
- [ ] **[GATE]** Rollback owner designated (who makes the call?)
- [ ] **[CHECK]** Rollback estimated time documented (must be < 2 hours)
- [ ] **[CHECK]** Data rollback procedure documented (if applicable)
- [ ] **[CHECK]** Communication template ready for rollback announcement

### Support Team Training

- [ ] **[GATE]** Customer support team trained on B2B Commerce storefront
- [ ] **[CHECK]** Support team can navigate buyer order history and cart details
- [ ] **[CHECK]** Support team knows common error codes and troubleshooting steps
- [ ] **[CHECK]** Escalation matrix distributed to all support staff
- [ ] **[CHECK]** Support runbook created with top 20 expected issues and resolutions

### Monitoring Setup

- [ ] **[GATE]** Error monitoring configured (Apex exception emails, Event Monitoring)
- [ ] **[CHECK]** Governor limit monitoring dashboards deployed
- [ ] **[CHECK]** Integration health check scheduled (ping all Named Credentials every 5 min)
- [ ] **[CHECK]** Alerting thresholds configured:
  - Apex unhandled exceptions > 5/hour → P1 alert
  - Integration callout failures > 10% → P1 alert
  - Page load time > 5 seconds (p95) → P2 alert
  - Failed login attempts > 20/hour → P2 alert
- [ ] **[CHECK]** Log retention policy configured (90 days minimum)
- [ ] **[OPT]** Salesforce Event Monitoring enabled for audit trail

---

## Phase 4: Go-Live Day

### Deployment Sequence

Execute in this exact order. Do not proceed to the next step until the current step is verified.

| Step | Action | Duration | Verify | Rollback |
|---|---|---|---|---|
| 1 | Enable maintenance page / "Store Under Maintenance" banner | 5 min | Page visible to buyers | Remove banner |
| 2 | Deploy Custom Metadata Types | 10 min | Query `__mdt` records | Redeploy previous version |
| 3 | Deploy Custom Objects and Fields | 15 min | `sf project deploy` success | Destructive deploy |
| 4 | Deploy Apex Classes and Triggers | 20 min | All tests pass (85%+ coverage) | Redeploy previous version |
| 5 | Deploy LWC Components | 10 min | Components visible in Experience Builder | Redeploy previous version |
| 6 | Deploy Flows | 10 min | Flow versions activated | Deactivate new, reactivate old |
| 7 | Deploy Permission Sets | 5 min | Assignments verified | Reassign previous version |
| 8 | Deploy Experience Site | 15 min | Site published successfully | Republish previous version |
| 9 | Run data migration scripts | Variable | Validation queries pass | Run rollback data scripts |
| 10 | Rebuild search index | 5-15 min | Products searchable | Wait for index completion |
| 11 | Execute DNS cutover | 5-30 min | Custom domain resolves | Revert DNS records |
| 12 | Warm caches | 10 min | Product pages load in < 2s | N/A |
| 13 | Disable maintenance page | 2 min | Store accessible to buyers | Re-enable if issues found |

### Smoke Test Checklist

Execute immediately after deployment, before opening store to buyers:

- [ ] **Homepage loads** — Experience site homepage renders without errors
- [ ] **Product search** — Search returns results; facets work
- [ ] **Product detail** — Product page shows images, pricing, description
- [ ] **Add to cart** — Item added successfully; cart count updates
- [ ] **Cart page** — All items display; quantities editable; totals correct
- [ ] **Checkout: Shipping** — Shipping address entry works; rates calculated
- [ ] **Checkout: Payment** — Payment form renders; test transaction authorized
- [ ] **Checkout: Place Order** — Order created; confirmation page displays
- [ ] **Order history** — New order appears in buyer's order history
- [ ] **Guest browsing** — Unauthenticated user can browse products (if enabled)
- [ ] **Buyer login** — Buyer can log in and see buyer-specific pricing
- [ ] **Integration health** — ERP, payment, tax, shipping integrations responding
- [ ] **Email delivery** — Order confirmation email received within 5 minutes
- [ ] **Mobile responsive** — Store renders correctly on mobile viewport

### Cache Warming

After search index rebuild, warm critical caches:

1. Browse top 10 category pages to populate category cache
2. View top 20 product detail pages to populate product cache
3. Execute one full checkout to warm checkout extension caches
4. Run shipping rate query for common addresses
5. Verify Platform Cache partition has entries (`Cache.Org.getPartition()`)

### Monitoring Dashboard — Go-Live Day

Keep these metrics visible on a shared screen during go-live:

| Metric | Source | Alert Threshold |
|---|---|---|
| Apex exceptions (last hour) | Event Monitoring / Exception Email | > 5 |
| Integration callout success rate | Custom Apex logging | < 95% |
| Average page load time | Browser performance metrics | > 3s |
| Active checkout sessions | WebCart query (Status = 'Checkout') | > platform capacity |
| Orders created (cumulative) | Order count query | Below expected baseline |
| Failed login attempts | Login History | > 20/hour |
| CPU time per transaction | Apex Limits monitoring | > 80% of limit |
| SOQL queries per transaction | Apex Limits monitoring | > 80 of 100 limit |

---

## Phase 5: Post-Go-Live (T+1 Day)

### Integration Verification

- [ ] **[GATE]** ERP order sync: all orders placed on go-live day synced to ERP
- [ ] **[GATE]** Payment settlement: authorized payments captured successfully
- [ ] **[CHECK]** Tax calculations: spot-check 5 orders for correct tax amounts
- [ ] **[CHECK]** Shipping: orders received shipping tracking numbers from carrier
- [ ] **[CHECK]** Inventory levels: verify inventory decremented after orders
- [ ] **[CHECK]** Product sync: any products updated in ERP reflected in store

### Error Log Review

- [ ] **[GATE]** Review all Apex unhandled exceptions from go-live day
- [ ] **[GATE]** Review integration callout failures — identify root cause for each
- [ ] **[CHECK]** Check for governor limit warnings (approaching but not exceeding limits)
- [ ] **[CHECK]** Review Flow error emails
- [ ] **[CHECK]** Check Event Monitoring for unusual API usage patterns
- [ ] **[CHECK]** Verify no data integrity issues (orphaned records, duplicate entries)

### Email Deliverability

- [ ] **[CHECK]** Order confirmation emails delivered to 100% of buyers
- [ ] **[CHECK]** Shipping notification emails triggered on fulfillment
- [ ] **[CHECK]** Email open/click rates within expected range (no spam folder issues)
- [ ] **[CHECK]** Unsubscribe links functional
- [ ] **[OPT]** SPF, DKIM, and DMARC records validated for custom email domain

### Buyer Acceptance Testing

- [ ] **[CHECK]** 3-5 real buyers complete full purchase journey without assistance
- [ ] **[CHECK]** Buyer feedback collected on checkout experience
- [ ] **[CHECK]** Account-specific pricing displays correctly for each buyer group
- [ ] **[CHECK]** Reorder from history works (if feature enabled)
- [ ] **[CHECK]** Buyer-reported issues logged and triaged

---

## Phase 6: Post-Go-Live (T+1 Week)

### Performance Baseline

- [ ] **[CHECK]** Establish performance baselines (page load, search, checkout times)
- [ ] **[CHECK]** Document peak traffic patterns (day of week, time of day)
- [ ] **[CHECK]** API usage report: identify highest-volume endpoints
- [ ] **[CHECK]** Database storage usage: project growth rate
- [ ] **[CHECK]** Platform Cache hit ratio > 80%
- [ ] **[CHECK]** Compare actual governor limit usage vs. safe thresholds

### User Feedback Collection

- [ ] **[CHECK]** Feedback survey sent to first 50 buyers
- [ ] **[CHECK]** Support ticket analysis: categorize by issue type
- [ ] **[CHECK]** Session replay / analytics reviewed for UX friction points
- [ ] **[CHECK]** Feature request log created from buyer feedback
- [ ] **[CHECK]** Internal team retrospective completed

### Bug Triage Process

Establish ongoing bug management:

| Severity | SLA | Process |
|---|---|---|
| P1 (Store down / checkout broken) | 4-hour fix | War room → hotfix branch → expedited deploy |
| P2 (Feature broken, workaround exists) | 24-hour fix | Bug ticket → next sprint hot item |
| P3 (Cosmetic / minor UX) | Current sprint | Bug ticket → sprint backlog |
| P4 (Enhancement) | Future sprint | Feature request → backlog refinement |

---

## Phase 7: Post-Go-Live (T+1 Month)

### Analytics Review

- [ ] **[CHECK]** Commerce KPI dashboard reviewed:
  - Conversion rate (visitors → orders)
  - Average order value
  - Cart abandonment rate
  - Search-to-purchase funnel
  - Top 10 products by revenue
  - Top 10 search terms
- [ ] **[CHECK]** Revenue reconciliation: Salesforce orders match ERP/accounting
- [ ] **[CHECK]** User adoption metrics: active buyers, login frequency, reorder rate
- [ ] **[CHECK]** Integration uptime report: % availability for each integration

### Optimization Opportunities

- [ ] **[CHECK]** Identify slow SOQL queries (> 500ms) for optimization
- [ ] **[CHECK]** Review Platform Cache usage — add caching for frequently accessed data
- [ ] **[CHECK]** Evaluate search configuration — adjust facets, boosted fields based on usage
- [ ] **[CHECK]** Review category structure — align with actual buyer navigation patterns
- [ ] **[CHECK]** Assess Einstein Recommendations — enable if sufficient data collected
- [ ] **[OPT]** Implement CDN for static assets if not already in place

### Feature Backlog Refinement

- [ ] **[CHECK]** Prioritize buyer-requested features
- [ ] **[CHECK]** Evaluate framework feature flags for next phase:
  - Quick Order CSV Upload
  - Saved Cart / Wishlist
  - Multi-Address Shipping
  - Cart-to-Quote
  - Reorder from History
  - Back-in-Stock Alerts
- [ ] **[CHECK]** Plan Phase 2 roadmap (next 3-6 months)
- [ ] **[CHECK]** Schedule next performance review (T+3 months)

---

## Rollback Procedures

### Metadata Rollback

```
Rollback Decision Criteria:
├── Store is inaccessible to buyers → IMMEDIATE ROLLBACK
├── Checkout is broken (cannot place orders) → IMMEDIATE ROLLBACK
├── Payment processing fails → IMMEDIATE ROLLBACK (revert payment components only)
├── Data integrity issue → PARTIAL ROLLBACK (revert affected metadata + data fix)
├── Performance degradation > 50% → EVALUATE (rollback if not fixable in 2 hours)
└── Cosmetic / minor issues → DO NOT ROLLBACK (hotfix in next deployment)
```

### Rollback Steps

1. **Assess**: Determine scope of failure (full vs. partial rollback)
2. **Communicate**: Notify stakeholders via pre-drafted communication template
3. **Enable Maintenance Mode**: Activate maintenance page / banner
4. **Execute Rollback Deployment**: Deploy previous metadata version
   ```bash
   sf project deploy start --manifest rollback/package.xml --target-org production
   ```
5. **Revert Data Changes**: Run data rollback scripts (if applicable)
6. **Rebuild Search Index**: Trigger search reindex after data revert
7. **Smoke Test**: Execute abbreviated smoke test checklist
8. **Disable Maintenance Mode**: Remove maintenance page
9. **Post-Mortem**: Document root cause, timeline, and prevention measures

### Partial Rollback Matrix

| Failed Component | Rollback Scope | Estimated Time |
|---|---|---|
| Apex Classes | Redeploy previous class versions | 15 min |
| LWC Components | Redeploy previous component versions; republish site | 15 min |
| Flows | Deactivate new flow version; reactivate previous version | 5 min |
| Custom Metadata | Redeploy previous CMT records | 10 min |
| Permission Sets | Reassign previous permission set versions | 10 min |
| Data Migration | Run reversal scripts (delete new, restore backup) | Variable |
| Experience Site | Republish previous site version | 10 min |
| DNS | Revert DNS records to previous values (TTL-dependent) | 5-30 min |

---

## Communication Plan

### Stakeholder Notifications

| Timing | Audience | Channel | Message |
|---|---|---|---|
| T-1 week | Internal team | Email + Slack | Go-live schedule, roles, war room details |
| T-1 day | Buyer admins | Email | Store maintenance window notification |
| Go-live (start) | Internal team | Slack/Teams war room | Deployment started; monitoring link shared |
| Go-live (complete) | Internal team | Slack/Teams war room | Deployment complete; smoke tests passed |
| Go-live +1 hour | Buyer admins | Email | Store is live; welcome message |
| Go-live +1 day | All buyers | Email | New store announcement; quick start guide |
| T+1 week | Internal team | Meeting | Post-go-live retrospective |
| T+1 month | Stakeholders | Report | Go-live metrics and next phase plan |

### Rollback Communication Template

```
Subject: [B2B Commerce] Store Maintenance — Temporary Service Interruption

Dear [Buyer/Stakeholder],

We are performing urgent maintenance on our B2B Commerce store.

Expected Duration: [X hours]
Impact: [Orders placed after HH:MM may need to be re-submitted]
Status Page: [URL]

We apologize for the inconvenience. Our team is working to restore 
full service as quickly as possible.

Next Update: [Time]
Contact: [Support email/phone]
```

---

## Hypercare Support Model

### Week 1: 24/7 Coverage

| Time Block | Coverage | Team |
|---|---|---|
| Business hours (8AM-6PM local) | Full dev team on standby | All developers + QA |
| Evening (6PM-10PM) | 2 developers on call | Rotating dev pair |
| Night/Weekend (10PM-8AM) | 1 developer on call + Architect escalation | Senior dev + Architect |

Response SLAs during hypercare:
- P1: 30-minute response, 4-hour resolution
- P2: 1-hour response, 8-hour resolution
- P3: 4-hour response, next business day resolution

### Weeks 2-4: Business Hours Coverage

| Time Block | Coverage | Team |
|---|---|---|
| Business hours (8AM-6PM local) | 2 developers on standby | Rotating dev pair |
| Off-hours | Architect on call (P1 only) | Solution Architect |

Response SLAs during extended support:
- P1: 1-hour response, 8-hour resolution
- P2: 4-hour response, next business day resolution
- P3: Next business day response

### Month 2+: Standard Support

Transition to standard support model:
- P1: Handled by on-call rotation (existing team process)
- P2-P4: Standard sprint backlog prioritization
- Monthly performance review meetings
- Quarterly security and optimization reviews

### Hypercare Exit Criteria

Hypercare ends when ALL of the following are met:
- [ ] Zero P1 incidents for 5 consecutive business days
- [ ] Integration uptime > 99.5% for 7 consecutive days
- [ ] All go-live P2 defects resolved
- [ ] Performance baselines established and within SLA
- [ ] Support team handling > 80% of tickets without developer escalation
- [ ] Hypercare retrospective completed and action items assigned
