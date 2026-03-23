# Self-Registration Reference

## Self-Registration Page Configuration

### Enable Self-Registration in Experience Builder

1. Navigate to **Setup → Digital Experiences → All Sites → [Your Site] → Administration**
2. Under **Login & Registration**, enable **Allow external users to self-register**
3. Configure the registration page:
   - Use the default registration component or a custom LWC
   - Map required fields: First Name, Last Name, Email, Password
   - Optionally add custom fields (Company, Phone, Industry)
4. Set the **Registration Handler** Apex class
5. Set the default **Profile** for new users (Customer Community Plus User)
6. Publish the site

### Experience Builder Registration Component Settings

| Setting | Recommended Value |
|---|---|
| Self-Registration Page | `/SelfRegister` or custom URL |
| Registration Handler | `B2BSelfRegistrationHandler` (custom class) |
| Default Profile | Customer Community Plus User |
| Default Account | Optional — can be set in handler logic |
| Extra Fields | Company Name, Phone, Industry |
| reCAPTCHA | Enabled (see reCAPTCHA section below) |

---

## Registration Handler Apex Class

The registration handler implements the `Auth.RegistrationHandler` interface.
It is invoked by Salesforce when a user completes the self-registration form.

### Full Code Template

```apex
global class B2BSelfRegistrationHandler implements Auth.RegistrationHandler {

    private static final String DEFAULT_PROFILE = 'Customer Community Plus User';
    private static final String DEFAULT_BUYER_GROUP = 'Standard Buyers';
    private static final String B2B_PERMISSION_SET = 'B2BCommerceUser';

    global User createUser(Id portalId, Auth.UserData data) {
        Account acct = resolveOrCreateAccount(data);
        Contact c = createContact(acct.Id, data);
        User u = buildUser(c, data);
        return u;
    }

    global void updateUser(Id userId, Id portalId, Auth.UserData data) {
        User u = [
            SELECT Id, FirstName, LastName, Email
            FROM User WHERE Id = :userId
            WITH SECURITY_ENFORCED LIMIT 1
        ];
        u.FirstName = data.firstName;
        u.LastName  = data.lastName;
        u.Email     = data.email;

        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.UPDATABLE, new List<User>{ u }
        );
        update decision.getRecords();
    }

    private Account resolveOrCreateAccount(Auth.UserData data) {
        String companyName = data.attributeMap.get('company');
        if (String.isBlank(companyName)) {
            companyName = data.lastName + ' Company';
        }

        List<Account> existing = [
            SELECT Id, Name FROM Account
            WHERE Name = :companyName
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];

        if (!existing.isEmpty()) {
            return existing[0];
        }

        Account newAcct = new Account(
            Name = companyName,
            Type = 'Prospect'
        );
        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.CREATABLE, new List<Account>{ newAcct }
        );
        insert decision.getRecords();

        Account inserted = (Account) decision.getRecords()[0];
        activateBuyerAccount(inserted.Id);
        return inserted;
    }

    private void activateBuyerAccount(Id accountId) {
        BuyerAccount ba = new BuyerAccount(
            BuyerId     = accountId,
            Name        = 'Self-Registered Buyer',
            IsActive    = true,
            BuyerStatus = 'Active'
        );
        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.CREATABLE, new List<BuyerAccount>{ ba }
        );
        insert decision.getRecords();

        List<BuyerGroup> defaultGroup = [
            SELECT Id FROM BuyerGroup
            WHERE Name = :DEFAULT_BUYER_GROUP
            WITH SECURITY_ENFORCED LIMIT 1
        ];
        if (!defaultGroup.isEmpty()) {
            BuyerGroupMember bgm = new BuyerGroupMember(
                BuyerGroupId = defaultGroup[0].Id,
                BuyerId      = accountId
            );
            insert bgm;
        }
    }

    private Contact createContact(Id accountId, Auth.UserData data) {
        Contact c = new Contact(
            AccountId = accountId,
            FirstName = data.firstName,
            LastName  = data.lastName,
            Email     = data.email
        );

        String phone = data.attributeMap.get('phone');
        if (String.isNotBlank(phone)) {
            c.Phone = phone;
        }

        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.CREATABLE, new List<Contact>{ c }
        );
        insert decision.getRecords();
        return (Contact) decision.getRecords()[0];
    }

    private User buildUser(Contact c, Auth.UserData data) {
        Profile p = [
            SELECT Id FROM Profile
            WHERE Name = :DEFAULT_PROFILE
            WITH SECURITY_ENFORCED LIMIT 1
        ];

        String alias = data.lastName.length() > 8
            ? data.lastName.substring(0, 8)
            : data.lastName;

        return new User(
            ContactId           = c.Id,
            ProfileId           = p.Id,
            FirstName           = data.firstName,
            LastName            = data.lastName,
            Email               = data.email,
            Username            = data.email + '.b2b.' +
                                  String.valueOf(Crypto.getRandomLong()).substring(0, 6),
            Alias               = alias,
            EmailEncodingKey    = 'UTF-8',
            LanguageLocaleKey   = 'en_US',
            LocaleSidKey        = 'en_US',
            TimeZoneSidKey      = 'America/Los_Angeles',
            IsActive            = true
        );
    }
}
```

### Registration Handler Configuration

In Setup, assign the handler class:

1. **Setup → Digital Experiences → All Sites → [Site] → Administration**
2. Under **Registration**, set **Registration Handler** to
   `B2BSelfRegistrationHandler`
3. Save and publish

---

## Account Assignment Logic

The registration handler must decide whether to create a new Account or assign
the user to an existing one. This is critical for avoiding orphan accounts.

### Strategy Decision Tree

```
User submits registration form
├── Company name provided?
│   ├── YES → Search for existing Account by name
│   │   ├── Match found → Assign Contact to existing Account
│   │   └── No match → Create new Account + BuyerAccount
│   └── NO → Create new Account with "{LastName} Company"
│
├── Email domain matching (alternative strategy)
│   ├── Extract domain from email (e.g., @acme.com)
│   ├── Search Account.Website or custom Domain__c field
│   │   ├── Match found → Assign to matched Account
│   │   └── No match → Create new Account
│   └── Security: reject free email domains (gmail, yahoo, etc.)
│
└── Invitation code (pre-approved registration)
    ├── Validate code against custom object (RegistrationInvite__c)
    ├── Code contains AccountId → assign directly
    └── Invalid/expired code → reject registration
```

### Email Domain Matching Example

```apex
private Account resolveAccountByDomain(String email) {
    String domain = email.substringAfter('@').toLowerCase();

    Set<String> freeProviders = new Set<String>{
        'gmail.com', 'yahoo.com', 'hotmail.com', 'outlook.com'
    };
    if (freeProviders.contains(domain)) {
        return null;
    }

    List<Account> matches = [
        SELECT Id, Name FROM Account
        WHERE Website LIKE :('%' + String.escapeSingleQuotes(domain) + '%')
        WITH SECURITY_ENFORCED
        LIMIT 1
    ];
    return matches.isEmpty() ? null : matches[0];
}
```

---

## Email Verification Flow

After registration, verify the user's email to prevent fraudulent accounts.

### Built-In Email Verification

Salesforce sends a verification email automatically when self-registration is
enabled. The user must click the link to activate their account.

Configure in Setup:
1. **Setup → Digital Experiences → [Site] → Emails**
2. Customize the **Email Verification** template
3. Set the redirect URL after verification

### Custom Email Verification

For custom verification logic, use a confirmation token:

```apex
public class EmailVerificationService {

    public static void sendVerificationEmail(Id userId, String email) {
        String token = EncodingUtil.convertToHex(
            Crypto.generateAesKey(128)
        );

        User u = new User(
            Id = userId,
            EmailVerificationToken__c = token,
            IsEmailVerified__c        = false
        );
        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.UPDATABLE, new List<User>{ u }
        );
        update decision.getRecords();

        Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
        mail.setToAddresses(new List<String>{ email });
        mail.setSubject('Verify your B2B Commerce account');

        String verifyUrl = URL.getOrgDomainUrl().toExternalForm()
            + '/services/authcallback/verify?token=' + token;
        mail.setPlainTextBody(
            'Please verify your email by clicking: ' + verifyUrl
        );
        Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ mail });
    }
}
```

---

## Registration Approval Workflow

For controlled environments where self-registered users must be approved before
accessing the storefront.

### Implementation Pattern

```
User registers → Account created → User created (IsActive = false)
  → Approval request sent to admin
    ├── Approved → User.IsActive = true, assign B2B permission sets
    └── Rejected → Send rejection email, optionally delete records
```

### Approval Process Setup

1. **Create an Approval Process on User object:**
   - Entry criteria: `IsActive = false AND CreatedBy = Self-Registration`
   - Approval steps: route to B2B Commerce Admin queue
   - Approval action: Field Update → `IsActive = true`
   - Rejection action: Email alert → rejection notification

2. **Submit for Approval in Registration Handler:**

```apex
private void submitForApproval(Id userId) {
    Approval.ProcessSubmitRequest req = new Approval.ProcessSubmitRequest();
    req.setObjectId(userId);
    req.setComments('New self-registration requires approval');
    req.setProcessDefinitionNameOrId('B2B_Registration_Approval');
    Approval.ProcessResult result = Approval.process(req);
}
```

### Post-Approval Actions

After approval, run a Platform Event or trigger to:
- Assign the `B2BCommerceUser` permission set
- Assign custom buyer-role permission sets
- Send a welcome email
- Add the user's Account to the appropriate BuyerGroup

---

## Custom Registration Fields

Extend the registration form with custom fields to capture business information.

### Add Custom Fields to Registration

1. **Experience Builder → Registration Page → Edit Registration Component**
2. Add extra fields to the form configuration
3. Access them in the handler via `data.attributeMap`

### Supported Custom Fields

| Field | Key in attributeMap | Use |
|---|---|---|
| Company Name | `company` | Account creation/matching |
| Phone | `phone` | Contact record |
| Industry | `industry` | Account.Industry field |
| Job Title | `title` | Contact.Title field |
| Tax ID / VAT | `taxId` | Custom field on Account |

### Handle Custom Fields in Registration Handler

```apex
private Contact createContact(Id accountId, Auth.UserData data) {
    Contact c = new Contact(
        AccountId = accountId,
        FirstName = data.firstName,
        LastName  = data.lastName,
        Email     = data.email
    );

    if (String.isNotBlank(data.attributeMap.get('phone'))) {
        c.Phone = data.attributeMap.get('phone');
    }
    if (String.isNotBlank(data.attributeMap.get('title'))) {
        c.Title = data.attributeMap.get('title');
    }

    SObjectAccessDecision decision = Security.stripInaccessible(
        AccessType.CREATABLE, new List<Contact>{ c }
    );
    insert decision.getRecords();
    return (Contact) decision.getRecords()[0];
}

private Account createAccountWithDetails(Auth.UserData data) {
    Account a = new Account(
        Name = data.attributeMap.get('company')
    );

    if (String.isNotBlank(data.attributeMap.get('industry'))) {
        a.Industry = data.attributeMap.get('industry');
    }
    if (String.isNotBlank(data.attributeMap.get('taxId'))) {
        a.put('TaxId__c', data.attributeMap.get('taxId'));
    }

    SObjectAccessDecision decision = Security.stripInaccessible(
        AccessType.CREATABLE, new List<Account>{ a }
    );
    insert decision.getRecords();
    return (Account) decision.getRecords()[0];
}
```

---

## reCAPTCHA Integration for Bot Prevention

Protect the registration form from automated bot submissions.

### Setup reCAPTCHA

1. **Register your site with Google reCAPTCHA** (v2 or v3):
   - Go to https://www.google.com/recaptcha/admin
   - Add your Experience Cloud domain
   - Save the Site Key and Secret Key

2. **Add the domain to CSP Trusted Sites:**
   - Setup → CSP Trusted Sites → New
   - URL: `https://www.google.com`
   - Context: Experience Builder Sites

3. **Store the Secret Key securely:**
   - Use a Protected Custom Setting or Custom Metadata Type
   - Never hardcode the key in Apex

### LWC reCAPTCHA Component

```javascript
import { LightningElement, api } from 'lwc';
import { loadScript } from 'lightning/platformResourceLoader';
import recaptchaLib from '@salesforce/resourceUrl/recaptcha_api';

export default class RecaptchaWidget extends LightningElement {
    @api siteKey;
    recaptchaToken;

    renderedCallback() {
        if (this._recaptchaLoaded) return;
        this._recaptchaLoaded = true;
        loadScript(this, recaptchaLib)
            .then(() => this.initRecaptcha())
            .catch(error => console.error('reCAPTCHA load error:', error));
    }

    initRecaptcha() {
        const container = this.template.querySelector('.recaptcha-container');
        window.grecaptcha.render(container, {
            sitekey: this.siteKey,
            callback: (token) => {
                this.recaptchaToken = token;
                this.dispatchEvent(new CustomEvent('verified', {
                    detail: { token }
                }));
            }
        });
    }

    @api
    getToken() {
        return this.recaptchaToken;
    }
}
```

### Server-Side Verification

```apex
public class RecaptchaVerificationService {

    private static final String VERIFY_URL = 'https://www.google.com/recaptcha/api/siteverify';

    public static Boolean verifyToken(String token) {
        if (String.isBlank(token)) {
            return false;
        }

        String secretKey = RecaptchaConfig__mdt.getInstance('Default').SecretKey__c;

        HttpRequest req = new HttpRequest();
        req.setEndpoint(VERIFY_URL);
        req.setMethod('POST');
        req.setBody('secret=' + secretKey + '&response=' + token);

        Http http = new Http();
        HttpResponse res = http.send(req);

        if (res.getStatusCode() == 200) {
            Map<String, Object> result = (Map<String, Object>)
                JSON.deserializeUntyped(res.getBody());
            return (Boolean) result.get('success');
        }
        return false;
    }
}
```

---

## Post-Registration Onboarding Flow

After a user successfully registers (and is approved, if applicable), trigger an
onboarding sequence.

### Onboarding Checklist

| Step | Mechanism | Description |
|---|---|---|
| Welcome email | Email Alert / Messaging.sendEmail | Send branded welcome with login instructions |
| Assign buyer group | Apex / Flow | Add Account to default BuyerGroup |
| Assign entitlements | Automatic via BuyerGroup | Products become visible once group is assigned |
| Assign price book | Automatic via BuyerGroupPricebook | Pricing becomes available |
| Assign permission sets | Apex | Grant B2BCommerceUser + role-based PS |
| Create initial cart | ConnectApi.CartSummary | Optionally pre-populate a starter cart |
| Product tour | In-app guidance | Show key storefront features on first login |

### Onboarding Flow (Apex)

```apex
public class BuyerOnboardingService {

    private static final String DEFAULT_BUYER_GROUP = 'Standard Buyers';
    private static final String B2B_PERM_SET = 'B2BCommerceUser';

    public static void onboardNewBuyer(Id userId, Id accountId) {
        assignPermissionSet(userId, B2B_PERM_SET);
        assignToBuyerGroup(accountId, DEFAULT_BUYER_GROUP);
        sendWelcomeEmail(userId);
    }

    private static void assignPermissionSet(Id userId, String psName) {
        PermissionSet ps = [
            SELECT Id FROM PermissionSet
            WHERE Name = :psName
            WITH SECURITY_ENFORCED LIMIT 1
        ];

        List<PermissionSetAssignment> existing = [
            SELECT Id FROM PermissionSetAssignment
            WHERE AssigneeId = :userId AND PermissionSetId = :ps.Id
            WITH SECURITY_ENFORCED
        ];
        if (existing.isEmpty()) {
            insert new PermissionSetAssignment(
                AssigneeId      = userId,
                PermissionSetId = ps.Id
            );
        }
    }

    private static void assignToBuyerGroup(Id accountId, String groupName) {
        BuyerGroup bg = [
            SELECT Id FROM BuyerGroup
            WHERE Name = :groupName
            WITH SECURITY_ENFORCED LIMIT 1
        ];

        List<BuyerGroupMember> existing = [
            SELECT Id FROM BuyerGroupMember
            WHERE BuyerGroupId = :bg.Id AND BuyerId = :accountId
            WITH SECURITY_ENFORCED
        ];
        if (existing.isEmpty()) {
            insert new BuyerGroupMember(
                BuyerGroupId = bg.Id,
                BuyerId      = accountId
            );
        }
    }

    private static void sendWelcomeEmail(Id userId) {
        User u = [
            SELECT Email, FirstName FROM User
            WHERE Id = :userId
            WITH SECURITY_ENFORCED LIMIT 1
        ];

        Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
        mail.setToAddresses(new List<String>{ u.Email });
        mail.setSubject('Welcome to our B2B Commerce store');
        mail.setPlainTextBody(
            'Hello ' + u.FirstName + ',\n\n'
            + 'Your account has been activated. '
            + 'You can now log in and start browsing our catalog.\n\n'
            + 'Thank you for joining us!'
        );
        Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ mail });
    }
}
```

---

## Registration Analytics

Track registration metrics to monitor adoption and identify issues.

### Key Metrics

| Metric | Source | Query |
|---|---|---|
| Registrations per day | User object | `SELECT COUNT(Id), DAY_ONLY(CreatedDate) FROM User WHERE Profile.Name = 'Customer Community Plus User' GROUP BY DAY_ONLY(CreatedDate)` |
| Approval rate | Approval history | `SELECT Status, COUNT(Id) FROM ProcessInstance WHERE TargetObjectId IN (SELECT Id FROM User) GROUP BY Status` |
| Time to approval | Approval history | `SELECT AVG(ElapsedTimeInHours) FROM ProcessInstance WHERE Status = 'Approved'` |
| Orphan accounts | Account | `SELECT COUNT(Id) FROM Account WHERE Id NOT IN (SELECT BuyerId FROM BuyerAccount) AND Type = 'Prospect'` |

### Custom Report Type

Create a custom report type joining User → Contact → Account → BuyerAccount to
provide a unified registration pipeline view.

---

## Security Considerations

### Input Validation

- Validate all registration fields server-side in the handler (do not trust
  client-side validation alone)
- Sanitize text inputs to prevent stored XSS
- Enforce email format and domain restrictions

### Rate Limiting

- Enable reCAPTCHA to prevent brute-force registrations
- Monitor login history for suspicious patterns
- Consider custom rate limiting using Platform Cache:

```apex
public class RegistrationRateLimiter {

    private static final Integer MAX_PER_HOUR = 10;
    private static final String CACHE_PARTITION = 'local.B2BRegistration';

    public static Boolean isAllowed(String ipAddress) {
        Cache.OrgPartition partition = Cache.Org.getPartition(CACHE_PARTITION);
        String key = 'reg_' + ipAddress.replaceAll('[^a-zA-Z0-9]', '_');
        Integer count = (Integer) partition.get(key);

        if (count == null) {
            partition.put(key, 1, 3600);
            return true;
        }
        if (count >= MAX_PER_HOUR) {
            return false;
        }
        partition.put(key, count + 1, 3600);
        return true;
    }
}
```

### Account Hygiene

- Implement periodic cleanup of unverified accounts (e.g., 7-day TTL)
- Flag and review accounts created with free email domains
- Monitor for duplicate Account creation and merge as needed

### Data Privacy

- Clearly display terms of service and privacy policy on the registration page
- Obtain explicit consent for marketing communications
- Implement data deletion workflows for GDPR/CCPA compliance
- Never log passwords or sensitive registration data
