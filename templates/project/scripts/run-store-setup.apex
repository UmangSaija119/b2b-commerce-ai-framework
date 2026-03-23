Id storeId = [SELECT Id FROM WebStore WHERE Name = 'B2B Demo Store' LIMIT 1].Id;
System.debug('Running setup for store: ' + storeId);
AstoundB2BStoreSetup.execute(storeId);
