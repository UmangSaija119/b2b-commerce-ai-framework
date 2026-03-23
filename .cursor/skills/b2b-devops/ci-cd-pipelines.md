# CI/CD Pipelines for Salesforce B2B Commerce

## Pipeline Architecture Overview

```
Developer pushes code
 │
 ▼
CI Pipeline (on PR / push to develop)
 ├── Authenticate to target org (JWT flow)
 ├── Run static analysis (PMD, ESLint)
 ├── Run LWC Jest tests
 ├── Deploy to CI sandbox / scratch org
 ├── Run Apex tests
 └── Report results (PR comment, Slack, email)
 │
 ▼
CD Pipeline (on merge to main / release branch)
 ├── Authenticate to target org (JWT flow)
 ├── Delta or full deployment
 ├── Run all local tests
 ├── Quality gate check (coverage ≥ 75%)
 ├── Publish Experience Cloud site
 └── Notify stakeholders
```

## GitHub Actions Workflow

### CI Pipeline (Pull Request Validation)

```yaml
# .github/workflows/ci.yml
name: B2B Commerce CI

on:
  pull_request:
    branches: [develop, main]
    paths:
      - 'force-app/**'
      - 'b2b-config/**'

jobs:
  validate:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout source
        uses: actions/checkout@v4
        with:
          fetch-depth: 0

      - name: Install Salesforce CLI
        run: npm install -g @salesforce/cli

      - name: Authenticate to org
        run: |
          echo "${{ secrets.SFDX_AUTH_JWT_KEY }}" > server.key
          sf org login jwt \
            --client-id ${{ secrets.SFDX_CONSUMER_KEY }} \
            --jwt-key-file server.key \
            --username ${{ secrets.SFDX_USERNAME }} \
            --set-default \
            --alias target-org

      - name: Run PMD static analysis
        uses: pmd/pmd-github-action@v2
        with:
          sourcePath: 'force-app/main/default/classes'
          rulesets: 'ruleset.xml'
          analyzeModifiedFilesOnly: true

      - name: Install LWC dependencies
        run: npm ci

      - name: Run ESLint on LWC
        run: npx eslint force-app/main/default/lwc/

      - name: Run LWC Jest tests
        run: npm test

      - name: Validate deployment (check-only)
        run: |
          sf project deploy start \
            --source-dir force-app \
            --target-org target-org \
            --test-level RunLocalTests \
            --dry-run \
            --wait 60

      - name: Clean up
        if: always()
        run: rm -f server.key
```

### CD Pipeline (Deployment)

```yaml
# .github/workflows/cd.yml
name: B2B Commerce Deploy

on:
  push:
    branches: [main]

jobs:
  deploy:
    runs-on: ubuntu-latest
    environment: production
    steps:
      - name: Checkout source
        uses: actions/checkout@v4
        with:
          fetch-depth: 0

      - name: Install Salesforce CLI
        run: npm install -g @salesforce/cli

      - name: Authenticate to production
        run: |
          echo "${{ secrets.PROD_JWT_KEY }}" > server.key
          sf org login jwt \
            --client-id ${{ secrets.PROD_CONSUMER_KEY }} \
            --jwt-key-file server.key \
            --username ${{ secrets.PROD_USERNAME }} \
            --set-default \
            --alias prod-org

      - name: Deploy to production
        run: |
          sf project deploy start \
            --source-dir force-app \
            --source-dir b2b-config \
            --target-org prod-org \
            --test-level RunLocalTests \
            --wait 120

      - name: Publish Experience Cloud site
        run: |
          sf community publish \
            --name "B2B Commerce Store" \
            --target-org prod-org

      - name: Notify Slack
        if: always()
        uses: slackapi/slack-github-action@v1
        with:
          payload: |
            {
              "text": "B2B Commerce deployment ${{ job.status }}: ${{ github.sha }}"
            }
        env:
          SLACK_WEBHOOK_URL: ${{ secrets.SLACK_WEBHOOK }}

      - name: Clean up
        if: always()
        run: rm -f server.key
```

## Jenkins Pipeline

```groovy
// Jenkinsfile
pipeline {
    agent any

    environment {
        SFDX_CONSUMER_KEY = credentials('sfdx-consumer-key')
        SFDX_JWT_KEY      = credentials('sfdx-jwt-key-file')
        SFDX_USERNAME     = credentials('sfdx-username')
        CONNECTED_APP_KEY = credentials('connected-app-consumer-key')
    }

    stages {
        stage('Install CLI') {
            steps {
                sh 'npm install -g @salesforce/cli'
            }
        }

        stage('Authenticate') {
            steps {
                sh """
                    sf org login jwt \
                      --client-id ${CONNECTED_APP_KEY} \
                      --jwt-key-file ${SFDX_JWT_KEY} \
                      --username ${SFDX_USERNAME} \
                      --set-default \
                      --alias target-org
                """
            }
        }

        stage('Static Analysis') {
            parallel {
                stage('PMD') {
                    steps {
                        sh 'pmd check -d force-app/main/default/classes -R ruleset.xml -f csv -r pmd-results.csv'
                    }
                }
                stage('ESLint') {
                    steps {
                        sh 'npx eslint force-app/main/default/lwc/ --format json --output-file eslint-results.json'
                    }
                }
            }
        }

        stage('LWC Tests') {
            steps {
                sh 'npm ci && npm test -- --ci --coverage'
            }
        }

        stage('Deploy') {
            steps {
                sh """
                    sf project deploy start \
                      --source-dir force-app \
                      --target-org target-org \
                      --test-level RunLocalTests \
                      --wait 120
                """
            }
        }

        stage('Quality Gate') {
            steps {
                script {
                    def coverage = sh(
                        script: "sf apex get test --target-org target-org --code-coverage --json | jq '.result.summary.orgWideCoverage' -r",
                        returnStdout: true
                    ).trim().replace('%', '')
                    if (coverage.toFloat() < 75.0) {
                        error "Code coverage ${coverage}% is below the 75% threshold"
                    }
                }
            }
        }
    }

    post {
        success {
            slackSend(channel: '#deployments', message: "B2B deployment SUCCESS: ${env.BUILD_URL}")
        }
        failure {
            slackSend(channel: '#deployments', message: "B2B deployment FAILED: ${env.BUILD_URL}")
        }
        always {
            archiveArtifacts artifacts: '*-results.*', allowEmptyArchive: true
        }
    }
}
```

## Azure DevOps Pipeline

```yaml
# azure-pipelines.yml
trigger:
  branches:
    include:
      - main
      - develop

pool:
  vmImage: 'ubuntu-latest'

variables:
  - group: SalesforceCredentials

stages:
  - stage: Validate
    displayName: 'Validate & Test'
    condition: eq(variables['Build.Reason'], 'PullRequest')
    jobs:
      - job: ValidateDeployment
        steps:
          - task: NodeTool@0
            inputs:
              versionSpec: '18.x'

          - script: npm install -g @salesforce/cli
            displayName: 'Install Salesforce CLI'

          - script: |
              echo "$(SFDX_JWT_KEY)" > server.key
              sf org login jwt \
                --client-id $(SFDX_CONSUMER_KEY) \
                --jwt-key-file server.key \
                --username $(SFDX_USERNAME) \
                --set-default \
                --alias target-org
            displayName: 'Authenticate'

          - script: npm ci && npm test
            displayName: 'LWC Jest Tests'

          - script: |
              sf project deploy start \
                --source-dir force-app \
                --target-org target-org \
                --test-level RunLocalTests \
                --dry-run \
                --wait 60
            displayName: 'Validate Deployment'

          - script: rm -f server.key
            displayName: 'Clean Up'
            condition: always()

  - stage: Deploy
    displayName: 'Deploy to Production'
    condition: and(succeeded(), eq(variables['Build.SourceBranch'], 'refs/heads/main'))
    jobs:
      - deployment: DeployProd
        environment: 'production'
        strategy:
          runOnce:
            deploy:
              steps:
                - script: npm install -g @salesforce/cli
                  displayName: 'Install CLI'
                - script: |
                    echo "$(PROD_JWT_KEY)" > server.key
                    sf org login jwt \
                      --client-id $(PROD_CONSUMER_KEY) \
                      --jwt-key-file server.key \
                      --username $(PROD_USERNAME) \
                      --set-default \
                      --alias prod-org
                  displayName: 'Authenticate Prod'
                - script: |
                    sf project deploy start \
                      --source-dir force-app \
                      --source-dir b2b-config \
                      --target-org prod-org \
                      --test-level RunLocalTests \
                      --wait 120
                  displayName: 'Deploy'
                - script: rm -f server.key
                  displayName: 'Clean Up'
                  condition: always()
```

## Delta Deployment Strategy

Delta deployments only push changed metadata, reducing deployment time and risk.

### Using sfdx-git-delta (sgd)

```bash
# Install the plugin
sf plugins install sfdx-git-delta

# Generate delta package between two commits
sf sgd source delta \
  --from "HEAD~1" \
  --to "HEAD" \
  --output delta-package/ \
  --source force-app/

# Deploy only changed components
sf project deploy start \
  --source-dir delta-package/force-app \
  --target-org target-org \
  --test-level RunLocalTests \
  --wait 60
```

### Delta Deployment in GitHub Actions

```yaml
- name: Generate delta package
  run: |
    sf plugins install sfdx-git-delta
    sf sgd source delta \
      --from ${{ github.event.before }} \
      --to ${{ github.sha }} \
      --output delta-package/ \
      --source force-app/

- name: Deploy delta
  run: |
    if [ -d "delta-package/force-app" ]; then
      sf project deploy start \
        --source-dir delta-package/force-app \
        --target-org target-org \
        --test-level RunLocalTests \
        --wait 60
    else
      echo "No metadata changes detected"
    fi

- name: Deploy destructive changes
  run: |
    if [ -f "delta-package/destructiveChanges/destructiveChanges.xml" ]; then
      sf project deploy start \
        --metadata-dir delta-package/destructiveChanges \
        --target-org target-org \
        --wait 30
    fi
```

## Quality Gates

### PMD Ruleset for Apex

```xml
<!-- ruleset.xml -->
<?xml version="1.0" encoding="UTF-8"?>
<ruleset name="B2B Commerce Rules"
         xmlns="http://pmd.sourceforge.net/ruleset/2.0.0">
    <description>PMD rules for B2B Commerce Apex</description>

    <rule ref="category/apex/bestpractices.xml/ApexUnitTestClassShouldHaveAsserts" />
    <rule ref="category/apex/bestpractices.xml/ApexUnitTestShouldNotUseSeeAllDataTrue" />
    <rule ref="category/apex/security.xml/ApexSharingViolations" />
    <rule ref="category/apex/security.xml/ApexSOQLInjection" />
    <rule ref="category/apex/security.xml/ApexCRUDViolation" />
    <rule ref="category/apex/performance.xml/AvoidSoqlInLoops" />
    <rule ref="category/apex/performance.xml/AvoidDmlStatementsInLoops" />
    <rule ref="category/apex/errorprone.xml/EmptyCatchBlock" />
    <rule ref="category/apex/design.xml/CyclomaticComplexity">
        <properties>
            <property name="classReportLevel" value="40" />
            <property name="methodReportLevel" value="15" />
        </properties>
    </rule>
</ruleset>
```

### ESLint Configuration for LWC

```json
{
  "extends": ["@salesforce/eslint-config-lwc/recommended"],
  "rules": {
    "no-console": "warn",
    "no-unused-vars": "error",
    "@lwc/lwc/no-api-reassignments": "error",
    "@lwc/lwc/no-async-operation": "warn"
  }
}
```

### Test Coverage Threshold

```bash
# Check coverage after test run
sf apex run test \
  --target-org target-org \
  --test-level RunLocalTests \
  --code-coverage \
  --result-format json \
  --output-dir test-results/ \
  --wait 30

# Parse coverage — fail if below threshold
COVERAGE=$(jq '.result.summary.orgWideCoverage' test-results/test-run-id.json -r | tr -d '%')
if (( $(echo "$COVERAGE < 75" | bc -l) )); then
  echo "FAIL: Coverage $COVERAGE% < 75%"
  exit 1
fi
```

## Secrets Management

### GitHub Secrets

| Secret Name | Purpose |
|---|---|
| `SFDX_CONSUMER_KEY` | Connected App consumer key |
| `SFDX_AUTH_JWT_KEY` | Private key (PEM) for JWT auth |
| `SFDX_USERNAME` | Org username for authentication |
| `SLACK_WEBHOOK` | Slack incoming webhook URL |
| `PROD_CONSUMER_KEY` | Production Connected App key |
| `PROD_JWT_KEY` | Production JWT private key |
| `PROD_USERNAME` | Production org username |

### Jenkins Credentials

```groovy
// Store in Jenkins → Manage Jenkins → Manage Credentials
// Types: Secret text, Secret file, Username with password
environment {
    CONSUMER_KEY = credentials('sf-consumer-key')       // Secret text
    JWT_KEY_FILE = credentials('sf-jwt-key-file')       // Secret file
    SF_USERNAME  = credentials('sf-username')            // Secret text
}
```

### Azure Key Vault Integration

```yaml
variables:
  - group: SalesforceCredentials  # Variable group linked to Azure Key Vault

# In the Key Vault, store:
# - SFDX-CONSUMER-KEY
# - SFDX-JWT-KEY
# - SFDX-USERNAME
# Azure automatically maps hyphens to underscores in pipeline variables
```

## Deployment Notifications

### Slack Notification (GitHub Actions)

```yaml
- name: Notify Slack
  if: always()
  uses: slackapi/slack-github-action@v1
  with:
    payload: |
      {
        "blocks": [
          {
            "type": "section",
            "text": {
              "type": "mrkdwn",
              "text": "*B2B Commerce Deploy*\nStatus: ${{ job.status }}\nBranch: `${{ github.ref_name }}`\nCommit: `${{ github.sha }}`\n<${{ github.server_url }}/${{ github.repository }}/actions/runs/${{ github.run_id }}|View Run>"
            }
          }
        ]
      }
  env:
    SLACK_WEBHOOK_URL: ${{ secrets.SLACK_WEBHOOK }}
```

### Microsoft Teams Notification

```yaml
- name: Notify Teams
  if: always()
  run: |
    curl -H "Content-Type: application/json" -d '{
      "title": "B2B Commerce Deployment",
      "text": "Status: ${{ job.status }} | Branch: ${{ github.ref_name }} | [View Run](${{ github.server_url }}/${{ github.repository }}/actions/runs/${{ github.run_id }})"
    }' ${{ secrets.TEAMS_WEBHOOK }}
```

## Multi-Environment Promotion Pipeline

```yaml
# .github/workflows/promote.yml
name: Promote Across Environments

on:
  workflow_dispatch:
    inputs:
      target:
        description: 'Target environment'
        required: true
        type: choice
        options:
          - qa
          - uat
          - production

jobs:
  promote:
    runs-on: ubuntu-latest
    environment: ${{ github.event.inputs.target }}
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0

      - name: Install CLI
        run: npm install -g @salesforce/cli

      - name: Authenticate
        run: |
          echo "${{ secrets.JWT_KEY }}" > server.key
          sf org login jwt \
            --client-id ${{ secrets.CONSUMER_KEY }} \
            --jwt-key-file server.key \
            --username ${{ secrets.ORG_USERNAME }} \
            --set-default \
            --alias target-org

      - name: Deploy
        run: |
          sf project deploy start \
            --source-dir force-app \
            --source-dir b2b-config \
            --target-org target-org \
            --test-level RunLocalTests \
            --wait 120

      - name: Clean up
        if: always()
        run: rm -f server.key
```

## Rollback Strategy

### Using Quick Deploy

```bash
# After a validated deployment, you receive a deploy ID
# Store this ID as the rollback point

# To quick-deploy a previously validated package:
sf project deploy quick --job-id <validatedDeployId> --target-org prod-org
```

### Git-Based Rollback

```bash
# Identify the last known good commit
git log --oneline -10

# Create rollback deployment from that commit
git checkout <good-commit-hash>
sf project deploy start \
  --source-dir force-app \
  --target-org prod-org \
  --test-level RunLocalTests \
  --wait 120
```

### Destructive Changes (Remove Metadata)

```xml
<!-- destructiveChanges/destructiveChanges.xml -->
<?xml version="1.0" encoding="UTF-8"?>
<Package xmlns="http://soap.sforce.com/2006/04/metadata">
    <types>
        <members>BrokenApexClass</members>
        <name>ApexClass</name>
    </types>
    <version>62.0</version>
</Package>
```

```bash
sf project deploy start \
  --metadata-dir destructiveChanges/ \
  --target-org prod-org \
  --wait 30
```

## Troubleshooting Common Failures

| Failure | Cause | Fix |
|---|---|---|
| `INVALID_SESSION_ID` | JWT auth expired or misconfigured | Regenerate Connected App keys; check certificate expiry |
| `INSUFFICIENT_ACCESS` | Deploying user lacks permissions | Assign System Administrator profile or Modify All Data |
| `TEST_FAILURE` | Apex test failures in target org | Fix tests locally; check for data-dependent tests |
| `UNKNOWN_EXCEPTION` during deploy | Large metadata payload timeout | Use delta deployment; increase `--wait` value |
| `DUPLICATE_VALUE` on deploy | Component already exists with different case | Rename component to avoid case conflicts |
| Experience site not updated | Site not published after deploy | Add `sf community publish` step to pipeline |
| Coverage below threshold | New code without tests | Write tests before merging; enforce in PR checks |
| `FIELD_INTEGRITY_EXCEPTION` | Missing dependency (object, field) | Check deploy order; deploy dependencies first |
