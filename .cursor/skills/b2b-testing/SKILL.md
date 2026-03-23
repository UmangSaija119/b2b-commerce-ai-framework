---
name: b2b-testing
description: >
  Implement comprehensive testing for Salesforce B2B Commerce including Apex unit
  tests, LWC Jest tests, integration tests, data factories, and test patterns.
  Use when writing test classes, creating test data factories, setting up Jest
  tests, or establishing testing standards.
---

# B2B Commerce Testing Skill

## Testing Pyramid

B2B Commerce testing follows a three-tier pyramid. Most effort goes into the base (unit tests), with progressively fewer but broader tests at each higher tier.

```
          ┌──────────┐
          │   E2E    │  Browser / UI automation
          │  Tests   │  (Selenium, Playwright, UTAM)
          ├──────────┤
          │Integration│  Multi-object, cross-layer, callout
          │  Tests    │  (Apex @IsTest with full data chains)
          ├──────────┤
          │          │
          │   Unit   │  Single class/method in isolation
          │  Tests   │  (Apex @IsTest, LWC Jest)
          │          │
          └──────────┘
```

| Tier | Scope | Tools | Target Coverage |
|---|---|---|---|
| Unit | Single class or component | Apex `@IsTest`, Jest | 85%+ of all Apex; 80%+ of LWC |
| Integration | Multi-object data flows, callout chains | Apex `@IsTest` with `TestDataFactory`, `HttpCalloutMock` | Key checkout, pricing, and order paths |
| E2E | Full storefront flows through browser | UTAM, Selenium, Playwright | Critical buyer journeys |

## Required Coverage Areas

Every B2B Commerce implementation must have test coverage for these areas:

| Area | What to Test | Minimum Scenarios |
|---|---|---|
| Product & Catalog | Product creation, category assignment, entitlement visibility | Positive, missing entitlement |
| Pricing | Standard PB, custom PB, tiered pricing calculators | Each tier boundary, multi-currency |
| Cart Operations | Add, update quantity, remove, clear, merge | Positive, empty cart, max quantity |
| Cart Validation | Pre-checkout validation rules | Valid cart, invalid items, quantity limits |
| Checkout Extensions | Pricing, inventory, shipping, tax calculators | Success, partial failure, full failure |
| Payment | Gateway authorization, capture, void | Authorized, declined, timeout |
| Cart-to-Order | Full conversion pipeline | Single item, multi-item, multi-delivery-group |
| Order Management | Status transitions, approval workflows | Happy path, rejection, reorder |
| Buyer Access | Permission enforcement, entitlement filtering | Buyer user, admin user, guest |
| Integrations | External API callouts (ERP, tax, shipping) | 200 OK, 4xx error, 5xx error, timeout |
| Bulk Operations | Trigger handlers, batch jobs | 200+ records per operation |
| Async Processing | Batch, Queueable, @future, Platform Events | Execution, chaining, error handling |

## Test Execution Workflow

```
1. Write/modify Apex or LWC code
    │
2. Run relevant unit tests locally
    │  Apex: sfdx force:apex:test:run -t MyClassTest
    │  LWC:  npm test -- --testPathPattern=myComponent
    │
3. Fix any failures
    │
4. Run full test suite before deployment
    │  Apex: sfdx force:apex:test:run -l RunLocalTests -w 15
    │  LWC:  npm test -- --coverage
    │
5. Verify code coverage meets thresholds
    │  Apex ≥ 85%  │  LWC ≥ 80%
    │
6. Deploy to target org
    sfdx force:source:deploy -p force-app -l RunLocalTests
```

## Test Class Naming Conventions

| Source Class | Test Class | Pattern |
|---|---|---|
| `CartService` | `CartServiceTest` | `{ClassName}Test` |
| `OrderSelector` | `OrderSelectorTest` | `{ClassName}Test` |
| `WebCartTriggerHandler` | `WebCartTriggerHandlerTest` | `{ClassName}Test` |
| `CustomPricingCalculator` | `CustomPricingCalculatorTest` | `{ClassName}Test` |
| `PaymentGatewayAdapter` | `PaymentGatewayAdapterTest` | `{ClassName}Test` |

### Test Method Naming

Use `should{Expected}_{scenario}` or `should{Expected}_when{Condition}`:

```apex
shouldCreateCart_positiveCase()
shouldThrowException_whenCartIsEmpty()
shouldApplyTieredPricing_whenQuantityExceedsTierThreshold()
shouldProcessBulkOrders_200Records()
shouldEnforceFLS_whenRunAsBuyerUser()
```

## Test Class Structure

```apex
@IsTest
private class CartServiceTest {

    @TestSetup
    static void setupTestData() {
        // Build full B2B data chain via TestDataFactory
        // WebStore → Account → BuyerGroup → Product → Pricebook → Cart
    }

    // --- Positive tests ---

    @IsTest
    static void shouldAddItemToCart_positiveCase() {
        // Arrange: query setup data
        // Act: Test.startTest() → call method → Test.stopTest()
        // Assert: verify expected outcome
    }

    // --- Negative tests ---

    @IsTest
    static void shouldThrowException_whenProductNotEntitled() {
        // Arrange → Act in try/catch → Assert exception
    }

    // --- Bulk tests ---

    @IsTest
    static void shouldProcessBulkCartItems_200Records() {
        // Arrange: create 200+ records
        // Act → Assert governor limits respected
    }

    // --- Permission tests ---

    @IsTest
    static void shouldEnforceFLS_whenRunAsBuyerUser() {
        // System.runAs(buyerUser) { ... }
    }
}
```

## B2B Commerce Test Data Chain

Every B2B Commerce test requires a minimum data chain. The `TestDataFactory` centralizes creation of this chain:

```
WebStore
 ├── BuyerAccount (Account + BuyerAccount activation)
 ├── BuyerGroup
 │    ├── BuyerGroupMember (links BuyerGroup → Account)
 │    └── WebStoreBuyerGroup (links BuyerGroup → WebStore)
 ├── ProductCatalog → ProductCategory
 │    └── Product2
 │         ├── PricebookEntry (Standard PB)
 │         ├── PricebookEntry (Custom PB)
 │         └── CommerceEntitlementProduct
 ├── Pricebook2 → WebStorePricebook
 │    └── BuyerGroupPricebook
 ├── CommerceEntitlementPolicy
 └── WebCart
      ├── CartDeliveryGroup
      └── CartItem
```

## Reference Files

| Topic | File |
|---|---|
| Apex test patterns, mocking, bulk tests, full examples | [apex-test-patterns.md](./apex-test-patterns.md) |
| LWC Jest setup, wire mocking, component tests | [lwc-jest-testing.md](./lwc-jest-testing.md) |
| TestDataFactory template and builder patterns | [data-factory.md](./data-factory.md) |

## Quick Decision Guide

```
Need to write an Apex test class for a service, selector, or trigger?
 → See apex-test-patterns.md

Need to mock HTTP callouts for payment, tax, or shipping integrations?
 → See apex-test-patterns.md § HttpCalloutMock

Need to write Jest tests for a commerce LWC component?
 → See lwc-jest-testing.md

Need to mock wire adapters or commerce modules in Jest?
 → See lwc-jest-testing.md § Mocking Commerce Modules

Need to create test data for B2B Commerce objects?
 → See data-factory.md

Need a full integration test setup (store + products + pricing + cart)?
 → See data-factory.md § Integration Test Setup
```

## Common Pitfalls

1. **Using `SeeAllData=true`** — Never use this annotation. B2B Commerce data is org-specific and makes tests fragile. Always create test data via `TestDataFactory`.

2. **Missing `Test.startTest()` / `Test.stopTest()`** — Without these, governor limit resets do not apply. Always wrap the method-under-test between them.

3. **Hardcoded IDs in tests** — Record IDs vary between orgs and sandboxes. Always query or create records dynamically.

4. **Incomplete data chain** — B2B Commerce objects have deep dependencies. A `CartItem` requires `WebCart → CartDeliveryGroup → Product2 → PricebookEntry → WebStore → BuyerGroup`. Missing any link causes silent failures.

5. **Not testing as buyer user** — Services that enforce CRUD/FLS behave differently for admin vs. buyer users. Use `System.runAs()` to test buyer context.

6. **Ignoring async boundaries** — `@future`, `Queueable`, and `Batch` methods execute after `Test.stopTest()`. Assert results only after the stop call.

7. **Skipping negative tests** — Always verify that invalid inputs throw the expected exception type and message.

8. **LWC tests without `flushPromises`** — Wire adapters and async operations require `await flushPromises()` before assertions. Without it, DOM updates are not reflected.

## Platform Limitations & Workarounds

### Hard Limits
| Limit | Value | Workaround |
|-------|-------|------------|
| Minimum code coverage for deployment | 85% (org-wide 75%, but B2B standard is 85%) | Use TestDataFactory to generate comprehensive data chains; cover positive, negative, and bulk paths |
| @TestSetup execution | Runs once per test class, not per method | Design setup data to be reusable across all methods in the class; avoid method-specific setup in @TestSetup |
| Test.startTest / Test.stopTest | Resets only synchronous governor limits (SOQL, DML, CPU) | For callout limits, use HttpCalloutMock; for async limits, use Test.getEventBus().deliver() |
| SeeAllData=true | Forbidden in B2B test classes (data isolation required) | Always create test data via TestDataFactory; never rely on org data |
| Max test execution time | 10 minutes per test class in CI | Split large test classes by domain; keep each class under 20 test methods |

### Feature Limitations
| Missing Feature | Impact | Workaround |
|----------------|--------|------------|
| Cannot test Experience Cloud UI with Apex tests | No native Apex-based storefront UI testing | Use Selenium, Playwright, or UTAM for E2E browser testing |
| HttpCalloutMock cannot simulate timeouts natively | Cannot verify timeout handling in Apex tests | Use `Test.isRunningTest()` flags to simulate timeout paths; wrap callout logic in a service class |
| Cannot mock ConnectApi calls directly | ConnectApi methods are static and cannot be stubbed | Wrap ConnectApi calls in a service class with a mockable interface; use dependency injection |
| B2B Commerce objects require complex test data chains | A single CartItem requires 8+ parent records | Use a centralized TestDataFactory with builder pattern (see data-factory.md) |
| Cannot test async Platform Event handlers synchronously | Platform Event triggers fire asynchronously even in tests | Use `Test.getEventBus().deliver()` between Test.startTest/stopTest to force synchronous delivery |

### Cross-Reference
- For complete limits, see `b2b-limitations-bestpractices` skill → `platform-limits.md`
- For known issues, see `b2b-limitations-bestpractices` skill → `known-issues-workarounds.md`

## Usage Notes

- Follow the security standards in `.cursor/rules/security-standards.mdc` for all test code that demonstrates CRUD/FLS patterns.
- Follow the naming conventions in `.cursor/rules/salesforce-b2b-general.mdc`.
- Follow the detailed testing standards in `.cursor/rules/testing-standards.mdc`.
- Use API version 62.0 unless the org explicitly requires older.
- All code examples target API version 59.0+ (Winter '24 and later).
