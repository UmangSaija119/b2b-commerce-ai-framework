# Project-Specific Rule Overrides

See the same content in your local **`project/rules/README.md`** after copying **`templates/project`** → **`project`**.

Override files live in **`.cursor/rules/`** as **`project-*.mdc`**, not inside this folder.

```
Global Rules:   .cursor/rules/*.mdc
Project Rule:   .cursor/rules/project-config.mdc   ← reads from project/
Override Rules: .cursor/rules/project-*.mdc
```

Security and CRUD/FLS rules should not be overridden. See global **`security-standards.mdc`**.
