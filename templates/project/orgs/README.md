# Org runbooks

Add one file per environment (e.g. **`dev-sandbox.md`**, **`production.md`**).

Include:

- Org Id, SFDX alias, login URL (if non-default)
- Commerce `channelId` / workspace links
- Known trial or template quirks
- Commands you actually run (deploy, seed scripts)

Do not commit production secrets; this folder is under **`project/`**, which is gitignored when using the default **`.gitignore`**.
