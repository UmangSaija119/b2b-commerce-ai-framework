# CRUD/FLS Enforcement Reference

## WITH SECURITY_ENFORCED in SOQL

The `WITH SECURITY_ENFORCED` clause is the simplest way to enforce field- and object-level security in SOQL queries. If the running user lacks read access to any object or field in the query, the platform throws a `System.QueryException`.

### Basic Usage

```apex
List<Product2> products = [
    SELECT Id, Name, StockKeepingUnit, Description
    FROM Product2
    WHERE IsActive = true
    WITH SECURITY_ENFORCED
];
```

### Subqueries

`WITH SECURITY_ENFORCED` applies to the outermost query and all subqueries:

```apex
List<Order> orders = [
    SELECT Id, OrderNumber, TotalAmount, Status,
        (SELECT Id, Product2Id, UnitPrice, Quantity FROM OrderItems)
    FROM Order
    WHERE AccountId = :accountId
    WITH SECURITY_ENFORCED
];
```

### Aggregate Queries

```apex
List<AggregateResult> totals = [
    SELECT AccountId, SUM(TotalAmount) totalAmt
    FROM Order
    WHERE Status = 'Activated'
    WITH SECURITY_ENFORCED
    GROUP BY AccountId
];
```

### Limitations

| Limitation | Workaround |
|---|---|
| Throws exception on access violation (all-or-nothing) | Use `Security.stripInaccessible()` for graceful degradation |
| Cannot be used with `FOR UPDATE` | Use `stripInaccessible` on query results instead |
| Cannot be used in some polymorphic relationship queries | Query base object separately and filter in Apex |
| Does not enforce sharing rules (only FLS) | Combine with `with sharing` on the class |

### When to Use vs. Alternatives

| Scenario | Recommended Approach |
|---|---|
| Standard SOQL returning data to UI | `WITH SECURITY_ENFORCED` |
| Query where partial field access is acceptable | `Security.stripInaccessible(AccessType.READABLE, results)` |
| Dynamic SOQL | `Security.stripInaccessible()` on results |
| System-level background processing | `without sharing` class with documented justification |

## Security.stripInaccessible() Patterns

`Security.stripInaccessible()` removes fields the running user cannot access, rather than throwing an exception. It returns an `SObjectAccessDecision` containing sanitized records.

### Read Operations

```apex
List<Order> orders = [
    SELECT Id, OrderNumber, TotalAmount, Status,
           BillingStreet, BillingCity, BillingCountry
    FROM Order
    WHERE AccountId = :accountId
];

SObjectAccessDecision decision = Security.stripInaccessible(
    AccessType.READABLE, orders
);
List<Order> safeOrders = (List<Order>) decision.getRecords();
```

Fields the user cannot read are silently removed from the returned records. Check which fields were stripped:

```apex
Map<String, Set<String>> removedFields = decision.getRemovedFields();
if (removedFields.containsKey('Order')) {
    System.debug('Stripped fields: ' + removedFields.get('Order'));
}
```

### Create Operations

```apex
List<CartItem> newItems = new List<CartItem>();
for (ProductSelection sel : selections) {
    newItems.add(new CartItem(
        CartId     = cartId,
        Product2Id = sel.productId,
        Quantity   = sel.quantity,
        ListPrice  = sel.price,
        SalesPrice = sel.price,
        Type       = 'Product'
    ));
}

SObjectAccessDecision decision = Security.stripInaccessible(
    AccessType.CREATABLE, newItems
);
insert decision.getRecords();
```

### Update Operations

```apex
List<CartItem> itemsToUpdate = [
    SELECT Id, Quantity, SalesPrice
    FROM CartItem
    WHERE CartId = :cartId
    WITH SECURITY_ENFORCED
];

for (CartItem item : itemsToUpdate) {
    item.Quantity = newQuantityMap.get(item.Id);
}

SObjectAccessDecision decision = Security.stripInaccessible(
    AccessType.UPDATABLE, itemsToUpdate
);
update decision.getRecords();
```

### Upsert Pattern

`stripInaccessible` does not support `AccessType.UPSERTABLE`. Separate new records (Id == null) from existing records, then apply `CREATABLE` to inserts and `UPDATABLE` to updates independently.

## Schema Describe for Runtime Checks

Use `Schema.DescribeSObjectResult` and `Schema.DescribeFieldResult` for granular permission checks at runtime.

### Object-Level Checks

```apex
Schema.DescribeSObjectResult orderDescribe = Order.SObjectType.getDescribe();

if (!orderDescribe.isAccessible()) {
    throw new SecurityException('Insufficient access to Order object');
}

if (!orderDescribe.isCreateable()) {
    throw new SecurityException('Cannot create Order records');
}

if (!orderDescribe.isDeletable()) {
    throw new SecurityException('Cannot delete Order records');
}
```

### Field-Level Checks

```apex
Schema.DescribeFieldResult totalField =
    Order.TotalAmount.getDescribe();

Boolean canRead   = totalField.isAccessible();
Boolean canCreate = totalField.isCreateable();
Boolean canUpdate = totalField.isUpdateable();

if (!canRead) {
    throw new SecurityException('Cannot read TotalAmount field');
}
```

### Bulk Field Check and Delete Guard

```apex
public class FieldAccessChecker {

    public static void assertFieldsReadable(
        Schema.SObjectType objectType,
        List<Schema.SObjectField> fields
    ) {
        Schema.DescribeSObjectResult objDesc = objectType.getDescribe();
        if (!objDesc.isAccessible()) {
            throw new SecurityException('No read access to ' + objDesc.getName());
        }
        List<String> blocked = new List<String>();
        for (Schema.SObjectField f : fields) {
            if (!f.getDescribe().isAccessible()) {
                blocked.add(f.getDescribe().getName());
            }
        }
        if (!blocked.isEmpty()) {
            throw new SecurityException('No access to: ' + String.join(blocked, ', '));
        }
    }

    public static void safeDelete(List<SObject> records) {
        if (records.isEmpty()) return;
        if (!records[0].getSObjectType().getDescribe().isDeletable()) {
            throw new SecurityException('Delete not permitted');
        }
        delete records;
    }
}
```

## Lightning Data Service — Automatic Security

LWC components that use Lightning Data Service (LDS) wire adapters get automatic CRUD/FLS enforcement. The platform checks the running user's permissions before returning data.

### Wire Adapters with Built-In FLS

| Adapter | Module | Auto FLS |
|---|---|---|
| `getRecord` | `lightning/uiRecordApi` | Yes |
| `getRecords` | `lightning/uiRecordApi` | Yes |
| `createRecord` | `lightning/uiRecordApi` | Yes |
| `updateRecord` | `lightning/uiRecordApi` | Yes |
| `deleteRecord` | `lightning/uiRecordApi` | Yes |
| `getListUi` | `lightning/uiListApi` | Yes |
| `getObjectInfo` | `lightning/uiObjectInfoApi` | Yes |

```javascript
import { LightningElement, wire } from 'lwc';
import { getRecord, getFieldValue } from 'lightning/uiRecordApi';
import ORDER_NUMBER from '@salesforce/schema/Order.OrderNumber';
import TOTAL_AMOUNT from '@salesforce/schema/Order.TotalAmount';

export default class OrderDetail extends LightningElement {
    recordId;

    @wire(getRecord, {
        recordId: '$recordId',
        fields: [ORDER_NUMBER, TOTAL_AMOUNT]
    })
    order;

    get orderNumber() {
        return getFieldValue(this.order.data, ORDER_NUMBER);
    }
}
```

### Apex Controllers Called from LWC

When LWC calls `@AuraEnabled` Apex methods, FLS is **not** automatically enforced. The Apex method must enforce security:

```apex
public with sharing class OrderController {

    @AuraEnabled(cacheable=true)
    public static List<Order> getAccountOrders(Id accountId) {
        return [
            SELECT Id, OrderNumber, TotalAmount, Status, CreatedDate
            FROM Order
            WHERE AccountId = :accountId
            WITH SECURITY_ENFORCED
            ORDER BY CreatedDate DESC
            LIMIT 50
        ];
    }
}
```

## Custom Permission Checks

Custom permissions provide feature-level access control beyond standard CRUD/FLS.

### Check Custom Permission in Apex

```apex
Boolean canApproveOrders = FeatureManagement.checkPermission('Approve_B2B_Orders');

if (!canApproveOrders) {
    throw new SecurityException('You do not have permission to approve orders');
}
```

### Check Custom Permission in LWC

```javascript
import hasApprovePermission from '@salesforce/customPermission/Approve_B2B_Orders';

export default class OrderApproval extends LightningElement {
    get canApprove() {
        return hasApprovePermission;
    }
}
```

```html
<template>
    <template if:true={canApprove}>
        <lightning-button label="Approve Order" onclick={handleApprove}>
        </lightning-button>
    </template>
</template>
```

## Security Review Checklist for Apex Code

Run through this checklist before submitting Apex for deployment or security review.

### Query Security

- [ ] Every SOQL query uses `WITH SECURITY_ENFORCED` or results pass through `stripInaccessible`
- [ ] No dynamic SOQL without `String.escapeSingleQuotes()` on user input
- [ ] Aggregate queries enforce FLS on grouped/aggregated fields
- [ ] Subqueries are covered by the outer `WITH SECURITY_ENFORCED`
- [ ] `FOR UPDATE` queries use `stripInaccessible` since `WITH SECURITY_ENFORCED` is incompatible

### DML Security

- [ ] All inserts use `Security.stripInaccessible(AccessType.CREATABLE, records)`
- [ ] All updates use `Security.stripInaccessible(AccessType.UPDATABLE, records)`
- [ ] All deletes check `isDeletable()` first
- [ ] Upserts separate new and existing records for proper access type checks

### Class Sharing

- [ ] Default classes use `with sharing`
- [ ] Every `without sharing` class has a code comment justifying the bypass
- [ ] `inherited sharing` used for utility classes called from both contexts
- [ ] Controllers exposed to LWC always use `with sharing`

### Integration Security

- [ ] All HTTP callouts use Named Credentials — no hardcoded endpoints or tokens
- [ ] Callout responses validated before processing
- [ ] Error handling does not expose internal system details to callers

### Data Exposure

- [ ] `@AuraEnabled` methods do not return more fields than the UI needs
- [ ] Sensitive fields (payment, PII) are not included in cacheable methods
- [ ] `@AuraEnabled(cacheable=true)` not used for sensitive or volatile data
- [ ] Debug logs do not contain PII, tokens, or credentials
