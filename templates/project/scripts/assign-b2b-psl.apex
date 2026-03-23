Id userId = UserInfo.getUserId();
System.debug('User: ' + UserInfo.getUserName());

// Check and assign B2B Commerce PSL
PermissionSetLicense b2bPsl = [
    SELECT Id, DeveloperName, MasterLabel 
    FROM PermissionSetLicense 
    WHERE DeveloperName = 'B2BCommerce_B2BCommerceAdminPsl' 
    LIMIT 1
];

List<PermissionSetLicenseAssign> existing = [
    SELECT Id FROM PermissionSetLicenseAssign 
    WHERE AssigneeId = :userId AND PermissionSetLicenseId = :b2bPsl.Id
];

if (existing.isEmpty()) {
    insert new PermissionSetLicenseAssign(
        AssigneeId = userId,
        PermissionSetLicenseId = b2bPsl.Id
    );
    System.debug('B2B Commerce PSL assigned successfully');
} else {
    System.debug('B2B Commerce PSL already assigned');
}

// List all PSLs assigned to current user
List<PermissionSetLicenseAssign> myPsls = [
    SELECT PermissionSetLicense.MasterLabel 
    FROM PermissionSetLicenseAssign 
    WHERE AssigneeId = :userId
];
System.debug('All PSLs assigned to you:');
for (PermissionSetLicenseAssign psla : myPsls) {
    System.debug('  - ' + psla.PermissionSetLicense.MasterLabel);
}
