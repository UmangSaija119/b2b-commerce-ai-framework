# Project workspace (tracked template)

This folder is the **canonical skeleton** committed with the framework. It contains **no real org IDs or client secrets** — only structure, examples, and shared Anonymous Apex patterns.

## After you clone the repo

Create your **local** workspace:

**Windows (PowerShell)**

```powershell
Copy-Item -Path templates\project\* -Destination project -Recurse -Force
```

**macOS / Linux**

```bash
cp -R templates/project project
```

Then:

1. Fill in `project/config/*.md` from the `*.example.md` files.  
2. Copy **`templates/project/config/sfdx-build.example.json`** → **`project/config/sfdx-build.json`** and set org alias, WebStore name, Experience site name, and shipping extension registration fields (see `docs/FRAMEWORK-STRUCTURE.md`).  
3. Add org runbooks under `project/orgs/`.  
4. Place Salesforce metadata under **`project/force-app/`** (matches root `sfdx-project.json`).

See: root **README.md** and **`docs/FRAMEWORK-STRUCTURE.md`**.

---

## How it fits in the repo

```
.cursor/rules/       ← Global AI rules (shareable)
.cursor/skills/      ← Global skills (shareable)
docs/                ← Playbooks including FRAMEWORK-STRUCTURE.md
templates/project/   ← This folder: safe to publish
tools/               ← PowerShell helpers (read sfdx-build.json)
project/             ← Local engagement copy + metadata (see root .gitignore)
  force-app/         ← Default SFDX package path
```

### Rule overrides (Cursor)

Optional: **`/.cursor/rules/project-*.mdc`**. See **`templates/project/rules/README.md`**.

### Folder structure

`config/` · `orgs/` · `docs/` (bookmark **`initial-store-setup.md`** → **`docs/B2B-COMMERCE-GLOBAL-SETUP.md`**) · `scripts/` · `rules/` · **`force-app/`** (under `project/` in a full workspace).
