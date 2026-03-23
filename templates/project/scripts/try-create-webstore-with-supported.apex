WebStore s = new WebStore(
    Name = 'AI B2B Probe2',
    Type = 'B2B',
    DefaultLanguage = 'en_US',
    SupportedLanguages = 'en_US',
    PaginationSize = 20,
    MaxValuesPerFacet = 20
);
try {
    insert s;
    System.debug('OK ' + s.Id);
    delete s;
} catch (Exception e) {
    System.debug('FAIL ' + e.getMessage());
}
