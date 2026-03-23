String baseUrl = URL.getOrgDomainUrl().toExternalForm();
HttpRequest req = new HttpRequest();
req.setEndpoint(baseUrl + '/services/data/v62.0/commerce/management/webstores');
req.setMethod('POST');
req.setHeader('Content-Type', 'application/json');
req.setHeader('Authorization', 'Bearer ' + UserInfo.getSessionId());
req.setTimeout(120000);
req.setBody(
    '{"name":"AI B2B","type":"B2B","adminEmail":"' +
    String.escapeSingleQuotes(UserInfo.getUserEmail()) +
    '","description":"Framework store"}'
);
HttpResponse res = new Http().send(req);
System.debug(String.valueOf(res.getStatusCode()) + ' ' + res.getBody().left(500));
