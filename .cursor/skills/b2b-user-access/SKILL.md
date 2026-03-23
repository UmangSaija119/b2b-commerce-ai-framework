---
name: b2b-user-access
description: >
  Manage Salesforce B2B Commerce buyer accounts, user provisioning, permission
  sets, sharing rules, and self-registration. Use when setting up buyer accounts,
  configuring permissions, implementing sharing models, or building
  self-registration flows.
---

# B2B Commerce User & Access Management Skill

## B2B Buyer User Model Overview

The B2B Commerce user model links standard Salesforce identity and access objects
to the Commerce-specific buyer hierarchy:

```
Account (Business Account)
 ├── BuyerAccount (activates the Account for commerce)
 ├── Contact (people at the Account)
 │    └── User (Experience Cloud login, linked via Contact.Id)
 │         ├── PermissionSetAssignment → PermissionSet / PermissionSetGroup
 │         └── Profile (Customer Community Plus / Partner Community)
 ├── BuyerGroupMember → BuyerGroup
 │    ├── BuyerGroupPricebook → Pricebook2
 │    ├── CommerceEntitlementBuyerGroup → CommerceEntitlementPolicy
 │    └── WebStoreBuyerGroup → WebStore
 └── AccountTeamMember (internal users supporting the account)
```

### Key Relationships

| Object | Role |
|---|---|
| `Account` | The business entity that purchases products |
| `BuyerAccount` | Activates an Account for B2B Commerce purchasing |
| `Contact` | A person at the Account; one Contact = one potential portal user |
| `User` | An Experience Cloud login created from a Contact |
| `BuyerGroup` | Groups Accounts for shared pricing, entitlements, and store access |
| `BuyerGroupMember` | Junction linking an Account (or BuyerAccount) to a BuyerGroup |
| `BuyerGroupPricebook` | Grants a BuyerGroup access to a specific Pricebook2 |
| `CommerceEntitlementBuyerGroup` | Grants a BuyerGroup product visibility via an entitlement policy |
| `WebStoreBuyerGroup` | Grants a BuyerGroup access to a specific WebStore |

---

## Permission Architecture

```
System Administrator
 └── Manages:
      ├── Permission Set: B2B Commerce Admin
      │    └── Full config access to Commerce objects
      ├── Permission Set: B2B Commerce Integrator
      │    └── API access for integrations (orders, products, inventory)
      └── Permission Set Group: B2B Buyer Roles
           ├── PS: B2B Commerce User (base buyer access)
           ├── PS: B2B_Buyer_Standard (browse, cart, order)
           ├── PS: B2B_Buyer_Manager (approve orders, manage users)
           └── PS: B2B_Buyer_ReadOnly (view catalog, no purchase)

Experience Cloud User
 └── Profile: Customer Community Plus User
      └── PermissionSetAssignment:
           ├── B2B Commerce User (required)
           └── Custom buyer-role PS (one or more)
```

### License Requirements

| License | Use For |
|---|---|
| Customer Community Plus | Standard B2B buyers (recommended) |
| Partner Community | Partners who also sell/refer |
| External Identity | Lightweight authentication-only (limited Commerce support) |

B2B Commerce requires **Customer Community Plus** or **Partner Community**
licenses. Standard Customer Community licenses lack the object access needed for
cart and order operations.

---

## Quick Setup Workflow

Complete these steps to provision a new buyer account with users:

### Step 1: Create and Activate the Buyer Account

1. Create or identify the `Account` record
2. Insert a `BuyerAccount` record to activate it for commerce
3. Create or assign a `BuyerGroup`
4. Insert `BuyerGroupMember` to link the account to the group
5. Verify `WebStoreBuyerGroup`, `BuyerGroupPricebook`, and
   `CommerceEntitlementBuyerGroup` junctions exist

→ Full details: [buyer-accounts.md](./buyer-accounts.md)

### Step 2: Configure Permissions and Sharing

1. Assign the `B2B Commerce User` permission set to buyer users
2. Create custom permission sets for buyer roles (manager, standard, read-only)
3. Configure OWD settings for Commerce objects
4. Set up sharing rules for cross-account visibility if needed
5. Configure the external sharing model for Experience Cloud

→ Full details: [permissions-sharing.md](./permissions-sharing.md)

### Step 3: Provision Users

1. Create `Contact` records on the buyer Account
2. Create `User` records from Contacts (enable as Experience Cloud users)
3. Assign permission sets to each user
4. Optionally enable self-registration for the Experience site

→ Full details: [self-registration.md](./self-registration.md)

---

## Decision Points

### Manual Provisioning vs Self-Registration

```
How will buyer users be created?
├── Admin-managed (internal team provisions users)
│   ├── Low volume (< 50 users/month)?
│   │   └── Manual: Setup → Users → New User
│   └── High volume?
│       └── Programmatic: Apex/Data Loader from Contact records
│           → See buyer-accounts.md § Contact-to-User Provisioning
│
├── Self-registration (buyers sign up themselves)
│   ├── Open registration (any company can sign up)?
│   │   └── Enable self-registration + approval workflow
│   │       → See self-registration.md
│   └── Invitation-only (pre-approved companies)?
│       └── Generate invite links tied to existing Accounts
│           → See self-registration.md § Account Assignment Logic
│
└── SSO / Federated (buyers authenticate via their own IdP)?
    └── Configure SAML or OpenID Connect Auth Provider
        → See permissions-sharing.md § External Sharing Model
```

### Single Account vs Multi-Account Buyers

```
Does a user need to purchase for multiple accounts?
├── YES → Multi-account buyer pattern
│   ├── Create the Contact on a "home" Account
│   ├── Add AccountContactRelation records for additional Accounts
│   ├── Configure Effective Account Switching in the storefront
│   └── Each Account must have its own BuyerAccount, BuyerGroup, entitlements
│       → See buyer-accounts.md § Multi-Account Buyer Scenarios
│
└── NO → Standard single-account pattern
    └── One Contact → one User → one Account → one BuyerGroup chain
```

---

## Common Pitfalls

### 1. Missing B2B Commerce User Permission Set

**Symptom:** Authenticated user sees blank storefront or "Insufficient Privileges."
**Fix:** Assign the `B2B Commerce User` managed permission set to the user.

```sql
SELECT Id, AssigneeId, PermissionSet.Name
FROM PermissionSetAssignment
WHERE AssigneeId = :userId
  AND PermissionSet.Name = 'B2BCommerceUser'
```

### 2. Wrong Community License Type

**Symptom:** User cannot access cart or order objects.
**Fix:** B2B Commerce requires Customer Community Plus or Partner Community
license. Standard Customer Community is insufficient.

### 3. BuyerAccount Not Activated

**Symptom:** Account exists but buyer sees no products and cannot add to cart.
**Fix:** Ensure a `BuyerAccount` record exists with `IsActive = true`.

```sql
SELECT Id, BuyerId, Name, IsActive
FROM BuyerAccount
WHERE BuyerId = :accountId
```

### 4. Contact Not Linked to User

**Symptom:** User record exists but has no commerce context.
**Fix:** The `User.ContactId` must reference a Contact on the buyer Account.

### 5. Self-Registration Creates Orphan Accounts

**Symptom:** Each registration creates a new Account, fragmenting buyer data.
**Fix:** Implement account-matching logic in the registration handler to assign
users to existing Accounts when possible.
→ See [self-registration.md](./self-registration.md) § Account Assignment Logic

### 6. Sharing Rules Not Applied to External Users

**Symptom:** Buyer users can see other buyers' orders or carts.
**Fix:** Configure the external sharing model (separate from internal OWD) and
apply criteria-based sharing rules.
→ See [permissions-sharing.md](./permissions-sharing.md) § External Sharing Model

### 7. Permission Set Group Not Assigned Session-Based

**Symptom:** Users get either too many or too few permissions.
**Fix:** Use Permission Set Groups with muting permission sets to create
role-based bundles. Avoid assigning individual permission sets ad hoc.

### 8. Account Hierarchy Sharing Not Propagating

**Symptom:** Child-account users cannot see parent-account entitlements.
**Fix:** Verify `Grant Access Using Hierarchies` is enabled for the relevant
objects and that the account hierarchy is correctly configured.

---

## Reference Files

| File | Contents |
|---|---|
| [buyer-accounts.md](./buyer-accounts.md) | Account hierarchy, BuyerAccount setup, BuyerGroup configuration, contact-to-user provisioning, multi-account scenarios, Apex examples |
| [permissions-sharing.md](./permissions-sharing.md) | Permission sets, OWD configuration, sharing rules, external sharing model, manual sharing via Apex, troubleshooting |
| [self-registration.md](./self-registration.md) | Self-registration page setup, registration handler Apex, account assignment, approval workflow, reCAPTCHA, onboarding flow |

---

## SOQL Quick Reference

### All buyer users for an account

```sql
SELECT Id, Name, Username, ContactId, IsActive, Profile.Name
FROM User
WHERE Contact.AccountId = :accountId
  AND IsActive = true
WITH SECURITY_ENFORCED
```

### Buyer group memberships for an account

```sql
SELECT Id, BuyerGroupId, BuyerGroup.Name, BuyerId
FROM BuyerGroupMember
WHERE BuyerId = :accountId
WITH SECURITY_ENFORCED
```

### Permission sets assigned to a user

```sql
SELECT PermissionSet.Name, PermissionSet.Label, PermissionSet.IsCustom
FROM PermissionSetAssignment
WHERE AssigneeId = :userId
WITH SECURITY_ENFORCED
```

---

## Platform Limitations & Workarounds

### Hard Limits

| Limit | Value | Workaround |
|---|---|---|
| Max community users per license type | Varies by edition and license purchase | Monitor license usage via Setup > Company Information; plan capacity ahead |
| Sharing rule limit | 300 criteria-based sharing rules per object | Consolidate rules; use Apex managed sharing for complex scenarios |
| Max permission sets per user | 100 permission set assignments per user | Use Permission Set Groups to bundle related permissions; reduce individual assignments |

### Feature Limitations

| Missing Feature | Impact | Workaround |
|---|---|---|
| No native account hierarchy visibility in storefront | Buyers cannot see parent/child account relationships in store UI | Build custom LWC querying `Account.ParentId` hierarchy + sharing rules |
| No native delegated administration for buyer admins | Account admins cannot manage their own users in the portal | Build custom LWC + Apex for buyer-side user management (create/deactivate contacts/users) |
| No native buyer invitation workflow | Cannot send invite links to join an existing buyer account | Build custom Flow + email template with invite token; create Contact/User on acceptance |
| No native account switching without B2B2C template | B2B-only stores lack effective account switching UI | Implement custom `effectiveAccountSwitcher` LWC using `AccountContactRelation` queries |
| Session timeout cannot be per-store | All Experience Cloud sites share the org-level session timeout | Configure org-level timeout to the most restrictive requirement; document for all stores |
| Self-registration handler has no built-in rate limiting | Vulnerable to registration spam/abuse | Implement reCAPTCHA + custom rate limiting in Apex (track attempts per IP in Platform Cache) |

### Cross-Reference

- **Known issues & extended workarounds:** See `b2b-limitations-bestpractices` skill (`.cursor/skills/b2b-limitations-bestpractices/SKILL.md`)
- **Multi-store user management & enterprise access patterns:** See `b2b-complex-scenarios` skill (`.cursor/skills/b2b-complex-scenarios/SKILL.md`)

## Usage Notes

- Always confirm the target license type (Customer Community Plus vs Partner)
  before provisioning users.
- Follow the security standards in `.cursor/rules/security-standards.mdc` for
  all Apex and LWC code.
- Follow the naming conventions in `.cursor/rules/salesforce-b2b-general.mdc`.
- When generating Apex code, use API version 62.0 unless the org explicitly
  requires an older version.
- For multi-store architectures, each store requires its own buyer group mappings
  and the user must have access to the correct store via `WebStoreBuyerGroup`.
