# Sharing Model Reference for B2B Commerce

## Organization-Wide Defaults (OWD)

OWD settings define the baseline record access for all users. For B2B Commerce, objects that contain buyer-specific data must be set to `Private` to prevent cross-account data leakage.

### Recommended OWD Settings for B2B Objects

| Object | Internal OWD | External OWD | Rationale |
|---|---|---|---|
| `Account` | Private | Private | Each buyer org sees only their own account |
| `Contact` | Controlled by Parent | Controlled by Parent | Inherits from Account |
| `Order` | Private | Private | Orders contain financial data scoped to buyer |
| `OrderItem` | Controlled by Parent | Controlled by Parent | Inherits from Order |
| `WebCart` | Private | Private | Cart is buyer-specific |
| `CartItem` | Controlled by Parent | Controlled by Parent | Inherits from WebCart |
| `Case` | Private | Private | Support cases are buyer-specific |
| `Product2` | Public Read Only | Public Read Only | Products visible to all; entitlements control purchase access |
| `Pricebook2` | Use | Use | Price books accessed via entitlements |
| `Contract` | Private | Private | Contracts are account-specific |

### Setting External OWD

External OWD can only be equal to or more restrictive than the internal OWD. Configure in **Setup > Sharing Settings**:

```
Internal Access Level: Private
External Access Level: Private  ← must be ≤ internal level
```

For `Product2`, setting external OWD to `Public Read Only` allows all buyers to see product records, while `CommerceEntitlementPolicy` controls which products are purchasable and at what price.

## Implicit Sharing in B2B Commerce

Salesforce provides automatic (implicit) sharing for certain object relationships. These are not configurable but critical to understand.

### Account Hierarchy Sharing

When an account has a parent account, implicit sharing flows downward:

```
Parent Account (Acme Corp)
 ├── Child Account (Acme East)  ← owner of parent can see child records
 └── Child Account (Acme West)  ← owner of parent can see child records
```

Impact on B2B: If a buyer admin user owns the parent account, they gain implicit read access to orders and carts on child accounts. This is often desired for corporate-level visibility.

### Contact and Opportunity Sharing

Contacts inherit sharing from their parent Account. Since B2B Commerce buyer users are linked to Contacts, the Account sharing model directly determines which user records are visible to account managers.

### Order and Cart Implicit Sharing

| Child Object | Parent Object | Sharing Behavior |
|---|---|---|
| `OrderItem` | `Order` | Controlled by parent — access to Order grants access to OrderItems |
| `CartItem` | `WebCart` | Controlled by parent — access to WebCart grants access to CartItems |
| `CartDeliveryGroup` | `WebCart` | Controlled by parent |
| `OrderDeliveryGroup` | `Order` | Controlled by parent |

## Criteria-Based Sharing Rules

Sharing rules extend access beyond OWD. For B2B Commerce, criteria-based rules are more flexible than owner-based rules because buyer accounts are typically not owned by the buyers themselves.

### Share Orders with Account Team

Grant order visibility to all users on the buyer's account team:

```
Rule Name: Share_Orders_With_Account_Team
Object: Order
Criteria: Status NOT EQUAL TO Draft
Share With: Account Team Members (via role or public group)
Access Level: Read Only
```

### Share Carts with Buyer Group Members

When multiple contacts on the same account should see each other's carts:

```
Rule Name: Share_Carts_Within_Account
Object: WebCart
Criteria: Status EQUALS Active
Share With: Role and Subordinates (buyer account role)
Access Level: Read/Write
```

### Sharing Rules for Buyer Groups

Create public groups that mirror buyer groups, then create sharing rules targeting those groups:

```apex
public class BuyerGroupSharingSync {

    public static void syncSharingGroups() {
        List<BuyerGroupMember> members = [
            SELECT BuyerGroupId, BuyerGroup.Name, BuyerId
            FROM BuyerGroupMember
            WITH SECURITY_ENFORCED
        ];

        Map<Id, List<Id>> groupToAccounts = new Map<Id, List<Id>>();
        for (BuyerGroupMember m : members) {
            if (!groupToAccounts.containsKey(m.BuyerGroupId)) {
                groupToAccounts.put(m.BuyerGroupId, new List<Id>());
            }
            groupToAccounts.get(m.BuyerGroupId).add(m.BuyerId);
        }
    }
}
```

Note: Public group membership must be managed via Setup or Metadata API. Apex cannot directly modify public group members in all contexts.

## Apex Managed Sharing

When declarative sharing rules are insufficient, Apex managed sharing provides programmatic record-level access control.

### Share Reason

Define a custom share reason on the object (via Apex Sharing Reason):

```
Object: Order
Apex Sharing Reason: Buyer_Group_Access__c
```

### Grant Sharing Programmatically

```apex
public class OrderSharingService {

    public static void shareOrdersWithBuyerGroup(
        List<Order> orders,
        Id buyerGroupId
    ) {
        List<User> buyerUsers = getBuyerGroupUsers(buyerGroupId);

        List<OrderShare> shares = new List<OrderShare>();
        for (Order ord : orders) {
            for (User u : buyerUsers) {
                if (u.Id == ord.OwnerId) continue;

                OrderShare share = new OrderShare();
                share.ParentId = ord.Id;
                share.UserOrGroupId = u.Id;
                share.AccessLevel = 'Read';
                share.RowCause = Schema.OrderShare.RowCause.Buyer_Group_Access__c;
                shares.add(share);
            }
        }

        if (!shares.isEmpty()) {
            Database.insert(shares, false);
        }
    }

    private static List<User> getBuyerGroupUsers(Id buyerGroupId) {
        Set<Id> accountIds = new Set<Id>();
        for (BuyerGroupMember m : [
            SELECT BuyerId
            FROM BuyerGroupMember
            WHERE BuyerGroupId = :buyerGroupId
            WITH SECURITY_ENFORCED
        ]) {
            accountIds.add(m.BuyerId);
        }

        return [
            SELECT Id
            FROM User
            WHERE AccountId IN :accountIds AND IsActive = true
            WITH SECURITY_ENFORCED
        ];
    }
}
```

### Revoke Sharing

```apex
public static void revokeOrderSharing(Set<Id> orderIds, Id buyerGroupId) {
    List<User> users = getBuyerGroupUsers(buyerGroupId);
    Set<Id> userIds = new Map<Id, User>(users).keySet();

    List<OrderShare> existingShares = [
        SELECT Id
        FROM OrderShare
        WHERE ParentId IN :orderIds
          AND UserOrGroupId IN :userIds
          AND RowCause = :Schema.OrderShare.RowCause.Buyer_Group_Access__c
    ];

    if (!existingShares.isEmpty()) {
        delete existingShares;
    }
}
```

### Trigger-Based Sharing

Call `OrderSharingService.shareOrdersWithBuyerGroup()` from an `after insert` trigger handler on Order. Group orders by `AccountId`, look up each account's `BuyerGroupMember`, and invoke the sharing service per buyer group.

## Experience Cloud External Sharing Model

### Sharing Sets

Sharing Sets grant portal users access to records associated with their account or contact. Configure in **Setup > Digital Experiences > Settings > Sharing Sets**.

| Sharing Set | Object | Access Mapping | Access Level |
|---|---|---|---|
| B2B_Buyer_Orders | Order | `Order.AccountId = User.AccountId` | Read Only |
| B2B_Buyer_Carts | WebCart | `WebCart.AccountId = User.AccountId` | Read/Write |
| B2B_Buyer_Cases | Case | `Case.AccountId = User.AccountId` | Read/Write |

### Share Groups

Share Groups automatically grant access to internal users who need to see portal user records:

```
Share Group: AllCustomerPortalUsers
Members: All users with Customer Community Plus license
```

### Guest User Security

For unauthenticated storefront pages:

- Guest user profile should have **no** CRUD access to `Order`, `WebCart`, or `CartItem`
- Product visibility for guests controlled via public entitlement policies
- Never expose pricing or account-specific data to guest users
- Use Login Required pages for cart, checkout, and order history

## Troubleshooting Record Access

### Insufficient Privileges Error

Check access in this order:

```
1. Profile / Permission Set → Object CRUD
2. Profile / Permission Set → Field-Level Security
3. OWD → Is the object Private?
4. Sharing Rules → Does a rule grant access?
5. Account Ownership → Is the user on the record's account?
6. Sharing Set → Is Experience Cloud sharing set configured?
7. Apex Sharing → Has programmatic sharing been applied?
8. Role Hierarchy → Does the user's role provide access?
```

### Debugging with UserRecordAccess

Query record access for a specific user:

```apex
UserRecordAccess access = [
    SELECT RecordId, HasReadAccess, HasEditAccess, HasDeleteAccess,
           HasTransferAccess, HasAllAccess, MaxAccessLevel
    FROM UserRecordAccess
    WHERE UserId = :userId AND RecordId = :recordId
];

System.debug('Read: ' + access.HasReadAccess);
System.debug('Edit: ' + access.HasEditAccess);
System.debug('Max Level: ' + access.MaxAccessLevel);
```

### Sharing Debug Queries

View all sharing records for a specific order:

```apex
List<OrderShare> shares = [
    SELECT Id, ParentId, UserOrGroupId, AccessLevel, RowCause
    FROM OrderShare
    WHERE ParentId = :orderId
];

for (OrderShare s : shares) {
    System.debug(
        'User/Group: ' + s.UserOrGroupId +
        ' Access: ' + s.AccessLevel +
        ' Reason: ' + s.RowCause
    );
}
```

### Common Sharing Issues in B2B Commerce

| Issue | Diagnosis | Fix |
|---|---|---|
| Buyer sees other account's orders | External OWD not set to Private | Set Order external OWD to Private |
| Buyer admin can't see subsidiary orders | No account hierarchy sharing | Enable portal account hierarchy sharing or create sharing rules |
| New buyer user has no cart access | Sharing set missing for WebCart | Add WebCart to Experience Cloud sharing set |
| Internal CSR can't view buyer's order | No sharing rule for internal support role | Create sharing rule sharing orders with CSR role |
| Apex managed share not persisting | Share record deleted by ownership change | Reapply sharing in trigger after owner update |
| Guest user sees pricing data | Guest profile has read access to PricebookEntry | Remove CRUD on PricebookEntry from guest profile |

## Sharing Rule Examples for B2B Commerce

### Share All Active Orders with Regional Sales Team

```
Object: Order
Rule Type: Criteria-based
Criteria: Status = 'Activated' AND BillingCountry = 'United States'
Share With: Public Group 'US_Sales_Team'
Access Level: Read Only
```

### Share High-Value Carts for Review

```
Object: WebCart
Rule Type: Criteria-based
Criteria: GrandTotalAmount > 50000 AND Status = 'Active'
Share With: Public Group 'Order_Reviewers'
Access Level: Read Only
```

### Account-Based Sharing for Multi-Contact Buyers

```
Object: Order
Rule Type: Owner-based
Owned By: Public Group 'B2B_Buyer_Accounts'
Share With: Role 'B2B_Buyer_Role'
Access Level: Read Only
```

## Performance Considerations

| Concern | Guidance |
|---|---|
| Sharing recalculation on OWD change | Schedule OWD changes during low-traffic windows; recalc can take hours |
| Apex managed sharing volume | Batch share record creation for large buyer groups; avoid per-record sharing |
| Sharing rule limits | Orgs have a limit of 300 sharing rules per object (combined owner + criteria) |
| Group membership changes | Changes to public group membership trigger async sharing recalculation |
| Account hierarchy depth | Deep hierarchies (5+ levels) slow down implicit sharing resolution |
