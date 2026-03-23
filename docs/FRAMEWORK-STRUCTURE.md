# B2B Commerce AI Framework - Structure Guide

This guide defines the framework layout for reuse across projects.

## 1) Cursor layout (no duplicate agent files)

Cursor loads project rules from **`.cursor/rules/`** only. There is **no** separate `.cursor/agents/` folder — that caused duplicate `agent-*.mdc` copies and drift.

```text
.cursor/
|- rules/     # ALL .mdc rule files (see naming below)
`- skills/    # Skill packs (b2b-*/SKILL.md + supporting docs)
```

**Inside `.cursor/rules/`:**

| Pattern | Purpose |
|---------|---------|
| `agent-*.mdc` | Specialist agent roles (orchestrator, cart-checkout, security, …) |
| `*-standards.mdc`, `project-config.mdc`, `b2b-limitations-workarounds.mdc`, … | Cross-cutting standards and policies |

See **`.cursor/rules/README.md`** for the full convention.

## 2) Repository layout

```text
repository-root/
|- .cursor/
|  |- rules/
|  `- skills/
|- docs/
|- templates/project/
|- tools/
|- project/
|  |- force-app/
|  |- config/
|  |- docs/
|  |- scripts/
|  `- orgs/
|- sfdx-project.json
`- README.md
```

## 3) What is shareable vs project-specific

Shareable:

- `.cursor/`
- `docs/`
- `templates/`
- `tools/`
- `sfdx-project.json`

Project-specific:

- `project/config/`
- `project/orgs/`
- project overrides in `.cursor/rules/project-*.mdc`

Optional:

- `project/force-app/` (include only if sharing a reference implementation)

## 4) No hardcoded values

Use `project/config/sfdx-build.json` for automation defaults:

- `targetOrgAlias`
- `store.webStoreName`
- `store.networkName`
- `shippingCartCalculator.*`

Precedence:

1. Script parameters (`-TargetOrg`, `-StoreName`, etc.)
2. `project/config/sfdx-build.json`
3. Environment variable `SF_TARGET_ORG` (for target org only)

## 5) New project checklist

1. Copy `templates/project/` to `project/`.
2. Copy `templates/project/config/sfdx-build.example.json` to `project/config/sfdx-build.json`.
3. Fill `project/config/*.md` and `project/config/sfdx-build.json`.
4. Authenticate org (`sf org login web --alias YOUR_ALIAS`).
5. Deploy from `project/force-app`.
6. Run bootstrap scripts from `tools/`.

## 6) Canonical docs

- Setup, checkout, shipping, smoke flow: `docs/B2B-COMMERCE-GLOBAL-SETUP.md`
- Framework layout and sharing: `docs/FRAMEWORK-STRUCTURE.md`
- Publish to GitHub (pure template, no `project/`): `docs/GITHUB-FRAMEWORK-PUBLISH.md`
- Bookmark in project docs: `project/docs/initial-store-setup.md`
