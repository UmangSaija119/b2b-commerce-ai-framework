// Deprecated: renaming SDO B2B is not the supported pattern. Use:
//   project/scripts/qbranch-logical-new-b2b-store.apex
// which keeps the OEM WebStore row, swaps in a new ProductCatalog, and seeds our data.
throw new AstoundB2BStoreCreator.StoreCreationException(
    'Use project/scripts/qbranch-logical-new-b2b-store.apex instead (see project/orgs/qbranch-trial-org.md).'
);
