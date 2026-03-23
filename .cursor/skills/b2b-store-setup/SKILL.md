---
name: b2b-store-setup
description: >
  Guide Salesforce B2B Commerce store setup and configuration across LEX,
  Visualforce/CloudCraze, and B2B2C platforms. Use when setting up a new B2B
  store, configuring buyer groups, entitlements, Experience Builder sites, or
  migrating between B2B Commerce platforms.
---

# B2B Commerce Store Setup Skill

**Canonical setup & go-live (any project):** [`docs/B2B-COMMERCE-GLOBAL-SETUP.md`](../../../docs/B2B-COMMERCE-GLOBAL-SETUP.md) · **Agent:** `.cursor/rules/agent-b2b-initial-store-setup.mdc`

## Platform Decision Tree

Use this decision tree to determine the correct platform before beginning setup.

```
Is this a net-new B2B implementation (no legacy CloudCraze)?
├── YES
│   ├── Do you need both B2B and B2C in a single storefront?
│   │   ├── YES → B2B2C Commerce  →  see b2b2c-store-setup.md
│   │   └── NO  → B2B Commerce on Lightning Experience (LWR)  →  see lex-store-setup.md
│   └── (Edge case) Customer explicitly requires Visualforce/Aura?
│       └── YES → Discourage; recommend LEX. Document justification if proceeding.
└── NO  (existing CloudCraze / Visualforce store)
    ├── Is migration to LEX planned within 12 months?
    │   ├── YES → Start LEX store in parallel  →  see lex-store-setup.md
    │   │         Plan data migration           →  see visualforce-store-setup.md § Migration
    │   └── NO  → Maintain Visualforce store    →  see visualforce-store-setup.md
    └── Is there a hybrid requirement (B2B + B2C)?
        └── YES → Plan B2B2C migration          →  see b2b2c-store-setup.md
```

### Platform Comparison Matrix

| Capability                  | LEX (LWR)           | Visualforce (CC)     | B2B2C               |
|-----------------------------|----------------------|----------------------|----------------------|
| Standard B2B Commerce objs  | Native               | Mapped via CC objs   | Native               |
| Experience Builder support  | Full (LWR template)  | Limited              | Full (LWR template)  |
| LWC component model         | Full                 | Visualforce pages    | Full                 |
| Guest browsing              | Supported            | Custom build         | Supported            |
| B2C checkout                | Not designed for     | Not designed for     | Native               |
| Salesforce investment       | Active development   | Maintenance mode     | Active development   |
| Upgrade path                | Current platform     | Migrate to LEX/B2B2C | Current platform     |

---

## Day Zero: Initial Setup (Bare Org → Working Store)

If you are starting from a completely fresh org, use the **Initial Setup Guide** first.
This covers everything BEFORE you can even create a store:

1. **Verify Salesforce edition** — Enterprise, Unlimited, Performance, or Developer Edition
2. **Check licenses** — B2B Commerce license + Customer Community Plus licenses
3. **Enable Commerce toggle** — **Setup → Feature Settings → Commerce → Settings → Enable Commerce ON** ← MOST COMMONLY MISSED STEP
4. **Order Settings (templates + checkout)** — **Setup → Feature Settings → Sales → Order Settings**: turn **ON** **Enable Orders**, **Enable Enhanced Commerce Orders**, and **Enable Optional Price Books for Orders** → **Save** after each. Without these, **B2B Commerce (LWR)** may not appear under **Digital Experiences → All Sites → New** (and checkout-related flows can be incomplete). **Enhanced Commerce Orders** is typically irreversible once enabled (UI warning).
5. **Enable Digital Experiences** — Setup → Digital Experiences → Settings
6. **Assign B2B Commerce PSL + CommerceAdmin permission set** to your admin user
7. **Enable Multi-Currency** (if needed) — IRREVERSIBLE, do it now if you might need it later
8. **Create the WebStore** — via `@salesforce/commerce` CLI plugin (recommended) or Setup UI
9. **Create sample products, categories, pricing** — seed data for first test
10. **Set up buyer access** — Account → BuyerAccount → BuyerGroup → Entitlements
11. **Create a portal user** — Contact + Community User + Permission Set
12. **Build search index** — Setup → Commerce → Commerce Search → Rebuild
13. **Publish and smoke test** — Verify products visible, add to cart works

### Store Creation Methods

| Org Type | Method | Fully Automated? |
|----------|--------|-----------------|
| **Scratch Org** | `sf commerce store create` CLI plugin | Yes (requires Dev Hub) |
| **Dev Edition / Sandbox / Production** | Setup UI Wizard | No (3 clicks required) |

**For Scratch Orgs** (CI/CD pipelines, automated testing):
```bash
sf plugins install @salesforce/commerce
sf commerce store create -n "[Store Name]" -o b2b -u [SCRATCH_ORG] -v [DEVHUB]
```

**For Persistent Orgs** (Dev Edition, Sandbox, Production):
```bash
# Open the store creation page directly
sf org open --target-org [ALIAS] --path "/lightning/setup/CommerceSetupAssistant/home"
# Then: New Store → B2B Commerce template → Enter name → Create
```

The B2B Commerce template is NOT available through `sf community create`, the
Connect REST API, or ConnectApi Apex. For persistent orgs, the Setup UI wizard
is the only method to create a store with the correct template and pages.

→ **Full step-by-step**: [initial-setup-guide.md](./initial-setup-guide.md)  
→ **Project master checklist** (when `project/` exists): `docs/B2B-COMMERCE-GLOBAL-SETUP.md` — bookmark `project/docs/initial-store-setup.md` — [Salesforce curriculum](https://sfdc.co/B2BAdminGetToKnowSettingUp) · [Quip](https://quip.com/uyBgAGZ4JwYG)
→ Includes a **complete automation script** (`B2BInitialStoreSetup` Apex class) that sets up products, pricing, buyer groups, and entitlements in one execution.

---

## Quick-Start Checklist — LEX Store (LWR)

For teams that already have B2B Commerce enabled and want to add a new store:

1. **Create the WebStore** — Setup → Commerce → Stores → New Store
2. **Create Experience Builder site** — use the *B2B Commerce (LWR)* template
3. **Configure Buyer Accounts** — activate BuyerAccount records for target Accounts
4. **Create Buyer Groups** — add BuyerGroupMembers linking Accounts
5. **Map Store to Buyer Group** — insert WebStoreBuyerGroup junction records
6. **Set up Entitlement Policies** — create CommerceEntitlementPolicy, assign products and buyer groups
7. **Configure catalog** — link ProductCatalog → ProductCategory → Product2 → PricebookEntry
8. **Publish the site** — Experience Builder → Publish; verify storefront loads

→ Full details: [lex-store-setup.md](./lex-store-setup.md)

---

## Quick-Start Checklist — Visualforce / CloudCraze

1. **Install CloudCraze managed package** — ensure compatible Salesforce edition
2. **Run CC Admin setup wizard** — configure E_StoreFront__c record
3. **Create CC_PriceList__c** — associate with storefront
4. **Create CC_Category__c hierarchy** — top-level and child categories
5. **Create CC_Product__c records** — link to categories and price list items
6. **Configure Visualforce pages** — apply overrides and custom controllers
7. **Assign permission sets** — CC_Admin, CC_Buyer

→ Full details: [visualforce-store-setup.md](./visualforce-store-setup.md)

---

## Quick-Start Checklist — B2B2C Store

1. **Create the WebStore** — select the *B2B2C Commerce* template
2. **Create Experience Builder site** — configure dual-persona layout
3. **Enable guest checkout** — Setup → Commerce → Guest Checkout Settings
4. **Configure Buyer Accounts** — same as LEX; also configure consumer accounts
5. **Set up Account Switching component** — add to header for persona toggle
6. **Create separate entitlement policies** — one for B2B buyers, one for B2C consumers
7. **Assign Community user licenses** — ensure sufficient Customer Community Plus licenses
8. **Publish and test both personas** — verify B2B and B2C flows end-to-end

→ Full details: [b2b2c-store-setup.md](./b2b2c-store-setup.md)

---

## Common Pitfalls

### 1. Missing Buyer Group → Store mapping
**Symptom:** Authenticated buyer sees "no products" or gets access errors.
**Fix:** Verify a `WebStoreBuyerGroup` record exists linking the store to the buyer's group.

```sql
SELECT Id, WebStoreId, BuyerGroupId
FROM WebStoreBuyerGroup
WHERE WebStoreId = '<storeId>'
```

### 2. Entitlement Policy not assigned to Buyer Group
**Symptom:** Products visible in admin but not in storefront.
**Fix:** Create `CommerceEntitlementBuyerGroup` linking the policy to each buyer group.

### 3b. Commerce store not activated (Under Construction)
**Symptom:** Buyers see **Under Construction**, or pricing/search behave as if the channel is off — even when **Experience** site is Live.
**Fix:** **Commerce → Settings → Store → Store Activation** (primary). **`requestCommerceStoreActivation` / `activate-commerce-store.apex`** POST the Management API only when your org exposes it (often **HTTP 404**). **`executeFullSetup`** / **`runPostCreationSetup`** log a **mandatory** UI reminder; **`diagnose()`** repeats it per WebStore.

### 3. Pricebook not associated with WebStore (or too many books under `LowestPrice`)
**Symptom:** Products show $0.00 or **Price unavailable** on PDP.
**Fix:** Ensure `WebStorePricebook` links the books buyers need (List / negotiated + any tier used in strategy). With **`PricingStrategy = LowestPrice`**, an **extra** linked book that lacks `PricebookEntry` for many SKUs breaks pricing for those products — prune to buyer-group books + full-coverage List/Premium (see `project/docs/b2b-storefront-no-prices.md` §4).

```sql
SELECT Id, WebStoreId, Pricebook2Id, IsActive
FROM WebStorePricebook
WHERE WebStoreId = '<storeId>'
```

### 4. Experience site not published after metadata changes
**Symptom:** Storefront shows old layout or broken components.
**Fix:** Always re-publish after changes: Experience Builder → Publish.

### 5. Guest user profile missing object permissions
**Symptom:** Unauthenticated users get "Insufficient Privileges."
**Fix:** Edit the guest user profile: add Read access to Product2, ProductCategory, PricebookEntry, and relevant custom objects.

### 6. CloudCraze objects not mapped during migration
**Symptom:** Data exists in CC_Product__c but not in Product2 after migration.
**Fix:** Follow the data mapping table in `visualforce-store-setup.md` § Migration.

### 7. B2B2C persona entitlements overlapping
**Symptom:** B2C consumers see B2B-only pricing or products.
**Fix:** Use separate entitlement policies per persona; never share a single policy across both.

### 8. API version mismatch
**Symptom:** `ConnectApi` methods throw `UnsupportedOperationException`.
**Fix:** Ensure Apex class API version ≥ 59.0. Pin to 62.0 in `sfdx-project.json`.

### 9. Standard Price Book on `WebStorePricebook` / `BuyerGroupPricebook`
**Symptom:** `Insert failed ... Standard Price Book isn't available to stores or buyer groups`.
**Fix:** Use a **custom** price book (duplicate list prices there). Platform `IsStandard = true` price books cannot be linked to B2B stores or buyer groups.

---

## Platform Limitations & Workarounds

### Hard Limits

| Limit | Value | Workaround |
|-------|-------|------------|
| Max stores per org | 100 | One store per brand/region; share catalogs via WebStoreCatalog |
| Max buyer groups per store | 100 | Consolidate groups; use entitlement policies for fine-grained control |
| Max entitlement policies per store | 100 | Combine policies; avoid per-product policies |
| Max pages per Experience site | 500 | Use dynamic components with URL parameters |
| Max custom domains per org | Varies by edition | Share domains across stores with path-based routing |

### Feature Limitations

| Missing Feature | Impact | Workaround |
|----------------|--------|------------|
| No native multi-store admin console | Each store must be configured individually | Use Custom Metadata + Apex scripts for bulk store config |
| LWR sites do not support Aura components | Cannot reuse Aura components from internal apps | Rebuild as LWC; wrap Aura in iframe only as last resort (not recommended) |
| LWR sites do not support Visualforce pages | No VF embeds in B2B storefronts | Use LWC exclusively; move VF logic to Apex services |
| Guest user cannot add to cart | Anonymous shopping is browse-only | Show "Login to purchase" CTA; use cookies for recently-viewed |
| Session timeout is org-level | Cannot set per-store timeouts | Set org-wide timeout to longest needed; warn buyers before expiry |
| No native theme inheritance between stores | Each store must be styled independently | Create shared CSS static resource; import in each store theme |
| Experience Builder publish can take 5-10 min | Delays after config changes | Plan publish cycles; never publish during peak hours |
| CloudCraze is in maintenance mode | No new features; only critical patches | Migrate to LEX/B2B2C within 12 months |

### Cross-Reference

- For complete platform limits, see `b2b-limitations-bestpractices` skill → `platform-limits.md`
- For known issues and workarounds, see `b2b-limitations-bestpractices` skill → `known-issues-workarounds.md`
- For multi-store architecture patterns, see `b2b-complex-scenarios` skill → `multi-store-architecture.md`

---

## Reference Files

| File | Content |
|------|---------|
| [initial-setup-guide.md](./initial-setup-guide.md) | **Day Zero**: Bare org → working store (prerequisites, first products, automation script) |
| [lex-store-setup.md](./lex-store-setup.md) | Full LEX (LWR) store setup guide |
| [visualforce-store-setup.md](./visualforce-store-setup.md) | CloudCraze setup and migration guide |
| [b2b2c-store-setup.md](./b2b2c-store-setup.md) | B2B2C dual-persona store guide |

---

## Usage Notes

- Always confirm the target platform using the decision tree before starting setup.
- ALWAYS check `b2b-limitations-workarounds.mdc` rule for platform constraints before making decisions.
- Follow the security standards in `.cursor/rules/security-standards.mdc` for all Apex and LWC code.
- Follow the naming conventions in `.cursor/rules/salesforce-b2b-general.mdc`.
- When generating Apex code, use API version 62.0 unless the org explicitly requires an older version.
- For multi-store architectures, each store requires its own buyer group mappings and entitlement policies.
- For team onboarding, see `b2b-project-onboarding` skill.
