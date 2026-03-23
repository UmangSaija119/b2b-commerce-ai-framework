// Delete the incorrectly created Experience Site
List<Network> networks = [SELECT Id, Name FROM Network WHERE Name = 'Astound India AI B2B Store'];
if (!networks.isEmpty()) {
    System.debug('Found site to clean up: ' + networks[0].Name + ' (ID: ' + networks[0].Id + ')');
    System.debug('NOTE: Network records cannot be deleted via Apex.');
    System.debug('Go to Setup → Digital Experiences → All Sites → click the site → Deactivate → then Delete');
} else {
    System.debug('No site found with that name');
}

// Check for any existing WebStore records to clean up
List<WebStore> stores = [SELECT Id, Name FROM WebStore];
for (WebStore ws : stores) {
    System.debug('Found WebStore: ' + ws.Name + ' (ID: ' + ws.Id + ')');
}
