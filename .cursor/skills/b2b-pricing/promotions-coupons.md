# Promotions & Coupons Reference

## Promotion Object Model

B2B Commerce promotions use these standard objects:

```
Promotion
 ├── PromotionTarget        (what gets discounted)
 ├── PromotionQualifier     (conditions to qualify)
 ├── PromotionSegment       (who qualifies — buyer groups)
 ├── PromotionMarketSegment (links to BuyerGroup)
 └── Coupon                 (optional coupon code trigger)
      └── CouponCodeRedemption (tracks usage)
```

### Promotion Object Fields

| Field | Type | Description |
|---|---|---|
| `Name` | Text | Display name for the promotion |
| `DisplayName` | Text | Buyer-facing label shown in cart |
| `Description` | Text Area | Internal notes |
| `IsActive` | Boolean | Must be true for the promotion to apply |
| `StartDate` | DateTime | When the promotion becomes effective |
| `EndDate` | DateTime | When the promotion expires |
| `IsAutomatic` | Boolean | If true, applies without a coupon code |
| `Priority` | Number | Lower number = evaluated first |
| `IsCommercePromotion` | Boolean | Must be true for B2B Commerce |
| `ObjectType` | Text | Set to `Promotion` |

### PromotionTarget Fields

| Field | Type | Description |
|---|---|---|
| `PromotionId` | Reference | Parent promotion |
| `TargetType` | Picklist | `Product`, `ProductCategory`, `Order` |
| `TargetId` | Text | Product2 Id, ProductCategory Id, or null for order-level |
| `AdjustmentType` | Picklist | `AdjustmentPercentage`, `AdjustmentAmount`, `FixedPrice` |
| `AdjustmentValue` | Number | Discount value (negative for discount) |
| `AdjustmentPercent` | Number | Percentage off (0–100) |

### PromotionQualifier Fields

| Field | Type | Description |
|---|---|---|
| `PromotionId` | Reference | Parent promotion |
| `QualifierType` | Picklist | `Product`, `ProductCategory`, `OrderTotal` |
| `QualifierId` | Text | Product2 Id, Category Id, or null |
| `MinimumQuantity` | Number | Minimum qty to qualify |
| `MinimumAmount` | Currency | Minimum spend to qualify |

## Percentage Discounts

### 10% Off a Specific Product

```apex
Promotion promo = new Promotion(
    Name                = '10% Off Widget',
    DisplayName         = '10% Off Widget-100',
    IsActive            = true,
    IsAutomatic         = true,
    IsCommercePromotion = true,
    StartDate           = DateTime.now(),
    EndDate             = DateTime.now().addDays(30),
    Priority            = 1
);
insert promo;

PromotionTarget target = new PromotionTarget(
    PromotionId      = promo.Id,
    TargetType       = 'Product',
    TargetId         = widgetProductId,
    AdjustmentType   = 'AdjustmentPercentage',
    AdjustmentPercent = 10
);
insert target;
```

### 15% Off an Entire Category

```apex
PromotionTarget catTarget = new PromotionTarget(
    PromotionId       = promo.Id,
    TargetType        = 'ProductCategory',
    TargetId          = categoryId,
    AdjustmentType    = 'AdjustmentPercentage',
    AdjustmentPercent = 15
);
insert catTarget;
```

## Fixed-Amount Discounts

### $25 Off Orders Over $200

```apex
Promotion orderPromo = new Promotion(
    Name                = '$25 Off Orders Over $200',
    DisplayName         = 'Save $25',
    IsActive            = true,
    IsAutomatic         = true,
    IsCommercePromotion = true,
    StartDate           = DateTime.now(),
    EndDate             = DateTime.now().addDays(60),
    Priority            = 2
);
insert orderPromo;

PromotionQualifier qualifier = new PromotionQualifier(
    PromotionId   = orderPromo.Id,
    QualifierType = 'OrderTotal',
    MinimumAmount = 200.00
);
insert qualifier;

PromotionTarget orderTarget = new PromotionTarget(
    PromotionId     = orderPromo.Id,
    TargetType      = 'Order',
    AdjustmentType  = 'AdjustmentAmount',
    AdjustmentValue = -25.00
);
insert orderTarget;
```

## Buy-X-Get-Y Promotions

### Buy 3 Widgets, Get 1 Accessory Free

```apex
Promotion bxgyPromo = new Promotion(
    Name                = 'Buy 3 Widgets Get 1 Accessory Free',
    DisplayName         = 'Free Accessory with 3 Widgets',
    IsActive            = true,
    IsAutomatic         = true,
    IsCommercePromotion = true,
    StartDate           = DateTime.now(),
    EndDate             = DateTime.now().addDays(90),
    Priority            = 3
);
insert bxgyPromo;

PromotionQualifier bxgyQualifier = new PromotionQualifier(
    PromotionId     = bxgyPromo.Id,
    QualifierType   = 'Product',
    QualifierId     = widgetProductId,
    MinimumQuantity = 3
);
insert bxgyQualifier;

PromotionTarget bxgyTarget = new PromotionTarget(
    PromotionId     = bxgyPromo.Id,
    TargetType      = 'Product',
    TargetId        = accessoryProductId,
    AdjustmentType  = 'AdjustmentPercentage',
    AdjustmentPercent = 100   // 100% off = free
);
insert bxgyTarget;
```

## Coupon Codes

### Coupon Object Fields

| Field | Type | Description |
|---|---|---|
| `CouponCode` | Text | The code buyers enter at checkout |
| `PromotionId` | Reference | The linked promotion |
| `StartDate` | DateTime | Code valid from |
| `EndDate` | DateTime | Code valid until |
| `Status` | Picklist | `Active`, `Inactive`, `Expired` |
| `MaxRedemptions` | Number | Total allowed uses across all buyers |
| `TimesRedeemed` | Number | Current usage count (read-only, maintained by platform) |

### Create a Coupon Code

```apex
Promotion couponPromo = new Promotion(
    Name                = 'Spring Sale 20% Off',
    DisplayName         = 'Spring Sale',
    IsActive            = true,
    IsAutomatic         = false,  // requires coupon code
    IsCommercePromotion = true,
    StartDate           = DateTime.newInstance(2026, 3, 1),
    EndDate             = DateTime.newInstance(2026, 5, 31),
    Priority            = 5
);
insert couponPromo;

PromotionTarget couponTarget = new PromotionTarget(
    PromotionId       = couponPromo.Id,
    TargetType        = 'Order',
    AdjustmentType    = 'AdjustmentPercentage',
    AdjustmentPercent = 20
);
insert couponTarget;

Coupon coupon = new Coupon(
    CouponCode     = 'SPRING2026',
    PromotionId    = couponPromo.Id,
    StartDate      = couponPromo.StartDate,
    EndDate        = couponPromo.EndDate,
    Status         = 'Active',
    MaxRedemptions = 500
);
insert coupon;
```

### Bulk Coupon Generation

```apex
public class CouponGeneratorService {

    public static List<Coupon> generateUniqueCoupons(
        Id promotionId,
        Integer count,
        Integer maxRedemptionsPerCode,
        DateTime startDate,
        DateTime endDate
    ) {
        List<Coupon> coupons = new List<Coupon>();
        Set<String> generatedCodes = new Set<String>();

        while (coupons.size() < count) {
            String code = generateCode();
            if (!generatedCodes.contains(code)) {
                generatedCodes.add(code);
                coupons.add(new Coupon(
                    CouponCode      = code,
                    PromotionId     = promotionId,
                    StartDate       = startDate,
                    EndDate         = endDate,
                    Status          = 'Active',
                    MaxRedemptions  = maxRedemptionsPerCode
                ));
            }
        }

        SObjectAccessDecision decision = Security.stripInaccessible(
            AccessType.CREATABLE, coupons
        );
        insert decision.getRecords();
        return decision.getRecords();
    }

    private static String generateCode() {
        String chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
        String code = '';
        for (Integer i = 0; i < 10; i++) {
            Integer idx = Math.mod(
                Math.abs(Crypto.getRandomInteger()), chars.length()
            );
            code += chars.substring(idx, idx + 1);
        }
        return code;
    }
}
```

### Coupon Validation

```apex
public class CouponValidationService {

    public static CouponValidationResult validateCoupon(
        String couponCode,
        Id accountId
    ) {
        CouponValidationResult result = new CouponValidationResult();

        List<Coupon> coupons = [
            SELECT Id, CouponCode, PromotionId, StartDate, EndDate,
                   Status, MaxRedemptions, TimesRedeemed,
                   Promotion.IsActive, Promotion.StartDate, Promotion.EndDate
            FROM Coupon
            WHERE CouponCode = :couponCode
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];

        if (coupons.isEmpty()) {
            result.isValid = false;
            result.message = 'Invalid coupon code.';
            return result;
        }

        Coupon c = coupons[0];

        if (c.Status != 'Active') {
            result.isValid = false;
            result.message = 'This coupon is no longer active.';
            return result;
        }

        if (c.EndDate != null && c.EndDate < DateTime.now()) {
            result.isValid = false;
            result.message = 'This coupon has expired.';
            return result;
        }

        if (c.StartDate != null && c.StartDate > DateTime.now()) {
            result.isValid = false;
            result.message = 'This coupon is not yet valid.';
            return result;
        }

        if (c.MaxRedemptions != null && c.TimesRedeemed >= c.MaxRedemptions) {
            result.isValid = false;
            result.message = 'This coupon has reached its maximum redemptions.';
            return result;
        }

        if (!c.Promotion.IsActive) {
            result.isValid = false;
            result.message = 'The associated promotion is inactive.';
            return result;
        }

        result.isValid = true;
        result.couponId = c.Id;
        result.promotionId = c.PromotionId;
        result.message = 'Coupon applied successfully.';
        return result;
    }

    public class CouponValidationResult {
        @AuraEnabled public Boolean isValid;
        @AuraEnabled public String message;
        @AuraEnabled public Id couponId;
        @AuraEnabled public Id promotionId;
    }
}
```

## Promotion Eligibility & Buyer Group Restrictions

### PromotionSegment / PromotionMarketSegment

Restrict a promotion to specific buyer groups:

```apex
PromotionMarketSegment segment = new PromotionMarketSegment(
    PromotionId  = promo.Id,
    BuyerGroupId = enterpriseBuyerGroupId
);
insert segment;
```

When a `PromotionMarketSegment` exists, only buyers in the specified buyer group(s) see and qualify for the promotion. If no segments are defined, the promotion is available to all buyers in the store.

### Query Eligible Promotions for a Buyer

```apex
public static List<Promotion> getEligiblePromotions(Id accountId) {
    Set<Id> buyerGroupIds = new Set<Id>();
    for (BuyerGroupMember bgm : [
        SELECT BuyerGroupId
        FROM BuyerGroupMember
        WHERE BuyerId = :accountId
        WITH SECURITY_ENFORCED
    ]) {
        buyerGroupIds.add(bgm.BuyerGroupId);
    }

    Set<Id> segmentedPromoIds = new Set<Id>();
    Set<Id> eligibleSegmentedPromoIds = new Set<Id>();

    for (PromotionMarketSegment pms : [
        SELECT PromotionId, BuyerGroupId
        FROM PromotionMarketSegment
        WITH SECURITY_ENFORCED
    ]) {
        segmentedPromoIds.add(pms.PromotionId);
        if (buyerGroupIds.contains(pms.BuyerGroupId)) {
            eligibleSegmentedPromoIds.add(pms.PromotionId);
        }
    }

    return [
        SELECT Id, Name, DisplayName, StartDate, EndDate, Priority
        FROM Promotion
        WHERE IsActive = true
          AND IsCommercePromotion = true
          AND StartDate <= :DateTime.now()
          AND (EndDate >= :DateTime.now() OR EndDate = null)
          AND (
              Id IN :eligibleSegmentedPromoIds
              OR Id NOT IN :segmentedPromoIds
          )
        WITH SECURITY_ENFORCED
        ORDER BY Priority ASC
    ];
}
```

## Stacking Rules & Priority

### Priority Ordering

Promotions evaluate in `Priority` order (ascending). Lower number = higher priority.

| Priority | Promotion | Stacks? |
|---|---|---|
| 1 | VIP 25% off all products | No — exclusive |
| 2 | Spring Sale 15% off category | Yes |
| 3 | $10 off orders over $100 | Yes |
| 4 | Free shipping on orders $150+ | Yes |

### Stacking Behavior

By default, B2B Commerce applies **all qualifying promotions**. To implement exclusive (non-stacking) promotions:

```apex
public class PromotionStackingService {

    public static List<Promotion> resolveApplicablePromotions(
        List<Promotion> qualifiedPromos
    ) {
        if (qualifiedPromos.isEmpty()) {
            return qualifiedPromos;
        }

        List<Promotion> sorted = new List<Promotion>(qualifiedPromos);
        sorted.sort();  // by Priority

        List<Promotion> result = new List<Promotion>();
        Boolean exclusiveFound = false;

        for (Promotion p : sorted) {
            Boolean isExclusive = isExclusivePromotion(p.Id);
            if (isExclusive && !exclusiveFound) {
                result.add(p);
                exclusiveFound = true;
                break;
            } else if (!isExclusive) {
                result.add(p);
            }
        }

        return result;
    }

    private static Boolean isExclusivePromotion(Id promotionId) {
        // check a custom field Promotion.IsExclusive__c or custom metadata
        return false;
    }
}
```

## Cart-Level vs Line-Item Promotions

| Type | TargetType | Behavior |
|---|---|---|
| **Line-item** | `Product` or `ProductCategory` | Discount applied to matching CartItem(s) |
| **Cart-level** | `Order` | Discount applied to entire cart total |

### Line-Item Promotion Effect on CartItem

```
CartItem.ListPrice       = original PricebookEntry price
CartItem.SalesPrice      = ListPrice - line discount
CartItem.AdjustmentAmount = discount amount (negative)
CartItem.TotalLineAmount  = SalesPrice × Quantity
```

### Cart-Level Promotion Effect

Cart-level discounts appear as a separate adjustment on the cart:

```
WebCart.TotalProductAmount   = sum of line totals
WebCart.TotalAdjustmentAmount = cart-level discount (negative)
WebCart.GrandTotalAmount     = TotalProductAmount + TotalAdjustmentAmount + tax + shipping
```

## Promotion Schedule Management

### Activate / Deactivate by Date with Scheduled Apex

```apex
global class PromotionScheduler implements Schedulable {

    global void execute(SchedulableContext sc) {
        DateTime now = DateTime.now();

        List<Promotion> toActivate = [
            SELECT Id, IsActive
            FROM Promotion
            WHERE IsActive = false
              AND StartDate <= :now
              AND (EndDate >= :now OR EndDate = null)
              AND IsCommercePromotion = true
            WITH SECURITY_ENFORCED
        ];
        for (Promotion p : toActivate) {
            p.IsActive = true;
        }

        List<Promotion> toDeactivate = [
            SELECT Id, IsActive
            FROM Promotion
            WHERE IsActive = true
              AND EndDate < :now
              AND IsCommercePromotion = true
            WITH SECURITY_ENFORCED
        ];
        for (Promotion p : toDeactivate) {
            p.IsActive = false;
        }

        List<Promotion> allChanges = new List<Promotion>();
        allChanges.addAll(toActivate);
        allChanges.addAll(toDeactivate);

        if (!allChanges.isEmpty()) {
            SObjectAccessDecision decision = Security.stripInaccessible(
                AccessType.UPDATABLE, allChanges
            );
            update decision.getRecords();
        }
    }
}

// Schedule daily at midnight:
// System.schedule('Promotion Scheduler', '0 0 0 * * ?', new PromotionScheduler());
```

## Promotion Analytics & Tracking

### Key Metrics to Track

| Metric | Source |
|---|---|
| Redemption count | `Coupon.TimesRedeemed` or custom counter |
| Revenue impact | Compare `CartItem.ListPrice` vs `CartItem.SalesPrice` |
| Conversion lift | Orders with promotions vs without (custom report) |
| Coupon utilization | `TimesRedeemed / MaxRedemptions` |

### Custom Reporting Query

```apex
public static List<AggregateResult> getPromotionImpact(
    Id promotionId,
    Date startDate,
    Date endDate
) {
    return [
        SELECT COUNT(Id) orderCount,
               SUM(TotalAmount) totalRevenue
        FROM Order
        WHERE Id IN (
            SELECT OrderId FROM OrderItem
            WHERE AdjustmentAmount != null AND AdjustmentAmount != 0
        )
        AND EffectiveDate >= :startDate
        AND EffectiveDate <= :endDate
        WITH SECURITY_ENFORCED
    ];
}
```

## Custom Promotion Logic via Apex

For promotions that exceed standard configuration (e.g., dynamic discounts based on loyalty tier, external pricing rules):

```apex
global class CustomPromotionCalculator extends commerce.PromotionCartCalculator {

    global override commerce.PromotionResponse calculatePromotions(
        commerce.PromotionRequest request
    ) {
        commerce.PromotionResponse response = new commerce.PromotionResponse();
        String cartId = request.getCartId();

        WebCart cart = [
            SELECT Id, AccountId, TotalProductAmount
            FROM WebCart
            WHERE Id = :cartId
            WITH SECURITY_ENFORCED
        ];

        List<CartItem> items = [
            SELECT Id, Product2Id, Quantity, SalesPrice, TotalLineAmount, Type
            FROM CartItem
            WHERE CartId = :cartId AND Type = 'Product'
            WITH SECURITY_ENFORCED
        ];

        String loyaltyTier = getLoyaltyTier(cart.AccountId);
        Decimal tierDiscount = getTierDiscount(loyaltyTier);

        for (CartItem item : items) {
            if (tierDiscount > 0) {
                Decimal discountAmount = (item.SalesPrice * tierDiscount / 100)
                    .setScale(2);
                commerce.PromotionResponseItem ri =
                    new commerce.PromotionResponseItem(item.Id);
                ri.setAdjustmentAmount(-discountAmount);
                ri.setPromotionName('Loyalty ' + loyaltyTier + ' Discount');
                response.addPromotionResponseItem(ri);
            }
        }

        return response;
    }

    private String getLoyaltyTier(Id accountId) {
        List<Account> accounts = [
            SELECT LoyaltyTier__c
            FROM Account
            WHERE Id = :accountId
            WITH SECURITY_ENFORCED
        ];
        return accounts.isEmpty() ? 'Standard' : accounts[0].LoyaltyTier__c;
    }

    private Decimal getTierDiscount(String tier) {
        Map<String, Decimal> tierDiscounts = new Map<String, Decimal>{
            'Platinum' => 20,
            'Gold'     => 15,
            'Silver'   => 10,
            'Bronze'   => 5,
            'Standard' => 0
        };
        return tierDiscounts.containsKey(tier)
            ? tierDiscounts.get(tier)
            : 0;
    }
}
```

Register this class as the **Promotions** extension in your store's Commerce settings, following the same `RegisteredExternalService` + `StoreIntegratedService` pattern described in the tiered-pricing reference.
