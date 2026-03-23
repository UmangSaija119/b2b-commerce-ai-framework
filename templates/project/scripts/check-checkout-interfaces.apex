// Check available sfdc_checkout types
try {
    Type t1 = Type.forName('sfdc_checkout', 'CartShippingCharges');
    System.debug('CartShippingCharges: ' + (t1 != null ? 'EXISTS' : 'NOT FOUND'));
} catch(Exception e) { System.debug('CartShippingCharges: ERROR - ' + e.getMessage()); }

try {
    Type t2 = Type.forName('sfdc_checkout', 'CartTaxCalculations');
    System.debug('CartTaxCalculations: ' + (t2 != null ? 'EXISTS' : 'NOT FOUND'));
} catch(Exception e) { System.debug('CartTaxCalculations: ERROR - ' + e.getMessage()); }

try {
    Type t3 = Type.forName('sfdc_checkout', 'CartInventoryValidation');
    System.debug('CartInventoryValidation: ' + (t3 != null ? 'EXISTS' : 'NOT FOUND'));
} catch(Exception e) { System.debug('CartInventoryValidation: ERROR - ' + e.getMessage()); }

try {
    Type t4 = Type.forName('sfdc_checkout', 'CartValidationOutputHandler');
    System.debug('CartValidationOutputHandler: ' + (t4 != null ? 'EXISTS' : 'NOT FOUND'));
} catch(Exception e) { System.debug('CartValidationOutputHandler: ERROR - ' + e.getMessage()); }

try {
    Type t5 = Type.forName('sfdc_checkout', 'CartValidation');
    System.debug('CartValidation: ' + (t5 != null ? 'EXISTS' : 'NOT FOUND'));
} catch(Exception e) { System.debug('CartValidation: ERROR - ' + e.getMessage()); }

try {
    Type t6 = Type.forName('sfdc_checkout', 'CartValidateInventory');
    System.debug('CartValidateInventory: ' + (t6 != null ? 'EXISTS' : 'NOT FOUND'));
} catch(Exception e) { System.debug('CartValidateInventory: ERROR - ' + e.getMessage()); }

try {
    Type t7 = Type.forName('sfdc_checkout', 'CartPriceCalculations');
    System.debug('CartPriceCalculations: ' + (t7 != null ? 'EXISTS' : 'NOT FOUND'));
} catch(Exception e) { System.debug('CartPriceCalculations: ERROR - ' + e.getMessage()); }

try {
    Type t8 = Type.forName('sfdc_checkout', 'IntegrationStatus');
    System.debug('IntegrationStatus: ' + (t8 != null ? 'EXISTS' : 'NOT FOUND'));
} catch(Exception e) { System.debug('IntegrationStatus: ERROR - ' + e.getMessage()); }

try {
    Type t9 = Type.forName('sfdc_checkout', 'IntegrationInfo');
    System.debug('IntegrationInfo: ' + (t9 != null ? 'EXISTS' : 'NOT FOUND'));
} catch(Exception e) { System.debug('IntegrationInfo: ERROR - ' + e.getMessage()); }
