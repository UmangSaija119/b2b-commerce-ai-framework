# Product Data Model Reference

## Product2 — Core Fields for B2B Commerce

| Field | Type | Purpose |
|---|---|---|
| `Name` | String(255) | Display name shown in storefront |
| `IsActive` | Boolean | Must be `true` for the product to appear in search and browse |
| `StockKeepingUnit` | String(180) | Unique SKU; used for inventory lookup and integrations |
| `ProductCode` | String(255) | Internal product code, often mirrors SKU |
| `Description` | TextArea(4000) | Plain-text description; rendered on PDP |
| `Family` | Picklist | Product family for grouping and reporting |
| `Type` | String | `Base` for variation parents; blank for simple/child products |
| `QuantityUnitOfMeasure` | Picklist | UOM shown to buyers (Each, Case, Pallet) |
| `DisplayUrl` | Url | Optional link to external product page |
| `ExternalId` | String(255) | External system identifier for upsert operations |
| `ExternalDataSourceId` | Lookup | Links to an external data source for virtual products |

### Common Custom Fields

```xml
<!-- force-app/main/default/objects/Product2/fields/Weight__c.field-meta.xml -->
<CustomField xmlns="http://soap.sforce.com/2006/04/metadata">
    <fullName>Weight__c</fullName>
    <label>Weight (kg)</label>
    <type>Number</type>
    <precision>10</precision>
    <scale>2</scale>
</CustomField>
```

---

## Product Attributes

### Object Relationships

```
ProductAttributeSet
 ├── ProductAttributeSetProduct (junction → Product2)
 └── ProductAttribute (child records defining dimensions)
      └── Each attribute has: Name, Value, Sequence
```

### ProductAttributeSet

Groups a set of attribute dimensions (e.g., "Clothing Attributes" with
Color + Size). Applied to products via `ProductAttributeSetProduct`.

```apex
ProductAttributeSet attrSet = new ProductAttributeSet(
    DeveloperName     = 'Clothing_Attributes',
    MasterLabel       = 'Clothing Attributes'
);
insert attrSet;
```

### ProductAttribute

Defines a single attribute dimension within a set.

```apex
List<ProductAttribute> attrs = new List<ProductAttribute>{
    new ProductAttribute(
        ProductAttributeSetId = attrSet.Id,
        VariantField          = 'Color__c',
        Sequence              = 1
    ),
    new ProductAttribute(
        ProductAttributeSetId = attrSet.Id,
        VariantField          = 'Size__c',
        Sequence              = 2
    )
};
insert attrs;
```

### Linking Attribute Set to a Product

```apex
ProductAttributeSetProduct link = new ProductAttributeSetProduct(
    ProductAttributeSetId = attrSet.Id,
    ProductId             = parentProductId
);
insert link;
```

---

## Product Variation Model

Variation products use a parent-child pattern where the parent defines
the attribute dimensions and children represent each combination.

### Architecture

```
Product2 (Parent — Type = 'Base', IsActive = true)
 ├── ProductAttributeSetProduct → ProductAttributeSet
 │    └── ProductAttribute (Color__c, Size__c)
 └── Product2 (Child Variation 1: Color=Red, Size=M)
 └── Product2 (Child Variation 2: Color=Red, Size=L)
 └── Product2 (Child Variation 3: Color=Blue, Size=M)
```

### Creating a Variation Parent

```apex
Product2 parent = new Product2(
    Name     = 'Premium T-Shirt',
    IsActive = true,
    Type     = 'Base'
);
insert parent;
```

### Creating Child Variations

```apex
List<Product2> children = new List<Product2>();
for (String color : new List<String>{'Red', 'Blue'}) {
    for (String size : new List<String>{'M', 'L', 'XL'}) {
        children.add(new Product2(
            Name             = 'Premium T-Shirt - ' + color + ' ' + size,
            StockKeepingUnit = 'PTS-' + color.toUpperCase().left(1) + '-' + size,
            IsActive         = true,
            Color__c         = color,
            Size__c          = size
        ));
    }
}
insert children;
```

### Linking Children to Parent

Child-to-parent linking is done via `ProductAttribute` records that tie each
child to the parent through the attribute set. The platform uses the shared
`ProductAttributeSetProduct` on the parent and matching field values on each
child to render the variation selector on the PDP.

---

## Product Bundles and Kits

Bundles group multiple products into a single sellable unit.

### Bundle Structure

```
Product2 (Bundle Parent)
 └── ProductRelatedComponent (junction)
      ├── Product2 (Component A — Qty: 1)
      ├── Product2 (Component B — Qty: 2)
      └── Product2 (Component C — Qty: 1, Optional)
```

### Creating a Bundle

```apex
Product2 bundle = new Product2(
    Name     = 'Starter Kit',
    IsActive = true,
    ProductCode = 'KIT-START-001'
);
insert bundle;

List<ProductRelatedComponent> components = new List<ProductRelatedComponent>{
    new ProductRelatedComponent(
        ParentProductId  = bundle.Id,
        ChildProductId   = componentAId,
        Quantity         = 1,
        IsRequired       = true
    ),
    new ProductRelatedComponent(
        ParentProductId  = bundle.Id,
        ChildProductId   = componentBId,
        Quantity         = 2,
        IsRequired       = true
    ),
    new ProductRelatedComponent(
        ParentProductId  = bundle.Id,
        ChildProductId   = componentCId,
        Quantity         = 1,
        IsRequired       = false
    )
};
insert components;
```

---

## Product Media

Product images and documents are linked through the CMS-based media model.

### Object Relationships

```
Product2
 └── ProductMedia (junction)
      ├── ElectronicMediaId → ManagedContentVersion (CMS content)
      └── ElectronicMediaGroupId → ElectronicMediaGroup
```

### ElectronicMediaGroup

Groups media assets for display context:

| Group Name | Purpose |
|---|---|
| `productDetailImage` | Main product images on PDP |
| `productListImage` | Thumbnail in search results / category pages |
| `productAttachment` | Downloadable spec sheets, PDFs |

### Creating Product Media

```apex
ProductMedia pm = new ProductMedia(
    ProductId              = productId,
    ElectronicMediaId      = managedContentVersionId,
    ElectronicMediaGroupId = mediaGroupId,
    SortOrder              = 1
);
insert pm;
```

### Querying Product Media

```sql
SELECT Id, Product.Name, ElectronicMediaId,
       ElectronicMediaGroup.Name, SortOrder
FROM ProductMedia
WHERE ProductId = :productId
WITH SECURITY_ENFORCED
ORDER BY SortOrder ASC
```

### CMS Workspace Setup

1. Navigate to **Digital Experiences → CMS Workspaces**.
2. Create or select a workspace linked to your Experience Site.
3. Upload images as **CMS Image** content type.
4. Note the `ManagedContentVersion` Id for use in `ProductMedia`.

---

## Product Entitlements

Entitlements control which buyer groups can see which products.

### Creating an Entitlement Policy

```apex
CommerceEntitlementPolicy policy = new CommerceEntitlementPolicy(
    Name       = 'Gold Tier Products',
    IsActive   = true,
    CanViewPrice = true,
    CanViewProduct = true
);
insert policy;
```

### Adding Products to the Policy

```apex
List<CommerceEntitlementProduct> entries = new List<CommerceEntitlementProduct>();
for (Id prodId : productIds) {
    entries.add(new CommerceEntitlementProduct(
        PolicyId  = policy.Id,
        ProductId = prodId
    ));
}
insert entries;
```

### Linking Policy to Store and Buyer Group

```apex
WebStoreEntitlementPolicy storeLink = new WebStoreEntitlementPolicy(
    WebStoreId                 = storeId,
    CommerceEntitlementPolicyId = policy.Id
);
insert storeLink;

CommerceEntitlementBuyerGroup bgLink = new CommerceEntitlementBuyerGroup(
    PolicyId     = policy.Id,
    BuyerGroupId = buyerGroupId
);
insert bgLink;
```

---

## ProductCatalog and Store Assignment

### Creating a Catalog

```apex
ProductCatalog catalog = new ProductCatalog(
    Name = 'B2B Industrial Catalog'
);
insert catalog;
```

### Linking Catalog to WebStore

```apex
WebStoreCatalog wsc = new WebStoreCatalog(
    WebStoreId       = storeId,
    ProductCatalogId = catalog.Id,
    SalesStoreId     = storeId
);
insert wsc;
```

Each store supports one primary catalog. Categories within that catalog form
the browsable product tree.

---

## Product Import / Export Patterns

### Data Loader Import Steps

1. **Product2** — Import base product records with SKU, Name, IsActive.
2. **ProductCategory** — Import categories (include `CatalogId`).
3. **ProductCategoryProduct** — Map products to categories.
4. **PricebookEntry** — Import prices per pricebook.
5. **CommerceEntitlementProduct** — Assign products to entitlement policies.
6. **Rebuild search index** after all imports.

### Bulk Apex Import Service

```apex
public class ProductImportService {
    public static void importProducts(List<Map<String, String>> rows) {
        List<Product2> products = new List<Product2>();
        for (Map<String, String> row : rows) {
            products.add(new Product2(
                Name             = row.get('Name'),
                StockKeepingUnit = row.get('SKU'),
                ProductCode      = row.get('SKU'),
                Family           = row.get('Family'),
                IsActive         = true
            ));
        }

        SObjectAccessDecision decision =
            Security.stripInaccessible(AccessType.CREATABLE, products);
        insert decision.getRecords();
    }
}
```

### Upsert by External ID

```apex
List<Product2> products = new List<Product2>{
    new Product2(
        ExternalId__c    = 'ERP-1001',
        Name             = 'Updated Valve Name',
        StockKeepingUnit = 'VALVE-1001',
        IsActive         = true
    )
};
upsert products ExternalId__c;
```

---

## SOQL Query Examples

### Products with prices and categories

```sql
SELECT Id, Name, StockKeepingUnit, Family, IsActive,
       (SELECT UnitPrice, Pricebook2.Name
        FROM PricebookEntries
        WHERE Pricebook2.IsActive = true),
       (SELECT ProductCategory.Name, SortOrder
        FROM ProductCategoryProducts)
FROM Product2
WHERE IsActive = true
WITH SECURITY_ENFORCED
ORDER BY Name ASC
LIMIT 200
```

### Variation parent with children

```sql
SELECT Id, Name, Type,
       (SELECT Id, Name, StockKeepingUnit, Color__c, Size__c
        FROM ChildProducts
        WHERE IsActive = true)
FROM Product2
WHERE Type = 'Base'
AND Id = :parentProductId
WITH SECURITY_ENFORCED
```

### Products entitled to a buyer group

```sql
SELECT Product.Id, Product.Name, Product.StockKeepingUnit
FROM CommerceEntitlementProduct
WHERE Policy.Id IN (
    SELECT PolicyId
    FROM CommerceEntitlementBuyerGroup
    WHERE BuyerGroupId = :buyerGroupId
)
WITH SECURITY_ENFORCED
```

### Product media for storefront display

```sql
SELECT Product.Name, ElectronicMediaId,
       ElectronicMediaGroup.Name, SortOrder
FROM ProductMedia
WHERE Product.IsActive = true
AND ElectronicMediaGroup.Name = 'productDetailImage'
WITH SECURITY_ENFORCED
ORDER BY Product.Name, SortOrder ASC
```
