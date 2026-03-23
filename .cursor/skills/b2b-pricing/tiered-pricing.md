# Tiered Pricing, Volume Discounts & Custom Calculators

## Quantity-Based Tiered Pricing

Salesforce B2B Commerce does not provide a native tiered-pricing object. The standard approach is to implement tiered pricing through a **custom pricing calculator** that extends the checkout cart calculation.

### Tier Definition via Custom Metadata

Create a Custom Metadata Type to store tier definitions:

**Object**: `PricingTier__mdt`

| Field | Type | Description |
|---|---|---|
| `Product__c` | Text(18) | Product2 Id or SKU |
| `MinQuantity__c` | Number | Lower bound (inclusive) |
| `MaxQuantity__c` | Number | Upper bound (inclusive, null = unlimited) |
| `UnitPrice__c` | Currency | Price at this tier |
| `DiscountPercent__c` | Percent | Alternative: percentage off list price |
| `PriceBook__c` | Text(18) | Optional: scope tier to a specific price book |

### Example Tier Data

| Product SKU | Min Qty | Max Qty | Unit Price |
|---|---|---|---|
| WIDGET-100 | 1 | 9 | $50.00 |
| WIDGET-100 | 10 | 49 | $45.00 |
| WIDGET-100 | 50 | 99 | $40.00 |
| WIDGET-100 | 100 | null | $35.00 |

### Query Tiers at Runtime

```apex
public static Decimal getTieredPrice(String sku, Integer quantity) {
    List<PricingTier__mdt> tiers = [
        SELECT MinQuantity__c, MaxQuantity__c, UnitPrice__c
        FROM PricingTier__mdt
        WHERE Product__c = :sku
        ORDER BY MinQuantity__c ASC
    ];

    Decimal price = null;
    for (PricingTier__mdt tier : tiers) {
        if (quantity >= tier.MinQuantity__c
            && (tier.MaxQuantity__c == null || quantity <= tier.MaxQuantity__c)) {
            price = tier.UnitPrice__c;
            break;
        }
    }
    return price;
}
```

## Volume Discount Schedules

For percentage-based discounts that layer on top of list price:

### Custom Object: `VolumeDiscount__c`

| Field | Type |
|---|---|
| `Product__c` | Lookup(Product2) |
| `MinQuantity__c` | Number |
| `MaxQuantity__c` | Number |
| `DiscountPercent__c` | Percent |
| `BuyerGroup__c` | Lookup(BuyerGroup) — optional |

### Apply Volume Discount

```apex
public static Decimal applyVolumeDiscount(
    Id productId,
    Integer quantity,
    Decimal listPrice,
    Id buyerGroupId
) {
    List<VolumeDiscount__c> discounts = [
        SELECT MinQuantity__c, MaxQuantity__c, DiscountPercent__c
        FROM VolumeDiscount__c
        WHERE Product__c = :productId
          AND (BuyerGroup__c = :buyerGroupId OR BuyerGroup__c = null)
          AND MinQuantity__c <= :quantity
          AND (MaxQuantity__c >= :quantity OR MaxQuantity__c = null)
        WITH SECURITY_ENFORCED
        ORDER BY DiscountPercent__c DESC
        LIMIT 1
    ];

    if (!discounts.isEmpty()) {
        Decimal pct = discounts[0].DiscountPercent__c / 100;
        return (listPrice * (1 - pct)).setScale(2);
    }
    return listPrice;
}
```

## Contract-Specific Pricing

### Approach 1: Dedicated Contract Price Book

Create one price book per contract, assign via `BuyerGroupPricebook`:

```apex
Pricebook2 contractPB = new Pricebook2(
    Name     = 'Contract-2026-ACME',
    IsActive = true
);
insert contractPB;

PricebookEntry cpe = new PricebookEntry(
    Pricebook2Id = contractPB.Id,
    Product2Id   = productId,
    UnitPrice    = 72.50,
    IsActive     = true
);
insert cpe;

BuyerGroupPricebook bgpb = new BuyerGroupPricebook(
    BuyerGroupId = acmeBuyerGroupId,
    Pricebook2Id = contractPB.Id,
    IsActive     = true,
    Priority     = 1
);
insert bgpb;
```

### Approach 2: Custom Object for Negotiated Prices

**Object**: `NegotiatedPrice__c`

| Field | Type |
|---|---|
| `Account__c` | Lookup(Account) |
| `Product__c` | Lookup(Product2) |
| `NegotiatedUnitPrice__c` | Currency |
| `ContractStartDate__c` | Date |
| `ContractEndDate__c` | Date |
| `IsActive__c` | Checkbox |

```apex
public static Decimal getNegotiatedPrice(Id accountId, Id productId) {
    List<NegotiatedPrice__c> prices = [
        SELECT NegotiatedUnitPrice__c
        FROM NegotiatedPrice__c
        WHERE Account__c = :accountId
          AND Product__c = :productId
          AND IsActive__c = true
          AND ContractStartDate__c <= TODAY
          AND ContractEndDate__c >= TODAY
        WITH SECURITY_ENFORCED
        ORDER BY NegotiatedUnitPrice__c ASC
        LIMIT 1
    ];
    return prices.isEmpty() ? null : prices[0].NegotiatedUnitPrice__c;
}
```

## Custom Pricing Calculator

### Commerce Extension Interface (API 59.0+)

The modern approach uses the **Commerce Extension** framework. Register a pricing calculator that the checkout flow invokes.

```apex
global class B2BTieredPricingCalculator extends commerce.PricingCartCalculator {

    global override commerce.PricingResponse calculatePricing(
        commerce.PricingRequest request
    ) {
        commerce.PricingResponse response = new commerce.PricingResponse();
        String cartId = request.getCartId();

        List<CartItem> items = [
            SELECT Id, Product2Id, Product2.StockKeepingUnit,
                   Quantity, ListPrice, SalesPrice, Type
            FROM CartItem
            WHERE CartId = :cartId AND Type = 'Product'
            WITH SECURITY_ENFORCED
        ];

        for (CartItem item : items) {
            Decimal tieredPrice = getTieredPrice(
                item.Product2.StockKeepingUnit,
                Integer.valueOf(item.Quantity)
            );

            commerce.PricingResponseItem responseItem =
                new commerce.PricingResponseItem(item.Id);

            if (tieredPrice != null) {
                responseItem.setListPrice(item.ListPrice);
                responseItem.setSalesPrice(tieredPrice);
            } else {
                responseItem.setListPrice(item.ListPrice);
                responseItem.setSalesPrice(item.ListPrice);
            }

            response.addPricingResponseItem(responseItem);
        }

        return response;
    }

    private Decimal getTieredPrice(String sku, Integer quantity) {
        List<PricingTier__mdt> tiers = [
            SELECT MinQuantity__c, MaxQuantity__c, UnitPrice__c
            FROM PricingTier__mdt
            WHERE Product__c = :sku
            ORDER BY MinQuantity__c ASC
        ];

        for (PricingTier__mdt tier : tiers) {
            if (quantity >= tier.MinQuantity__c
                && (tier.MaxQuantity__c == null || quantity <= tier.MaxQuantity__c)) {
                return tier.UnitPrice__c;
            }
        }
        return null;
    }
}
```

### Legacy Interface: sfdc_checkout.CartCalculatePricing

For orgs on older API versions or using the Aura-based B2B checkout:

```apex
global class B2BPricingCalculator implements sfdc_checkout.CartCalculatePricing {

    global sfdc_checkout.IntegrationStatus startCartProcessAsync(
        sfdc_checkout.IntegrationInfo jobInfo,
        Id cartId
    ) {
        sfdc_checkout.IntegrationStatus status = new sfdc_checkout.IntegrationStatus();

        try {
            List<CartItem> items = [
                SELECT Id, Product2Id, Product2.StockKeepingUnit,
                       Quantity, ListPrice, SalesPrice,
                       AdjustmentAmount, TotalPrice, Type
                FROM CartItem
                WHERE CartId = :cartId AND Type = 'Product'
                WITH SECURITY_ENFORCED
            ];

            List<CartItem> toUpdate = new List<CartItem>();

            for (CartItem item : items) {
                Decimal newPrice = resolvePrice(item);
                if (newPrice != null && newPrice != item.SalesPrice) {
                    item.SalesPrice = newPrice;
                    item.AdjustmentAmount = newPrice - item.ListPrice;
                    item.TotalPrice = newPrice * item.Quantity;
                    toUpdate.add(item);
                }
            }

            if (!toUpdate.isEmpty()) {
                SObjectAccessDecision decision = Security.stripInaccessible(
                    AccessType.UPDATABLE, toUpdate
                );
                update decision.getRecords();
            }

            status.status = sfdc_checkout.IntegrationStatus.Status.SUCCESS;
        } catch (Exception e) {
            status.status = sfdc_checkout.IntegrationStatus.Status.FAILED;
            status.errorMessage = e.getMessage();
        }

        return status;
    }

    private Decimal resolvePrice(CartItem item) {
        // priority: negotiated → tiered → list
        // Add your resolution logic here
        return item.ListPrice;
    }
}
```

### Register the Extension

In Setup, navigate to **Commerce** → **Stores** → your store → **Administration** → **Extensions** and register your Apex class as the **Pricing** extension.

Alternatively, use the `RegisteredExternalService` and `StoreIntegratedService` metadata:

```apex
RegisteredExternalService res = new RegisteredExternalService(
    DeveloperName    = 'B2BTieredPricing',
    MasterLabel      = 'B2B Tiered Pricing Calculator',
    ExternalServiceProviderId = apexClassId,
    ExternalServiceProviderType = 'PRICING'
);
insert res;

StoreIntegratedService sis = new StoreIntegratedService(
    ServiceProviderType = 'Pricing',
    StoreId             = webStoreId,
    Integration         = res.Id
);
insert sis;
```

## Price Adjustment Rules

Apply adjustments after base price resolution:

```apex
public class PriceAdjustmentEngine {

    public static Decimal applyAdjustments(
        Decimal basePrice,
        Id productId,
        Id accountId,
        Integer quantity
    ) {
        Decimal adjustedPrice = basePrice;

        // 1. Contract override
        Decimal negotiated = getNegotiatedPrice(accountId, productId);
        if (negotiated != null) {
            adjustedPrice = negotiated;
        }

        // 2. Volume discount (stacks on contract price)
        Id buyerGroupId = getBuyerGroupForAccount(accountId);
        if (buyerGroupId != null) {
            adjustedPrice = applyVolumeDiscount(
                productId, quantity, adjustedPrice, buyerGroupId
            );
        }

        // 3. Floor price check
        Decimal floorPrice = getFloorPrice(productId);
        if (floorPrice != null && adjustedPrice < floorPrice) {
            adjustedPrice = floorPrice;
        }

        return adjustedPrice;
    }

    private static Id getBuyerGroupForAccount(Id accountId) {
        List<BuyerGroupMember> members = [
            SELECT BuyerGroupId
            FROM BuyerGroupMember
            WHERE BuyerId = :accountId
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];
        return members.isEmpty() ? null : members[0].BuyerGroupId;
    }

    private static Decimal getFloorPrice(Id productId) {
        // implement floor price lookup from custom metadata or field
        return null;
    }
}
```

## ERP Pricing Integration

For real-time ERP price lookups during cart calculation:

```apex
global class ERPPricingCalculator extends commerce.PricingCartCalculator {

    global override commerce.PricingResponse calculatePricing(
        commerce.PricingRequest request
    ) {
        commerce.PricingResponse response = new commerce.PricingResponse();
        String cartId = request.getCartId();

        List<CartItem> items = [
            SELECT Id, Product2Id, Product2.StockKeepingUnit,
                   Quantity, ListPrice
            FROM CartItem
            WHERE CartId = :cartId AND Type = 'Product'
            WITH SECURITY_ENFORCED
        ];

        Map<String, Decimal> erpPrices = callERPForPrices(items);

        for (CartItem item : items) {
            String sku = item.Product2.StockKeepingUnit;
            commerce.PricingResponseItem ri =
                new commerce.PricingResponseItem(item.Id);

            Decimal erpPrice = erpPrices.get(sku);
            ri.setListPrice(item.ListPrice);
            ri.setSalesPrice(erpPrice != null ? erpPrice : item.ListPrice);

            response.addPricingResponseItem(ri);
        }

        return response;
    }

    private Map<String, Decimal> callERPForPrices(List<CartItem> items) {
        List<Map<String, Object>> lineItems = new List<Map<String, Object>>();
        for (CartItem item : items) {
            lineItems.add(new Map<String, Object>{
                'sku'      => item.Product2.StockKeepingUnit,
                'quantity' => item.Quantity
            });
        }

        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:ERP_Pricing_API/prices');
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setBody(JSON.serialize(new Map<String, Object>{
            'lineItems' => lineItems
        }));

        HttpResponse res = new Http().send(req);

        Map<String, Decimal> priceMap = new Map<String, Decimal>();
        if (res.getStatusCode() == 200) {
            Map<String, Object> body =
                (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
            List<Object> results = (List<Object>) body.get('prices');
            for (Object r : results) {
                Map<String, Object> row = (Map<String, Object>) r;
                priceMap.put(
                    (String) row.get('sku'),
                    (Decimal) row.get('unitPrice')
                );
            }
        }
        return priceMap;
    }
}
```

Use **Named Credentials** (`callout:ERP_Pricing_API`) for authentication. Never hardcode endpoints or credentials.

## Performance Considerations

| Concern | Mitigation |
|---|---|
| SOQL in loops | Bulk-query all tier / discount data before iterating cart items |
| External callouts | Batch all SKUs into a single ERP request; set timeout ≤ 10s |
| Governor limits | Cache PricingTier__mdt via `PricingTier__mdt.getAll()` (no SOQL cost) |
| Large carts (100+ items) | Process in chunks; avoid re-querying unchanged items |
| Concurrent pricing calls | Make pricing service stateless; avoid locking on shared records |
| Custom metadata caching | `getAll()` returns cached data — no SOQL, no governor impact |

### Caching Custom Metadata

```apex
private static Map<String, List<PricingTier__mdt>> tierCache;

public static List<PricingTier__mdt> getTiersForProduct(String sku) {
    if (tierCache == null) {
        tierCache = new Map<String, List<PricingTier__mdt>>();
        for (PricingTier__mdt t : PricingTier__mdt.getAll().values()) {
            if (!tierCache.containsKey(t.Product__c)) {
                tierCache.put(t.Product__c, new List<PricingTier__mdt>());
            }
            tierCache.get(t.Product__c).add(t);
        }
        for (List<PricingTier__mdt> tl : tierCache.values()) {
            tl.sort();
        }
    }
    return tierCache.containsKey(sku) ? tierCache.get(sku) : new List<PricingTier__mdt>();
}
```
