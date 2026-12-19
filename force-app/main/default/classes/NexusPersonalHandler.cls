/** One pass over each before-insert or before-update batch. */
public with sharing class NexusPersonalHandler {
    public static void prepare(List<SObject> rows, Map<Id,SObject> previous) {
        Boolean authorized = NexusAccessService.member();
        for (SObject row : rows) {
            SObject prior = previous == null ? null : previous.get(row.Id);
            if (!authorized) {
                row.addError('Nexus membership required.');
            } else if (NexusOwnershipService.applyOwner(row, prior)) {
                NexusKeyService.personal(row, prior);
            }
        }
    }
}
