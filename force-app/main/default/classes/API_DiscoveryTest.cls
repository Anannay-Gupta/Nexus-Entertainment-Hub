/** Isolated projection fixtures. No provider access or permission changes outside test context. */
@IsTest
private with sharing class API_DiscoveryTest {
    @TestSetup static void setup() {
        NexusTestDataFactory.setupUsers();
    }
    private static String token() {
        return EncodingUtil.convertToHex(Crypto.generateAesKey(256));
    }
    private static Map<String,String> search() {
        return new Map<String,String>{'mode'=>'Search','title'=>'  Café   Noir  ',
            'category'=>'Movie','submissionKey'=>token()};
    }
    private static void allowFixture() {
        API_CacheService.testOwner = UserInfo.getUserId();
        API_CacheService.configs = new Map<String,API_Provider_Config__mdt>{
            'TMDB'=>new API_Provider_Config__mdt(Enabled__c=true, Allow_Search__c=true,
            Allow_Cache__c=true, Allow_Details__c=true, Search_TTL_Seconds__c=900,
            Detail_TTL_Seconds__c=86400, Attribution__c='Fixture', Provider__c='TMDB', Policy_Version__c='fixture')};
        API_CacheService.reviewed.put('Movie/Search','fixture');
        API_CacheService.reviewed.put('Movie/Details','fixture');
    }
    private static String digest(Map<String,String> input) {
        API_CacheService service = new API_CacheService();
        service.criteria = API_ManagementService.parse('discover',input);
        service.steward = API_CacheService.testOwner;
        return service.route('Movie').digest;
    }
    private static API_Cache__c fixture(Map<String,String> input) {
        API_ManagementService.Item item = new API_ManagementService.Item();
        item.category = 'Movie';
        item.title = 'Café Noir';
        API_CacheService.Projection p = new API_CacheService.Projection();
        p.observed = System.now().addSeconds(-30);
        p.more = true;
        p.items.add(item);
        p.nativeIds.add('12345');
        return new API_Cache__c(Cache_Key__c=digest(input), Provider__c='TMDB', Request_Type__c='Search',
            Expires_At__c=System.now().addMinutes(5), Response_Data__c=API_CacheService.stamped(digest(input),p));
    }

    @IsTest static void denyBeforeReadingPrivateCache() {
        System.runAs(NexusTestDataFactory.actor('nxnone')) {
            Test.startTest();
            Assert.areEqual('ACCESS_DENIED',API_ManagementService.discover(search()).errorCode, 'Deny search without a direct grant');
            Assert.areEqual('ACCESS_DENIED',API_ManagementService.poll(token(),false).errorCode, 'Deny polling before checking handle validity');
            Assert.areEqual('ACCESS_DENIED',API_ManagementService.details(token(),token()).errorCode, 'Deny details before checking handle validity');
            Assert.areEqual(0,Limits.getDmlStatements(), 'Denial must have no writes');
            Test.stopTest();
        }
    }

    @IsTest static void validateInputsAndDisabledGroups() {
        System.runAs(NexusTestDataFactory.actor('nxone')) {
            Map<String,String> input = search();
            Test.startTest();
            Assert.areEqual('Café Noir',API_ManagementService.parse('discover',input).title, 'Normalize whitespace without losing accents');
            input.put('category','All');
            API_ManagementService.Response response = API_ManagementService.discover(input);
            Assert.areEqual(5,response.groups.size(), 'All returns five groups');
            Assert.areEqual('ROUTE_DISABLED',response.groups[0].errorCode, 'No production search route is approved');
            for (String key : new List<String>{'provider','ownerId','url','offset','year','minimumScore'}) {
                input.put(key,'10000');
                Assert.areEqual('INVALID_INPUT',API_ManagementService.discover(input).errorCode,key);
                input.remove(key);
            }
            input.put('title','a');
            Assert.areEqual('INVALID_INPUT',API_ManagementService.discover(input).errorCode, 'Reject a one-character title');
            input.put('title','a\nb');
            Assert.areEqual('INVALID_INPUT',API_ManagementService.discover(input).errorCode, 'Reject embedded controls');
            input.put('mode','Popular');
            Assert.areEqual('INVALID_INPUT',API_ManagementService.discover(input).errorCode, 'Browse must reject search text');
            Assert.areEqual(0,Limits.getDmlStatements(), 'Disabled groups cannot create mappings');
            Test.stopTest();
        }
    }

    @IsTest static void hitsAreFreeAndHandlesArePrivate() {
        allowFixture();
        Map<String,String> input = search();
        API_Cache__c row = fixture(input);
        insert row;
        String handle;
        String cursor;
        Test.startTest();
        System.runAs(NexusTestDataFactory.actor('nxone')) {
            API_ManagementService.GroupResult g = API_ManagementService.discover(input).groups[0];
            Assert.areEqual('READY',g.state, 'Serve fresh shared results');
            Assert.isNull(g.items[0].externalScore, 'Missing score stays null');
            Assert.isFalse(JSON.serialize(g).contains('nativeIds'), 'Hide provider identifiers');
            handle = g.items[0].itemRef;
            cursor = g.nextCursor;
            Assert.isNotNull(cursor, 'Continuation needs an opaque cursor');
            input.put('title','Café Noir');
            Assert.areEqual('READY',API_ManagementService.discover(input).state, 'Canonical replay remains ready');
            input.put('title','Changed');
            Assert.areEqual('IDEMPOTENCY_CONFLICT',API_ManagementService.discover(input).errorCode, 'Block submission key reuse with changed input');
            input.put('cursor',cursor);
            Assert.areEqual('INVALID_REFERENCE',API_ManagementService.discover(input).errorCode, 'Reject changed cursor filters');
            Assert.areEqual('TEMPORARY_FAILURE',API_ManagementService.details(handle,token()).groups[0].errorCode, 'A valid item can miss its detail cache');
        }
        System.runAs(NexusTestDataFactory.actor('nxtwo')) {
            Assert.areEqual('INVALID_REFERENCE',API_ManagementService.details(handle,token()).errorCode, 'Foreign item is opaque');
            Assert.areEqual('INVALID_REFERENCE',API_ManagementService.discover(input).errorCode, 'Foreign cursor is opaque');
            API_ManagementService.GroupResult other = API_ManagementService.discover(search()).groups[0];
            Assert.areNotEqual(handle,other.items[0].itemRef, 'Mint fresh references per member');
        }
        Test.stopTest();
        Assert.areEqual(0,[SELECT count() FROM API_Usage__c], 'A hit is free');
        Assert.areEqual(0,[SELECT count() FROM API_Request_Log__c], 'A hit never starts work');
    }

    @IsTest static void neverServeExpiredMalformedOrForbiddenStorage() {
        allowFixture();
        Map<String,String> input = search();
        API_Cache__c row = fixture(input);
        insert row;
        User member = NexusTestDataFactory.actor('nxone');
        Test.startTest();
        System.runAs(member) {
            Assert.areEqual('READY',API_ManagementService.discover(input).state, 'Read the initial projection');
        }
        row.Expires_At__c = System.now().addSeconds(-1);
        update row;
        System.runAs(member) {
            Assert.areEqual('RESULT_EXPIRED',API_ManagementService.discover(input).groups[0].errorCode, 'Do not redispatch expired replays');
            Assert.areEqual('TEMPORARY_FAILURE',API_ManagementService.discover(search()).groups[0].errorCode, 'An expired row is a miss');
        }
        row.Response_Data__c = '{"privateNotes":"hidden"}';
        row.Expires_At__c = System.now().addMinutes(1);
        update row;
        System.runAs(member) {
            Assert.areEqual('UNAVAILABLE',API_ManagementService.discover(search()).state, 'Malformed data stays private');
            API_CacheService.configs.get('TMDB').Allow_Cache__c = false;
            Integer before = Limits.getDmlStatements();
            Assert.areEqual('ROUTE_DISABLED',API_ManagementService.discover(search()).groups[0].errorCode, 'Revocation prevents replay');
            Assert.areEqual(before,Limits.getDmlStatements(), 'Forbidden storage prevents new bindings');
        }
        Test.stopTest();
    }

    @IsTest static void pendingJoinRenewAndForeignPoll() {
        allowFixture();
        Map<String,String> input = search();
        String logical = token();
        API_Request_Log__c root = new API_Request_Log__c(Logical_Request_Key__c=logical,
            Attempt_Key__c=logical+'-1-1', Attempt_Number__c=1, Requested_At__c=System.now(),
            Work_Expires_At__c=System.now().addMinutes(5), In_Flight_Key__c=digest(input),
            Provider__c='TMDB', Request_Type__c='Search', State__c='Waiting', Outcome__c='Pending');
        insert root;
        String receipt;
        Test.startTest();
        System.runAs(NexusTestDataFactory.actor('nxone')) {
            receipt = API_ManagementService.discover(input).groups[0].receipt;
            Assert.isNotNull(receipt, 'Join existing work');
            Integer before = Limits.getDmlStatements();
            Assert.areEqual('PENDING',API_ManagementService.poll(receipt,false).state, 'Pending poll returns current status');
            Assert.areEqual(before,Limits.getDmlStatements(), 'Ordinary polling cannot extend expiry');
            Assert.areEqual('PENDING',API_ManagementService.poll(receipt,true).state, 'Allow explicit renewal');
            Assert.areEqual(before+1,Limits.getDmlStatements(), 'Renew both mappings together');
        }
        System.runAs(NexusTestDataFactory.actor('nxtwo')) {
            Assert.areEqual('INVALID_REFERENCE',API_ManagementService.poll(receipt,true).errorCode, 'Foreign renewal is denied');
            String other = API_ManagementService.discover(input).groups[0].receipt;
            Assert.isNotNull(other, 'Second member can join');
            Assert.areNotEqual(receipt,other, 'Receipts are caller specific');
        }
        List<API_Cache__c> receipts = [SELECT Id FROM API_Cache__c WHERE Cache_Key__c LIKE 'receipt:%'];
        Assert.areEqual(2,receipts.size(), 'Two private receipt rows');
        for (API_Cache__c entry : receipts) {
            entry.Expires_At__c = System.now().addMinutes(-1);
        }
        update receipts;
        System.runAs(NexusTestDataFactory.actor('nxone')) {
            Assert.areEqual('INVALID_REFERENCE',API_ManagementService.poll(receipt,true).errorCode, 'Expired receipts cannot renew');
        }
        Test.stopTest();
        Assert.areEqual(1,[SELECT count() FROM API_Request_Log__c], 'Join and polling cannot duplicate a root');
        Assert.areEqual(0,[SELECT count() FROM API_Usage__c], 'Joining cannot consume quota');
    }

    @IsTest static void rejectOversizeStaleAndUnapprovedProjections() {
        allowFixture();
        Map<String,String> input = search();
        API_CacheService service = new API_CacheService();
        service.criteria = API_ManagementService.parse('discover',input);
        service.steward = API_CacheService.testOwner;
        API_CacheService.Route r = service.route('Movie');
        API_Cache__c row = fixture(input);
        Test.startTest();
        System.runAs(NexusTestDataFactory.actor('nxone')) {
            Assert.isNotNull(service.decode(row,r), 'Accept valid projection before mutation');
        }
        API_CacheService.Projection p = (API_CacheService.Projection)JSON.deserializeStrict(
            row.Response_Data__c,API_CacheService.Projection.class);
        p.items[0].itemRef = token();
        row.Response_Data__c = API_CacheService.stamped(row.Cache_Key__c,p);
        Assert.isNull(service.decode(row,r),'Never accept a shared caller handle');
        p.items[0].itemRef = null;
        p.observed = System.now().addMinutes(-16);
        row.Response_Data__c = API_CacheService.stamped(row.Cache_Key__c,p);
        Assert.isNull(service.decode(row,r),'Policy TTL caps row expiry');
        p.observed = System.now().addSeconds(-1);
        p.items[0].synopsis = 'x'.repeat(32768);
        row.Response_Data__c = API_CacheService.stamped(row.Cache_Key__c,p);
        Assert.isNull(service.decode(row,r),'Oversized valid JSON must be rejected');
        Test.stopTest();
    }

    @IsTest static void separateFiltersAndPartialCoverage() {
        allowFixture();
        Map<String,String> input = search();
        String plain = digest(input);
        API_Cache__c row = fixture(input);
        insert row;
        System.runAs(NexusTestDataFactory.actor('nxone')) {
            Test.startTest();
            input.put('year','2020');
            Assert.areEqual('UNSUPPORTED_FILTER',API_ManagementService.discover(input).groups[0].errorCode, 'Reject unreviewed filters');
            API_CacheService.filters.add('Movie/Search/year');
            Assert.areNotEqual(plain,digest(input), 'Year must partition the cache');
            input.remove('year');
            input.put('category','All');
            API_ManagementService.Response result = API_ManagementService.discover(input);
            Assert.areEqual('PARTIAL',result.state, 'Report mixed coverage');
            Assert.areEqual(5,result.groups.size(), 'Preserve every requested group');
            Assert.areEqual('READY',result.groups[0].state, 'Return available movie results');
            Assert.areEqual('ROUTE_DISABLED',result.groups[1].errorCode, 'Do not substitute a TV provider');
            Test.stopTest();
        }
    }

    // Test-only state fixtures. No usage rows, real jobs, dispatch or quota service.
    private static API_Request_Log__c waiting(String digestKey) {
        String logical = token();
        API_Request_Log__c row = new API_Request_Log__c(Logical_Request_Key__c=logical,
            Attempt_Key__c=logical+'-1-1', Attempt_Number__c=1, Requested_At__c=System.now(),
            Work_Expires_At__c=System.now().addMinutes(5), In_Flight_Key__c=digestKey,
            Provider__c='TMDB', Request_Type__c='Search', State__c='Waiting', Outcome__c='Pending');
        insert row;
        return row;
    }

    private static void readyFixture(API_Request_Log__c row, API_Cache__c page) {
        row.State__c = 'Reserved';
        row.Reserved_At__c = System.now();
        row.Lease_Until__c = System.now().addMinutes(3);
        row.Provider_Month_Key__c = 'fixture';
        update row;
        row.State__c = 'Dispatching';
        row.Job_Key__c = '707' + token().substring(0,15);
        update row;
        row.State__c = 'Settled';
        row.Outcome__c = 'Ready';
        row.Sent_At__c = System.now();
        row.Settled_At__c = System.now();
        row.In_Flight_Key__c = null;
        row.Result_Key__c = API_CacheService.resultKey(page.Cache_Key__c,row.Logical_Request_Key__c,page.Response_Data__c);
        update row;
    }

    private static void expired(String receipt) {
        API_ManagementService.GroupResult g = API_ManagementService.poll(receipt,false).groups[0];
        Assert.areEqual('RESULT_EXPIRED',g.errorCode,'Receipt must match the exact original result');
        Assert.isTrue(g.items.isEmpty(),'No substituted items');
    }

    @IsTest static void receiptPinsFirstDeliveryAndRejectsReplacement() {
        allowFixture();
        User member = NexusTestDataFactory.actor('nxone');
        Map<String,String> input = search();
        API_Cache__c page = fixture(input);
        API_Request_Log__c root = waiting(page.Cache_Key__c);
        String receipt;
        Test.startTest();
        System.runAs(member) {
            receipt = API_ManagementService.discover(input).groups[0].receipt;
            Assert.isNotNull(receipt,'Join before publication');
        }
        readyFixture(root,page);
        insert page;
        System.runAs(member) {
            Assert.areEqual('READY',API_ManagementService.poll(receipt,false).state,'First delivery');
            Assert.areEqual('READY',API_ManagementService.poll(receipt,false).state,'Same snapshot');
        }
        page.Response_Data__c = API_CacheService.stamped(page.Cache_Key__c, (API_CacheService.Projection)
            JSON.deserializeStrict(page.Response_Data__c.replace('Noir','Other'),API_CacheService.Projection.class));
        update page;
        System.runAs(member) {
            expired(receipt);
            Assert.areEqual('RESULT_EXPIRED',API_ManagementService.discover(input).groups[0].errorCode,
                'Submission replay must not switch snapshots');
        }
        root.Result_Key__c = API_CacheService.resultKey(page.Cache_Key__c,root.Logical_Request_Key__c,page.Response_Data__c);
        update root;
        System.runAs(member) {
            expired(receipt);
            expired(receipt);
        }
        Test.stopTest();
    }

    @IsTest static void rejectMissingAndSubstitutedPageBeforeFirstPoll() {
        allowFixture();
        User member = NexusTestDataFactory.actor('nxone');
        Map<String,String> input = search();
        API_Cache__c page = fixture(input);
        API_Request_Log__c root = waiting(page.Cache_Key__c);
        String receipt;
        Test.startTest();
        System.runAs(member) {
            receipt = API_ManagementService.discover(input).groups[0].receipt;
        }
        Assert.isNotNull(receipt,'Receipt exists before publication');
        readyFixture(root,page);
        System.runAs(member) {
            expired(receipt);
        }
        page.Response_Data__c = API_CacheService.stamped(page.Cache_Key__c, (API_CacheService.Projection)
            JSON.deserializeStrict(page.Response_Data__c.replace('Noir','Substitute'),API_CacheService.Projection.class));
        insert page;
        System.runAs(member) {
            expired(receipt);
        }
        root.Result_Key__c = page.Cache_Key__c;
        update root;
        System.runAs(member) {
            expired(receipt);
        }
        Test.stopTest();
    }

    @IsTest static void reauthorizeCachedFieldsOnEveryRead() {
        allowFixture();
        Map<String,String> input = search();
        API_Cache__c page = fixture(input);
        API_CacheService.Projection p = (API_CacheService.Projection)JSON.deserializeStrict(
            page.Response_Data__c,API_CacheService.Projection.class);
        p.items[0].synopsis = 'restricted text';
        p.items[0].externalScore = 8;
        p.items[0].genres = new List<String>{'Drama'};
        page.Response_Data__c = API_CacheService.stamped(page.Cache_Key__c,p);
        insert page;
        Test.startTest();
        System.runAs(NexusTestDataFactory.actor('nxone')) {
            Assert.areEqual('restricted text',API_ManagementService.discover(input).groups[0].items[0].synopsis,
                'Member can read the original optional field');
            API_CacheService.withheld.add(Entertainment_Item__c.Description__c);
            API_CacheService.withheld.add(Entertainment_Item__c.External_Rating__c);
            API_CacheService.withheld.add(Entertainment_Genre__c.Name);
            API_ManagementService.Item item = API_ManagementService.discover(input).groups[0].items[0];
            Assert.isNull(item.synopsis,'Recheck synopsis');
            Assert.isNull(item.externalScore,'Recheck score');
            Assert.isNull(item.genres,'Recheck labels');
            Assert.isNotNull(item.itemRef,'Required fields still available');
            API_CacheService.withheld.add(Entertainment_Item__c.Title__c);
            Assert.areEqual('ACCESS_DENIED',API_ManagementService.discover(input).errorCode,'Required field denial');
        }
        API_CacheService.withheld.clear();
        System.runAs(NexusTestDataFactory.actor('nxnone')) {
            Assert.areEqual('ACCESS_DENIED',API_ManagementService.discover(input).errorCode,'No cache bypass');
        }
        page.Response_Data__c = '{"Personal_Notes__c":"private","Tags__c":"secret"}';
        update page;
        System.runAs(NexusTestDataFactory.actor('nxtwo')) {
            API_ManagementService.Response response = API_ManagementService.discover(search());
            Assert.areEqual('UNAVAILABLE',response.state,'Reject private fields');
            Assert.isFalse(JSON.serialize(response).contains('secret'),'No private tags in errors');
        }
        Test.stopTest();
    }

    @IsTest static void staleDetailRequiresCurrentAccess() {
        allowFixture();
        API_CacheService.configs.get('TMDB').Allow_Persistence__c = true;
        Entertainment_Item__c title = NexusTestDataFactory.item('12345');
        title.Metadata_Status__c = 'Basic';
        title.Metadata_Last_Synced__c = System.now().addDays(-2);
        System.runAs(NexusTestDataFactory.actor('nxcat')) {
            insert as user title;
        }
        Map<String,String> input = search();
        API_Cache__c page = fixture(input);
        insert page;
        Test.startTest();
        System.runAs(NexusTestDataFactory.actor('nxone')) {
            String handle = API_ManagementService.discover(input).groups[0].items[0].itemRef;
            API_ManagementService.Response result = API_ManagementService.details(handle,token());
            Assert.areEqual('STALE',result.state,'Visible local fallback');
            Assert.areEqual('Same Title',result.groups[0].items[0].title,'Catalogue title only');
            Assert.isFalse(JSON.serialize(result).contains(String.valueOf(title.Id)),'No internal IDs');
            API_CacheService.withheld.add(Entertainment_Item__c.Metadata_Last_Synced__c);
            Assert.areEqual('UNAVAILABLE',API_ManagementService.details(handle,token()).state,'Cannot show age');
            API_CacheService.withheld.add(Entertainment_Item__c.Category__c);
            Assert.areEqual('ACCESS_DENIED',API_ManagementService.details(handle,token()).errorCode,'No required field');
        }
        Test.stopTest();
    }
}
