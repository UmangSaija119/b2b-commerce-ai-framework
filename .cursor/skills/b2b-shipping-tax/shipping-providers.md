# Shipping Providers Reference

## sfdc_checkout.CartShippingCharges Interface

Every custom shipping calculator implements this interface:

```apex
global class MyShippingCalculator implements sfdc_checkout.CartShippingCharges {
    global sfdc_checkout.IntegrationStatus startCartProcessAsync(
        sfdc_checkout.IntegrationInfo jobInfo,
        Id cartId
    ) {
        sfdc_checkout.IntegrationStatus integStatus = new sfdc_checkout.IntegrationStatus();
        try {
            // 1. Delete existing shipping methods for this cart
            // 2. Query CartDeliveryGroups and CartItems
            // 3. Calculate rates (flat, weight-based, or carrier API)
            // 4. Insert CartDeliveryGroupMethod records
            integStatus.status = sfdc_checkout.IntegrationStatus.Status.SUCCESS;
        } catch (Exception e) {
            return buildErrorStatus(integStatus, cartId,
                'Shipping Error', e.getMessage());
        }
        return integStatus;
    }
}
```

### Lifecycle Within the Calculator

1. **Clean up** – Delete any existing `CartDeliveryGroupMethod` records for the
   cart to prevent duplicates on recalculation.
2. **Query** – Fetch `CartDeliveryGroup` and `CartItem` records with product
   details needed for rate calculation.
3. **Calculate** – Determine shipping cost (internally or via external callout).
4. **Insert** – Create `CartDeliveryGroupMethod` records so the buyer can select
   a shipping option.

## Default Shipping Calculator (Flat Rate)

The simplest implementation provides fixed-price shipping options:

```apex
global class FlatRateShippingCalculator implements sfdc_checkout.CartShippingCharges {
    global sfdc_checkout.IntegrationStatus startCartProcessAsync(
        sfdc_checkout.IntegrationInfo jobInfo,
        Id cartId
    ) {
        sfdc_checkout.IntegrationStatus integStatus = new sfdc_checkout.IntegrationStatus();

        delete [
            SELECT Id FROM CartDeliveryGroupMethod
            WHERE CartDeliveryGroupId IN (
                SELECT Id FROM CartDeliveryGroup WHERE CartId = :cartId
            )
        ];

        List<CartDeliveryGroup> groups = [
            SELECT Id FROM CartDeliveryGroup
            WHERE CartId = :cartId
            WITH SECURITY_ENFORCED
        ];

        List<CartDeliveryGroupMethod> methods = new List<CartDeliveryGroupMethod>();
        for (CartDeliveryGroup cdg : groups) {
            methods.add(new CartDeliveryGroupMethod(
                CartDeliveryGroupId = cdg.Id,
                Name = 'Standard Ground (5-7 days)',
                ShippingFee = 9.99,
                Carrier = 'USPS',
                ClassOfService = 'Ground'
            ));
            methods.add(new CartDeliveryGroupMethod(
                CartDeliveryGroupId = cdg.Id,
                Name = 'Express (2-3 days)',
                ShippingFee = 19.99,
                Carrier = 'UPS',
                ClassOfService = '2nd Day Air'
            ));
            methods.add(new CartDeliveryGroupMethod(
                CartDeliveryGroupId = cdg.Id,
                Name = 'Overnight',
                ShippingFee = 39.99,
                Carrier = 'FedEx',
                ClassOfService = 'Priority Overnight'
            ));
        }
        insert Security.stripInaccessible(AccessType.CREATABLE, methods).getRecords();

        integStatus.status = sfdc_checkout.IntegrationStatus.Status.SUCCESS;
        return integStatus;
    }
}
```

## Weight-Based Shipping Calculation

Requires a custom `Weight__c` field on `Product2`:

```apex
global class WeightBasedShippingCalculator implements sfdc_checkout.CartShippingCharges {
    global sfdc_checkout.IntegrationStatus startCartProcessAsync(
        sfdc_checkout.IntegrationInfo jobInfo,
        Id cartId
    ) {
        sfdc_checkout.IntegrationStatus integStatus = new sfdc_checkout.IntegrationStatus();

        delete [
            SELECT Id FROM CartDeliveryGroupMethod
            WHERE CartDeliveryGroupId IN (
                SELECT Id FROM CartDeliveryGroup WHERE CartId = :cartId
            )
        ];

        Map<Id, Decimal> groupWeights = new Map<Id, Decimal>();

        List<CartItem> items = [
            SELECT Id, Quantity, CartDeliveryGroupId,
                   Product2.Weight__c
            FROM CartItem
            WHERE CartId = :cartId AND Type = 'Product'
            WITH SECURITY_ENFORCED
        ];

        for (CartItem ci : items) {
            Decimal weight = (ci.Product2.Weight__c != null ? ci.Product2.Weight__c : 1.0)
                             * ci.Quantity;
            Decimal existing = groupWeights.containsKey(ci.CartDeliveryGroupId)
                ? groupWeights.get(ci.CartDeliveryGroupId)
                : 0;
            groupWeights.put(ci.CartDeliveryGroupId, existing + weight);
        }

        List<CartDeliveryGroupMethod> methods = new List<CartDeliveryGroupMethod>();
        for (Id cdgId : groupWeights.keySet()) {
            Decimal totalWeight = groupWeights.get(cdgId);
            methods.add(new CartDeliveryGroupMethod(
                CartDeliveryGroupId = cdgId,
                Name = 'Ground (' + totalWeight.setScale(1) + ' lbs)',
                ShippingFee = calculateRateByWeight(totalWeight, 'Ground'),
                Carrier = 'UPS',
                ClassOfService = 'Ground'
            ));
            methods.add(new CartDeliveryGroupMethod(
                CartDeliveryGroupId = cdgId,
                Name = 'Express (' + totalWeight.setScale(1) + ' lbs)',
                ShippingFee = calculateRateByWeight(totalWeight, 'Express'),
                Carrier = 'UPS',
                ClassOfService = '2nd Day Air'
            ));
        }
        insert Security.stripInaccessible(AccessType.CREATABLE, methods).getRecords();

        integStatus.status = sfdc_checkout.IntegrationStatus.Status.SUCCESS;
        return integStatus;
    }

    private Decimal calculateRateByWeight(Decimal weightLbs, String serviceLevel) {
        // Weight tiers — customize via Custom Metadata for configurability
        Decimal baseRate = (serviceLevel == 'Express') ? 12.00 : 5.00;
        Decimal perLbRate = (serviceLevel == 'Express') ? 1.50 : 0.75;
        return baseRate + (weightLbs * perLbRate);
    }
}
```

## Zone-Based Shipping Logic

Use Custom Metadata to map postal code prefixes to shipping zones:

```apex
// Custom Metadata Type: Shipping_Zone__mdt
// Fields: Postal_Code_Prefix__c (Text), Zone__c (Text), Surcharge__c (Currency)

private Decimal getZoneSurcharge(String postalCode) {
    if (String.isBlank(postalCode) || postalCode.length() < 3) {
        return 0;
    }
    String prefix = postalCode.substring(0, 3);
    List<Shipping_Zone__mdt> zones = [
        SELECT Zone__c, Surcharge__c
        FROM Shipping_Zone__mdt
        WHERE Postal_Code_Prefix__c = :prefix
        LIMIT 1
    ];
    return zones.isEmpty() ? 0 : zones[0].Surcharge__c;
}
```

Apply the zone surcharge on top of a base rate inside your `startCartProcessAsync`
method by querying `CartDeliveryGroup.DeliverToPostalCode`.

## Free Shipping Threshold

Apply free shipping when the cart subtotal exceeds a configurable threshold:

```apex
private Decimal applyFreeShippingThreshold(Decimal shippingFee, Id cartId) {
    WebCart cart = [
        SELECT TotalProductAmount FROM WebCart
        WHERE Id = :cartId
        WITH SECURITY_ENFORCED
    ];

    // Threshold from Custom Metadata or Custom Setting
    Decimal threshold = ShippingConfig__mdt.getInstance('Default').Free_Shipping_Threshold__c;

    if (cart.TotalProductAmount >= threshold) {
        return 0;
    }
    return shippingFee;
}
```

Display the threshold to buyers in the cart UI so they know how close they are
to qualifying for free shipping.

## Carrier Integration (FedEx, UPS, DHL)

### Named Credential Setup

| Carrier | Auth Type | Endpoint |
|---|---|---|
| FedEx | OAuth 2.0 Client Credentials | `https://apis.fedex.com` |
| UPS | OAuth 2.0 Client Credentials | `https://onlinetools.ups.com/api` |
| DHL | Basic Auth | `https://express.api.dhl.com/mydhlapi` |

Create a Named Credential per carrier in **Setup → Named Credentials**. Store
client ID and secret in the credential — never in Apex code.

### Carrier Callout Pattern

```apex
global class CarrierShippingCalculator implements sfdc_checkout.CartShippingCharges {
    global sfdc_checkout.IntegrationStatus startCartProcessAsync(
        sfdc_checkout.IntegrationInfo jobInfo,
        Id cartId
    ) {
        sfdc_checkout.IntegrationStatus integStatus = new sfdc_checkout.IntegrationStatus();

        delete [
            SELECT Id FROM CartDeliveryGroupMethod
            WHERE CartDeliveryGroupId IN (
                SELECT Id FROM CartDeliveryGroup WHERE CartId = :cartId
            )
        ];

        List<CartDeliveryGroup> groups = [
            SELECT Id, DeliverToStreet, DeliverToCity, DeliverToState,
                   DeliverToPostalCode, DeliverToCountry
            FROM CartDeliveryGroup
            WHERE CartId = :cartId
            WITH SECURITY_ENFORCED
        ];

        Map<Id, Decimal> groupWeights = calculateGroupWeights(cartId);

        List<CartDeliveryGroupMethod> allMethods = new List<CartDeliveryGroupMethod>();
        for (CartDeliveryGroup cdg : groups) {
            Decimal weight = groupWeights.containsKey(cdg.Id)
                ? groupWeights.get(cdg.Id) : 1.0;
            List<ShippingRate> rates = fetchCarrierRates(cdg, weight);
            for (ShippingRate rate : rates) {
                allMethods.add(new CartDeliveryGroupMethod(
                    CartDeliveryGroupId = cdg.Id,
                    Name = rate.serviceName,
                    ShippingFee = rate.totalCharge,
                    Carrier = rate.carrier,
                    ClassOfService = rate.serviceCode,
                    ExternalProvider = rate.quoteId
                ));
            }
        }

        if (allMethods.isEmpty()) {
            return buildErrorStatus(integStatus, cartId,
                'No Shipping Rates', 'Carrier returned no available services.');
        }

        insert Security.stripInaccessible(AccessType.CREATABLE, allMethods).getRecords();
        integStatus.status = sfdc_checkout.IntegrationStatus.Status.SUCCESS;
        return integStatus;
    }

    private List<ShippingRate> fetchCarrierRates(CartDeliveryGroup cdg, Decimal weightLbs) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:FedEx_API/rate/v1/rates/quotes');
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setBody(buildRateRequestBody(cdg, weightLbs));

        HttpResponse res = new Http().send(req);
        if (res.getStatusCode() != 200) {
            throw new CalloutException('FedEx API returned ' + res.getStatusCode()
                + ': ' + res.getBody());
        }
        return parseRateResponse(res.getBody());
    }

    private String buildRateRequestBody(CartDeliveryGroup cdg, Decimal weightLbs) {
        Map<String, Object> body = new Map<String, Object>{
            'accountNumber' => new Map<String, Object>{ 'value' => '{from_credential}' },
            'requestedShipment' => new Map<String, Object>{
                'shipper' => new Map<String, Object>{
                    'address' => getWarehouseAddress()
                },
                'recipient' => new Map<String, Object>{
                    'address' => new Map<String, Object>{
                        'streetLines' => new List<String>{ cdg.DeliverToStreet },
                        'city' => cdg.DeliverToCity,
                        'stateOrProvinceCode' => cdg.DeliverToState,
                        'postalCode' => cdg.DeliverToPostalCode,
                        'countryCode' => cdg.DeliverToCountry
                    }
                },
                'requestedPackageLineItems' => new List<Object>{
                    new Map<String, Object>{
                        'weight' => new Map<String, Object>{
                            'units' => 'LB',
                            'value' => weightLbs
                        }
                    }
                }
            }
        };
        return JSON.serialize(body);
    }

    private List<ShippingRate> parseRateResponse(String responseBody) {
        List<ShippingRate> rates = new List<ShippingRate>();
        Map<String, Object> parsed = (Map<String, Object>) JSON.deserializeUntyped(responseBody);
        Map<String, Object> output = (Map<String, Object>) parsed.get('output');
        List<Object> rateDetails = (List<Object>) output.get('rateReplyDetails');

        for (Object detail : rateDetails) {
            Map<String, Object> rd = (Map<String, Object>) detail;
            String serviceType = (String) rd.get('serviceType');
            String serviceName = (String) rd.get('serviceName');
            List<Object> ratedShipments = (List<Object>) rd.get('ratedShipmentDetails');
            if (!ratedShipments.isEmpty()) {
                Map<String, Object> shipment = (Map<String, Object>) ratedShipments[0];
                Map<String, Object> totalCharge = (Map<String, Object>) shipment.get('totalNetCharge');
                rates.add(new ShippingRate(
                    'FedEx', serviceType, serviceName,
                    Decimal.valueOf(String.valueOf(totalCharge.get('amount')))
                ));
            }
        }
        return rates;
    }

    private Map<String, Object> getWarehouseAddress() {
        // Load from Custom Metadata or Custom Setting
        return new Map<String, Object>{
            'streetLines' => new List<String>{ '100 Warehouse Blvd' },
            'city' => 'Memphis',
            'stateOrProvinceCode' => 'TN',
            'postalCode' => '38118',
            'countryCode' => 'US'
        };
    }

    private Map<Id, Decimal> calculateGroupWeights(Id cartId) {
        Map<Id, Decimal> weights = new Map<Id, Decimal>();
        for (CartItem ci : [
            SELECT Quantity, CartDeliveryGroupId, Product2.Weight__c
            FROM CartItem
            WHERE CartId = :cartId AND Type = 'Product'
            WITH SECURITY_ENFORCED
        ]) {
            Decimal w = (ci.Product2.Weight__c != null ? ci.Product2.Weight__c : 1.0)
                        * ci.Quantity;
            Decimal existing = weights.containsKey(ci.CartDeliveryGroupId)
                ? weights.get(ci.CartDeliveryGroupId) : 0;
            weights.put(ci.CartDeliveryGroupId, existing + w);
        }
        return weights;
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

public class ShippingRate {
    public String carrier;
    public String serviceCode;
    public String serviceName;
    public Decimal totalCharge;
    public String quoteId;

    public ShippingRate(String carrier, String serviceCode,
                        String serviceName, Decimal totalCharge) {
        this.carrier = carrier;
        this.serviceCode = serviceCode;
        this.serviceName = serviceName;
        this.totalCharge = totalCharge;
        this.quoteId = serviceCode + '-' + String.valueOf(Datetime.now().getTime());
    }
}
```

## Real-Time Rate Shopping vs Predefined Rates

| Aspect | Real-Time Rates | Predefined Rates |
|---|---|---|
| Accuracy | Exact carrier pricing | Approximation or margin-padded |
| Speed | Adds 1-3 s latency per carrier callout | Instant — no external call |
| Reliability | Depends on carrier API uptime | Always available |
| Maintenance | Minimal — rates auto-update | Must update rates manually |
| Callout limits | Consumes callout governor limits | No callouts |
| Best for | Customer-facing stores needing accurate quotes | Internal/wholesale where rates are contractual |

**Hybrid approach**: Cache carrier rates in a custom object (`Cached_Shipping_Rate__c`)
with a TTL. Serve cached rates when fresh; fall back to real-time callout when stale.

## Multiple Shipping Addresses (CartDeliveryGroup)

B2B buyers often ship line items to different locations. Each distinct shipping
address is represented as a separate `CartDeliveryGroup`:

```apex
// Split cart into groups by delivery address
// Each CartItem.CartDeliveryGroupId links to its destination

List<CartDeliveryGroup> groups = [
    SELECT Id, DeliverToCity, DeliverToState, DeliverToPostalCode,
           (SELECT Id, Product2Id, Quantity FROM CartItems WHERE Type = 'Product')
    FROM CartDeliveryGroup
    WHERE CartId = :cartId
    WITH SECURITY_ENFORCED
];

// Calculate shipping per group independently
for (CartDeliveryGroup cdg : groups) {
    Decimal groupWeight = 0;
    for (CartItem ci : cdg.CartItems) {
        groupWeight += ci.Quantity; // simplified; use product weight
    }
    // Insert CartDeliveryGroupMethod for each group
}
```

Each `CartDeliveryGroup` gets its own set of `CartDeliveryGroupMethod` options.
The buyer selects a shipping method per delivery group independently.

## Shipping Method Display in Checkout LWC

Display available methods using the standard `commerce_checkout-delivery-method`
component, or build a custom LWC:

```javascript
// shippingMethodSelector.js
import { LightningElement, api, wire } from 'lwc';
import getShippingMethods from
    '@salesforce/apex/ShippingMethodController.getShippingMethods';

export default class ShippingMethodSelector extends LightningElement {
    @api cartId;
    @api deliveryGroupId;
    methods = [];
    selectedMethodId;

    @wire(getShippingMethods, {
        cartId: '$cartId',
        deliveryGroupId: '$deliveryGroupId'
    })
    handleMethods({ data, error }) {
        if (data) {
            this.methods = data.map(m => ({
                ...m,
                formattedFee: '$' + Number(m.ShippingFee).toFixed(2),
                isSelected: m.Id === this.selectedMethodId
            }));
        }
    }

    handleSelect(event) {
        this.selectedMethodId = event.currentTarget.dataset.id;
        this.dispatchEvent(new CustomEvent('methodselect', {
            detail: { methodId: this.selectedMethodId }
        }));
    }
}
```

```html
<!-- shippingMethodSelector.html -->
<template>
    <div class="slds-card">
        <h3 class="slds-text-heading_small slds-p-around_medium">
            Select Shipping Method
        </h3>
        <template for:each={methods} for:item="method">
            <div key={method.Id}
                 class="slds-p-around_small slds-border_bottom"
                 data-id={method.Id}
                 onclick={handleSelect}>
                <lightning-input
                    type="radio"
                    label={method.Name}
                    name="shippingMethod"
                    value={method.Id}
                    checked={method.isSelected}>
                </lightning-input>
                <span class="slds-float_right">{method.formattedFee}</span>
                <span class="slds-text-body_small slds-text-color_weak">
                    {method.Carrier} — {method.ClassOfService}
                </span>
            </div>
        </template>
    </div>
</template>
```

## Error Handling for Carrier API Failures

Graceful degradation when carrier APIs are unavailable:

```apex
private List<ShippingRate> fetchRatesWithFallback(
    CartDeliveryGroup cdg, Decimal weightLbs
) {
    try {
        return fetchCarrierRates(cdg, weightLbs);
    } catch (CalloutException e) {
        System.debug(LoggingLevel.ERROR,
            'Carrier API failed: ' + e.getMessage());
        return getFallbackRates(weightLbs);
    }
}

private List<ShippingRate> getFallbackRates(Decimal weightLbs) {
    Decimal baseRate = 5.00 + (weightLbs * 0.75);
    return new List<ShippingRate>{
        new ShippingRate('Default', 'GROUND', 'Standard Shipping (estimated)',
                         baseRate),
        new ShippingRate('Default', 'EXPRESS', 'Express Shipping (estimated)',
                         baseRate * 2.5)
    };
}
```

Best practices for resilience:
- Always provide fallback rates so checkout is never blocked
- Log carrier failures for monitoring but do not expose raw errors to buyers
- Set reasonable HTTP timeouts (10 s) on carrier callouts
- Implement circuit-breaker logic if a carrier has repeated failures
- Use `CartValidationOutput` only for fatal errors that should stop checkout
