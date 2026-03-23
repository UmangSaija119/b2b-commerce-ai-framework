WebStore src = [
    SELECT
        CheckoutTimeZone,
        Country,
        DefaultLanguage,
        Description,
        ExternalReference,
        GuestBrowsingEnabled,
        MaxValuesPerFacet,
        Name,
        OptionsEmailTemplate,
        PaginationSize,
        PricingStrategy,
        StrikethroughPricebookId,
        SupportedLanguages,
        Type
    FROM WebStore
    WHERE Name = 'SDO - B2B Commerce Enhanced'
    LIMIT 1
];
System.debug('Source DefaultLanguage=' + src.DefaultLanguage + ' SupportedLanguages=' + src.SupportedLanguages);

WebStore n = src.clone(false, true, false, false);
n.Name = 'AI B2B';
try {
    insert n;
    System.debug('Inserted clone Id=' + n.Id);
} catch (Exception e) {
    System.debug('Clone insert failed: ' + e.getMessage());
}
