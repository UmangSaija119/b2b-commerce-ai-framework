// Trial orgs: Apex cannot reliably insert a second B2B WebStore (search init / limits) and the
// seeded B2B WebStore cannot be deleted while Orders/WebCarts exist. This script delivers a
// *logical* new B2B storefront: restore OEM store name, remove only framework-added links,
// attach a new ProductCatalog, then seed our catalog/pricing/buyers.
//
// Requires: SFDX target org (e.g. qbranch-b2b), Apex deployed, B2B PSL + CommerceAdmin.
Id wsId = [SELECT Id FROM WebStore WHERE Type = 'B2B' ORDER BY CreatedDate LIMIT 1].Id;

WebStore ws = [SELECT Id, Name FROM WebStore WHERE Id = :wsId LIMIT 1];
if (ws.Name == 'AI B2B') {
    ws.Name = 'SDO - B2B Commerce Enhanced';
    update ws;
    System.debug('Restored WebStore name to: ' + ws.Name);
}

// Remove framework price book links we added (leave Cirrus / SDO trial links intact).
delete [
    SELECT Id
    FROM WebStorePricebook
    WHERE WebStoreId = :wsId
    AND Pricebook2.Name IN ('Standard List Price Book AI B2B', 'Premium Price Book AI B2B')
];

// Remove framework buyer group we added (not Cirrus / region groups).
List<WebStoreBuyerGroup> ourLinks = [
    SELECT Id, BuyerGroupId, BuyerGroup.Name
    FROM WebStoreBuyerGroup
    WHERE WebStoreId = :wsId AND BuyerGroup.Name = 'Standard Buyers AI B2B'
];
Set<Id> ourBgIds = new Set<Id>();
for (WebStoreBuyerGroup l : ourLinks) {
    ourBgIds.add(l.BuyerGroupId);
}
delete ourLinks;

if (!ourBgIds.isEmpty()) {
    delete [SELECT Id FROM CommerceEntitlementBuyerGroup WHERE BuyerGroupId IN :ourBgIds];
    delete [SELECT Id FROM BuyerGroupMember WHERE BuyerGroupId IN :ourBgIds];
    delete [SELECT Id FROM BuyerGroupPricebook WHERE BuyerGroupId IN :ourBgIds];
    delete [SELECT Id FROM BuyerGroup WHERE Id IN :ourBgIds];
}

for (CommerceEntitlementPolicy p : [
    SELECT Id FROM CommerceEntitlementPolicy WHERE Name = 'Standard Entitlement AI B2B'
]) {
    delete [SELECT Id FROM CommerceEntitlementProduct WHERE PolicyId = :p.Id];
    delete [SELECT Id FROM CommerceEntitlementBuyerGroup WHERE PolicyId = :p.Id];
    delete p;
}

AstoundB2BStoreCreator.attachNewProductCatalog(wsId, 'Astound B2B Catalog');
AstoundB2BStoreSetup.executeForAdditionalStore(wsId, null, 'Astound B2B', '-AST');

System.debug('');
System.debug('=== Logical new B2B storefront ready on WebStore ' + wsId);
AstoundB2BStoreCreator.diagnose();
