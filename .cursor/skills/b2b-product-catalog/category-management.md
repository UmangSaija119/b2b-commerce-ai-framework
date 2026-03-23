# Category Management Reference

## Category Hierarchy Design

### Best Practices

- **Maximum 4 levels deep** — deeper trees frustrate navigation and slow
  rendering on the storefront.
- **Broad over deep** — prefer 8–12 top-level categories with 2–3 sub-levels
  over 3 top-level categories with 5+ sub-levels.
- **Mutually exclusive** — a product should ideally live in one leaf category.
  Use entitlements (not categories) for access segmentation.
- **Consistent naming** — use noun phrases ("Ball Valves", not "Our Ball Valves
  Collection").
- **Plan for growth** — leave room for new categories without restructuring.

### Example Hierarchy (Industrial B2B)

```
Industrial Catalog
├── Valves (SortOrder: 1)
│   ├── Ball Valves (SortOrder: 1)
│   ├── Gate Valves (SortOrder: 2)
│   └── Check Valves (SortOrder: 3)
├── Pumps (SortOrder: 2)
│   ├── Centrifugal Pumps (SortOrder: 1)
│   └── Diaphragm Pumps (SortOrder: 2)
├── Fittings (SortOrder: 3)
│   ├── Flanges (SortOrder: 1)
│   ├── Elbows (SortOrder: 2)
│   └── Tees (SortOrder: 3)
└── Safety Equipment (SortOrder: 4)
    ├── Personal Protective Equipment (SortOrder: 1)
    └── Fire Suppression (SortOrder: 2)
```

---

## ProductCategory Object

### Key Fields

| Field | Type | Purpose |
|---|---|---|
| `Name` | String(255) | Display name in storefront navigation |
| `CatalogId` | Lookup(ProductCatalog) | The catalog this category belongs to |
| `ParentCategoryId` | Self-lookup | Parent category for hierarchy; `null` = root |
| `SortOrder` | Integer | Display order among sibling categories |
| `Description` | TextArea | Category description shown on category landing page |
| `IsNavigational` | Boolean | Whether this category appears in the navigation menu |

---

## Creating Categories

### Root Category

```apex
ProductCategory rootCategory = new ProductCategory(
    Name      = 'Valves',
    CatalogId = catalogId,
    SortOrder = 1
);
insert rootCategory;
```

### Child Category

```apex
ProductCategory childCategory = new ProductCategory(
    Name              = 'Ball Valves',
    CatalogId         = catalogId,
    ParentCategoryId  = rootCategory.Id,
    SortOrder         = 1,
    Description       = 'Quarter-turn valves with a spherical closure element'
);
insert childCategory;
```

### Full Hierarchy in Bulk

```apex
public class CategoryHierarchyBuilder {
    public static void buildHierarchy(Id catalogId) {
        ProductCategory root = new ProductCategory(
            Name      = 'Valves',
            CatalogId = catalogId,
            SortOrder = 1
        );
        insert root;

        List<ProductCategory> children = new List<ProductCategory>{
            new ProductCategory(
                Name             = 'Ball Valves',
                CatalogId        = catalogId,
                ParentCategoryId = root.Id,
                SortOrder        = 1
            ),
            new ProductCategory(
                Name             = 'Gate Valves',
                CatalogId        = catalogId,
                ParentCategoryId = root.Id,
                SortOrder        = 2
            ),
            new ProductCategory(
                Name             = 'Check Valves',
                CatalogId        = catalogId,
                ParentCategoryId = root.Id,
                SortOrder        = 3
            )
        };

        SObjectAccessDecision decision =
            Security.stripInaccessible(AccessType.CREATABLE, children);
        insert decision.getRecords();
    }
}
```

---

## Category-to-Product Assignment

Products are placed in categories through the `ProductCategoryProduct`
junction object.

### Key Fields

| Field | Type | Purpose |
|---|---|---|
| `ProductCategoryId` | Lookup(ProductCategory) | The category |
| `ProductId` | Lookup(Product2) | The product |
| `SortOrder` | Integer | Display order of this product within the category |
| `IsPrimaryCategory` | Boolean | Whether this is the product's primary category |

### Single Assignment

```apex
ProductCategoryProduct pcp = new ProductCategoryProduct(
    ProductCategoryId = categoryId,
    ProductId         = productId,
    SortOrder         = 10,
    IsPrimaryCategory = true
);
insert pcp;
```

### Bulk Assignment

```apex
public class CategoryProductAssigner {
    public static void assignProducts(
        Id categoryId,
        List<Id> productIds
    ) {
        List<ProductCategoryProduct> assignments =
            new List<ProductCategoryProduct>();

        Integer sortCounter = 0;
        for (Id prodId : productIds) {
            sortCounter += 10;
            assignments.add(new ProductCategoryProduct(
                ProductCategoryId = categoryId,
                ProductId         = prodId,
                SortOrder         = sortCounter
            ));
        }

        SObjectAccessDecision decision =
            Security.stripInaccessible(AccessType.CREATABLE, assignments);
        insert decision.getRecords();
    }
}
```

### Multi-Category Assignment

A single product can appear in multiple categories. Only one should be
marked as `IsPrimaryCategory = true`; this affects breadcrumb display.

```apex
List<ProductCategoryProduct> multiAssign = new List<ProductCategoryProduct>{
    new ProductCategoryProduct(
        ProductCategoryId = valvesCategoryId,
        ProductId         = productId,
        SortOrder         = 5,
        IsPrimaryCategory = true
    ),
    new ProductCategoryProduct(
        ProductCategoryId = featuredCategoryId,
        ProductId         = productId,
        SortOrder         = 1,
        IsPrimaryCategory = false
    )
};
insert multiAssign;
```

---

## Category Images and Descriptions

Category images use the same CMS content model as product media.

### Assigning a Category Image (Setup UI)

1. Navigate to **Commerce App → Stores → [Store] → Category**.
2. Select the category and upload an image via the media picker.
3. The image is stored as `ManagedContentVersion` and linked internally.

### Programmatic Category Image

Category images are managed via `ManagedContent` and referenced on the
category landing page layout in Experience Builder.

### Rich Descriptions

Use the `Description` field for plain text displayed on category pages.
For rich HTML content, create a CMS content item and reference it in the
Experience Builder page for that category.

---

## Sort Order Configuration

### Product Sort Within a Category

The `SortOrder` field on `ProductCategoryProduct` determines default product
ordering on the category page.

```apex
// Re-sort products in a category alphabetically
List<ProductCategoryProduct> pcps = [
    SELECT Id, Product.Name, SortOrder
    FROM ProductCategoryProduct
    WHERE ProductCategoryId = :categoryId
    WITH SECURITY_ENFORCED
    ORDER BY Product.Name ASC
];

Integer order = 0;
for (ProductCategoryProduct pcp : pcps) {
    order += 10;
    pcp.SortOrder = order;
}

SObjectAccessDecision decision =
    Security.stripInaccessible(AccessType.UPDATABLE, pcps);
update decision.getRecords();
```

### Category Sort Among Siblings

The `SortOrder` field on `ProductCategory` controls the display order of
categories at the same level.

```apex
List<ProductCategory> siblings = [
    SELECT Id, Name, SortOrder
    FROM ProductCategory
    WHERE ParentCategoryId = :parentId
    WITH SECURITY_ENFORCED
    ORDER BY Name ASC
];

Integer order = 0;
for (ProductCategory cat : siblings) {
    order += 10;
    cat.SortOrder = order;
}
update siblings;
```

---

## Navigation Category vs Catalog Category

| Aspect | Navigation Category | Catalog Category |
|---|---|---|
| Purpose | Controls what appears in the store's navigation menu | Organizes products in the catalog |
| Configuration | `IsNavigational = true` on the category | All categories in the catalog |
| Storefront impact | Appears in mega-menu / sidebar nav | Appears in browse/search results |
| Overlap | A category can be both navigational and catalog | Same category record |

To make a category appear in navigation, set `IsNavigational = true`:

```apex
ProductCategory navCategory = [
    SELECT Id, IsNavigational
    FROM ProductCategory
    WHERE Id = :categoryId
    WITH SECURITY_ENFORCED
];
navCategory.IsNavigational = true;
update navCategory;
```

Categories with `IsNavigational = false` are still browsable via direct URL
or search but won't appear in the navigation menu.

---

## Category-Based Entitlements

Entitlements in B2B Commerce are product-level, not category-level. To
restrict visibility for an entire category, add all products in that
category to an entitlement policy.

### Bulk Entitlement by Category

```apex
public class CategoryEntitlementService {
    public static void entitleCategory(Id categoryId, Id policyId) {
        List<ProductCategoryProduct> pcps = [
            SELECT ProductId
            FROM ProductCategoryProduct
            WHERE ProductCategoryId = :categoryId
            WITH SECURITY_ENFORCED
        ];

        Set<Id> productIds = new Set<Id>();
        for (ProductCategoryProduct pcp : pcps) {
            productIds.add(pcp.ProductId);
        }

        Set<Id> alreadyEntitled = new Set<Id>();
        for (CommerceEntitlementProduct existing : [
            SELECT ProductId
            FROM CommerceEntitlementProduct
            WHERE PolicyId = :policyId
            AND ProductId IN :productIds
            WITH SECURITY_ENFORCED
        ]) {
            alreadyEntitled.add(existing.ProductId);
        }

        List<CommerceEntitlementProduct> newEntries =
            new List<CommerceEntitlementProduct>();
        for (Id prodId : productIds) {
            if (!alreadyEntitled.contains(prodId)) {
                newEntries.add(new CommerceEntitlementProduct(
                    PolicyId  = policyId,
                    ProductId = prodId
                ));
            }
        }

        if (!newEntries.isEmpty()) {
            SObjectAccessDecision decision =
                Security.stripInaccessible(AccessType.CREATABLE, newEntries);
            insert decision.getRecords();
        }
    }
}
```

---

## Bulk Category Operations

### Moving Products Between Categories

```apex
public class CategoryMoveService {
    public static void moveProducts(
        Id sourceCategoryId,
        Id targetCategoryId,
        List<Id> productIds
    ) {
        List<ProductCategoryProduct> toDelete = [
            SELECT Id
            FROM ProductCategoryProduct
            WHERE ProductCategoryId = :sourceCategoryId
            AND ProductId IN :productIds
            WITH SECURITY_ENFORCED
        ];
        delete toDelete;

        List<ProductCategoryProduct> toInsert =
            new List<ProductCategoryProduct>();
        Integer sortOrder = 0;
        for (Id prodId : productIds) {
            sortOrder += 10;
            toInsert.add(new ProductCategoryProduct(
                ProductCategoryId = targetCategoryId,
                ProductId         = prodId,
                SortOrder         = sortOrder
            ));
        }

        SObjectAccessDecision decision =
            Security.stripInaccessible(AccessType.CREATABLE, toInsert);
        insert decision.getRecords();
    }
}
```

### Deleting an Empty Category

```apex
public class CategoryDeleteService {
    public static void deleteIfEmpty(Id categoryId) {
        Integer productCount = [
            SELECT COUNT()
            FROM ProductCategoryProduct
            WHERE ProductCategoryId = :categoryId
            WITH SECURITY_ENFORCED
        ];

        Integer childCount = [
            SELECT COUNT()
            FROM ProductCategory
            WHERE ParentCategoryId = :categoryId
            WITH SECURITY_ENFORCED
        ];

        if (productCount == 0 && childCount == 0) {
            ProductCategory cat = [
                SELECT Id FROM ProductCategory
                WHERE Id = :categoryId
                WITH SECURITY_ENFORCED
            ];
            delete cat;
        }
    }
}
```

---

## Category Tree Display in LWC

### Fetching the Tree via Apex Controller

```apex
public with sharing class CategoryTreeController {
    @AuraEnabled(cacheable=true)
    public static List<CategoryNode> getCategoryTree(Id catalogId) {
        List<ProductCategory> categories = [
            SELECT Id, Name, ParentCategoryId, SortOrder,
                   (SELECT Id FROM ProductCategoryProducts)
            FROM ProductCategory
            WHERE CatalogId = :catalogId
            WITH SECURITY_ENFORCED
            ORDER BY SortOrder ASC
        ];

        Map<Id, CategoryNode> nodeMap = new Map<Id, CategoryNode>();
        List<CategoryNode> roots = new List<CategoryNode>();

        for (ProductCategory cat : categories) {
            CategoryNode node = new CategoryNode();
            node.id = cat.Id;
            node.name = cat.Name;
            node.productCount = cat.ProductCategoryProducts.size();
            node.children = new List<CategoryNode>();
            nodeMap.put(cat.Id, node);
        }

        for (ProductCategory cat : categories) {
            CategoryNode node = nodeMap.get(cat.Id);
            if (cat.ParentCategoryId == null) {
                roots.add(node);
            } else if (nodeMap.containsKey(cat.ParentCategoryId)) {
                nodeMap.get(cat.ParentCategoryId).children.add(node);
            }
        }
        return roots;
    }

    public class CategoryNode {
        @AuraEnabled public Id id;
        @AuraEnabled public String name;
        @AuraEnabled public Integer productCount;
        @AuraEnabled public List<CategoryNode> children;
    }
}
```

### LWC Component

```html
<!-- categoryTree.html -->
<template>
    <lightning-tree-grid
        columns={columns}
        data={treeData}
        key-field="id"
        hide-checkbox-column>
    </lightning-tree-grid>
</template>
```

```javascript
// categoryTree.js
import { LightningElement, wire, api } from 'lwc';
import getCategoryTree from '@salesforce/apex/CategoryTreeController.getCategoryTree';

export default class CategoryTree extends LightningElement {
    @api catalogId;
    treeData = [];
    columns = [
        { label: 'Category', fieldName: 'name', type: 'text' },
        { label: 'Products', fieldName: 'productCount', type: 'number' }
    ];

    @wire(getCategoryTree, { catalogId: '$catalogId' })
    wiredCategories({ data, error }) {
        if (data) {
            this.treeData = this.flattenTree(data);
        }
    }

    flattenTree(nodes) {
        return nodes.map(node => ({
            ...node,
            _children: node.children?.length ? this.flattenTree(node.children) : undefined
        }));
    }
}
```

---

## Category URL Slugs and SEO

B2B Commerce on LWR generates category page URLs using the category Id by
default. For SEO-friendly URLs, configure URL slugs in Experience Builder.

### Setting URL Slugs

1. Open **Experience Builder** for your store.
2. Navigate to **Settings → SEO**.
3. Configure URL patterns for category pages:
   - Pattern: `/category/{categoryName}`
   - The platform auto-generates slugs from category names.

### Programmatic Slug Management

URL slugs for Experience Cloud pages are managed via `NavigationMenuItem`
and page routing configuration, not directly on `ProductCategory`. For
custom slug logic, override the category page route in Experience Builder
and use a custom LWC to resolve the slug to a category Id.

### SEO Metadata

- Set `Description` on each `ProductCategory` for meta description tags.
- Category images serve as Open Graph images when shared.
- Ensure navigation categories have concise, keyword-rich names.
- Avoid duplicate category names across different branches of the tree.
