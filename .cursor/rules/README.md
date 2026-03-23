# `.cursor/rules/` — single home for agents and standards

Cursor reads **`.mdc` rule files from this folder only**. Do **not** maintain a parallel `.cursor/agents/` copy of the same files (that causes drift and confusion).

## Naming convention

| Files | Role |
|-------|------|
| `agent-*.mdc` | Domain specialists and orchestration (e.g. `agent-orchestrator.mdc`, `agent-cart-checkout.mdc`) |
| `*-standards.mdc`, `deployment-standards.mdc`, `testing-standards.mdc` | Engineering standards |
| `project-config.mdc` | Bridge to `project/` (always-apply engagement context) |
| `salesforce-b2b-general.mdc`, `b2b-limitations-workarounds.mdc` | Global B2B Commerce guidance |
| `project-*.mdc` | Optional engagement overrides (gitignore when sharing if client-specific) |

## Skills

Long-form playbooks live in **`.cursor/skills/`** (one folder per skill). Agents reference skills by name in their rule text.

## Adding a new agent

1. Add **one** file: `.cursor/rules/agent-<name>.mdc`
2. Register it in **`agent-orchestrator.mdc`** and **`salesforce-b2b-general.mdc`** if it should appear in the team registry.
3. Optionally add or extend a skill under `.cursor/skills/`.
