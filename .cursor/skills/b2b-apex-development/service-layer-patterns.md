# Service Layer, Selector, Domain & Unit of Work Patterns

## Service Class Template

```apex
public with sharing class CartService {

    public static CartOperationResult addItems(
        Id cartId, List<CartItemInput> inputs
    ) {
        CartOperationResult result = new CartOperationResult();

        List<CartItem> existingItems = CartSelector.getItemsByCartId(cartId);
        Map<Id, CartItem> existingByProduct = new Map<Id, CartItem>();
        for (CartItem ci : existingItems) {
            existingByProduct.put(ci.Product2Id, ci);
        }

        List<CartItem> toInsert = new List<CartItem>();
        List<CartItem> toUpdate = new List<CartItem>();

        for (CartItemInput input : inputs) {
            if (existingByProduct.containsKey(input.productId)) {
                CartItem existing = existingByProduct.get(input.productId);
                existing.Quantity += input.quantity;
                toUpdate.add(existing);
            } else {
                toInsert.add(new CartItem(
                    CartId     = cartId,
                    Product2Id = input.productId,
                    Quantity   = input.quantity,
                    Type       = 'Product'
                ));
            }
        }

        if (!toInsert.isEmpty()) {
            SObjectAccessDecision dec = Security.stripInaccessible(
                AccessType.CREATABLE, toInsert
            );
            Database.SaveResult[] srs = Database.insert(dec.getRecords(), false);
            result.addSaveResults(srs);
        }

        if (!toUpdate.isEmpty()) {
            SObjectAccessDecision dec = Security.stripInaccessible(
                AccessType.UPDATABLE, toUpdate
            );
            Database.SaveResult[] srs = Database.update(dec.getRecords(), false);
            result.addSaveResults(srs);
        }

        return result;
    }

    public class CartItemInput {
        public Id productId;
        public Decimal quantity;
    }
}
```

### Service Method Conventions

| Convention | Example |
|---|---|
| Accept collections, not singles | `processOrders(List<Order> orders)` |
| Return typed result objects | `OrderResult createOrders(...)` |
| Static methods (stateless) | `public static OrderResult createOrders(...)` |
| Use `with sharing` | `public with sharing class OrderService` |
| Handle partial failures | Iterate `Database.SaveResult[]` |
| Bulkify from the start | Never assume single-record input |

## Operation Result Wrapper

```apex
public class CartOperationResult {
    public Boolean success { get; private set; }
    public List<String> errors { get; private set; }
    public List<Id> createdIds { get; private set; }

    public CartOperationResult() {
        this.success = true;
        this.errors = new List<String>();
        this.createdIds = new List<Id>();
    }

    public void addSaveResults(Database.SaveResult[] results) {
        for (Database.SaveResult sr : results) {
            if (sr.isSuccess()) {
                createdIds.add(sr.getId());
            } else {
                this.success = false;
                for (Database.Error err : sr.getErrors()) {
                    errors.add(err.getStatusCode() + ': ' + err.getMessage());
                }
            }
        }
    }

    public void addError(String message) {
        this.success = false;
        this.errors.add(message);
    }
}
```

## Unit of Work Pattern

Collects all DML operations and commits them in a single transaction at the end of the service method.

```apex
public class UnitOfWork {
    private List<SObject> toInsert = new List<SObject>();
    private List<SObject> toUpdate = new List<SObject>();
    private List<SObject> toDelete = new List<SObject>();

    public void registerNew(SObject record) {
        toInsert.add(record);
    }

    public void registerNew(List<SObject> records) {
        toInsert.addAll(records);
    }

    public void registerDirty(SObject record) {
        toUpdate.add(record);
    }

    public void registerDirty(List<SObject> records) {
        toUpdate.addAll(records);
    }

    public void registerDeleted(SObject record) {
        toDelete.add(record);
    }

    public void commitWork() {
        Savepoint sp = Database.setSavepoint();
        try {
            if (!toInsert.isEmpty()) {
                SObjectAccessDecision dec = Security.stripInaccessible(
                    AccessType.CREATABLE, toInsert
                );
                insert dec.getRecords();
            }
            if (!toUpdate.isEmpty()) {
                SObjectAccessDecision dec = Security.stripInaccessible(
                    AccessType.UPDATABLE, toUpdate
                );
                update dec.getRecords();
            }
            if (!toDelete.isEmpty()) {
                delete toDelete;
            }
        } catch (Exception e) {
            Database.rollback(sp);
            throw e;
        }
    }
}
```

### Usage in a Service

```apex
public static void activateOrders(Set<Id> orderIds) {
    UnitOfWork uow = new UnitOfWork();

    List<Order> orders = OrderSelector.getByIds(orderIds);
    Orders domain = new Orders(orders);
    domain.activate();

    for (Order o : domain.getRecords()) {
        uow.registerDirty(o);
    }

    uow.commitWork();
}
```

## Selector Pattern

```apex
public with sharing class CartSelector {

    public static List<CartItem> getItemsByCartId(Id cartId) {
        return [
            SELECT Id, CartId, Product2Id, Product2.StockKeepingUnit,
                   Quantity, ListPrice, SalesPrice, TotalPrice, Type
            FROM CartItem
            WHERE CartId = :cartId AND Type = 'Product'
            WITH SECURITY_ENFORCED
            ORDER BY CreatedDate
        ];
    }

    public static List<WebCart> getCartsByAccountId(Id accountId) {
        return [
            SELECT Id, Name, Status, AccountId, WebStoreId,
                   TotalProductAmount, GrandTotalAmount,
                   (SELECT Id, Product2Id, Quantity, SalesPrice
                    FROM CartItems WHERE Type = 'Product')
            FROM WebCart
            WHERE AccountId = :accountId AND Status = 'Active'
            WITH SECURITY_ENFORCED
        ];
    }

    public static Map<Id, CartItem> getItemMapByCartId(Id cartId) {
        return new Map<Id, CartItem>(getItemsByCartId(cartId));
    }
}
```

### Abstract Base Selector

```apex
public abstract class BaseSelector {

    protected abstract Schema.SObjectType getSObjectType();
    protected abstract List<Schema.SObjectField> getDefaultFields();

    protected String buildFieldList() {
        List<String> fieldNames = new List<String>();
        for (Schema.SObjectField f : getDefaultFields()) {
            fieldNames.add(f.getDescribe().getName());
        }
        return String.join(fieldNames, ', ');
    }

    protected String buildQuery(String whereClause) {
        return 'SELECT ' + buildFieldList()
             + ' FROM ' + getSObjectType().getDescribe().getName()
             + (String.isNotBlank(whereClause) ? ' WHERE ' + whereClause : '')
             + ' WITH SECURITY_ENFORCED';
    }
}
```

### Selector Conventions

| Rule | Rationale |
|---|---|
| One selector per SObject | Single source of truth for all queries on that object |
| Always `WITH SECURITY_ENFORCED` | CRUD/FLS enforcement per security standards |
| Return `List<SObject>` or `Map<Id, SObject>` | Caller decides how to consume |
| Parameterize with bind variables | Prevent SOQL injection |
| No business logic | Pure data access |
| Name methods `getXByY` | `getItemsByCartId`, `getOrdersByAccountIds` |

## Domain Layer

```apex
public class Orders {
    private List<Order> records;

    public Orders(List<Order> records) {
        this.records = records;
    }

    public List<Order> getRecords() {
        return this.records;
    }

    public void activate() {
        for (Order o : records) {
            if (o.Status == 'Draft') {
                o.Status = 'Activated';
            }
        }
    }

    public void validate() {
        for (Order o : records) {
            if (o.AccountId == null) {
                o.addError('Order must have an Account');
            }
            if (o.EffectiveDate == null) {
                o.addError('Order must have an Effective Date');
            }
        }
    }

    public List<Order> getByStatus(String status) {
        List<Order> filtered = new List<Order>();
        for (Order o : records) {
            if (o.Status == status) {
                filtered.add(o);
            }
        }
        return filtered;
    }
}
```

## Commerce-Specific Service Classes

### PricingService

```apex
public with sharing class PricingService {

    public static Map<Id, Decimal> getPricesForProducts(
        Set<Id> productIds, Id pricebookId
    ) {
        Map<Id, Decimal> priceMap = new Map<Id, Decimal>();

        List<PricebookEntry> entries = [
            SELECT Product2Id, UnitPrice
            FROM PricebookEntry
            WHERE Product2Id IN :productIds
              AND Pricebook2Id = :pricebookId
              AND IsActive = true
            WITH SECURITY_ENFORCED
        ];

        for (PricebookEntry pbe : entries) {
            priceMap.put(pbe.Product2Id, pbe.UnitPrice);
        }
        return priceMap;
    }
}
```

### InventoryService

```apex
public with sharing class InventoryService {

    public static Map<String, Decimal> checkAvailability(Set<String> skus) {
        Map<String, Decimal> availabilityMap = new Map<String, Decimal>();

        List<Product2> products = [
            SELECT StockKeepingUnit, AvailableQuantity__c
            FROM Product2
            WHERE StockKeepingUnit IN :skus AND IsActive = true
            WITH SECURITY_ENFORCED
        ];

        for (Product2 p : products) {
            availabilityMap.put(
                p.StockKeepingUnit,
                p.AvailableQuantity__c != null ? p.AvailableQuantity__c : 0
            );
        }
        return availabilityMap;
    }

    public static Map<String, Boolean> areInStock(Set<String> skus) {
        Map<String, Decimal> availability = checkAvailability(skus);
        Map<String, Boolean> result = new Map<String, Boolean>();
        for (String sku : skus) {
            Decimal qty = availability.get(sku);
            result.put(sku, qty != null && qty > 0);
        }
        return result;
    }
}
```

## B2B Extension Point Implementation

### Pricing Extension

```apex
global class CustomPricingCalculator extends commerce.PricingCartCalculator {

    global override commerce.PricingResponse calculatePricing(
        commerce.PricingRequest request
    ) {
        commerce.PricingResponse response = new commerce.PricingResponse();
        String cartId = request.getCartId();

        List<CartItem> items = CartSelector.getItemsByCartId(cartId);

        Set<Id> productIds = new Set<Id>();
        for (CartItem ci : items) {
            productIds.add(ci.Product2Id);
        }

        Map<Id, Decimal> customPrices = PricingService.getPricesForProducts(
            productIds, getEntitledPricebookId(cartId)
        );

        for (CartItem item : items) {
            commerce.PricingResponseItem ri =
                new commerce.PricingResponseItem(item.Id);

            Decimal price = customPrices.get(item.Product2Id);
            ri.setListPrice(item.ListPrice);
            ri.setSalesPrice(price != null ? price : item.ListPrice);

            response.addPricingResponseItem(ri);
        }

        return response;
    }

    private Id getEntitledPricebookId(Id cartId) {
        WebCart cart = [
            SELECT WebStore.DefaultPricebook2Id
            FROM WebCart WHERE Id = :cartId
            WITH SECURITY_ENFORCED LIMIT 1
        ];
        return cart.WebStore.DefaultPricebook2Id;
    }
}
```

### Inventory Validation Extension

```apex
global class CustomInventoryValidator extends commerce.InventoryCartCalculator {

    global override commerce.InventoryResponse calculateInventory(
        commerce.InventoryRequest request
    ) {
        commerce.InventoryResponse response = new commerce.InventoryResponse();
        String cartId = request.getCartId();

        List<CartItem> items = CartSelector.getItemsByCartId(cartId);

        Set<String> skus = new Set<String>();
        for (CartItem ci : items) {
            skus.add(ci.Product2.StockKeepingUnit);
        }

        Map<String, Decimal> availability =
            InventoryService.checkAvailability(skus);

        for (CartItem item : items) {
            commerce.InventoryResponseItem ri =
                new commerce.InventoryResponseItem(item.Id);

            String sku = item.Product2.StockKeepingUnit;
            Decimal available = availability.get(sku);

            if (available != null && available >= item.Quantity) {
                ri.setIsAvailable(true);
                ri.setAvailableQuantity(available);
            } else {
                ri.setIsAvailable(false);
                ri.setAvailableQuantity(available != null ? available : 0);
                ri.setErrorMessage('Insufficient stock for ' + sku);
            }

            response.addInventoryResponseItem(ri);
        }

        return response;
    }
}
```

## ConnectApi Wrapper Service

```apex
public with sharing class CommerceConnectService {

    public static ConnectApi.CartItem addItemToCart(
        Id webstoreId, Id cartId, Id productId, String quantity
    ) {
        ConnectApi.CartItemInput input = new ConnectApi.CartItemInput();
        input.productId = productId;
        input.quantity = quantity;
        input.type = ConnectApi.CartItemType.PRODUCT;

        return ConnectApi.CommerceCart.addItemToCart(
            webstoreId, null, cartId, input
        );
    }

    public static ConnectApi.CartSummary getCartSummary(
        Id webstoreId, Id cartId
    ) {
        return ConnectApi.CommerceCart.getCartSummary(
            webstoreId, null, cartId
        );
    }

    public static void deleteCart(Id webstoreId, Id cartId) {
        ConnectApi.CommerceCart.deleteCart(webstoreId, null, cartId);
    }
}
```

## Exception Hierarchy

```apex
public virtual class B2BCommerceException extends Exception {}

public class CartException extends B2BCommerceException {
    public Id cartId { get; private set; }

    public CartException(String message, Id cartId) {
        this(message);
        this.cartId = cartId;
    }
}

public class PricingException extends B2BCommerceException {}
public class InventoryException extends B2BCommerceException {}
public class ShippingException extends B2BCommerceException {}
public class TaxException extends B2BCommerceException {}
public class OrderException extends B2BCommerceException {}
public class IntegrationException extends B2BCommerceException {
    public Integer statusCode { get; private set; }

    public IntegrationException(String message, Integer statusCode) {
        this(message);
        this.statusCode = statusCode;
    }
}
```

## Dependency Injection

Use a lightweight factory when you need to swap implementations in tests or across environments.

```apex
public class ServiceFactory {
    private static Map<Type, Type> bindings = new Map<Type, Type>();

    public static void bind(Type iface, Type impl) {
        bindings.put(iface, impl);
    }

    public static Object newInstance(Type iface) {
        Type impl = bindings.containsKey(iface) ? bindings.get(iface) : iface;
        return impl.newInstance();
    }

    public static void reset() {
        bindings.clear();
    }
}
```

### Test Usage

```apex
@IsTest
static void testWithMockPricing() {
    ServiceFactory.bind(PricingService.class, MockPricingService.class);

    // service under test uses ServiceFactory.newInstance(PricingService.class)
    // and receives MockPricingService instead

    ServiceFactory.reset();
}
```
