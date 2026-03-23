// Try creating a site with the "Reorder Portal" template (Commerce-aware)
HttpRequest req = new HttpRequest();
req.setEndpoint(URL.getOrgDomainUrl().toExternalForm() + '/services/data/v62.0/connect/communities');
req.setMethod('POST');
req.setHeader('Content-Type', 'application/json');
req.setHeader('Authorization', 'Bearer ' + UserInfo.getSessionId());
req.setBody(JSON.serialize(new Map<String, Object>{
    'name' => 'Astound B2B Storefront',
    'templateName' => 'Reorder Portal',
    'urlPathPrefix' => 'astoundb2b'
}));

HttpResponse res = new Http().send(req);
System.debug('Create Site Status: ' + res.getStatusCode());
System.debug('Create Site Body: ' + res.getBody());
