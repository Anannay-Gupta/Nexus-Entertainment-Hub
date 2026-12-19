/** Owner-only exception to field access for notes and tags. Never accept an owner argument. */
public with sharing class NexusLibraryPrivacyService {
    public class PrivateDetails {
        @AuraEnabled public String notes { get; set; }
        @AuraEnabled public String tags { get; set; }
    }

    private static User_Library__c owned(Id entryId, Boolean writing) {
        NexusAccessService.requireMember();
        if (!User_Library__c.SObjectType.getDescribe().isAccessible()
            || (writing && !User_Library__c.SObjectType.getDescribe().isUpdateable())) {
            throw new NexusAccessService.DeniedException('Library access unavailable.');
        }
        Id actor = UserInfo.getUserId();
        // Lock before the protected write. No private value is selected on this path.
        List<User_Library__c> rows = [
            SELECT Id FROM User_Library__c
            WHERE Id = :entryId AND OwnerId = :actor AND User__c = :actor FOR UPDATE
        ];
        if (rows.isEmpty()) {
            throw new NexusAccessService.DeniedException('Library access unavailable.');
        }
        return rows[0];
    }

    @AuraEnabled
    public static PrivateDetails readDetails(Id entryId) {
        Id checkedId = owned(entryId, false).Id;
        Id actor = UserInfo.getUserId();
        User_Library__c row = [
            SELECT Personal_Notes__c, Tags__c FROM User_Library__c
            WHERE Id = :checkedId AND OwnerId = :actor AND User__c = :actor
        ];
        PrivateDetails dto = new PrivateDetails();
        dto.notes = row.Personal_Notes__c;
        dto.tags = row.Tags__c;
        return dto;
    }

    @AuraEnabled
    public static void saveDetails(Id entryId, String notes, String tags) {
        User_Library__c row = owned(entryId, true);
        row.Personal_Notes__c = notes;
        row.Tags__c = tags;
        update row;
    }
}
