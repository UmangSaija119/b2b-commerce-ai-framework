---
name: b2b-storefront-branding
description: Themes, branding, LWR CSS tokens, logos, and Experience Builder visual consistency for Salesforce B2B Commerce storefronts. Use when changing storefront look-and-feel, white-labeling, or design system alignment.
---

# B2B Storefront Branding

## When to use

- Experience Cloud **LWR** site appearance, **Theme**, **Branding**, or **CSS**
- Logos, favicons, header/footer, typography, spacing, color palette
- Accessibility (contrast, focus) on commerce pages

## Principles

1. **Tokens first** — Define CSS custom properties once (e.g. `--lwc-colorBrand`, spacing scale); reference them from LWCs instead of scattering literals.
2. **Config, not template** — Client names, asset API names, and environment-specific URLs belong in `project/config/` or Custom Metadata — not in committed global `.cursor` rules.
3. **Validate commerce pages** — After theme changes, smoke **PLP → PDP → cart → checkout**; LWR may cache styles.

## Agent

Primary rule: **`.cursor/rules/agent-storefront-branding.mdc`**

## References

- Salesforce Help: Experience Builder branding and themes (search for your org’s edition)
- Related skill: `b2b-lwc-development` for component implementation details
- Related skill: `b2b-store-setup` for site and store linkage

## Checklist

- [ ] Brand colors meet contrast for primary CTA text/background
- [ ] Logo/static resource names documented in `project/config/` (no secrets)
- [ ] Mobile breakpoints checked for navigation and checkout
- [ ] Changes deployed to sandbox before production theme swap
