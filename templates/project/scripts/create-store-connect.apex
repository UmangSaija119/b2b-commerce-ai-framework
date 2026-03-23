// Try creating via Connect API - list available community templates first
HttpRequest req = new HttpRequest();
req.setEndpoint(URL.getOrgDomainUrl().toExternalForm() + '/services/data/v62.0/connect/communities/templates');
req.setMethod('GET');
req.setHeader('Authorization', 'Bearer ' + UserInfo.getSessionId());

HttpResponse res = new Http().send(req);
System.debug('Templates Status: ' + res.getStatusCode());
System.debug('Templates: ' + res.getBody());
