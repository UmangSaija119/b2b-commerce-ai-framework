// FULL AUTOMATED SETUP — runs after Commerce wizard creates the store
// Detects the new WebStore and sets up everything

List<WebStore> stores = [SELECT Id, Name FROM WebStore LIMIT 1];
if (stores.isEmpty()) {
    System.debug('ERROR: No WebStore found. Create the store via Commerce Setup first.');
    return;
}

WebStore store = stores[0];
System.debug('Found store: ' + store.Name + ' (ID: ' + store.Id + ')');

// Run the full setup automation
AstoundB2BStoreSetup.execute(store.Id);
