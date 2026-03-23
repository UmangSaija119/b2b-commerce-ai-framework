# Commerce Flows Reference

## Checkout Flow Customization

### Default Checkout Flow Structure

The B2B Commerce checkout flow is a managed flow with extensible steps. Each step maps to a checkout component:

```
Checkout Flow
 ├── Shipping Address    → commerceCheckoutShippingAddress
 ├── Shipping Method     → commerceCheckoutShippingMethod
 ├── Payment             → commerceCheckoutPayment
 ├── Order Review        → commerceCheckoutOrderSummary
 └── Place Order         → commerceCheckoutPlaceOrder
```

### Adding a Custom Validation Step

Insert a custom screen or action between existing checkout steps:

1. Clone the default checkout flow in Flow Builder
2. Add a new screen element after the Shipping Method step
3. Include a custom LWC component for validation UI

```apex
public class CheckoutValidationAction {

    @InvocableMethod(
        label='Custom Checkout Validation'
        description='Validates business rules before order placement'
        category='B2B Commerce'
    )
    public static List<ValidationResult> validate(List<ValidationInput> inputs) {
        List<ValidationResult> results = new List<ValidationResult>();

        for (ValidationInput input : inputs) {
            ValidationResult result = new ValidationResult();
            result.isValid = true;
            result.errors = new List<String>();

            WebCart cart = [
                SELECT Id, AccountId, TotalProductAmount, CurrencyIsoCode
                FROM WebCart
                WHERE Id = :input.cartId
                WITH SECURITY_ENFORCED
            ];

            if (cart.TotalProductAmount < input.minimumOrderAmount) {
                result.isValid = false;
                result.errors.add(
                    'Minimum order amount is ' + input.minimumOrderAmount +
                    ' ' + cart.CurrencyIsoCode
                );
            }

            List<CartItem> restrictedItems = [
                SELECT Id, Product2.Name
                FROM CartItem
                WHERE CartId = :input.cartId
                  AND Product2.IsRestricted__c = true
                  AND Type = 'Product'
                WITH SECURITY_ENFORCED
            ];

            if (!restrictedItems.isEmpty()) {
                result.isValid = false;
                for (CartItem ci : restrictedItems) {
                    result.errors.add(
                        ci.Product2.Name + ' requires approval before purchase.'
                    );
                }
            }

            results.add(result);
        }
        return results;
    }

    public class ValidationInput {
        @InvocableVariable(required=true label='Cart ID')
        public Id cartId;
        @InvocableVariable(label='Minimum Order Amount')
        public Decimal minimumOrderAmount;
    }

    public class ValidationResult {
        @InvocableVariable(label='Is Valid')
        public Boolean isValid;
        @InvocableVariable(label='Errors')
        public List<String> errors;
    }
}
```

### Custom Shipping Logic in Checkout

Override the default shipping calculation with a custom invocable action:

```apex
public class CustomShippingFlowAction {

    @InvocableMethod(
        label='Calculate Custom Shipping'
        description='Applies buyer-specific shipping rules'
        category='B2B Commerce'
    )
    public static List<ShippingResult> calculate(List<ShippingInput> inputs) {
        List<ShippingResult> results = new List<ShippingResult>();

        for (ShippingInput input : inputs) {
            ShippingResult result = new ShippingResult();

            Account buyerAccount = [
                SELECT Id, ShippingTier__c, BillingCountry
                FROM Account
                WHERE Id = :input.accountId
                WITH SECURITY_ENFORCED
            ];

            Decimal cartWeight = calculateCartWeight(input.cartId);

            if (buyerAccount.ShippingTier__c == 'Premium') {
                result.shippingCost = 0;
                result.shippingMethod = 'Premium Free Shipping';
            } else if (cartWeight > 100) {
                result.shippingCost = cartWeight * 0.75;
                result.shippingMethod = 'Freight';
            } else {
                result.shippingCost = 9.99;
                result.shippingMethod = 'Standard Ground';
            }

            results.add(result);
        }
        return results;
    }

    private static Decimal calculateCartWeight(Id cartId) {
        AggregateResult[] agg = [
            SELECT SUM(Product2.Weight__c) totalWeight
            FROM CartItem
            WHERE CartId = :cartId AND Type = 'Product'
            WITH SECURITY_ENFORCED
        ];
        Object w = agg[0].get('totalWeight');
        return w != null ? (Decimal) w : 0;
    }

    public class ShippingInput {
        @InvocableVariable(required=true label='Cart ID')
        public Id cartId;
        @InvocableVariable(required=true label='Account ID')
        public Id accountId;
    }

    public class ShippingResult {
        @InvocableVariable(label='Shipping Cost')
        public Decimal shippingCost;
        @InvocableVariable(label='Shipping Method')
        public String shippingMethod;
    }
}
```

## Cart Calculation Flow Integration

Cart calculations can be extended with Flow-invocable Apex actions:

```
Cart Calculation Pipeline
 1. Pricing     → resolve PricebookEntry prices
 2. Promotions  → apply automatic promotions / coupons
 3. Shipping    → calculate delivery costs
 4. Tax         → compute tax per line and cart total
 └── Each step can call a custom Flow / Apex extension
```

### Cart Recalculation Trigger via Flow

Use a record-triggered flow on `CartItem` to force recalculation when quantities change:

```
Flow: Cart Recalculation on Item Change
 Trigger: CartItem — After Update — Quantity field changed
 Actions:
   1. Get Records: WebCart where Id = {!$Record.CartId}
   2. Update Records: WebCart.Status = 'Checkout' → 'Active'
      (forces recalculation on next checkout entry)
```

## Inventory Check Flow

### Real-Time Stock Validation

```apex
public class InventoryCheckFlowAction {

    @InvocableMethod(
        label='Check Inventory Availability'
        description='Validates stock for all items in a cart'
        category='B2B Commerce'
    )
    public static List<InventoryResult> checkInventory(
        List<InventoryInput> inputs
    ) {
        List<InventoryResult> results = new List<InventoryResult>();

        for (InventoryInput input : inputs) {
            InventoryResult result = new InventoryResult();
            result.allInStock = true;
            result.outOfStockProducts = new List<String>();

            List<CartItem> items = [
                SELECT Id, Product2Id, Product2.Name,
                       Product2.StockKeepingUnit, Quantity
                FROM CartItem
                WHERE CartId = :input.cartId AND Type = 'Product'
                WITH SECURITY_ENFORCED
            ];

            Set<String> skus = new Set<String>();
            Map<String, Decimal> requiredQty = new Map<String, Decimal>();
            Map<String, String> skuToName = new Map<String, String>();

            for (CartItem ci : items) {
                skus.add(ci.Product2.StockKeepingUnit);
                requiredQty.put(ci.Product2.StockKeepingUnit, ci.Quantity);
                skuToName.put(ci.Product2.StockKeepingUnit, ci.Product2.Name);
            }

            Map<String, Decimal> stockLevels =
                InventoryService.getStockLevels(skus);

            for (String sku : skus) {
                Decimal available = stockLevels.containsKey(sku)
                    ? stockLevels.get(sku) : 0;
                if (available < requiredQty.get(sku)) {
                    result.allInStock = false;
                    result.outOfStockProducts.add(
                        skuToName.get(sku) +
                        ' (requested: ' + requiredQty.get(sku) +
                        ', available: ' + available + ')'
                    );
                }
            }
            results.add(result);
        }
        return results;
    }

    public class InventoryInput {
        @InvocableVariable(required=true label='Cart ID')
        public Id cartId;
    }

    public class InventoryResult {
        @InvocableVariable(label='All In Stock')
        public Boolean allInStock;
        @InvocableVariable(label='Out of Stock Products')
        public List<String> outOfStockProducts;
    }
}
```

## Order Confirmation Flow

### Post-Checkout Automation (Record-Triggered)

```
Flow: Order Confirmation
 Trigger: Order — After Create — Status = 'Activated'
 Actions:
   1. Get Records: Account where Id = {!$Record.AccountId}
   2. Send Email: Order confirmation to Account.PersonEmail or Contact
   3. Create Records: Task for Account Owner — "Review new B2B order"
   4. Update Records: Account.LastOrderDate__c = TODAY()
   5. (Optional) Call Apex Action: Sync order to ERP
```

### Order Confirmation Apex Action

```apex
public class OrderConfirmationFlowAction {

    @InvocableMethod(
        label='Send Order Confirmation'
        description='Sends confirmation email and creates follow-up task'
        category='B2B Commerce'
    )
    public static void confirm(List<Id> orderIds) {
        List<Order> orders = [
            SELECT Id, OrderNumber, AccountId, Account.Name,
                   TotalAmount, Status, EffectiveDate
            FROM Order
            WHERE Id IN :orderIds
            WITH SECURITY_ENFORCED
        ];

        List<Task> tasks = new List<Task>();
        for (Order o : orders) {
            tasks.add(new Task(
                Subject     = 'Review Order ' + o.OrderNumber,
                WhatId      = o.Id,
                OwnerId     = getAccountOwnerId(o.AccountId),
                ActivityDate = Date.today().addDays(1),
                Priority    = 'High',
                Status      = 'Not Started',
                Description = 'New B2B order from ' + o.Account.Name +
                              ' for ' + o.TotalAmount
            ));
        }

        if (!tasks.isEmpty()) {
            SObjectAccessDecision decision = Security.stripInaccessible(
                AccessType.CREATABLE, tasks
            );
            insert decision.getRecords();
        }
    }

    private static Id getAccountOwnerId(Id accountId) {
        return [
            SELECT OwnerId FROM Account
            WHERE Id = :accountId
            WITH SECURITY_ENFORCED
        ].OwnerId;
    }
}
```

## Buyer Onboarding Flow

### Account Setup Screen Flow

```
Flow: Buyer Onboarding
 Type: Screen Flow (embedded in Experience Builder registration page)
 Screens:
   1. Company Information
      - Company Name, Industry, Annual Revenue
      - Billing Address, Shipping Address
   2. Primary Contact
      - Name, Email, Phone, Title
   3. Product Interests
      - Multi-select: product categories of interest
   4. Confirmation
      - Review and submit

 Actions (after submit):
   1. Create Records: Account (with RecordType = 'B2B Buyer')
   2. Create Records: Contact (linked to Account)
   3. Get Records: BuyerGroup where Name = 'Default B2B Buyers'
   4. Create Records: BuyerGroupMember (Account → BuyerGroup)
   5. Create Records: BuyerAccount (enables commerce for the account)
   6. Send Email: Welcome email with login instructions
   7. Create Records: Task for Sales rep — "Onboard new B2B buyer"
```

### Entitlement Assignment Subflow

```apex
public class BuyerEntitlementFlowAction {

    @InvocableMethod(
        label='Assign Buyer Entitlements'
        description='Assigns buyer group, price book, and entitlement policy'
        category='B2B Commerce'
    )
    public static void assignEntitlements(List<EntitlementInput> inputs) {
        List<BuyerGroupMember> members = new List<BuyerGroupMember>();

        for (EntitlementInput input : inputs) {
            members.add(new BuyerGroupMember(
                BuyerGroupId = input.buyerGroupId,
                BuyerId      = input.accountId
            ));
        }

        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.CREATABLE, members
        );
        insert decision.getRecords();
    }

    public class EntitlementInput {
        @InvocableVariable(required=true label='Account ID')
        public Id accountId;
        @InvocableVariable(required=true label='Buyer Group ID')
        public Id buyerGroupId;
    }
}
```

## Reorder Flow

### Clone Previous Order to New Cart

```
Flow: Reorder from Previous Order
 Type: Screen Flow (embedded on Order History page)
 Screens:
   1. Select Order
      - Data table of recent orders (last 12 months)
      - Buyer selects an order to reorder
   2. Review Items
      - Display OrderItems with quantities (editable)
      - Buyer can adjust quantities or remove items
   3. Confirmation
      - "Items will be added to your current cart"

 Actions:
   1. Get Records: OrderItem where OrderId = {!selectedOrderId}
   2. Call Apex Action: Create CartItems from OrderItems
   3. Navigate to Cart page
```

### Reorder Apex Action

```apex
public class ReorderFlowAction {

    @InvocableMethod(
        label='Reorder to Cart'
        description='Clones order items into the active cart'
        category='B2B Commerce'
    )
    public static List<ReorderResult> reorder(List<ReorderInput> inputs) {
        List<ReorderResult> results = new List<ReorderResult>();

        for (ReorderInput input : inputs) {
            ReorderResult result = new ReorderResult();

            List<OrderItem> orderItems = [
                SELECT Product2Id, Quantity, UnitPrice
                FROM OrderItem
                WHERE OrderId = :input.orderId
                WITH SECURITY_ENFORCED
            ];

            WebCart cart = getOrCreateCart(input.webStoreId, input.accountId);

            List<CartItem> newItems = new List<CartItem>();
            for (OrderItem oi : orderItems) {
                newItems.add(new CartItem(
                    CartId     = cart.Id,
                    Product2Id = oi.Product2Id,
                    Quantity   = oi.Quantity,
                    Type       = 'Product',
                    Name       = 'Cart Item'
                ));
            }

            if (!newItems.isEmpty()) {
                SObjectAccessDecision decision = Security.stripInaccessible(
                    AccessType.CREATABLE, newItems
                );
                insert decision.getRecords();
            }

            result.cartId = cart.Id;
            result.itemCount = newItems.size();
            results.add(result);
        }
        return results;
    }

    private static WebCart getOrCreateCart(Id webStoreId, Id accountId) {
        List<WebCart> existing = [
            SELECT Id FROM WebCart
            WHERE WebStoreId = :webStoreId
              AND AccountId = :accountId
              AND Status = 'Active'
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];
        if (!existing.isEmpty()) {
            return existing[0];
        }
        WebCart newCart = new WebCart(
            WebStoreId = webStoreId,
            AccountId  = accountId,
            Status     = 'Active',
            Name       = 'Reorder Cart'
        );
        insert newCart;
        return newCart;
    }

    public class ReorderInput {
        @InvocableVariable(required=true label='Order ID')
        public Id orderId;
        @InvocableVariable(required=true label='WebStore ID')
        public Id webStoreId;
        @InvocableVariable(required=true label='Account ID')
        public Id accountId;
    }

    public class ReorderResult {
        @InvocableVariable(label='Cart ID')
        public Id cartId;
        @InvocableVariable(label='Items Added')
        public Integer itemCount;
    }
}
```

## Screen Flows for Self-Service

### Return Request Flow

```
Flow: Return Request
 Type: Screen Flow (buyer portal)
 Screens:
   1. Select Order & Items
      - Display recent orders; buyer picks items to return
      - Reason picklist: Defective, Wrong Item, No Longer Needed, Other
   2. Upload Evidence (optional)
      - File upload component for photos/documents
   3. Review & Submit

 Actions:
   1. Create Records: Case (RecordType = 'Return Request')
   2. Create Records: CaseLineItem__c (one per returned item)
   3. Send Email: Return confirmation to buyer
   4. Create Records: Task for warehouse team
```

### Account Update Flow

```
Flow: Buyer Account Update
 Type: Screen Flow (buyer portal — My Account page)
 Screens:
   1. Edit Company Details
      - Billing Address, Shipping Address, Phone
   2. Tax Exemption
      - Upload tax-exempt certificate
      - Tax Exempt Number field
   3. Confirmation

 Actions:
   1. Update Records: Account with new details
   2. Create Records: ContentVersion (tax certificate attachment)
   3. Create Records: ContentDocumentLink (link to Account)
```

## Record-Triggered Flows for B2B Objects

### Order Status Change

```
Flow: Order Status Change Handler
 Trigger: Order — After Update — Status field changed
 Conditions:
   - Prior Value: {!$Record__Prior.Status} != {!$Record.Status}

 Decision:
   ├── Status = 'Activated' → Send confirmation email, create Task
   ├── Status = 'Fulfilled' → Send shipment notification, update Account
   ├── Status = 'Cancelled' → Restore inventory, notify buyer
   └── Default → Log status change to custom object
```

### Cart Creation Trigger

```
Flow: New Cart Initialization
 Trigger: WebCart — After Create
 Actions:
   1. Get Records: Account where Id = {!$Record.AccountId}
   2. Get Records: BuyerGroupMember where BuyerId = {!$Record.AccountId}
   3. Update Records: WebCart.CurrencyIsoCode = Account.CurrencyIsoCode
   4. (Optional) Create Records: CartNote__c with default messages
```

### Account Update Trigger

```
Flow: Buyer Account Update Handler
 Trigger: Account — After Update — ShippingAddress changed
 Conditions:
   - RecordType = 'B2B Buyer'
 Actions:
   1. Get Records: WebCart where AccountId = {!$Record.Id} AND Status = 'Active'
   2. Update Records: CartDeliveryGroup.DeliverToAddress = new shipping address
```

## Scheduled Flows for Periodic B2B Tasks

### Cart Cleanup (Abandoned Carts)

```
Flow: Abandoned Cart Cleanup
 Type: Schedule-Triggered Flow
 Schedule: Daily at 2:00 AM
 Object: WebCart
 Filter: Status = 'Active' AND LastModifiedDate < LAST_N_DAYS:30
 Actions:
   1. Update Records: Status = 'Closed' (abandoned)
   2. Send Email: "You left items in your cart" reminder (for carts 7-14 days old)
   3. Delete Records: CartItem where CartId = {!$Record.Id} (for carts >30 days)
```

### Price Sync Notification

```
Flow: Price Book Sync Check
 Type: Schedule-Triggered Flow
 Schedule: Weekly on Monday at 6:00 AM
 Object: PricebookEntry
 Filter: LastModifiedDate = LAST_N_DAYS:7
 Actions:
   1. Send Email: Notify pricing admin of recent price changes
   2. Create Records: Task — "Review price changes from last week"
```

### Report Generation

```
Flow: Weekly B2B Order Report
 Type: Schedule-Triggered Flow
 Schedule: Every Monday at 8:00 AM
 Object: Order
 Filter: EffectiveDate = LAST_WEEK AND Status = 'Activated'
 Actions:
   1. Call Apex Action: Generate order summary report
   2. Send Email: Report to sales leadership distribution list
```

## Subflow Patterns for Reusability

### Address Validation Subflow

```
Subflow: Validate Address
 Type: Autolaunched Flow
 Input Variables:
   - street (Text)
   - city (Text)
   - state (Text)
   - postalCode (Text)
   - country (Text)
 Output Variables:
   - isValid (Boolean)
   - normalizedAddress (Text)
   - errorMessage (Text)
 Logic:
   1. Call Apex Action: AddressValidationService.validate(...)
   2. Return normalized address or error
 Used By:
   - Checkout Flow (shipping step)
   - Buyer Onboarding Flow
   - Account Update Flow
```

### Notification Subflow

```
Subflow: Send B2B Notification
 Type: Autolaunched Flow
 Input Variables:
   - recipientId (Record — Contact or User)
   - templateName (Text)
   - relatedRecordId (Text)
 Logic:
   1. Get Records: EmailTemplate where DeveloperName = {!templateName}
   2. Send Email: using template, to recipient, related to record
   3. Create Records: Task for audit trail (optional)
 Used By:
   - Order Confirmation Flow
   - Approval Process post-actions
   - Return Request Flow
```

## Flow Best Practices for B2B

### Error Handling

Every action element should have a fault connector:

```
Action Element
 ├── Success Path → continue flow
 └── Fault Path → 
      1. Create Records: FlowError__c (custom log object)
         - FlowName, ErrorMessage, RecordId, Timestamp
      2. Send Email: Admin notification
      3. Screen (if Screen Flow): Display user-friendly error
```

### Bulkification

- **Avoid SOQL inside loops**: Use a single Get Records before the loop and filter in-memory
- **Collect records first, then DML**: Build a collection variable, then use a single Create/Update Records element after the loop
- **Use batch patterns for scheduled flows**: Filters on the schedule-triggered flow limit the batch; process in chunks

### Governor Limit Avoidance

| Pattern | Risk | Mitigation |
|---|---|---|
| Get Records in a loop | SOQL limit (100) | Move Get Records before the loop |
| Create Records in a loop | DML limit (150) | Collect into a collection, DML once after loop |
| Apex Action with callout in a loop | Callout limit (100) | Batch callouts in a single Apex invocation |
| Large scheduled flow batch | Heap / CPU limits | Use restrictive filters; consider Apex for >50k records |

## Flow Testing and Debugging

### Debug a Flow

1. Open the flow in Flow Builder
2. Click **Debug** in the toolbar
3. Set input variables (e.g., Cart ID, Account ID)
4. Step through the flow; inspect variable values at each element
5. Review fault paths for error handling coverage

### Test Coverage for Flows with Apex Actions

```apex
@IsTest
private class CheckoutValidationActionTest {

    @TestSetup
    static void setupTestData() {
        Account testAccount = new Account(Name = 'Test Buyer');
        insert testAccount;

        WebStore testStore = [SELECT Id FROM WebStore LIMIT 1];

        WebCart cart = new WebCart(
            Name       = 'Test Cart',
            AccountId  = testAccount.Id,
            WebStoreId = testStore.Id,
            Status     = 'Active'
        );
        insert cart;

        Product2 product = new Product2(
            Name              = 'Test Product',
            StockKeepingUnit  = 'TST-001',
            IsActive          = true
        );
        insert product;

        CartItem item = new CartItem(
            CartId     = cart.Id,
            Product2Id = product.Id,
            Quantity   = 2,
            SalesPrice = 50.00,
            Type       = 'Product',
            Name       = 'Test Item'
        );
        insert item;
    }

    @IsTest
    static void testValidCart() {
        WebCart cart = [SELECT Id FROM WebCart LIMIT 1];

        CheckoutValidationAction.ValidationInput input =
            new CheckoutValidationAction.ValidationInput();
        input.cartId = cart.Id;
        input.minimumOrderAmount = 10;

        Test.startTest();
        List<CheckoutValidationAction.ValidationResult> results =
            CheckoutValidationAction.validate(
                new List<CheckoutValidationAction.ValidationInput>{ input }
            );
        Test.stopTest();

        System.assertEquals(true, results[0].isValid);
    }
}
```

### Flow Test Automation with Apex

Use `Flow.Interview` to test autolaunched flows programmatically:

```apex
@IsTest
static void testAutolauchedFlow() {
    Map<String, Object> inputs = new Map<String, Object>{
        'accountId' => testAccountId,
        'cartId'    => testCartId
    };

    Test.startTest();
    Flow.Interview flow = Flow.Interview.createInterview(
        'B2B_Cart_Validation', inputs
    );
    flow.start();
    Test.stopTest();

    Boolean isValid = (Boolean) flow.getVariableValue('isValid');
    System.assertEquals(true, isValid);
}
```
