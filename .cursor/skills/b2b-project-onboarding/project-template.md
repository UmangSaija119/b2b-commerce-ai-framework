# Project Template for B2B Commerce

## sfdx-project.json Template

```json
{
  "packageDirectories": [
    {
      "path": "project/force-app",
      "default": true,
      "package": "B2BCommerceProject",
      "versionName": "ver 1.0",
      "versionNumber": "1.0.0.NEXT"
    },
    {
      "path": "unpackaged",
      "default": false
    }
  ],
  "name": "b2b-commerce-project",
  "namespace": "",
  "sfdcLoginUrl": "https://login.salesforce.com",
  "sourceApiVersion": "62.0",
  "plugins": {
    "sfpowerscripts": {
      "disableTelemetry": true
    }
  }
}
```

Key configuration notes:
- `sourceApiVersion`: minimum 59.0 for B2B Commerce features; 62.0 recommended
- `namespace`: leave empty unless building a managed package
- `unpackaged` path: use for deployment-only metadata (destructive changes, one-time scripts)

## Custom Metadata Configuration Map

Customize these values per project. Custom Metadata Types store configuration that varies between environments but travels with deployments.

### Integration Endpoints

Create `IntegrationConfig__mdt` with these fields:

| Field | Type | Dev Sandbox | QA Sandbox | UAT Sandbox | Production |
|---|---|---|---|---|---|
| `Endpoint_URL__c` | URL | `https://erp-dev.example.com/api` | `https://erp-qa.example.com/api` | `https://erp-uat.example.com/api` | `https://erp.example.com/api` |
| `Timeout_Ms__c` | Number | 30000 | 30000 | 10000 | 10000 |
| `Retry_Count__c` | Number | 3 | 3 | 2 | 2 |
| `Is_Active__c` | Checkbox | true | true | true | true |
| `Named_Credential__c` | Text | `ERP_Dev` | `ERP_QA` | `ERP_UAT` | `ERP_Prod` |

Standard integration records to create:

| Record DeveloperName | Purpose | Named Credential |
|---|---|---|
| `ERP_Product_Sync` | Product data sync from ERP | `ERP_Integration` |
| `ERP_Order_Sync` | Order push to ERP | `ERP_Integration` |
| `ERP_Inventory_Check` | Real-time inventory lookup | `ERP_Integration` |
| `Payment_Gateway` | Payment authorize/capture/void | `Payment_Gateway` |
| `Tax_Engine` | Tax calculation (Avalara/Vertex) | `Tax_Engine` |
| `Shipping_Provider` | Shipping rate calculation | `Shipping_Provider` |

### Store Configuration

Create `B2BStoreConfig__mdt` with these fields:

| Field | Type | Example Value | Description |
|---|---|---|---|
| `Store_Name__c` | Text | `AcmeB2BStore` | WebStore DeveloperName |
| `Default_Buyer_Group__c` | Text | `Standard_Buyers` | Default BuyerGroup DeveloperName |
| `Guest_Browsing_Enabled__c` | Checkbox | true | Allow unauthenticated product browsing |
| `Max_Cart_Items__c` | Number | 500 | Cart item limit (platform max = 500) |
| `Default_Currency__c` | Text | `USD` | ISO currency code |
| `Checkout_Flow_Name__c` | Text | `B2B_Checkout_Flow` | Active checkout flow API name |
| `Search_Reindex_Batch_Size__c` | Number | 500 | Products per reindex batch |
| `Cache_TTL_Seconds__c` | Number | 300 | Platform Cache TTL for product data |

### Feature Flags

Create `B2BFeatureFlag__mdt` with these fields:

| Record DeveloperName | `Is_Enabled__c` | `Description__c` |
|---|---|---|
| `Quick_Order_CSV_Upload` | false | Enable CSV bulk order upload component |
| `Reorder_From_History` | false | Enable one-click reorder from order history |
| `Saved_Cart_Wishlist` | false | Enable save cart / wishlist functionality |
| `Multi_Address_Shipping` | false | Enable multiple shipping addresses per order |
| `PO_Payment_Method` | false | Enable Purchase Order as payment type |
| `Back_In_Stock_Alerts` | false | Enable restock notification subscriptions |
| `Custom_Pricing_Calculator` | false | Use custom pricing instead of standard Pricebook |
| `ERP_Real_Time_Inventory` | false | Check ERP inventory in real time during checkout |
| `Cart_To_Quote` | false | Enable conversion of cart to quote |
| `Einstein_Recommendations` | false | Enable Einstein product recommendations |

### Environment-Specific Settings

Create `B2BEnvironment__mdt` with these fields:

| Field | Dev | QA | UAT | Prod |
|---|---|---|---|---|
| `Org_Type__c` | Sandbox | Sandbox | Sandbox | Production |
| `Debug_Mode__c` | true | true | false | false |
| `Email_Deliverability__c` | System Only | All | All | All |
| `Async_Processing__c` | Sync | Sync | Async | Async |
| `Log_Level__c` | DEBUG | DEBUG | WARN | ERROR |
| `External_Callouts_Enabled__c` | false | true | true | true |

## .forceignore Template

```
# Ignore OS files
.DS_Store
Thumbs.db

# Ignore IDE settings
.vscode/
.idea/
*.sublime-*

# Ignore profiles (use permission sets instead)
**/profiles/**

# Ignore admin-managed metadata that should not be source-tracked
**/settings/Account.settings-meta.xml
**/settings/Security.settings-meta.xml
**/settings/Search.settings-meta.xml

# Ignore user-specific metadata
**/connectedApps/**

# Ignore standard objects (only track custom fields and overrides)
# Uncomment if you want to exclude standard object metadata:
# **/objects/Account/Account.object-meta.xml

# Ignore experience site cache and runtime files
**/experiences/**/views/**
**/experiences/**/routes/**

# Ignore destructive manifests from source tracking
**/destructiveChanges*
```

## .gitignore Template

```
# Salesforce DX
.sfdx/
.sf/

# IDE
.vscode/settings.json
.idea/
*.sublime-*

# OS
.DS_Store
Thumbs.db

# Node
node_modules/
coverage/
.nyc_output/

# Logs
*.log
npm-debug.log*

# Build output
dist/
tmp/

# Environment files (NEVER commit credentials)
.env
.env.*
credentials.json

# Scratch org auth files
authFile.json

# Test results
test-results/
junit-results/
```

## package.json Template

```json
{
  "name": "b2b-commerce-project",
  "version": "1.0.0",
  "private": true,
  "description": "Salesforce B2B Commerce LWC project",
  "scripts": {
    "lint": "eslint force-app/main/default/lwc/**/*.js",
    "lint:fix": "eslint force-app/main/default/lwc/**/*.js --fix",
    "test": "npm run test:unit",
    "test:unit": "sfdx-lwc-jest --skipApiVersionCheck",
    "test:unit:watch": "sfdx-lwc-jest --watch --skipApiVersionCheck",
    "test:unit:debug": "sfdx-lwc-jest --debug --skipApiVersionCheck",
    "test:unit:coverage": "sfdx-lwc-jest --coverage --skipApiVersionCheck",
    "prettier": "prettier --write \"project/force-app/**/*.{cls,cmp,component,css,html,js,json,md,page,trigger,xml}\"",
    "prettier:verify": "prettier --check \"project/force-app/**/*.{cls,cmp,component,css,html,js,json,md,page,trigger,xml}\""
  },
  "devDependencies": {
    "@lwc/eslint-plugin-lwc": "^1.8.0",
    "@salesforce/eslint-config-lwc": "^3.6.0",
    "@salesforce/eslint-plugin-lightning": "^1.0.0",
    "@salesforce/sfdx-lwc-jest": "^5.1.0",
    "eslint": "^8.57.0",
    "prettier": "^3.3.0",
    "prettier-plugin-apex": "^2.1.0"
  },
  "lint-staged": {
    "force-app/**/*.js": [
      "eslint --fix",
      "prettier --write"
    ],
    "project/force-app/**/*.cls": [
      "prettier --write"
    ]
  }
}
```

## Zero-to-B2B-Store Automation (Summary)

Use this sequence for a **net-new** B2B Commerce on Lightning (LWR) org:

| Step | Action |
|------|--------|
| 1 | Enable Commerce, Digital Experiences, assign B2B Commerce PSL + `CommerceAdmin` (see `b2b-store-setup` → `initial-setup-guide.md` Phase 0). |
| 2 | **Persistent orgs:** create the store with the Setup wizard (`/lightning/setup/CommerceSetupAssistant/home`) so the **B2B Commerce (LWR)** Experience site is provisioned with the store. DML-only `WebStore` insert skips that and requires a manual LWR site later. |
| 3 | Deploy your project Apex/objects, then run your seed script (e.g. `project/scripts/create-store-complete.apex`) or `AstoundB2BStoreSetup.execute(storeId)`. |
| 4 | **Pricing:** link only **custom** price books to `WebStorePricebook` / `BuyerGroupPricebook` — not the platform Standard Price Book. |
| 5 | Rebuild Commerce Search, **Publish** the Experience site, create a Community buyer user, smoke test. |

Reference implementation in this framework repo: `STORE-SETUP-GUIDE.md`, `templates/project/scripts/create-store-complete.apex` (copy to `project/scripts/` after clone), `AstoundB2BStoreCreator`, `AstoundB2BStoreSetup`.

## Folder Structure Template

**Separation rule:** `.cursor/` is the **global, shareable** AI framework. **`project/`** holds
**everything** tied to one team/client/org setup (config, docs, backlog, org runbooks,
project-scoped scripts). Do not put client-specific prose or IDs into `.cursor/`.

```
project-root/
├── .cursor/
│   ├── rules/                          ← Always-active enforcement rules (8 files)
│   └── skills/                         ← On-demand agent skills (23 directories)
├── project/                            ← Engagement-specific (excluded by .templateignore when sharing)
│   ├── config/                         ← project-info, environments, integrations, store-config
│   ├── orgs/                           ← Per-org notes (IDs, Commerce links)
│   ├── docs/                           ← ADRs, data model, integration specs, release notes
│   ├── backlog/
│   ├── data/
│   ├── scripts/                        ← Anonymous Apex / seed commands for *this* project
│   └── rules/                          ← README for project-*.mdc override pattern
├── .github/
│   └── workflows/
│       ├── validate-pr.yml             ← Run tests on every PR
│       ├── deploy-qa.yml               ← Deploy to QA on merge to develop
│       └── deploy-prod.yml             ← Deploy to prod on release tag
├── config/
│   ├── project-scratch-def.json        ← Scratch org definition
│   └── data/
│       ├── buyer-accounts.json         ← Test buyer account data
│       └── product-catalog.json        ← Test product data
├── force-app/
│   └── main/
│       └── default/
│           ├── classes/
│           │   ├── controllers/        ← LWC Apex controllers
│           │   ├── services/           ← Business logic (service layer)
│           │   ├── selectors/          ← SOQL query classes
│           │   ├── domains/            ← Trigger handler logic
│           │   ├── integrations/       ← External callout classes
│           │   ├── utils/              ← Shared utilities
│           │   └── tests/              ← All test classes
│           ├── lwc/
│           │   ├── productComponents/  ← Product display, search, detail
│           │   ├── cartComponents/     ← Cart display, mini-cart, summary
│           │   ├── checkoutComponents/ ← Checkout steps, payment, shipping
│           │   ├── orderComponents/    ← Order history, detail, reorder
│           │   └── sharedComponents/   ← Reusable UI primitives
│           ├── triggers/               ← One trigger per object
│           ├── flows/                  ← Screen + auto-launched flows
│           ├── permissionsets/         ← B2B buyer and admin perm sets
│           ├── customMetadata/         ← IntegrationConfig, FeatureFlag, etc.
│           ├── objects/                ← Custom objects and custom fields
│           ├── labels/                 ← Custom Labels (localization-ready)
│           ├── staticresources/        ← Third-party libraries, images
│           ├── experiences/            ← Experience Builder site metadata
│           └── namedCredentials/       ← Named Credential definitions
├── unpackaged/
│   ├── pre-deploy/                     ← Run before main deployment
│   └── post-deploy/                    ← Run after main deployment (data scripts)
├── scripts/                            ← Optional generic CI/deploy helpers (keep org-specific under project/scripts/)
│   ├── setup-scratch-org.sh
│   ├── load-test-data.sh
│   └── deploy.sh
├── .forceignore
├── .gitignore
├── package.json
├── sfdx-project.json
└── README.md
```

## Named Credential Setup Checklist

For each external integration, create a Named Credential:

| Integration | Named Credential Name | Auth Protocol | Setup Steps |
|---|---|---|---|
| ERP System | `ERP_Integration` | OAuth 2.0 Client Credentials | 1. Register Connected App in ERP 2. Create Auth Provider in SF 3. Create Named Credential 4. Test with Apex anonymous |
| Payment Gateway | `Payment_Gateway` | Custom Header (API Key) | 1. Obtain API key from gateway 2. Create External Credential 3. Map to Named Credential 4. Assign Permission Set |
| Tax Engine (Avalara) | `Tax_Engine` | Basic Auth | 1. Create Avalara account 2. Get account ID + license key 3. Create Named Credential 4. Test tax calculation |
| Shipping Provider | `Shipping_Provider` | OAuth 2.0 Authorization Code | 1. Register app with carrier 2. Create Auth Provider 3. Create Named Credential 4. Admin authorizes connection |
| Email Service (SendGrid) | `Email_Service` | Custom Header (API Key) | 1. Create SendGrid API key 2. Create External Credential 3. Map to Named Credential 4. Add to CSP Trusted Sites |

### Named Credential Verification

After creating each Named Credential, verify with Anonymous Apex:

```apex
HttpRequest req = new HttpRequest();
req.setEndpoint('callout:ERP_Integration/health');
req.setMethod('GET');
Http http = new Http();
HttpResponse res = http.send(req);
System.debug('Status: ' + res.getStatusCode());
System.debug('Body: ' + res.getBody());
```

## Connected App Configuration Template

For inbound API access (external systems calling Salesforce):

| Setting | Value |
|---|---|
| Connected App Name | `B2B Commerce API` |
| API Name | `B2B_Commerce_API` |
| Enable OAuth Settings | Yes |
| Callback URL | `https://login.salesforce.com/services/oauth2/callback` |
| Selected OAuth Scopes | `api`, `refresh_token`, `offline_access` |
| Require Secret for Web Server Flow | Yes |
| Require Secret for Refresh Token Flow | Yes |
| IP Relaxation | Enforce IP restrictions |
| Session Policies | 15-min timeout for high security |

## Permission Set Assignment Plan Template

| Permission Set | Target Users | Purpose |
|---|---|---|
| `B2B_Commerce_Buyer` | All buyer contacts | Product browsing, cart, checkout, order history |
| `B2B_Commerce_Buyer_Manager` | Account managers | Buyer permissions + order approval, account management |
| `B2B_Commerce_Admin` | Internal admins | Store configuration, catalog management, pricing |
| `B2B_Commerce_CSR` | Customer service reps | Order lookup, cart assistance, price override |
| `B2B_Integration_User` | Integration user | API access for ERP sync, no UI access |

Assignment process:
1. Create Permission Sets in `project/force-app/main/default/permissionsets/`
2. Include in deployment package
3. Assign via Permission Set Group for simplified management
4. Verify with `PermissionSetAssignment` SOQL after deployment

## Data Migration Plan Template

### Migration Sequence (Dependency Order)

Objects must be migrated in this order to satisfy lookup relationships:

```
Phase 1: Foundation
  1. Account (Buyer Accounts)
  2. Contact (Buyer Contacts)
  3. User (Community Users)

Phase 2: Catalog
  4. Product2
  5. ProductCatalog
  6. ProductCategory
  7. ProductCategoryProduct (junction)

Phase 3: Pricing
  8. Pricebook2
  9. PricebookEntry

Phase 4: Entitlements
  10. BuyerGroup
  11. BuyerGroupMember (junction)
  12. CommerceEntitlementPolicy
  13. CommerceEntitlementProduct (junction)
  14. WebStorePricebook (junction)
  15. WebStoreBuyerGroup (junction)

Phase 5: Store Configuration
  16. WebStore
  17. WebStoreCatalog (junction)

Phase 6: Historical Data (Optional)
  18. Order (historical orders)
  19. OrderItem
```

### Migration Validation Queries

Run after each phase to verify data integrity:

```sql
-- Phase 1: Verify buyer accounts
SELECT COUNT() FROM Account WHERE RecordType.DeveloperName = 'B2B_Buyer'

-- Phase 2: Verify product-category assignments
SELECT COUNT() FROM ProductCategoryProduct
WHERE ProductCategory.Catalog.Name = 'YourCatalogName'

-- Phase 3: Verify pricing
SELECT COUNT() FROM PricebookEntry WHERE Pricebook2.Name = 'YourPricebook'
AND UnitPrice > 0

-- Phase 4: Verify entitlements
SELECT COUNT() FROM BuyerGroupMember WHERE BuyerGroup.Name = 'Standard_Buyers'

-- Phase 5: Verify store linkage
SELECT w.Name, COUNT(wsc.Id) catalogs, COUNT(wsp.Id) pricebooks
FROM WebStore w
LEFT JOIN WebStoreCatalog wsc ON wsc.SalesStoreId = w.Id
LEFT JOIN WebStorePricebook wsp ON wsp.WebStoreId = w.Id
GROUP BY w.Name
```

## Release Management Template

### Sprint-Based Release Plan

| Release | Sprint | Contents | Environment | Approval |
|---|---|---|---|---|
| R1.0 (Foundation) | Sprint 1-2 | Store setup, buyer accounts, catalog structure | Dev → QA | Tech Lead |
| R1.1 (Catalog) | Sprint 3-4 | Product data, pricing, search configuration | Dev → QA → UAT | Tech Lead + BA |
| R1.2 (Checkout) | Sprint 5-6 | Cart, checkout, payment integration | Dev → QA → UAT | Tech Lead + Architect |
| R1.3 (Integrations) | Sprint 7-8 | ERP sync, inventory, order push | Dev → QA → UAT | Architect + Client |
| R2.0 (Go-Live) | Sprint 9-10 | Full regression, performance, go-live | UAT → Prod | All stakeholders |

### Release Artifact Checklist

For each release, prepare:
- [ ] Package manifest (`package.xml`) or unlocked package version
- [ ] Destructive changes manifest (if removing metadata)
- [ ] Pre-deployment data scripts (Custom Metadata, Permission Sets)
- [ ] Post-deployment data scripts (test data, reindex trigger)
- [ ] Release notes (changes, known issues, rollback steps)
- [ ] Validation deployment to target org (check-only)
- [ ] Full test execution results (Apex + Jest)

## Environment Strategy Template

```
┌─────────────┐    PR Merge     ┌──────────────┐   Scheduled    ┌──────────────┐
│   Developer  │ ──────────────→│      QA       │ ─────────────→│     UAT      │
│  Scratch Org │    (auto)      │   Sandbox     │   (weekly)    │   Sandbox    │
└─────────────┘                 └──────────────┘                └──────────────┘
                                                                       │
                                                              Release approval
                                                                       │
                                                                       ▼
                                                                ┌──────────────┐
                                                                │  Production  │
                                                                │     Org      │
                                                                └──────────────┘
```

| Environment | Purpose | Refresh Cadence | Data | Who Deploys |
|---|---|---|---|---|
| Scratch Org | Feature development, unit testing | Per feature branch (max 30 days) | Synthetic (data factory) | Developer (auto) |
| Dev Sandbox | Integration testing, shared dev | Monthly refresh from Prod | Masked production subset | Developer (manual) |
| QA Sandbox | Formal testing, regression, automation | Bi-weekly refresh from Prod | Masked production subset | CI/CD pipeline |
| UAT Sandbox | Business acceptance testing | Quarterly refresh from Prod | Full masked production copy | Release Manager |
| Production | Live store | N/A | Live data | Release Manager (with approval) |

### Scratch Org Definition (config/project-scratch-def.json)

```json
{
  "orgName": "B2B Commerce Dev",
  "edition": "Enterprise",
  "features": [
    "B2BCommerce",
    "Communities",
    "LightningSalesConsole",
    "MultiCurrency"
  ],
  "settings": {
    "communitiesSettings": {
      "enableNetworksEnabled": true
    },
    "experienceBundleSettings": {
      "enableExperienceBundleMetadata": true
    },
    "omniChannelSettings": {
      "enableOmniChannel": true
    },
    "orderSettings": {
      "enableOrders": true,
      "enableEnhancedCommerceOrders": true
    },
    "languageSettings": {
      "enableTranslationWorkbench": true
    }
  }
}
```
