# Buyer Accounts Reference

## Account Hierarchy for B2B

B2B Commerce supports parent-child account hierarchies using the standard
`Account.ParentId` field. This enables enterprise structures where a corporate
headquarters manages purchasing for regional subsidiaries.

```
Global Corp (Parent Account)
 ├── BuyerAccount (activated)
 ├── BuyerGroupMember → "Enterprise Tier" BuyerGroup
 │
 ├── Global Corp - West Region (Child Account)
 │    ├── BuyerAccount (activated)
 │    ├── BuyerGroupMember → "Enterprise Tier" BuyerGroup
 │    └── Contacts → Users (regional buyers)
 │
 └── Global Corp - East Region (Child Account)
      ├── BuyerAccount (activated)
      ├── BuyerGroupMember → "Enterprise Tier" BuyerGroup
      └── Contacts → Users (regional buyers)
```

### Hierarchy Setup

```apex
Account parentAccount = new Account(
    Name = 'Global Corp',
    Type = 'Customer',
    Industry = 'Manufacturing'
);
insert parentAccount;

Account childWest = new Account(
    Name     = 'Global Corp - West Region',
    ParentId = parentAccount.Id,
    Type     = 'Customer'
);

Account childEast = new Account(
    Name     = 'Global Corp - East Region',
    ParentId = parentAccount.Id,
    Type     = 'Customer'
);
insert new List<Account>{ childWest, childEast };
```

### Hierarchy Sharing Implications

When `Grant Access Using Hierarchies` is enabled for an object, users associated
with a parent account automatically inherit visibility to child account records.
This setting is separate from OWD and is configurable per object in Setup →
Sharing Settings.

| Scenario | Behavior |
|---|---|
| Parent user views child orders | Visible if hierarchy sharing is enabled for Order |
| Child user views parent orders | Not visible (hierarchy sharing is top-down only) |
| Sibling accounts | Not visible to each other unless explicit sharing rules exist |

---

## BuyerAccount Creation and Activation

The `BuyerAccount` object activates a standard Account for B2B Commerce. Without
an active BuyerAccount, users on that Account cannot browse the catalog or
purchase products.

### Create a BuyerAccount

```apex
BuyerAccount ba = new BuyerAccount(
    BuyerId        = accountId,
    Name           = 'Acme Corp Buyer',
    IsActive       = true,
    BuyerStatus    = 'Active'
);
SObjectAccessDecision decision = Security.stripInaccessible(
    AccessType.CREATABLE, new List<BuyerAccount>{ ba }
);
insert decision.getRecords();
```

### BuyerAccount Fields

| Field | Type | Description |
|---|---|---|
| `BuyerId` | Reference (Account) | The Account being activated |
| `Name` | Text | Display name for the buyer account |
| `IsActive` | Boolean | Must be `true` for commerce access |
| `BuyerStatus` | Picklist | `Active`, `Inactive` |

### Query Active Buyer Accounts

```sql
SELECT Id, BuyerId, Name, IsActive, BuyerStatus
FROM BuyerAccount
WHERE IsActive = true
WITH SECURITY_ENFORCED
```

### Deactivate a Buyer Account

```apex
BuyerAccount ba = [
    SELECT Id, IsActive FROM BuyerAccount
    WHERE BuyerId = :accountId
    WITH SECURITY_ENFORCED LIMIT 1
];
ba.IsActive = false;
ba.BuyerStatus = 'Inactive';
SObjectAccessDecision decision = Security.stripInaccessible(
    AccessType.UPDATABLE, new List<BuyerAccount>{ ba }
);
update decision.getRecords();
```

---

## BuyerGroup and BuyerGroupMember Setup

Buyer groups control which pricing, entitlements, and store access an account
receives.

### Create a Buyer Group

```apex
BuyerGroup bg = new BuyerGroup(
    Name        = 'Enterprise Tier',
    Description = 'Large enterprise customers with negotiated pricing'
);
insert bg;
```

### Add an Account to a Buyer Group

```apex
BuyerGroupMember bgm = new BuyerGroupMember(
    BuyerGroupId = bg.Id,
    BuyerId      = accountId
);
insert bgm;
```

### Buyer Group to Store Mapping

Every buyer group that should have storefront access needs a `WebStoreBuyerGroup`
junction:

```apex
WebStoreBuyerGroup wsbg = new WebStoreBuyerGroup(
    WebStoreId   = webStoreId,
    BuyerGroupId = bg.Id
);
insert wsbg;
```

---

## Buyer Group to Entitlement Mapping

The `CommerceEntitlementBuyerGroup` junction grants a buyer group visibility to
products via an entitlement policy.

```apex
CommerceEntitlementBuyerGroup cebg = new CommerceEntitlementBuyerGroup(
    BuyerGroupId              = bg.Id,
    CommerceEntitlementPolicyId = policyId
);
insert cebg;
```

### Verify Entitlement Wiring

```sql
SELECT Id, BuyerGroupId, BuyerGroup.Name,
       CommerceEntitlementPolicyId, CommerceEntitlementPolicy.Name
FROM CommerceEntitlementBuyerGroup
WHERE BuyerGroupId = :buyerGroupId
WITH SECURITY_ENFORCED
```

---

## Buyer Group to Price Book Mapping

The `BuyerGroupPricebook` junction connects a buyer group to a price book.

```apex
BuyerGroupPricebook bgpb = new BuyerGroupPricebook(
    BuyerGroupId = bg.Id,
    Pricebook2Id = pricebookId,
    IsActive     = true,
    Priority     = 1
);
insert bgpb;
```

Lower `Priority` values take precedence when a buyer belongs to multiple groups
with overlapping price books.

---

## Contact-to-User Provisioning

Each B2B Commerce buyer user is an Experience Cloud user created from a Contact
record on the buyer Account.

### Provisioning Flow

```
Contact (on buyer Account)
  → Create User record
     → Profile: Customer Community Plus User
     → ContactId: the Contact's Id
  → Assign Permission Sets
     → B2B Commerce User (required)
     → Custom buyer-role PS (optional)
  → User can log in to the Experience site
```

### Create a Buyer User from a Contact

```apex
public class BuyerUserService {

    private static final String B2B_PROFILE_NAME = 'Customer Community Plus User';

    public static User createBuyerUser(Contact buyerContact) {
        Profile communityProfile = [
            SELECT Id FROM Profile
            WHERE Name = :B2B_PROFILE_NAME
            WITH SECURITY_ENFORCED LIMIT 1
        ];

        String alias = buyerContact.LastName.length() > 8
            ? buyerContact.LastName.substring(0, 8)
            : buyerContact.LastName;

        User newUser = new User(
            ContactId      = buyerContact.Id,
            ProfileId      = communityProfile.Id,
            FirstName      = buyerContact.FirstName,
            LastName       = buyerContact.LastName,
            Email          = buyerContact.Email,
            Username       = buyerContact.Email + '.b2b',
            Alias          = alias,
            EmailEncodingKey    = 'UTF-8',
            LanguageLocaleKey   = 'en_US',
            LocaleSidKey        = 'en_US',
            TimeZoneSidKey      = 'America/Los_Angeles',
            IsActive            = true
        );

        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.CREATABLE, new List<User>{ newUser }
        );
        insert decision.getRecords();

        User insertedUser = (User) decision.getRecords()[0];
        assignB2BPermissionSet(insertedUser.Id);

        return insertedUser;
    }

    private static void assignB2BPermissionSet(Id userId) {
        PermissionSet ps = [
            SELECT Id FROM PermissionSet
            WHERE Name = 'B2BCommerceUser'
            WITH SECURITY_ENFORCED LIMIT 1
        ];

        PermissionSetAssignment psa = new PermissionSetAssignment(
            AssigneeId      = userId,
            PermissionSetId = ps.Id
        );
        insert psa;
    }
}
```

### Bulk User Provisioning

```apex
public class BulkBuyerProvisioningService {

    public static List<User> provisionUsersForAccount(Id accountId) {
        List<Contact> contacts = [
            SELECT Id, FirstName, LastName, Email
            FROM Contact
            WHERE AccountId = :accountId
              AND Email != null
            WITH SECURITY_ENFORCED
        ];

        Set<String> existingUserEmails = new Set<String>();
        for (User u : [
            SELECT Email FROM User
            WHERE Contact.AccountId = :accountId AND IsActive = true
            WITH SECURITY_ENFORCED
        ]) {
            existingUserEmails.add(u.Email);
        }

        List<User> newUsers = new List<User>();
        for (Contact c : contacts) {
            if (!existingUserEmails.contains(c.Email)) {
                newUsers.add(BuyerUserService.createBuyerUser(c));
            }
        }
        return newUsers;
    }
}
```

---

## Account Team Member Setup

Account teams let internal sales reps or account managers support buyer accounts.
Team members can receive notifications and have configurable access levels.

```apex
AccountTeamMember atm = new AccountTeamMember(
    AccountId             = accountId,
    UserId                = internalUserId,
    TeamMemberRole        = 'Account Manager',
    AccountAccessLevel    = 'Edit',
    OpportunityAccessLevel = 'Read',
    CaseAccessLevel       = 'Edit'
);
insert atm;
```

### Query Account Team

```sql
SELECT UserId, User.Name, TeamMemberRole,
       AccountAccessLevel, CaseAccessLevel
FROM AccountTeamMember
WHERE AccountId = :accountId
WITH SECURITY_ENFORCED
```

---

## Account Brand / Logo Customization

For white-labeled storefronts or partner portals, you can store brand assets per
account using custom fields or CMS content.

### Pattern: Custom Fields on Account

Add custom fields to the Account object:

| Field | Type | Description |
|---|---|---|
| `CompanyLogoUrl__c` | URL | Link to logo image in Salesforce Files or CDN |
| `BrandColor__c` | Text(7) | Hex color code for accent styling |
| `CompanyTagline__c` | Text(255) | Tagline displayed in the storefront header |

### Display in LWC

```javascript
import { LightningElement, wire } from 'lwc';
import { getRecord, getFieldValue } from 'lightning/uiRecordApi';
import LOGO_FIELD from '@salesforce/schema/Account.CompanyLogoUrl__c';
import COLOR_FIELD from '@salesforce/schema/Account.BrandColor__c';
import getEffectiveAccountId from '@salesforce/apex/B2BAccountService.getEffectiveAccountId';

export default class AccountBrandBanner extends LightningElement {
    accountId;
    logoUrl;
    brandColor;

    connectedCallback() {
        getEffectiveAccountId()
            .then(id => { this.accountId = id; })
            .catch(error => { console.error(error); });
    }

    @wire(getRecord, { recordId: '$accountId', fields: [LOGO_FIELD, COLOR_FIELD] })
    wiredAccount({ data }) {
        if (data) {
            this.logoUrl = getFieldValue(data, LOGO_FIELD);
            this.brandColor = getFieldValue(data, COLOR_FIELD);
        }
    }

    get bannerStyle() {
        return this.brandColor
            ? `border-bottom: 3px solid ${this.brandColor}`
            : '';
    }
}
```

---

## Default Effective Account for Portal Users

When a portal user logs in, Salesforce determines the **effective account** —
the account context used for cart, pricing, and entitlements.

### Retrieve the Effective Account

```apex
public class B2BAccountService {

    @AuraEnabled(cacheable=true)
    public static Id getEffectiveAccountId() {
        User currentUser = [
            SELECT ContactId, Contact.AccountId
            FROM User
            WHERE Id = :UserInfo.getUserId()
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];
        return currentUser.Contact.AccountId;
    }
}
```

For multi-account scenarios, use `AccountContactRelation` to list available
accounts and let the user switch context.

---

## Multi-Account Buyer Scenarios

A single Contact (and User) can be associated with multiple Accounts via
`AccountContactRelation`. This enables scenarios like:

- A regional sales manager purchasing for multiple subsidiaries
- A procurement officer managing orders across divisions
- A distributor buying on behalf of multiple customers

### Set Up Multi-Account Access

```apex
AccountContactRelation acr = new AccountContactRelation(
    AccountId = secondaryAccountId,
    ContactId = contactId,
    Roles     = 'Buyer',
    IsActive  = true
);
insert acr;
```

### Query All Accounts for a User

```sql
SELECT AccountId, Account.Name, Roles, IsActive
FROM AccountContactRelation
WHERE ContactId = :contactId
  AND IsActive = true
WITH SECURITY_ENFORCED
```

### Account Switching in Storefront

The B2B Commerce storefront supports effective account switching when a user has
multiple account relationships. Configure this in Experience Builder by adding
the **Account Switcher** component to the site header.

Each account must independently have:
- An active `BuyerAccount`
- `BuyerGroupMember` linking to a `BuyerGroup`
- Corresponding `WebStoreBuyerGroup`, `BuyerGroupPricebook`, and
  `CommerceEntitlementBuyerGroup` junctions

When the user switches accounts, the cart, pricing, and entitlements update to
reflect the new effective account context.

---

## Programmatic Buyer Setup — Full Workflow

This service class creates a complete buyer setup from scratch:

```apex
public class BuyerSetupService {

    public static void setupNewBuyer(
        String accountName,
        String contactEmail,
        String contactFirstName,
        String contactLastName,
        Id buyerGroupId,
        Id webStoreId
    ) {
        Account acct = new Account(Name = accountName, Type = 'Customer');
        insert acct;

        BuyerAccount ba = new BuyerAccount(
            BuyerId     = acct.Id,
            Name        = accountName + ' Buyer',
            IsActive    = true,
            BuyerStatus = 'Active'
        );
        SObjectAccessDecision baDec = Security.stripInaccessible(
            AccessType.CREATABLE, new List<BuyerAccount>{ ba }
        );
        insert baDec.getRecords();

        BuyerGroupMember bgm = new BuyerGroupMember(
            BuyerGroupId = buyerGroupId,
            BuyerId      = acct.Id
        );
        insert bgm;

        Contact c = new Contact(
            AccountId = acct.Id,
            FirstName = contactFirstName,
            LastName  = contactLastName,
            Email     = contactEmail
        );
        insert c;

        User buyerUser = BuyerUserService.createBuyerUser(c);
    }

    public static void verifyBuyerAccess(Id accountId) {
        List<String> issues = new List<String>();

        Integer baCount = [
            SELECT COUNT() FROM BuyerAccount
            WHERE BuyerId = :accountId AND IsActive = true
            WITH SECURITY_ENFORCED
        ];
        if (baCount == 0) {
            issues.add('No active BuyerAccount found');
        }

        Integer bgmCount = [
            SELECT COUNT() FROM BuyerGroupMember
            WHERE BuyerId = :accountId
            WITH SECURITY_ENFORCED
        ];
        if (bgmCount == 0) {
            issues.add('Account is not a member of any BuyerGroup');
        }

        if (!issues.isEmpty()) {
            System.debug(LoggingLevel.WARN,
                'Buyer access issues for Account ' + accountId + ': '
                + String.join(issues, '; ')
            );
        }
    }
}
```

---

## SOQL Quick Reference

### All buyer groups and their members

```sql
SELECT Id, Name,
       (SELECT BuyerId, Buyer.Name FROM BuyerGroupMembers)
FROM BuyerGroup
WITH SECURITY_ENFORCED
```

### Full buyer wiring for an account

```sql
SELECT Id, Name,
       (SELECT Id, IsActive FROM BuyerAccounts),
       (SELECT BuyerGroupId, BuyerGroup.Name FROM BuyerGroupMembers)
FROM Account
WHERE Id = :accountId
WITH SECURITY_ENFORCED
```

### Accounts without buyer activation

```sql
SELECT Id, Name
FROM Account
WHERE Id NOT IN (
    SELECT BuyerId FROM BuyerAccount WHERE IsActive = true
)
AND Type = 'Customer'
WITH SECURITY_ENFORCED
```

### Users missing B2B Commerce permission set

```sql
SELECT Id, Name, Username, Contact.Account.Name
FROM User
WHERE Contact.AccountId IN (
    SELECT BuyerId FROM BuyerAccount WHERE IsActive = true
)
AND Id NOT IN (
    SELECT AssigneeId FROM PermissionSetAssignment
    WHERE PermissionSet.Name = 'B2BCommerceUser'
)
AND IsActive = true
WITH SECURITY_ENFORCED
```
