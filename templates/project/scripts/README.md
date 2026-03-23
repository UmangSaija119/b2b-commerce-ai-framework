# Project scripts

Anonymous Apex and small automation snippets for **your** engagement. Tracked copies live here
(`templates/project/scripts/`); after you copy `templates/project` → `project`, run:

```bash
sf apex run --file project/scripts/create-store-complete.apex --target-org YOUR_ALIAS
```

## Conventions

1. Reference org aliases and IDs in **`project/orgs/`** and **`project/config/`** (local), not in committed template prose.
2. Name files by purpose (e.g. `seed-dev.apex`) and note the target org in file comments.
3. Repository root **`scripts/README.md`** only redirects here—do not add new Apex there.
