/** Personal records belong to the authenticated actor, never a caller-selected user. */
public with sharing class NexusOwnershipService {
    public static Boolean applyOwner(SObject row, SObject prior) {
        Id actor = UserInfo.getUserId();
        Id owner = (Id)row.get('OwnerId');
        Id subject = (Id)row.get('User__c');
        if (prior != null && (prior.get('OwnerId') != actor || prior.get('User__c') != actor
            || owner != actor || subject != actor)) {
            row.addError('Only the original owner can edit this record. Transfers are not allowed.');
            return false;
        }
        if ((owner != null && owner != actor) || (subject != null && subject != actor)) {
            row.addError('A personal record must belong to the current Nexus user.');
            return false;
        }
        row.put('OwnerId', actor);
        row.put('User__c', actor);
        return true;
    }
}
