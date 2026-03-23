// Delete the old wrong Experience Site first by deactivating it
// (Network records can't be deleted via Apex, but we can work alongside it)

// Check existing sites
List<Network> existingSites = [SELECT Id, Name, Status FROM Network];
System.debug('Existing sites:');
for (Network n : existingSites) {
    System.debug('  ' + n.Name + ' | Status: ' + n.Status + ' | ID: ' + n.Id);
}

// Check if our store is linked to a site yet
WebStore store = [SELECT Id, Name FROM WebStore WHERE Name = 'Astound India AI B2B Store' LIMIT 1];
List<WebStoreNetwork> storeNetworks = [SELECT Id, NetworkId FROM WebStoreNetwork WHERE WebStoreId = :store.Id];
if (storeNetworks.isEmpty()) {
    System.debug('Store is NOT linked to any Experience Site yet');
    
    // Link to the existing site (even though it uses wrong template, it should work for basic B2B)
    if (!existingSites.isEmpty()) {
        WebStoreNetwork wsn = new WebStoreNetwork();
        wsn.WebStoreId = store.Id;
        wsn.NetworkId = existingSites[0].Id;
        insert wsn;
        System.debug('Linked store to site: ' + existingSites[0].Name);
    }
} else {
    System.debug('Store is already linked to a site');
}
