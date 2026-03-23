Schema.DescribeFieldResult typeField = WebStore.Type.getDescribe();
List<Schema.PicklistEntry> ples = typeField.getPicklistValues();
System.debug('WebStore Type picklist values:');
for (Schema.PicklistEntry ple : ples) {
    System.debug('  Value: ' + ple.getValue() + ' | Label: ' + ple.getLabel() + ' | Active: ' + ple.isActive());
}
