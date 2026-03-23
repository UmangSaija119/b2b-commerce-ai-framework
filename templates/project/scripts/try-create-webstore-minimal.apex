// Probe WebStore insert on org (language / limits).
try {
    WebStore s = new WebStore(
        Name = 'AI B2B Probe',
        Type = 'B2B',
        DefaultLanguage = 'en_US',
        SupportedLanguages = 'en_US',
        PaginationSize = 20,
        MaxValuesPerFacet = 20
    );
    insert s;
    System.debug('OK inserted ' + s.Id);
    delete s;
    System.debug('Deleted probe');
} catch (Exception e) {
    System.debug('FAIL: ' + e.getMessage());
}
