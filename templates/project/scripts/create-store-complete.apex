// ═══════════════════════════════════════════════════════════════════
// COMPLETE STORE CREATION — Single script to set up everything
// ═══════════════════════════════════════════════════════════════════
//
// This script creates a fully-configured B2B Commerce store:
//   - WebStore + Experience Site (via Connect API or DML fallback)
//   - Product Catalog linked to the store
//   - 20 products across 4 categories (Hardware, Software, Cloud, Services)
//   - Standard + Premium Price Books with entries
//   - Price Books linked to store (WebStorePricebook)
//   - Buyer Account, Buyer Group, and entitlements
//
// Prerequisites:
//   1. Deploy Apex classes first:
//      sf project deploy start --source-dir project/force-app/main/default/classes --target-org YOUR_ALIAS
//   2. B2B Commerce permission set license assigned to your user
//      (run project/scripts/assign-b2b-psl.apex if not assigned)
//
// Usage:
//   Run this in Developer Console → Execute Anonymous
//   OR via CLI: sf apex run --file project/scripts/create-store-complete.apex --target-org astound-dev
// ═══════════════════════════════════════════════════════════════════

// ── Configuration ────────────────────────────────────────────────
// Change this name to match your project's store name
String storeName = 'B2B Demo Store';

// ── Execute ──────────────────────────────────────────────────────
System.debug('Starting full store setup for: ' + storeName);
Id storeId = AstoundB2BStoreCreator.executeFullSetup(storeName);
System.debug('');
System.debug('Store ID: ' + storeId);
System.debug('');
System.debug('Run diagnostics to verify:');
System.debug('  AstoundB2BStoreCreator.diagnose();');
