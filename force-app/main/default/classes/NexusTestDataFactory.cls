@IsTest
public class NexusTestDataFactory {
    public static void setupUsers() {
        Profile minimum = [SELECT Id FROM Profile WHERE Name = 'Minimum Access - Salesforce' LIMIT 1];
        List<User> people = new List<User>();
        for (String alias : new List<String>{'nxone','nxtwo','nxcat','nxnone','nxadmin'}) {
            people.add(new User(ProfileId=minimum.Id, LastName='Nexus1F'+alias, Alias=alias,
                Email=alias+'@example.invalid', Username=alias+UserInfo.getOrganizationId()+
                String.valueOf(Crypto.getRandomLong())+'@example.invalid',
                TimeZoneSidKey='Asia/Kolkata', LocaleSidKey='en_US', EmailEncodingKey='UTF-8',
                LanguageLocaleKey='en_US'));
        }
        insert people;
        Map<String,Id> sets = new Map<String,Id>();
        for (PermissionSet ps : [SELECT Id, Name FROM PermissionSet WHERE Name IN ('Nexus_User','Nexus_Admin')]) {
            sets.put(ps.Name, ps.Id);
        }
        List<PermissionSetAssignment> grants = new List<PermissionSetAssignment>();
        for (User person : people) {
            if (person.Alias != 'nxnone' && person.Alias != 'nxadmin') {
                grants.add(new PermissionSetAssignment(AssigneeId=person.Id, PermissionSetId=sets.get('Nexus_User')));
            }
            if (person.Alias == 'nxcat' || person.Alias == 'nxadmin') {
                grants.add(new PermissionSetAssignment(AssigneeId=person.Id, PermissionSetId=sets.get('Nexus_Admin')));
            }
        }
        insert grants;
    }

    public static User actor(String alias) {
        String surname = 'Nexus1F'+alias;
        return [SELECT Id, Profile.PermissionsModifyAllData FROM User
                WHERE LastName = :surname AND Alias = :alias AND Email LIKE '%@example.invalid' LIMIT 1];
    }

    public static Entertainment_Item__c item(String nativeId) {
        return new Entertainment_Item__c(Title__c='Same Title', Category__c='Movie',
            External_Provider__c='TMDB', Resource_Type__c='movie', External_Provider_ID__c=nativeId);
    }

    public static Id seed(String nativeId) {
        Entertainment_Item__c title = item(nativeId);
        System.runAs(actor('nxcat')) {
            insert as user title;
        }
        return title.Id;
    }

    public static void rejected(Database.SaveResult result, String fragment) {
        Assert.isFalse(result.isSuccess(), 'Expected rejection: '+fragment);
        Assert.isTrue(result.getErrors()[0].getMessage().contains(fragment),
            'Unexpected rejection: '+result.getErrors()[0].getMessage());
    }

    public static void duplicate(SObject row) {
        Database.SaveResult result = Database.insert(row, false);
        Assert.isFalse(result.isSuccess(), 'Duplicate accepted');
        Assert.areEqual(StatusCode.DUPLICATE_VALUE, result.getErrors()[0].getStatusCode(), 'Unique database constraint');
    }
}
