# B2B2C Commerce — Store Setup Guide

## Overview

B2B2C Commerce enables a single storefront that serves both B2B buyers (purchasing on behalf of a business account) and B2C consumers (individual shoppers). This guide covers setup, dual-persona architecture, and configuration differences from pure B2B stores.

---

## 1. Store Template Selection and Configuration

### Creating a B2B2C Store

1. Navigate to **Setup → Feature Settings → Commerce → Stores → New Store**.
2. Select the **B2B2C Commerce** template (or configure a B2B Commerce (LWR) store with B2C features enabled).
3. Enter store name and click **Create**.

### Template Differences from B2B

| Feature | B2B Template | B2B2C Template |
|---------|-------------|----------------|
| Guest checkout | Disabled by default | Configurable |
| Account switching | Not included | Built-in component |
| Consumer registration | Not available | Self-registration flow |
| Pricing model | Account-based only | Account-based + consumer |
| Cart behavior | Always requires account | Supports guest cart |

### Post-Creation Configuration

After store creation, configure these additional settings:

```sql
-- Verify store type supports B2B2C
SELECT Id, Name, Type, OptionsGuestBrowsingEnabled, OptionsGuestCartEnabled
FROM WebStore
WHERE Name = 'My B2B2C Store'
```

---

## 2. Dual Persona Architecture

### Persona Model

```
WebStore (B2B2C)
├── B2B Persona
│   ├── Community User → Contact → Account (Buyer Account)
│   ├── BuyerGroup membership determines access
│   ├── Account-specific pricing via Pricebook2
│   └── Order placed on behalf of Account
│
└── B2C Persona
    ├── Community User → Contact → Person Account (or individual Account)
    ├── Consumer entitlement policy
    ├── Standard/consumer pricing via Pricebook2
    └── Order placed for individual
```

### User Flow Decision

```
User visits storefront
├── Not logged in
│   ├── Guest browsing enabled? → Browse as guest
│   └── Guest checkout enabled? → Can purchase without login
├── Logged in as B2B buyer
│   ├── Effective account set → B2B experience
│   ├── See account-specific pricing
│   └── Place orders on behalf of company
└── Logged in as B2C consumer
    ├── Person account or individual account
    ├── See consumer pricing
    └── Place personal orders
```

### Account Hierarchy Setup

```apex
public class B2B2CAccountSetup {

    public static void setupB2BAccount(Id accountId) {
        BuyerAccount ba = new BuyerAccount(
            BuyerId = accountId,
            Name = 'B2B-' + accountId,
            IsActive = true
        );
        insert ba;
    }

    public static Id setupB2CPersonAccount(String firstName, String lastName, String email) {
        RecordType personAcctRT = [
            SELECT Id FROM RecordType
            WHERE SObjectType = 'Account'
            AND IsPersonType = true
            AND IsActive = true
            LIMIT 1
        ];

        Account personAcct = new Account(
            RecordTypeId = personAcctRT.Id,
            FirstName = firstName,
            LastName = lastName,
            PersonEmail = email
        );
        insert personAcct;

        BuyerAccount ba = new BuyerAccount(
            BuyerId = personAcct.Id,
            Name = 'B2C-' + personAcct.Id,
            IsActive = true
        );
        insert ba;

        return personAcct.Id;
    }
}
```

---

## 3. Account Switching Component

The account switching component lets B2B users toggle between their business accounts (if they belong to multiple) or switch persona context.

### Adding the Component

1. Open the store in **Experience Builder**.
2. Navigate to the **Header** region.
3. Drag the **Account Switcher** component into the header.
4. Configure properties:
   - **Show Account Name**: `true`
   - **Allow Persona Switch**: `true` (B2B2C only)
   - **Position**: Right-aligned, next to user avatar.

### Custom Account Switcher LWC

If the standard component doesn't meet requirements, build a custom one:

```javascript
// accountSwitcher.js
import { LightningElement, wire } from 'lwc';
import { CurrentPageReference } from 'lightning/navigation';
import getAvailableAccounts from '@salesforce/apex/AccountSwitcherController.getAvailableAccounts';
import setEffectiveAccount from '@salesforce/apex/AccountSwitcherController.setEffectiveAccount';

export default class AccountSwitcher extends LightningElement {
    accounts = [];
    selectedAccountId;

    @wire(getAvailableAccounts)
    wiredAccounts({ data, error }) {
        if (data) {
            this.accounts = data.map(acc => ({
                label: acc.Name,
                value: acc.Id
            }));
        }
    }

    handleAccountChange(event) {
        this.selectedAccountId = event.detail.value;
        setEffectiveAccount({ accountId: this.selectedAccountId })
            .then(() => {
                window.location.reload();
            });
    }
}
```

```apex
public with sharing class AccountSwitcherController {
    @AuraEnabled(cacheable=true)
    public static List<Account> getAvailableAccounts() {
        Id userId = UserInfo.getUserId();
        Id contactId = [SELECT ContactId FROM User WHERE Id = :userId WITH SECURITY_ENFORCED].ContactId;

        List<AccountContactRelation> relations = [
            SELECT AccountId, Account.Name
            FROM AccountContactRelation
            WHERE ContactId = :contactId AND IsActive = true
            WITH SECURITY_ENFORCED
        ];

        List<Account> accounts = new List<Account>();
        for (AccountContactRelation acr : relations) {
            accounts.add(new Account(Id = acr.AccountId, Name = acr.Account.Name));
        }
        return accounts;
    }

    @AuraEnabled
    public static void setEffectiveAccount(Id accountId) {
        ConnectApi.ManagedContentContext.setEffectiveAccountId(accountId);
    }
}
```

---

## 4. Catalog Configuration — Shared vs. Separate

### Decision Matrix

| Scenario | Recommendation | Implementation |
|----------|---------------|----------------|
| Same products, different pricing | Shared catalog, separate pricebooks | Single ProductCatalog, multiple Pricebook2 |
| Different product sets per persona | Separate entitlement policies | Single catalog, persona-specific entitlements |
| Completely different catalogs | Separate ProductCatalog records | Two WebStoreCatalog junctions |
| Mostly shared with B2B-only add-ons | Shared catalog, B2B entitlement adds extras | One broad policy + one B2B-specific policy |

### Shared Catalog with Persona Pricing

```apex
public class B2B2CCatalogService {

    public static void configureDualPricing(Id webStoreId) {
        Pricebook2 b2bPricebook = new Pricebook2(
            Name = 'B2B Enterprise Pricing',
            IsActive = true
        );

        Pricebook2 b2cPricebook = new Pricebook2(
            Name = 'B2C Consumer Pricing',
            IsActive = true
        );

        insert new List<Pricebook2>{ b2bPricebook, b2cPricebook };

        // Link both pricebooks to the store
        insert new List<WebStorePricebook>{
            new WebStorePricebook(WebStoreId = webStoreId, Pricebook2Id = b2bPricebook.Id),
            new WebStorePricebook(WebStoreId = webStoreId, Pricebook2Id = b2cPricebook.Id)
        };
    }
}
```

The platform resolves pricing based on the buyer group's associated pricebook. Assign different pricebooks to B2B and B2C buyer groups.

---

## 5. Guest Checkout Configuration

### Enable Guest Checkout

1. **Setup → Feature Settings → Commerce → Stores** → select the store.
2. Under **Guest Access Settings**:
   - Enable **Guest Browsing** — allows product viewing without login.
   - Enable **Guest Cart** — allows adding items without login.
   - Enable **Guest Checkout** — allows completing purchase without login.

### Guest Checkout Flow Considerations

- Guest orders require an email address for order confirmation.
- The platform creates a lightweight Contact/Account for guest orders.
- No order history is associated with guest accounts unless the user later registers.
- Payment tokenization is essential since guest users have no stored payment methods.

### Guest User Profile Permissions

Extend the guest user profile with these additional permissions for B2B2C:

| Object | Access Level |
|--------|-------------|
| `Product2` | Read |
| `ProductCategory` | Read |
| `PricebookEntry` | Read |
| `WebCart` | Create, Read, Edit |
| `CartItem` | Create, Read, Edit, Delete |
| `CartDeliveryGroup` | Create, Read, Edit |
| `Order` | Create, Read |
| `OrderItem` | Create, Read |

---

## 6. Community User License Management

### License Types

| License Type | Use Case | B2B2C Role |
|---|---|---|
| Customer Community Plus | B2B buyers needing account hierarchy | B2B persona |
| Customer Community | B2C individual consumers | B2C persona |
| Guest User | Unauthenticated browsing/checkout | Guest persona |

### License Allocation Check

```sql
SELECT MasterLabel, TotalLicenses, UsedLicenses,
       (TotalLicenses - UsedLicenses) AS AvailableLicenses
FROM UserLicense
WHERE MasterLabel IN ('Customer Community', 'Customer Community Plus')
```

### User Provisioning

```apex
public class B2B2CUserProvisioner {

    public static Id provisionB2BBuyer(Id contactId, String email) {
        Profile p = [
            SELECT Id FROM Profile
            WHERE Name = 'B2B Buyer Profile'
            LIMIT 1
        ];

        User u = new User(
            ContactId = contactId,
            Email = email,
            Username = email + '.b2b',
            Alias = email.substring(0, 8),
            ProfileId = p.Id,
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/New_York',
            FirstName = 'Buyer',
            LastName = 'User'
        );
        insert u;
        return u.Id;
    }

    public static Id provisionB2CConsumer(Id contactId, String email) {
        Profile p = [
            SELECT Id FROM Profile
            WHERE Name = 'B2C Consumer Profile'
            LIMIT 1
        ];

        User u = new User(
            ContactId = contactId,
            Email = email,
            Username = email + '.b2c',
            Alias = email.substring(0, 8),
            ProfileId = p.Id,
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/New_York',
            FirstName = 'Consumer',
            LastName = 'User'
        );
        insert u;
        return u.Id;
    }
}
```

---

## 7. Persona-Specific Page Layouts

### Experience Builder Configuration

Configure different page variations per audience in Experience Builder:

1. Open **Experience Builder** for the B2B2C store.
2. Navigate to the target page (e.g., Product Detail).
3. Click **Page Variations** → **New Variation**.
4. Set **Audience** criteria:
   - For B2B: User Profile = `B2B Buyer Profile`
   - For B2C: User Profile = `B2C Consumer Profile`
   - For Guest: User Type = `Guest`
5. Customize the layout for each variation.

### Component Visibility Rules

Use component visibility rules to show/hide components per persona:

```
Product Detail Page:
├── [All personas]    Product Image Gallery
├── [All personas]    Product Description
├── [B2B only]        Volume Pricing Table
├── [B2B only]        Account-Specific Price Display
├── [B2B only]        Quick Order / Reorder Button
├── [B2C only]        Consumer Price Display
├── [B2C only]        Reviews & Ratings
├── [B2C + Guest]     "Sign up for B2B pricing" CTA
└── [Guest only]      Login / Register Prompt
```

### Custom Persona Detection LWC

```javascript
// personaDetector.js
import { LightningElement, wire } from 'lwc';
import getPersonaType from '@salesforce/apex/PersonaService.getPersonaType';

export default class PersonaDetector extends LightningElement {
    personaType;

    @wire(getPersonaType)
    wiredPersona({ data }) {
        if (data) {
            this.personaType = data;
        }
    }

    get isB2B() {
        return this.personaType === 'B2B';
    }

    get isB2C() {
        return this.personaType === 'B2C';
    }

    get isGuest() {
        return this.personaType === 'GUEST';
    }
}
```

```apex
public with sharing class PersonaService {
    @AuraEnabled(cacheable=true)
    public static String getPersonaType() {
        if (Auth.CommunitiesUtil.isGuestUser()) {
            return 'GUEST';
        }

        User currentUser = [
            SELECT Profile.Name, Contact.Account.RecordType.DeveloperName
            FROM User
            WHERE Id = :UserInfo.getUserId()
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];

        if (currentUser.Contact?.Account?.RecordType?.DeveloperName == 'PersonAccount') {
            return 'B2C';
        }
        return 'B2B';
    }
}
```

---

## 8. B2B2C Checkout Flow Differences

### Checkout Flow Variations

| Step | B2B Flow | B2C Flow | Guest Flow |
|------|----------|----------|------------|
| Cart Review | Account-level cart | Individual cart | Session-based cart |
| Shipping Address | Account addresses | User-entered | User-entered |
| Billing Address | Account billing | Same as shipping option | User-entered |
| Payment | PO / Net Terms / Credit Card | Credit Card / PayPal | Credit Card / PayPal |
| Order Confirmation | Account order history | Personal order history | Email only |
| Approval Flow | Optional (large orders) | None | None |

### Custom Checkout Orchestrator

```apex
public class B2B2CCheckoutOrchestrator {

    public static void processCheckout(Id cartId) {
        WebCart cart = [
            SELECT Id, AccountId, Account.RecordType.DeveloperName, OwnerId
            FROM WebCart
            WHERE Id = :cartId
            WITH SECURITY_ENFORCED
        ];

        if (isB2BAccount(cart)) {
            processB2BCheckout(cart);
        } else {
            processB2CCheckout(cart);
        }
    }

    private static Boolean isB2BAccount(WebCart cart) {
        return cart.Account?.RecordType?.DeveloperName != 'PersonAccount';
    }

    private static void processB2BCheckout(WebCart cart) {
        // B2B: validate PO number, check credit limit, apply approval rules
    }

    private static void processB2CCheckout(WebCart cart) {
        // B2C: process payment immediately, skip approval
    }
}
```

---

## 9. Entitlement Handling for Dual Personas

### Separate Entitlement Policies

Create distinct policies for each persona to prevent cross-contamination:

```apex
public class B2B2CEntitlementService {

    public static void setupDualEntitlements(
        Id webStoreId, Id b2bBuyerGroupId, Id b2cBuyerGroupId,
        List<Id> b2bProductIds, List<Id> b2cProductIds, List<Id> sharedProductIds
    ) {
        CommerceEntitlementPolicy b2bPolicy = new CommerceEntitlementPolicy(
            Name = 'B2B Product Access',
            IsActive = true,
            CanViewProduct = true,
            CanViewPrice = true
        );

        CommerceEntitlementPolicy b2cPolicy = new CommerceEntitlementPolicy(
            Name = 'B2C Product Access',
            IsActive = true,
            CanViewProduct = true,
            CanViewPrice = true
        );

        insert new List<CommerceEntitlementPolicy>{ b2bPolicy, b2cPolicy };

        List<CommerceEntitlementProduct> entProducts = new List<CommerceEntitlementProduct>();

        for (Id pid : b2bProductIds) {
            entProducts.add(new CommerceEntitlementProduct(PolicyId = b2bPolicy.Id, ProductId = pid));
        }
        for (Id pid : b2cProductIds) {
            entProducts.add(new CommerceEntitlementProduct(PolicyId = b2cPolicy.Id, ProductId = pid));
        }
        for (Id pid : sharedProductIds) {
            entProducts.add(new CommerceEntitlementProduct(PolicyId = b2bPolicy.Id, ProductId = pid));
            entProducts.add(new CommerceEntitlementProduct(PolicyId = b2cPolicy.Id, ProductId = pid));
        }
        insert entProducts;

        insert new List<CommerceEntitlementBuyerGroup>{
            new CommerceEntitlementBuyerGroup(PolicyId = b2bPolicy.Id, BuyerGroupId = b2bBuyerGroupId),
            new CommerceEntitlementBuyerGroup(PolicyId = b2cPolicy.Id, BuyerGroupId = b2cBuyerGroupId)
        };
    }
}
```

### Entitlement Verification

```sql
-- Check which policies apply to a buyer group
SELECT p.Name, p.CanViewProduct, p.CanViewPrice, bg.BuyerGroupId
FROM CommerceEntitlementBuyerGroup bg
JOIN CommerceEntitlementPolicy p ON bg.PolicyId = p.Id
WHERE bg.BuyerGroupId IN (:b2bGroupId, :b2cGroupId)
```

---

## 10. Common B2B2C Integration Patterns

### Order Routing by Persona

Route B2B orders to ERP and B2C orders to a fulfillment system:

```apex
public class B2B2COrderRouter {

    public static void routeOrder(Order ord) {
        Account acct = [
            SELECT RecordType.DeveloperName
            FROM Account
            WHERE Id = :ord.AccountId
            WITH SECURITY_ENFORCED
        ];

        if (acct.RecordType.DeveloperName == 'PersonAccount') {
            routeToB2CFulfillment(ord);
        } else {
            routeToERPSystem(ord);
        }
    }

    private static void routeToERPSystem(Order ord) {
        // Callout to ERP via Named Credential
    }

    private static void routeToB2CFulfillment(Order ord) {
        // Callout to fulfillment service via Named Credential
    }
}
```

### Unified Search with Persona Filtering

The search index is shared, but entitlements automatically filter results per buyer group. No custom search logic is needed — the entitlement engine handles persona-based filtering at query time.

### Analytics Segmentation

Segment analytics by persona for reporting:

```sql
SELECT
    CALENDAR_YEAR(ActivatedDate) yr,
    CALENDAR_MONTH(ActivatedDate) mo,
    Account.RecordType.DeveloperName persona,
    COUNT(Id) orderCount,
    SUM(TotalAmount) revenue
FROM Order
WHERE Status = 'Activated'
GROUP BY CALENDAR_YEAR(ActivatedDate), CALENDAR_MONTH(ActivatedDate),
         Account.RecordType.DeveloperName
ORDER BY yr DESC, mo DESC
```

---

## Troubleshooting Quick Reference

| Issue | Check |
|-------|-------|
| B2C user sees B2B pricing | Separate entitlement policies per buyer group; verify pricebook assignment |
| Account switcher not showing | Component added to header; user has AccountContactRelation records |
| Guest checkout fails | Guest cart and checkout enabled in store settings; guest profile has Create on Order |
| License limit reached | Check UserLicense counts; purchase additional Community licenses if needed |
| Persona detection wrong | Verify Account RecordType setup (PersonAccount for B2C) |
| Orders routing incorrectly | Check RecordType on Account associated with Order |
