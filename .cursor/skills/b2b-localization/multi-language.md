# Multi-Language Support for B2B Commerce

## Translation Workbench Setup

### Enable Translation Workbench

1. Navigate to Setup → **Translation Workbench** → **Translation Settings**
2. Click **Enable** (irreversible — cannot be disabled once enabled)
3. Add target languages (e.g., German, French, Spanish, Japanese)
4. Assign users as **Translators** for each language

### Add a Language

1. In Translation Settings, click **Add**
2. Select the language from the picklist
3. The language becomes available for field translations, picklist values, and custom labels

### Translate Standard and Custom Fields

1. Go to Setup → Translation Workbench → **Translate**
2. Select **Setup Component**: choose the metadata type (e.g., Custom Field, Custom Label)
3. Select **Object** (e.g., Product2)
4. Select the **Language**
5. Enter translated values for each field label

### Translatable Metadata Types

| Metadata Type | Examples |
|---|---|
| Custom Field Label | `Product2.Description`, custom field labels |
| Custom Object Label | Object labels and plural labels |
| Picklist Value | Status values, type picklists |
| Custom Label | UI strings for LWC and Apex |
| Validation Rule Error | Error messages shown to users |
| Flow Screen | Flow screen labels and help text |
| Lightning Page | Page names and descriptions |
| Quick Action | Action labels |

## Custom Label Translations

### Create Custom Labels

Setup → **Custom Labels** → New:

| Field | Example |
|---|---|
| Short Description | Add to Cart Button |
| Name (API) | `AddToCartButton` |
| Value (default) | Add to Cart |
| Language | English |

### Add Translations

1. Open the custom label
2. Click **New Local Translation**
3. Select language, enter translated value

| Label API Name | English | German | French |
|---|---|---|---|
| `AddToCartButton` | Add to Cart | In den Warenkorb | Ajouter au panier |
| `CheckoutButton` | Proceed to Checkout | Zur Kasse | Passer à la caisse |
| `EmptyCartMessage` | Your cart is empty | Ihr Warenkorb ist leer | Votre panier est vide |
| `OrderConfirmTitle` | Order Confirmed | Bestellung bestätigt | Commande confirmée |
| `SearchPlaceholder` | Search products... | Produkte suchen... | Rechercher des produits... |

### Deploy Custom Labels via Metadata

```xml
<!-- labels/CustomLabels.labels-meta.xml -->
<?xml version="1.0" encoding="UTF-8"?>
<CustomLabels xmlns="http://soap.sforce.com/2006/04/metadata">
    <labels>
        <fullName>AddToCartButton</fullName>
        <language>en_US</language>
        <protected>false</protected>
        <shortDescription>Add to Cart Button</shortDescription>
        <value>Add to Cart</value>
    </labels>
</CustomLabels>
```

Translations are deployed separately:

```xml
<!-- translations/de.translation-meta.xml -->
<?xml version="1.0" encoding="UTF-8"?>
<Translations xmlns="http://soap.sforce.com/2006/04/metadata">
    <customLabels>
        <label>In den Warenkorb</label>
        <name>AddToCartButton</name>
    </customLabels>
    <customLabels>
        <label>Zur Kasse</label>
        <name>CheckoutButton</name>
    </customLabels>
</Translations>
```

## Product Data Translation Strategy

### Approach 1: Translation Workbench on Standard Fields

Translate `Product2.Name` and `Product2.Description` directly:

1. Translation Workbench → Translate → **Customizable Standard Field Value**
2. Select Object: Product2
3. Select Language
4. Enter translated Name and Description for each product

**Pros**: Native platform feature, no custom objects.
**Cons**: Limited to field labels and standard field values; does not scale well for rich product content.

### Approach 2: Custom Translation Object

For full control, create a custom object to store per-locale product content:

**Object**: `ProductTranslation__c`

| Field | Type | Description |
|---|---|---|
| `Product__c` | Lookup(Product2) | Parent product |
| `Language__c` | Picklist | Locale code (en_US, de_DE, etc.) |
| `TranslatedName__c` | Text(255) | Localized product name |
| `TranslatedDescription__c` | Long Text | Localized description |
| `TranslatedShortDescription__c` | Text Area | Localized short description |

```apex
public class ProductTranslationService {

    public static Map<Id, ProductTranslation__c> getTranslations(
        Set<Id> productIds, String locale
    ) {
        List<ProductTranslation__c> translations = [
            SELECT Product__c, TranslatedName__c,
                   TranslatedDescription__c, TranslatedShortDescription__c
            FROM ProductTranslation__c
            WHERE Product__c IN :productIds
              AND Language__c = :locale
            WITH SECURITY_ENFORCED
        ];

        Map<Id, ProductTranslation__c> result = new Map<Id, ProductTranslation__c>();
        for (ProductTranslation__c t : translations) {
            result.put(t.Product__c, t);
        }
        return result;
    }
}
```

### Approach 3: CMS Content for Rich Product Pages

Use Salesforce CMS workspaces with multi-language content:

1. Create a CMS Workspace for each language or use a single workspace with language variants
2. Create content types for product descriptions, marketing copy, and media
3. In Experience Builder, use CMS components that respect the user's locale

## Category Name Translations

### Translation Workbench for Categories

1. Translate → Setup Component: **Custom Field Value**
2. Object: `ProductCategory`
3. Translate the `Name` field for each language

### Apex Helper for Localized Categories

```apex
public class CategoryLocalizationHelper {

    @AuraEnabled(cacheable=true)
    public static List<Map<String, String>> getLocalizedCategories(
        String catalogId
    ) {
        String userLocale = UserInfo.getLanguage();

        List<ProductCategory> categories = [
            SELECT Id, Name, ParentCategoryId, SortOrder
            FROM ProductCategory
            WHERE CatalogId = :catalogId
            WITH SECURITY_ENFORCED
            ORDER BY SortOrder ASC
        ];

        List<Map<String, String>> results = new List<Map<String, String>>();
        for (ProductCategory cat : categories) {
            results.add(new Map<String, String>{
                'id' => cat.Id,
                'name' => cat.Name,
                'parentId' => cat.ParentCategoryId
            });
        }
        return results;
    }
}
```

> When Translation Workbench is active and the user's language has a translation, `cat.Name` automatically returns the translated value in Apex running in user context.

## LWC Label Internationalization

### Import Custom Labels

```javascript
import { LightningElement } from 'lwc';
import addToCartLabel from '@salesforce/label/c.AddToCartButton';
import checkoutLabel from '@salesforce/label/c.CheckoutButton';
import emptyCartMsg from '@salesforce/label/c.EmptyCartMessage';
import searchPlaceholder from '@salesforce/label/c.SearchPlaceholder';

export default class ProductActions extends LightningElement {
    labels = {
        addToCart: addToCartLabel,
        checkout: checkoutLabel,
        emptyCart: emptyCartMsg,
        search: searchPlaceholder
    };
}
```

```html
<template>
    <lightning-button
        label={labels.addToCart}
        onclick={handleAddToCart}
        variant="brand">
    </lightning-button>

    <template if:true={isCartEmpty}>
        <p>{labels.emptyCart}</p>
    </template>

    <lightning-input
        type="search"
        placeholder={labels.search}>
    </lightning-input>
</template>
```

### Locale-Aware Formatting in LWC

```html
<!-- Currency formatting respects user locale -->
<lightning-formatted-number
    value={productPrice}
    format-style="currency"
    currency-code={currencyCode}>
</lightning-formatted-number>

<!-- Date formatting -->
<lightning-formatted-date-time
    value={orderDate}
    year="numeric"
    month="long"
    day="2-digit">
</lightning-formatted-date-time>

<!-- Number formatting -->
<lightning-formatted-number
    value={quantity}
    format-style="decimal">
</lightning-formatted-number>
```

### JavaScript Intl API

For custom formatting needs beyond `lightning-formatted-*` components:

```javascript
formatCurrency(amount, currencyCode) {
    const locale = this.getUserLocale();
    return new Intl.NumberFormat(locale, {
        style: 'currency',
        currency: currencyCode
    }).format(amount);
}

formatDate(dateString) {
    const locale = this.getUserLocale();
    return new Intl.DateTimeFormat(locale, {
        year: 'numeric',
        month: 'long',
        day: 'numeric'
    }).format(new Date(dateString));
}

getUserLocale() {
    return document.documentElement.lang || 'en-US';
}
```

## Flow Screen Translations

### Translate Flow Labels

1. Open the Flow in Flow Builder
2. Each screen element has a **Label** and **Help Text**
3. After saving and activating, go to Translation Workbench
4. Select Setup Component: **Flow**
5. Translate screen labels, choice labels, and help text

### Translate Flow Error Messages

Use Custom Labels for error messages in Flow fault paths, so they translate automatically:

```
{!$Label.c.CheckoutValidationError}
```

## Experience Builder Page Translations

### Multi-Language Experience Sites

1. In Experience Builder, go to **Settings** → **Languages**
2. Add supported languages
3. Set the default language
4. For each page, create **language variants** with translated content

### Language Picker Component

Add the **Language Selector** component to the site header:

1. Open Experience Builder
2. Drag the **Language Selector** component into the header region
3. Configure display style (dropdown, flags, or text links)

The component automatically switches the user's session language and reloads the page with translated content.

### CMS Content Translation

For CMS-driven pages:

1. Navigate to **Digital Experiences** → **CMS Workspaces**
2. Select a content item
3. Click **Translate** and choose the target language
4. Enter translated content
5. Publish the translation

## RTL (Right-to-Left) Support

### CSS for RTL Layouts

```css
/* Detect RTL via HTML dir attribute */
:host-context([dir='rtl']) .product-grid {
    direction: rtl;
    text-align: right;
}

:host-context([dir='rtl']) .price-label {
    margin-left: 0;
    margin-right: 8px;
}
```

### LWC RTL Detection

```javascript
get isRTL() {
    const locale = this.getUserLocale();
    const rtlLocales = ['ar', 'he', 'fa', 'ur'];
    return rtlLocales.some(rtl => locale.startsWith(rtl));
}

get containerClass() {
    return this.isRTL ? 'container rtl' : 'container ltr';
}
```

```html
<div class={containerClass}>
    <!-- Content adapts to text direction -->
</div>
```

### RTL Considerations for B2B Stores

| Element | LTR | RTL |
|---|---|---|
| Text alignment | Left | Right |
| Navigation flow | Left → Right | Right → Left |
| Icons (arrows, chevrons) | → | ← (mirror) |
| Tables | Left-aligned headers | Right-aligned headers |
| Form labels | Left of input | Right of input |
| Currency symbol | Before amount ($100) | After amount (100$) or locale-dependent |

## Performance Considerations

| Concern | Mitigation |
|---|---|
| Translation Workbench queries | Platform caches translated values; no additional SOQL cost |
| Custom translation object queries | Bulk-load translations in a single query; cache in LWC wire |
| CMS content variant loading | CMS content is cached by the Experience Cloud CDN |
| Label imports in LWC | Labels are resolved at compile time; zero runtime cost |
| Multiple locale variants | Minimize locale-specific pages; use component-level translation |
