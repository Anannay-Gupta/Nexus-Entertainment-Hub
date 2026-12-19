@IsTest
private class NexusAccessTest {
    @TestSetup static void setup() { NexusTestDataFactory.setupUsers(); }

    @IsTest static void noProfileOrInvalidHandle() {
        System.runAs(NexusTestDataFactory.actor('nxone')) {
            Test.startTest();
            try {
                NexusProfileService.selectGenres(null);
                Assert.fail('Cannot write selections before creating a profile');
            } catch (NexusAccessService.DeniedException error) {
                Assert.isTrue(error.getMessage().contains('profile'), 'Missing profile');
            }
            try {
                NexusProfileService.publicSelections(' ');
                Assert.fail('Blank public handle rejected');
            } catch (NexusAccessService.DeniedException error) {
                Assert.isTrue(error.getMessage().contains('unavailable'), 'No lookup for blank handles');
            }
            Test.stopTest();
        }
    }

    @IsTest static void deletedGenreReferenceIsNotPublished() {
        Entertainment_Genre__c genre = new Entertainment_Genre__c(Name='Removed',Genre_Category__c='Anime');
        System.runAs(NexusTestDataFactory.actor('nxcat')) {
            insert as user genre;
            // A system deletion simulates a stale ID, independent of the catalogue CRUD grants.
            delete genre;
        }
        System.runAs(NexusTestDataFactory.actor('nxone')) {
            insert as user new Nexus_Profile__c(Nexus_Username__c='genres');
            Test.startTest();
            try {
                NexusProfileService.selectGenres(new List<Id>{genre.Id});
                Assert.fail('A deleted genre must be rejected');
            } catch (NexusAccessService.DeniedException error) {
                Assert.isTrue(error.getMessage().contains('selection'), 'Unavailable reference');
            }
            Assert.isTrue(NexusProfileService.publicSelections('genres').genres.isEmpty(), 'No stale public label');
            Test.stopTest();
        }
    }

    @IsTest static void memberCannotManageCatalogue() {
        System.runAs(NexusTestDataFactory.actor('nxone')) {
            Test.startTest();
            Assert.isTrue(NexusAccessService.member(), 'Member permission');
            Assert.isFalse(NexusAccessService.catalogueManager(), 'No catalogue role');
            Assert.isFalse(Entertainment_Item__c.SObjectType.getDescribe().isCreateable(), 'Read only catalogue');
            Assert.isFalse(User_Library__c.Personal_Notes__c.getDescribe().isAccessible(), 'Direct notes blocked');
            Assert.isFalse(User_Library__c.Library_Key__c.getDescribe().isUpdateable(), 'No manual keys');
            NexusTestDataFactory.rejected(Database.insert(NexusTestDataFactory.item('1'),false),'management permission');
            Test.stopTest();
        }
    }

    @IsTest static void adminIsSupplemental() {
        System.runAs(NexusTestDataFactory.actor('nxadmin')) {
            Assert.isFalse(NexusAccessService.member(), 'No membership from admin alone');
            Assert.isFalse(NexusAccessService.catalogueManager(), 'Both roles required');
        }
        System.runAs(NexusTestDataFactory.actor('nxcat')) {
            Assert.isTrue(NexusAccessService.catalogueManager(), 'Member plus catalogue role');
            Assert.isFalse(FeatureManagement.checkPermission('Nexus_Moderate_Content'), 'No implicit moderation');
            Assert.isFalse(User_Library__c.Tags__c.getDescribe().isAccessible(), 'No tag grant');
        }
    }

    @IsTest static void nonMemberDenied() {
        System.runAs(NexusTestDataFactory.actor('nxnone')) {
            Test.startTest();
            NexusTestDataFactory.rejected(Database.insert(new User_Preference__c(),false),'membership');
            try {
                NexusProfileService.publicSelections('anything');
                Assert.fail('Nonmember should be denied');
            } catch (NexusAccessService.DeniedException e) {
                Assert.isTrue(e.getMessage().contains('membership'), 'Membership failure');
            }
            Test.stopTest();
        }
    }

    @IsTest static void ownerOnlyAndExplicitSelections() {
        Id title = NexusTestDataFactory.seed('public');
        Id hidden = NexusTestDataFactory.seed('private');
        Id unselected = NexusTestDataFactory.seed('unselected');
        Entertainment_Genre__c genre = new Entertainment_Genre__c(Name='Drama',Genre_Category__c='Movie');
        System.runAs(NexusTestDataFactory.actor('nxcat')) { insert as user genre; }
        Id entryId;
        Id profileId;
        Test.startTest();
        System.runAs(NexusTestDataFactory.actor('nxone')) {
            Nexus_Profile__c profile = new Nexus_Profile__c(Nexus_Username__c='visible');
            insert as user profile;
            profileId=profile.Id;
            User_Library__c entry = new User_Library__c(Entertainment_Item__c=title,Is_Favourite__c=true,
                Visibility__c='Public', Show_As_Public_Favourite__c=true);
            insert as user entry;
            entryId=entry.Id;
            insert as user new User_Library__c(Entertainment_Item__c=hidden,Is_Favourite__c=true);
            insert as user new User_Library__c(Entertainment_Item__c=unselected,Is_Favourite__c=true,Visibility__c='Public');
            NexusLibraryPrivacyService.saveDetails(entryId,'private note','secret tag');
            NexusLibraryPrivacyService.PrivateDetails details = NexusLibraryPrivacyService.readDetails(entryId);
            Assert.areEqual('private note', details.notes, 'Owner note');
            Assert.areEqual('secret tag', details.tags, 'Owner tags');
            try {
                NexusProfileService.selectGenres(new List<Id>{title});
                Assert.fail('Wrong reference type');
            } catch (NexusAccessService.DeniedException e) {
                Assert.isTrue(e.getMessage().contains('genre'), 'Genre validation');
            }
            NexusProfileService.selectGenres(new List<Id>{genre.Id,genre.Id});
        }
        System.runAs(NexusTestDataFactory.actor('nxtwo')) {
            try {
                NexusLibraryPrivacyService.readDetails(entryId);
                Assert.fail('Another member read the notes');
            } catch (NexusAccessService.DeniedException e) {
                Assert.isTrue(e.getMessage().contains('unavailable'), 'Non-disclosing error');
            }
            try {
                NexusLibraryPrivacyService.saveDetails(entryId,'replacement',null);
                Assert.fail('Another member changed the notes');
            } catch (NexusAccessService.DeniedException e) {
                Assert.isTrue(e.getMessage().contains('unavailable'), 'Foreign write denied');
            }
            NexusProfileService.PublicSelections dto=NexusProfileService.publicSelections('visible');
            Assert.areEqual(new List<String>{'Drama'},dto.genres,'Unique explicit genre');
            Assert.areEqual(new List<String>{'Same Title'},dto.titles,'Only explicit favourite');
            Assert.isFalse(JSON.serialize(dto).contains('secret'), 'No tag leaked');
        }
        System.runAs(NexusTestDataFactory.actor('nxone')) {
            Assert.areEqual('private note',NexusLibraryPrivacyService.readDetails(entryId).notes,'Unchanged after denied write');
            update as user new User_Library__c(Id=entryId,Show_As_Public_Favourite__c=false);
            Assert.isTrue(NexusProfileService.publicSelections('visible').titles.isEmpty(),'Opt-out honored');
            update as user new Nexus_Profile__c(Id=profileId,Is_Profile_Active__c=false);
            Assert.isTrue(NexusProfileService.publicSelections('visible').genres.isEmpty(),'Inactive hidden');
        }
        Test.stopTest();
    }
}
