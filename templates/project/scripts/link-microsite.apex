try {
    Id storeId = [SELECT Id FROM WebStore WHERE Name = 'Astound India AI B2B Store' LIMIT 1].Id;
    Id networkId = Id.valueOf('0DBdM000004uUVlWAM');
    AstoundB2BStoreCreator.linkExperienceSite(storeId, networkId);
} catch (Exception e) {
    System.debug('FAIL: ' + e.getTypeName() + ' ' + e.getMessage());
    throw e;
}
