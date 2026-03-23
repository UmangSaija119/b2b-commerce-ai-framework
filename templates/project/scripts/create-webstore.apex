// Step 1: Create WebStore and Catalog (without Network link)
WebStore store = new WebStore();
store.Name = 'Astound India AI B2B Store';
store.Type = 'B2B';
store.DefaultLanguage = 'en_US';
insert store;
System.debug('STORE_ID=' + store.Id);

ProductCatalog catalog = new ProductCatalog();
catalog.Name = 'Astound India Catalog';
insert catalog;
System.debug('CATALOG_ID=' + catalog.Id);

WebStoreCatalog wsc = new WebStoreCatalog();
wsc.ProductCatalogId = catalog.Id;
wsc.SalesStoreId = store.Id;
insert wsc;
System.debug('Catalog linked to store');
System.debug('=== WebStore + Catalog created successfully ===');
