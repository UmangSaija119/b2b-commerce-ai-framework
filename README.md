# Salesforce B2B AI Automation Framework

Cursor framework for Salesforce B2B Commerce (LEX, LWR, CloudCraze, B2B2C).

- Portable template: `.cursor/`, `docs/`, `templates/`, `tools/`
- Engagement implementation: `project/`

Start here:

- Layout and adoption: [`docs/FRAMEWORK-STRUCTURE.md`](docs/FRAMEWORK-STRUCTURE.md)
- Setup and checkout: [`docs/B2B-COMMERCE-GLOBAL-SETUP.md`](docs/B2B-COMMERCE-GLOBAL-SETUP.md)
- Quick setup pointer: [`STORE-SETUP-GUIDE.md`](STORE-SETUP-GUIDE.md)
- **Push this template to GitHub:** [`docs/GITHUB-FRAMEWORK-PUBLISH.md`](docs/GITHUB-FRAMEWORK-PUBLISH.md)

## Quick Start

```powershell
# 1) Create local project workspace from template
Copy-Item -Path templates\project\* -Destination project -Recurse -Force

# 2) Configure defaults (alias, store name, extension names)
Copy-Item templates\project\config\sfdx-build.example.json project\config\sfdx-build.json

# 3) Authorize org
sf org login web --alias YOUR_ALIAS

# 4) Deploy metadata (path from sfdx-project.json)
sf project deploy start --source-dir project/force-app/main/default/classes --target-org YOUR_ALIAS
```

## Cursor structure

Agent roles and standards both live under **one** folder so Cursor loads everything correctly and nothing is duplicated:

```text
.cursor/
|- rules/    # *.mdc — agent-*.mdc = agents; other names = standards / orchestration
`- skills/   # b2b-* skill packs
```

Details: [`.cursor/rules/README.md`](.cursor/rules/README.md)

## Sharing checklist

Include:

- `.cursor/`, `docs/`, `templates/`, `tools/`
- `sfdx-project.json`, `README.md`, `STORE-SETUP-GUIDE.md`, `.templateignore`

Exclude:

- Filled `project/config/`, `project/orgs/`
- `.cursor/rules/project-*.mdc` with client-specific policies
- `.sf/`, `.sfdx/`

Optional:

- `project/force-app/` only when sharing a reference implementation
