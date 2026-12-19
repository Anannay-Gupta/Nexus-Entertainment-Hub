/** Protect shared catalogue changes, including assignment removal. */
public with sharing class NexusCatalogueHandler {
    public static void prepare(List<SObject> rows, Map<Id,SObject> previous, Boolean deleting) {
        Boolean authorized = NexusAccessService.catalogueManager();
        for (SObject row : rows) {
            if (!authorized) {
                row.addError('Nexus catalogue management permission required.');
            } else if (!deleting) {
                SObject prior = previous == null ? null : previous.get(row.Id);
                if (row instanceof Entertainment_Item__c) {
                    NexusKeyService.catalogue((Entertainment_Item__c)row, prior);
                } else if (row instanceof Entertainment_Item_Genre__c) {
                    NexusKeyService.junction((Entertainment_Item_Genre__c)row, prior);
                }
            }
        }
    }
}
