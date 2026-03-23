---
name: b2b-localization
description: Implement multi-language and multi-currency support for Salesforce B2B Commerce stores including Translation Workbench, custom labels, product translations, and currency management. Use when internationalizing B2B stores, setting up translations, or configuring multi-currency.
---

# B2B Commerce Localization Skill

## Multi-Language Strategy Overview

Salesforce B2B Commerce internationalization spans several layers, each requiring its own translation approach:

```
Storefront Localization Layers
 │
 ├── Platform Layer
 │    ├── Translation Workbench     → Standard / custom field labels & picklist values
 │    ├── Custom Labels             → UI strings referenced in LWC, Apex, Flows
 │    └── Language Settings         → Supported languages for the org
 │
 ├── Content Layer
 │    ├── Product data              → Product2.Name, Description (per-language records or fields)
 │    ├── Category names            → ProductCategory.Name translations
 │    ├── CMS Content               → Multi-language CMS workspaces
 │    └── Experience Builder pages  → Per-language page variants
 │
 ├── Component Layer (LWC)
 │    ├── @salesforce/label imports → Custom labels auto-resolve to user locale
 │    ├── Intl API                  → Number, date, currency formatting
 │    └── lightning-formatted-*     → Locale-aware display components
 │
 └── Communication Layer
      ├── Email templates           → Locale-specific template variants
      ├── Notifications             → Translated notification text
      └── Error messages            → Custom label-driven error strings
```

### Supported Language Configuration

| Setting | Location | Purpose |
|---|---|---|
| Default Language | Setup → Company Information | Org-wide default |
| Platform Languages | Setup → Translation Workbench → Translation Settings | Which languages are available for translation |
| User Language | User record → `LanguageLocaleKey` | Per-user UI language |
| Experience Site Language | Experience Builder → Settings → Languages | Languages available in the storefront |

### Language Resolution Order

```
1. User's LanguageLocaleKey (logged-in users)
2. Guest user language (from browser Accept-Language header)
3. Experience Site default language
4. Org default language
```

## Multi-Currency Configuration

Salesforce B2B Commerce supports multi-currency when enabled at the org level:

```
Multi-Currency Architecture
 │
 ├── CurrencyType (org-level exchange rates)
 │    ├── IsoCode (USD, EUR, GBP, etc.)
 │    ├── ConversionRate (relative to corporate currency)
 │    └── IsActive
 │
 ├── DatedConversionRate (Advanced Currency Management)
 │    ├── IsoCode
 │    ├── StartDate
 │    ├── NextStartDate
 │    └── ConversionRate
 │
 ├── Pricebook2 → PricebookEntry
 │    └── CurrencyIsoCode per entry
 │    └── Separate entries for each currency
 │
 ├── WebCart → CartItem
 │    └── CurrencyIsoCode inherited from buyer account or store setting
 │
 └── Order → OrderItem
      └── CurrencyIsoCode locked at order creation
```

### Currency Resolution for B2B Buyers

```
1. Buyer Account.CurrencyIsoCode
   └── Sets the default currency for carts and orders

2. PricebookEntry lookup
   └── Must have an entry matching the buyer's currency
   └── If no match, product shows "No price available"

3. Cart creation
   └── Cart.CurrencyIsoCode = buyer account currency
   └── All CartItem prices resolved in this currency

4. Order conversion
   └── Order.CurrencyIsoCode = Cart.CurrencyIsoCode
   └── Exchange rate snapshot taken at conversion time (if dated rates enabled)
```

## Localization Checklist

### Language Setup

- [ ] Enable Translation Workbench in Setup
- [ ] Add all target languages in Translation Settings
- [ ] Assign translators per language
- [ ] Enable languages on the Experience Site in Experience Builder → Settings
- [ ] Set the default language for the Experience Site
- [ ] Configure language picker component on the storefront

### Custom Labels

- [ ] Create custom labels for all UI strings used in LWC and Apex
- [ ] Add translations for each label via Translation Workbench or metadata
- [ ] Use `import label from '@salesforce/label/c.LabelName'` in LWC
- [ ] Avoid hardcoded strings in components and Apex messages

### Product & Catalog Data

- [ ] Translate Product2 Name and Description fields
- [ ] Translate ProductCategory names
- [ ] Translate picklist values (e.g., product type, status)
- [ ] Set up CMS workspace with multi-language content
- [ ] Translate CMS-driven rich text and media labels

### Currency Setup

- [ ] Enable Multi-Currency in Setup → Company Information
- [ ] Enable Advanced Currency Management if dated exchange rates are needed
- [ ] Add and activate required CurrencyType records
- [ ] Create PricebookEntry records for each product × currency combination
- [ ] Set `CurrencyIsoCode` on buyer Account records
- [ ] Verify cart and order currency resolution
- [ ] Configure currency display in LWC using `lightning-formatted-number`

### Testing

- [ ] Log in as buyer users with different `LanguageLocaleKey` settings
- [ ] Verify all UI labels, product data, and category names display in the correct language
- [ ] Verify prices display in the correct currency with proper formatting
- [ ] Test checkout flow end-to-end in each supported language and currency
- [ ] Validate email notifications render correctly per locale

## Reference Files

| Topic | File |
|---|---|
| Translation Workbench, custom labels, product translations, LWC internationalization | [multi-language.md](./multi-language.md) |
| Multi-currency enablement, exchange rates, currency price books, currency display | [multi-currency.md](./multi-currency.md) |

## Common SOQL Patterns

### Get active currencies

```sql
SELECT IsoCode, ConversionRate, DecimalPlaces, IsActive
FROM CurrencyType
WHERE IsActive = true
WITH SECURITY_ENFORCED
```

### Get price book entries for a specific currency

```sql
SELECT Id, Product2Id, Product2.Name, UnitPrice, CurrencyIsoCode
FROM PricebookEntry
WHERE Pricebook2Id = :pricebookId
  AND CurrencyIsoCode = :currencyCode
  AND IsActive = true
WITH SECURITY_ENFORCED
```

### Get user locale for template selection

```sql
SELECT Id, LanguageLocaleKey, LocaleSidKey, CurrencyIsoCode
FROM User
WHERE ContactId = :contactId
WITH SECURITY_ENFORCED
LIMIT 1
```

## Troubleshooting

| Symptom | Likely Cause |
|---|---|
| Labels not translating | Translation Workbench not enabled, or language not added |
| Product names always in default language | Translations not entered for Product2 fields in Translation Workbench |
| "No price available" for certain buyers | Missing PricebookEntry for the buyer's CurrencyIsoCode |
| Currency symbol wrong | User's `LocaleSidKey` does not match expected formatting locale |
| Cart showing wrong currency | Account `CurrencyIsoCode` not set; falling back to org default |
| Dated exchange rates not applying | Advanced Currency Management not enabled |
| Experience Site language picker missing | Languages not enabled in Experience Builder Settings |
| LWC labels showing API name | Custom label not created, or import path incorrect |

## Platform Limitations & Workarounds

### Hard Limits
| Limit | Value | Workaround |
|-------|-------|------------|
| Max languages per org | Varies by edition (typically 20+ platform languages) | Prioritize languages by buyer region; use custom translation objects for languages beyond the limit |
| Translation Workbench bulk upload | No API for bulk translation upload via Translation Workbench UI | Use Metadata API to deploy translation files (`translations/` folder in SFDX); script bulk imports |
| Max custom labels per org | 5,000 | Consolidate labels; use parameterized labels with `String.format()` instead of one label per variation |

### Feature Limitations
| Missing Feature | Impact | Workaround |
|----------------|--------|------------|
| No native product data translation in Translation Workbench | Product2 Name and Description are not translatable via standard Translation Workbench | Use a custom `ProductTranslation__c` object with Language + Product2 lookup, or use CMS content for translated product data |
| No native RTL layout support in standard components | Storefronts for Arabic, Hebrew, and other RTL languages display incorrectly | Override CSS with `dir="rtl"` on the root container; use `@media` queries and logical CSS properties (inline-start/end) |
| Multi-currency cannot be disabled once enabled | Irreversible org-wide setting | Plan currency strategy before enabling; test thoroughly in sandbox first |
| Dated exchange rates require manual updates | Exchange rates go stale without automation | Build scheduled Apex or Flow that calls an external exchange rate API and updates `DatedConversionRate` records |
| No native language detection for buyers | Guest users see default language regardless of browser locale | Implement custom LWC that reads `navigator.language` or `Accept-Language` header and redirects to the appropriate locale URL |
| Experience Builder language variants require separate pages per language | Page count multiplies with each language, approaching the 500-page site limit | Use dynamic content components that load translated content at runtime instead of static per-language pages |

### Cross-Reference
- For complete limits, see `b2b-limitations-bestpractices` skill → `platform-limits.md`
- For known issues, see `b2b-limitations-bestpractices` skill → `known-issues-workarounds.md`

## API Version

All metadata and Apex in this skill targets **API version 59.0+** (Winter '24 and later). Use `sourceApiVersion: "62.0"` in `sfdx-project.json` for new projects.
