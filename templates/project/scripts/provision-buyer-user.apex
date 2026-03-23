// Creates portal buyer user for Astound Test Buyer Corp + B2BBuyer permset.
// Sets initial password (change on first login in orgs that require it).

Id accountId = [SELECT Id FROM Account WHERE Name = 'Astound Test Buyer Corp' LIMIT 1].Id;
Account accRow = [SELECT Id, OwnerId FROM Account WHERE Id = :accountId LIMIT 1];
User accOwner = [SELECT UserRoleId FROM User WHERE Id = :accRow.OwnerId LIMIT 1];
if (accOwner.UserRoleId == null) {
    User adminWithRole = [
        SELECT Id FROM User
        WHERE IsActive = true AND UserRoleId != null
        LIMIT 1
    ];
    accRow.OwnerId = adminWithRole.Id;
    update accRow;
}
List<Contact> existing = [
    SELECT Id FROM Contact WHERE AccountId = :accountId AND Email != null LIMIT 1
];
Contact c;
if (existing.isEmpty()) {
    c = new Contact(
        AccountId = accountId,
        FirstName = 'Astound',
        LastName = 'TestBuyer',
        Email = 'astound.buyer.' + String.valueOf(System.now().getTime()) + '@example.org'
    );
    insert c;
} else {
    c = existing[0];
    c = [SELECT Id, Email, FirstName, LastName FROM Contact WHERE Id = :c.Id LIMIT 1];
}

String username =
    'astound.buyer.' + String.valueOf(System.now().getTime()) + '@example.org';

List<User> already = [SELECT Id FROM User WHERE ContactId = :c.Id LIMIT 1];
if (!already.isEmpty()) {
    System.debug('Buyer user already exists: ' + already[0].Id);
} else {
    Profile prof = [
        SELECT Id FROM Profile
        WHERE Name = 'Customer Community Plus Login User'
        LIMIT 1
    ];
    User u = new User(
        ContactId = c.Id,
        FirstName = c.FirstName != null ? c.FirstName : 'Astound',
        LastName = c.LastName != null ? c.LastName : 'TestBuyer',
        Email = c.Email,
        Username = username,
        Alias = ('ab' + String.valueOf(Math.abs(Crypto.getRandomInteger())).left(6)),
        ProfileId = prof.Id,
        EmailEncodingKey = 'UTF-8',
        LanguageLocaleKey = 'en_US',
        LocaleSidKey = 'en_US',
        TimeZoneSidKey = 'Asia/Kolkata',
        IsActive = true
    );
    insert u;

    System.enqueueJob(new AstoundBuyerPermsetQueueable(u.Id));

    System.setPassword(u.Id, 'AstoundDemo2026!');
    System.debug('Created buyer user. Username: ' + username + ' / Password: AstoundDemo2026!');
}
