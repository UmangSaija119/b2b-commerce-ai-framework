# Multi-Store Architecture for B2B Commerce

## Architecture Options Overview

B2B Commerce supports multiple storefronts through two fundamental approaches.
Choose based on data isolation requirements, organizational structure, and
compliance needs.

```
Multi-Store Architecture?
├── Single-Org Multi-Store
│   Multiple WebStores in one Salesforce org.
│   ├── Shared data model (Products, Accounts, Orders visible across stores)
│   ├── Simpler administration, single deployment pipeline
│   ├── Shared governor limits across all stores
│   └── Best for: brands/regions within one business unit
│
└── Multi-Org Architecture
    Separate Salesforce orgs per region, brand, or business unit.
    ├── Full data isolation between orgs
    ├── Independent governor limit pools
    ├── Requires Salesforce-to-Salesforce or middleware for data sharing
    └── Best for: regulatory data residency, acquisitions, autonomous BUs
```

## Single-Org Multi-Store Architecture

### WebStore Configuration

Each store is an independent `WebStore` record with its own:

| Component | Isolation Level | Sharing Possible? |
|---|---|---|
| Experience Site | Per store (separate LWR site) | No — one site per store |
| Catalog (`ProductCatalog`) | Per store via `WebStoreCatalog` | Yes — same catalog on multiple stores |
| Price Books (`Pricebook2`) | Per store via `WebStorePricebook` | Yes — same PB on multiple stores |
| Buyer Groups | Per store via `WebStoreBuyerGroup` | Yes — same BG on multiple stores |
| Entitlement Policies | Per store via `CommerceEntitlementPolicy` | Yes — assignable across stores |
| Checkout Extensions | Per store via `StoreIntegratedService` | Yes — same Apex class, different registration |
| Payment Gateway | Per store via `PaymentGatewayProvider` | Yes — shared or per-store |
| Search Index | Per store (separate Commerce Search index) | No — one index per store |
| Theme / Branding | Per store (Experience Builder theme) | No — configured per site |
| Cart (`WebCart`) | Per store (`WebCart.WebStoreId`) | No — cart belongs to one store |
| Orders | Shared (`Order` object; filterable by originating store) | Visible org-wide unless sharing rules restrict |

### Single-Org Object Topology

```
Org
├── WebStore: "Brand A Store"
│   ├── WebStoreCatalog → ProductCatalog: "Shared Catalog"
│   ├── WebStorePricebook → Pricebook2: "Brand A Prices"
│   ├── WebStorePricebook → Pricebook2: "Global Prices" (shared)
│   ├── WebStoreBuyerGroup → BuyerGroup: "Brand A Buyers"
│   ├── StoreIntegratedService → ShippingCalcApex
│   └── Experience Site: "brand-a.company.com"
│
├── WebStore: "Brand B Store"
│   ├── WebStoreCatalog → ProductCatalog: "Shared Catalog"
│   ├── WebStorePricebook → Pricebook2: "Brand B Prices"
│   ├── WebStorePricebook → Pricebook2: "Global Prices" (shared)
│   ├── WebStoreBuyerGroup → BuyerGroup: "Brand B Buyers"
│   ├── StoreIntegratedService → ShippingCalcApex
│   └── Experience Site: "brand-b.company.com"
│
└── Shared Data
    ├── Product2 records (shared across catalogs)
    ├── Account records (buyers may span stores)
    └── Order records (attributed to originating store)
```

## Store-per-Brand vs Store-per-Region Decision Matrix

| Factor | Store-per-Brand | Store-per-Region | Hybrid (Brand × Region) |
|---|---|---|---|
| Catalog overlap | Low (different product lines) | High (same products, different prices) | Low-to-medium |
| Pricing model | Brand-specific PBs | Region-specific PBs + currency | Brand × Region PBs |
| Buyer overlap | Rare (buyers tied to brand) | Common (same buyer, different ship-to) | Rare |
| Language needs | Brand language (1-2) | Regional languages (many) | Both |
| Currency | Typically single | Multi-currency per region | Multi-currency |
| Compliance | Brand-level policies | Regional data residency | Both |
| Number of stores | # brands (typically 2-10) | # regions (typically 3-8) | brands × regions (can exceed limits) |
| Recommendation | Single-org multi-store | Single-org multi-store | Multi-org or careful single-org |

**Platform limit**: Max 100 WebStores per org. A Brand × Region hybrid with 10
brands and 12 regions = 120 stores, exceeding the limit. Use multi-org or
consolidate regions.

## Shared vs Isolated Catalogs

### Shared Catalog Pattern

All stores point to the same `ProductCatalog` via `WebStoreCatalog`.

```
ProductCatalog: "Master Catalog"
├── WebStoreCatalog → WebStore: "Store A"
├── WebStoreCatalog → WebStore: "Store B"
└── WebStoreCatalog → WebStore: "Store C"
```

**When to use**: Products are identical across stores; only pricing or entitlements differ.

**Visibility control**: Use `CommerceEntitlementPolicy` to restrict which products
each store's buyer groups can see. A shared catalog does NOT mean all buyers see
all products.

**Pros**: Single product maintenance, consistent data, simpler imports.
**Cons**: Category structure must work for all stores; cannot have store-specific categories.

### Isolated Catalog Pattern

Each store has its own `ProductCatalog` with separate `ProductCategory` trees.

```
ProductCatalog: "Brand A Catalog" → WebStoreCatalog → WebStore: "Brand A"
ProductCatalog: "Brand B Catalog" → WebStoreCatalog → WebStore: "Brand B"
```

**When to use**: Stores have fundamentally different product lines, different category
hierarchies, or different merchandising strategies.

**Product sharing**: The same `Product2` record can exist in multiple catalogs via
separate `ProductCategoryProduct` junction records. The product record itself is shared;
only the catalog assignment is isolated.

**Pros**: Full control over category structure per store, independent merchandising.
**Cons**: Duplicate category management, separate search indices, higher maintenance.

### Hybrid: Shared Core + Store-Specific Extensions

```
ProductCatalog: "Core Catalog" (common products)
├── WebStoreCatalog → WebStore: "Store A"
└── WebStoreCatalog → WebStore: "Store B"

ProductCatalog: "Store A Exclusives"
└── WebStoreCatalog → WebStore: "Store A"
```

A store can have multiple `WebStoreCatalog` records, effectively merging
catalogs for that store's search index.

## Shared vs Isolated Buyer Groups

### Shared Buyer Groups

One `BuyerGroup` assigned to multiple stores via `WebStoreBuyerGroup`.
A buyer in this group can shop at all associated stores.

**Use case**: Distributors or large accounts that purchase across brands/regions.

### Isolated Buyer Groups

Separate `BuyerGroup` per store. Buyers are segmented by store.

**Use case**: Brand-specific buyer bases with no cross-shopping.

### Cross-Store Account Access

A single `Account` can be a `BuyerGroupMember` of multiple `BuyerGroups`
across different stores, enabling cross-store shopping with different entitlements
per store.

```apex
// Query buyer's accessible stores
List<WebStoreBuyerGroup> storeAccess = [
    SELECT WebStoreId, BuyerGroupId, BuyerGroup.Name
    FROM WebStoreBuyerGroup
    WHERE BuyerGroupId IN (
        SELECT BuyerGroupId
        FROM BuyerGroupMember
        WHERE BuyerId = :accountId
    )
    WITH SECURITY_ENFORCED
];
```

## Cross-Store Pricing Strategy

| Strategy | Implementation | Best For |
|---|---|---|
| Global prices | Single Pricebook2 linked to all stores via WebStorePricebook | Uniform pricing across stores |
| Store-specific prices | Separate Pricebook2 per store | Brand/region-specific pricing |
| Buyer-group prices | BuyerGroupPricebook per group (group may span stores) | Contract/negotiated pricing |
| Layered pricing | Global PB (fallback) + Store PB (override) + BuyerGroup PB (contract) | Enterprise pricing hierarchy |

**Resolution order**: BuyerGroupPricebook > WebStorePricebook > Standard Pricebook.
The lowest price wins unless a custom pricing extension overrides this.

## Multi-Store User Management

### Single Account Across Stores

- One `Account` record, member of multiple `BuyerGroup` records
- Buyer logs in once and can switch stores (if UI supports it)
- Order history spans all stores

### Separate Accounts per Store

- Different `Account` records per store (or per-store person accounts)
- Complete data isolation per store
- Buyer must have separate logins
- Use when regulatory or business rules require separation

### Recommended Pattern: Single Account, Per-Store Entitlements

```
Account: "ACME Corp"
├── BuyerGroupMember → BuyerGroup: "Store A Buyers"
│   └── Entitled to: Store A catalog, Store A prices
├── BuyerGroupMember → BuyerGroup: "Store B Buyers"
│   └── Entitled to: Store B catalog, Store B prices
└── Contacts/Users → Login to either store
```

## Multi-Store Order Routing

Orders are created per store (each `WebCart` belongs to one `WebStore`).
Routing considerations:

```
Order Created (from WebCart)
├── Which store? → Order.WebStoreId__c (custom field if not standard)
│   or derive from WebCart.WebStoreId
├── Which fulfillment center?
│   ├── Store A orders → Warehouse East
│   └── Store B orders → Warehouse West
│   └── Logic: custom field on WebStore or OrderDeliveryGroup
└── Which ERP?
    ├── All stores → Single ERP (common)
    └── Per-store ERP → Route via Platform Event with store identifier
```

### Order Routing Apex Pattern

```apex
public class OrderRoutingService {
    public static void routeOrders(List<Order> orders) {
        Map<Id, WebStore> storeMap = getStoreConfig(orders);

        List<Order> updatedOrders = new List<Order>();
        for (Order ord : orders) {
            WebStore store = storeMap.get(ord.WebStoreId__c);
            ord.Fulfillment_Center__c = store?.Default_Warehouse__c;
            ord.ERP_Target__c = store?.ERP_Integration_Name__c;
            updatedOrders.add(ord);
        }

        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.UPDATABLE, updatedOrders
        );
        update decision.getRecords();
    }

    private static Map<Id, WebStore> getStoreConfig(List<Order> orders) {
        Set<Id> storeIds = new Set<Id>();
        for (Order o : orders) {
            storeIds.add(o.WebStoreId__c);
        }
        return new Map<Id, WebStore>([
            SELECT Id, Default_Warehouse__c, ERP_Integration_Name__c
            FROM WebStore
            WHERE Id IN :storeIds
            WITH SECURITY_ENFORCED
        ]);
    }
}
```

## Multi-Store Search Configuration

Each `WebStore` maintains a separate Commerce Search index. This means:

- **Index size**: Each store's index only contains products from its associated catalogs
- **Reindex timing**: Stores reindex independently (5-15 min per store)
- **Searchable fields**: Configured per store in Setup > Commerce Search
- **Facets**: Configured per store (max 10 displayed facets per store)

### Performance Implications

| Factor | Impact for Multi-Store |
|---|---|
| Total index size | Sum of all store indices; larger orgs may see slower reindex |
| Concurrent searches | All stores share org API limits |
| Field configuration | Changes to searchable fields trigger reindex per store |

## Multi-Store Deployment Strategy

### Shared Codebase (Recommended)

All stores share the same Apex classes, LWC components, and Flows.
Store-specific behavior is driven by configuration, not code branches.

```
force-app/main/default/
├── classes/
│   ├── services/
│   │   └── ShippingCalculatorService.cls  ← shared logic
│   └── utils/
│       └── StoreConfigUtil.cls            ← reads store-specific config
├── lwc/
│   └── productCard/                       ← shared component
├── customMetadata/
│   ├── StoreConfig__mdt.StoreA.md         ← store A config
│   └── StoreConfig__mdt.StoreB.md         ← store B config
└── experienceBundlePages/
    ├── storeA/                            ← store A pages
    └── storeB/                            ← store B pages
```

**Store-specific behavior via Custom Metadata**:

```apex
public class StoreConfigUtil {
    public static StoreConfig__mdt getConfig(Id webStoreId) {
        WebStore store = [
            SELECT Name FROM WebStore
            WHERE Id = :webStoreId
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];
        return StoreConfig__mdt.getInstance(store.Name);
    }
}
```

### Store-Specific Packages

Use unlocked packages when stores have fundamentally different logic:

```
sfdx-project.json:
{
  "packageDirectories": [
    { "path": "force-app/core", "default": true },
    { "path": "force-app/store-a", "package": "StoreA" },
    { "path": "force-app/store-b", "package": "StoreB" }
  ]
}
```

## Multi-Store Analytics and Reporting

### Cross-Store Report Types

Create custom report types that join `Order` with store identifiers:

| Report | Grouping | Metrics |
|---|---|---|
| Revenue by Store | WebStore or custom `Store__c` field | Total revenue, AOV |
| Orders by Store | WebStore | Order count, line item count |
| Buyer Activity | Store + Account | Orders per buyer per store |
| Product Performance | Store + Product | Units sold, revenue per SKU |
| Cart Abandonment | Store | Active carts > 24h with items |

### Cross-Store Dashboard Pattern

Use dashboard filters for store selection. All reports should include a
`Store Name` grouping or filter to enable per-store and cross-store views.

## Multi-Store Integration Patterns

### Single ERP Connection (Fan-In)

All stores send orders to one ERP system. Middleware or Apex tags each
order with its originating store for ERP-side routing.

```
Store A ──┐
Store B ──┼──→ Platform Event ──→ Middleware ──→ ERP
Store C ──┘
           (event payload includes storeId)
```

### Per-Store ERP (Fan-Out)

Each store connects to a different ERP system. Named Credentials and
routing logic are configured per store.

```
Store A ──→ Named Credential A ──→ ERP A (SAP)
Store B ──→ Named Credential B ──→ ERP B (Oracle)
```

**Configuration**: Store Custom Metadata holds the Named Credential developer name
for each store's ERP endpoint.

### Shared Master Data, Per-Store Transactions

Products and prices sync from one source; orders route per store:

```
ERP (master data) ──→ Bulk API ──→ Shared Product2 + PricebookEntry
                                       ↓
                                   All stores share products
                                       ↓
Store A order ──→ Platform Event ──→ ERP A (fulfillment)
Store B order ──→ Platform Event ──→ ERP B (fulfillment)
```

## Multi-Store Localization

### Language per Store

Each store's Experience Site is configured for one language.
Simple but limits buyers to one locale per store.

### Multi-Language per Store

Use Translation Workbench + `toLabel()` in SOQL for product/category translations.
The Experience Site detects browser locale or uses a language selector.

| Approach | Complexity | Buyer Experience |
|---|---|---|
| One language per store | Low | Buyers choose store by language |
| Multi-language per store | Medium | Buyers switch language within store |
| Auto-detect + override | High | Best UX; detect locale, allow manual switch |

### Multi-Currency per Store

Enable multi-currency in the org, then create `PricebookEntry` records per
`CurrencyIsoCode`. The store displays prices in the buyer's currency.

**Important**: All stores in the org share the same currency conversion rates.
If stores need different rates (e.g., different markup per region), use
custom pricing extensions.

## Multi-Store Security Model

### Sharing Rules Across Stores

By default, all `Account`, `Order`, and `Product2` records are visible to
users with appropriate profiles/permission sets. To isolate data per store:

1. **Order visibility**: Create a sharing rule on `Order` based on a custom
   `Store__c` field, granting access only to the originating store's user group.

2. **Account visibility**: If accounts are store-specific, use account-based
   sharing rules. If shared, no restriction needed.

3. **Product visibility**: Products are controlled by `CommerceEntitlementPolicy`,
   not sharing rules. Entitlements already provide per-store product isolation.

### Permission Set Strategy

| Permission Set | Scope |
|---|---|
| `B2B_Commerce_Buyer` | Base buyer permissions (all stores) |
| `B2B_Store_A_Buyer` | Store A-specific object access |
| `B2B_Store_B_Buyer` | Store B-specific object access |
| `B2B_Commerce_Admin` | Cross-store admin access |

## Multi-Org Architecture

When single-org multi-store won't work (data residency, acquisition, extreme scale):

### Architecture Pattern

```
Org A (North America)                    Org B (Europe)
├── WebStore: "NA Store"                 ├── WebStore: "EU Store"
├── Own Products, Prices, Buyers         ├── Own Products, Prices, Buyers
├── Own Orders, Fulfillment              ├── Own Orders, Fulfillment
└── Connected App ←──────────────────────┘── Connected App
         │                                        │
         └──────────── Middleware ─────────────────┘
                    (MuleSoft / Boomi)
              - Master product sync
              - Cross-org order visibility
              - Consolidated reporting
```

### Multi-Org Decision Drivers

| Driver | Single-Org | Multi-Org |
|---|---|---|
| Data residency law (GDPR, etc.) | Cannot guarantee per-region storage | Each org in compliant region |
| Governor limit headroom | Shared across all stores | Independent per org |
| Acquisition / divestiture | Complex to split later | Clean separation |
| Independent release cycles | Shared deployments | Independent pipelines |
| Cross-store buyer account | Native (same Account record) | Requires middleware sync |
| Consolidated reporting | Native (same org) | Requires data warehouse |
| Licensing cost | One org, multiple stores (lower) | Multiple orgs (higher) |
| Operational complexity | Lower | Significantly higher |

### Cross-Org Data Sync

| Data Type | Sync Pattern | Direction |
|---|---|---|
| Products (master catalog) | Middleware batch (nightly) | Hub → Spoke orgs |
| Prices | Middleware batch | Hub → Spoke orgs |
| Accounts (global customers) | Event-driven or batch | Bi-directional |
| Orders | Event-driven | Spoke → Hub (for reporting) |
| Inventory | Near-real-time via middleware | Bi-directional |

## Performance Considerations

### Catalog Size per Store

Each store's search index scales with catalog size. For stores sharing a large
catalog, consider that all 10M products (org limit) are indexed per store,
increasing reindex time.

**Mitigation**: Use entitlement policies to limit indexed products per store.
Only entitled products appear in search results.

### Cache Partitioning

Platform Cache is org-level, not store-level. Partition cache by store using
key prefixes:

```apex
String cacheKey = 'StoreA_Product_' + productId;
Cache.Org.put(cacheKey, productData, 3600);
```

### API Limit Sharing

All stores share the org's daily API limit (e.g., 100,000 API calls for
Enterprise Edition). Monitor per-store consumption and implement rate limiting
in integrations if needed.

### Search Index Size

| Store Count | Avg Products per Store | Total Index Records | Reindex Risk |
|---|---|---|---|
| 2 | 50,000 | 100,000 | Low |
| 5 | 100,000 | 500,000 | Medium — stagger reindex times |
| 10 | 200,000 | 2,000,000 | High — monitor reindex duration |

## Common Pitfalls

1. **Exceeding 100 stores per org** — Plan store count carefully; consolidate
   where possible. Hybrid brand × region models hit this limit fast.

2. **Not isolating checkout extensions** — If Store A and Store B need different
   shipping logic, register different `StoreIntegratedService` records, not
   different Apex classes (unless logic truly diverges).

3. **Shared cache pollution** — Without key prefixes, one store's cached data
   may be served to another store's buyers.

4. **Cross-store order leakage** — Without sharing rules on `Order`, internal
   users may see orders from all stores. Restrict with custom sharing rules.

5. **Reindex storms** — Product changes trigger reindex across all stores
   sharing that catalog. Batch product updates and schedule reindexes off-peak.

6. **Multi-org over-engineering** — Multi-org adds significant operational cost.
   Only adopt when data residency, extreme isolation, or acquisition mandates it.
