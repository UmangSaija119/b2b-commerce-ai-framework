// Clean up the programmatically created store so the Commerce wizard can create a fresh one
// The wizard creates WebStore + Experience Site + Catalog together

// Delete entitlement products
List<CommerceEntitlementProduct> entProducts = [SELECT Id FROM CommerceEntitlementProduct];
if (!entProducts.isEmpty()) { delete entProducts; System.debug('Deleted ' + entProducts.size() + ' entitlement products'); }

// Delete entitlement buyer groups
List<CommerceEntitlementBuyerGroup> entBgs = [SELECT Id FROM CommerceEntitlementBuyerGroup];
if (!entBgs.isEmpty()) { delete entBgs; System.debug('Deleted ' + entBgs.size() + ' entitlement buyer groups'); }

// Delete entitlement policies
List<CommerceEntitlementPolicy> policies = [SELECT Id FROM CommerceEntitlementPolicy];
if (!policies.isEmpty()) { delete policies; System.debug('Deleted ' + policies.size() + ' entitlement policies'); }

// Delete WebStoreBuyerGroups
List<WebStoreBuyerGroup> wsbgs = [SELECT Id FROM WebStoreBuyerGroup];
if (!wsbgs.isEmpty()) { delete wsbgs; System.debug('Deleted ' + wsbgs.size() + ' store buyer groups'); }

// Delete BuyerGroupMembers
List<BuyerGroupMember> bgms = [SELECT Id FROM BuyerGroupMember];
if (!bgms.isEmpty()) { delete bgms; System.debug('Deleted ' + bgms.size() + ' buyer group members'); }

// Delete BuyerGroups
List<BuyerGroup> bgs = [SELECT Id FROM BuyerGroup];
if (!bgs.isEmpty()) { delete bgs; System.debug('Deleted ' + bgs.size() + ' buyer groups'); }

// Delete BuyerAccounts
List<BuyerAccount> bas = [SELECT Id FROM BuyerAccount];
if (!bas.isEmpty()) { delete bas; System.debug('Deleted ' + bas.size() + ' buyer accounts'); }

// Delete ProductCategoryProducts
List<ProductCategoryProduct> pcps = [SELECT Id FROM ProductCategoryProduct];
if (!pcps.isEmpty()) { delete pcps; System.debug('Deleted ' + pcps.size() + ' category product links'); }

// Delete ProductCategories
List<ProductCategory> cats = [SELECT Id FROM ProductCategory WHERE ParentCategoryId != null];
if (!cats.isEmpty()) { delete cats; System.debug('Deleted ' + cats.size() + ' subcategories'); }
List<ProductCategory> rootCats = [SELECT Id FROM ProductCategory WHERE ParentCategoryId = null];
if (!rootCats.isEmpty()) { delete rootCats; System.debug('Deleted ' + rootCats.size() + ' root categories'); }

// Delete PricebookEntries (custom pricebook only)
Pricebook2 premPb;
try {
    premPb = [SELECT Id FROM Pricebook2 WHERE Name = 'Premium Price Book' LIMIT 1];
    List<PricebookEntry> premEntries = [SELECT Id FROM PricebookEntry WHERE Pricebook2Id = :premPb.Id];
    if (!premEntries.isEmpty()) { delete premEntries; System.debug('Deleted ' + premEntries.size() + ' premium PBEs'); }
    delete premPb;
    System.debug('Deleted Premium Price Book');
} catch(Exception e) { System.debug('No Premium Price Book found'); }

// Delete standard PricebookEntries for our products
List<PricebookEntry> stdEntries = [SELECT Id FROM PricebookEntry WHERE Product2.StockKeepingUnit LIKE 'HW-%' OR Product2.StockKeepingUnit LIKE 'SW-%' OR Product2.StockKeepingUnit LIKE 'CL-%' OR Product2.StockKeepingUnit LIKE 'PS-%'];
if (!stdEntries.isEmpty()) { delete stdEntries; System.debug('Deleted ' + stdEntries.size() + ' standard PBEs'); }

// Delete Products
List<Product2> products = [SELECT Id FROM Product2 WHERE StockKeepingUnit LIKE 'HW-%' OR StockKeepingUnit LIKE 'SW-%' OR StockKeepingUnit LIKE 'CL-%' OR StockKeepingUnit LIKE 'PS-%'];
if (!products.isEmpty()) { delete products; System.debug('Deleted ' + products.size() + ' products'); }

// Delete WebStoreCatalog links
List<WebStoreCatalog> wscs = [SELECT Id FROM WebStoreCatalog];
if (!wscs.isEmpty()) { delete wscs; System.debug('Deleted ' + wscs.size() + ' store-catalog links'); }

// Delete Catalogs
List<ProductCatalog> catalogs = [SELECT Id FROM ProductCatalog];
if (!catalogs.isEmpty()) { delete catalogs; System.debug('Deleted ' + catalogs.size() + ' catalogs'); }

// Delete WebStore
List<WebStore> stores = [SELECT Id, Name FROM WebStore];
if (!stores.isEmpty()) { delete stores; System.debug('Deleted ' + stores.size() + ' stores'); }

System.debug('=== CLEANUP COMPLETE - Ready for Commerce wizard ===');
