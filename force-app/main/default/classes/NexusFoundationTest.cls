@IsTest
private class NexusFoundationTest {
    @TestSetup static void setup() { NexusTestDataFactory.setupUsers(); }

    private class PreferenceJob implements Queueable {
        public void execute(QueueableContext context) {
            insert new User_Preference__c(Recommendation_Enabled__c=false);
        }
    }

    @IsTest static void asyncCreationUsesSubmittingMember() {
        User member = NexusTestDataFactory.actor('nxone');
        System.runAs(member) {
            Test.startTest();
            System.enqueueJob(new PreferenceJob());
            Test.stopTest();
            User_Preference__c saved = [SELECT OwnerId, User__c, User_Key__c FROM User_Preference__c LIMIT 1];
            Assert.areEqual(member.Id, saved.OwnerId, 'Async owner');
            Assert.areEqual(member.Id, saved.User__c, 'Async subject');
            Assert.areEqual(String.valueOf(member.Id), saved.User_Key__c, 'Async key');
        }
    }

    @IsTest static void protectCaseSensitiveKeyDuringMixedBatch() {
        System.runAs(NexusTestDataFactory.actor('nxcat')) {
            Entertainment_Item__c first = NexusTestDataFactory.item('CaseA');
            Entertainment_Item__c second = NexusTestDataFactory.item('CaseB');
            insert new List<Entertainment_Item__c>{first, second};
            Test.startTest();
            Database.SaveResult[] results = Database.update(new List<Entertainment_Item__c>{
                new Entertainment_Item__c(Id=first.Id, Provider_Record_Key__c='TMDB:MOVIE:casea'),
                new Entertainment_Item__c(Id=second.Id, External_Provider_ID__c='CaseC')
            }, false);
            Test.stopTest();
            NexusTestDataFactory.rejected(results[0], 'generated');
            Assert.isTrue(results[1].isSuccess(), 'Independent valid change must succeed');
            Assert.areEqual('TMDB:MOVIE:CaseA', [SELECT Provider_Record_Key__c FROM Entertainment_Item__c WHERE Id=:first.Id].Provider_Record_Key__c, 'Original identity retained');
            Assert.areEqual('TMDB:MOVIE:CaseC', [SELECT Provider_Record_Key__c FROM Entertainment_Item__c WHERE Id=:second.Id].Provider_Record_Key__c, 'Valid row rekeyed');
        }
    }

    @IsTest static void rejectMemberEditingAnotherUsersRecordEvenInSystemMode() {
        User_Preference__c pref = new User_Preference__c();
        System.runAs(NexusTestDataFactory.actor('nxone')) { insert as user pref; }
        System.runAs(NexusTestDataFactory.actor('nxtwo')) {
            Test.startTest();
            Database.SaveResult outcome = Database.update(
                new User_Preference__c(Id=pref.Id, Recommendation_Enabled__c=false), false);
            Test.stopTest();
            Assert.isFalse(outcome.isSuccess(), 'Another member must not modify preferences');
        }
    }

    @IsTest static void memberCreatesPersonalRecords() {
        Id first = NexusTestDataFactory.seed('item1');
        Id second = NexusTestDataFactory.seed('item2');
        User member = NexusTestDataFactory.actor('nxone');
        System.runAs(member) {
            Assert.isFalse(member.Profile.PermissionsModifyAllData, 'Non-admin test subject');
            Nexus_Profile__c profile = new Nexus_Profile__c(Nexus_Username__c='member1');
            User_Preference__c pref = new User_Preference__c(Preferred_Category__c='Anime;Manga');
            User_Library__c entry = new User_Library__c(Entertainment_Item__c=first, Status__c='Watchlist');
            User_Rating__c rating = new User_Rating__c(Entertainment_Item__c=first, Rating__c=8);
            Test.startTest();
            insert as user profile;
            insert as user pref;
            insert as user entry;
            insert as user rating;
            Test.stopTest();
            String canonical = String.valueOf(member.Id);
            for (SObject row : new List<SObject>{
                [SELECT User__c, OwnerId, User_Key__c FROM Nexus_Profile__c WHERE Id=:profile.Id],
                [SELECT User__c, OwnerId, User_Key__c FROM User_Preference__c WHERE Id=:pref.Id],
                [SELECT User__c, OwnerId, Library_Key__c FROM User_Library__c WHERE Id=:entry.Id],
                [SELECT User__c, OwnerId, Rating_Key__c FROM User_Rating__c WHERE Id=:rating.Id]
            }) {
                Assert.areEqual(member.Id, row.get('OwnerId'), 'Owner must be actor');
                Assert.areEqual(member.Id, row.get('User__c'), 'User lookup must match owner');
                if (row instanceof User_Library__c) {
                    Assert.areEqual(canonical+':'+first, row.get('Library_Key__c'), 'Library pair');
                } else if (row instanceof User_Rating__c) {
                    Assert.areEqual(canonical+':'+first, row.get('Rating_Key__c'), 'Rating pair');
                } else {
                    Assert.areEqual(canonical, row.get('User_Key__c'), 'Canonical user key');
                }
            }
            update as user new User_Library__c(Id=entry.Id,Entertainment_Item__c=second);
            update as user new User_Rating__c(Id=rating.Id,Entertainment_Item__c=second);
            Assert.areEqual(canonical+':'+second,[SELECT Library_Key__c FROM User_Library__c WHERE Id=:entry.Id].Library_Key__c,'Library rekey');
            Assert.areEqual(canonical+':'+second,[SELECT Rating_Key__c FROM User_Rating__c WHERE Id=:rating.Id].Rating_Key__c,'Rating rekey');
            NexusTestDataFactory.duplicate(new User_Library__c(Entertainment_Item__c=second));
            NexusTestDataFactory.duplicate(new User_Rating__c(Entertainment_Item__c=second,Rating__c=9));
            NexusTestDataFactory.duplicate(new Nexus_Profile__c(Nexus_Username__c='different'));
            NexusTestDataFactory.duplicate(new User_Preference__c());
        }
    }

    @IsTest static void denySpoofAndTransfer() {
        User other = NexusTestDataFactory.actor('nxtwo');
        System.runAs(NexusTestDataFactory.actor('nxone')) {
            Test.startTest();
            NexusTestDataFactory.rejected(Database.insert(new User_Preference__c(User__c=other.Id),false),'current Nexus user');
            NexusTestDataFactory.rejected(Database.insert(new Nexus_Profile__c(OwnerId=other.Id,Nexus_Username__c='fake'),false),'current Nexus user');
            User_Preference__c pref = new User_Preference__c();
            insert pref;
            NexusTestDataFactory.rejected(Database.update(new User_Preference__c(Id=pref.Id,OwnerId=other.Id,User__c=other.Id),false),'Transfers');
            NexusTestDataFactory.rejected(Database.update(new User_Preference__c(Id=pref.Id,User__c=null),false),'Transfers');
            NexusTestDataFactory.rejected(Database.update(new User_Preference__c(Id=pref.Id,User_Key__c='changed'),false),'generated');
            Test.stopTest();
            Assert.areEqual(UserInfo.getUserId(), [SELECT OwnerId FROM User_Preference__c WHERE Id=:pref.Id].OwnerId,'Transfer rolled back');
        }
    }

    @IsTest static void rejectMissingAndSpoofedKeys() {
        System.runAs(NexusTestDataFactory.actor('nxcat')) {
            Test.startTest();
            NexusTestDataFactory.rejected(Database.insert(NexusTestDataFactory.item(null),false),'native ID');
            NexusTestDataFactory.rejected(Database.insert(NexusTestDataFactory.item('bad:id'),false),'native ID');
            Entertainment_Item__c title = NexusTestDataFactory.item('123');
            title.Provider_Record_Key__c='spoof';
            NexusTestDataFactory.rejected(Database.insert(title,false),'generated');
            NexusTestDataFactory.rejected(Database.insert(new User_Library__c(),false),'linked records');
            Test.stopTest();
        }
    }

    @IsTest static void catalogueIdentityAndGenre() {
        System.runAs(NexusTestDataFactory.actor('nxcat')) {
            Entertainment_Item__c title = NexusTestDataFactory.item('AbC');
            Entertainment_Item__c series = NexusTestDataFactory.item('AbC');
            series.Resource_Type__c='tv';
            Entertainment_Genre__c genre = new Entertainment_Genre__c(Name='Adventure', Genre_Category__c='Movie');
            Test.startTest();
            insert as user title;
            insert as user series;
            insert as user genre;
            Entertainment_Item_Genre__c link = new Entertainment_Item_Genre__c(Entertainment_Item__c=title.Id,Entertainment_Genre__c=genre.Id);
            insert as user link;
            Assert.areEqual(String.valueOf(title.Id)+':'+genre.Id,[SELECT Item_Genre_Key__c FROM Entertainment_Item_Genre__c WHERE Id=:link.Id].Item_Genre_Key__c,'Junction key');
            NexusTestDataFactory.duplicate(new Entertainment_Item_Genre__c(Entertainment_Item__c=title.Id,Entertainment_Genre__c=genre.Id));
            NexusTestDataFactory.duplicate(NexusTestDataFactory.item('AbC'));
            update as user new Entertainment_Item__c(Id=title.Id, Title__c='Changed');
            Assert.areEqual('TMDB:MOVIE:AbC',[SELECT Provider_Record_Key__c FROM Entertainment_Item__c WHERE Id=:title.Id].Provider_Record_Key__c,'Title does not change key');
            update as user new Entertainment_Item__c(Id=title.Id,External_Provider_ID__c='abc');
            Assert.areEqual('TMDB:MOVIE:abc',[SELECT Provider_Record_Key__c FROM Entertainment_Item__c WHERE Id=:title.Id].Provider_Record_Key__c,'Native case matters');
            update as user new Entertainment_Item__c(Id=series.Id,External_Provider__c='Other',Resource_Type__c='show');
            Assert.areEqual('OTHER:SHOW:AbC',[SELECT Provider_Record_Key__c FROM Entertainment_Item__c WHERE Id=:series.Id].Provider_Record_Key__c,'Source changes');
            delete as user link;
            Test.stopTest();
        }
    }
}
