# Apex Test Patterns for B2B Commerce

## Test Class Structure

Every Apex test class follows a consistent structure:

```apex
@IsTest
private class MyServiceTest {

    @TestSetup
    static void setupTestData() {
        // Runs once before all test methods.
        // Insert shared test data using TestDataFactory.
        // Data is rolled back after each test method automatically.
    }

    @IsTest
    static void shouldDoExpectedThing_positiveCase() {
        // Arrange
        Account acc = [SELECT Id FROM Account LIMIT 1];

        // Act
        Test.startTest();
        Result result = MyService.doSomething(acc.Id);
        Test.stopTest();

        // Assert
        System.assertNotEquals(null, result, 'Result should not be null');
        System.assertEquals('Expected', result.status, 'Status should match');
    }
}
```

### Key Annotations

| Annotation | Purpose |
|---|---|
| `@IsTest` | Marks class or method as test-only; does not count against code coverage |
| `@TestSetup` | Runs once per class; creates shared data for all test methods |
| `@IsTest(SeeAllData=false)` | Default — test sees only data it creates (always use this) |
| `@TestVisible` | Exposes private members to test classes without making them public |

### Naming Conventions

- Class: `{ClassUnderTest}Test` — e.g., `CartServiceTest`
- Method: `should{Expected}_{scenario}` — e.g., `shouldCreateCart_positiveCase`

## B2B Commerce Test Data Setup Chain

B2B Commerce tests require a specific data hierarchy. The `@TestSetup` method must build this chain in order:

```apex
@TestSetup
static void setupTestData() {
    // 1. WebStore
    WebStore store = TestDataFactory.createWebStore();

    // 2. Buyer Account
    Account acc = TestDataFactory.createBuyerAccount();

    // 3. Buyer Group with store and account membership
    TestDataFactory.createBuyerGroupWithMembers(store.Id, acc.Id);

    // 4. Products with standard + custom pricebook entries
    List<Product2> products = TestDataFactory.createProductsWithPricing(
        store.Id, 5
    );

    // 5. Entitlements
    TestDataFactory.createEntitlementPolicy(
        store.Id,
        new Map<Id, Product2>(products).keySet()
    );

    // 6. Cart with items (optional — only for cart/checkout tests)
    List<Id> productIds = new List<Id>();
    for (Product2 p : products) {
        productIds.add(p.Id);
    }
    TestDataFactory.createCartWithItems(store.Id, acc.Id, productIds);
}
```

### Minimal Setup per Test Area

| Test Area | Required Setup Objects |
|---|---|
| Product / Catalog | WebStore, Product2, ProductCategory |
| Pricing | + PricebookEntry (Standard + Custom), WebStorePricebook |
| Entitlement | + CommerceEntitlementPolicy, CommerceEntitlementProduct |
| Cart | + Account, BuyerGroup, BuyerGroupMember, WebCart, CartDeliveryGroup, CartItem |
| Checkout | Full chain above |
| Order | Full chain + Order, OrderItem |

## Product and Pricing Test Data

```apex
@TestSetup
static void setupPricingData() {
    Product2 product = new Product2(
        Name              = 'Test Widget',
        StockKeepingUnit  = 'WIDGET-001',
        IsActive          = true
    );
    insert product;

    Id standardPBId = Test.getStandardPricebookId();
    PricebookEntry stdEntry = new PricebookEntry(
        Pricebook2Id = standardPBId,
        Product2Id   = product.Id,
        UnitPrice    = 100.00,
        IsActive     = true
    );
    insert stdEntry;

    Pricebook2 customPB = new Pricebook2(
        Name     = 'Test Contract PB',
        IsActive = true
    );
    insert customPB;

    PricebookEntry customEntry = new PricebookEntry(
        Pricebook2Id = customPB.Id,
        Product2Id   = product.Id,
        UnitPrice    = 85.00,
        IsActive     = true
    );
    insert customEntry;
}
```

## Cart and Checkout Test Scenarios

### Add to Cart

```apex
@IsTest
static void shouldAddItemToCart_positiveCase() {
    Account acc     = [SELECT Id FROM Account LIMIT 1];
    WebStore store  = [SELECT Id FROM WebStore LIMIT 1];
    Product2 prod   = [SELECT Id FROM Product2 LIMIT 1];

    Test.startTest();
    WebCart cart = CartService.addToCart(store.Id, acc.Id, prod.Id, 3);
    Test.stopTest();

    System.assertNotEquals(null, cart.Id, 'Cart should be created');
    List<CartItem> items = [
        SELECT Id, Quantity FROM CartItem
        WHERE CartId = :cart.Id
        WITH SECURITY_ENFORCED
    ];
    System.assertEquals(1, items.size(), 'Should have one cart item');
    System.assertEquals(3, items[0].Quantity, 'Quantity should be 3');
}
```

### Cart Validation

```apex
@IsTest
static void shouldRejectEmptyCart() {
    WebCart emptyCart = [SELECT Id FROM WebCart WHERE TotalProductCount = 0 LIMIT 1];

    Test.startTest();
    try {
        CartValidationService.validate(emptyCart.Id);
        System.assert(false, 'Expected CartValidationException');
    } catch (CartValidationException e) {
        System.assert(
            e.getMessage().contains('Cart is empty'),
            'Error should mention empty cart'
        );
    }
    Test.stopTest();
}
```

### Checkout Extension

```apex
@IsTest
static void shouldCalculateShipping() {
    WebCart cart = [SELECT Id FROM WebCart LIMIT 1];

    Test.setMock(HttpCalloutMock.class, new ShippingMockResponse());

    Test.startTest();
    sfdc_checkout.IntegrationStatus status =
        new CustomShippingCalculator().startCartProcessAsync(null, cart.Id);
    Test.stopTest();

    System.assertEquals(
        sfdc_checkout.IntegrationStatus.Status.SUCCESS,
        status.status,
        'Shipping calculation should succeed'
    );

    List<CartDeliveryGroupMethod> methods = [
        SELECT ShippingFee FROM CartDeliveryGroupMethod
        WHERE CartDeliveryGroup.CartId = :cart.Id
        WITH SECURITY_ENFORCED
    ];
    System.assert(!methods.isEmpty(), 'Shipping method should be created');
}
```

## HttpCalloutMock for Gateway Tests

Implement `HttpCalloutMock` to simulate external API responses for payment, tax, and shipping providers.

### Single-Response Mock

```apex
@IsTest
private class PaymentGatewayMock implements HttpCalloutMock {
    private Integer statusCode;
    private String body;

    public PaymentGatewayMock(Integer statusCode, String body) {
        this.statusCode = statusCode;
        this.body       = body;
    }

    public HttpResponse respond(HttpRequest req) {
        HttpResponse res = new HttpResponse();
        res.setStatusCode(this.statusCode);
        res.setHeader('Content-Type', 'application/json');
        res.setBody(this.body);
        return res;
    }
}
```

### Multi-Endpoint Mock

```apex
@IsTest
private class MultiEndpointMock implements HttpCalloutMock {
    private Map<String, HttpResponse> responseMap;

    public MultiEndpointMock(Map<String, HttpResponse> responseMap) {
        this.responseMap = responseMap;
    }

    public HttpResponse respond(HttpRequest req) {
        String endpoint = req.getEndpoint();
        for (String key : responseMap.keySet()) {
            if (endpoint.contains(key)) {
                return responseMap.get(key);
            }
        }
        HttpResponse defaultRes = new HttpResponse();
        defaultRes.setStatusCode(404);
        defaultRes.setBody('{"error":"No mock configured for ' + endpoint + '"}');
        return defaultRes;
    }
}
```

### Usage in Tests

```apex
@IsTest
static void shouldAuthorizePayment_success() {
    String mockBody = '{"transactionId":"txn_001","status":"authorized","amount":150.00}';
    Test.setMock(HttpCalloutMock.class, new PaymentGatewayMock(200, mockBody));

    Test.startTest();
    PaymentResult result = PaymentService.authorize(cartId, 150.00, 'tok_abc');
    Test.stopTest();

    System.assertEquals('authorized', result.status);
    System.assertEquals('txn_001', result.transactionId);
}

@IsTest
static void shouldHandlePaymentDecline() {
    String mockBody = '{"error":"card_declined","message":"Insufficient funds"}';
    Test.setMock(HttpCalloutMock.class, new PaymentGatewayMock(402, mockBody));

    Test.startTest();
    try {
        PaymentService.authorize(cartId, 150.00, 'tok_bad');
        System.assert(false, 'Expected PaymentException');
    } catch (PaymentException e) {
        System.assert(e.getMessage().contains('declined'));
    }
    Test.stopTest();
}
```

## StubProvider for Complex Mocking

Use `System.StubProvider` to mock Apex interfaces and classes without real DML:

```apex
@IsTest
private class PricingServiceStub implements System.StubProvider {

    public Object handleMethodCall(
        Object stubbedObject,
        String stubbedMethodName,
        Type returnType,
        List<Type> listOfParamTypes,
        List<String> listOfParamNames,
        List<Object> listOfArgs
    ) {
        if (stubbedMethodName == 'calculatePrice') {
            Id productId = (Id) listOfArgs[0];
            return 42.00;
        }
        return null;
    }
}
```

### Using the Stub

```apex
@IsTest
static void shouldUsePricingStub() {
    PricingService mockPricing = (PricingService) Test.createStub(
        PricingService.class, new PricingServiceStub()
    );

    Test.startTest();
    Decimal price = mockPricing.calculatePrice(fakeProductId);
    Test.stopTest();

    System.assertEquals(42.00, price, 'Stub should return mocked price');
}
```

## Governor Limit Reset with Test.startTest / Test.stopTest

`Test.startTest()` resets governor limits to a fresh context. Always wrap the method under test:

```apex
@IsTest
static void shouldRespectGovernorLimits() {
    // Setup that consumes governor limits (SOQL, DML)
    List<Product2> products = TestDataFactory.createProducts(50);

    // Reset limits — the method under test gets a fresh budget
    Test.startTest();
    PricingService.recalculateAll(new Map<Id, Product2>(products).keySet());
    Test.stopTest();

    // Assert after stopTest — async work (future, queueable, batch) completes here
    System.assertEquals(50, [SELECT COUNT() FROM PricebookEntry WHERE IsActive = true]);
}
```

## Bulk Testing Patterns

Trigger handlers and services must work with 200+ records (Salesforce bulk API batch size):

```apex
@IsTest
static void shouldHandleBulkInsert_200Records() {
    List<Product2> products = new List<Product2>();
    for (Integer i = 0; i < 200; i++) {
        products.add(new Product2(
            Name             = 'Bulk Product ' + i,
            StockKeepingUnit = 'BULK-' + String.valueOf(i).leftPad(4, '0'),
            IsActive         = true
        ));
    }

    Test.startTest();
    insert products;
    Test.stopTest();

    System.assertEquals(
        200,
        [SELECT COUNT() FROM Product2 WHERE StockKeepingUnit LIKE 'BULK-%'],
        'All 200 products should be inserted'
    );
}

@IsTest
static void shouldProcessBulkOrders_200Records() {
    List<Order> orders = TestDataFactory.createOrders(200);

    Test.startTest();
    OrderService.activateOrders(new Map<Id, Order>(orders).keySet());
    Test.stopTest();

    System.assertEquals(
        200,
        [SELECT COUNT() FROM Order WHERE Status = 'Activated'],
        'All 200 orders should be activated'
    );
}
```

## Permission-Based Testing with System.runAs

Test that CRUD/FLS enforcement works correctly for different user profiles:

```apex
@IsTest
static void shouldEnforceBuyerAccess() {
    User buyerUser = TestDataFactory.createBuyerUser();

    System.runAs(buyerUser) {
        Test.startTest();
        List<Product2> visible = ProductSelector.getEntitledProducts(
            buyerUser.AccountId
        );
        Test.stopTest();

        System.assert(!visible.isEmpty(), 'Buyer should see entitled products');
    }
}

@IsTest
static void shouldBlockUnentitledProducts() {
    User buyerUser = TestDataFactory.createBuyerUser();
    Product2 unentitled = TestDataFactory.createProduct('Unentitled Widget');

    System.runAs(buyerUser) {
        Test.startTest();
        List<Product2> visible = ProductSelector.getEntitledProducts(
            buyerUser.AccountId
        );
        Test.stopTest();

        Set<Id> visibleIds = new Set<Id>();
        for (Product2 p : visible) {
            visibleIds.add(p.Id);
        }
        System.assert(
            !visibleIds.contains(unentitled.Id),
            'Buyer should not see unentitled product'
        );
    }
}
```

### Creating Test Users

```apex
public static User createBuyerUser() {
    Profile buyerProfile = [
        SELECT Id FROM Profile
        WHERE Name = 'B2B Commerce Buyer User'
        LIMIT 1
    ];

    String uniqueKey = String.valueOf(Datetime.now().getTime());
    User u = new User(
        Alias            = 'buyer' + uniqueKey.right(4),
        Email            = 'buyer' + uniqueKey + '@test.example.com',
        EmailEncodingKey = 'UTF-8',
        LastName         = 'TestBuyer',
        LanguageLocaleKey = 'en_US',
        LocaleSidKey     = 'en_US',
        ProfileId        = buyerProfile.Id,
        TimeZoneSidKey   = 'America/New_York',
        UserName         = 'buyer' + uniqueKey + '@test.example.com'
    );
    insert u;
    return u;
}
```

## Negative Test Patterns

### Expected Exception

```apex
@IsTest
static void shouldThrowOnNullCartId() {
    Test.startTest();
    try {
        CartService.getCart(null);
        System.assert(false, 'Expected CartException for null cart ID');
    } catch (CartException e) {
        System.assert(
            e.getMessage().contains('Cart ID is required'),
            'Error message should indicate missing cart ID'
        );
    }
    Test.stopTest();
}
```

### Invalid Input

```apex
@IsTest
static void shouldRejectNegativeQuantity() {
    WebCart cart   = [SELECT Id FROM WebCart LIMIT 1];
    Product2 prod = [SELECT Id FROM Product2 LIMIT 1];

    Test.startTest();
    try {
        CartService.updateQuantity(cart.Id, prod.Id, -5);
        System.assert(false, 'Expected CartException for negative quantity');
    } catch (CartException e) {
        System.assert(e.getMessage().contains('positive'));
    }
    Test.stopTest();
}
```

### Unauthorized Access

```apex
@IsTest
static void shouldBlockDeleteWithoutPermission() {
    User restrictedUser = TestDataFactory.createRestrictedUser();
    Order ord = [SELECT Id FROM Order LIMIT 1];

    System.runAs(restrictedUser) {
        Test.startTest();
        try {
            OrderService.deleteOrder(ord.Id);
            System.assert(false, 'Expected SecurityException');
        } catch (SecurityException e) {
            System.assert(e.getMessage().contains('delete'));
        }
        Test.stopTest();
    }
}
```

## Async Test Patterns

### Batch Apex

```apex
@IsTest
static void shouldProcessBatch() {
    List<Order> orders = TestDataFactory.createOrders(500);

    Test.startTest();
    Id batchId = Database.executeBatch(new OrderSyncBatch(), 200);
    Test.stopTest();

    // After stopTest(), the batch execute() has completed
    List<Order> synced = [
        SELECT Id, ExternalId__c FROM Order
        WHERE ExternalId__c != null
    ];
    System.assertEquals(500, synced.size(), 'All orders should be synced');
}
```

### Queueable

```apex
@IsTest
static void shouldExecuteQueueable() {
    Map<Id, Decimal> priceUpdates = new Map<Id, Decimal>();
    for (Product2 p : [SELECT Id FROM Product2]) {
        priceUpdates.put(p.Id, 99.99);
    }

    Test.startTest();
    System.enqueueJob(new PriceUpdateQueueable(priceUpdates));
    Test.stopTest();

    List<PricebookEntry> entries = [
        SELECT UnitPrice FROM PricebookEntry WHERE UnitPrice = 99.99
    ];
    System.assert(!entries.isEmpty(), 'Prices should be updated');
}
```

### Future Method

```apex
@IsTest
static void shouldCallExternalSystemAsync() {
    Test.setMock(HttpCalloutMock.class, new ERPSyncMock());
    Order ord = [SELECT Id FROM Order LIMIT 1];

    Test.startTest();
    OrderSyncService.syncToERPAsync(ord.Id);
    Test.stopTest();

    Order updated = [SELECT ExternalId__c FROM Order WHERE Id = :ord.Id];
    System.assertNotEquals(null, updated.ExternalId__c, 'External ID should be set');
}
```

## Full Test Class Example: CartService

```apex
@IsTest
private class CartServiceTest {

    @TestSetup
    static void setupTestData() {
        WebStore store = TestDataFactory.createWebStore();
        Account acc    = TestDataFactory.createBuyerAccount();
        TestDataFactory.createBuyerGroupWithMembers(store.Id, acc.Id);

        List<Product2> products = TestDataFactory.createProductsWithPricing(store.Id, 3);
        List<Id> productIds = new List<Id>();
        for (Product2 p : products) {
            productIds.add(p.Id);
        }
        TestDataFactory.createEntitlementPolicy(
            store.Id,
            new Set<Id>(productIds)
        );
    }

    @IsTest
    static void shouldCreateNewCart() {
        Account acc    = [SELECT Id FROM Account LIMIT 1];
        WebStore store = [SELECT Id FROM WebStore LIMIT 1];
        Product2 prod  = [SELECT Id FROM Product2 LIMIT 1];

        Test.startTest();
        WebCart cart = CartService.addToCart(store.Id, acc.Id, prod.Id, 1);
        Test.stopTest();

        System.assertNotEquals(null, cart.Id);
        System.assertEquals('Active', [SELECT Status FROM WebCart WHERE Id = :cart.Id].Status);
    }

    @IsTest
    static void shouldAddMultipleItems() {
        Account acc    = [SELECT Id FROM Account LIMIT 1];
        WebStore store = [SELECT Id FROM WebStore LIMIT 1];
        List<Product2> prods = [SELECT Id FROM Product2];

        Test.startTest();
        WebCart cart = null;
        for (Product2 p : prods) {
            cart = CartService.addToCart(store.Id, acc.Id, p.Id, 2);
        }
        Test.stopTest();

        Integer itemCount = [SELECT COUNT() FROM CartItem WHERE CartId = :cart.Id];
        System.assertEquals(prods.size(), itemCount, 'All products should be in cart');
    }

    @IsTest
    static void shouldThrowOnNullAccount() {
        WebStore store = [SELECT Id FROM WebStore LIMIT 1];
        Product2 prod  = [SELECT Id FROM Product2 LIMIT 1];

        Test.startTest();
        try {
            CartService.addToCart(store.Id, null, prod.Id, 1);
            System.assert(false, 'Expected CartException');
        } catch (CartException e) {
            System.assert(e.getMessage().contains('Account'));
        }
        Test.stopTest();
    }

    @IsTest
    static void shouldRejectZeroQuantity() {
        Account acc    = [SELECT Id FROM Account LIMIT 1];
        WebStore store = [SELECT Id FROM WebStore LIMIT 1];
        Product2 prod  = [SELECT Id FROM Product2 LIMIT 1];

        Test.startTest();
        try {
            CartService.addToCart(store.Id, acc.Id, prod.Id, 0);
            System.assert(false, 'Expected CartException for zero quantity');
        } catch (CartException e) {
            System.assert(e.getMessage().contains('quantity'));
        }
        Test.stopTest();
    }
}
```

## Full Test Class Example: OrderService

```apex
@IsTest
private class OrderServiceTest {

    @TestSetup
    static void setupTestData() {
        WebStore store = TestDataFactory.createWebStore();
        Account acc    = TestDataFactory.createBuyerAccount();
        TestDataFactory.createBuyerGroupWithMembers(store.Id, acc.Id);
        TestDataFactory.createProductsWithPricing(store.Id, 2);
        TestDataFactory.createOrder(store.Id, acc.Id);
    }

    @IsTest
    static void shouldActivateOrder() {
        Order ord = [SELECT Id, Status FROM Order LIMIT 1];

        Test.startTest();
        OrderService.activateOrder(ord.Id);
        Test.stopTest();

        Order updated = [SELECT Status FROM Order WHERE Id = :ord.Id];
        System.assertEquals('Activated', updated.Status);
    }

    @IsTest
    static void shouldActivateBulkOrders() {
        List<Order> orders = TestDataFactory.createOrders(200);

        Test.startTest();
        OrderService.activateOrders(new Map<Id, Order>(orders).keySet());
        Test.stopTest();

        System.assertEquals(
            200,
            [SELECT COUNT() FROM Order WHERE Status = 'Activated']
        );
    }

    @IsTest
    static void shouldThrowOnAlreadyActivatedOrder() {
        Order ord = [SELECT Id FROM Order LIMIT 1];
        ord.Status = 'Activated';
        update ord;

        Test.startTest();
        try {
            OrderService.activateOrder(ord.Id);
            System.assert(false, 'Expected OrderException');
        } catch (OrderException e) {
            System.assert(e.getMessage().contains('already activated'));
        }
        Test.stopTest();
    }

    @IsTest
    static void shouldSyncOrderToERP() {
        Test.setMock(HttpCalloutMock.class, new PaymentGatewayMock(200,
            '{"orderId":"ERP-001","status":"synced"}'
        ));
        Order ord = [SELECT Id FROM Order LIMIT 1];

        Test.startTest();
        OrderSyncService.syncToERP(ord.Id);
        Test.stopTest();

        Order synced = [SELECT ExternalId__c FROM Order WHERE Id = :ord.Id];
        System.assertEquals('ERP-001', synced.ExternalId__c);
    }
}
```
