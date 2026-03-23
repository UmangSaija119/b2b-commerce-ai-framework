# SFDX Project Setup for B2B Commerce

## sfdx-project.json Configuration

The project configuration file defines package directories, API version, and plugin settings.

### Minimal Configuration

```json
{
  "packageDirectories": [
    {
      "path": "force-app",
      "default": true
    }
  ],
  "namespace": "",
  "sfdcLoginUrl": "https://login.salesforce.com",
  "sourceApiVersion": "62.0"
}
```

### Multi-Package Configuration (Recommended)

Organize B2B Commerce metadata across multiple package directories for modular deployment:

```json
{
  "packageDirectories": [
    {
      "path": "force-app",
      "default": true,
      "scopeProfiles": true
    },
    {
      "path": "b2b-config",
      "default": false
    },
    {
      "path": "b2b-data",
      "default": false
    },
    {
      "path": "unpackaged",
      "default": false
    }
  ],
  "namespace": "",
  "sfdcLoginUrl": "https://login.salesforce.com",
  "sourceApiVersion": "62.0",
  "plugins": {
    "sfdx-git-delta": {
      "generateDelta": true
    }
  }
}
```

### Package Directories by Feature

| Directory | Contents | Deploy Order |
|---|---|---|
| `force-app` | Core Apex, LWC, triggers, objects, flows | 1 (first) |
| `b2b-config` | Custom Metadata Types, custom settings, permission sets | 2 |
| `b2b-data` | Sample data plans, SFDX data trees | Manual / scripts |
| `unpackaged` | Profiles, environment-specific settings (not in CI) | Manual only |

## Source Format Organization

### Apex Classes by Layer

```
force-app/main/default/classes/
├── controllers/
│   ├── B2BCartController.cls
│   ├── B2BCartController.cls-meta.xml
│   ├── B2BProductSearchController.cls
│   └── B2BProductSearchController.cls-meta.xml
├── services/
│   ├── CartValidationService.cls
│   ├── CartPricingService.cls
│   ├── OrderCreationService.cls
│   └── ShippingCalculatorService.cls
├── selectors/
│   ├── ProductSelector.cls
│   ├── PricebookEntrySelector.cls
│   ├── CartItemSelector.cls
│   └── OrderSelector.cls
├── domains/
│   ├── CartItems.cls          # Trigger handler for CartItem
│   ├── Orders.cls             # Trigger handler for Order
│   └── WebCarts.cls           # Trigger handler for WebCart
├── integrations/
│   ├── ERPOrderSyncService.cls
│   ├── InventorySyncService.cls
│   └── PaymentGatewayAdapter.cls
├── utils/
│   ├── B2BCommerceUtils.cls
│   ├── JsonSerializationUtil.cls
│   └── LoggingUtil.cls
└── tests/
    ├── CartValidationServiceTest.cls
    ├── B2BCartControllerTest.cls
    ├── ProductSelectorTest.cls
    └── ERPOrderSyncServiceTest.cls
```

### LWC Components by Domain

```
force-app/main/default/lwc/
├── productDetailCard/
│   ├── productDetailCard.html
│   ├── productDetailCard.js
│   ├── productDetailCard.js-meta.xml
│   └── productDetailCard.css
├── cartSummaryPanel/
├── checkoutShippingStep/
├── checkoutPaymentStep/
├── orderConfirmation/
├── reorderButton/
└── sharedComponents/
    ├── quantitySelector/
    ├── priceDisplay/
    └── loadingSpinner/
```

## .forceignore Patterns

The `.forceignore` file prevents environment-specific or noisy metadata from being tracked in source control.

```
# .forceignore

# Profiles (environment-specific, use Permission Sets instead)
**/profiles/**

# Admin profile always has issues
Admin.profile-meta.xml

# Package-installed metadata (managed by package upgrade, not source control)
**/installedPackages/**

# Experience Cloud generated assets (regenerated on publish)
**/experiences/**/views/**
**/experiences/**/routes/**
**/siteDotComSites/**

# Standard objects we don't customize
**/objects/Account/listViews/**
**/objects/Contact/listViews/**

# IDE and OS artifacts
**/.sfdx/**
**/.sf/**
**/.localdevserver/**
**/node_modules/**
**/.DS_Store
**/Thumbs.db

# Apex test results
**/test-results/**

# Large static resources (managed separately)
**/staticresources/large_*

# Org-specific settings
**/settings/Security.settings-meta.xml
**/settings/OrgPreferenceSettings.settings-meta.xml
```

## .gitignore Template

```gitignore
# Salesforce DX
.sfdx/
.sf/
.localdevserver/

# Node
node_modules/
package-lock.json

# IDE
.vscode/
!.vscode/extensions.json
!.vscode/settings.json
.idea/

# OS
.DS_Store
Thumbs.db
Desktop.ini

# Logs and temp
*.log
tmp/
test-results/

# Environment files (NEVER commit credentials)
.env
.env.local
.env.*.local

# Build artifacts
deploy/
destructiveChanges/
```

## Namespace Configuration

### Unmanaged Project (Most B2B Implementations)

For custom B2B Commerce implementations, leave namespace empty:

```json
{
  "namespace": ""
}
```

### Referencing the B2B Commerce Managed Package

The B2B Commerce managed package uses the `commerce` namespace. When extending managed
package components:

```apex
// Reference managed package types with namespace prefix
commerce.CartExtension cart = new commerce.CartExtension();

// Or use without namespace if the class is in the same namespace
```

### Dependency Declaration

If your project depends on the B2B Commerce managed package:

```json
{
  "packageDirectories": [
    {
      "path": "force-app",
      "default": true,
      "dependencies": [
        {
          "package": "B2B Commerce for Lightning",
          "versionNumber": "4.30.0.LATEST"
        }
      ]
    }
  ]
}
```

> Check the actual installed version in Setup → Installed Packages. The version number
> above is an example — always verify against your org.

## Scratch Org Definition File

The scratch org definition file specifies org shape, features, and settings needed
for B2B Commerce development.

Location: `config/project-scratch-def.json`

```json
{
  "orgName": "B2B Commerce Dev",
  "edition": "Enterprise",
  "features": [
    "B2BCommerce",
    "Communities",
    "LightningSalesConsole",
    "ServiceCloud",
    "MultiCurrency"
  ],
  "settings": {
    "experiencesSettings": {
      "enableExperienceBundleBasedSna498": true
    },
    "commerceSettings": {
      "enableB2BCommerce": true
    },
    "omniChannelSettings": {
      "enableOmniChannel": false
    },
    "languageSettings": {
      "enableTranslationWorkbench": false
    }
  }
}
```

> See `scratch-org-config.md` for detailed scratch org setup including post-create scripts.

## Dev Hub Configuration

### Authorize the Dev Hub

```bash
# Interactive browser login
sf org login web --set-default-dev-hub --alias DevHub

# JWT-based login (for CI/CD)
sf org login jwt \
  --client-id $CONSUMER_KEY \
  --jwt-key-file server.key \
  --username devhub@company.com \
  --set-default-dev-hub \
  --alias DevHub
```

### Verify Dev Hub Status

```bash
sf org list --all
sf org display --target-org DevHub
```

### Enable Dev Hub Features

In the Dev Hub org (Setup):
1. Enable **Dev Hub** under Setup → Development → Dev Hub
2. Enable **Scratch Org Snapshots** (if available) for faster org spin-up
3. Enable **Second-Generation Packaging** if building managed packages
4. Grant **Salesforce DX User** permission set to developers

## VS Code Extensions

### Required Extensions

| Extension | ID | Purpose |
|---|---|---|
| Salesforce Extension Pack | `salesforce.salesforcedx-vscode` | Core SFDX tools |
| Salesforce CLI Integration | `salesforce.salesforcedx-vscode-core` | CLI commands in VS Code |
| Apex Language Server | `salesforce.salesforcedx-vscode-apex` | Apex IntelliSense |
| LWC Language Server | `salesforce.salesforcedx-vscode-lwc` | LWC IntelliSense |
| Apex Replay Debugger | `salesforce.salesforcedx-vscode-apex-replay-debugger` | Debug logs |
| Lightning Explorer | `salesforce.salesforcedx-vscode-lightning` | Lightning component tree |

### Recommended Extensions

| Extension | ID | Purpose |
|---|---|---|
| ESLint | `dbaeumer.vscode-eslint` | LWC linting |
| Prettier | `esbenp.prettier-vscode` | Code formatting |
| Apex PMD | `chuckjonas.apex-pmd` | Apex static analysis |
| SOQL Builder | `salesforce.salesforcedx-vscode-soql` | Visual SOQL query builder |
| GitLens | `eamodio.gitlens` | Git history and blame |

### VS Code Settings for Salesforce

```json
{
  "salesforcedx-vscode-core.retrieve-test-code-coverage": true,
  "editor.formatOnSave": true,
  "eslint.validate": ["javascript", "html"],
  "apex.enable-semantic-errors": true,
  "files.exclude": {
    "**/.sfdx": true,
    "**/.sf": true,
    "**/node_modules": true
  }
}
```

## Project Initialization Workflow

### New Project from Scratch

```bash
# 1. Create the SFDX project
sf project generate --name b2b-commerce-project --template standard

# 2. Navigate into project
cd b2b-commerce-project

# 3. Initialize git
git init
git add .
git commit -m "Initial SFDX project setup"

# 4. Create scratch org definition
mkdir -p config
# Copy the scratch org definition from scratch-org-config.md

# 5. Authorize Dev Hub
sf org login web --set-default-dev-hub --alias DevHub

# 6. Create scratch org
sf org create scratch \
  --definition-file config/project-scratch-def.json \
  --alias b2b-dev \
  --duration-days 30 \
  --set-default

# 7. Push source
sf project deploy start

# 8. Open the org
sf org open
```

### Cloning an Existing Project

```bash
# 1. Clone repository
git clone https://github.com/your-org/b2b-commerce-project.git
cd b2b-commerce-project

# 2. Install dependencies (if using npm for LWC tests)
npm install

# 3. Authorize Dev Hub
sf org login web --set-default-dev-hub --alias DevHub

# 4. Create scratch org
sf org create scratch \
  --definition-file config/project-scratch-def.json \
  --alias b2b-dev \
  --duration-days 30 \
  --set-default

# 5. Install managed packages (if required)
sf package install --package 04t... --target-org b2b-dev --wait 10

# 6. Push source
sf project deploy start

# 7. Run post-create setup
# See scratch-org-config.md for setup scripts

# 8. Assign permission sets
sf org assign permset --name B2B_Commerce_Admin --target-org b2b-dev

# 9. Open org
sf org open --target-org b2b-dev
```

## Metadata API Version Reference

| API Version | Salesforce Release | B2B Commerce Features |
|---|---|---|
| 59.0 | Winter '24 | Enhanced checkout, cart extensions |
| 60.0 | Spring '24 | Improved promotions engine |
| 61.0 | Summer '24 | Reorder, enhanced search |
| 62.0 | Winter '25 | Latest (recommended baseline) |

Always use the latest stable API version unless you have a specific reason to pin
to an older version. Set `sourceApiVersion` in `sfdx-project.json` and in each
`.cls-meta.xml` file.

## Common Issues

| Issue | Solution |
|---|---|
| "Entity type not found" on deploy | Missing managed package or dependency; install it first |
| Source tracking conflicts | Run `sf project retrieve start` to sync, then resolve conflicts |
| API version mismatch | Align `sfdx-project.json` version with `.cls-meta.xml` files |
| `.forceignore` not working | Ensure pattern uses correct glob syntax; test with `sf project deploy preview` |
| LWC Jest tests fail after pull | Run `npm install` to update `@salesforce/sfdx-lwc-jest` |
| Profiles causing deploy failures | Add profiles to `.forceignore`; use Permission Sets instead |
