---
name: b2b-devops
description: >
  Set up and manage Salesforce DX projects, CI/CD pipelines, scratch org
  configuration, and deployment strategies for B2B Commerce. Use when configuring
  SFDX projects, building CI/CD pipelines, setting up scratch orgs, or planning
  deployment strategies.
---

# B2B Commerce DevOps Skill

## SFDX Project Structure for B2B Commerce

A well-organized SFDX project separates B2B Commerce metadata by functional domain
and keeps deployment units small and testable.

```
project/force-app/
├── main/
│   └── default/
│       ├── classes/
│       │   ├── controllers/
│       │   ├── services/
│       │   ├── selectors/
│       │   ├── domains/
│       │   ├── integrations/
│       │   ├── utils/
│       │   └── tests/
│       ├── lwc/
│       │   ├── productComponents/
│       │   ├── cartComponents/
│       │   ├── checkoutComponents/
│       │   ├── orderComponents/
│       │   └── sharedComponents/
│       ├── triggers/
│       ├── flows/
│       ├── objects/
│       ├── permissionsets/
│       ├── customMetadata/
│       ├── experiences/         # Experience Cloud site bundles
│       ├── networkBranding/
│       └── staticresources/
├── b2b-config/
│   └── default/
│       ├── customMetadata/      # B2B-specific config (IntegrationConfig__mdt, etc.)
│       ├── objects/             # Custom objects for B2B extensions
│       └── permissionsets/      # B2B permission sets
└── unpackaged/
    └── config/                  # Environment-specific metadata (not deployed via CI)
        ├── profiles/
        └── settings/
```

### Package Directory Configuration

```json
{
  "packageDirectories": [
    {
      "path": "project/force-app",
      "default": true
    },
    {
      "path": "b2b-config",
      "default": false
    }
  ],
  "namespace": "",
  "sfdcLoginUrl": "https://login.salesforce.com",
  "sourceApiVersion": "62.0"
}
```

## Environment Strategy

B2B Commerce projects require a multi-environment promotion pipeline to validate
complex storefront configurations, buyer entitlements, and checkout flows before
production deployment.

```
Developer Sandbox / Scratch Org
 │  Purpose: individual feature development
 │  Refresh: on demand (scratch orgs) or daily
 │
 ▼
Integration / Dev Sandbox
 │  Purpose: merge validation, automated tests
 │  Type: Developer Pro or Partial Copy
 │
 ▼
QA Sandbox
 │  Purpose: functional testing, regression
 │  Type: Partial Copy
 │  Includes: representative buyer accounts, products, price books
 │
 ▼
UAT Sandbox
 │  Purpose: user acceptance, performance testing
 │  Type: Full Copy (mirrors production data)
 │  Includes: full product catalog, real buyer group configurations
 │
 ▼
Production
   Deployment: scheduled release window
   Strategy: delta deployment (changed metadata only)
   Rollback: quick deploy ID or hotfix branch
```

### Environment-Specific Considerations

| Environment | B2B Commerce Specifics |
|---|---|
| Scratch Org | Requires `B2BCommerce` feature; needs post-create setup scripts for store |
| Dev Sandbox | Shared integration testing; may have stale product data |
| QA Sandbox | Needs representative catalog (100–500 products), buyer groups, entitlements |
| UAT Sandbox | Full copy recommended; validate pricing, promotions, checkout end-to-end |
| Production | Deploy during low-traffic window; verify storefront health post-deploy |

## Deployment Checklist

### Pre-Deployment

- [ ] All unit tests pass locally with ≥ 75% coverage (target 85%+)
- [ ] PMD static analysis passes with no critical violations
- [ ] ESLint passes on all LWC components
- [ ] `sfdx-project.json` version is correct
- [ ] All dependencies (managed packages) are installed in the target org
- [ ] Experience Cloud site is deactivated if deploying breaking changes
- [ ] Data migration scripts prepared (if needed)

### Deployment Execution

- [ ] Authenticate to target org via JWT or web flow
- [ ] Run delta deployment (changed components only) or full deployment
- [ ] Execute all local tests in the target org
- [ ] Verify deployment status in Setup → Deployment Status

### Post-Deployment

- [ ] Publish the Experience Cloud site
- [ ] Verify storefront loads for buyer and guest users
- [ ] Validate product search and catalog browsing
- [ ] Test add-to-cart and checkout flow end-to-end
- [ ] Confirm price books and entitlements are active
- [ ] Verify integrations (ERP sync, payment gateway)
- [ ] Monitor error logs for 24 hours post-deploy
- [ ] Communicate deployment status to stakeholders

## Deployment Strategy Decision Tree

```
What type of change is this?
├── Metadata only (Apex, LWC, Flows, objects)
│   ├── Small change (< 20 components)?
│   │   └── Delta deployment via sfdx-git-delta
│   └── Large change (new feature, refactor)?
│       └── Full package deployment
│
├── Data changes (records, config data)
│   ├── Custom Metadata Types?
│   │   └── Deploy as metadata via SFDX
│   └── Regular records (products, price books)?
│       └── Data migration script (SFDX data:import or Data Loader)
│
├── Experience Cloud site changes
│   └── Deploy ExperienceBundle metadata
│       Post-deploy: publish site via API or Setup
│
└── Managed package upgrade
    └── Install package first, then deploy dependent customizations
```

## Rollback Strategy

```
Deployment failed or critical issue detected?
├── During deployment
│   └── Deployment auto-rolls back on test failure (default behavior)
│
├── After deployment (issue in production)
│   ├── Can you fix forward quickly?
│   │   └── YES → Hotfix branch → delta deploy
│   │   └── NO  → Roll back
│   │
│   └── Rollback steps:
│       1. Identify last known good commit/tag
│       2. Deploy from that commit (full deployment)
│       3. Or use Quick Deploy with a validated deployment ID
│       4. Re-publish Experience Cloud site
│       5. Verify storefront functionality
│       6. Run smoke tests
```

## Release Management

### Git Branching Strategy

```
main (production-ready)
 ├── release/v2.3.0    ← cut from develop when ready
 ├── develop            ← integration branch
 │   ├── feature/JIRA-123-cart-validation
 │   ├── feature/JIRA-456-pricing-service
 │   └── bugfix/JIRA-789-checkout-error
 └── hotfix/JIRA-999-prod-fix  ← direct from main
```

### Versioning Convention

Use semantic versioning: `MAJOR.MINOR.PATCH`

| Change Type | Version Bump | Example |
|---|---|---|
| Breaking change (object schema, API) | MAJOR | 2.0.0 → 3.0.0 |
| New feature (backward compatible) | MINOR | 2.3.0 → 2.4.0 |
| Bug fix, config tweak | PATCH | 2.3.0 → 2.3.1 |

## Quick Decision Guide

```
Setting up a new SFDX project or configuring project structure?
 → See sfdx-project-setup.md

Building or modifying a CI/CD pipeline?
 → See ci-cd-pipelines.md

Creating or configuring scratch orgs for B2B Commerce?
 → See scratch-org-config.md

Need to deploy to a specific environment?
 → Use the deployment checklist above

Need to roll back a deployment?
 → Use the rollback strategy above
```

## Reference Files

| Topic | File |
|---|---|
| SFDX project setup, source format, .forceignore, VS Code config | [sfdx-project-setup.md](./sfdx-project-setup.md) |
| CI/CD pipelines (GitHub Actions, Jenkins, Azure DevOps) | [ci-cd-pipelines.md](./ci-cd-pipelines.md) |
| Scratch org configuration, setup scripts, pool strategies | [scratch-org-config.md](./scratch-org-config.md) |

## Common Pitfalls

1. **Deploying Experience Cloud without publishing** — Metadata deployment alone does
   not make site changes live. Always publish the site after deploying ExperienceBundle.

2. **Missing managed package in target org** — If your customizations reference the
   B2B Commerce managed package (e.g., `commerce` namespace), the package must be
   installed before deploying dependent metadata.

3. **Stale scratch org definitions** — B2B Commerce features change across releases.
   Keep `config/project-scratch-def.json` updated to match the latest required features.

4. **Not running tests in production** — Even delta deployments should include
   `--test-level RunLocalTests` to catch regressions early.

5. **Ignoring deployment order** — Custom objects must deploy before Apex classes that
   reference them. Use package directories or deploy manifests to control order.

6. **Hardcoded org IDs in metadata** — Profiles, sharing rules, and some metadata
   contain org-specific IDs. Use `.forceignore` to exclude environment-specific metadata.

7. **Skipping UAT for B2B checkout** — Checkout flows depend on payment gateways,
   shipping calculators, and tax engines. Always validate the full flow in UAT.

8. **No rollback plan** — Every production deployment must have a documented rollback
   procedure, including Quick Deploy IDs and hotfix branch readiness.

## Platform Limitations & Workarounds

### Hard Limits
| Limit | Value | Workaround |
|-------|-------|------------|
| Scratch org lifespan | 30 days maximum | Automate scratch org creation in CI; use org pools (e.g., sfdx-pool) for developer readiness |
| Scratch org daily creation limit | Varies by Dev Hub edition (6 for Developer, 80 for Enterprise) | Use org pooling; share scratch orgs for integration testing; recycle with `sf org delete scratch` |
| Experience Bundle metadata conflicts | Bundle files conflict frequently during parallel development | Use `.forceignore` for volatile files; merge Experience Bundle changes manually; deploy site bundles separately |
| Max deployment size | 10,000 components / 400 MB | Split into multiple package directories; use delta deployment (sfdx-git-delta) |
| Metadata API deploy timeout | 10 minutes default | Increase timeout with `--wait` flag; split large deployments into smaller batches |

### Feature Limitations
| Missing Feature | Impact | Workaround |
|----------------|--------|------------|
| No native delta deployment in SFDX | Full deployments are slow and risk unintended overwrites | Use `sfdx-git-delta` plugin to generate package.xml from git diff |
| B2B Commerce store config is not fully metadata-driven | WebStore, BuyerGroup assignments, and entitlement policies require post-deploy setup | Create post-deploy Apex scripts or SFDX plugins to automate store configuration |
| Permission set assignments are not deployable as metadata | Assignments must be re-applied after sandbox refresh or scratch org creation | Script assignments with `sf org assign permset`; include in CI post-deploy steps |
| Experience site publish required after every deployment | Site changes are not visible until explicitly published | Automate publish via Connect API (`/connect/communities/{id}/publish`) in CI pipeline |
| No native rollback for Salesforce deployments | Cannot undo a deployment atomically | Tag releases in git; deploy from the previous tag; use Quick Deploy IDs for validated packages |

### Cross-Reference
- For complete limits, see `b2b-limitations-bestpractices` skill → `platform-limits.md`
- For known issues, see `b2b-limitations-bestpractices` skill → `known-issues-workarounds.md`

## Usage Notes

- Follow the naming conventions in `.cursor/rules/salesforce-b2b-general.mdc`.
- Follow the security standards in `.cursor/rules/security-standards.mdc` for all Apex code.
- When generating pipeline YAML, use API version 62.0 unless the org explicitly requires older.
- Always use Named Credentials for org authentication in CI/CD — never hardcode credentials.
- For multi-org architectures, each org requires its own CI/CD pipeline configuration.
