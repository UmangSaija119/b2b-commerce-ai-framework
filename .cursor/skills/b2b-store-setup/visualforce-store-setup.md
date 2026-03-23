# B2B Commerce for Visualforce (CloudCraze) — Store Setup Guide

## Overview

This guide covers setup of B2B Commerce stores on the Visualforce/CloudCraze platform, including managed package installation, storefront configuration, customization patterns, and migration to Lightning Experience (LEX).

> **Important:** CloudCraze (now B2B Commerce for Visualforce) is in maintenance mode. Salesforce recommends migrating to B2B Commerce on Lightning Experience for new implementations. This guide also includes a migration section.

---

## 1. Prerequisites

### Salesforce Edition Requirements

- Enterprise Edition or higher
- API access enabled
- My Domain configured and deployed

### Managed Package Installation

1. Obtain the CloudCraze managed package installation URL from Salesforce support or your implementation partner.
2. Navigate to **Setup → Installed Packages → Install a Package**.
3. Enter the package installation link.
4. Select **Install for All Users** (recommended) or **Install for Admins Only**.
5. Approve third-party access if prompted.
6. Wait for installation confirmation email.

### Post-Installation Verification

```sql
-- Verify core CloudCraze objects exist
SELECT QualifiedApiName FROM EntityDefinition
WHERE QualifiedApiName LIKE 'ccrz__%'
ORDER BY QualifiedApiName
LIMIT 50
```

Key objects to verify:
- `ccrz__E_StoreFront__c`
- `ccrz__E_Product__c`
- `ccrz__E_Category__c`
- `ccrz__E_PriceList__c`
- `ccrz__E_PriceListItem__c`
- `ccrz__E_Cart__c`
- `ccrz__E_CartItem__c`

---

## 2. CC Admin Setup Wizard

The CC Admin setup wizard configures core storefront settings.

### Step-by-Step Walkthrough

1. Navigate to the **CC Admin** tab (installed with the managed package).
2. Click **Storefront Setup**.

#### Step 2a: Create Storefront Record

| Field | Value | Notes |
|-------|-------|-------|
| `Name` | e.g., `Acme B2B Store` | Display name |
| `ccrz__StorefrontName__c` | e.g., `AcmeB2B` | URL-safe identifier; no spaces |
| `ccrz__Enabled__c` | `true` | Activates the storefront |
| `ccrz__DefaultCurrency__c` | `USD` | ISO currency code |
| `ccrz__DefaultLanguage__c` | `en_US` | Locale code |
| `ccrz__UseDefaultBilling__c` | `true` | Pre-fill billing address |
| `ccrz__UseDefaultShipping__c` | `true` | Pre-fill shipping address |

#### Step 2b: Configure CC Settings

CC Settings (`ccrz__E_Setting__c`) control storefront behavior. Key settings:

| Setting Name | Page | Value | Purpose |
|---|---|---|---|
| `c.url` | Global | Store URL path | Base URL for storefront |
| `pg.srch.rsltpp` | Search | `20` | Results per page |
| `p.gst.enabled` | Global | `true`/`false` | Enable guest browsing |
| `c.pmt.gateway` | Checkout | Gateway class name | Payment processor |
| `pg.ctgy.dspMd` | Category | `LIST`/`GRID` | Default product display |

#### Step 2c: Assign Permission Sets

Assign these managed permission sets to relevant users:

- **CC Admin** — full administrative access
- **CC Buyer** — standard buyer access
- **CC Guest** — unauthenticated browsing (if enabled)

```apex
public class CCPermissionAssigner {
    public static void assignBuyerPermission(Set<Id> userIds) {
        PermissionSet ps = [
            SELECT Id FROM PermissionSet
            WHERE Name = 'ccrz__CC_Buyer'
            LIMIT 1
        ];

        List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
        for (Id userId : userIds) {
            assignments.add(new PermissionSetAssignment(
                AssigneeId = userId,
                PermissionSetId = ps.Id
            ));
        }
        insert assignments;
    }
}
```

---

## 3. E_StoreFront__c Configuration

The `ccrz__E_StoreFront__c` object is the root configuration for each CloudCraze store.

### Key Fields

| Field API Name | Type | Description |
|---|---|---|
| `ccrz__StorefrontName__c` | Text | Unique storefront identifier |
| `ccrz__Enabled__c` | Checkbox | Activates/deactivates the store |
| `ccrz__DefaultCurrency__c` | Text | ISO 4217 currency code |
| `ccrz__DefaultLanguage__c` | Text | Default locale |
| `ccrz__PriceList__c` | Lookup | Default price list |
| `ccrz__EnableGuestBrowsing__c` | Checkbox | Allow unauthenticated browsing |
| `ccrz__CartEncryptionKey__c` | Text | Encryption key for cart data |
| `ccrz__CheckoutConfig__c` | Text | Checkout flow configuration |

### Multi-Storefront Architecture

CloudCraze supports multiple storefronts in a single org by creating additional `E_StoreFront__c` records, each with a unique `StorefrontName__c` value. Configure separate:
- Price lists per storefront
- Category hierarchies per storefront
- CC Settings per storefront (settings can be scoped to a storefront name)

---

## 4. Product and Catalog Setup

### CC_Category__c Hierarchy

```apex
// Top-level category
ccrz__E_Category__c topCat = new ccrz__E_Category__c(
    Name = 'Industrial Equipment',
    ccrz__CategoryID__c = 'IND-EQUIP',
    ccrz__Enabled__c = true,
    ccrz__StartDate__c = Date.today(),
    ccrz__Sequence__c = 1
);
insert topCat;

// Child category
ccrz__E_Category__c childCat = new ccrz__E_Category__c(
    Name = 'Power Tools',
    ccrz__CategoryID__c = 'POWER-TOOLS',
    ccrz__ParentCategory__c = topCat.Id,
    ccrz__Enabled__c = true,
    ccrz__StartDate__c = Date.today(),
    ccrz__Sequence__c = 1
);
insert childCat;
```

### CC_Product__c Setup

```apex
ccrz__E_Product__c product = new ccrz__E_Product__c(
    Name = 'Heavy Duty Drill',
    ccrz__SKU__c = 'HDD-001',
    ccrz__ProductStatus__c = 'Released',
    ccrz__ShortDesc__c = 'Industrial-grade heavy duty drill',
    ccrz__StartDate__c = Date.today(),
    ccrz__ProductType__c = 'Product'
);
insert product;
```

### CC_PriceList__c and Price List Items

```apex
ccrz__E_PriceList__c priceList = new ccrz__E_PriceList__c(
    Name = 'Standard Price List',
    ccrz__Enabled__c = true,
    ccrz__StartDate__c = Date.today(),
    ccrz__CurrencyISOCode__c = 'USD'
);
insert priceList;

ccrz__E_PriceListItem__c pli = new ccrz__E_PriceListItem__c(
    ccrz__Pricelist__c = priceList.Id,
    ccrz__Product__c = product.Id,
    ccrz__Price__c = 299.99,
    ccrz__StartDate__c = Date.today()
);
insert pli;
```

---

## 5. Visualforce Page Overrides

CloudCraze ships default Visualforce pages. Override them for custom UI requirements.

### Override Pattern

```apex
// Custom controller extension for product detail page
public class ProductDetailExtension {
    private ccrz__E_Product__c product;

    public ProductDetailExtension(ApexPages.StandardController ctrl) {
        this.product = (ccrz__E_Product__c) ctrl.getRecord();
    }

    public List<ccrz__E_Product__c> getRelatedProducts() {
        return [
            SELECT Id, Name, ccrz__SKU__c, ccrz__ShortDesc__c
            FROM ccrz__E_Product__c
            WHERE ccrz__ProductStatus__c = 'Released'
            AND Id != :product.Id
            WITH SECURITY_ENFORCED
            LIMIT 10
        ];
    }
}
```

### Common Page Overrides

| Page | Default VF Page | Override Purpose |
|------|----------------|------------------|
| Product Detail | `ccrz__ProductDetails` | Custom layout, related products |
| Category | `ccrz__CategoryList` | Custom filtering, grid layout |
| Cart | `ccrz__Cart` | Custom pricing display |
| Checkout | `ccrz__Checkout` | Custom payment flow |

---

## 6. Key CloudCraze Apex Hooks

CloudCraze provides extension points via interfaces and virtual classes.

### ccrz.cc_hk_Payment (Payment Hook)

```apex
global class CustomPaymentHook implements ccrz.cc_hk_Payment {
    global Map<String, Object> processPayment(Map<String, Object> inputData) {
        String cartId = (String) inputData.get(ccrz.cc_hk_Payment.PARAM_CART_ENCID);
        Decimal amount = (Decimal) inputData.get(ccrz.cc_hk_Payment.PARAM_AMOUNT);

        // Custom payment gateway integration
        Map<String, Object> result = new Map<String, Object>();
        result.put(ccrz.cc_hk_Payment.PARAM_TRANSACTION_PROCESSED, true);
        return result;
    }
}
```

### ccrz.cc_hk_Pricing (Pricing Hook)

```apex
global class CustomPricingHook extends ccrz.cc_hk_Pricing {
    global override Map<String, Object> price(Map<String, Object> inputData) {
        Map<String, Object> result = super.price(inputData);
        // Apply custom discount logic
        return result;
    }
}
```

### Registering Hooks

Register hooks in CC Settings:

| Setting Name | Value |
|---|---|
| `c.cls.pmt` | `CustomPaymentHook` |
| `c.cls.prc` | `CustomPricingHook` |
| `c.cls.shp` | `CustomShippingHook` |

---

## 7. CloudCraze to LEX Migration Guide

### Migration Strategy Overview

```
Phase 1: Assessment (2-4 weeks)
  └── Inventory CC customizations, hooks, VF overrides
  └── Map CC objects to standard B2B Commerce objects
  └── Identify integration touchpoints

Phase 2: LEX Store Build (4-8 weeks)
  └── Create WebStore with LWR template
  └── Configure buyer groups, entitlements, catalog
  └── Build LWC replacements for VF overrides

Phase 3: Data Migration (2-4 weeks)
  └── Migrate products, categories, pricing
  └── Migrate order history
  └── Migrate customer accounts and contacts

Phase 4: Integration Repointing (2-4 weeks)
  └── Redirect API integrations to standard objects
  └── Update external system mappings

Phase 5: Testing & Cutover (2-4 weeks)
  └── UAT with buyer accounts
  └── Performance testing
  └── Go-live and CC decommission
```

### Data Mapping: CC Objects → Standard B2B Commerce Objects

| CloudCraze Object | Standard B2B Object | Notes |
|----|----|----|
| `ccrz__E_Product__c` | `Product2` | Map SKU to `StockKeepingUnit` |
| `ccrz__E_Category__c` | `ProductCategory` | Recreate hierarchy via `ParentCategoryId` |
| `ccrz__E_PriceList__c` | `Pricebook2` | One price list = one pricebook |
| `ccrz__E_PriceListItem__c` | `PricebookEntry` | Map price to `UnitPrice` |
| `ccrz__E_Cart__c` | `WebCart` | Active carts only; historical carts can be archived |
| `ccrz__E_CartItem__c` | `CartItem` | Map quantity and price fields |
| `ccrz__E_Order__c` | `Order` | Map to standard Order with B2B record type |
| `ccrz__E_OrderItem__c` | `OrderItem` | Map line items |
| `ccrz__E_StoreFront__c` | `WebStore` | One storefront = one WebStore |
| `ccrz__E_AccountGroup__c` | `BuyerGroup` | Map group members |

### Product Migration Example

```apex
public class CCProductMigrator {
    public static void migrateProducts(List<ccrz__E_Product__c> ccProducts) {
        List<Product2> products = new List<Product2>();

        for (ccrz__E_Product__c cc : ccProducts) {
            products.add(new Product2(
                Name = cc.Name,
                StockKeepingUnit = cc.ccrz__SKU__c,
                Description = cc.ccrz__ShortDesc__c,
                IsActive = (cc.ccrz__ProductStatus__c == 'Released'),
                ExternalId = cc.ccrz__SKU__c
            ));
        }

        upsert Security.stripInaccessible(AccessType.CREATABLE, products)
            .getRecords() Product2.ExternalId;
    }
}
```

---

## 8. Common CloudCraze Customization Patterns

### Custom Remote Action Override

CloudCraze uses JavaScript remoting extensively. Override default remote actions by registering custom Apex classes in CC Settings.

```apex
global class CustomProductRemote extends ccrz.cc_RemoteActionController {
    @RemoteAction
    global static Map<String, Object> fetchProduct(Map<String, Object> inputData) {
        Map<String, Object> result = ccrz.cc_CallContext.init(inputData);
        String sku = (String) inputData.get('sku');

        ccrz__E_Product__c product = [
            SELECT Id, Name, ccrz__SKU__c, ccrz__ShortDesc__c, ccrz__LongDesc__c
            FROM ccrz__E_Product__c
            WHERE ccrz__SKU__c = :sku
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];

        result.put('product', product);
        return result;
    }
}
```

### Custom Widget

Extend the CloudCraze widget framework for reusable UI components:

```html
<!-- VF Component: CC_CustomWidget -->
<apex:component controller="CustomWidgetController">
    <apex:attribute name="productId" type="String" description="Product ID" />
    <div class="cc-custom-widget">
        <apex:repeat value="{!specifications}" var="spec">
            <div class="spec-row">
                <span class="spec-label">{!spec.Label__c}</span>
                <span class="spec-value">{!spec.Value__c}</span>
            </div>
        </apex:repeat>
    </div>
</apex:component>
```

### Session and Context Management

CloudCraze uses `ccrz.cc_CallContext` for session state:

```apex
// Access current storefront context
String storefrontName = ccrz.cc_CallContext.storefront;
String currencyCode = ccrz.cc_CallContext.currencyCode;
Id effectiveAccountId = ccrz.cc_CallContext.effAccountId;
String portalUserId = ccrz.cc_CallContext.portalUserId;
```

---

## Troubleshooting Quick Reference

| Issue | Check |
|-------|-------|
| Blank storefront page | `E_StoreFront__c.Enabled__c` = true; CC Settings `c.url` configured |
| Products not displaying | `E_Product__c.ProductStatus__c` = 'Released'; date ranges valid |
| Pricing errors | `E_PriceListItem__c` linked to correct `E_PriceList__c` and product |
| Permission errors | CC_Buyer permission set assigned; profile has VF page access |
| Hook not firing | CC Setting registered with correct class name; class is `global` |
| Cart errors | `CartEncryptionKey__c` set on storefront; session valid |
