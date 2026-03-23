# Scratch Org Configuration for B2B Commerce

## Scratch Org Definition File

The definition file specifies the org shape, features, and settings required for
B2B Commerce development.

### Full B2B Commerce Scratch Org Definition

```json
{
  "orgName": "B2B Commerce Development",
  "edition": "Enterprise",
  "description": "Scratch org for B2B Commerce LWR store development",
  "hasSampleData": false,
  "features": [
    "B2BCommerce",
    "Communities",
    "LightningSalesConsole",
    "ServiceCloud",
    "MultiCurrency",
    "ContactsToMultipleAccounts",
    "PersonAccounts",
    "StateAndCountryPicklist"
  ],
  "settings": {
    "commerceSettings": {
      "enableB2BCommerce": true
    },
    "experiencesSettings": {
      "enableExperienceBundleBasedSna498": true
    },
    "lightningExperienceSettings": {
      "enableS1DesktopEnabled": true
    },
    "mobileSettings": {
      "enableS1EncryptedStoragePref2": false
    },
    "securitySettings": {
      "passwordPolicies": {
        "enableSetPasswordInApi": true
      },
      "sessionSettings": {
        "forceRelogin": false
      }
    },
    "orderSettings": {
      "enableOrders": true,
      "enableEnhancedCommerceOrders": true
    }
  }
}
```

Save as: `config/project-scratch-def.json`

### Minimal Scratch Org Definition

For rapid prototyping when you only need basic B2B Commerce features:

```json
{
  "orgName": "B2B Commerce Minimal",
  "edition": "Enterprise",
  "features": [
    "B2BCommerce",
    "Communities"
  ],
  "settings": {
    "commerceSettings": {
      "enableB2BCommerce": true
    },
    "experiencesSettings": {
      "enableExperienceBundleBasedSna498": true
    }
  }
}
```

## Required Features Reference

| Feature | Purpose | Required? |
|---|---|---|
| `B2BCommerce` | Core B2B Commerce objects (WebStore, WebCart, CartItem) | Yes |
| `Communities` | Experience Cloud sites (storefront) | Yes |
| `LightningSalesConsole` | Sales Console app for order management | Recommended |
| `ServiceCloud` | Case management for buyer support | Optional |
| `MultiCurrency` | Multi-currency price books and orders | If needed |
| `PersonAccounts` | Person accounts (B2B2C scenarios) | If needed |
| `ContactsToMultipleAccounts` | Contacts related to multiple buyer accounts | If needed |
| `StateAndCountryPicklist` | Standardized address picklists | Recommended |

## Required Settings Reference

| Setting Path | Purpose | Notes |
|---|---|---|
| `commerceSettings.enableB2BCommerce` | Activates B2B Commerce in the org | Must be `true` |
| `experiencesSettings.enableExperienceBundleBasedSna498` | Enables Experience Builder | Required for LWR store |
| `lightningExperienceSettings.enableS1DesktopEnabled` | Lightning Experience | Usually needed |
| `orderSettings.enableOrders` | Enables Order object | Required for checkout |
| `orderSettings.enableEnhancedCommerceOrders` | Enhanced Commerce Orders (LEX / Commerce order model) | Strongly recommended for B2B Commerce; **Enable Optional Price Books for Orders** may still need confirmation in **Setup → Order Settings** after scratch create |
| `securitySettings.passwordPolicies.enableSetPasswordInApi` | Allows setting buyer passwords via API | Useful for test data |

## Creating the Scratch Org

```bash
# Create with full definition
sf org create scratch \
  --definition-file config/project-scratch-def.json \
  --alias b2b-dev \
  --duration-days 30 \
  --set-default \
  --wait 15

# Verify creation
sf org display --target-org b2b-dev
```

## Post-Create Setup Script (Bash)

After creating a scratch org, B2B Commerce requires additional setup that cannot
be defined in the scratch org definition file.

```bash
#!/bin/bash
# scripts/setup-scratch-org.sh
# Usage: ./scripts/setup-scratch-org.sh [org-alias]

set -e

ORG_ALIAS="${1:-b2b-dev}"

echo "=== B2B Commerce Scratch Org Setup ==="
echo "Target org: $ORG_ALIAS"

# 1. Push source code
echo "--- Pushing source ---"
sf project deploy start --target-org "$ORG_ALIAS"

# 2. Assign permission sets
echo "--- Assigning permission sets ---"
sf org assign permset \
  --name B2B_Commerce_Admin \
  --target-org "$ORG_ALIAS"

sf org assign permset \
  --name B2B_Commerce_Buyer \
  --target-org "$ORG_ALIAS"

# 3. Create the B2B Commerce store (if using the commerce CLI extension)
echo "--- Creating B2B store ---"
sf commerce store create \
  --store-name "B2B Dev Store" \
  --template-name "B2B Commerce (LWR)" \
  --target-org "$ORG_ALIAS" || echo "Store creation skipped (manual setup may be required)"

# 4. Import sample data
echo "--- Loading sample data ---"
sf data import tree \
  --plan data/sample/Account-BuyerGroup-plan.json \
  --target-org "$ORG_ALIAS"

sf data import tree \
  --plan data/sample/Product-Pricebook-plan.json \
  --target-org "$ORG_ALIAS"

# 5. Create a buyer user
echo "--- Creating buyer user ---"
sf data create record \
  --sobject Contact \
  --values "FirstName='Test' LastName='Buyer' Email='buyer@test.com' AccountId='$(sf data query --query "SELECT Id FROM Account WHERE Name='Test Buyer Account' LIMIT 1" --target-org "$ORG_ALIAS" --json | jq -r '.result.records[0].Id')'" \
  --target-org "$ORG_ALIAS"

# 6. Run post-setup validation
echo "--- Validating setup ---"
sf apex run \
  --file scripts/apex/validate-b2b-setup.apex \
  --target-org "$ORG_ALIAS"

echo "=== Setup complete ==="
echo "Open the org with: sf org open --target-org $ORG_ALIAS"
```

## Post-Create Setup Script (PowerShell)

```powershell
# scripts/setup-scratch-org.ps1
# Usage: .\scripts\setup-scratch-org.ps1 -OrgAlias "b2b-dev"

param(
    [string]$OrgAlias = "b2b-dev"
)

$ErrorActionPreference = "Stop"

Write-Host "=== B2B Commerce Scratch Org Setup ===" -ForegroundColor Cyan
Write-Host "Target org: $OrgAlias"

# 1. Push source code
Write-Host "--- Pushing source ---" -ForegroundColor Yellow
sf project deploy start --target-org $OrgAlias

# 2. Assign permission sets
Write-Host "--- Assigning permission sets ---" -ForegroundColor Yellow
sf org assign permset --name B2B_Commerce_Admin --target-org $OrgAlias
sf org assign permset --name B2B_Commerce_Buyer --target-org $OrgAlias

# 3. Create B2B store
Write-Host "--- Creating B2B store ---" -ForegroundColor Yellow
try {
    sf commerce store create `
        --store-name "B2B Dev Store" `
        --template-name "B2B Commerce (LWR)" `
        --target-org $OrgAlias
} catch {
    Write-Host "Store creation skipped. Manual setup may be required." -ForegroundColor DarkYellow
}

# 4. Import sample data
Write-Host "--- Loading sample data ---" -ForegroundColor Yellow
sf data import tree --plan data/sample/Account-BuyerGroup-plan.json --target-org $OrgAlias
sf data import tree --plan data/sample/Product-Pricebook-plan.json --target-org $OrgAlias

# 5. Run validation
Write-Host "--- Validating setup ---" -ForegroundColor Yellow
sf apex run --file scripts/apex/validate-b2b-setup.apex --target-org $OrgAlias

Write-Host "=== Setup complete ===" -ForegroundColor Green
Write-Host "Open the org with: sf org open --target-org $OrgAlias"
```

## Sample Data Loading

### Data Plan Structure

Organize sample data as SFDX data tree exports:

```
data/sample/
├── Account-BuyerGroup-plan.json
├── Accounts.json
├── BuyerGroups.json
├── BuyerGroupMembers.json
├── Product-Pricebook-plan.json
├── Product2s.json
├── Pricebook2s.json
├── PricebookEntrys.json
├── ProductCategorys.json
└── ProductCategoryProducts.json
```

### Account-BuyerGroup Plan

```json
[
  {
    "sobject": "Account",
    "saveRefs": true,
    "resolveRefs": false,
    "files": ["Accounts.json"]
  },
  {
    "sobject": "BuyerGroup",
    "saveRefs": true,
    "resolveRefs": false,
    "files": ["BuyerGroups.json"]
  },
  {
    "sobject": "BuyerGroupMember",
    "saveRefs": false,
    "resolveRefs": true,
    "files": ["BuyerGroupMembers.json"]
  }
]
```

### Sample Account Data

```json
{
  "records": [
    {
      "attributes": {
        "type": "Account",
        "referenceId": "TestBuyerAccountRef"
      },
      "Name": "Test Buyer Account",
      "Type": "Customer",
      "BillingStreet": "123 Commerce St",
      "BillingCity": "San Francisco",
      "BillingState": "CA",
      "BillingPostalCode": "94105",
      "BillingCountry": "US"
    }
  ]
}
```

### Validation Apex Script

```apex
// scripts/apex/validate-b2b-setup.apex
Integer accountCount = [SELECT COUNT() FROM Account WHERE Type = 'Customer'];
Integer productCount = [SELECT COUNT() FROM Product2 WHERE IsActive = true];
Integer pbeCount = [SELECT COUNT() FROM PricebookEntry WHERE IsActive = true];
Integer bgCount = [SELECT COUNT() FROM BuyerGroup];

System.debug('=== B2B Setup Validation ===');
System.debug('Buyer Accounts: ' + accountCount);
System.debug('Active Products: ' + productCount);
System.debug('Price Book Entries: ' + pbeCount);
System.debug('Buyer Groups: ' + bgCount);

if (accountCount == 0) System.debug('WARNING: No buyer accounts found');
if (productCount == 0) System.debug('WARNING: No active products found');
if (pbeCount == 0) System.debug('WARNING: No price book entries found');
if (bgCount == 0) System.debug('WARNING: No buyer groups found');
```

## Org Shape vs Scratch Org Definition

| Factor | Scratch Org Definition | Org Shape |
|---|---|---|
| Configuration source | JSON file in source control | Snapshot of a source org |
| Reproducibility | Fully deterministic from code | Depends on source org state |
| Setup speed | Slower (features enabled at create time) | Faster (pre-configured shape) |
| Maintenance | Update JSON when features change | Re-snapshot when source org changes |
| Team consistency | Everyone uses same definition file | Everyone gets same org shape |
| Custom objects/fields | Must deploy after creation | Included in shape |
| Installed packages | Must install after creation | Included in shape |
| Best for | Greenfield projects, CI/CD | Mature projects with complex config |

### When to Use Org Shape

- Project has many custom objects and fields that take time to deploy
- Managed packages are installed that take time to install from scratch
- Complex org configuration that is hard to replicate via scratch def
- Team wants identical baseline orgs without running setup scripts

### How to Create an Org Shape

```bash
# Create a shape from a source org
sf org create shape --target-org SourceOrg

# Use the shape in scratch org definition
# Add to project-scratch-def.json:
{
  "orgName": "B2B from Shape",
  "sourceOrg": "00Dxxxxxxxxxxxx"
}
```

## Scratch Org Limits and Duration

| Limit | Value | Notes |
|---|---|---|
| Max active scratch orgs | 40–200 (depends on Dev Hub edition) | Check with `sf limits api display --target-org DevHub` |
| Max daily scratch org creates | 80–200 | Resets at midnight UTC |
| Default duration | 7 days | Set with `--duration-days` |
| Max duration | 30 days | Extended by logging in before expiry |
| Storage per scratch org | 200 MB data, 50 MB file | May be insufficient for large catalogs |

### Extending Scratch Org Life

```bash
# Scratch orgs expire based on duration-days from creation
# There is no way to extend an existing scratch org's expiration
# Plan duration based on sprint length

# Check expiration
sf org list --all

# Delete expired orgs to free slots
sf org delete scratch --target-org expired-org --no-prompt
```

## Snapshot Orgs

Snapshot orgs provide a pre-configured baseline that spins up faster than scratch
orgs with post-create scripts.

### Creating a Snapshot

```bash
# Create a snapshot from a configured scratch org
sf org create snapshot \
  --source-org configured-scratch-org \
  --name B2BCommerceBaseline \
  --description "B2B Commerce with store, products, and buyer groups"

# Check snapshot status
sf org get snapshot --snapshot B2BCommerceBaseline
```

### Using a Snapshot

```json
{
  "orgName": "B2B from Snapshot",
  "snapshot": "B2BCommerceBaseline"
}
```

```bash
sf org create scratch \
  --definition-file config/snapshot-scratch-def.json \
  --alias b2b-snapshot \
  --duration-days 14 \
  --set-default
```

### When to Use Snapshots

- B2B Commerce store setup takes > 10 minutes via scripts
- Team creates scratch orgs frequently (multiple per day)
- CI/CD pipeline needs fast org provisioning
- Complex sample data that is slow to import

## Scratch Org Pool Strategies

For teams with multiple developers, maintain a pool of pre-built scratch orgs to
eliminate wait times.

### Pool Management Script

```bash
#!/bin/bash
# scripts/manage-scratch-pool.sh

POOL_SIZE=5
ORG_PREFIX="b2b-pool"
SCRATCH_DEF="config/project-scratch-def.json"
DURATION=7

# Count active pool orgs
ACTIVE=$(sf org list --json | jq "[.result.scratchOrgs[] | select(.alias | startswith(\"$ORG_PREFIX\")) | select(.isExpired == false)] | length")

echo "Active pool orgs: $ACTIVE / $POOL_SIZE"

# Create orgs to fill pool
NEEDED=$((POOL_SIZE - ACTIVE))
if [ "$NEEDED" -gt 0 ]; then
  echo "Creating $NEEDED orgs..."
  for i in $(seq 1 $NEEDED); do
    ALIAS="${ORG_PREFIX}-$(date +%s)-${i}"
    sf org create scratch \
      --definition-file "$SCRATCH_DEF" \
      --alias "$ALIAS" \
      --duration-days "$DURATION" \
      --no-track-source \
      --wait 15 &
  done
  wait
  echo "Pool replenished"
fi

# Assign an org from pool
AVAILABLE=$(sf org list --json | jq -r "[.result.scratchOrgs[] | select(.alias | startswith(\"$ORG_PREFIX\")) | select(.isExpired == false) | .alias] | first")
if [ "$AVAILABLE" != "null" ]; then
  echo "Available org: $AVAILABLE"
else
  echo "No orgs available in pool"
fi
```

### CumulusCI Pool (Alternative)

If using CumulusCI, leverage its built-in org pool management:

```yaml
# cumulusci.yml
orgs:
  scratch:
    dev:
      config_file: config/project-scratch-def.json
      days: 7
    b2b_pool:
      config_file: config/project-scratch-def.json
      days: 7
      namespaced: false
```

```bash
# Create pooled orgs
cci org scratch b2b_pool --pool 5

# Claim an org from the pool
cci org scratch_claim b2b_pool
```

## Common Scratch Org Issues

| Issue | Cause | Solution |
|---|---|---|
| `B2BCommerce feature not available` | Dev Hub edition doesn't support B2B | Use Enterprise or Unlimited edition Dev Hub |
| `LIMIT_EXCEEDED` on create | Hit daily scratch org limit | Delete unused orgs; wait for limit reset at midnight UTC |
| Store creation fails | B2B Commerce not fully enabled | Run `sf commerce store create` with correct template name |
| `Communities feature not enabled` | Missing `Communities` in features list | Add `"Communities"` to features array in scratch def |
| Product search returns empty | Search index not built | Wait 5–10 minutes after data load; or trigger reindex |
| Buyer can't log in | No Experience Cloud member, or user not active | Add contact as member of the community; activate user |
| `FIELD_CUSTOM_VALIDATION_EXCEPTION` on data load | Validation rules from managed package | Deactivate rules during load; reactivate after |
| Scratch org runs out of storage | Large product catalog or media | Reduce sample data set; use external media URLs |
| `INSUFFICIENT_ACCESS_ON_CROSS_REFERENCE_ENTITY_ID` | Missing sharing or permission set | Assign correct permission sets; check OWD settings |
| Checkout flow fails | Missing payment gateway or shipping config | Configure test payment gateway; set up default shipping |

## Scratch Org Cleanup

```bash
# List all scratch orgs with expiration status
sf org list --all

# Delete a specific scratch org
sf org delete scratch --target-org b2b-dev --no-prompt

# Delete all expired scratch orgs
sf org list --json | jq -r '.result.scratchOrgs[] | select(.isExpired == true) | .alias' | while read alias; do
  sf org delete scratch --target-org "$alias" --no-prompt 2>/dev/null
done

echo "Expired orgs cleaned up"
```
