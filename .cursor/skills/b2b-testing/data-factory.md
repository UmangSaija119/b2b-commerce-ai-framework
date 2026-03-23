# TestDataFactory for B2B Commerce

## TestDataFactory Class Template

```apex
@IsTest
public class TestDataFactory {

    private static Integer counter = 0;

    private static String uniqueKey() {
        counter++;
        return String.valueOf(Datetime.now().getTime()) + String.valueOf(counter);
    }

    // ─── WebStore ────────────────────────────────────────────────────

    public static WebStore createWebStore() {
        WebStore store = new WebStore(
            Name                = 'Test Store ' + uniqueKey(),
            DefaultLanguage     = 'en_US',
            Type                = 'B2B',
            PricingStrategy     = 'LowestPrice'
        );
        insert store;
        return store;
    }

    // ─── Buyer Account ───────────────────────────────────────────────

    public static Account createBuyerAccount() {
        Account acc = new Account(
            Name = 'Test Buyer Account ' + uniqueKey()
        );
        insert acc;

        BuyerAccount ba = new BuyerAccount(
            BuyerId   = acc.Id,
            Name      = acc.Name,
            IsActive  = true
        );
        insert ba;

        return acc;
    }

    public static Account createBuyerAccount(String accountName) {
        Account acc = new Account(Name = accountName);
        insert acc;

        BuyerAccount ba = new BuyerAccount(
            BuyerId   = acc.Id,
            Name      = acc.Name,
            IsActive  = true
        );
        insert ba;

        return acc;
    }

    // ─── Buyer Group with Members ────────────────────────────────────

    public static BuyerGroup createBuyerGroupWithMembers(
        Id webStoreId,
        Id accountId
    ) {
        BuyerGroup bg = new BuyerGroup(
            Name = 'Test Buyer Group ' + uniqueKey()
        );
        insert bg;

        BuyerGroupMember bgm = new BuyerGroupMember(
            BuyerGroupId = bg.Id,
            BuyerId      = accountId
        );
        insert bgm;

        WebStoreBuyerGroup wsbg = new WebStoreBuyerGroup(
            WebStoreId   = webStoreId,
            BuyerGroupId = bg.Id
        );
        insert wsbg;

        return bg;
    }

    // ─── Product with Entitlement ────────────────────────────────────

    public static Product2 createProductWithEntitlement(
        Id webStoreId,
        Id pricebookId
    ) {
        Product2 product = createProduct('Test Product');

        Id standardPBId = Test.getStandardPricebookId();
        insert new PricebookEntry(
            Pricebook2Id = standardPBId,
            Product2Id   = product.Id,
            UnitPrice    = 100.00,
            IsActive     = true
        );

        insert new PricebookEntry(
            Pricebook2Id = pricebookId,
            Product2Id   = product.Id,
            UnitPrice    = 85.00,
            IsActive     = true
        );

        CommerceEntitlementPolicy policy = getOrCreateEntitlementPolicy(
            'Test Policy', webStoreId
        );

        insert new CommerceEntitlementProduct(
            ProductId = product.Id,
            PolicyId  = policy.Id
        );

        return product;
    }

    // ─── Pricebook with Entries ──────────────────────────────────────

    public static Pricebook2 createPricebookWithEntries(List<Product2> products) {
        Id standardPBId = Test.getStandardPricebookId();

        List<PricebookEntry> stdEntries = new List<PricebookEntry>();
        for (Product2 p : products) {
            stdEntries.add(new PricebookEntry(
                Pricebook2Id = standardPBId,
                Product2Id   = p.Id,
                UnitPrice    = 100.00,
                IsActive     = true
            ));
        }
        insert stdEntries;

        Pricebook2 customPB = new Pricebook2(
            Name     = 'Test Pricebook ' + uniqueKey(),
            IsActive = true
        );
        insert customPB;

        List<PricebookEntry> customEntries = new List<PricebookEntry>();
        for (Product2 p : products) {
            customEntries.add(new PricebookEntry(
                Pricebook2Id = customPB.Id,
                Product2Id   = p.Id,
                UnitPrice    = 85.00,
                IsActive     = true
            ));
        }
        insert customEntries;

        return customPB;
    }

    public static Pricebook2 createPricebookWithEntries(
        List<Product2> products,
        Map<Id, Decimal> customPriceMap
    ) {
        Id standardPBId = Test.getStandardPricebookId();

        List<PricebookEntry> stdEntries = new List<PricebookEntry>();
        for (Product2 p : products) {
            stdEntries.add(new PricebookEntry(
                Pricebook2Id = standardPBId,
                Product2Id   = p.Id,
                UnitPrice    = 100.00,
                IsActive     = true
            ));
        }
        insert stdEntries;

        Pricebook2 customPB = new Pricebook2(
            Name     = 'Test Pricebook ' + uniqueKey(),
            IsActive = true
        );
        insert customPB;

        List<PricebookEntry> customEntries = new List<PricebookEntry>();
        for (Product2 p : products) {
            Decimal price = customPriceMap.containsKey(p.Id)
                ? customPriceMap.get(p.Id)
                : 85.00;
            customEntries.add(new PricebookEntry(
                Pricebook2Id = customPB.Id,
                Product2Id   = p.Id,
                UnitPrice    = price,
                IsActive     = true
            ));
        }
        insert customEntries;

        return customPB;
    }

    // ─── Cart with Items ─────────────────────────────────────────────

    public static WebCart createCartWithItems(
        Id webStoreId,
        Id accountId,
        List<Id> productIds
    ) {
        WebCart cart = new WebCart(
            Name       = 'Test Cart ' + uniqueKey(),
            WebStoreId = webStoreId,
            AccountId  = accountId,
            Status     = 'Active'
        );
        insert cart;

        CartDeliveryGroup cdg = new CartDeliveryGroup(
            CartId          = cart.Id,
            Name            = 'Default Delivery Group',
            DeliverToName   = 'Test Buyer',
            DeliverToStreet = '123 Commerce St',
            DeliverToCity   = 'San Francisco',
            DeliverToState  = 'CA',
            DeliverToPostalCode = '94105',
            DeliverToCountry    = 'US'
        );
        insert cdg;

        List<CartItem> items = new List<CartItem>();
        for (Id prodId : productIds) {
            items.add(new CartItem(
                CartId               = cart.Id,
                CartDeliveryGroupId  = cdg.Id,
                Product2Id           = prodId,
                Name                 = 'Cart Item',
                Type                 = 'Product',
                Quantity             = 1,
                ListPrice            = 100.00,
                SalesPrice           = 85.00,
                TotalPrice           = 85.00
            ));
        }
        insert items;

        return cart;
    }

    // ─── Order ───────────────────────────────────────────────────────

    public static Order createOrder(Id webStoreId, Id accountId) {
        Pricebook2 pb = [
            SELECT Id FROM Pricebook2
            WHERE IsStandard = true
            LIMIT 1
        ];

        Order ord = new Order(
            AccountId      = accountId,
            Status         = 'Draft',
            EffectiveDate  = Date.today(),
            Pricebook2Id   = pb.Id
        );
        insert ord;

        List<Product2> products = [
            SELECT Id FROM Product2
            WHERE IsActive = true
            LIMIT 5
        ];

        List<PricebookEntry> entries = [
            SELECT Id, Product2Id, UnitPrice
            FROM PricebookEntry
            WHERE Product2Id IN :products
              AND Pricebook2Id = :pb.Id
              AND IsActive = true
        ];

        OrderDeliveryGroup odg = new OrderDeliveryGroup(
            OrderId              = ord.Id,
            DeliverToName        = 'Test Buyer',
            DeliverToStreet      = '123 Commerce St',
            DeliverToCity        = 'San Francisco',
            DeliverToState       = 'CA',
            DeliverToPostalCode  = '94105',
            DeliverToCountry     = 'US'
        );
        insert odg;

        List<OrderItem> orderItems = new List<OrderItem>();
        for (PricebookEntry pbe : entries) {
            orderItems.add(new OrderItem(
                OrderId              = ord.Id,
                PricebookEntryId     = pbe.Id,
                Product2Id           = pbe.Product2Id,
                Quantity             = 2,
                UnitPrice            = pbe.UnitPrice,
                OrderDeliveryGroupId = odg.Id
            ));
        }
        insert orderItems;

        return ord;
    }

    public static List<Order> createOrders(Integer count) {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Pricebook2 pb = [
            SELECT Id FROM Pricebook2
            WHERE IsStandard = true
            LIMIT 1
        ];

        List<Order> orders = new List<Order>();
        for (Integer i = 0; i < count; i++) {
            orders.add(new Order(
                AccountId     = acc.Id,
                Status        = 'Draft',
                EffectiveDate = Date.today(),
                Pricebook2Id  = pb.Id
            ));
        }
        insert orders;
        return orders;
    }

    // ─── Entitlement Policy ──────────────────────────────────────────

    public static CommerceEntitlementPolicy createEntitlementPolicy(
        Id webStoreId,
        Set<Id> productIds
    ) {
        CommerceEntitlementPolicy policy = getOrCreateEntitlementPolicy(
            'Test Entitlement Policy', webStoreId
        );

        List<CommerceEntitlementProduct> entProducts = new List<CommerceEntitlementProduct>();
        for (Id prodId : productIds) {
            entProducts.add(new CommerceEntitlementProduct(
                ProductId = prodId,
                PolicyId  = policy.Id
            ));
        }
        insert entProducts;

        return policy;
    }

    private static CommerceEntitlementPolicy getOrCreateEntitlementPolicy(
        String name,
        Id webStoreId
    ) {
        List<CommerceEntitlementPolicy> existing = [
            SELECT Id FROM CommerceEntitlementPolicy
            WHERE Name = :name
            LIMIT 1
        ];
        if (!existing.isEmpty()) {
            return existing[0];
        }

        CommerceEntitlementPolicy policy = new CommerceEntitlementPolicy(
            Name        = name,
            IsActive    = true,
            CanViewPrice = true,
            CanViewProduct = true
        );
        insert policy;
        return policy;
    }

    // ─── Single Product Helper ───────────────────────────────────────

    public static Product2 createProduct(String name) {
        Product2 p = new Product2(
            Name             = name,
            StockKeepingUnit = 'SKU-' + uniqueKey(),
            IsActive         = true
        );
        insert p;
        return p;
    }

    // ─── Bulk Product Creation ───────────────────────────────────────

    public static List<Product2> createProducts(Integer count) {
        List<Product2> products = new List<Product2>();
        for (Integer i = 0; i < count; i++) {
            products.add(new Product2(
                Name             = 'Test Product ' + i,
                StockKeepingUnit = 'SKU-' + uniqueKey(),
                IsActive         = true
            ));
        }
        insert products;
        return products;
    }

    // ─── Products with Pricing ───────────────────────────────────────

    public static List<Product2> createProductsWithPricing(
        Id webStoreId,
        Integer count
    ) {
        List<Product2> products = createProducts(count);

        Pricebook2 customPB = createPricebookWithEntries(products);

        WebStorePricebook wsPB = new WebStorePricebook(
            WebStoreId   = webStoreId,
            Pricebook2Id = customPB.Id,
            IsActive     = true
        );
        insert wsPB;

        return products;
    }

    // ─── Buyer User ──────────────────────────────────────────────────

    public static User createBuyerUser() {
        Profile buyerProfile = [
            SELECT Id FROM Profile
            WHERE Name = 'B2B Commerce Buyer User'
            LIMIT 1
        ];

        String key = uniqueKey();
        User u = new User(
            Alias             = 'buy' + key.right(4),
            Email             = 'buyer' + key + '@test.example.com',
            EmailEncodingKey  = 'UTF-8',
            LastName          = 'TestBuyer',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey      = 'en_US',
            ProfileId         = buyerProfile.Id,
            TimeZoneSidKey    = 'America/New_York',
            UserName          = 'buyer' + key + '@test.example.com'
        );
        insert u;
        return u;
    }

    public static User createAdminUser() {
        Profile adminProfile = [
            SELECT Id FROM Profile
            WHERE Name = 'System Administrator'
            LIMIT 1
        ];

        String key = uniqueKey();
        User u = new User(
            Alias             = 'adm' + key.right(4),
            Email             = 'admin' + key + '@test.example.com',
            EmailEncodingKey  = 'UTF-8',
            LastName          = 'TestAdmin',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey      = 'en_US',
            ProfileId         = adminProfile.Id,
            TimeZoneSidKey    = 'America/New_York',
            UserName          = 'admin' + key + '@test.example.com'
        );
        insert u;
        return u;
    }

    public static User createRestrictedUser() {
        Profile stdProfile = [
            SELECT Id FROM Profile
            WHERE Name = 'Standard User'
            LIMIT 1
        ];

        String key = uniqueKey();
        User u = new User(
            Alias             = 'rst' + key.right(4),
            Email             = 'restricted' + key + '@test.example.com',
            EmailEncodingKey  = 'UTF-8',
            LastName          = 'TestRestricted',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey      = 'en_US',
            ProfileId         = stdProfile.Id,
            TimeZoneSidKey    = 'America/New_York',
            UserName          = 'restricted' + key + '@test.example.com'
        );
        insert u;
        return u;
    }

    // ─── Randomized Data Helpers ─────────────────────────────────────

    public static String randomString(Integer length) {
        String chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
        String result = '';
        for (Integer i = 0; i < length; i++) {
            Integer idx = Math.mod(Math.abs(Crypto.getRandomInteger()), chars.length());
            result += chars.substring(idx, idx + 1);
        }
        return result;
    }

    public static Decimal randomPrice(Decimal minVal, Decimal maxVal) {
        Decimal range = maxVal - minVal;
        Decimal random = Math.random() * range + minVal;
        return random.setScale(2);
    }

    public static Integer randomInteger(Integer minVal, Integer maxVal) {
        return Math.mod(Math.abs(Crypto.getRandomInteger()), (maxVal - minVal + 1)) + minVal;
    }

    // ─── Integration Test Setup ──────────────────────────────────────

    public static IntegrationTestContext setupFullStore(Integer productCount) {
        WebStore store       = createWebStore();
        Account acc          = createBuyerAccount();
        BuyerGroup bg        = createBuyerGroupWithMembers(store.Id, acc.Id);

        List<Product2> products = createProductsWithPricing(store.Id, productCount);

        Set<Id> productIds = new Set<Id>();
        for (Product2 p : products) {
            productIds.add(p.Id);
        }
        createEntitlementPolicy(store.Id, productIds);

        WebCart cart = createCartWithItems(
            store.Id,
            acc.Id,
            new List<Id>(productIds)
        );

        IntegrationTestContext ctx = new IntegrationTestContext();
        ctx.store      = store;
        ctx.account    = acc;
        ctx.buyerGroup = bg;
        ctx.products   = products;
        ctx.cart       = cart;
        return ctx;
    }

    public class IntegrationTestContext {
        public WebStore store;
        public Account account;
        public BuyerGroup buyerGroup;
        public List<Product2> products;
        public WebCart cart;
    }
}
```

## Relationship Chaining Patterns

### Builder Pattern for Complex Test Data

```apex
public class TestCartBuilder {
    private Id webStoreId;
    private Id accountId;
    private List<CartItemSpec> itemSpecs = new List<CartItemSpec>();
    private String deliverToCity = 'San Francisco';
    private String deliverToState = 'CA';

    public TestCartBuilder withStore(Id storeId) {
        this.webStoreId = storeId;
        return this;
    }

    public TestCartBuilder withAccount(Id accId) {
        this.accountId = accId;
        return this;
    }

    public TestCartBuilder addItem(Id productId, Integer qty, Decimal price) {
        itemSpecs.add(new CartItemSpec(productId, qty, price));
        return this;
    }

    public TestCartBuilder withShippingAddress(String city, String state) {
        this.deliverToCity  = city;
        this.deliverToState = state;
        return this;
    }

    public WebCart build() {
        WebCart cart = new WebCart(
            Name       = 'Builder Cart ' + TestDataFactory.uniqueKey(),
            WebStoreId = this.webStoreId,
            AccountId  = this.accountId,
            Status     = 'Active'
        );
        insert cart;

        CartDeliveryGroup cdg = new CartDeliveryGroup(
            CartId          = cart.Id,
            Name            = 'Delivery Group',
            DeliverToCity   = this.deliverToCity,
            DeliverToState  = this.deliverToState,
            DeliverToCountry = 'US'
        );
        insert cdg;

        List<CartItem> items = new List<CartItem>();
        for (CartItemSpec spec : this.itemSpecs) {
            items.add(new CartItem(
                CartId              = cart.Id,
                CartDeliveryGroupId = cdg.Id,
                Product2Id          = spec.productId,
                Name                = 'Item',
                Type                = 'Product',
                Quantity            = spec.quantity,
                ListPrice           = spec.price,
                SalesPrice          = spec.price,
                TotalPrice          = spec.price * spec.quantity
            ));
        }
        insert items;

        return cart;
    }

    private class CartItemSpec {
        Id productId;
        Integer quantity;
        Decimal price;
        CartItemSpec(Id pid, Integer qty, Decimal p) {
            this.productId = pid;
            this.quantity   = qty;
            this.price      = p;
        }
    }
}
```

### Builder Usage in Tests

```apex
@IsTest
static void shouldCalculateCartTotal_withBuilder() {
    WebStore store = TestDataFactory.createWebStore();
    Account acc    = TestDataFactory.createBuyerAccount();
    List<Product2> prods = TestDataFactory.createProducts(2);

    WebCart cart = new TestCartBuilder()
        .withStore(store.Id)
        .withAccount(acc.Id)
        .addItem(prods[0].Id, 3, 50.00)
        .addItem(prods[1].Id, 1, 120.00)
        .withShippingAddress('Chicago', 'IL')
        .build();

    Test.startTest();
    Decimal total = CartService.calculateTotal(cart.Id);
    Test.stopTest();

    System.assertEquals(270.00, total, '3×50 + 1×120 = 270');
}
```

## Bulk Data Generation

### Products with Randomized Data

```apex
public static List<Product2> createRandomizedProducts(Integer count) {
    List<Product2> products = new List<Product2>();
    String[] categories = new String[]{
        'Electronics', 'Hardware', 'Safety', 'Tools', 'Supplies'
    };

    for (Integer i = 0; i < count; i++) {
        String cat = categories[Math.mod(i, categories.size())];
        products.add(new Product2(
            Name             = cat + ' Item ' + randomString(6),
            StockKeepingUnit = cat.toUpperCase().left(3) + '-' + uniqueKey(),
            Description      = 'Auto-generated test product for ' + cat,
            IsActive         = true,
            Family           = cat
        ));
    }
    insert products;
    return products;
}
```

### Orders in Bulk

```apex
public static List<Order> createOrdersWithItems(
    Integer orderCount,
    Integer itemsPerOrder
) {
    Account acc = [SELECT Id FROM Account LIMIT 1];
    Pricebook2 pb = [
        SELECT Id FROM Pricebook2
        WHERE IsStandard = true LIMIT 1
    ];
    List<PricebookEntry> entries = [
        SELECT Id, Product2Id, UnitPrice
        FROM PricebookEntry
        WHERE Pricebook2Id = :pb.Id AND IsActive = true
        LIMIT :itemsPerOrder
    ];

    List<Order> orders = new List<Order>();
    for (Integer i = 0; i < orderCount; i++) {
        orders.add(new Order(
            AccountId     = acc.Id,
            Status        = 'Draft',
            EffectiveDate = Date.today(),
            Pricebook2Id  = pb.Id
        ));
    }
    insert orders;

    List<OrderItem> allItems = new List<OrderItem>();
    for (Order ord : orders) {
        for (PricebookEntry pbe : entries) {
            allItems.add(new OrderItem(
                OrderId          = ord.Id,
                PricebookEntryId = pbe.Id,
                Product2Id       = pbe.Product2Id,
                Quantity         = randomInteger(1, 10),
                UnitPrice        = pbe.UnitPrice
            ));
        }
    }
    insert allItems;

    return orders;
}
```

## Integration Test Setup Helper

Use `setupFullStore` for tests that need the entire B2B data chain:

```apex
@IsTest
private class CheckoutIntegrationTest {

    @TestSetup
    static void setupTestData() {
        TestDataFactory.setupFullStore(5);
    }

    @IsTest
    static void shouldCompleteFullCheckoutFlow() {
        WebCart cart     = [SELECT Id, AccountId, WebStoreId FROM WebCart LIMIT 1];
        Account acc     = [SELECT Id FROM Account WHERE Id = :cart.AccountId];
        WebStore store  = [SELECT Id FROM WebStore WHERE Id = :cart.WebStoreId];

        Test.setMock(HttpCalloutMock.class, new CheckoutMockResponses());

        Test.startTest();
        Order result = CheckoutService.processCheckout(cart.Id);
        Test.stopTest();

        System.assertNotEquals(null, result.Id, 'Order should be created');

        List<OrderItem> orderItems = [
            SELECT Id FROM OrderItem WHERE OrderId = :result.Id
        ];
        System.assertEquals(5, orderItems.size(), 'Order should have 5 items');

        WebCart closedCart = [SELECT Status FROM WebCart WHERE Id = :cart.Id];
        System.assertEquals('Closed', closedCart.Status, 'Cart should be closed');
    }
}
```
