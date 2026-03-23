// WebStore "AI B2B" + catalog + demo data (distinct SKUs / price books vs first store).
// Experience site + publish: Commerce Setup Assistant in UI (org has no Commerce LWR in Connect API).
String STORE = 'AI B2B';
Id buyerAccountId = '001dM00003by5IvQAI';

Id storeId = AstoundB2BStoreCreator.findWebStore(STORE);
if (storeId == null) {
    storeId = AstoundB2BStoreCreator.createStore(STORE);
} else {
    System.debug('WebStore already exists: ' + storeId);
}

AstoundB2BStoreSetup.executeForAdditionalStore(storeId, buyerAccountId, 'AI B2B', '-AIB2B');

System.debug('');
System.debug('=== AI B2B data bootstrap done. WebStore Id: ' + storeId);
AstoundB2BStoreCreator.diagnose();
