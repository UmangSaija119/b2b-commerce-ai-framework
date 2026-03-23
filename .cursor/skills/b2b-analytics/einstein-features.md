# Einstein AI & CRM Analytics for B2B Commerce

## Einstein Product Recommendations

Einstein Product Recommendations uses machine learning to suggest products based on buyer behavior, order history, and product affinity data.

### Prerequisites

| Requirement | Details |
|---|---|
| License | Einstein for Commerce (included in B2B Commerce Growth+) |
| Minimum data | ~200 orders with line items for model training |
| API version | 59.0+ |
| Store type | LWR-based B2B or B2B2C store |

### Setup Steps

1. **Enable Einstein Recommendations**
   - Navigate to **Setup > Einstein Recommendations**
   - Toggle **Enable Einstein Recommendations** to On
   - Select the WebStore(s) to activate

2. **Configure Recommendation Strategy**
   - Go to **Commerce App > Einstein > Recommendation Strategies**
   - Choose strategy type (see table below)
   - Assign to store pages via Experience Builder

3. **Place Recommendation Component**
   - Open **Experience Builder** for your store
   - Drag **Einstein Recommendations** component onto the desired page (PDP, cart, home)
   - Configure display settings (number of products, layout style)

4. **Train the Model**
   - Einstein automatically trains on order and interaction data
   - Initial training requires 24-48 hours after enablement
   - Model retrains weekly to incorporate new data

### Recommendation Strategy Types

| Strategy | Algorithm Basis | Best Placement | Use Case |
|---|---|---|---|
| Frequently Bought Together | Co-purchase analysis | Product Detail Page | Cross-sell complementary items |
| Customers Also Bought | Collaborative filtering | Product Detail Page | Broader cross-sell |
| Recently Viewed | Session history | Home page, Category page | Re-engagement |
| Top Sellers | Popularity ranking | Home page, Category page | New buyer guidance |
| Personalized for You | Buyer-specific ML model | Home page | Returning buyer engagement |
| Similar Products | Product attribute similarity | Product Detail Page | Alternative suggestions |

### Custom Recommendation Strategy (Apex)

Override or augment Einstein recommendations with a co-purchase analysis service:

```apex
public class CustomRecommendationService {

    @AuraEnabled(cacheable=true)
    public static List<Product2> getRecommendations(Id buyerAccountId, Id currentProductId, Integer maxResults) {
        Set<Id> previouslyOrdered = new Set<Id>();
        for (OrderItem oi : [
            SELECT Product2Id FROM OrderItem
            WHERE Order.AccountId = :buyerAccountId AND Order.Status = 'Activated'
            WITH SECURITY_ENFORCED
        ]) {
            previouslyOrdered.add(oi.Product2Id);
        }

        Set<Id> coOrderIds = new Set<Id>();
        for (OrderItem oi : [
            SELECT OrderId FROM OrderItem
            WHERE Product2Id = :currentProductId
            WITH SECURITY_ENFORCED
        ]) {
            coOrderIds.add(oi.OrderId);
        }

        List<AggregateResult> coProducts = [
            SELECT Product2Id, COUNT(Id) freq FROM OrderItem
            WHERE OrderId IN :coOrderIds
              AND Product2Id != :currentProductId
              AND Product2Id NOT IN :previouslyOrdered
            WITH SECURITY_ENFORCED
            GROUP BY Product2Id
            ORDER BY COUNT(Id) DESC
            LIMIT :maxResults
        ];

        Set<Id> recommendedIds = new Set<Id>();
        for (AggregateResult ar : coProducts) {
            recommendedIds.add((Id) ar.get('Product2Id'));
        }

        return [
            SELECT Id, Name, StockKeepingUnit, Description FROM Product2
            WHERE Id IN :recommendedIds AND IsActive = true
            WITH SECURITY_ENFORCED
        ];
    }
}
```

## Einstein Search Recommendations

Einstein Search Recommendations improve search relevance by learning from buyer query patterns and click-through behavior.

### Configuration

1. **Setup > Search Manager** (within Commerce App)
2. Enable **Einstein Search Dictionaries**:
   - **Synonyms**: Automatically groups related terms (e.g., "bolt" and "fastener")
   - **Search Suggestions**: Type-ahead suggestions based on popular queries
3. Configure **Search Promotion Rules** to boost specific products for targeted queries
4. Review **Search Analytics** to identify low-performing queries

### Search Tuning Levers

| Lever | Effect | Configuration Location |
|---|---|---|
| Synonyms | Maps alternative terms to canonical terms | Search Manager > Synonyms |
| Promoted Results | Pins specific products to top of results | Search Manager > Promotions |
| Blacklisted Terms | Excludes irrelevant terms from indexing | Search Manager > Stop Words |
| Facet Configuration | Controls filter options shown to buyers | Search Manager > Facets |
| Sortable Fields | Defines available sort options | Search Manager > Sort Fields |
| Searchable Fields | Adds custom fields to search index | Search Manager > Searchable Fields |

## CRM Analytics (Tableau CRM) for B2B Commerce

CRM Analytics provides advanced analytics capabilities beyond standard reports, including pre-built dashboards, dataflows, and predictive models.

### Pre-Built B2B Commerce Dashboards

| Dashboard | KPIs Included | Data Sources |
|---|---|---|
| Commerce Performance | GMV, AOV, order trends, conversion | Order, OrderItem, WebCart |
| Product Insights | Top sellers, category mix, product trends | OrderItem, Product2, ProductCategory |
| Buyer Analytics | Buyer segments, LTV, purchase frequency | Order, Account, BuyerGroup |
| Search & Discovery | Query volume, zero results, click-through | CommerceSearchQuery (custom) |

### Setting Up CRM Analytics

1. **Assign Licenses**
   - Users need `CRM Analytics Plus` or `CRM Analytics Growth` license
   - Assign the `CRM Analytics Plus Admin` or `CRM Analytics Plus User` permission set

2. **Create a B2B Commerce Analytics App**
   - Navigate to **Analytics Studio > Create > App**
   - Select **Start from Template** if B2B Commerce template is available
   - Or create a **Blank App** and build custom dashboards

3. **Configure Dataflows**
   - Dataflows extract, transform, and load Salesforce data into analytics datasets
   - Schedule dataflows to run daily (overnight) for fresh data

### Dataflow Example: Order Analytics Dataset

```json
{
    "Extract_Orders": {
        "action": "sfdcDigest",
        "parameters": {
            "object": "Order",
            "fields": [
                { "name": "Id" },
                { "name": "AccountId" },
                { "name": "TotalAmount" },
                { "name": "Status" },
                { "name": "OrderedDate" },
                { "name": "SalesStoreId" }
            ],
            "filterConditions": [
                { "field": "Status", "operator": "=", "value": "Activated" }
            ]
        }
    },
    "Extract_OrderItems": {
        "action": "sfdcDigest",
        "parameters": {
            "object": "OrderItem",
            "fields": [
                { "name": "Id" },
                { "name": "OrderId" },
                { "name": "Product2Id" },
                { "name": "Quantity" },
                { "name": "UnitPrice" },
                { "name": "TotalPrice" }
            ]
        }
    },
    "Augment_Orders_Items": {
        "action": "augment",
        "parameters": {
            "left": "Extract_Orders",
            "leftKey": [ "Id" ],
            "right": "Extract_OrderItems",
            "rightKey": [ "OrderId" ],
            "relationship": "OrderItems",
            "operation": "LookupSingleValue"
        }
    },
    "Register_Dataset": {
        "action": "sfdcRegister",
        "parameters": {
            "source": "Augment_Orders_Items",
            "alias": "B2B_Order_Analytics",
            "name": "B2B Order Analytics"
        }
    }
}
```

### Commerce Insights Dashboard

The Commerce Insights dashboard (available in some B2B Commerce editions) provides:

- **Revenue overview**: GMV, order count, AOV with period comparisons
- **Product performance**: Top products, trending products, declining products
- **Buyer health**: Active buyers, new buyers, churning buyers
- **Funnel analysis**: Visit → Search → PDP View → Add to Cart → Order

Access via **Commerce App > Analytics > Commerce Insights** (when enabled).

## Predictive Analytics for Buyer Behavior

### Next Best Product Prediction

Use Einstein Prediction Builder to predict which product a buyer is most likely to purchase next:

1. **Setup > Einstein Prediction Builder > New Prediction**
2. **Object**: Account (or a custom junction object)
3. **Prediction type**: Which records? (classification)
4. **What to predict**: Next product category to purchase
5. **Segment**: Active buyer accounts with 3+ orders
6. **Example fields to include**:
   - Last ordered product family
   - Order frequency (custom formula field)
   - Average order value
   - Industry
   - Buyer group membership
7. **Train and activate** the prediction

### Churn Prediction

Identify buyer accounts at risk of churning:

1. **Define churn**: No order placed in the last 90 days (configurable)
2. **Create prediction**:
   - Object: Account
   - Predict: `Is_Churning__c` (custom checkbox, set by batch job)
   - Signals: Days since last order, order frequency trend, support case count, login frequency
3. **Actionable output**: Feed prediction scores into a Flow that assigns follow-up tasks to account managers

### Churn Risk Scoring (Apex Batch)

Implement `Database.Batchable<SObject>` to score all buyer accounts:

1. **start()**: Query accounts in `BuyerGroupMember` with their last 10 activated orders (subquery)
2. **execute()**: Calculate a 0-100 churn score per account based on:
   - Days since last order (>180 days = +40, >90 = +25, >60 = +10)
   - Order frequency (<3 orders = +20, <2 = +15)
   - Average order value (<$500 = +15)
3. Map score to level: High (70+), Medium (40-69), Low (<40)
4. Update `Churn_Risk_Score__c` and `Churn_Risk_Level__c` using `Security.stripInaccessible(AccessType.UPDATABLE)`
5. Schedule nightly via `System.schedule()` or a Flow

## Einstein GPT for Commerce

Einstein GPT generates AI-powered content for B2B Commerce:

### Use Cases for Einstein GPT in B2B

Use the `ConnectApi.EinsteinLlm` Apex API to generate content. Create an `@InvocableMethod` class that accepts product name and features, constructs a prompt with B2B audience context, and returns the generated text. Key config: set `maxTokens` (250 recommended), specify the model (`sfdc_ai__DefaultGPT4Omni`), and include audience/tone in the prompt.

| Use Case | Prompt Strategy | Output |
|---|---|---|
| Product descriptions | Product name + specs + audience | Marketing-ready description |
| Search synonym generation | Product category + common terms | Synonym dictionary entries |
| Email content for reorder reminders | Account history + product name | Personalized email body |
| RFQ response drafts | Product specs + pricing tier | Quote email template |

## Recommendation Strategy Configuration

### A/B Testing Recommendations

Test different recommendation strategies to optimize conversion:

1. **Create two recommendation strategies** (e.g., "Frequently Bought Together" vs. "Personalized for You")
2. **Configure audience split**:
   - Use a custom field or buyer segment to split traffic
   - Assign Strategy A to 50% of buyer groups, Strategy B to 50%
3. **Measure results** over 4-6 weeks:
   - Click-through rate on recommendations
   - Add-to-cart rate from recommendation clicks
   - Revenue attributed to recommendations
4. **Promote the winner**: Apply the higher-performing strategy to all buyers

### Tracking Recommendation Performance

Create a custom object to log recommendation interactions:

**Custom Object**: `RecommendationEvent__c`

| Field | Type | Description |
|---|---|---|
| `Strategy__c` | Picklist | Which strategy generated the recommendation |
| `RecommendedProductId__c` | Lookup(Product2) | Product that was recommended |
| `SourceProductId__c` | Lookup(Product2) | Product page where recommendation appeared |
| `AccountId__c` | Lookup(Account) | Buyer account |
| `Action__c` | Picklist | Impression / Click / AddToCart / Purchase |
| `WebStoreId__c` | Lookup(WebStore) | Store context |

### Performance Analysis

Aggregate `RecommendationEvent__c` by `Strategy__c` and `Action__c` in Apex or CRM Analytics SAQL to compare click-through, add-to-cart, and purchase rates across strategies.

## Troubleshooting

| Symptom | Likely Cause |
|---|---|
| Einstein Recommendations not showing | Insufficient order data (<200 orders); model still training |
| Recommendations show out-of-stock products | Filter not configured; add inventory check to recommendation service |
| CRM Analytics dataset shows stale data | Dataflow not scheduled or failed; check dataflow monitor |
| Prediction Builder accuracy is low | Insufficient training data or weak signal fields; add more features |
| Einstein GPT returns generic content | Prompt too vague; include specific product attributes and audience |
| Recommendation A/B test results inconclusive | Sample size too small or test duration too short; run for 4+ weeks |
| Search recommendations missing | Einstein Search Dictionaries not enabled; check Search Manager |
