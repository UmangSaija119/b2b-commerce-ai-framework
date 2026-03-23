// Link WebStore to the Experience site that matches the store name, then run diagnostics.
Id storeId = [SELECT Id FROM WebStore WHERE Name = 'Astound India AI B2B Store' LIMIT 1].Id;
Id networkId = [
    SELECT Id FROM Network WHERE Name = 'Astound India AI B2B Store' LIMIT 1
].Id;
AstoundB2BStoreCreator.linkExperienceSite(storeId, networkId);
AstoundB2BStoreCreator.diagnose();
