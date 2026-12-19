@IsTest
private class NexusBulkTest {
    @TestSetup static void setup() { NexusTestDataFactory.setupUsers(); }

    @IsTest static void multipleBatches() {
        System.runAs(NexusTestDataFactory.actor('nxcat')) {
            List<Entertainment_Item__c> titles = new List<Entertainment_Item__c>();
            List<User_Library__c> entries = new List<User_Library__c>();
            List<User_Rating__c> ratings = new List<User_Rating__c>();
            List<Entertainment_Item_Genre__c> links = new List<Entertainment_Item_Genre__c>();
            for (Integer i=0; i<251; i++) {
                titles.add(NexusTestDataFactory.item('bulk'+i));
            }
            Entertainment_Genre__c genre = new Entertainment_Genre__c(Name='Bulk', Genre_Category__c='Movie');
            Test.startTest();
            insert as user genre;
            insert as user titles;
            for (Entertainment_Item__c title : titles) {
                entries.add(new User_Library__c(Entertainment_Item__c=title.Id,Status__c='Watchlist'));
                ratings.add(new User_Rating__c(Entertainment_Item__c=title.Id,Rating__c=6));
                links.add(new Entertainment_Item_Genre__c(Entertainment_Item__c=title.Id,Entertainment_Genre__c=genre.Id));
                title.Title__c='Edited';
            }
            insert as user entries;
            insert as user ratings;
            insert as user links;
            for (User_Library__c entry : entries) { entry.Status__c='Watched'; }
            for (User_Rating__c rating : ratings) { rating.Rating__c=9; }
            update as user titles;
            update as user entries;
            update as user ratings;
            Test.stopTest();
            Assert.areEqual(251,[SELECT COUNT() FROM Entertainment_Item__c WHERE Title__c='Edited'],'Catalogue batch');
            Assert.areEqual(251,[SELECT COUNT() FROM Entertainment_Item_Genre__c],'Junction batch');
            Assert.areEqual(251,[SELECT COUNT() FROM User_Rating__c WHERE Rating__c=9],'Rating batch');
            List<User_Library__c> saved=[SELECT Library_Key__c, Entertainment_Item__c FROM User_Library__c WHERE Status__c='Watched'];
            Assert.areEqual(251,saved.size(),'Library batch');
            for (User_Library__c row : saved) {
                Assert.areEqual(String.valueOf(UserInfo.getUserId())+':'+row.Entertainment_Item__c,row.Library_Key__c,'Stable pair');
            }
        }
    }
}
