# Permissions & Sharing Reference

## B2B Commerce Managed Permission Sets

Salesforce provides three managed permission sets for B2B Commerce. These are
installed with the Commerce feature and cannot be modified directly.

| Permission Set | API Name | Purpose | Assign To |
|---|---|---|---|
| B2B Commerce User | `B2BCommerceUser` | Base buyer access to commerce objects (WebCart, CartItem, Order, Product2) | All buyer portal users |
| B2B Commerce Integrator | `B2BCommerceIntegrator` | API-level access for integration users | Integration service accounts |
| B2B Commerce Admin | `B2BCommerceAdmin` | Full configuration access to stores, catalogs, entitlements | Internal admin users |

### Verify Assignment

```sql
SELECT AssigneeId, Assignee.Name, PermissionSet.Name
FROM PermissionSetAssignment
WHERE PermissionSet.Name IN ('B2BCommerceUser', 'B2BCommerceIntegrator', 'B2BCommerceAdmin')
WITH SECURITY_ENFORCED
```

### Assign via Apex

```apex
public class PermissionSetService {

    public static void assignPermissionSet(Id userId, String permSetName) {
        PermissionSet ps = [
            SELECT Id FROM PermissionSet
            WHERE Name = :permSetName
            WITH SECURITY_ENFORCED LIMIT 1
        ];

        List<PermissionSetAssignment> existing = [
            SELECT Id FROM PermissionSetAssignment
            WHERE AssigneeId = :userId AND PermissionSetId = :ps.Id
            WITH SECURITY_ENFORCED
        ];

        if (existing.isEmpty()) {
            PermissionSetAssignment psa = new PermissionSetAssignment(
                AssigneeId      = userId,
                PermissionSetId = ps.Id
            );
            insert psa;
        }
    }
}
```

---

## Custom Permission Sets for Buyer Roles

Create custom permission sets layered on top of the managed `B2BCommerceUser` to
implement role-based access for different buyer personas.

### Recommended Buyer Permission Set Architecture

| Custom PS | Includes | Use Case |
|---|---|---|
| `B2B_Buyer_Standard` | Cart CRUD, order create, product read | Regular purchaser |
| `B2B_Buyer_Manager` | Standard + order approval, user management | Procurement manager |
| `B2B_Buyer_ReadOnly` | Product read, order read (no cart/create) | Catalog browser |
| `B2B_Buyer_Finance` | Order read, invoice read | Finance/AP reviewer |

### Create a Custom Permission Set

```apex
PermissionSet ps = new PermissionSet(
    Label       = 'B2B Buyer Standard',
    Name        = 'B2B_Buyer_Standard',
    Description = 'Standard buyer: browse catalog, manage cart, place orders'
);
insert ps;
```

After creating the permission set, configure object and field permissions in
Setup → Permission Sets → Object Settings.

### Key Object Permissions by Role

| Object | Standard Buyer | Manager | Read-Only | Finance |
|---|---|---|---|---|
| Product2 | Read | Read | Read | — |
| WebCart | CRUD | CRUD | — | — |
| CartItem | CRUD | CRUD | — | — |
| Order | Create, Read | CRUD | Read | Read |
| OrderItem | Create, Read | CRUD | Read | Read |
| BuyerGroup | — | Read | — | — |
| Account | Read | Read, Edit | Read | Read |

---

## Profile vs Permission Set Strategy

### Recommended Approach

Use **one profile** combined with **permission sets** (or permission set groups)
for role differentiation:

```
Profile: Customer Community Plus User
 └── Provides: login access, basic object visibility, page layout assignment

Permission Sets (layered):
 ├── B2BCommerceUser (managed, always assigned)
 ├── B2B_Buyer_Standard / B2B_Buyer_Manager / B2B_Buyer_ReadOnly (one per user)
 └── Feature-flag PS (optional, for beta features)
```

### Why Permission Sets Over Profiles

| Factor | Profile | Permission Set |
|---|---|---|
| Limit per user | 1 | Multiple |
| Granularity | Coarse | Fine-grained |
| Manageability | Changes affect all users on profile | Assign/revoke per user |
| Packaging | Hard to package custom profiles | Easy to package |
| Salesforce best practice | Minimize customization | Primary access mechanism |

---

## Permission Set Groups

Bundle related permission sets into groups for role-based assignment.

### Create a Permission Set Group

```apex
PermissionSetGroup psg = new PermissionSetGroup(
    MasterLabel  = 'B2B Buyer Manager Role',
    DeveloperName = 'B2B_Buyer_Manager_Role',
    Description  = 'Complete permission bundle for buyer managers'
);
insert psg;
```

### Add Permission Sets to the Group

```apex
List<PermissionSetGroupComponent> components = new List<PermissionSetGroupComponent>();

for (String psName : new List<String>{
    'B2BCommerceUser', 'B2B_Buyer_Standard', 'B2B_Buyer_Manager'
}) {
    PermissionSet ps = [
        SELECT Id FROM PermissionSet
        WHERE Name = :psName
        WITH SECURITY_ENFORCED LIMIT 1
    ];
    components.add(new PermissionSetGroupComponent(
        PermissionSetGroupId = psg.Id,
        PermissionSetId      = ps.Id
    ));
}
insert components;
```

### Muting Permission Sets

Use muting permission sets within a group to remove specific permissions that
would otherwise be inherited:

1. Create a muting permission set in Setup → Permission Set Groups → [Group] → Muting Permission Set
2. Enable the permissions you want to **revoke** in the muting set
3. Those permissions will be suppressed for users assigned this group

---

## Custom Permissions for Feature Flags

Use custom permissions to gate B2B features without modifying object permissions.

```apex
Boolean canApproveOrders = FeatureManagement.checkPermission('B2B_Approve_Orders');
if (!canApproveOrders) {
    throw new AuraHandledException('You do not have permission to approve orders.');
}
```

Define the custom permission in metadata, then include it in the appropriate
permission set. Check it in Apex or LWC to control feature visibility.

### Check in LWC

```javascript
import hasApproveOrders from '@salesforce/customPermission/B2B_Approve_Orders';

export default class OrderApprovalButton extends LightningElement {
    get showApproveButton() {
        return hasApproveOrders;
    }
}
```

---

## Organization-Wide Defaults (OWD) for B2B Objects

OWD defines the baseline record visibility before sharing rules apply.

### Recommended OWD Settings

| Object | Internal Default | External Default | Rationale |
|---|---|---|---|
| Account | Private | Private | Buyer accounts should not see each other |
| Contact | Controlled by Parent | Controlled by Parent | Inherits from Account |
| WebCart | Private | Private | Carts are user/account-specific |
| Order | Private | Private | Orders are account-specific |
| Product2 | Public Read Only | Public Read Only | Products are visible via entitlements |
| Pricebook2 | Use | Use | Controlled via BuyerGroupPricebook |
| Case | Private | Private | Support cases are account-specific |

### Configure OWD

Setup → Sharing Settings → Organization-Wide Defaults → Edit

After changing OWD, Salesforce recalculates sharing. For large orgs this can take
hours. Schedule changes during maintenance windows.

---

## Sharing Rules for B2B Objects

### Criteria-Based Sharing Rules

Grant access based on field values on the record.

**Example:** Share all orders with status "Pending Approval" to a public group of
approvers.

```
Object: Order
Rule Name: Share_Pending_Orders_With_Approvers
Criteria: Status = 'Pending Approval'
Share With: Public Group → 'Order Approvers'
Access Level: Read/Write
```

### Owner-Based Sharing Rules

Grant access based on record ownership (owner's role or public group membership).

**Example:** Share all orders owned by "West Region" role to "National Sales Team."

```
Object: Order
Rule Name: West_Orders_To_National_Team
Owned By: Role → 'West Region Sales'
Share With: Public Group → 'National Sales Team'
Access Level: Read Only
```

---

## Manual Sharing via Apex

For fine-grained sharing that cannot be expressed as rules, use Apex-managed
sharing.

### Share an Order with a Specific User

```apex
OrderShare orderShare = new OrderShare(
    ParentId      = orderId,
    UserOrGroupId = targetUserId,
    AccessLevel   = 'Edit',
    RowCause      = Schema.OrderShare.RowCause.Manual
);
insert orderShare;
```

### Share with a Public Group

```apex
Group approverGroup = [
    SELECT Id FROM Group
    WHERE DeveloperName = 'Order_Approvers'
    WITH SECURITY_ENFORCED LIMIT 1
];

OrderShare orderShare = new OrderShare(
    ParentId      = orderId,
    UserOrGroupId = approverGroup.Id,
    AccessLevel   = 'Read',
    RowCause      = Schema.OrderShare.RowCause.Manual
);
insert orderShare;
```

### Custom Apex Sharing Reason

For sharing that should survive ownership changes, define a custom sharing reason
(Apex Sharing Reason) on the object and use it as the `RowCause`:

```apex
OrderShare orderShare = new OrderShare(
    ParentId      = orderId,
    UserOrGroupId = targetUserId,
    AccessLevel   = 'Edit',
    RowCause      = 'Approval_Team__c'  // custom Apex sharing reason
);
insert orderShare;
```

---

## Implicit Sharing Through Account Hierarchy

Salesforce automatically provides implicit sharing for certain objects based on
the Account relationship:

| Object | Implicit Sharing Behavior |
|---|---|
| Contact | Shared with Account owner and up the role hierarchy |
| Order | Account owner gets implicit Read access |
| Case | Account owner gets implicit Read access |
| WebCart | No implicit sharing — relies on OWD and explicit sharing |

This means a user who owns (or is in the role hierarchy above) an Account
automatically sees Contacts, Orders, and Cases on that Account, regardless of
OWD.

---

## External Sharing Model for Experience Cloud

Experience Cloud (Community) users have a **separate** sharing model from
internal users. Configure this under Setup → Sharing Settings → External
Organization-Wide Defaults.

### Key Differences

| Setting | Internal OWD | External OWD |
|---|---|---|
| Scope | Internal users only | Portal/Community users only |
| Default | Can be more permissive | Typically more restrictive |
| Applies to | Standard + internal custom | External users accessing records |

### Recommended External Sharing Settings

| Object | External Default | Notes |
|---|---|---|
| Account | Private | Buyers see only their own account |
| Order | Private | Buyers see only their own orders |
| WebCart | Private | Carts are per-user |
| Product2 | Public Read Only | Visibility controlled by entitlements |
| Case | Private | Buyers see only their account's cases |

### Experience Cloud Sharing Sets

Sharing sets grant portal users access to records associated with their account
or contact, bypassing OWD for specific objects.

Setup → Digital Experiences → Settings → Sharing Sets

| Setting | Value |
|---|---|
| Access Mapping Object | The object to share (e.g., Order) |
| Account or Contact | Match on `User.Contact.AccountId` |
| Target Field | The field on the object that references the Account (e.g., `Order.AccountId`) |
| Access Level | Read Only or Read/Write |

---

## Record Visibility Troubleshooting Checklist

When a buyer cannot see records they should have access to:

1. **Verify user is active and licensed:**

```sql
SELECT Id, IsActive, Profile.UserLicense.Name
FROM User WHERE Id = :userId
WITH SECURITY_ENFORCED
```

2. **Verify B2B Commerce User permission set is assigned:**

```sql
SELECT Id FROM PermissionSetAssignment
WHERE AssigneeId = :userId
  AND PermissionSet.Name = 'B2BCommerceUser'
WITH SECURITY_ENFORCED
```

3. **Check BuyerAccount is active:**

```sql
SELECT Id, IsActive FROM BuyerAccount
WHERE BuyerId = :accountId
WITH SECURITY_ENFORCED
```

4. **Check BuyerGroup membership:**

```sql
SELECT BuyerGroupId, BuyerGroup.Name
FROM BuyerGroupMember
WHERE BuyerId = :accountId
WITH SECURITY_ENFORCED
```

5. **Check entitlement policy assignment:**

```sql
SELECT CommerceEntitlementPolicyId
FROM CommerceEntitlementBuyerGroup
WHERE BuyerGroupId IN :buyerGroupIds
WITH SECURITY_ENFORCED
```

6. **Check store to buyer group link:**

```sql
SELECT WebStoreId FROM WebStoreBuyerGroup
WHERE BuyerGroupId IN :buyerGroupIds
WITH SECURITY_ENFORCED
```

7. **Check OWD and sharing rules:**
   - Setup → Sharing Settings → verify external OWD
   - Check for criteria-based or owner-based sharing rules

8. **Check field-level security:**
   - Verify the user's profile/permission sets grant field visibility
   - Use `Schema.SObjectType.Order.fields.Status.isAccessible()` in Apex

9. **Check sharing set configuration:**
   - Setup → Digital Experiences → Sharing Sets
   - Verify the access mapping matches the user's account

10. **Run the Sharing Hierarchy debug:**

```sql
SELECT Id, UserOrGroupId, AccessLevel, RowCause
FROM OrderShare
WHERE ParentId = :orderId
WITH SECURITY_ENFORCED
```
