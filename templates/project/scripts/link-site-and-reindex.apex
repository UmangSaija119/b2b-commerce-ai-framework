// Link WebStore ↔ B2B Commerce (LWR) Experience site.
// 1) List sites: sf data query --query "SELECT Id, Name, Status, UrlPathPrefix FROM Network" --target-org astound-dev
// 2) Set networkIdStr below to your LWR site Id, save, run: sf apex run --file project/scripts/link-site-and-reindex.apex --target-org astound-dev

Id storeId = [SELECT Id FROM WebStore WHERE Name = 'B2B Demo Store' LIMIT 1].Id;
String networkIdStr = ''; // e.g. '0DBxxxxxxxxxxxx'

if (String.isBlank(networkIdStr)) {
    AstoundB2BStoreCreator.linkExperienceSite(storeId);
} else {
    AstoundB2BStoreCreator.linkExperienceSite(storeId, Id.valueOf(networkIdStr));
}
