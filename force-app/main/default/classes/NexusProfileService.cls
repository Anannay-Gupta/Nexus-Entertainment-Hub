/** Public selections only. This class never queries personal notes, tags or preferences. */
public with sharing class NexusProfileService {
    public class PublicSelections {
        @AuraEnabled public List<String> genres { get; set; }
        @AuraEnabled public List<String> titles { get; set; }
    }

    @AuraEnabled
    public static void selectGenres(List<Id> genreIds) {
        NexusAccessService.requireMember();
        if (!Nexus_Profile__c.SObjectType.getDescribe().isUpdateable()) {
            throw new NexusAccessService.DeniedException('Profile edit access required.');
        }
        Set<Id> requested = new Set<Id>();
        if (genreIds != null) {
            requested.addAll(genreIds);
        }
        for (Id genreId : requested) {
            if (genreId == null || genreId.getSObjectType() != Entertainment_Genre__c.SObjectType) {
                throw new NexusAccessService.DeniedException('Choose valid catalogue genres.');
            }
        }
        List<String> values = new List<String>();
        for (Entertainment_Genre__c genre : [
            SELECT Id FROM Entertainment_Genre__c WHERE Id IN :requested WITH USER_MODE ORDER BY Id
        ]) {
            values.add(String.valueOf(genre.Id));
        }
        String selection = String.join(values, ',');
        if (values.size() != requested.size() ||
            selection.length() > Nexus_Profile__c.Public_Genres__c.getDescribe().getLength()) {
            throw new NexusAccessService.DeniedException('Check the selected genres and selection size.');
        }
        Id actor = UserInfo.getUserId();
        List<Nexus_Profile__c> profiles = [
            SELECT Id FROM Nexus_Profile__c WHERE OwnerId = :actor AND User__c = :actor FOR UPDATE
        ];
        if (profiles.size() != 1) {
            throw new NexusAccessService.DeniedException('A personal profile is required.');
        }
        Nexus_Profile__c profile = profiles[0];
        profile.Public_Genres__c = selection;
        update profile;
    }

    @AuraEnabled
    public static PublicSelections publicSelections(String username) {
        NexusAccessService.requireMember();
        if (String.isBlank(username) || !Nexus_Profile__c.SObjectType.getDescribe().isAccessible()
            || !User_Library__c.SObjectType.getDescribe().isAccessible()
            || !Nexus_Profile__c.Nexus_Username__c.getDescribe().isAccessible()
            || !Nexus_Profile__c.Is_Profile_Active__c.getDescribe().isAccessible()
            || !User_Library__c.Visibility__c.getDescribe().isAccessible()
            || !User_Library__c.Is_Favourite__c.getDescribe().isAccessible()
            || !User_Library__c.Show_As_Public_Favourite__c.getDescribe().isAccessible()) {
            throw new NexusAccessService.DeniedException('Profile access unavailable.');
        }
        return new Published().project(username);
    }

    // Narrow cross-owner projection. Keep IDs internal and recheck catalogue access in user mode.
    private without sharing class Published {
        public PublicSelections project(String username) {
            PublicSelections dto = new PublicSelections();
            dto.genres = new List<String>();
            dto.titles = new List<String>();
            List<Nexus_Profile__c> profiles = [
                SELECT OwnerId, User__c, Public_Genres__c FROM Nexus_Profile__c
                WHERE Nexus_Username__c = :username AND Is_Profile_Active__c = true LIMIT 1
            ];
            if (profiles.isEmpty() || profiles[0].OwnerId != profiles[0].User__c) {
                return dto;
            }
            Id subject = profiles[0].OwnerId;
            Set<Id> choices = new Set<Id>();
            if (String.isNotBlank(profiles[0].Public_Genres__c)) {
                for (String token : profiles[0].Public_Genres__c.split(',')) {
                    try {
                        Id genreId = (Id)token;
                        if (genreId != null && genreId.getSObjectType() == Entertainment_Genre__c.SObjectType) {
                            choices.add(genreId);
                        }
                    } catch (StringException invalidReference) {
                        // Ignore malformed legacy tokens. Never echo raw selections.
                    }
                }
            }
            for (Entertainment_Genre__c genre : [
                SELECT Name FROM Entertainment_Genre__c WHERE Id IN :choices WITH USER_MODE ORDER BY Name
            ]) {
                dto.genres.add(genre.Name);
            }
            Set<Id> itemIds = new Set<Id>();
            for (User_Library__c favourite : [
                SELECT Entertainment_Item__c FROM User_Library__c
                WHERE OwnerId = :subject AND User__c = :subject AND Visibility__c = 'Public'
                AND Is_Favourite__c = true AND Show_As_Public_Favourite__c = true
            ]) {
                itemIds.add(favourite.Entertainment_Item__c);
            }
            for (Entertainment_Item__c item : [
                SELECT Title__c FROM Entertainment_Item__c WHERE Id IN :itemIds WITH USER_MODE ORDER BY Title__c
            ]) {
                dto.titles.add(item.Title__c);
            }
            return dto;
        }
    }
}
