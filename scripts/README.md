# Scripts (deprecated location)

Anonymous Apex and org automation live under **`project/scripts/`** after you copy the framework skeleton (see repository root **README.md**).

The **tracked** copies for GitHub are in **`templates/project/scripts/`**.

```bash
# After: cp -r templates/project project   (macOS/Linux)
# Or:     xcopy /E /I templates\project project   (Windows CMD)

sf apex run --file project/scripts/create-store-complete.apex --target-org YOUR_ALIAS
```

This folder is kept empty (or with this README) so old paths fail loudly and docs point to the new location.
