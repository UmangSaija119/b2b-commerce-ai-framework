// One-time seed for primary store **AI B2B** + buyer Account 001dM00003by5IvQAI.
// Prefer full bootstrap (creates store if missing): project/scripts/bootstrap-ai-b2b-store.apex
// Re-running this can fail on duplicate categories/products — use cleanup first if needed.
Id storeId = [SELECT Id FROM WebStore WHERE Name = 'AI B2B' LIMIT 1].Id;
Id buyerAccountId = '001dM00003by5IvQAI';
AstoundB2BStoreSetup.executeForAdditionalStore(storeId, buyerAccountId, 'AI B2B', '-AIB2B');
