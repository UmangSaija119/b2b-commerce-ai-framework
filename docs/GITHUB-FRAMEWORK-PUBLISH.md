# Publish the pure framework to GitHub

This repo is meant to ship **only the portable template** (Cursor rules/skills, docs, `templates/project`, scripts). Your local **`project/`** folder is **gitignored** so org aliases, client notes, and Salesforce metadata never leave your machine in this remote.

## What gets pushed (included in git)

| Path | Purpose |
|------|---------|
| `.cursor/rules/` | Agent + standards `.mdc` files |
| `.cursor/skills/` | Skill packs |
| `docs/` | Playbooks (`FRAMEWORK-STRUCTURE.md`, `B2B-COMMERCE-GLOBAL-SETUP.md`, this file) |
| `templates/project/` | Skeleton to copy → `./project/` |
| `tools/` | PowerShell helpers (`bootstrap-b2b-org.ps1`, etc.) |
| `config/` | Optional scratch org definition (e.g. `project-scratch-def.json`) |
| `sfdx-project.json` | Default package path `project/force-app` |
| `README.md`, `STORE-SETUP-GUIDE.md`, `.templateignore` | Entry points |

## What never gets pushed (ignored)

- **`project/`** — entire tree (your engagement)
- **`.sf/`**, **`.sfdx/`** — CLI auth metadata
- **`node_modules/`**, logs, `.env*`

Optional client overrides: if you add **`.cursor/rules/project-foo.mdc`** with client-only text, remove or sanitize before pushing, or keep them out of this public repo.

## One-time: create the repo on GitHub

1. GitHub → **New repository** (e.g. `b2b-commerce-ai-framework`).
2. Do **not** add README/license on GitHub if you will push an existing tree (avoids merge noise).
3. Copy the **HTTPS or SSH** remote URL.

## First push from this folder (PowerShell)

```powershell
cd "C:\path\to\B2B AI Automation"

git init
git add -A
git status   # confirm: no project/ paths listed
git commit -m "chore: initial B2B Commerce AI framework template"

git branch -M main
git remote add origin https://github.com/YOUR_USER/YOUR_REPO.git
git push -u origin main
```

Replace the remote URL with yours.

## What recipients do after clone

1. Copy template:  
   `Copy-Item -Recurse templates\project\* project\` (or `cp -R templates/project/* project/`).
2. Copy `templates/project/config/sfdx-build.example.json` → `project/config/sfdx-build.json` and fill in.
3. Open the folder in **Cursor** (rules/skills load from `.cursor/`).
4. Follow **README.md** and **docs/FRAMEWORK-STRUCTURE.md**.

## If you also want a “reference implementation” repo

Use a **separate** repository (or branch) that **does** track `project/force-app/`. This template repo stays AI-only for easy sharing.
