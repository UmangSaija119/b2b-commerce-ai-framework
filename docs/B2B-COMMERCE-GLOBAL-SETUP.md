# B2B Commerce — global initial setup & go-live (any project)

**Single source of truth** for Salesforce B2B Commerce (LWR) greenfield setup, framework automation, checkout (including shipping), smoke testing, and **monthly** hygiene. Copy `docs/B2B-COMMERCE-GLOBAL-SETUP.md` into new engagements or keep it in this template repo.

| Also read | Purpose |
|-----------|---------|
| [Salesforce — B2B Commerce: Setting Up Your Environment](https://sfdc.co/B2BAdminGetToKnowSettingUp) | Official Activities 1–9 curriculum |
| Team Quip / Word runbook | Engagement overrides |
| [project/docs/b2b-storefront-no-prices.md](../project/docs/b2b-storefront-no-prices.md) | Pricing / activation / LowestPrice |
| [project/docs/commerce-search-index.md](../project/docs/commerce-search-index.md) | Search rebuild |
| [project/docs/experience-site-members-buyer-profiles.md](../project/docs/experience-site-members-buyer-profiles.md) | Site **Members** for buyers |
| [project/docs/commerce-general-shipping-profile.md](../project/docs/commerce-general-shipping-profile.md) | **General** (declarative) shipping profile — preferred when not using custom Apex |
| [FRAMEWORK-STRUCTURE.md](FRAMEWORK-STRUCTURE.md) | Repo layout, `project/force-app`, sharing the template, `sfdx-build.json` |

---

## Table of contents

1. [Critical: checkout shipping & delivery method](#1-critical-checkout-shipping--delivery-method)  
2. [Authority order](#2-authority-order)  
   - [Golden path (new project, minimal errors)](#golden-path-new-project-minimal-errors)  
3. [Activities 1–9 (curriculum checklist)](#3-activities-19-curriculum-checklist)  
4. [After curriculum — framework store & site](#4-after-curriculum--framework-store--site)  
5. [End-to-end go-live & smoke order](#5-end-to-end-go-live--smoke-order)  
6. [Org example: orgfarm dev](#6-org-example-orgfarm-dev)  
7. [Monthly maintenance](#7-monthly-maintenance)  
8. [Quick command index](#8-quick-command-index)  
9. [Troubleshooting](#9-troubleshooting)  

---

## 1. Critical: checkout shipping & delivery method

### Symptom

Red banner on checkout: *“Sorry, we can't deliver this item to the selected address…”*, **Shipping method** empty, *“Complete this field.”*  
Or: **Select Provider** shows *“There aren't any Apex classes registered for this extension”* — you opened the **custom / extension** path instead of **general** shipping.

### Path A — General shipping profile (declarative) — **default recommendation**

Use Salesforce **shipping profiles** (`ShippingConfigurationSet`) and **standard rates**, **not** custom Apex.

1. Full steps: **[project/docs/commerce-general-shipping-profile.md](../project/docs/commerce-general-shipping-profile.md)**  
2. In the store **Checkout** wizard, choose **General shipping profile** (or equivalent) and select your org’s profile (names vary: *General Shipping Profile*, *Shipping Profile*, *Default*, …). **Do not** select **Custom** / **Shipping Cart & Checkout Calculator** unless you are registering Apex.  
3. Under that profile, configure **shipping rate areas** and **standard shipping rates** for buyer countries/states. If `StandardShippingRate` has no rows for the org, checkout will still fail until you add rates in Setup.  
4. **Unmap** any **shipping Cart Extension** (or legacy shipment integration) on the store if you want profile-only behavior.

### Path B — Custom Apex (this repo)

The storefront can use **two** different shipping mechanisms; modern B2B checkout often shows **Settings → Checkout → Shipping → Shipping – Cart & Checkout**, which is **not** the same as legacy **`CartShippingCharges`**.

| Mechanism | Apex | Wiring |
|-----------|------|--------|
| Legacy shipment integration | **`AstoundShippingCalculator`** | `ensure-checkout-integrations.apex` + **`sfdc_checkout.CartShippingCharges`** |
| **Cart Calculate** (Shipping – Cart & Checkout tile) | **`AstoundShippingCartCalculator`** extends `CartExtension.ShippingCartCalculator` | **Register + map** the extension to the WebStore (automated in `tools/register-shipping-cart-extension.ps1`) |

**Path B checklist:**

1. Deploy shipping calculators and related classes with the rest of `project/force-app/main/default/classes` (engagement-specific names).  
2. **Legacy:** `sf apex run --file project/scripts/ensure-checkout-integrations.apex --target-org YOUR_ALIAS` (newest WebStore).  
3. **Cart Calculate:** `.\tools\register-shipping-cart-extension.ps1 -TargetOrg YOUR_ALIAS -StoreName "B2B Demo Store"` (the script uses **`-u`** for `commerce extension` — those commands do **not** accept `--target-org`).  
4. Ensure shipping charge product: store setup calls **`AstoundB2BStoreSetup.ensureShippingChargeProduct()`**; for older orgs run **`project/scripts/ensure-shipping-charge-product.apex`**.  
5. **Commerce** UI should show the calculator on **Shipping – Cart & Checkout**; start a **new cart** after changes.  
6. **`sf apex run --file project/scripts/diagnose-store.apex`** — review checkout-related output.

Tiered fees in **`AstoundShippingCalculator`** / **`AstoundShippingCartCalculator`** use the same numeric thresholds in the **store currency** (demo: free ≥ 200000, reduced ≥ 50000, else standard — adjust in Apex per project).

---

## 2. Authority order

1. **Quip** / engagement runbook  
2. **This document** + Salesforce Help  
3. Generic `.cursor` skills  

Record exceptions in `project/docs/quip-steps-export.md`.

**Framework entrypoints:** `tools/bootstrap-b2b-org.ps1` · `project/scripts/` · `project/config/`

### Golden path (new project, minimal errors)

Run in order; each step removes a common class of storefront/checkout failures:

| Step | Action |
|------|--------|
| 1 | Authorize org (`sf org login web …`) · complete **Activities 1–9** through Commerce Setup Assistant where your org requires UI. |
| 2 | **Unattended (recommended):** **`.\tools\full-automated-b2b-setup.ps1 -TargetOrg <alias>`** — runs bootstrap, **`create-store-complete.apex`**, waits for queueables, **`activate-commerce-store.apex`**, **`sf community publish`**, network members, search reindex, **`diagnose-store.apex`**. |
| 2b | **Or stepwise:** **`.\tools\bootstrap-b2b-org.ps1`** — settings, Apex, PSL, permsets, network members (if store exists), search reindex, **`ensure-checkout-integrations.apex`**. |
| 3 | **`create-store-complete.apex`** / **`executeFullSetup`** — seeds catalog, pricing, buyer; **`AstoundCommerceStoreActivationQueueable`** + scripts POST store activation after DML; **`AstoundCommerceIntegrationSetup`** wires Path B shipping when **`AstoundShippingCalculator`** is deployed. |
| 4 | **Store channel active** — automated via activation API + queueable; if the org returns **HTTP 404**, Commerce UI activation may still be required for that tenant. |
| 5 | **Shipping [§1](#1-critical-checkout-shipping--delivery-method):** either **General shipping profile** + rate areas + standard rates, **or** Path B: legacy integrations from bootstrap + **`register-shipping-cart-extension.ps1`** after the WebStore exists (included in **`full-automated-b2b-setup.ps1`**); new cart after changes. |
| 6 | **Payment** — one-time per org (Salesforce Payments or external gateway); not scriptable without credentials. |
| 7 | **`sf apex run --file project/scripts/diagnose-store.apex`** — confirm WebStore, pricebooks, shipment integration lines. |
| 8 | Buyer smoke: PLP → cart → checkout → **delivery method** → pay → **Place order**; note order # in **`project/config/store-config.md`**. |

If a step is skipped (e.g. no WebStore yet), rerun the matching script after the store exists.

---

## 3. Activities 1–9 (curriculum checklist)

Official detail: [B2B Commerce: Setting Up Your Environment](https://sfdc.co/B2BAdminGetToKnowSettingUp). Local Word/PDF may mirror the same activities.

### Activity 1 — Environment & CEO role

- [ ] B2B-capable org; admin can log in.  
- [ ] **Setup → Users → Roles** — **CEO** (or equivalent); assign admin user to **CEO** (needed for Community user / self-registration patterns).

### Activity 2 — Experience Cloud & Commerce

- [ ] **Digital Experiences → Settings** — enable **Digital Experiences**; **Allow standard external profiles** for self-registration (per curriculum).  
- [ ] **Commerce → Settings** — **Enable Commerce**; **Refreshed Commerce App** where shown.  
- [ ] Internal admins can open **Experience Cloud Administration** / manage external users — see [experience-cloud-administration-members.md](../project/docs/experience-cloud-administration-members.md).  
- [ ] **`bootstrap-b2b-org.ps1`** deploys `B2B_Store_Setup_Internal_Admin`, Contact layout, settings metadata — **reconcile** UI-only toggles in Setup.

### Activity 3 — Order settings

**B2B Standalone (typical):** **Setup → Order Settings** — **Enable Orders**, **Enhanced Commerce Orders**, **Enable Optional Price Books for Orders** → Save.  
**B2B + OM:** add curriculum flags (negative qty, order events, etc.).

### Activity 4 — OWD

**Setup → Sharing Settings** — **Catalog**, **Electronic Media Group**, **Order Delivery Method**: internal/external **Public Read Only** (per curriculum).

### Activity 5 — Page layouts

Product (Commerce layout): SKU; related lists Categories / Entitlements. Order Delivery Group Summary columns. Account Commerce layout: buyer actions; Contact: Enable/Disable Customer User, Log in to Experience (repo **Contact-Contact Layout** + [contact-commerce-actions-missing.md](../project/docs/contact-commerce-actions-missing.md)). Buyer Group related lists.

### Activity 6 — Commerce Setup Assistant

Run **Prepare Your Org for Salesforce Commerce**; dashboards; Person Accounts for guest if prompted; checkpoint Order Settings / layouts.

### Activity 7 — Buyer UI in Commerce app

**Buyer Account** component on account record page; **Buyer Group Members** on buyer group page (Lightning App Builder).

### Activity 8 — Permission sets

**Buyer** / **Buyer Manager** on admin for testing; **Account Switcher** perm set if needed.  
**Framework:** `assign-b2b-psl.apex`, CommerceAdmin PSL.  
**Demo buyer:** `create-store-complete.apex` / `AstoundB2BBuyerProvisioner` — run `ensure-admin-ceo-role.apex` first; `provision-demo-buyer-for-store.apex` to retry. Password notes in `project/config/store-config.md`.

### Activity 9 — Finalize

Company info (irreversible flags); Order field accessibility; install Commerce dashboards/reports.

---

## 4. After curriculum — framework store & site

Use `project/config/store-config.md` for names/Ids after the WebStore exists.

- [ ] **Bootstrap:** `.\tools\bootstrap-b2b-org.ps1 -TargetOrg <alias>`  
- [ ] **Seed:** `sf apex run --file project/scripts/create-store-complete.apex --target-org <alias>`  
- [ ] **Store Activation:** **Commerce → Settings → Store → Store Activation** (UI is reliable; optional `project/scripts/activate-commerce-store.apex`).  
- [ ] **Experience site** — **Commerce Store (LWR)**; `relink-b2b-demo-store-to-site.apex` if needed; remove orphan WebStores; **`sf community publish`**.  
- [ ] **Members:** **Customer Community Plus** profiles on the site — `tools/ensure-storefront-network-members.ps1`  
- [ ] **Commerce Search — Rebuild**  
- [ ] **Checkout:** Path A — General profile ([commerce-general-shipping-profile.md](../project/docs/commerce-general-shipping-profile.md)); Path B — **`AstoundShippingCalculator`** via **`project/scripts/ensure-checkout-integrations.apex`** or automatic **`runPostCreationSetup`** (see [§1](#1-critical-checkout-shipping--delivery-method))  
- [ ] **Diagnostics:** `sf apex run --file project/scripts/diagnose-store.apex --target-org <alias>`  

**Pricing issues:** [b2b-storefront-no-prices.md](../project/docs/b2b-storefront-no-prices.md) · `fix-b2b-demo-store-complete.apex` · `sync-webstore-pricebooks-lowestprice.apex`

---

## 5. End-to-end go-live & smoke order

1. Deploy metadata if needed: `sf project deploy start --source-dir project/force-app --target-org YOUR_ALIAS --test-level NoTestRun --wait 20`  
2. Confirm §4 complete + **§1 shipping registration**.  
3. Payment: gateway or Salesforce Payments per org — see `.cursor/skills/b2b-payment-integration/`.  
4. As **buyer**, PLP/PDP → cart → checkout → delivery method **selectable** → payment → **Place order**.  
5. Verify: `SELECT Id, OrderNumber, Status, EffectiveDate, TotalAmount FROM Order ORDER BY CreatedDate DESC LIMIT 5` (and `OrderSummary` if your org uses it).  
6. Record smoke order in **`project/config/store-config.md`** (Smoke-order verification table).

---

## 6. Org example: orgfarm dev

- **OAuth:** if port **1717** in use, free it and retry `sf org login web`.  
- **Login:** `sf org login web --alias orgfarm-b2f-dev --instance-url https://orgfarm-b2f495aac9-dev-ed.develop.my.salesforce.com`  
- **Bootstrap / seed / publish / repair** — same commands as [§8](#8-quick-command-index); site label **B2B Demo Storefront** when using the default scripts.

---

## 7. Monthly maintenance

Run on a schedule (e.g. first Monday) for demo/sandbox orgs:

| Step | Action |
|------|--------|
| Health | `sf apex run --file project/scripts/diagnose-store.apex --target-org <alias>` |
| Channel | Commerce → **Store Activation** still **active** |
| Search | Rebuild index if large catalog changes |
| Members | Re-run `tools/ensure-storefront-network-members.ps1` after site clones/refreshes |
| Checkout | Confirm **Shipping** integration still **`AstoundShippingCalculator`** after sandbox refresh |
| Smoke | One test order as buyer; note order # in `store-config.md` |

---

## 8. Quick command index

| Step | Command / location |
|------|-------------------|
| Full unattended setup | `.\tools\full-automated-b2b-setup.ps1 -TargetOrg <alias>` |
| Bootstrap | `.\tools\bootstrap-b2b-org.ps1 -TargetOrg <alias>` |
| CEO role | `project/scripts/ensure-admin-ceo-role.apex` |
| PSL | `project/scripts/assign-b2b-psl.apex` |
| Seed store | `project/scripts/create-store-complete.apex` |
| Relink site | `project/scripts/relink-b2b-demo-store-to-site.apex` *(edit Ids)* |
| Demo buyer | `project/scripts/provision-demo-buyer-for-store.apex` |
| Repair store | `project/scripts/fix-b2b-demo-store-complete.apex` + publish + network members script |
| Store activation | UI + optional `activate-commerce-store.apex` |
| Network members | `tools/ensure-storefront-network-members.ps1` |
| Search reindex | `tools/request-commerce-search-reindex.ps1` |
| Checkout integrations (Path B) | `project/scripts/ensure-checkout-integrations.apex` |
| Pricing defaults | `ensure-store-pricing-ui-defaults.apex` / [b2b-storefront-no-prices.md](../project/docs/b2b-storefront-no-prices.md) |
| Diagnose | `project/scripts/diagnose-store.apex` |

---

## 9. Troubleshooting

| Symptom | First actions |
|---------|----------------|
| **Cannot deliver / no shipping methods** | Prefer [Path A §1](#1-critical-checkout-shipping--delivery-method): **General shipping profile** + rate areas + `StandardShippingRate` rows — [commerce-general-shipping-profile.md](../project/docs/commerce-general-shipping-profile.md). Else Path B: **`AstoundShippingCalculator`**. |
| **No Apex classes registered** (shipping extension modal) | You chose **Custom / extension** shipping — switch to **General shipping profile**, or register a `ShippingCartCalculator` extension |
| Under Construction | Store Activation (Commerce UI) |
| No price / Price Unavailable | [b2b-storefront-no-prices.md](../project/docs/b2b-storefront-no-prices.md) |
| Buyer not on site | [experience-site-members-buyer-profiles.md](../project/docs/experience-site-members-buyer-profiles.md) |
| PLP empty | Search index + entitlements |
| Payment errors | Payment configuration; guest vs buyer |
| GST/tax wrong | `AstoundGSTCalculator` or regional replacement |

---

*Last consolidated: 2026-03-23 — includes shipping calculator fix (`CartDeliveryGroupMethod` insert) and checkout registration requirements.*
