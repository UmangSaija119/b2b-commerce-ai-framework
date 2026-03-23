String[] templateNames = new String[]{
    'B2B Commerce',
    'b2b-lite-storefront',
    'B2B Store',
    'B2B Commerce Store',
    'Commerce (B2B)',
    'b2b-store-template'
};

for (String tName : templateNames) {
    try {
        HttpRequest req = new HttpRequest();
        req.setEndpoint(Url.getOrgDomainUrl().toExternalForm() + '/services/data/v62.0/connect/communities');
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setHeader('Authorization', 'Bearer ' + UserInfo.getSessionId());
        req.setBody('{"name":"Test ' + tName + '","templateName":"' + tName + '","urlPathPrefix":"test' + tName.replaceAll('[^a-zA-Z0-9]', '') + '","description":"Test"}');
        
        Http http = new Http();
        HttpResponse res = http.send(req);
        System.debug('TEMPLATE [' + tName + '] STATUS: ' + res.getStatusCode() + ' BODY: ' + res.getBody().left(200));
    } catch(Exception e) {
        System.debug('TEMPLATE [' + tName + '] EXCEPTION: ' + e.getMessage());
    }
}
