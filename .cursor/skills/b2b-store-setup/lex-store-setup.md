# B2B Commerce on Lightning Experience (LWR) — Store Setup Guide

## Overview

This guide covers end-to-end setup of a B2B Commerce store on Lightning Experience using the LWR (Lightning Web Runtime) template. All Apex examples target API version 62.0.

### Prerequisites (before WebStore or All Sites)

Configure the org in **this order**:

1. **Enable Commerce** — **Setup → Feature Settings → Commerce → Settings** → **Enable Commerce** ON → Save.
2. **Order Settings** — **Setup → Feature Settings → Sales → Order Settings**:
   - **Enable Orders** ON
   - **Enable Enhanced Commerce Orders** ON → Save (often **cannot be disabled** later)
   - **Enable Optional Price Books for Orders** ON → Save  
   If you skip step 2, **B2B Commerce (LWR)** may not show when you create a site from **Digital Experiences → All Sites → New**, even with correct licenses.

---

## 1. WebStore Creation

### Via Setup UI

1. Navigate to **Setup → Feature Settings → Commerce → Stores**.
2. Click **New Store**.
3. Select the **B2B Commerce (LWR)** template.
4. Enter a store name (e.g., `Acme B2B Store`) and optional description.
5. Click **Create** — Salesforce provisions the WebStore record and associated Experience site.

### Via Apex (ConnectApi)

Use `ConnectApi.CommerceStorefront` for programmatic store provisioning in scratch org setup scripts or CI pipelines.

```apex
public class WebStoreProvisioner {
    public static Id createStore(String storeName) {
        ConnectApi.CommerceStorefrontInput input = new ConnectApi.CommerceStorefrontInput();
        input.name = storeName;
        input.type = ConnectApi.CommerceStoreType.B2B;

        ConnectApi.CommerceStorefront result =
            ConnectApi.CommerceStorefront.createCommerceStorefront(input);

        return result.webstoreId;
    }
}
```

### Via Metadata API / SFDX

```bash
sf commerce store create -n "Acme B2B Store" -t "B2B Commerce (LWR)" -o myOrg
```

### Key WebStore fields

| Field                 | Purpose                                         |
|-----------------------|-------------------------------------------------|
| `Name`                | Display name of the store                       |
| `Type`                | `B2B` or `B2C`                                  |
| `DefaultLanguage`     | ISO language code                               |
| `PaginationSize`      | Products per page in search results             |
| `MaxValuesPerFacet`   | Maximum filter values shown per facet           |
| `OrderLifeCycleType`  | `MANAGED` (standard) or `UNMANAGED` (custom)    |

---

## 2. Experience Builder Site Creation

1. After WebStore creation, navigate to **Setup → Digital Experiences → All Sites**.
2. The store wizard creates a site automatically. If creating manually:
   - Click **New** → select **B2B Commerce (LWR)** template.  
     *If this template is missing, confirm **Commerce** is enabled and **Order Settings** (see prerequisites above) include **Enhanced Commerce Orders** and **Optional Price Books for Orders**.*
   - Link to the WebStore created above.
3. Configure the site URL prefix (e.g., `/b2b`).
4. Click **Create**.

### Post-Creation Steps

- Open the site in **Experience Builder**.
- Verify the default pages: Home, Product Detail, Product List, Cart, Checkout.
- Set the **Login Page** to use the B2B-appropriate login component.

---

## 3. Buyer Account Setup

A `BuyerAccount` record activates an Account for B2B purchasing.

### Via Setup UI

1. Navigate to the target Account record.
2. In the **Related** tab, under **Buyer Accounts**, click **New**.
3. Set `IsActive = true`.
4. Save.

### Via Apex

```apex
public class BuyerAccountService {
    public static void activateBuyerAccounts(Set<Id> accountIds) {
        List<BuyerAccount> buyers = new List<BuyerAccount>();
        for (Id accId : accountIds) {
            buyers.add(new BuyerAccount(
                BuyerId = accId,
                Name = 'Buyer-' + accId,
                IsActive = true
            ));
        }
        insert Security.stripInaccessible(AccessType.CREATABLE, buyers).getRecords();
    }
}
```

### Verification Query

```sql
SELECT Id, BuyerId, Name, IsActive
FROM BuyerAccount
WHERE BuyerId IN ('<accountId1>', '<accountId2>')
```

---

## 4. Buyer Group Setup

Buyer Groups control which accounts see which products and prices.

### Create Buyer Group

```apex
BuyerGroup bg = new BuyerGroup(
    Name = 'Enterprise Tier'
);
insert bg;
```

### Add Members

```apex
BuyerGroupMember bgm = new BuyerGroupMember(
    BuyerGroupId = bg.Id,
    BuyerId = targetAccountId
);
insert bgm;
```

### Via Setup UI

1. **Setup → Commerce → Buyer Groups → New**.
2. Enter name and description.
3. On the Buyer Group record, go to **Members** related list → **Add Members**.
4. Search for and select the target Account(s).

---

## 5. Store-to-Buyer-Group Mapping

The `WebStoreBuyerGroup` junction object connects a store with its buyer groups.

```apex
WebStoreBuyerGroup wsbg = new WebStoreBuyerGroup(
    WebStoreId = webStoreId,
    BuyerGroupId = buyerGroupId
);
insert wsbg;
```

Without this mapping, buyers authenticated against the store will not see any entitled products.

### Verification

```sql
SELECT Id, WebStoreId, BuyerGroupId
FROM WebStoreBuyerGroup
WHERE WebStoreId = :webStoreId
```

---

## 6. Entitlement Policy Setup

Entitlement policies control product visibility and pricing for buyer groups.

### Create Policy

```apex
CommerceEntitlementPolicy policy = new CommerceEntitlementPolicy(
    Name = 'Enterprise Product Access',
    IsActive = true,
    CanViewProduct = true,
    CanViewPrice = true
);
insert policy;
```

### Assign Products to Policy

```apex
CommerceEntitlementProduct cep = new CommerceEntitlementProduct(
    PolicyId = policy.Id,
    ProductId = product2Id
);
insert cep;
```

### Assign Policy to Buyer Group

```apex
CommerceEntitlementBuyerGroup cebg = new CommerceEntitlementBuyerGroup(
    PolicyId = policy.Id,
    BuyerGroupId = buyerGroupId
);
insert cebg;
```

### Via Setup UI

1. **Setup → Commerce → Entitlement Policies → New**.
2. Name the policy, set `IsActive`, check **Can View Product** and **Can View Price**.
3. On the policy record:
   - **Products** related list → add products or categories.
   - **Buyer Groups** related list → add the target buyer group.

---

## 7. Guest User Profile Configuration

Guest users can browse without logging in if the profile has correct permissions.

### Steps

1. Go to **Setup → Digital Experiences → All Sites**.
2. Click the site name → **Administration → Pages → Go to Force.com**.
3. Click **Public Access Settings** to open the guest user profile.
4. Under **Standard Object Permissions**, grant **Read** on:
   - `Product2`
   - `ProductCategory`
   - `PricebookEntry`
   - `ProductCategoryProduct`
5. Under **Custom Object Permissions**, grant **Read** on any custom objects used by storefront LWCs.
6. Under **Field-Level Security**, verify key fields are visible.

### Security Note

Never grant Create/Edit/Delete to the guest user profile. Only Read access for browsable objects.

---

## 8. Default Effective Account

Portal users need a default effective account to place orders.

### Configuration

1. Navigate to the store's **Experience Builder → Administration → Buyer Access**.
2. Set the **Default Account** for each buyer user.

### Programmatic Approach

```apex
public class EffectiveAccountService {
    public static Id getEffectiveAccountForUser(Id userId) {
        List<User> users = [
            SELECT Id, Contact.AccountId
            FROM User
            WHERE Id = :userId
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];
        if (users.isEmpty() || users[0].Contact?.AccountId == null) {
            throw new AuraHandledException('No effective account found for user.');
        }
        return users[0].Contact.AccountId;
    }
}
```

---

## 9. Navigation Menu Configuration

### Experience Builder Steps

1. Open the site in **Experience Builder**.
2. Click the **Navigation Menu** component in the header.
3. Add menu items:
   - **Product Category** type — links directly to category pages.
   - **URL** type — for custom pages.
   - **Page** type — for standard Experience pages.
4. Reorder items via drag-and-drop.
5. Publish the site.

### Menu Items via Metadata

Navigation menus are stored as `NavigationMenu` metadata. Deploy via `sfdx`:

```xml
<!-- force-app/main/default/navigationMenus/B2B_Main_Nav.navigationMenu-meta.xml -->
<NavigationMenu xmlns="http://soap.sforce.com/2006/04/metadata">
    <label>B2B Main Nav</label>
    <menuItems>
        <label>All Products</label>
        <position>0</position>
        <target>product-list</target>
        <type>InternalLink</type>
    </menuItems>
</NavigationMenu>
```

---

## 10. Store Theme and Branding

### Theme Layout

1. In **Experience Builder**, click the **paintbrush icon** → **Theme**.
2. Set brand colors, fonts, and logo.
3. Upload a header logo and favicon.

### Custom CSS

Apply custom CSS in Experience Builder under **Settings → Advanced → Edit Head Markup** (or via a custom theme layout component).

```css
:root {
    --lwc-brandPrimary: #0057B8;
    --lwc-brandSecondary: #1B3A5C;
    --lwc-fontFamily: 'Salesforce Sans', Arial, sans-serif;
}

.commerce-header {
    background-color: var(--lwc-brandPrimary);
}
```

CSS custom properties can override Lightning Design System tokens for store-wide theming.

---

## 11. Custom Domain and CDN

### Custom Domain Setup

1. **Setup → Company Settings → My Domain** — verify My Domain is configured.
2. **Setup → Digital Experiences → All Sites → Custom URLs**.
3. Enter the desired domain (e.g., `shop.acme.com`).
4. Add a CNAME record in your DNS provider pointing to the Salesforce domain.
5. Wait for DNS propagation and verify in Setup.

### CDN Configuration

- Salesforce CDN (powered by Akamai) is enabled by default for Experience sites.
- For custom CDN requirements, configure the CDN to point to your custom domain.
- Set appropriate cache headers for static assets (images, CSS, JS).

---

## 12. Commerce Diagnostic Events

Diagnostic events help troubleshoot storefront issues in real time.

### Enable Monitoring

1. **Setup → Commerce → Commerce Diagnostic Event Settings**.
2. Enable diagnostic events.
3. View events in **Commerce Diagnostic Event** object.

### Query Diagnostic Events

```sql
SELECT Id, EventType, EventDetail, CreatedDate, WebStoreId
FROM CommerceDiagnosticEvent
WHERE WebStoreId = :storeId
ORDER BY CreatedDate DESC
LIMIT 50
```

### Common Event Types

| EventType                    | Indicates                                      |
|------------------------------|-------------------------------------------------|
| `ENTITLEMENT_CHECK_FAILED`   | Product not entitled to buyer group              |
| `PRICE_NOT_FOUND`            | Missing PricebookEntry for product/store combo   |
| `INVENTORY_CHECK_FAILED`     | Inventory service returned unavailable           |
| `CART_VALIDATION_ERROR`      | Cart item failed validation rule                 |

---

## 13. Catalog Configuration Checklist

Ensure the full catalog chain is connected:

```
WebStore
  └── WebStoreCatalog → ProductCatalog
                           └── ProductCategory
                                  └── ProductCategoryProduct → Product2
                                                                  └── PricebookEntry (via Pricebook2)
                                                                        └── WebStorePricebook → WebStore
```

### Verification Queries

```sql
-- Catalog linked to store
SELECT Id, WebStoreId, ProductCatalogId FROM WebStoreCatalog WHERE WebStoreId = :storeId

-- Products in categories
SELECT Id, ProductId, ProductCategoryId FROM ProductCategoryProduct WHERE ProductCategoryId = :catId

-- Pricebook linked to store
SELECT Id, WebStoreId, Pricebook2Id FROM WebStorePricebook WHERE WebStoreId = :storeId

-- Price entries exist
SELECT Id, Product2Id, UnitPrice, Pricebook2Id FROM PricebookEntry WHERE Product2Id = :productId
```

---

## 14. Full Programmatic Setup Script

This service class automates the core setup steps for CI/CD pipelines and scratch org initialization.

```apex
public class B2BStoreSetupService {

    public static void setupStore(String storeName, Id accountId) {
        BuyerAccount ba = new BuyerAccount(
            BuyerId = accountId,
            Name = 'Buyer-' + accountId,
            IsActive = true
        );
        insert ba;

        BuyerGroup bg = new BuyerGroup(Name = storeName + ' Buyers');
        insert bg;

        BuyerGroupMember bgm = new BuyerGroupMember(
            BuyerGroupId = bg.Id,
            BuyerId = accountId
        );
        insert bgm;

        Id storeId = getWebStoreByName(storeName);
        if (storeId == null) {
            throw new AuraHandledException('WebStore "' + storeName + '" not found.');
        }

        WebStoreBuyerGroup wsbg = new WebStoreBuyerGroup(
            WebStoreId = storeId,
            BuyerGroupId = bg.Id
        );
        insert wsbg;

        CommerceEntitlementPolicy policy = new CommerceEntitlementPolicy(
            Name = storeName + ' Default Policy',
            IsActive = true,
            CanViewProduct = true,
            CanViewPrice = true
        );
        insert policy;

        CommerceEntitlementBuyerGroup cebg = new CommerceEntitlementBuyerGroup(
            PolicyId = policy.Id,
            BuyerGroupId = bg.Id
        );
        insert cebg;

        System.debug('Store setup complete for: ' + storeName);
    }

    private static Id getWebStoreByName(String name) {
        List<WebStore> stores = [
            SELECT Id FROM WebStore WHERE Name = :name WITH SECURITY_ENFORCED LIMIT 1
        ];
        return stores.isEmpty() ? null : stores[0].Id;
    }
}
```

---

## Troubleshooting Quick Reference

| Issue | Check |
|-------|-------|
| "No products found" | WebStoreBuyerGroup, entitlement policy, catalog chain |
| "$0.00 pricing" | WebStorePricebook, PricebookEntry records |
| 403 on storefront | Guest user profile permissions, site publish status |
| Checkout fails | Cart validation rules, payment gateway config |
| Search returns nothing | Rebuild search index: Setup → Commerce → Search |
