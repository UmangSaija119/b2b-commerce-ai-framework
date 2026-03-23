# Multi-Currency for B2B Commerce

## Multi-Currency Enablement

### Prerequisites

- Multi-Currency is enabled at the org level (Setup → Company Information)
- Once enabled, it **cannot be disabled**
- The corporate currency becomes the base for all conversion rates

### Enable Multi-Currency

1. Navigate to Setup → **Company Information**
2. Click **Edit** and check **Activate Multiple Currencies**
3. Confirm the corporate currency (this cannot be changed later)
4. Click **Save**

### Add Currencies

1. Setup → **Manage Currencies** → **New**
2. Select the ISO code (e.g., EUR, GBP, JPY)
3. Enter the **Conversion Rate** relative to the corporate currency
4. Set **Decimal Places** (2 for most currencies, 0 for JPY, etc.)
5. Click **Save**

| ISO Code | Currency | Conversion Rate | Decimal Places |
|---|---|---|---|
| USD | US Dollar | 1.0000 (corporate) | 2 |
| EUR | Euro | 0.9200 | 2 |
| GBP | British Pound | 0.7900 | 2 |
| JPY | Japanese Yen | 149.5000 | 0 |
| CAD | Canadian Dollar | 1.3600 | 2 |
| CHF | Swiss Franc | 0.8800 | 2 |

### Activate / Deactivate Currencies

```sql
SELECT IsoCode, ConversionRate, DecimalPlaces, IsActive, IsCorporate
FROM CurrencyType
WITH SECURITY_ENFORCED
ORDER BY IsoCode
```

Deactivating a currency prevents new records from using it but does not affect existing records.

## Advanced Currency Management (Dated Exchange Rates)

### When to Use

Enable Advanced Currency Management when:
- Exchange rates fluctuate and historical accuracy matters
- Orders must reflect the rate at the time of placement
- Financial reporting requires period-specific conversion rates

### Enable

1. Setup → **Manage Currencies** → **Enable Advanced Currency Management**
2. This adds `DatedConversionRate` support
3. Existing static rates remain as fallback for dates without a dated entry

### Manage Dated Exchange Rates

1. Setup → **Manage Currencies** → **Manage Dated Exchange Rates**
2. Click **New Exchange Rates**
3. Enter the **Start Date** and rate for each currency
4. The rate applies from the start date until the next dated entry

```sql
SELECT IsoCode, StartDate, NextStartDate, ConversionRate
FROM DatedConversionRate
WHERE IsoCode = 'EUR'
ORDER BY StartDate DESC
```

### Apex: Convert Using Dated Rates

When Advanced Currency Management is enabled, SOQL queries on currency fields automatically use the dated rate based on the record's `CloseDate` (Opportunity) or `EffectiveDate` (Order).

For manual conversion:

```apex
public class CurrencyConversionService {

    public static Decimal convertAmount(
        Decimal amount,
        String fromCurrency,
        String toCurrency,
        Date conversionDate
    ) {
        if (fromCurrency == toCurrency) return amount;

        Decimal fromRate = getRate(fromCurrency, conversionDate);
        Decimal toRate = getRate(toCurrency, conversionDate);

        Decimal corporateAmount = amount / fromRate;
        return (corporateAmount * toRate).setScale(
            getDecimalPlaces(toCurrency), RoundingMode.HALF_UP
        );
    }

    private static Decimal getRate(String isoCode, Date rateDate) {
        List<DatedConversionRate> rates = [
            SELECT ConversionRate
            FROM DatedConversionRate
            WHERE IsoCode = :isoCode
              AND StartDate <= :rateDate
            ORDER BY StartDate DESC
            LIMIT 1
        ];

        if (!rates.isEmpty()) {
            return rates[0].ConversionRate;
        }

        CurrencyType ct = [
            SELECT ConversionRate
            FROM CurrencyType
            WHERE IsoCode = :isoCode
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];
        return ct.ConversionRate;
    }

    private static Integer getDecimalPlaces(String isoCode) {
        CurrencyType ct = [
            SELECT DecimalPlaces
            FROM CurrencyType
            WHERE IsoCode = :isoCode
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];
        return Integer.valueOf(ct.DecimalPlaces);
    }
}
```

## Currency-Specific Price Books

### Strategy

Create separate `PricebookEntry` records for each currency within the same price book:

```
Pricebook2: "Enterprise Pricing"
 ├── PricebookEntry: Product A — USD $100.00
 ├── PricebookEntry: Product A — EUR €92.00
 ├── PricebookEntry: Product A — GBP £79.00
 ├── PricebookEntry: Product B — USD $250.00
 ├── PricebookEntry: Product B — EUR €230.00
 └── PricebookEntry: Product B — GBP £197.50
```

### Create Multi-Currency Price Book Entries

```apex
public class MultiCurrencyPricebookService {

    public static void createEntriesForAllCurrencies(
        Id pricebookId,
        Id productId,
        Map<String, Decimal> pricesByCurrency
    ) {
        Id stdPbId = [
            SELECT Id FROM Pricebook2 WHERE IsStandard = true LIMIT 1
        ].Id;

        List<PricebookEntry> entries = new List<PricebookEntry>();

        for (String isoCode : pricesByCurrency.keySet()) {
            List<PricebookEntry> existing = [
                SELECT Id FROM PricebookEntry
                WHERE Product2Id = :productId
                  AND Pricebook2Id = :stdPbId
                  AND CurrencyIsoCode = :isoCode
                WITH SECURITY_ENFORCED
            ];

            if (existing.isEmpty()) {
                entries.add(new PricebookEntry(
                    Pricebook2Id    = stdPbId,
                    Product2Id      = productId,
                    CurrencyIsoCode = isoCode,
                    UnitPrice       = pricesByCurrency.get(isoCode),
                    IsActive        = true
                ));
            }

            entries.add(new PricebookEntry(
                Pricebook2Id    = pricebookId,
                Product2Id      = productId,
                CurrencyIsoCode = isoCode,
                UnitPrice       = pricesByCurrency.get(isoCode),
                IsActive        = true
            ));
        }

        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.CREATABLE, entries
        );
        insert decision.getRecords();
    }
}
```

### Query Entries by Buyer Currency

```apex
public static List<PricebookEntry> getEntriesForBuyer(
    Id pricebookId, Id accountId
) {
    Account acct = [
        SELECT CurrencyIsoCode FROM Account
        WHERE Id = :accountId
        WITH SECURITY_ENFORCED
    ];

    return [
        SELECT Product2Id, Product2.Name, UnitPrice, CurrencyIsoCode
        FROM PricebookEntry
        WHERE Pricebook2Id = :pricebookId
          AND CurrencyIsoCode = :acct.CurrencyIsoCode
          AND IsActive = true
        WITH SECURITY_ENFORCED
    ];
}
```

## Cart Currency Handling

### Cart Currency Assignment

When a cart is created for a B2B buyer, the `CurrencyIsoCode` is inherited from the buyer's Account:

```
Account.CurrencyIsoCode = 'EUR'
  └── WebCart.CurrencyIsoCode = 'EUR'
       └── CartItem.CurrencyIsoCode = 'EUR'
            └── CartItem.ListPrice / SalesPrice in EUR
```

### Custom Pricing Calculator with Currency Awareness

```apex
global class CurrencyAwarePricingCalculator extends commerce.PricingCartCalculator {

    global override commerce.PricingResponse calculatePricing(
        commerce.PricingRequest request
    ) {
        commerce.PricingResponse response = new commerce.PricingResponse();
        String cartId = request.getCartId();

        WebCart cart = [
            SELECT CurrencyIsoCode FROM WebCart
            WHERE Id = :cartId
            WITH SECURITY_ENFORCED
        ];

        List<CartItem> items = [
            SELECT Id, Product2Id, Quantity, ListPrice, SalesPrice, Type
            FROM CartItem
            WHERE CartId = :cartId AND Type = 'Product'
            WITH SECURITY_ENFORCED
        ];

        Set<Id> productIds = new Set<Id>();
        for (CartItem item : items) {
            productIds.add(item.Product2Id);
        }

        Map<Id, Decimal> currencyPrices = getPricesForCurrency(
            productIds, cart.CurrencyIsoCode
        );

        for (CartItem item : items) {
            commerce.PricingResponseItem ri =
                new commerce.PricingResponseItem(item.Id);

            Decimal price = currencyPrices.get(item.Product2Id);
            ri.setListPrice(price != null ? price : item.ListPrice);
            ri.setSalesPrice(price != null ? price : item.ListPrice);

            response.addPricingResponseItem(ri);
        }

        return response;
    }

    private Map<Id, Decimal> getPricesForCurrency(
        Set<Id> productIds, String currencyCode
    ) {
        List<PricebookEntry> entries = [
            SELECT Product2Id, UnitPrice
            FROM PricebookEntry
            WHERE Product2Id IN :productIds
              AND CurrencyIsoCode = :currencyCode
              AND IsActive = true
              AND Pricebook2.IsActive = true
            WITH SECURITY_ENFORCED
        ];

        Map<Id, Decimal> priceMap = new Map<Id, Decimal>();
        for (PricebookEntry pbe : entries) {
            priceMap.put(pbe.Product2Id, pbe.UnitPrice);
        }
        return priceMap;
    }
}
```

## Order Currency Conversion

### Cart-to-Order Currency

When the cart converts to an order, the currency carries through:

```apex
Order newOrder = new Order(
    AccountId       = cart.AccountId,
    Status          = 'Draft',
    EffectiveDate   = Date.today(),
    Pricebook2Id    = cart.Pricebook2Id,
    CurrencyIsoCode = cart.CurrencyIsoCode
);
```

### Reporting in Corporate Currency

When reporting across currencies, Salesforce automatically converts amounts to the corporate currency using the conversion rate. Use the `convertCurrency()` function in SOQL:

```sql
SELECT Id, OrderNumber, TotalAmount, convertCurrency(TotalAmount) ConvertedTotal
FROM Order
WHERE Status = 'Activated'
WITH SECURITY_ENFORCED
```

The `convertCurrency()` function uses:
- **Dated exchange rates** if Advanced Currency Management is enabled
- **Static rates** otherwise

## Currency Display in LWC Components

### lightning-formatted-number

The primary component for currency display in LWC:

```html
<lightning-formatted-number
    value={price}
    format-style="currency"
    currency-code={currencyCode}
    minimum-fraction-digits="2"
    maximum-fraction-digits="2">
</lightning-formatted-number>
```

### Dynamic Currency Formatting

```javascript
import { LightningElement, api, wire } from 'lwc';
import getProductPrice from '@salesforce/apex/ProductPriceController.getProductPrice';

export default class PriceDisplay extends LightningElement {
    @api productId;
    price;
    currencyCode;

    @wire(getProductPrice, { productId: '$productId' })
    wiredPrice({ data, error }) {
        if (data) {
            this.price = data.unitPrice;
            this.currencyCode = data.currencyIsoCode;
        }
    }
}
```

```html
<template>
    <div class="price-container">
        <lightning-formatted-number
            value={price}
            format-style="currency"
            currency-code={currencyCode}>
        </lightning-formatted-number>
    </div>
</template>
```

### Cart Total with Currency

```html
<template>
    <div class="cart-summary">
        <span>Subtotal:</span>
        <lightning-formatted-number
            value={cartSubtotal}
            format-style="currency"
            currency-code={cartCurrency}>
        </lightning-formatted-number>

        <span>Tax:</span>
        <lightning-formatted-number
            value={cartTax}
            format-style="currency"
            currency-code={cartCurrency}>
        </lightning-formatted-number>

        <span>Total:</span>
        <lightning-formatted-number
            value={cartTotal}
            format-style="currency"
            currency-code={cartCurrency}>
        </lightning-formatted-number>
    </div>
</template>
```

## Currency Rounding Rules by Locale

### Standard Rounding

| Currency | Decimal Places | Rounding | Example |
|---|---|---|---|
| USD, EUR, GBP | 2 | HALF_UP | $99.995 → $100.00 |
| JPY, KRW | 0 | HALF_UP | ¥99.5 → ¥100 |
| BHD, KWD, OMR | 3 | HALF_UP | 99.9995 → 100.000 |
| CHF | 2 | Nearest 0.05 (Swiss rounding) | CHF 99.97 → CHF 100.00 |

### Apex Rounding Utility

```apex
public class CurrencyRoundingUtil {

    private static final Map<String, Integer> DECIMAL_PLACES = new Map<String, Integer>{
        'USD' => 2, 'EUR' => 2, 'GBP' => 2,
        'JPY' => 0, 'KRW' => 0,
        'BHD' => 3, 'KWD' => 3, 'OMR' => 3,
        'CHF' => 2, 'CAD' => 2
    };

    public static Decimal roundForCurrency(Decimal amount, String isoCode) {
        Integer places = DECIMAL_PLACES.containsKey(isoCode)
            ? DECIMAL_PLACES.get(isoCode)
            : 2;

        if (isoCode == 'CHF') {
            return roundToNearestFiveCentimes(amount);
        }

        return amount.setScale(places, RoundingMode.HALF_UP);
    }

    private static Decimal roundToNearestFiveCentimes(Decimal amount) {
        return (amount * 20).setScale(0, RoundingMode.HALF_UP) / 20;
    }
}
```

## Multi-Currency Reporting Considerations

### Report Currency Setting

- Reports default to the running user's personal currency
- Users can change the report currency to any active currency
- `convertCurrency()` in SOQL converts to the user's currency

### Dashboard Currency

- Dashboards display in the running user's currency
- Source report currency is converted automatically

### Cross-Currency Aggregation

When aggregating across currencies (e.g., total revenue), amounts are converted to the corporate currency:

```sql
SELECT Account.Name,
       SUM(convertCurrency(TotalAmount)) TotalRevenue,
       COUNT(Id) OrderCount
FROM Order
WHERE Status = 'Activated'
WITH SECURITY_ENFORCED
GROUP BY Account.Name
ORDER BY SUM(convertCurrency(TotalAmount)) DESC
```

### Historical Reporting with Dated Rates

With Advanced Currency Management:
- Amount fields use the dated rate corresponding to the record's date field
- `convertCurrency()` respects dated rates
- If no dated rate exists for a period, the static rate is used as fallback

## Bulk Price Book Entry Management

### Data Loader Pattern for Multi-Currency Entries

CSV structure for import:

```csv
Pricebook2Id,Product2Id,CurrencyIsoCode,UnitPrice,IsActive
01s...,01t...,USD,100.00,true
01s...,01t...,EUR,92.00,true
01s...,01t...,GBP,79.00,true
01s...,01t...,JPY,15000,true
```

### Apex Batch for Rate Updates

When exchange rates change significantly, update list prices in bulk:

```apex
global class PriceBookCurrencyUpdateBatch implements Database.Batchable<SObject> {

    private String targetCurrency;
    private Decimal newRate;

    global PriceBookCurrencyUpdateBatch(String currency, Decimal rate) {
        this.targetCurrency = currency;
        this.newRate = rate;
    }

    global Database.QueryLocator start(Database.BatchableContext ctx) {
        return Database.getQueryLocator([
            SELECT Id, UnitPrice, Product2Id, Pricebook2Id
            FROM PricebookEntry
            WHERE CurrencyIsoCode = :targetCurrency
              AND IsActive = true
              AND Pricebook2.IsStandard = false
        ]);
    }

    global void execute(Database.BatchableContext ctx, List<PricebookEntry> entries) {
        for (PricebookEntry pbe : entries) {
            PricebookEntry stdEntry = [
                SELECT UnitPrice FROM PricebookEntry
                WHERE Product2Id = :pbe.Product2Id
                  AND Pricebook2.IsStandard = true
                  AND CurrencyIsoCode = 'USD'
                LIMIT 1
            ];
            pbe.UnitPrice = (stdEntry.UnitPrice * newRate).setScale(2, RoundingMode.HALF_UP);
        }

        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.UPDATABLE, entries
        );
        update decision.getRecords();
    }

    global void finish(Database.BatchableContext ctx) {}
}
```

## Troubleshooting

| Symptom | Likely Cause |
|---|---|
| "No price available" for EUR buyers | No PricebookEntry with `CurrencyIsoCode = 'EUR'` for the product |
| Wrong currency symbol | User's `LocaleSidKey` doesn't match; update in User record |
| Dated rates not used on orders | `EffectiveDate` not set on Order, or Advanced Currency Management not enabled |
| Cart shows corporate currency | Account `CurrencyIsoCode` not set; defaults to org corporate currency |
| `convertCurrency()` returns same value | Source and target currencies are the same |
| Price rounding errors | Not using `setScale()` with appropriate decimal places for the currency |
