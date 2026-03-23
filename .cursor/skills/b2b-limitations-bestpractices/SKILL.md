---
name: b2b-limitations-bestpractices
description: >
  Comprehensive reference for all Salesforce B2B Commerce platform limitations,
  known issues, proven workarounds, and best practices. Use ALWAYS before making
  architecture decisions, when encountering unexpected behavior, when a feature
  seems missing, or when optimizing B2B Commerce implementations. This is the
  master knowledge base for B2B Commerce constraints.
---

# B2B Commerce Limitations & Best Practices — Master Knowledge Base

Every agent in the framework MUST consult this skill before recommending architecture,
writing code that touches platform boundaries, or advising on feature feasibility.

---

## Quick Limitation Lookup Index

Jump to the area you need. Each entry links to the detailed reference file.

### Store & Experience Cloud

| # | Limitation | Detail |
|---|-----------|--------|
| S1 | Max 100 stores per org | [platform-limits.md § Store Limits](./platform-limits.md) |
| S2 | Max 500 pages per Experience site | [platform-limits.md § Store Limits](./platform-limits.md) |
| S3 | LWR sites: LWC only — no Aura, no Visualforce | [known-issues-workarounds.md § Experience Builder](./known-issues-workarounds.md) |
| S4 | Session timeout fixed at org level, not per-store | [known-issues-workarounds.md § Experience Builder](./known-issues-workarounds.md) |
| S5 | Limited theme support in LWR — CSS custom props only | [known-issues-workarounds.md § Experience Builder](./known-issues-workarounds.md) |

### Product & Catalog

| # | Limitation | Detail |
|---|-----------|--------|
| P1 | Max 10M products per catalog | [platform-limits.md § Product & Catalog Limits](./platform-limits.md) |
| P2 | Max 10K categories per catalog | [platform-limits.md § Product & Catalog Limits](./platform-limits.md) |
| P3 | Max 5-level category depth | [platform-limits.md § Product & Catalog Limits](./platform-limits.md) |
| P4 | 30 searchable + 20 filterable index fields | [platform-limits.md § Search Limits](./platform-limits.md) |
| P5 | Search reindex delay: 5–15 min | [known-issues-workarounds.md § Commerce Search](./known-issues-workarounds.md) |
| P6 | No native inventory object | [known-issues-workarounds.md § Missing Features](./known-issues-workarounds.md) |

### Pricing

| # | Limitation | Detail |
|---|-----------|--------|
| PR1 | Max 100 price books per store | [platform-limits.md § Pricing Limits](./platform-limits.md) |
| PR2 | Max 500 promotions per store | [platform-limits.md § Pricing Limits](./platform-limits.md) |
| PR3 | No native bundle/kit pricing | [known-issues-workarounds.md § Missing Features](./known-issues-workarounds.md) |
| PR4 | Price book priority confusion (lowest wins) | [known-issues-workarounds.md § Pricing Issues](./known-issues-workarounds.md) |

### Cart & Checkout

| # | Limitation | Detail |
|---|-----------|--------|
| C1 | Max 500 items per cart | [platform-limits.md § Cart & Checkout Limits](./platform-limits.md) |
| C2 | Max 10 Connect API calls per transaction | [platform-limits.md § Cart & Checkout Limits](./platform-limits.md) |
| C3 | `startCartProcessAsync` runs SYNCHRONOUSLY | [known-issues-workarounds.md § Checkout Issues](./known-issues-workarounds.md) |
| C4 | No partial checkout (inventory: all-or-nothing) | [known-issues-workarounds.md § Checkout Issues](./known-issues-workarounds.md) |
| C5 | No native cart-to-quote conversion | [known-issues-workarounds.md § Missing Features](./known-issues-workarounds.md) |
| C6 | No native saved cart / wishlist UI | [known-issues-workarounds.md § Missing Features](./known-issues-workarounds.md) |

### Payment

| # | Limitation | Detail |
|---|-----------|--------|
| PM1 | No native PO payment method | [known-issues-workarounds.md § Missing Features](./known-issues-workarounds.md) |
| PM2 | Single authorize/capture per transaction | [platform-limits.md § Payment Limits](./platform-limits.md) |
| PM3 | Authorization hold durations vary by gateway | [known-issues-workarounds.md § Payment Issues](./known-issues-workarounds.md) |

### Order Management

| # | Limitation | Detail |
|---|-----------|--------|
| O1 | Cart-to-order runs in single transaction | [platform-limits.md § Order Limits](./platform-limits.md) |
| O2 | No native reorder button | [known-issues-workarounds.md § Missing Features](./known-issues-workarounds.md) |
| O3 | Order status transition constraints | [known-issues-workarounds.md § Order Issues](./known-issues-workarounds.md) |

### Search

| # | Limitation | Detail |
|---|-----------|--------|
| SR1 | Max 10 facets displayed | [platform-limits.md § Search Limits](./platform-limits.md) |
| SR2 | Stale index after product/price changes | [known-issues-workarounds.md § Commerce Search](./known-issues-workarounds.md) |
| SR3 | Zero-result queries with valid products | [known-issues-workarounds.md § Commerce Search](./known-issues-workarounds.md) |

### Integration

| # | Limitation | Detail |
|---|-----------|--------|
| I1 | 100 callouts per transaction (batch), 10 sync | [platform-limits.md § Integration Limits](./platform-limits.md) |
| I2 | 6 MB HTTP response limit (12 MB async) | [platform-limits.md § Integration Limits](./platform-limits.md) |
| I3 | 150 Platform Events per transaction | [platform-limits.md § Integration Limits](./platform-limits.md) |
| I4 | CDC gap detection issues | [known-issues-workarounds.md § Integration Issues](./known-issues-workarounds.md) |

### UI / LWC

| # | Limitation | Detail |
|---|-----------|--------|
| U1 | Lightning Locker: no DOM access outside component | [known-issues-workarounds.md § LWC Issues](./known-issues-workarounds.md) |
| U2 | Wire adapter caching and stale data | [known-issues-workarounds.md § LWC Issues](./known-issues-workarounds.md) |
| U3 | No native quick order / CSV upload | [known-issues-workarounds.md § Missing Features](./known-issues-workarounds.md) |
| U4 | No native multi-address shipping UI | [known-issues-workarounds.md § Missing Features](./known-issues-workarounds.md) |

### Security & Performance

| # | Limitation | Detail |
|---|-----------|--------|
| SP1 | Guest users: browse-only, no cart/checkout/prices | [platform-limits.md § User & Access Limits](./platform-limits.md) |
| SP2 | 100 SOQL / 150 DML / 10s CPU per sync transaction | [platform-limits.md § Performance Limits](./platform-limits.md) |
| SP3 | No native MOQ enforcement | [known-issues-workarounds.md § Missing Features](./known-issues-workarounds.md) |

---

## Top 20 Most Impactful Limitations

These are the limitations most likely to cause production incidents if ignored.

| Rank | Limitation | Workaround Pointer |
|------|-----------|-------------------|
| 1 | No native inventory object — must build custom | Custom object or OCI add-on → [known-issues § 1](./known-issues-workarounds.md) |
| 2 | `startCartProcessAsync` runs synchronously (misleading name) | Design for sync; keep callouts < 10s → [known-issues § Checkout](./known-issues-workarounds.md) |
| 3 | Max 500 cart items — large orders truncated | Split carts or CSV quick-order → [platform-limits § Cart](./platform-limits.md) |
| 4 | Search reindex delay (5–15 min) | Cache-aside pattern + user notification → [known-issues § Search](./known-issues-workarounds.md) |
| 5 | 10 Connect API calls per transaction | Batch DML instead of looping `addToCart` → [platform-limits § Cart](./platform-limits.md) |
| 6 | No native PO payment | Custom `PurchaseOrder__c` + checkout component → [known-issues § Payment](./known-issues-workarounds.md) |
| 7 | Guest users cannot add to cart or see buyer prices | Login wall before cart; guest browse only → [platform-limits § User](./platform-limits.md) |
| 8 | Cart-to-order runs in single transaction (governor limits) | Minimize DML; use Platform Events for post-processing → [best-practices § Architecture](./best-practices-guide.md) |
| 9 | LWR sites: LWC only — no Aura or Visualforce | Rewrite Aura/VF components as LWC → [known-issues § Experience](./known-issues-workarounds.md) |
| 10 | No native bundle/kit pricing | Custom pricing calculator → [known-issues § Pricing](./known-issues-workarounds.md) |
| 11 | Max 100 price books per store | Custom pricing calculator for > 100 tiers → [platform-limits § Pricing](./platform-limits.md) |
| 12 | Checkout inventory validation is all-or-nothing | Show per-item availability; allow removal → [known-issues § Checkout](./known-issues-workarounds.md) |
| 13 | No native reorder | Custom LWC + Apex clone → [known-issues § Order](./known-issues-workarounds.md) |
| 14 | No native cart-to-quote | Custom Apex mapping → [known-issues § Cart](./known-issues-workarounds.md) |
| 15 | Session timeout cannot be per-store | Org-level setting affects all stores → [known-issues § Experience](./known-issues-workarounds.md) |
| 16 | Max 5-level category depth | Flatten to 3–4 levels; use search → [platform-limits § Product](./platform-limits.md) |
| 17 | Multi-currency must be designed from day one | Retrofitting is extremely painful → [best-practices § Pricing](./best-practices-guide.md) |
| 18 | 6 MB HTTP callout response limit | Paginate or compress payloads → [platform-limits § Integration](./platform-limits.md) |
| 19 | No native saved cart / wishlist UI | Custom LWC with `WebCart.Type = 'Wishlist'` → [known-issues § Cart](./known-issues-workarounds.md) |
| 20 | Promotion stacking conflicts | Define explicit stacking rules → [known-issues § Pricing](./known-issues-workarounds.md) |

---

## 10 Golden Rules for B2B Commerce

1. **Always implement fallback pricing** — if the ERP callout fails, fall back to Pricebook price. Never let a buyer see a zero or error price.
2. **Always bulkify cart operations** — never loop `addToCart` Connect API calls. Use Apex DML for bulk cart manipulation.
3. **Always use Platform Events for post-order processing** — never make synchronous callouts after order creation. The cart-to-order transaction is governor-limit sensitive.
4. **Always cache external data** — product specs, shipping rates, tax rates should be cached via Platform Cache or custom objects. External callouts are slow and limited.
5. **Never store sensitive data in CartItem custom fields** — cart data is visible in debug logs and Commerce Diagnostics.
6. **Never hardcode store, buyer group, or price book IDs** — use Custom Metadata Types for configuration. Hardcoded IDs break across environments.
7. **Always test with 200+ cart items** — this validates governor limit compliance and reveals bulkification failures.
8. **Always design for multi-currency from day one** — retrofitting multi-currency into an existing B2B implementation requires significant rework.
9. **Always check this skill before assuming a feature exists** — B2B Commerce has many gaps (inventory, MOQ, PO, reorder, wishlist) that require custom development.
10. **Always enforce CRUD/FLS in Apex** — checkout extensions run in system context. Use `WITH SECURITY_ENFORCED` and `Security.stripInaccessible()` on every query and DML.

---

## When to Use This Skill

```
Am I making an architecture decision?
 └── YES → Check platform-limits.md for hard limits
     └── Then check best-practices-guide.md for recommended patterns

Am I encountering unexpected behavior or errors?
 └── YES → Check known-issues-workarounds.md for symptoms & root causes

Does the user story require a feature that might not exist natively?
 └── YES → Check known-issues-workarounds.md § Missing Features

Am I building a checkout extension or cart customization?
 └── YES → Check platform-limits.md § Cart & Checkout
     └── Check known-issues-workarounds.md § Checkout Issues

Am I integrating with an external system?
 └── YES → Check platform-limits.md § Integration Limits
     └── Check best-practices-guide.md § Integration Best Practices

Am I writing Apex or LWC for the storefront?
 └── YES → Check best-practices-guide.md § Development Best Practices
     └── Check platform-limits.md § Performance Limits
```

---

## Reference Files

| Topic | File |
|-------|------|
| Every hard platform limit with exact numbers and workarounds | [platform-limits.md](./platform-limits.md) |
| Known issues, missing features, and proven workarounds | [known-issues-workarounds.md](./known-issues-workarounds.md) |
| Comprehensive best practices organized by domain | [best-practices-guide.md](./best-practices-guide.md) |

## Cross-References

- **Always-applied rule**: `b2b-limitations-workarounds.mdc` — the condensed version of this skill that is applied to EVERY agent response. This skill expands on that rule with deeper detail, code samples, and exhaustive coverage.
- **Related skills**: `b2b-cart-checkout`, `b2b-pricing`, `b2b-integration-architect`, `b2b-performance`, `b2b-security`

## API Version

All metadata and Apex in this skill targets **API version 59.0+** (Winter '24 and later). Use `sourceApiVersion: "62.0"` in `sfdx-project.json` for new projects.
