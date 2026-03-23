---
name: b2b-performance
description: Optimize Salesforce B2B Commerce performance including SOQL optimization, caching strategies, governor limit management, and page load optimization. Use when troubleshooting performance issues, optimizing queries, implementing caching, or monitoring governor limits.
---

# B2B Commerce Performance Skill

## Performance Architecture Overview

B2B Commerce performance spans four layers, each with distinct optimization levers:

```
┌─────────────────────────────────────┐
│  Browser / LWC Client              │  ← page load, rendering, client cache
├─────────────────────────────────────┤
│  Experience Cloud / LWR Runtime     │  ← CDN, server-side rendering, SSR cache
├─────────────────────────────────────┤
│  Apex / SOQL / Platform Layer       │  ← query cost, governor limits, Platform Cache
├─────────────────────────────────────┤
│  Data / External Systems            │  ← data volume, indexes, callout latency
└─────────────────────────────────────┘
```

### Key Metrics

| Metric | Target | How to Measure |
|---|---|---|
| Product list page load | < 2 s | Experience Performance dashboard, browser DevTools |
| Product detail page load | < 1.5 s | Lighthouse, WebPageTest |
| Add-to-cart round trip | < 1 s | Custom Apex instrumentation |
| Checkout step transition | < 2 s | Apex debug logs + LWC performance timeline |
| Search results (typed query) | < 1.5 s | Commerce Search analytics |
| SOQL query time (p95) | < 200 ms | Query Plan tool, Event Monitoring |
| Platform Cache hit rate | > 85 % | `Cache.Org.getPartition()` diagnostics |
| CPU time per transaction | < 5 000 ms | `Limits.getCpuTime()` instrumentation |

## Performance Checklist

### Data Layer

- [ ] Identify high-volume objects (Product2, PricebookEntry, CartItem) and verify custom indexes
- [ ] Run Query Plan on all SOQL in services, selectors, and controllers
- [ ] Eliminate non-selective queries (`SELECT ... WHERE Name LIKE '%term%'`)
- [ ] Add skinny tables for Product2 and PricebookEntry if > 500 K records
- [ ] Use `WITH SECURITY_ENFORCED` instead of post-query FLS stripping when possible (lower CPU)

### Apex / Governor Limits

- [ ] Bulkify every trigger handler — no SOQL/DML inside loops
- [ ] Replace synchronous callouts with `Queueable` or Platform Events where latency allows
- [ ] Monitor CPU time in checkout flow; target < 5 000 ms of the 10 000 ms limit
- [ ] Use `Limits` class assertions in tests to catch regressions
- [ ] Cache Custom Metadata via `getAll()` — zero SOQL cost

### Caching

- [ ] Enable Platform Cache and create partitions (`B2BProducts`, `B2BPricing`)
- [ ] Cache frequently-read config data (entitlements, shipping rules) in Org Cache
- [ ] Use Session Cache for buyer-specific data (entitled categories, price book Ids)
- [ ] Set `Cache-Control` headers on product images via CDN
- [ ] Implement cache-aside pattern: check cache → miss → query → put → return

### LWC / Client Side

- [ ] Lazy-load below-the-fold components with `lwc:if` and scroll listeners
- [ ] Use `@wire` with server-side caching adapter where supported
- [ ] Minimize imperative Apex calls on initial render
- [ ] Debounce search inputs (300 ms minimum)
- [ ] Compress and resize product images before upload to CMS or Static Resources
- [ ] Use `lightning-datatable` virtual scrolling for long product lists

### Monitoring & Observability

- [ ] Enable Event Monitoring and subscribe to `ApexExecution`, `LightningPageView`
- [ ] Create custom Big Object or Platform Event for performance telemetry
- [ ] Set up threshold alerts: CPU > 7 000 ms, SOQL rows > 40 000
- [ ] Review `ApexUnexpectedException` events weekly
- [ ] Track storefront Apdex score per page template

## Optimization Priority Matrix

Prioritize efforts by impact and effort:

| Optimization | Impact | Effort | Priority |
|---|---|---|---|
| Add selective indexes on Product2 / PBE fields | High | Low | P0 |
| Bulkify trigger handlers | High | Medium | P0 |
| Enable Platform Cache for catalog data | High | Medium | P1 |
| Lazy-load LWC components | Medium | Low | P1 |
| Move callouts to async (Queueable) | High | Medium | P1 |
| Compress product images | Medium | Low | P1 |
| Implement SOQL for-loop for batch reads | Medium | Low | P2 |
| Cache entitlement/pricing config in Org Cache | Medium | Medium | P2 |
| Skinny tables for high-volume objects | High | High | P2 |
| Async SOQL for analytics queries | Low | Medium | P3 |

## Common Performance Anti-Patterns

| Anti-Pattern | Why It Hurts | Fix |
|---|---|---|
| SOQL inside `for` loop | Hits 100-query limit on bulk ops | Collect Ids, query once before loop |
| `SELECT *` mentality | Unnecessary field reads inflate heap | Select only needed fields |
| Uncached metadata lookups | Repeated queries for static config | `getAll()` + static variable cache |
| Synchronous callout in trigger | Blocks transaction, limits concurrency | Use `@future(callout=true)` or Queueable |
| Large ViewState / component tree | Slow initial paint, high memory | Split into child components, lazy-load |
| No pagination on product list | Queries all products at once | Offset/keyset pagination, LIMIT clause |
| Logging sensitive data for debug | Bloats debug logs, security risk | Use selective log levels, never log PII |

## Monitoring Tools

| Tool | What It Measures | Setup |
|---|---|---|
| Query Plan (Developer Console) | Cost, leading operation type, index usage | Dev Console → Query Editor → Query Plan |
| Event Monitoring | Apex CPU, SOQL, page views, login forensics | Shield or Event Monitoring add-on |
| `Limits` class | In-transaction governor consumption | Instrument Apex: `Limits.getQueries()` etc. |
| Experience Performance | LWR page load times, cache ratios | Experience Builder → Performance tab |
| Salesforce Optimizer | Org-wide health: limits, storage, config | Setup → Optimizer |
| Debug Logs (selective) | Transaction trace for specific users | Setup → Debug Logs → user filter |
| Custom Telemetry (Platform Events) | App-specific metrics pipeline | Publish `PerfMetric__e` from Apex |

## B2B Commerce-Specific Bottlenecks

### Product Search

Commerce Search uses its own index. Common issues:

- **Stale index**: Products added but not indexed → run "Rebuild Index" in store admin
- **Non-indexed fields in filters**: Custom fields need explicit indexing configuration
- **Large category trees**: Flatten deep hierarchies to ≤ 3 levels for navigation speed

### Cart Calculation

Each cart operation can invoke multiple extension points:

```
Add to Cart
 → Pricing Calculator          (SOQL + possibly callout)
 → Inventory Check             (callout)
 → Tax Calculator              (callout)
 → Shipping Calculator         (callout)
 → Cart Validation Service     (SOQL)
```

Optimize by:
- Batching all cart items into a single call per extension
- Caching pricing/tax results for unchanged items
- Running independent extensions in parallel where the framework allows

### Checkout Flow

Checkout is CPU-intensive because it combines pricing, tax, shipping, and payment in one transaction:

- Keep total CPU < 5 000 ms to leave headroom
- Offload post-order processing (ERP sync, email) to Platform Events
- Avoid re-querying data already loaded in prior checkout steps — pass via flow variables

## Reference Files

| Topic | File |
|---|---|
| SOQL optimization, Query Plan, selective queries, B2B query patterns | [soql-optimization.md](./soql-optimization.md) |
| Platform Cache, CDN, client-side caching, cache warming | [caching-strategies.md](./caching-strategies.md) |
| Governor limits, bulkification, async patterns, limit monitoring | [governor-limits-guide.md](./governor-limits-guide.md) |

## Quick Diagnostic Workflow

When a performance issue is reported:

```
1. Identify the slow operation
   └── Is it a page load, button click, background job, or callout?

2. Collect evidence
   ├── Debug log (FINEST for Apex, FINE for DB)
   ├── Query Plan output for suspect SOQL
   ├── Browser DevTools Network + Performance tabs
   └── Limits snapshot: Limits.getQueries(), Limits.getCpuTime()

3. Classify the bottleneck
   ├── Data layer  → see soql-optimization.md
   ├── Caching gap → see caching-strategies.md
   ├── Governor    → see governor-limits-guide.md
   └── Client-side → LWC profiling, asset compression

4. Apply fix, measure delta, deploy
```

## Platform Limitations & Workarounds

### Hard Limits
| Limit | Value | Workaround |
|-------|-------|------------|
| SOQL queries per transaction | 100 (synchronous) | Bulkify queries; collect IDs and query once; use SOQL for-loops for large result sets |
| DML statements per transaction | 150 | Batch DML operations; collect records into lists and perform single DML calls |
| CPU time | 10,000 ms (sync) / 60,000 ms (async) | Offload heavy processing to Queueable/Batch; optimize loops and string operations |
| Heap size | 6 MB (sync) / 12 MB (async) | Use SOQL for-loops instead of loading all records; avoid large JSON deserialization in sync context |
| Describe calls per transaction | 100 | Cache describe results in static variables; use `getAll()` for Custom Metadata |
| Callouts per transaction | 10 (sync) / 100 (async) | Batch callouts; use Queueable chaining for multiple external calls |
| Platform Cache per partition | 10 MB (default) | Request capacity increase via Salesforce Support; partition cache by domain (products, pricing, config) |

### Feature Limitations
| Missing Feature | Impact | Workaround |
|----------------|--------|------------|
| No native query plan visibility in production | Cannot analyze SOQL cost in production org | Use Developer Console Query Plan in sandbox; use Tooling API `query` with `explain` parameter |
| No native cache warming mechanism | Cache is cold after org restart or partition flush | Build scheduled Apex that pre-populates cache with frequently accessed data (products, config) |
| No native performance monitoring dashboard | No out-of-box dashboard for Apex CPU, SOQL, and page load metrics | Build custom dashboard using Event Monitoring data; publish `PerfMetric__e` Platform Events from Apex |
| Skinny tables require Salesforce Support request | Cannot self-service create skinny tables for high-volume objects | File a support case with the target object, fields, and filters; plan 1–2 week lead time |
| Custom indexes require Salesforce Support request | Non-standard indexes cannot be created by admins | File a support case with the field, filter patterns, and query plan output; plan 1–2 week lead time |
| No native CDN for dynamic content | Only static resources are served via CDN | Cache dynamic content in Platform Cache; use `@AuraEnabled(cacheable=true)` for LWC wire calls |

### Cross-Reference
- For complete limits, see `b2b-limitations-bestpractices` skill → `platform-limits.md`
- For known issues, see `b2b-limitations-bestpractices` skill → `known-issues-workarounds.md`

## API Version

All metadata and Apex in this skill targets **API version 59.0+** (Winter '24 and later). Use `sourceApiVersion: "62.0"` in `sfdx-project.json` for new projects.
