# Tax Engines Reference

## sfdc_checkout.CartTaxCalculations Interface

Every custom tax calculator implements this interface:

```apex
global class MyTaxCalculator implements sfdc_checkout.CartTaxCalculations {
    global sfdc_checkout.IntegrationStatus startCartProcessAsync(
        sfdc_checkout.IntegrationInfo jobInfo,
        Id cartId
    ) {
        sfdc_checkout.IntegrationStatus integStatus = new sfdc_checkout.IntegrationStatus();
        try {
            // 1. Delete existing CartTax records for this cart
            // 2. Query CartItems with addresses from CartDeliveryGroup
            // 3. Check tax-exempt status on the buyer Account
            // 4. Calculate tax (internally or via external engine)
            // 5. Insert CartTax records per item per jurisdiction
            integStatus.status = sfdc_checkout.IntegrationStatus.Status.SUCCESS;
        } catch (Exception e) {
            return buildErrorStatus(integStatus, cartId,
                'Tax Calculation Error', e.getMessage());
        }
        return integStatus;
    }
}
```

### Lifecycle Within the Calculator

1. **Clean up** – Delete existing `CartTax` records for the cart's items.
2. **Query** – Fetch `CartItem` records with the ship-to address from
   `CartDeliveryGroup` and product tax codes.
3. **Check exemptions** – Skip tax for exempt buyers.
4. **Calculate** – Call tax engine API or apply internal rates.
5. **Insert** – Create `CartTax` records for each taxable item.

## Avalara AvaTax Integration

### Prerequisites

- Avalara AvaTax account with REST API access
- Named Credential `Avalara_API` pointing to `https://rest.avatax.com/api/v2`
  (production) or `https://sandbox-rest.avatax.com/api/v2` (sandbox)
- Authentication: Basic Auth (account ID : license key) stored in Named Credential
- Tax codes assigned to products via a custom field `Tax_Code__c` on `Product2`

### Step-by-Step Implementation

```apex
global class AvalaraTaxCalculator implements sfdc_checkout.CartTaxCalculations {

    global sfdc_checkout.IntegrationStatus startCartProcessAsync(
        sfdc_checkout.IntegrationInfo jobInfo,
        Id cartId
    ) {
        sfdc_checkout.IntegrationStatus integStatus = new sfdc_checkout.IntegrationStatus();

        try {
            WebCart cart = [
                SELECT Id, AccountId, Account.Tax_Exempt__c,
                       Account.Tax_Exemption_Number__c
                FROM WebCart
                WHERE Id = :cartId
                WITH SECURITY_ENFORCED
            ];

            if (cart.Account.Tax_Exempt__c == true) {
                clearExistingTax(cartId);
                integStatus.status = sfdc_checkout.IntegrationStatus.Status.SUCCESS;
                return integStatus;
            }

            List<CartItem> items = [
                SELECT Id, Quantity, TotalPrice, Product2Id,
                       Product2.Tax_Code__c, Product2.Name,
                       CartDeliveryGroupId
                FROM CartItem
                WHERE CartId = :cartId AND Type = 'Product'
                WITH SECURITY_ENFORCED
            ];

            Map<Id, CartDeliveryGroup> groups = new Map<Id, CartDeliveryGroup>([
                SELECT Id, DeliverToStreet, DeliverToCity, DeliverToState,
                       DeliverToPostalCode, DeliverToCountry
                FROM CartDeliveryGroup
                WHERE CartId = :cartId
                WITH SECURITY_ENFORCED
            ]);

            clearExistingTax(cartId);

            Map<String, Object> taxRequest = buildAvalaraRequest(
                cart, items, groups
            );
            Map<String, Object> taxResponse = callAvalara(taxRequest);
            List<CartTax> taxRecords = parseAvalaraResponse(taxResponse, items);

            insert Security.stripInaccessible(AccessType.CREATABLE, taxRecords)
                .getRecords();

            integStatus.status = sfdc_checkout.IntegrationStatus.Status.SUCCESS;
        } catch (Exception e) {
            return buildErrorStatus(integStatus, cartId,
                'Tax Calculation Error', e.getMessage());
        }

        return integStatus;
    }

    private Map<String, Object> buildAvalaraRequest(
        WebCart cart,
        List<CartItem> items,
        Map<Id, CartDeliveryGroup> groups
    ) {
        List<Object> lines = new List<Object>();
        Integer lineNum = 1;
        for (CartItem ci : items) {
            CartDeliveryGroup cdg = groups.get(ci.CartDeliveryGroupId);
            lines.add(new Map<String, Object>{
                'number' => String.valueOf(lineNum++),
                'quantity' => ci.Quantity,
                'amount' => ci.TotalPrice,
                'taxCode' => ci.Product2.Tax_Code__c != null
                    ? ci.Product2.Tax_Code__c : 'P0000000',
                'itemCode' => ci.Product2Id,
                'description' => ci.Product2.Name,
                'addresses' => new Map<String, Object>{
                    'shipTo' => new Map<String, Object>{
                        'line1' => cdg.DeliverToStreet,
                        'city' => cdg.DeliverToCity,
                        'region' => cdg.DeliverToState,
                        'postalCode' => cdg.DeliverToPostalCode,
                        'country' => cdg.DeliverToCountry
                    }
                }
            });
        }

        return new Map<String, Object>{
            'type' => 'SalesOrder',
            'companyCode' => 'DEFAULT',
            'date' => String.valueOf(Date.today()),
            'customerCode' => cart.AccountId,
            'commit' => false,
            'lines' => lines
        };
    }

    private Map<String, Object> callAvalara(Map<String, Object> requestBody) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:Avalara_API/transactions/create');
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setTimeout(15000);
        req.setBody(JSON.serialize(requestBody));

        HttpResponse res = new Http().send(req);
        if (res.getStatusCode() != 200 && res.getStatusCode() != 201) {
            throw new CalloutException('Avalara API error '
                + res.getStatusCode() + ': ' + res.getBody());
        }
        return (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
    }

    private List<CartTax> parseAvalaraResponse(
        Map<String, Object> response,
        List<CartItem> items
    ) {
        List<CartTax> taxes = new List<CartTax>();
        List<Object> lines = (List<Object>) response.get('lines');

        for (Integer i = 0; i < lines.size(); i++) {
            Map<String, Object> line = (Map<String, Object>) lines[i];
            List<Object> details = (List<Object>) line.get('details');

            for (Object d : details) {
                Map<String, Object> detail = (Map<String, Object>) d;
                taxes.add(new CartTax(
                    CartItemId = items[i].Id,
                    Amount = Decimal.valueOf(
                        String.valueOf(detail.get('tax'))),
                    TaxRate = Decimal.valueOf(
                        String.valueOf(detail.get('rate'))),
                    Name = (String) detail.get('taxName'),
                    TaxType = 'Actual',
                    TaxCalculationDate = Date.today()
                ));
            }
        }
        return taxes;
    }

    private void clearExistingTax(Id cartId) {
        delete [
            SELECT Id FROM CartTax
            WHERE CartItemId IN (
                SELECT Id FROM CartItem WHERE CartId = :cartId
            )
        ];
    }

    private sfdc_checkout.IntegrationStatus buildErrorStatus(
        sfdc_checkout.IntegrationStatus integStatus, Id cartId,
        String title, String message
    ) {
        CartValidationOutput cvo = new CartValidationOutput(
            CartId = cartId,
            Name = title,
            Message = message,
            Type = 'Error',
            Level = 'Error'
        );
        insert cvo;
        integStatus.status = sfdc_checkout.IntegrationStatus.Status.FAILED;
        return integStatus;
    }
}
```

### Avalara Address Validation

Validate ship-to addresses before tax calculation to avoid lookup failures:

```apex
private Boolean validateAddress(CartDeliveryGroup cdg) {
    HttpRequest req = new HttpRequest();
    req.setEndpoint('callout:Avalara_API/addresses/resolve');
    req.setMethod('POST');
    req.setHeader('Content-Type', 'application/json');
    req.setBody(JSON.serialize(new Map<String, Object>{
        'line1' => cdg.DeliverToStreet,
        'city' => cdg.DeliverToCity,
        'region' => cdg.DeliverToState,
        'postalCode' => cdg.DeliverToPostalCode,
        'country' => cdg.DeliverToCountry
    }));

    HttpResponse res = new Http().send(req);
    Map<String, Object> result =
        (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
    List<Object> messages = (List<Object>) result.get('messages');
    return messages == null || messages.isEmpty();
}
```

## Vertex O Series Integration

### Prerequisites

- Vertex O Series cloud account
- Named Credential `Vertex_API` pointing to Vertex REST endpoint
- Authentication: OAuth 2.0 or Basic Auth per Vertex configuration
- Product tax class mappings in Custom Metadata or on `Product2`

### Integration Pattern

```apex
global class VertexTaxCalculator implements sfdc_checkout.CartTaxCalculations {

    global sfdc_checkout.IntegrationStatus startCartProcessAsync(
        sfdc_checkout.IntegrationInfo jobInfo,
        Id cartId
    ) {
        sfdc_checkout.IntegrationStatus integStatus = new sfdc_checkout.IntegrationStatus();

        try {
            WebCart cart = [
                SELECT Id, AccountId, Account.Tax_Exempt__c,
                       Account.BillingStreet, Account.BillingCity,
                       Account.BillingState, Account.BillingPostalCode,
                       Account.BillingCountry
                FROM WebCart WHERE Id = :cartId
                WITH SECURITY_ENFORCED
            ];

            if (cart.Account.Tax_Exempt__c == true) {
                clearExistingTax(cartId);
                integStatus.status = sfdc_checkout.IntegrationStatus.Status.SUCCESS;
                return integStatus;
            }

            List<CartItem> items = [
                SELECT Id, Quantity, TotalPrice, Product2Id,
                       Product2.Tax_Code__c, CartDeliveryGroupId
                FROM CartItem
                WHERE CartId = :cartId AND Type = 'Product'
                WITH SECURITY_ENFORCED
            ];

            Map<Id, CartDeliveryGroup> groups = new Map<Id, CartDeliveryGroup>([
                SELECT Id, DeliverToStreet, DeliverToCity, DeliverToState,
                       DeliverToPostalCode, DeliverToCountry
                FROM CartDeliveryGroup
                WHERE CartId = :cartId
                WITH SECURITY_ENFORCED
            ]);

            clearExistingTax(cartId);

            String requestXml = buildVertexRequest(cart, items, groups);
            String responseXml = callVertex(requestXml);
            List<CartTax> taxRecords = parseVertexResponse(responseXml, items);

            insert Security.stripInaccessible(AccessType.CREATABLE, taxRecords)
                .getRecords();

            integStatus.status = sfdc_checkout.IntegrationStatus.Status.SUCCESS;
        } catch (Exception e) {
            return buildErrorStatus(integStatus, cartId,
                'Tax Calculation Error', e.getMessage());
        }
        return integStatus;
    }

    private String callVertex(String requestBody) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:Vertex_API/tax/calculate');
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setTimeout(15000);
        req.setBody(requestBody);

        HttpResponse res = new Http().send(req);
        if (res.getStatusCode() != 200) {
            throw new CalloutException('Vertex API error '
                + res.getStatusCode() + ': ' + res.getBody());
        }
        return res.getBody();
    }

    // buildVertexRequest and parseVertexResponse follow the same
    // pattern as the Avalara calculator — map CartItems to Vertex line
    // items with addresses, parse jurisdiction-level tax results into
    // CartTax records.

    private void clearExistingTax(Id cartId) {
        delete [
            SELECT Id FROM CartTax
            WHERE CartItemId IN (
                SELECT Id FROM CartItem WHERE CartId = :cartId
            )
        ];
    }

    private sfdc_checkout.IntegrationStatus buildErrorStatus(
        sfdc_checkout.IntegrationStatus integStatus, Id cartId,
        String title, String message
    ) {
        CartValidationOutput cvo = new CartValidationOutput(
            CartId = cartId, Name = title, Message = message,
            Type = 'Error', Level = 'Error'
        );
        insert cvo;
        integStatus.status = sfdc_checkout.IntegrationStatus.Status.FAILED;
        return integStatus;
    }
}
```

### Avalara vs Vertex Comparison

| Aspect | Avalara AvaTax | Vertex O Series |
|---|---|---|
| API format | REST / JSON | REST or SOAP / XML or JSON |
| Address validation | Built-in `/addresses/resolve` | Separate address cleansing module |
| Tax content updates | Automatic (cloud) | Automatic (cloud) or on-premise |
| Exemption handling | Exemption certificate management (CertCapture) | Exemption certificate management built-in |
| Reporting | AvaTax admin console | Vertex Returns module |
| Pricing model | Per-transaction | Per-transaction or enterprise license |

## Tax-Exempt Buyer Handling

### Data Model

Add custom fields to `Account`:

| Field | Type | Purpose |
|---|---|---|
| `Tax_Exempt__c` | Checkbox | Master exemption flag |
| `Tax_Exemption_Number__c` | Text | Exemption certificate number |
| `Tax_Exemption_Reason__c` | Picklist | Reason (Resale, Government, Non-Profit, etc.) |
| `Tax_Exemption_Expiry__c` | Date | Certificate expiration date |

### Exemption Check in Tax Calculator

```apex
private Boolean isTaxExempt(Id accountId) {
    Account acct = [
        SELECT Tax_Exempt__c, Tax_Exemption_Expiry__c
        FROM Account
        WHERE Id = :accountId
        WITH SECURITY_ENFORCED
    ];

    if (!acct.Tax_Exempt__c) {
        return false;
    }

    if (acct.Tax_Exemption_Expiry__c != null
        && acct.Tax_Exemption_Expiry__c < Date.today()) {
        return false;
    }

    return true;
}
```

When the buyer is exempt, skip the tax engine callout entirely and insert zero-amount
`CartTax` records (or no records) so checkout proceeds without error.

### Partial Exemptions

Some buyers are exempt in certain jurisdictions but not others. Pass the
exemption certificate to the tax engine and let it handle jurisdiction-level
exemptions:

```apex
// Add to Avalara request body
if (String.isNotBlank(cart.Account.Tax_Exemption_Number__c)) {
    requestBody.put('exemptionNo', cart.Account.Tax_Exemption_Number__c);
    requestBody.put('entityUseCode', cart.Account.Tax_Exemption_Reason__c);
}
```

## Tax Calculation by Jurisdiction

US tax is often split across multiple jurisdictions (state, county, city, district).
Create a separate `CartTax` record per jurisdiction per item:

```apex
// Example: item with $100 total, Texas address
List<CartTax> itemTaxes = new List<CartTax>{
    new CartTax(
        CartItemId = cartItemId,
        Name = 'TX State Tax',
        Amount = 6.25,
        TaxRate = 0.0625,
        TaxType = 'Actual',
        TaxCalculationDate = Date.today()
    ),
    new CartTax(
        CartItemId = cartItemId,
        Name = 'Harris County Tax',
        Amount = 1.00,
        TaxRate = 0.01,
        TaxType = 'Actual',
        TaxCalculationDate = Date.today()
    ),
    new CartTax(
        CartItemId = cartItemId,
        Name = 'Houston City Tax',
        Amount = 1.00,
        TaxRate = 0.01,
        TaxType = 'Actual',
        TaxCalculationDate = Date.today()
    )
};
```

The platform sums all `CartTax.Amount` values per `CartItem` into the cart's
`TotalTaxAmount`.

## Custom Tax Calculator (No External Engine)

For orgs that don't need a full tax engine, use Custom Metadata for rate tables:

```apex
// Custom Metadata Type: Tax_Rate__mdt
// Fields: State__c (Text), County__c (Text), Rate__c (Percent)

global class SimpleTaxCalculator implements sfdc_checkout.CartTaxCalculations {
    global sfdc_checkout.IntegrationStatus startCartProcessAsync(
        sfdc_checkout.IntegrationInfo jobInfo,
        Id cartId
    ) {
        sfdc_checkout.IntegrationStatus integStatus = new sfdc_checkout.IntegrationStatus();

        clearExistingTax(cartId);

        List<CartItem> items = [
            SELECT Id, TotalPrice, CartDeliveryGroupId
            FROM CartItem
            WHERE CartId = :cartId AND Type = 'Product'
            WITH SECURITY_ENFORCED
        ];

        Map<Id, CartDeliveryGroup> groups = new Map<Id, CartDeliveryGroup>([
            SELECT Id, DeliverToState, DeliverToCity
            FROM CartDeliveryGroup
            WHERE CartId = :cartId
            WITH SECURITY_ENFORCED
        ]);

        Map<String, Tax_Rate__mdt> rates = new Map<String, Tax_Rate__mdt>();
        for (Tax_Rate__mdt tr : Tax_Rate__mdt.getAll().values()) {
            rates.put(tr.State__c.toUpperCase(), tr);
        }

        List<CartTax> taxes = new List<CartTax>();
        for (CartItem ci : items) {
            CartDeliveryGroup cdg = groups.get(ci.CartDeliveryGroupId);
            Tax_Rate__mdt rate = rates.get(
                cdg.DeliverToState != null ? cdg.DeliverToState.toUpperCase() : ''
            );
            if (rate != null && ci.TotalPrice != null) {
                Decimal taxAmount = (ci.TotalPrice * rate.Rate__c / 100)
                    .setScale(2, RoundingMode.HALF_UP);
                taxes.add(new CartTax(
                    CartItemId = ci.Id,
                    Name = rate.State__c + ' Sales Tax',
                    Amount = taxAmount,
                    TaxRate = rate.Rate__c / 100,
                    TaxType = 'Estimated',
                    TaxCalculationDate = Date.today()
                ));
            }
        }

        if (!taxes.isEmpty()) {
            insert Security.stripInaccessible(AccessType.CREATABLE, taxes)
                .getRecords();
        }

        integStatus.status = sfdc_checkout.IntegrationStatus.Status.SUCCESS;
        return integStatus;
    }

    private void clearExistingTax(Id cartId) {
        delete [
            SELECT Id FROM CartTax
            WHERE CartItemId IN (
                SELECT Id FROM CartItem WHERE CartId = :cartId
            )
        ];
    }
}
```

## Tax Rounding Rules and Precision

Tax engines return amounts with varying precision. Apply consistent rounding:

```apex
// Salesforce Currency fields support up to 2 decimal places by default
Decimal taxAmount = (lineAmount * taxRate).setScale(2, RoundingMode.HALF_UP);
```

| Rounding Method | When to Use |
|---|---|
| `HALF_UP` | Default; rounds 0.005 → 0.01 (most common for tax) |
| `HALF_EVEN` | Banker's rounding; minimizes cumulative bias on large volumes |
| `CEILING` | When regulations require rounding up |

When calculating tax on multiple items, round each line item individually rather
than rounding the sum — this matches how tax engines and most regulations work.

## Tax Document Generation and Storage

After order creation, commit the tax transaction in the engine for audit purposes:

```apex
// Avalara: commit the transaction
public static void commitTransaction(String transactionCode) {
    HttpRequest req = new HttpRequest();
    req.setEndpoint('callout:Avalara_API/transactions/'
        + transactionCode + '/commit');
    req.setMethod('POST');
    req.setHeader('Content-Type', 'application/json');
    req.setBody('{"commit": true}');

    HttpResponse res = new Http().send(req);
    if (res.getStatusCode() != 200) {
        System.debug(LoggingLevel.ERROR,
            'Failed to commit tax transaction: ' + res.getBody());
    }
}
```

Store the external transaction reference on the Order for reconciliation:

| Field | Object | Purpose |
|---|---|---|
| `Tax_Transaction_Id__c` | `Order` | Avalara/Vertex transaction code |
| `Tax_Document_Date__c` | `Order` | Date the tax document was created |
| `Tax_Committed__c` | `Order` | Whether the transaction has been committed |

## Nexus Configuration

Tax nexus determines where your business has tax collection obligations.
Configure nexus in the tax engine admin console — not in Salesforce.

Key considerations:
- **Physical nexus** – Warehouse, office, or employee presence in a state
- **Economic nexus** – Exceeding revenue or transaction thresholds (varies by state)
- **Marketplace nexus** – Selling through third-party marketplaces
- Avalara: **Settings → Where You Collect Tax** in the AvaTax admin portal
- Vertex: **Tax Configuration → Registrations** in the Vertex admin

Ensure nexus settings align between the tax engine and your business's actual
obligations. Incorrect nexus configuration results in under- or over-collection.

## Tax Reporting and Audit Trail

### SOQL for Tax Audit

```apex
List<CartTax> auditTrail = [
    SELECT Id, CartItemId, CartItem.Product2.Name,
           Amount, TaxRate, Name, TaxType, TaxCalculationDate,
           CartItem.CartId, CartItem.WebCart.AccountId
    FROM CartTax
    WHERE CartItem.CartId = :cartId
    WITH SECURITY_ENFORCED
    ORDER BY CartItemId, Name
];
```

### Order-Level Tax Summary

```apex
AggregateResult[] taxSummary = [
    SELECT SUM(Amount) totalTax
    FROM CartTax
    WHERE CartItem.CartId = :cartId
    WITH SECURITY_ENFORCED
];
```

For regulatory reporting, export tax data periodically via:
- **Avalara** – AvaTax Returns automated filing
- **Vertex** – Vertex Returns module
- **Custom** – Scheduled Apex batch exporting `CartTax` / `OrderItem` data to
  external reporting systems

## Error Handling for Tax Engine Failures

### Graceful Fallback

```apex
private List<CartTax> calculateTaxWithFallback(
    List<CartItem> items,
    Map<Id, CartDeliveryGroup> groups,
    WebCart cart
) {
    try {
        return callExternalTaxEngine(items, groups, cart);
    } catch (CalloutException e) {
        System.debug(LoggingLevel.ERROR,
            'Tax engine unavailable: ' + e.getMessage());
        return calculateEstimatedTax(items, groups);
    }
}

private List<CartTax> calculateEstimatedTax(
    List<CartItem> items,
    Map<Id, CartDeliveryGroup> groups
) {
    Decimal fallbackRate = 0.08;
    List<CartTax> taxes = new List<CartTax>();
    for (CartItem ci : items) {
        taxes.add(new CartTax(
            CartItemId = ci.Id,
            Name = 'Estimated Sales Tax',
            Amount = (ci.TotalPrice * fallbackRate)
                .setScale(2, RoundingMode.HALF_UP),
            TaxRate = fallbackRate,
            TaxType = 'Estimated',
            TaxCalculationDate = Date.today()
        ));
    }
    return taxes;
}
```

### Error Patterns

| Scenario | Handling |
|---|---|
| Tax engine timeout | Retry once; fall back to estimated rate on second failure |
| Invalid address | Return `CartValidationOutput` error prompting buyer to fix address |
| Unsupported country | Apply zero tax with `TaxType = 'Estimated'`; flag for manual review |
| Expired credentials | Log error; return `FAILED` status — do not proceed with incorrect tax |
| Rate limit exceeded | Queue retry via Platform Event or Queueable Apex |

Best practices:
- Set `TaxType = 'Estimated'` on fallback calculations so downstream processes
  know the amount is approximate
- Never block checkout entirely for tax failures unless regulations require it
- Log all tax engine errors for operations monitoring
- Set HTTP timeout to 15 s for tax engine callouts
- Use `CartValidationOutput` for errors the buyer can resolve (e.g. bad address)
