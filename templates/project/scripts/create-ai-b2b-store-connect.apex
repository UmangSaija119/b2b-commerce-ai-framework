// Attempt Commerce Management API store creation (may provision Experience site).
String storeName = 'AI B2B';
String baseUrl = URL.getOrgDomainUrl().toExternalForm();
String endpoint = baseUrl + '/services/data/v62.0/commerce/management/webstores';

HttpRequest req = new HttpRequest();
req.setEndpoint(endpoint);
req.setMethod('POST');
req.setHeader('Content-Type', 'application/json');
req.setHeader('Authorization', 'Bearer ' + UserInfo.getSessionId());
req.setTimeout(120000);
req.setBody(
    '{"name":"' +
    String.escapeSingleQuotes(storeName) +
    '","type":"B2B","adminEmail":"' +
    String.escapeSingleQuotes(UserInfo.getUserEmail()) +
    '","description":"AI B2B store"}'
);

HttpResponse res = new Http().send(req);
System.debug('STATUS: ' + res.getStatusCode());
System.debug('BODY: ' + res.getBody());
