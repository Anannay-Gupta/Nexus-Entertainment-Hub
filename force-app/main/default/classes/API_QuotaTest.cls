/** Local contract tests. Test transport never creates a job, event or external call. */
@IsTest
private with sharing class API_QuotaTest {
    private static FakePort port;
    private class FakePort implements API_QuotaService.RuntimePort {
        API_QuotaService.RuntimePort nativePort;
        String nativeKey;
        Boolean permitted = true;
        Boolean accept = true;
        Integer publications = 0;
        Integer jobs = 0;
        API_QuotaService.Evidence proof = new API_QuotaService.Evidence();

        public Boolean authorized(API_Request_Log__c root) {
            return permitted;
        }
        public Boolean notifyAfterCommit(String key) {
            publications++;
            return accept;
        }
        public String enqueue(String key) {
            jobs++;
            if (nativePort != null) {
                nativeKey = nativePort.enqueue(key);
                return nativeKey;
            }
            return '707' + key.substring(0,15);
        }
        public API_QuotaService.Evidence inspect(API_Request_Log__c row) {
            proof.job = row.Job_Key__c;
            if (proof.delivery == 'Sent' && row.State__c != 'Unknown') {
                proof.sentAt = row.Reserved_At__c;
            }
            return proof;
        }
    }

    @TestSetup static void setup() {
        NexusTestDataFactory.setupUsers();
    }

    private static void configure() {
        port = new FakePort();
        API_QuotaService.runtime = port;
        API_QuotaService.fixtureOwner = UserInfo.getUserId();
        API_CacheService.testOwner = UserInfo.getUserId();
        API_QuotaService.policies = new Map<String,API_Provider_Config__mdt>();
        for (String provider : new List<String>{'TMDB','RAWG'}) {
            API_QuotaService.policies.put(provider,new API_Provider_Config__mdt(
                Provider__c=provider,Enabled__c=true,Allow_Search__c=true,Allow_Cache__c=true,
                Attribution__c='Fixture',Policy_Version__c='test',Search_TTL_Seconds__c=900,
                Billing_Timezone__c='UTC',Billing_Window_Rule__c='UTC_CALENDAR_MONTH',
                Monthly_Budget__c=5000,Requests_Per_Window__c=2,Window_Seconds__c=1,
                Retry_Limit__c=2,Circuit_Cooldown_Seconds__c=300,Circuit_Threshold__c=3));
        }
        API_CacheService.configs = API_QuotaService.policies;
        API_CacheService.reviewed.put('Movie/Search','test');
    }

    private static String randomHex() {
        return EncodingUtil.convertToHex(Crypto.generateAesKey(256));
    }

    private static String waiting(String provider, Id member) {
        String logical = randomHex();
        API_Request_Log__c row = new API_Request_Log__c(Provider__c=provider,
            Attempt_Key__c=logical+'-1-1',Logical_Request_Key__c=logical,Attempt_Number__c=1,
            In_Flight_Key__c=randomHex(),Initiated_By__c=member,State__c='Waiting',Outcome__c='Pending',
            Request_Type__c='Search',Requested_At__c=System.now(),Work_Expires_At__c=System.now().addMinutes(10));
        insert row;
        return row.Attempt_Key__c;
    }

    private static String act(String key, String action) {
        return API_QuotaService.process(key,action);
    }
    private static API_Usage__c counter(String scope) {
        return [SELECT Id,Request_Count__c,Reserved_Count__c,Next_Allowed_At__c,Circuit_State__c,
            Probe_After__c,Failure_Streak__c,Active_Attempt_Key__c FROM API_Usage__c
            WHERE Scope_Type__c = :scope LIMIT 1];
    }
    private static void dispatch(String key) {
        Assert.areEqual('RESERVED',act(key,'reserve'),'Acquire all applicable holds');
        Assert.areEqual('DISPATCHING',act(key,'bind'),'Bind one synthetic job');
    }

    @IsTest static void closedWithoutRuntimeAndNoForgedPermit() {
        Assert.isFalse(API_QuotaService.available('TMDB'),'Production defaults closed');
        API_QuotaService.runtime = null;
        Assert.isFalse(API_QuotaService.valid(new API_QuotaService.Permit()),'No forged ledger access');
        Integer baseline = Limits.getDmlStatements();
        try {
            API_QuotaService.process(randomHex(),'reserve');
            Assert.fail('Missing runtime');
        } catch (API_QuotaService.QuotaException expected) {
            Assert.areEqual(baseline,Limits.getDmlStatements(),'Reject before DML');
        }
    }

    @IsTest static void sameDigestTwoMembersOneClaim() {
        configure();
        Map<String,String> input = new Map<String,String>{'mode'=>'Search','category'=>'Movie',
            'title'=>'Fixture','submissionKey'=>randomHex()};
        String receipt;
        Test.startTest();
        System.runAs(NexusTestDataFactory.actor('nxone')) {
            receipt = API_ManagementService.discover(input).groups[0].receipt;
            Assert.isNotNull(receipt,'Authorized cold claim');
        }
        System.runAs(NexusTestDataFactory.actor('nxtwo')) {
            String joined = API_ManagementService.discover(input).groups[0].receipt;
            Assert.isNotNull(joined,'Join winner');
            Assert.areNotEqual(receipt,joined,'Private receipts');
        }
        Test.stopTest();
        Assert.areEqual(1,[SELECT count() FROM API_Request_Log__c],'Single initial root');
        Assert.areEqual(1,counter('User Daily').Reserved_Count__c,'Joiner does not reserve');
        Assert.areEqual(1,port.publications,'Only the initial caller publishes');
    }

    @IsTest static void globalLastUnitAcrossProviders() {
        configure();
        Id actor = NexusTestDataFactory.actor('nxone').Id;
        String a = waiting('TMDB',actor);
        String b = waiting('RAWG',actor);
        Test.startTest();
        Assert.areEqual('RESERVED',act(a,'reserve'),'First user reservation');
        API_Usage__c daily = counter('User Daily');
        daily.Request_Count__c = 99;
        update daily;
        Assert.areEqual('USER_LIMIT',act(b,'reserve'),'Global hold consumes last unit');
        Assert.areEqual(1,[SELECT count() FROM API_Usage__c WHERE Scope_Type__c='User Daily'],'Single daily bucket');
        Assert.areEqual(1,port.publications,'No second publication');
        API_Usage__c monthly = counter('User Monthly');
        Assert.areEqual(1,monthly.Reserved_Count__c,'No partial hold');
        daily.Request_Count__c = 98;
        monthly.Request_Count__c = 999;
        update new List<API_Usage__c>{daily,monthly};
        Assert.areEqual('USER_LIMIT',act(b,'reserve'),'Monthly ceiling alone rejects 1001');
        Assert.areEqual(1,port.publications,'No publish at monthly limit');
        monthly.Request_Count__c = 998;
        update monthly;
        Assert.areEqual('RESERVED',act(b,'reserve'),'Last available unit is admitted');
        daily = counter('User Daily');
        monthly = counter('User Monthly');
        Assert.areEqual(100,daily.Request_Count__c + daily.Reserved_Count__c,'Combined daily ceiling');
        Assert.areEqual(1000,monthly.Request_Count__c + monthly.Reserved_Count__c,'Combined monthly ceiling');
        Test.stopTest();
    }

    @IsTest static void rejectedPublicationRollsBack() {
        configure();
        port.accept = false;
        String key = waiting('TMDB',NexusTestDataFactory.actor('nxone').Id);
        Test.startTest();
        try {
            act(key,'reserve');
            Assert.fail('Immediate rejection must abort');
        } catch (API_QuotaService.QuotaException expected) {
            Assert.areEqual(0,[SELECT count() FROM API_Usage__c],'Roll back counters');
            Assert.areEqual('Waiting',[SELECT State__c FROM API_Request_Log__c LIMIT 1].State__c,'Root unchanged');
        }
        Test.stopTest();
    }

    @IsTest static void duplicateDeliveryAndSettlement() {
        configure();
        String key = waiting('TMDB',NexusTestDataFactory.actor('nxone').Id);
        Test.startTest();
        Assert.areEqual('RESERVED',act(key,'reserve'),'Reservation');
        Assert.areEqual('IGNORED',act(key,'reserve'),'Repeat reservation cannot reserve twice');
        Assert.areEqual(1,port.publications,'Duplicate reservation cannot republish');
        Assert.areEqual(1,counter('User Daily').Reserved_Count__c,'Only one daily hold');
        Assert.areEqual(1,counter('Provider Monthly').Reserved_Count__c,'Only one provider hold');
        Assert.areEqual('NOTIFIED',act(key,'renotify'),'Lost notification can be repeated');
        Assert.areEqual('DISPATCHING',act(key,'bind'),'First bind');
        Assert.areEqual('IGNORED',act(key,'bind'),'Duplicate delivery');
        Assert.areEqual(1,port.jobs,'One enqueue');
        port.proof.delivery = 'Sent';
        port.proof.status = 401;
        Assert.areEqual('FAILED',act(key,'recover'),'Permanent response stops');
        Assert.areEqual('IGNORED',act(key,'recover'),'Duplicate callback');
        Assert.areEqual(1,counter('User Daily').Request_Count__c,'One daily debit');
        Assert.areEqual(1,counter('Provider Monthly').Request_Count__c,'One provider debit');
        Assert.areEqual(0,counter('User Monthly').Reserved_Count__c,'No stranded hold');
        Test.stopTest();
    }

    @IsTest static void uncertainDeliveryKeepsCapacity() {
        configure();
        String key = waiting('TMDB',NexusTestDataFactory.actor('nxone').Id);
        Test.startTest();
        dispatch(key);
        port.proof.delivery = 'Unknown';
        Assert.areEqual('UNKNOWN',act(key,'recover'),'No assumed refund');
        Assert.areEqual(1,counter('User Daily').Reserved_Count__c,'Preserve holds');
        Assert.areEqual(key,counter('Provider Pacing').Active_Attempt_Key__c,'Fence replay');
        port.proof.delivery = 'Sent';
        port.proof.auditRef = 'audit-1';
        Assert.areEqual('FAILED',act(key,'recover'),'Confirmed send without reusable result');
        Assert.areEqual(1,counter('User Daily').Request_Count__c,'Reconciled once');
        Assert.areEqual('Sent',[SELECT Resolution__c FROM API_Request_Log__c LIMIT 1].Resolution__c,'Evidence');
        Test.stopTest();
    }

    @IsTest static void releasedGenerationCannotBeReused() {
        configure();
        String key = waiting('TMDB',NexusTestDataFactory.actor('nxone').Id);
        Test.startTest();
        dispatch(key);
        port.proof.delivery = 'Unknown';
        act(key,'recover');
        port.proof.delivery = 'Unsent';
        port.proof.auditRef = 'audit-2';
        Assert.areEqual('REPLACED',act(key,'recover'),'New generation');
        Assert.areEqual('IGNORED',act(key,'bind'),'Old generation is fenced');
        Assert.areEqual(0,counter('Provider Monthly').Reserved_Count__c,'Released provider hold');
        API_Request_Log__c oldRow = [SELECT In_Flight_Key__c,Resolution__c FROM API_Request_Log__c WHERE Attempt_Key__c=:key];
        Assert.isNull(oldRow.In_Flight_Key__c,'Digest transferred');
        Assert.areEqual('Unsent',oldRow.Resolution__c,'Evidence preserved');
        Assert.areEqual(1,[SELECT count() FROM API_Request_Log__c WHERE State__c='Waiting' AND Attempt_Number__c=1],
            'Successor keeps ordinal');
        Test.stopTest();
    }

    @IsTest static void expiredLeaseReleasesWithoutSend() {
        configure();
        String key = waiting('TMDB',NexusTestDataFactory.actor('nxone').Id);
        Test.startTest();
        Assert.areEqual('RESERVED',act(key,'reserve'),'Reserve');
        API_QuotaService.fixtureTime = System.now().addSeconds(310);
        Assert.areEqual('REPLACED',act(key,'recover'),'Expired and unbound');
        Assert.areEqual(0,counter('User Monthly').Reserved_Count__c,'Released month');
        Assert.areEqual(0,counter('User Daily').Request_Count__c,'No user charge');
        Test.stopTest();
    }

    @IsTest static void revokedBeforeBindAndBackgroundIsolation() {
        configure();
        String key = waiting('TMDB',null);
        Test.startTest();
        Assert.areEqual('RESERVED',act(key,'reserve'),'Provider-only hold');
        Assert.areEqual(0,[SELECT count() FROM API_Usage__c WHERE Provider__c=null],'No user holds');
        port.permitted = false;
        Assert.areEqual('RELEASED',act(key,'bind'),'Authorization rechecked');
        Assert.areEqual(0,port.jobs,'No enqueue');
        Test.stopTest();
    }

    private static void advanceRetry() {
        API_Usage__c pace = counter('Provider Pacing');
        pace.Next_Allowed_At__c = System.now().addSeconds(-1);
        update pace;
        API_Request_Log__c row = [SELECT Id,Retry_Due_At__c FROM API_Request_Log__c WHERE Attempt_Number__c=1 LIMIT 1];
        row.Retry_Due_At__c = System.now().addSeconds(-1);
        update row;
    }

    @IsTest static void twoRetriesOneUserDebitAndOpenCircuit() {
        configure();
        String first = waiting('TMDB',NexusTestDataFactory.actor('nxone').Id);
        String logical = first.substring(0,64);
        dispatch(first);
        Test.startTest();
        port.proof.delivery = 'Sent';
        port.proof.status = 503;
        Assert.areEqual('BACKOFF',act(first,'recover'),'Retry eligible');
        Assert.areEqual('IGNORED',act(first,'retry'),'Honor backoff');
        advanceRetry();
        Assert.areEqual('RESERVED',act(first,'retry'),'Second attempt');
        String second = logical + '-2-1';
        Assert.areEqual('DISPATCHING',act(second,'bind'),'Second bind');
        Assert.areEqual('BACKOFF',act(second,'recover'),'Last retry eligible');
        advanceRetry();
        Assert.areEqual('RESERVED',act(second,'retry'),'Third attempt');
        String third = logical + '-3-1';
        Assert.areEqual('DISPATCHING',act(third,'bind'),'Third bind');
        Assert.areEqual('FAILED',act(third,'recover'),'Stop after three sends');
        Assert.areEqual(1,counter('User Daily').Request_Count__c,'No double user debit');
        Assert.areEqual(3,counter('Provider Monthly').Request_Count__c,'All attempts charged');
        Assert.areEqual('Open',counter('Operation Circuit').Circuit_State__c,'Third failure opens circuit');
        Test.stopTest();
    }

    @IsTest static void providerSlotAndHalfOpenElection() {
        configure();
        String a = waiting('TMDB',null);
        String b = waiting('TMDB',null);
        Test.startTest();
        Assert.areEqual('RESERVED',act(a,'reserve'),'Acquire slot');
        Assert.areEqual('PACED',act(b,'reserve'),'Only one outstanding');
        port.permitted = false;
        act(a,'recover');
        port.permitted = true;
        API_Usage__c circuit = counter('Operation Circuit');
        circuit.Circuit_State__c = 'Open';
        circuit.Probe_After__c = System.now().addMinutes(5);
        update circuit;
        Assert.areEqual('CIRCUIT_OPEN',act(b,'reserve'),'Cooldown');
        circuit.Probe_After__c = System.now().addSeconds(-1);
        update circuit;
        Assert.areEqual('RESERVED',act(b,'reserve'),'Single probe');
        Assert.areEqual(b,counter('Operation Circuit').Active_Attempt_Key__c,'Fenced probe');
        Assert.areEqual('DISPATCHING',act(b,'bind'),'Probe job');
        port.proof.delivery = 'Sent';
        port.proof.status = 200;
        Assert.areEqual('FAILED',act(b,'recover'),'No publication without a valid result');
        Assert.areEqual('Closed',counter('Operation Circuit').Circuit_State__c,'Successful provider recovers');
        Test.stopTest();
    }

    @IsTest static void unverifiedBillingAndResetGuard() {
        configure();
        String key = waiting('TMDB',NexusTestDataFactory.actor('nxone').Id);
        Test.startTest();
        API_QuotaService.policies.get('TMDB').Billing_Window_Rule__c = null;
        Assert.isFalse(API_QuotaService.available('TMDB'),'Never guess provider billing');
        API_QuotaService.policies.get('TMDB').Billing_Window_Rule__c = 'UTC_CALENDAR_MONTH';
        API_QuotaService.fixtureTime = Datetime.newInstanceGmt(System.now().dateGmt(),Time.newInstance(23,59,0,0));
        API_Request_Log__c pending = [SELECT Id FROM API_Request_Log__c WHERE Attempt_Key__c = :key];
        pending.Work_Expires_At__c = API_QuotaService.fixtureTime.addMinutes(10);
        update pending;
        Assert.areEqual('WINDOW_CHANGED',act(key,'reserve'),'Defer lease crossing midnight');
        Assert.areEqual(0,port.publications,'Do not publish');
        Test.stopTest();
    }

    @IsTest static void readOnlySendGateAndRevocationAfterSend() {
        configure();
        String key = waiting('TMDB',NexusTestDataFactory.actor('nxone').Id);
        Test.startTest();
        dispatch(key);
        String job = [SELECT Job_Key__c FROM API_Request_Log__c LIMIT 1].Job_Key__c;
        Integer before = Limits.getDmlStatements();
        Assert.isFalse(API_QuotaService.maySend(key,null),'No queueable context');
        Assert.isFalse(API_QuotaService.eligible(key,'stale',UserInfo.getUserId()),'Fence the stale job');
        Assert.isTrue(API_QuotaService.eligible(key,job,UserInfo.getUserId()),'Fresh slot and valid grant');
        port.permitted = false;
        Assert.isFalse(API_QuotaService.eligible(key,job,UserInfo.getUserId()),'Revocation closes gate');
        Assert.areEqual(before,Limits.getDmlStatements(),'No write before send');
        port.proof.delivery = 'Sent';
        port.proof.status = 503;
        Assert.areEqual('FAILED',act(key,'recover'),'No retry after revocation');
        Assert.areEqual(1,counter('User Daily').Request_Count__c,'Do not refund a sent attempt');
        Test.stopTest();
    }

    @IsTest static void cacheRaceReleasesUnsentReservation() {
        configure();
        API_Request_Log__c root = admitted();
        String key = root.Attempt_Key__c;
        Test.startTest();
        Assert.areEqual('IGNORED',act(key,'reserve'),'Already reserved during discovery');
        API_Cache__c hit = projection(root);
        insert hit;
        Assert.areEqual('RELEASED',act(key,'bind'),'Recheck before enqueue');
        Assert.areEqual(0,counter('Provider Monthly').Reserved_Count__c,'Release holds');
        Assert.areEqual(0,port.jobs,'No send');
        Test.stopTest();
    }

    @IsTest static void nonMemberCannotConsumeCapacity() {
        configure();
        String key = waiting('TMDB',NexusTestDataFactory.actor('nxnone').Id);
        Test.startTest();
        Assert.areEqual('RELEASED',act(key,'reserve'),'Stored initiator requires a direct active grant');
        Assert.areEqual(0,[SELECT count() FROM API_Usage__c],'No budget rows created');
        Assert.areEqual(0,port.publications,'No worker notification');
        Test.stopTest();
    }

    @IsTest static void providerCapacityAndRetryAfter() {
        configure();
        API_QuotaService.policies.get('TMDB').Monthly_Budget__c = 1;
        String key = waiting('TMDB',null);
        String nextKey = waiting('TMDB',null);
        Test.startTest();
        dispatch(key);
        port.proof.delivery = 'Sent';
        port.proof.status = 429;
        port.proof.retryAfter = System.now().addMinutes(2);
        Assert.areEqual('BACKOFF',act(key,'recover'),'Respect throttling');
        API_Usage__c pacing = counter('Provider Pacing');
        Assert.isTrue(pacing.Next_Allowed_At__c >= port.proof.retryAfter.addSeconds(-1),'Honor provider delay');
        Assert.areEqual('PACED',act(nextKey,'reserve'),'Delay applies across requests');
        pacing.Next_Allowed_At__c = System.now().addSeconds(-1);
        update pacing;
        Assert.areEqual('PROVIDER_LIMIT',act(nextKey,'reserve'),'Committed debit fills provider month');
        Test.stopTest();
    }

    @IsTest static void reservedThenCachedReceiptStaysFree() {
        configure();
        User member = NexusTestDataFactory.actor('nxone');
        String receipt;
        Test.startTest();
        System.runAs(member) {
            Map<String,String> input = new Map<String,String>{'mode'=>'Search','category'=>'Movie',
                'title'=>'Test Title','submissionKey'=>randomHex()};
            receipt = API_ManagementService.discover(input).groups[0].receipt;
            Assert.isNotNull(receipt,'New root has a receipt');
        }
        API_Request_Log__c root = [SELECT Attempt_Key__c,In_Flight_Key__c FROM API_Request_Log__c LIMIT 1];
        Assert.areEqual('IGNORED',act(root.Attempt_Key__c,'reserve'),'Already reserved during discovery');
        API_CacheService.Projection page = new API_CacheService.Projection();
        page.observed = System.now().addSeconds(-1);
        insert new API_Cache__c(Cache_Key__c=root.In_Flight_Key__c,Request_Type__c='Search',Provider__c='TMDB',
            Expires_At__c=System.now().addMinutes(2),Response_Data__c=API_CacheService.stamped(root.In_Flight_Key__c,page));
        Assert.areEqual('RELEASED',act(root.Attempt_Key__c,'bind'),'A later hit releases the claim');
        System.runAs(member) {
            Assert.areEqual('READY',API_ManagementService.poll(receipt,false).state,'Original receipt serves free hit');
        }
        Assert.areEqual(0,counter('User Daily').Request_Count__c,'No charge');
        Assert.areEqual(0,port.jobs,'No provider job');
        Test.stopTest();
    }

    @IsTest static void staleWaitingCannotBind() {
        configure();
        String key = waiting('TMDB',null);
        API_QuotaService.fixtureTime = System.now().addMinutes(11);
        Test.startTest();
        Assert.areEqual('RELEASED',act(key,'recover'),'Abandoned admission expires');
        Assert.areEqual('IGNORED',act(key,'reserve'),'Closed work cannot reuse a claim');
        Assert.areEqual(0,[SELECT count() FROM API_Usage__c],'No holds');
        Test.stopTest();
    }
    private static API_Request_Log__c admitted() {
        System.runAs(NexusTestDataFactory.actor('nxone')) {
            API_ManagementService.Response response = API_ManagementService.discover(new Map<String,String>{
                'mode'=>'Search','category'=>'Movie','title'=>'Synthetic','submissionKey'=>randomHex()});
            Assert.areEqual('PENDING',response.state,'Fixture admitted through member boundary');
        }
        return [SELECT Id,In_Flight_Key__c,Attempt_Key__c,Request_Parameters__c FROM API_Request_Log__c LIMIT 1];
    }

    private static API_Cache__c projection(API_Request_Log__c root) {
        API_CacheService.Projection page = new API_CacheService.Projection();
        page.observed = System.now().addSeconds(-10);
        return new API_Cache__c(Cache_Key__c=root.In_Flight_Key__c,Provider__c='TMDB',Request_Type__c='Search',
            Expires_At__c=System.now().addMinutes(5),Response_Data__c=API_CacheService.stamped(root.In_Flight_Key__c,page));
    }

    @IsTest static void lockDelayInvalidatesWindowAndRollsBackSeeds() {
        configure();
        String key = waiting('TMDB',NexusTestDataFactory.actor('nxone').Id);
        Datetime midnight = Datetime.newInstanceGmt(System.now().dateGmt().addDays(1),Time.newInstance(0,0,0,0));
        API_QuotaService.fixtureTime = midnight.addMinutes(-6);
        API_QuotaService.afterLockTime = midnight.addMinutes(-4);
        API_Request_Log__c row = [SELECT Id FROM API_Request_Log__c LIMIT 1];
        row.Work_Expires_At__c = midnight.addMinutes(3);
        update row;
        Test.startTest();
        Assert.areEqual('WINDOW_CHANGED',act(key,'reserve'),'Fresh clock crosses the day during the lease');
        Assert.areEqual(0,[SELECT count() FROM API_Usage__c],'Denied attempt leaves no seed buckets');
        Assert.areEqual(0,port.publications,'No notification');
        Test.stopTest();
    }

    @IsTest static void leaseOriginAndLateBind() {
        configure();
        String key = waiting('TMDB',null);
        API_QuotaService.fixtureTime = System.now().addSeconds(-90);
        Datetime acquired = System.now().addSeconds(-2);
        API_QuotaService.afterLockTime = acquired;
        Test.startTest();
        Assert.areEqual('RESERVED',act(key,'reserve'),'Post-lock lease');
        API_Request_Log__c row = [SELECT Reserved_At__c,Lease_Until__c FROM API_Request_Log__c LIMIT 1];
        Assert.isTrue(Math.abs(row.Reserved_At__c.getTime()-acquired.getTime()) < 1000,'Lock delay excluded');
        Assert.areEqual(300000L,row.Lease_Until__c.getTime()-row.Reserved_At__c.getTime(),'Full lease');
        API_QuotaService.afterLockTime = row.Lease_Until__c.addSeconds(1);
        Assert.areEqual('REPLACED',act(key,'bind'),'Bound only while valid');
        Assert.areEqual(0,port.jobs,'No expired enqueue');
        Test.stopTest();
    }

    @IsTest static void waitingExpiresWhileLocked() {
        configure();
        String key = waiting('TMDB',null);
        API_QuotaService.afterLockTime = System.now().addMinutes(12);
        Test.startTest();
        Assert.areEqual('WORK_EXPIRED',act(key,'reserve'),'Check work expiry again');
        Assert.areEqual(0,[SELECT count() FROM API_Usage__c],'No accounting changed');
        Test.stopTest();
    }

    @IsTest static void authFailurePausesOnlyOperation() {
        configure();
        String key = waiting('TMDB',null);
        String nextKey = waiting('TMDB',null);
        Test.startTest();
        dispatch(key);
        port.proof.delivery = 'Sent';
        port.proof.status = 401;
        Assert.areEqual('FAILED',act(key,'recover'),'Do not retry authentication');
        API_Usage__c circuit = counter('Operation Circuit');
        Assert.areEqual('Open',circuit.Circuit_State__c,'Review required');
        Assert.isNull(circuit.Probe_After__c,'No automatic probe');
        API_Usage__c pace = counter('Provider Pacing');
        pace.Next_Allowed_At__c = System.now().addSeconds(-1);
        update pace;
        Assert.areEqual('CIRCUIT_OPEN',act(nextKey,'reserve'),'No repeated requests');
        Assert.areEqual(1,counter('Provider Monthly').Request_Count__c,'Charge exactly one send');
        Test.stopTest();
    }

    @IsTest static void unsupportedPoliciesStayClosed() {
        configure();
        API_Provider_Config__mdt p = API_QuotaService.policies.get('TMDB');
        p.Billing_Window_Rule__c = 'ROLLING';
        Assert.isFalse(API_QuotaService.available('TMDB'),'No inferred rolling window');
        p.Billing_Window_Rule__c = 'UTC_CALENDAR_MONTH';
        p.Daily_Budget__c = 10;
        Assert.isFalse(API_QuotaService.available('TMDB'),'No provider daily counter');
        p.Daily_Budget__c = null;
        p.Monthly_Budget__c = 5001;
        Assert.isFalse(API_QuotaService.available('TMDB'),'Internal cap enforced');
        p.Monthly_Budget__c = 5000;
        p.Requests_Per_Window__c = null;
        Assert.isFalse(API_QuotaService.available('TMDB'),'Missing pacing is not unrestricted');
    }

    @IsTest static void expiredPolicyAgeAndWrongDigestDoNotSuppressWork() {
        configure();
        API_Request_Log__c root = admitted();
        API_Cache__c hit = projection(root);
        API_CacheService.Projection page = new API_CacheService.Projection();
        page.observed = System.now().addMinutes(-16);
        hit.Response_Data__c = API_CacheService.stamped(hit.Cache_Key__c,page);
        insert hit;
        Test.startTest();
        Assert.areEqual('NOTIFIED',act(root.Attempt_Key__c,'renotify'),'Policy TTL overrides row expiry');
        page.observed = System.now().addSeconds(-1);
        hit.Response_Data__c = API_CacheService.stamped(randomHex(),page);
        update hit;
        Assert.areEqual('DISPATCHING',act(root.Attempt_Key__c,'bind'),'Wrong route stamp is a miss');
        Test.stopTest();
    }

    @IsTest static void wrongProviderAndAlteredProjectionAreMisses() {
        configure();
        API_Request_Log__c root = admitted();
        API_Cache__c hit = projection(root);
        hit.Provider__c = 'RAWG';
        insert hit;
        Test.startTest();
        Assert.areEqual('NOTIFIED',act(root.Attempt_Key__c,'renotify'),'Provider mismatch');
        hit.Provider__c = 'TMDB';
        hit.Response_Data__c = hit.Response_Data__c.replace('observed','Observed');
        update hit;
        Assert.areEqual('DISPATCHING',act(root.Attempt_Key__c,'bind'),'Unexpected byte changes reject the hit');
        Test.stopTest();
    }
    @IsTest static void invalidResourceCannotBlockColdAdmission() {
        configure();
        Map<String,String> input = new Map<String,String>{'mode'=>'Search','category'=>'Movie',
            'title'=>'Synthetic','submissionKey'=>randomHex()};
        API_CacheService reader = new API_CacheService();
        reader.criteria = API_ManagementService.parse('discover',input);
        reader.steward = UserInfo.getUserId();
        String digest = reader.route('Movie').digest;
        API_CacheService.Projection page = new API_CacheService.Projection();
        page.observed = System.now().addSeconds(-1);
        API_ManagementService.Item item = new API_ManagementService.Item();
        item.category = 'TV Series';
        item.title = 'Wrong resource';
        page.items.add(item);
        page.nativeIds.add('123');
        insert new API_Cache__c(Cache_Key__c=digest,Provider__c='TMDB',Request_Type__c='Search',
            Expires_At__c=System.now().addMinutes(2),Response_Data__c=API_CacheService.stamped(digest,page));
        Test.startTest();
        System.runAs(NexusTestDataFactory.actor('nxone')) {
            Assert.areEqual('PENDING',API_ManagementService.discover(input).state,'Never serve a TV item as a movie');
        }
        API_Request_Log__c row = [SELECT Attempt_Key__c FROM API_Request_Log__c LIMIT 1];
        Assert.areEqual('IGNORED',act(row.Attempt_Key__c,'reserve'),'Already reserved during discovery');
        Test.stopTest();
    }

    private static Map<String,String> queryInput() {
        return new Map<String,String>{'mode'=>'Search','category'=>'Movie','title'=>'Synthetic','submissionKey'=>randomHex()};
    }

    @IsTest static void memberAdmissionIsBoundAndReplaySafe() {
        configure();
        User member = NexusTestDataFactory.actor('nxone');
        Map<String,String> input = queryInput();
        Test.startTest();
        System.runAs(member) {
            Assert.areEqual('PENDING',API_ManagementService.discover(input).state,'Admitted');
            Assert.areEqual('PENDING',API_ManagementService.discover(input).state,'Replayed');
            Assert.isFalse(Schema.sObjectType.API_Usage__c.isAccessible(),'No direct usage reads');
        }
        Test.stopTest();
        API_Request_Log__c row = [SELECT OwnerId,Initiated_By__c,State__c,Job_Key__c FROM API_Request_Log__c LIMIT 1];
        Assert.areEqual(member.Id,row.Initiated_By__c,'Session is payer');
        Assert.areEqual(UserInfo.getUserId(),row.OwnerId,'Steward owns the record');
        Assert.areEqual('Reserved',row.State__c,'Hold persisted before notification');
        Assert.isNull(row.Job_Key__c,'Member cannot bind');
        Assert.areEqual(1,port.publications,'Single notice');
        Assert.areEqual(0,counter('User Daily').Request_Count__c,'No confirmed charge');
    }

    @IsTest static void cannotSupplyAnotherBeneficiary() {
        configure();
        Map<String,String> input = queryInput();
        input.put('userId',String.valueOf(NexusTestDataFactory.actor('nxtwo').Id));
        System.runAs(NexusTestDataFactory.actor('nxone')) {
            Assert.areEqual('INVALID_INPUT',API_ManagementService.discover(input).errorCode,'Deny identity injection');
        }
        Assert.areEqual(0,[SELECT count() FROM API_Request_Log__c],'No admission');
    }

    @IsTest static void forgedAdmissionIsRejected() {
        configure();
        System.runAs(NexusTestDataFactory.actor('nxone')) {
            try {
                API_QuotaService.reserveInitial(new API_CacheService.Admission());
                Assert.fail('Forged capability');
            } catch (API_ManagementService.InvalidException expected) {
                Assert.areEqual('INVALID_REFERENCE',expected.getMessage(),'Private registry rejected forgery');
            }
        }
        Assert.areEqual(0,port.publications,'No notices');
    }

    @IsTest static void publicationRejectionRollsBackMemberTransaction() {
        configure();
        port.accept = false;
        System.runAs(NexusTestDataFactory.actor('nxone')) {
            Assert.areEqual('TEMPORARY_FAILURE',API_ManagementService.discover(queryInput()).errorCode,'Safe failure');
        }
        Assert.areEqual(1,port.publications,'Reached transport');
        Assert.areEqual(0,[SELECT count() FROM API_Request_Log__c],'No root');
        Assert.areEqual(0,[SELECT count() FROM API_Cache__c],'No guard or binding');
        Assert.areEqual(0,[SELECT count() FROM API_Usage__c],'No seeded buckets');
    }

    @IsTest static void batchSharesCapacityAcrossCategories() {
        configure();
        API_CacheService.reviewed.put('TV Series/Search','test');
        API_CacheService.reviewed.put('Video Game/Search','test');
        Map<String,String> input = queryInput();
        input.put('category','All');
        Test.startTest();
        System.runAs(NexusTestDataFactory.actor('nxone')) {
            Assert.areEqual('PARTIAL',API_ManagementService.discover(input).state,'Only one TMDB slot');
        }
        Test.stopTest();
        Assert.areEqual(2,port.publications,'One per eligible provider');
        Assert.areEqual(2,counter('User Daily').Reserved_Count__c,'Both providers use the same day');
        Assert.areEqual(2,counter('User Monthly').Reserved_Count__c,'Both providers use the same month');
        Assert.areEqual(1,[SELECT count() FROM API_Request_Log__c WHERE State__c='Released'
            AND Release_Reason__c='Cancelled' AND In_Flight_Key__c=null],'Denied group has no digest');
    }

    @IsTest static void memberCannotInvokeWorkerOperations() {
        configure();
        API_QuotaService.fixtureOwner = null;
        System.runAs(NexusTestDataFactory.actor('nxone')) {
            for (String action : new List<String>{'bind','recover','retry','renotify','reserve'}) {
                try {
                    act(randomHex(),action);
                    Assert.fail('Worker authority required');
                } catch (API_QuotaService.QuotaException denied) {
                    Assert.areEqual('Quota operation denied',denied.getMessage(),'Denied before access');
                }
            }
        }
        Assert.areEqual(0,port.jobs,'No jobs');
    }

    @IsTest static void duplicateOpaqueNoticeBindsOnlyOnce() {
        configure();
        API_Request_Log__c root = admitted();
        String token = randomHex();
        String fingerprint = EncodingUtil.convertToHex(Crypto.generateDigest('SHA-256',Blob.valueOf(token)));
        insert new API_Cache__c(Cache_Key__c='dispatch:'+fingerprint,Request_Type__c='Other',
            Response_Data__c=JSON.serialize(new List<String>{root.Attempt_Key__c,'fixture','Queued'}),
            Expires_At__c=System.now().addMinutes(5));
        List<Nexus_Dispatch__e> notices = new List<Nexus_Dispatch__e>{new Nexus_Dispatch__e(Work_Reference__c=token)};
        Test.startTest();
        API_DispatchRuntime.receive(new List<Nexus_Dispatch__e>{new Nexus_Dispatch__e(Work_Reference__c=randomHex())});
        Assert.areEqual(0,port.jobs,'Unmapped token ignored');
        API_DispatchRuntime.receive(notices);
        API_DispatchRuntime.receive(notices);
        Test.stopTest();
        Assert.areEqual(1,port.jobs,'One binding');
        Assert.areEqual('Dispatching',[SELECT State__c FROM API_Request_Log__c WHERE Id=:root.Id].State__c,'Worker bound');
    }

    @IsTest static void recoverySweepReusesReservation() {
        configure();
        String key = waiting('TMDB',null);
        Test.startTest();
        new API_DispatchSweep().execute(null);
        Assert.areEqual(1,port.publications,'Recovered waiting work');
        Assert.areEqual('NOTIFIED',act(key,'renotify'),'Same reservation is eligible');
        Assert.areEqual(1,counter('Provider Monthly').Reserved_Count__c,'One provider hold');
        Assert.areEqual('DISPATCHING',act(key,'bind'),'Bind after missed notice');
        Assert.areEqual('IGNORED',act(key,'renotify'),'No further notice');
        Test.stopTest();
        Assert.areEqual(1,port.jobs,'One synthetic job');
    }

    @IsTest static void memberCannotConstructSender() {
        System.runAs(NexusTestDataFactory.actor('nxone')) {
            try {
                new API_SendJob(randomHex());
                Assert.fail('Member cannot enqueue a sender');
            } catch (API_QuotaService.QuotaException denied) {
                Assert.areEqual('Quota operation denied',denied.getMessage(),'Identity gate');
            }
        }
    }

    @IsTest static void forgedPublisherCannotPublish() {
        API_DispatchRuntime transport = new API_DispatchRuntime(new API_QuotaService.Permit());
        try {
            transport.notifyAfterCommit(randomHex());
            Assert.fail('A forged coordinator cannot publish');
        } catch (API_QuotaService.QuotaException denied) {
            Assert.areEqual('Invalid dispatch authority',denied.getMessage(),'Permit checked before access');
        }
    }

    @IsTest static void testBusBindsDuplicateNotificationsOnce() {
        configure();
        API_Request_Log__c root = admitted();
        String token = randomHex();
        String fingerprint = EncodingUtil.convertToHex(Crypto.generateDigest('SHA-256',Blob.valueOf(token)));
        insert new API_Cache__c(Cache_Key__c='dispatch:'+fingerprint,Request_Type__c='Other',
            Response_Data__c=JSON.serialize(new List<String>{root.Attempt_Key__c,'testBus','Queued'}),
            Expires_At__c=System.now().addMinutes(5));
        Test.startTest();
        for (Integer i = 0; i < 2; i++) {
            Database.SaveResult queued = EventBus.publish(new Nexus_Dispatch__e(Work_Reference__c=token));
            Assert.isTrue(queued.isSuccess(),'Test bus accepted synthetic notice');
            Test.getEventBus().deliver();
        }
        Test.stopTest();
        Assert.areEqual('Dispatching',[SELECT State__c FROM API_Request_Log__c WHERE Id=:root.Id].State__c,
            'Subscriber bound the reserved attempt');
        Assert.areEqual(1,port.jobs,'Duplicate did not enqueue twice');
        Assert.areEqual(1,counter('Provider Monthly').Reserved_Count__c,'No duplicate hold');
    }

    @IsTest static void consumedTicketCannotReenterEvenAfterFailure() {
        configure();
        System.runAs(NexusTestDataFactory.actor('nxone')) {
            API_CacheService.Admission ticket = new API_CacheService.Admission();
            ticket.member = UserInfo.getUserId();
            ticket.rows = new Map<Id,API_Request_Log__c>();
            API_CacheService.pendingAdmission = ticket;
            try {
                API_QuotaService.reserveInitial(ticket);
                Assert.fail('An empty group cannot reserve');
            } catch (API_QuotaService.QuotaException rejected) {
                Assert.isNull(API_CacheService.pendingAdmission,'Consumed before checking group size');
            }
            try {
                API_QuotaService.reserveInitial(ticket);
                Assert.fail('Consumed identity cannot reenter');
            } catch (API_ManagementService.InvalidException replay) {
                Assert.areEqual('INVALID_REFERENCE',replay.getMessage(),'Replay rejected before row access');
            }
        }
        Assert.areEqual(0,port.publications,'Rejected attempts publish nothing');
    }

    @IsTest static void sweepFindsUnboundReservationWithoutNotice() {
        configure();
        API_Request_Log__c root = admitted();
        Test.startTest();
        API_DispatchSweep.scan(System.now().addSeconds(60));
        Test.stopTest();
        Assert.areEqual(2,port.publications,'Initial notice and one recovery notice');
        Assert.areEqual(1,counter('Provider Monthly').Reserved_Count__c,'One hold');
        Assert.areEqual('Reserved',[SELECT State__c FROM API_Request_Log__c WHERE Id=:root.Id].State__c,
            'Recovery never treats publication as a send');
    }

    @IsTest static void isolatedPublisherPersistsOnlyOneWake() {
        API_QuotaService.RuntimePort publisher = API_QuotaService.runtime;
        configure();
        API_Request_Log__c root = admitted();
        Test.startTest();
        Assert.isTrue(publisher.notifyAfterCommit(root.Attempt_Key__c),'Real publisher on isolated bus');
        Assert.isTrue(publisher.notifyAfterCommit(root.Attempt_Key__c),'Recent wake is idempotent');
        Test.getEventBus().deliver();
        Test.stopTest();
        Assert.areEqual(1,[SELECT count() FROM API_Cache__c WHERE Cache_Key__c LIKE 'dispatch:%'],
            'One reference mapping');
        Assert.areEqual(1,port.jobs,'Subscriber resolved the reference and bound once');
        Assert.areEqual(0,counter('Provider Monthly').Request_Count__c,'Publication is not settlement');
    }

    /** Simulate worker authorization in a test job, with no sender or reconciliation binding. */
    private class DuplicateExecution implements Queueable {
        private String key;
        public DuplicateExecution(String value) { key = value; }
        public void execute(QueueableContext context) {
            API_QuotaService.fixtureOwner = UserInfo.getUserId();
            API_SendJob job = new API_SendJob(key);
            job.execute(context);
            job.execute(context);
        }
    }

    @IsTest static void duplicateStaleQueueableCannotSettle() {
        configure();
        String key = waiting('TMDB',null);
        dispatch(key);
        Test.startTest();
        System.enqueueJob(new DuplicateExecution(key));
        Test.stopTest();
        Assert.areEqual('Dispatching',[SELECT State__c FROM API_Request_Log__c WHERE Attempt_Key__c=:key].State__c,
            'A different Queueable cannot settle the bound attempt');
        Assert.areEqual(1,counter('Provider Monthly').Reserved_Count__c,'Keep the authoritative hold');
        Assert.areEqual(0,counter('Provider Monthly').Request_Count__c,'No send or charge');
        port.proof.delivery = 'Sent';
        port.proof.status = 400;
        Assert.areEqual('FAILED',act(key,'recover'),'Bound evidence settles once');
        Assert.areEqual('IGNORED',act(key,'recover'),'Repeat evidence is inert');
        Assert.areEqual(1,counter('Provider Monthly').Request_Count__c,'Only one debit');
    }

    @IsTest static void nativeBindingPreservesJobIdentity() {
        API_QuotaService.RuntimePort nativePort = API_QuotaService.runtime;
        configure();
        API_Request_Log__c root = admitted();
        port.nativePort = nativePort;
        Test.startTest();
        Savepoint beforeBind = Database.setSavepoint();
        try {
            Assert.areEqual('DISPATCHING',act(root.Attempt_Key__c,'bind'),'Eligible native enqueue');
            API_Request_Log__c bound = [SELECT Job_Key__c,Lease_Until__c FROM API_Request_Log__c WHERE Id=:root.Id];
            Assert.areEqual(18,bound.Job_Key__c.length(),'Canonical dispatch key');
            Id actualJob = Id.valueOf(bound.Job_Key__c);
            AsyncApexJob queued = [SELECT Id,JobType,ApexClass.Name FROM AsyncApexJob WHERE Id=:actualJob];
            Assert.areEqual('API_SendJob',queued.ApexClass.Name,'Bound intended job class');
            Assert.areEqual('Queueable',queued.JobType,'Bound native Queueable');
            Assert.areEqual(port.nativeKey,bound.Job_Key__c,'Exact native ID');
            Assert.areEqual('IGNORED',act(root.Attempt_Key__c,'bind'),'One job only');
            Assert.areEqual(1,port.jobs,'Duplicate did not enqueue');
        } finally {
            Database.rollback(beforeBind);
            Database.releaseSavepoint(beforeBind);
        }
        Test.stopTest();
        Assert.areEqual('Reserved',[SELECT State__c FROM API_Request_Log__c WHERE Id=:root.Id].State__c,'Rolled back');
    }

    @IsTest static void nativeRejectsMissingAndWaitingAttempts() {
        API_QuotaService.RuntimePort nativePort = API_QuotaService.runtime;
        configure();
        port.nativePort = nativePort;
        String key = waiting('TMDB',null);
        Test.startTest();
        Assert.areEqual('IGNORED',act(randomHex(),'bind'),'No durable row');
        Assert.areEqual('IGNORED',act(key,'bind'),'No reservation');
        Assert.areEqual(0,Limits.getQueueableJobs(),'No native enqueue');
        Test.stopTest();
        Assert.areEqual(0,port.jobs,'No transport call');
    }

    @IsTest static void nativeRejectsExpiredAndObsoleteGeneration() {
        API_QuotaService.RuntimePort nativePort = API_QuotaService.runtime;
        configure();
        port.nativePort = nativePort;
        String key = waiting('TMDB',NexusTestDataFactory.actor('nxone').Id);
        Test.startTest();
        Assert.areEqual('RESERVED',act(key,'reserve'),'Held');
        API_QuotaService.fixtureTime = System.now().addSeconds(310);
        Assert.areEqual('REPLACED',act(key,'bind'),'Expired reservation never binds');
        Assert.areEqual('IGNORED',act(key,'bind'),'Prior generation remains fenced');
        Assert.areEqual(0,Limits.getQueueableJobs(),'Neither path enqueued');
        Test.stopTest();
        Assert.areEqual(0,counter('User Daily').Reserved_Count__c,'Released expired hold');
        Assert.areEqual(0,port.jobs,'No job');
    }

    @IsTest static void failedPublishCallbackPreservesReservation() {
        API_QuotaService.RuntimePort publisher = API_QuotaService.runtime;
        configure();
        API_Request_Log__c root = admitted();
        Test.startTest();
        Assert.isTrue(publisher.notifyAfterCommit(root.Attempt_Key__c),'Accepted for publication');
        Test.getEventBus().fail();
        Test.stopTest();
        API_Cache__c mapping = [SELECT Response_Data__c FROM API_Cache__c WHERE Cache_Key__c LIKE 'dispatch:%' LIMIT 1];
        List<String> parts = (List<String>)JSON.deserialize(mapping.Response_Data__c,List<String>.class);
        Assert.areEqual('Failed',parts[2],'UUID-correlated publication failure');
        Assert.areEqual(root.Attempt_Key__c,parts[0],'Failure did not change association');
        Assert.areEqual(0,port.jobs,'No dispatch on callback');
        Assert.areEqual(1,counter('Provider Monthly').Reserved_Count__c,'Hold remains recoverable');
        Assert.areEqual('Reserved',[SELECT State__c FROM API_Request_Log__c WHERE Id=:root.Id].State__c,'No settlement');
    }

    @IsTest static void disabledTransportRejectsUnreservedPublication() {
        API_DispatchRuntime transport = (API_DispatchRuntime)API_QuotaService.runtime;
        configure();
        String key = waiting('TMDB',null);
        API_Request_Log__c row = [SELECT Id,State__c FROM API_Request_Log__c WHERE Attempt_Key__c=:key];
        Assert.isFalse(transport.authorized(row),'No sender is configured');
        Assert.isFalse(transport.publish(new List<String>{key}),'No held reservation');
        Assert.isFalse(transport.publish(new List<String>{randomHex()}),'No request');
        Assert.areEqual(0,[SELECT count() FROM API_Cache__c WHERE Cache_Key__c LIKE 'dispatch:%'],'No token minted');
    }

    @IsTest static void invalidAndExpiredNoticeCannotClaim() {
        configure();
        API_Request_Log__c root = admitted();
        String token = randomHex();
        String digest = EncodingUtil.convertToHex(Crypto.generateDigest('SHA-256',Blob.valueOf(token)));
        insert new API_Cache__c(Cache_Key__c='dispatch:'+digest,Request_Type__c='Other',
            Response_Data__c=JSON.serialize(new List<String>{root.Attempt_Key__c,'test','Queued'}),
            Expires_At__c=System.now().addSeconds(-2));
        API_DispatchRuntime.receive(new List<Nexus_Dispatch__e>{new Nexus_Dispatch__e(Work_Reference__c='invalid')});
        API_DispatchRuntime.receive(new List<Nexus_Dispatch__e>{new Nexus_Dispatch__e(Work_Reference__c=token)});
        Assert.areEqual(0,port.jobs,'Malformed and expired notices ignored');
        Assert.areEqual('Reserved',[SELECT State__c FROM API_Request_Log__c WHERE Id=:root.Id].State__c,'Hold untouched');
    }

    @IsTest static void lostNativeJobRemainsUnknownUntilProven() {
        API_QuotaService.RuntimePort transport = API_QuotaService.runtime;
        configure();
        API_Request_Log__c root = admitted();
        port.nativePort = transport;
        Test.startTest();
        Savepoint beforeBind = Database.setSavepoint();
        Assert.areEqual('DISPATCHING',act(root.Attempt_Key__c,'bind'),'Enqueue');
        API_Request_Log__c snapshot = [SELECT State__c,Job_Key__c,Attempt_Key__c FROM API_Request_Log__c WHERE Id=:root.Id];
        Assert.areEqual('Running',transport.inspect(snapshot).delivery,'Pending job is not a delivery outcome');
        Database.rollback(beforeBind);
        Database.releaseSavepoint(beforeBind);
        Assert.areEqual('Unknown',transport.inspect(snapshot).delivery,'A missing job is not proof of non-delivery');
        snapshot.State__c = 'Unknown';
        Assert.isNull(transport.inspect(snapshot),'Only independent evidence may resolve uncertainty');
        Test.stopTest();
        Assert.areEqual(1,counter('User Daily').Reserved_Count__c,'No inferred refund or charge');
    }

    @IsTest static void sweepQuarantinesAmbiguousJob() {
        configure();
        String key = waiting('TMDB',null);
        dispatch(key);
        port.proof.delivery = 'Unknown';
        Test.startTest();
        API_DispatchSweep.scan(System.now().addSeconds(60));
        API_DispatchSweep.scan(System.now().addSeconds(60));
        Test.stopTest();
        Assert.areEqual('Unknown',[SELECT State__c FROM API_Request_Log__c WHERE Attempt_Key__c=:key].State__c,
            'No blind reconciliation');
        Assert.areEqual(1,port.jobs,'No second job');
        Assert.areEqual(1,port.publications,'No redispatch');
        Assert.areEqual(1,counter('Provider Monthly').Reserved_Count__c,'Unknown retains hold');
    }

    @IsTest static void wrongObjectIdCannotBind() {
        try {
            API_DispatchRuntime.jobKey(UserInfo.getUserId());
            Assert.fail('A non-job identifier cannot be normalized into a job');
        } catch (API_QuotaService.QuotaException expected) {
            Assert.areEqual('Expected an AsyncApexJob ID',expected.getMessage(),'Reject foreign object type');
        }
    }

    @IsTest static void permanentValidationFailureIsNotAnAuthPause() {
        configure();
        String key = waiting('TMDB',null);
        Test.startTest();
        dispatch(key);
        port.proof.delivery = 'Sent';
        port.proof.status = 400;
        Assert.areEqual('FAILED',act(key,'recover'),'Permanent validation failure');
        Assert.areEqual('Closed',counter('Operation Circuit').Circuit_State__c,'No authentication pause');
        Assert.areEqual('IGNORED',act(key,'retry'),'No automatic replay');
        Assert.areEqual(1,counter('Provider Monthly').Request_Count__c,'One debit');
        Test.stopTest();
    }
}
