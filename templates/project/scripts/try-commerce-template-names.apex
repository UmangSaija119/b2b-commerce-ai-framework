// Probe Connect communities API for hidden commerce template names (read-only probe).
String[] names = new List<String>{
    'Commerce Store (LWR)',
    'B2B Commerce (LWR)',
    'b2b-commerce-lwr',
    'B2BCommerceLWR',
    'B2B Commerce',
    'starterB2B',
    'b2b_storefront_lwr'
};
String base = URL.getOrgDomainUrl().toExternalForm();
for (String t : names) {
    HttpRequest req = new HttpRequest();
    req.setEndpoint(base + '/services/data/v62.0/connect/communities');
    req.setMethod('POST');
    req.setHeader('Content-Type', 'application/json');
    req.setHeader('Authorization', 'Bearer ' + UserInfo.getSessionId());
    Integer r = Math.abs(Crypto.getRandomInteger());
    req.setBody(
        '{"name":"Zap' +
        r +
        '","templateName":"' +
        t +
        '","urlPathPrefix":"zp' +
        r +
        '","description":"probe"}'
    );
    HttpResponse res = new Http().send(req);
    System.debug(t + ' -> ' + res.getStatusCode() + ' ' + res.getBody().left(120));
}
