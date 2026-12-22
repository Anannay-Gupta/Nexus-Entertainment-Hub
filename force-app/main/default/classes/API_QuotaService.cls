/** Internal, single-attempt transaction coordinator. No member or remote entry point.
 * Dispatch and evidence come from a trusted runtime binding, never from a request payload.
 */
public without sharing class API_QuotaService {
    private static final Permit INTERNAL = new Permit();
    // Each transaction constructs its own transport. Provider adapters remain unbound.
    @TestVisible private static RuntimePort runtime = new API_DispatchRuntime(INTERNAL);
    @TestVisible private static Id fixtureOwner;
    @TestVisible private static Datetime fixtureTime;
    @TestVisible private static Map<String,API_Provider_Config__mdt> policies = API_Provider_Config__mdt.getAll();
    private static final Map<String,Integer> CAPS = new Map<String,Integer>{
        'TMDB'=>5000,'RAWG'=>16000,'AniList'=>5000,'Kitsu'=>5000,'MangaDex'=>5000};
    private API_Request_Log__c root;
    private API_Request_Log__c work;
    private API_Provider_Config__mdt policy;
    private Datetime instant;
    private Id steward;
    private String verifiedHit;

    @TestVisible private static Datetime afterLockTime;
    public enum Delivery { UNSENT, SUCCESS, RETRYABLE, AUTH_FAILURE, PERMANENT }
    public class QuotaException extends Exception {}
    public class Permit {}
    public static Boolean valid(Permit candidate) {
        return candidate === INTERNAL;
    }

    /** The runtime must verify current worker/job authority, not trust event fields.
     * notification and enqueue must participate in the same transaction as the state write.
     */
    public interface RuntimePort {
        Boolean authorized(API_Request_Log__c root);
        Boolean notifyAfterCommit(String attemptKey);
        String enqueue(String attemptKey);
        Evidence inspect(API_Request_Log__c attempt);
    }
    public class Evidence {
        public String job;
        public String delivery; // Sent, Unsent, Unknown or Running
        public Integer status;
        public Datetime sentAt;
        public Datetime retryAfter;
        public String auditRef;
        public String resultKey;
    }
    private static void require(Boolean ok) {
        if (ok != true) {
            throw new QuotaException('Quota operation denied');
        }
    }

    /** A configured route alone must never admit orphaned work. */
    public static Boolean available(String provider) {
        API_Provider_Config__mdt p = policies.get(provider);
        return runtime != null && (!(runtime instanceof API_DispatchRuntime) || API_DispatchRuntime.ready())
            && p != null && CAPS.containsKey(provider) && provider.equals(p.Provider__c)
            && p.Enabled__c && p.Daily_Budget__c == null && p.Monthly_Budget__c > 0 && p.Monthly_Budget__c <= CAPS.get(provider)
            && p.Window_Seconds__c > 0 && p.Requests_Per_Window__c > 0
            && p.Billing_Window_Rule__c == 'UTC_CALENDAR_MONTH' && p.Billing_Timezone__c == 'UTC'
            && p.Circuit_Threshold__c > 0 && p.Circuit_Cooldown_Seconds__c > 0
            && p.Retry_Limit__c >= 0 && p.Retry_Limit__c <= 2;
    }

    public static Id requireWorker() { return worker(); }

    private static Id worker() {
        if (Test.isRunningTest() && fixtureOwner != null) {
            return fixtureOwner;
        }
        List<PermissionSetAssignment> grants = [SELECT AssigneeId,Assignee.Profile.UserLicense.Name FROM PermissionSetAssignment
            WHERE PermissionSet.Name = 'Nexus_Integration_Worker' AND PermissionSetGroupId = null
            AND IsActive = true AND Assignee.IsActive = true WITH SYSTEM_MODE LIMIT 2];
        require(grants.size() == 1 && grants[0].AssigneeId == UserInfo.getUserId() &&
            grants[0].Assignee.Profile.UserLicense.Name == 'Salesforce Integration' &&
            !FeatureManagement.checkPermission('Nexus_Access') &&
            !FeatureManagement.checkPermission('Nexus_Manage_Configuration') &&
            !FeatureManagement.checkPermission('Nexus_Manage_Catalogue') &&
            !FeatureManagement.checkPermission('Nexus_Moderate_Content') &&
            FeatureManagement.checkPermission('Nexus_Integration_Persist_Catalogue'));
        return grants[0].AssigneeId;
    }

    /** One unit of work per transaction. Let lock contention escape for a fresh transaction. */
    public static String process(String attemptKey, String action) {
        require(runtime != null && String.isNotBlank(attemptKey) &&
            new Set<String>{'reserve','renotify','bind','recover','retry'}.contains(action));
        API_QuotaService service = new API_QuotaService();
        service.steward = worker();
        Savepoint point = Database.setSavepoint();
        try {
            String result = service.applyAction(attemptKey,action);
            if (new Set<String>{'USER_LIMIT','PROVIDER_LIMIT','PACED','CIRCUIT_OPEN',
                    'WINDOW_CHANGED','WORK_EXPIRED'}.contains(result)) {
                Database.rollback(point);
            }
            return result;
        } catch (Exception problem) {
            Database.rollback(point);
            throw problem;
        } finally {
            Database.releaseSavepoint(point);
        }
    }

    /** Read-only last check in the separate sender transaction. No lock or DML over HTTP.
     * The transport supplies the actual Queueable context and verifies its principal.
     */
    public static Boolean maySend(String key, QueueableContext context) {
        if (runtime == null || context == null || !System.isQueueable() || Limits.getDmlStatements() != 0) {
            return false;
        }
        Id actor = worker();
        Id job = context.getJobId();
        List<AsyncApexJob> jobs = [SELECT Id FROM AsyncApexJob WHERE Id = :job AND CreatedById = :actor
            AND ApexClass.Name = 'API_SendJob' AND JobType = 'Queueable' AND Status = 'Processing' WITH SYSTEM_MODE LIMIT 1];
        return !jobs.isEmpty() && eligible(key,API_DispatchRuntime.jobKey(job),actor);
    }

    @TestVisible private static Boolean eligible(String key, String job, Id actor) {
        List<API_Request_Log__c> rows = [SELECT Id,Provider__c,Request_Type__c,Initiated_By__c,Attempt_Number__c,
            Logical_Request_Key__c,Attempt_Key__c,Lease_Until__c,Provider_Month_Key__c,User_Day_Key__c,
            User_Month_Key__c,Job_Key__c FROM API_Request_Log__c WHERE OwnerId = :actor AND Attempt_Key__c = :key
            AND State__c = 'Dispatching' WITH SYSTEM_MODE LIMIT 1];
        if (rows.isEmpty() || !job.equals(rows[0].Job_Key__c)) { return false; }
        API_Request_Log__c attempt = rows[0];
        String logical = attempt.Logical_Request_Key__c;
        List<API_Request_Log__c> active = [SELECT Id,OwnerId,Initiated_By__c,Provider__c,Request_Type__c,
            Logical_Request_Key__c,In_Flight_Key__c,Request_Parameters__c,Work_Expires_At__c,Outcome__c
            FROM API_Request_Log__c WHERE OwnerId = :actor AND Logical_Request_Key__c = :logical
            AND Attempt_Number__c = 1 AND In_Flight_Key__c != null WITH SYSTEM_MODE LIMIT 2];
        if (active.size() != 1) { return false; }
        API_QuotaService gate = new API_QuotaService();
        gate.root = active[0];
        gate.steward = actor;
        gate.instant = System.now();
        gate.policy = policies.get(attempt.Provider__c);
        return gate.root.Provider__c == attempt.Provider__c && gate.root.Request_Type__c == attempt.Request_Type__c &&
            gate.root.Initiated_By__c == attempt.Initiated_By__c && gate.root.Outcome__c == 'Pending' &&
            gate.root.Work_Expires_At__c > gate.instant && attempt.Lease_Until__c > gate.instant &&
            gate.allowed() && gate.cachedResult() == null &&
            API_QuotaLedger.held(INTERNAL,attempt,actor,gate.instant);
    }

    /** Only discovery can supply a live ticket. Its outer savepoint covers all writes. */
    public static Map<String,String> reserveInitial(API_CacheService.Admission ticket) {
        NexusAccessService.requireCurrentMember();
        Map<Id,API_Request_Log__c> fresh = API_CacheService.consume(INTERNAL,ticket);
        require(!fresh.isEmpty() && fresh.size() <= 5);
        Set<Id> ids = fresh.keySet();
        Map<String,Id> ordered = new Map<String,Id>();
        for (API_Request_Log__c seed : fresh.values()) {
            ordered.put(seed.Provider__c + '/' + seed.Request_Type__c + '/' + seed.In_Flight_Key__c,seed.Id);
        }
        List<String> keys = new List<String>(ordered.keySet());
        keys.sort();
        require(keys.size() == ids.size());
        // Newly inserted roots are already write-locked by this transaction.
        Map<Id,API_Request_Log__c> locked = new Map<Id,API_Request_Log__c>([
            SELECT Id,OwnerId,Initiated_By__c,Provider__c,Request_Type__c,Logical_Request_Key__c,
                Attempt_Key__c,Attempt_Number__c,In_Flight_Key__c,State__c,Outcome__c,Requested_At__c,
                Request_Parameters__c,Work_Expires_At__c,Reserved_At__c,Lease_Until__c,Job_Key__c,
                Provider_Month_Key__c,User_Day_Key__c,User_Month_Key__c,Retry_Due_At__c,Sent_At__c,
                Settled_At__c,Result_Key__c FROM API_Request_Log__c WHERE Id IN :ids
                WITH SYSTEM_MODE LIMIT 5 FOR UPDATE]);
        require(locked.size() == ids.size());
        List<API_Request_Log__c> roots = new List<API_Request_Log__c>();
        for (String key : keys) {
            Id recordId = ordered.get(key);
            API_Request_Log__c row = locked.get(recordId);
            API_Request_Log__c seed = fresh.get(recordId);
            require(row.OwnerId == seed.OwnerId && row.Initiated_By__c == UserInfo.getUserId() &&
                row.Attempt_Number__c == 1 && row.Attempt_Key__c.equals(seed.Logical_Request_Key__c + '-1-1') &&
                row.Logical_Request_Key__c.equals(seed.Logical_Request_Key__c) &&
                row.In_Flight_Key__c.equals(seed.In_Flight_Key__c) && row.State__c == 'Waiting' &&
                row.Outcome__c == 'Pending' && row.Job_Key__c == null && row.Reserved_At__c == null &&
                row.Lease_Until__c == null && row.Retry_Due_At__c == null && row.Sent_At__c == null &&
                row.Settled_At__c == null && row.Result_Key__c == null && row.User_Day_Key__c == null &&
                row.User_Month_Key__c == null && row.Provider_Month_Key__c == null &&
                available(row.Provider__c) && API_CacheService.validRoute(INTERNAL,row));
            roots.add(row);
        }
        return planInitial(roots);
    }

    private static Map<String,String> planInitial(List<API_Request_Log__c> roots) {
        List<API_QuotaLedger> plans = API_QuotaLedger.initialLocks(INTERNAL,roots,policies);
        NexusAccessService.requireCurrentMember();
        Map<String,String> result = new Map<String,String>();
        List<String> notices = new List<String>();
        Id owner = roots[0].OwnerId;
        Set<String> digests = new Set<String>();
        for (API_Request_Log__c row : roots) { digests.add(row.In_Flight_Key__c); }
        Map<String,API_Cache__c> pages = new Map<String,API_Cache__c>();
        for (API_Cache__c page : [SELECT Cache_Key__c,Provider__c,Request_Type__c,Expires_At__c,
            Response_Data__c FROM API_Cache__c WHERE Cache_Key__c IN :digests AND OwnerId = :owner
            WITH SYSTEM_MODE LIMIT 5]) {
            pages.put(page.Cache_Key__c,page);
        }
        for (Integer i = 0; i < roots.size(); i++) {
            API_Request_Log__c row = roots[i];
            String digest = row.In_Flight_Key__c;
            require(available(row.Provider__c) && runtime.authorized(row) && API_CacheService.validRoute(INTERNAL,row));
            Boolean hit = API_CacheService.checkedResult(INTERNAL,row,pages.get(digest)) != null;
            String decision = hit ? 'CACHE_HIT' : plans[i].reserve(System.now());
            if (decision == 'RESERVED') {
                notices.add(row.Attempt_Key__c);
            } else {
                require(decision != 'WINDOW_CHANGED' && decision != 'WORK_EXPIRED');
                row.State__c = 'Released';
                row.Outcome__c = 'Failed';
                row.Release_Reason__c = hit ? 'Cache Hit' : 'Cancelled';
                row.Request_Parameters__c = null;
                row.In_Flight_Key__c = null;
                if (decision == 'PACED') { decision = 'PROVIDER_LIMIT'; }
            }
            result.put(digest,decision);
        }
        API_QuotaLedger.flushInitial(INTERNAL,plans);
        update as system roots;
        for (API_Request_Log__c row : roots) {
            require(row.Work_Expires_At__c > System.now() &&
                (row.State__c != 'Reserved' || row.Lease_Until__c > System.now()));
        }
        if (runtime instanceof API_DispatchRuntime) {
            require(((API_DispatchRuntime)runtime).publish(notices));
        } else {
            for (String key : notices) { require(runtime.notifyAfterCommit(key)); }
        }
        return result;
    }

    private String applyAction(String attemptKey, String action) {
        List<API_Request_Log__c> refs = [SELECT Logical_Request_Key__c FROM API_Request_Log__c
            WHERE Attempt_Key__c = :attemptKey AND OwnerId = :steward WITH SYSTEM_MODE LIMIT 1];
        if (refs.isEmpty()) { return 'IGNORED'; }
        String logical = refs[0].Logical_Request_Key__c;
        // Lock the current first generation before any child or usage key.
        List<API_Request_Log__c> roots = [SELECT Id,OwnerId,Initiated_By__c,Provider__c,Request_Type__c,
            Logical_Request_Key__c,In_Flight_Key__c,Attempt_Number__c,Attempt_Key__c,State__c,Outcome__c,
            Retry_Due_At__c,Work_Expires_At__c,Request_Parameters__c,Requested_At__c,Job_Key__c,
            Provider_Month_Key__c,User_Day_Key__c,User_Month_Key__c,Reserved_At__c,Lease_Until__c
            FROM API_Request_Log__c WHERE Logical_Request_Key__c = :logical AND OwnerId = :steward
            AND Attempt_Number__c = 1 AND In_Flight_Key__c != null WITH SYSTEM_MODE LIMIT 2 FOR UPDATE];
        if (roots.isEmpty()) { return 'IGNORED'; }
        require(roots.size() == 1);
        root = roots[0];
        if (root.Attempt_Key__c.equals(attemptKey)) {
            // Preserve a separate pre-transition snapshot for digest transfer.
            work = root.clone(true,false,false,false);
        } else {
            List<API_Request_Log__c> attempts = [SELECT Id,OwnerId,Initiated_By__c,Provider__c,Request_Type__c,
                Logical_Request_Key__c,Attempt_Key__c,Attempt_Number__c,State__c,Outcome__c,Job_Key__c,
                Provider_Month_Key__c,User_Day_Key__c,User_Month_Key__c,Reserved_At__c,Lease_Until__c,
                Work_Expires_At__c,Requested_At__c FROM API_Request_Log__c
                WHERE Attempt_Key__c = :attemptKey AND OwnerId = :steward WITH SYSTEM_MODE LIMIT 1 FOR UPDATE];
            require(attempts.size() == 1);
            work = attempts[0];
        }
        require(work.Logical_Request_Key__c == logical && work.Provider__c == root.Provider__c &&
            work.Request_Type__c == root.Request_Type__c && work.Initiated_By__c == root.Initiated_By__c);
        instant = fixtureTime ?? System.now();
        policy = policies.get(root.Provider__c);
        if (!attemptKey.equals(work.Attempt_Key__c) || work.State__c == 'Released') { return 'IGNORED'; }
        if (work.State__c == 'Settled') {
            if (action != 'retry' || root.Retry_Due_At__c == null || root.Retry_Due_At__c > instant) {
                return 'IGNORED';
            }
            return retry();
        }
        if (work.State__c == 'Waiting') {
            if (work.Work_Expires_At__c <= instant) { return release('Expired',false); }
            return action == 'reserve' ? reserve() : 'IGNORED';
        }
        if (action == 'reserve' || action == 'retry') { return 'IGNORED'; }
        API_QuotaLedger ledger = new API_QuotaLedger(INTERNAL,work,policy,instant,false);
        refreshLocked(ledger);
        ledger.verifySlot();
        if (work.State__c == 'Reserved') {
            return reserved(ledger,action);
        }
        return action == 'recover' ? recover(ledger) : 'IGNORED';
    }

    private Datetime lockedNow() {
        return afterLockTime ?? (fixtureTime ?? System.now());
    }

    /** Compare root and attempt with their locked preimages before changing any accounting. */
    private void refreshLocked(API_QuotaLedger ledger) {
        Set<Id> ids = new Set<Id>{root.Id};
        if (work.Id != null) { ids.add(work.Id); }
        Map<Id,API_Request_Log__c> locked = new Map<Id,API_Request_Log__c>([
            SELECT Id,State__c,Outcome__c,In_Flight_Key__c,Attempt_Key__c,Attempt_Number__c,Job_Key__c,
                Logical_Request_Key__c,Work_Expires_At__c,Lease_Until__c,Provider_Month_Key__c,
                User_Day_Key__c,User_Month_Key__c,Provider__c,Request_Type__c,Initiated_By__c,Retry_Due_At__c
            FROM API_Request_Log__c WHERE Id IN :ids AND OwnerId = :steward WITH SYSTEM_MODE LIMIT 2]);
        require(locked.size() == ids.size());
        API_Request_Log__c active = locked.get(root.Id);
        require(root.In_Flight_Key__c.equals(active.In_Flight_Key__c) && active.State__c == root.State__c &&
            active.Outcome__c == root.Outcome__c && active.Retry_Due_At__c == root.Retry_Due_At__c &&
            active.Work_Expires_At__c == root.Work_Expires_At__c && active.Initiated_By__c == root.Initiated_By__c);
        if (work.Id != null) {
            API_Request_Log__c row = locked.get(work.Id);
            require(work.Attempt_Key__c.equals(row.Attempt_Key__c) && row.State__c == work.State__c &&
                row.Outcome__c == work.Outcome__c && row.Job_Key__c == work.Job_Key__c &&
                row.Attempt_Number__c == work.Attempt_Number__c && row.Logical_Request_Key__c == root.Logical_Request_Key__c &&
                row.Provider__c == root.Provider__c && row.Request_Type__c == root.Request_Type__c &&
                row.Work_Expires_At__c == work.Work_Expires_At__c && row.Lease_Until__c == work.Lease_Until__c &&
                row.Provider_Month_Key__c == work.Provider_Month_Key__c && row.User_Day_Key__c == work.User_Day_Key__c &&
                row.User_Month_Key__c == work.User_Month_Key__c);
        }
        instant = lockedNow();
        ledger.refresh(instant);
        instant = lockedNow();
    }

    // The direct set must still grant the custom permission. No profile/role-name fallback.
    private Boolean activeInitiator() {
        Id actor = root.Initiated_By__c;
        if (actor == null) { return true; }
        List<PermissionSetAssignment> direct = [SELECT PermissionSetId FROM PermissionSetAssignment
            WHERE AssigneeId = :actor AND PermissionSet.Name = 'Nexus_User' AND IsActive = true
            AND PermissionSetGroupId = null AND Assignee.IsActive = true WITH SYSTEM_MODE LIMIT 1];
        if (direct.isEmpty()) { return false; }
        Id grantId = direct[0].PermissionSetId;
        return [SELECT count() FROM SetupEntityAccess WHERE ParentId = :grantId AND SetupEntityId IN
            (SELECT Id FROM CustomPermission WHERE DeveloperName = 'Nexus_Access' AND NamespacePrefix = null)
            WITH SYSTEM_MODE] > 0;
    }

    private Boolean allowed() {
        return available(root.Provider__c) && (Boolean)policy.get('Allow_' + root.Request_Type__c + '__c')
            && runtime.authorized(root) && activeInitiator();
    }

    private String cachedResult() {
        String digest = root.In_Flight_Key__c;
        List<API_Cache__c> hits = [SELECT Response_Data__c,Cache_Key__c,Expires_At__c,Provider__c,Request_Type__c FROM API_Cache__c WHERE Cache_Key__c = :digest
            AND OwnerId = :steward AND Provider__c = :root.Provider__c AND Request_Type__c = :root.Request_Type__c
            AND Expires_At__c > :instant WITH SYSTEM_MODE LIMIT 1];
        return hits.isEmpty() ? null : API_CacheService.checkedResult(INTERNAL,root,hits[0]);
    }

    // A cache writer could have replaced the row while accounting was rolled back.
    // Lock only on the release path, never on the read-only sender path.
    private String confirmHit() {
        String digest = root.In_Flight_Key__c;
        List<API_Cache__c> hits = [SELECT Response_Data__c,Cache_Key__c,Expires_At__c,Provider__c,Request_Type__c
            FROM API_Cache__c WHERE Cache_Key__c = :digest AND OwnerId = :steward
            WITH SYSTEM_MODE LIMIT 1 FOR UPDATE];
        require(verifiedHit != null && !hits.isEmpty() &&
            verifiedHit.equals(API_CacheService.checkedResult(INTERNAL,root,hits[0])) && allowed());
        return verifiedHit;
    }

    private String reserve() {
        if (!available(root.Provider__c)) { return work.Id == null ? closeRoot('Failed',null) : release('Access Revoked',false); }
        require(work.Provider_Month_Key__c == null && work.User_Day_Key__c == null && work.User_Month_Key__c == null);
        Savepoint beforeBuckets = Database.setSavepoint();
        String outcome;
        try {
            API_QuotaLedger ledger = new API_QuotaLedger(INTERNAL,work,policy,instant,true);
            refreshLocked(ledger);
            if (root.Work_Expires_At__c <= instant) { return 'WORK_EXPIRED'; }
            Boolean authorized = allowed();
            verifiedHit = authorized ? cachedResult() : null;
            if (!authorized || verifiedHit != null) {
                Database.rollback(beforeBuckets);
                if (work.Id == null) { return closeRoot(authorized ? 'Ready' : 'Failed',authorized ? confirmHit() : null); }
                return release(authorized ? 'Cache Hit' : 'Access Revoked',false);
            }
            outcome = ledger.reserve(lockedNow());
        } finally {
            Database.releaseSavepoint(beforeBuckets);
        }
        if (outcome != 'RESERVED') { return outcome; }
        if (work.Id == null) {
            insert as system work;
            root.Retry_Due_At__c = null;
            update as system root;
        } else {
            update as system work;
        }
        require(work.Lease_Until__c > lockedNow() && work.Work_Expires_At__c > lockedNow());
        require(runtime.notifyAfterCommit(work.Attempt_Key__c));
        return outcome;
    }

    private String reserved(API_QuotaLedger ledger, String action) {
        String reason;
        if (work.Work_Expires_At__c <= instant || work.Lease_Until__c <= instant) { reason = 'Expired'; }
        else if (!ledger.current(instant)) { reason = 'Window Changed'; }
        else if (!allowed()) { reason = 'Access Revoked'; }
        else {
            verifiedHit = cachedResult();
            if (verifiedHit != null) { reason = 'Cache Hit'; }
        }
        if (reason != null) {
            ledger.finish(Delivery.UNSENT,null);
            return release(reason,reason == 'Expired' || reason == 'Window Changed');
        }
        require(work.Lease_Until__c > lockedNow() && work.Work_Expires_At__c > lockedNow() &&
            ledger.current(lockedNow()));
        if (action == 'renotify') {
            require(runtime.notifyAfterCommit(work.Attempt_Key__c));
            return 'NOTIFIED';
        }
        if (action != 'bind') { return 'IGNORED'; }
        work.Job_Key__c = runtime.enqueue(work.Attempt_Key__c);
        require(String.isNotBlank(work.Job_Key__c));
        work.State__c = 'Dispatching';
        update as system work;
        return 'DISPATCHING';
    }

    private API_Request_Log__c nextAttempt(Integer ordinal) {
        Integer generation = [SELECT count() FROM API_Request_Log__c WHERE OwnerId = :steward
            AND Logical_Request_Key__c = :root.Logical_Request_Key__c AND Attempt_Number__c = :ordinal WITH SYSTEM_MODE] + 1;
        return new API_Request_Log__c(OwnerId=steward,Initiated_By__c=root.Initiated_By__c,
            Logical_Request_Key__c=root.Logical_Request_Key__c,Provider__c=root.Provider__c,
            Request_Type__c=root.Request_Type__c,Attempt_Number__c=ordinal,
            Attempt_Key__c=root.Logical_Request_Key__c + '-' + ordinal + '-' + generation,
            Requested_At__c=instant,Work_Expires_At__c=root.Work_Expires_At__c,Outcome__c='Pending');
    }

    private String retry() {
        Integer ordinal = work.Attempt_Number__c.intValue();
        Integer sent = [SELECT count() FROM API_Request_Log__c WHERE OwnerId = :steward
            AND Logical_Request_Key__c = :root.Logical_Request_Key__c AND State__c = 'Settled' WITH SYSTEM_MODE];
        if (sent != ordinal || root.Outcome__c != 'Pending') { return 'IGNORED'; }
        if (ordinal > policy.Retry_Limit__c || root.Work_Expires_At__c <= instant) {
            return closeRoot('Failed',null);
        }
        work = nextAttempt(ordinal + 1);
        return reserve();
    }

    private String recover(API_QuotaLedger ledger) {
        Evidence proof = runtime.inspect(work);
        if (proof == null || !work.Job_Key__c.equals(proof.job) || proof.delivery == 'Running') { return 'IGNORED'; }
        if (proof.delivery == 'Unknown') {
            if (work.State__c == 'Unknown') { return 'IGNORED'; }
            work.State__c = 'Unknown';
            work.Outcome__c = 'Unknown';
            update as system work;
            if (work.Id != root.Id) {
                update as system new API_Request_Log__c(Id=root.Id,Outcome__c='Unknown');
            }
            return 'UNKNOWN';
        }
        require(proof.delivery == 'Sent' || proof.delivery == 'Unsent');
        Boolean reconcile = work.State__c == 'Unknown';
        if (reconcile) {
            require(String.isNotBlank(proof.auditRef) && Pattern.matches('[A-Za-z0-9_-]{1,120}',proof.auditRef));
            work.Resolution__c = proof.delivery;
            work.Resolved_By__c = UserInfo.getUserId();
            work.Resolved_At__c = instant;
            work.Evidence_Ref__c = proof.auditRef;
        }
        if (proof.delivery == 'Unsent') {
            ledger.finish(Delivery.UNSENT,null);
            return release(reconcile ? 'Reconciled Unsent' : 'Confirmed Unsent',true);
        }
        require(reconcile || proof.sentAt != null);
        Boolean temporary = new Set<Integer>{429,500,502,503,504}.contains(proof.status);
        Boolean success = proof.status >= 200 && proof.status < 300;
        Delivery disposition = success ? Delivery.SUCCESS : (temporary ? Delivery.RETRYABLE : Delivery.PERMANENT);
        if (proof.status == 401 || proof.status == 403) { disposition = Delivery.AUTH_FAILURE; }
        Datetime next = ledger.finish(disposition,proof.retryAfter);
        work.State__c = 'Settled';
        work.Settled_At__c = instant;
        work.Sent_At__c = proof.sentAt;
        work.HTTP_Status__c = proof.status;
        work.Outcome__c = 'Failed';
        update as system work;
        // Publication cannot undo a confirmed debit or trigger a second send.
        Boolean canContinue;
        try {
            canContinue = allowed();
            if (canContinue && success && String.isNotBlank(proof.resultKey) && proof.resultKey.equals(cachedResult())) {
                return closeRoot('Ready',proof.resultKey);
            }
        } catch (Exception publicationFailure) {
            return closeRoot('Failed',null);
        }
        if (temporary && work.Attempt_Number__c <= policy.Retry_Limit__c && canContinue) {
            Integer jitter = Math.abs(Math.mod(Crypto.getRandomInteger(),4));
            Datetime due = instant.addSeconds((work.Attempt_Number__c == 1 ? 5 : 10) + jitter);
            if (next > due) { due = next; }
            if (due < root.Work_Expires_At__c) {
                update as system new API_Request_Log__c(Id=root.Id,Retry_Due_At__c=due,Outcome__c='Pending');
                return 'BACKOFF';
            }
        }
        return closeRoot('Failed',null);
    }

    private String closeRoot(String outcome, String resultKey) {
        update as system new API_Request_Log__c(Id=root.Id,Outcome__c=outcome,In_Flight_Key__c=null,
            Request_Parameters__c=null,Retry_Due_At__c=null,Result_Key__c=resultKey);
        return outcome.toUpperCase();
    }

    /** Fence the old generation and transfer the unique claim atomically. */
    private String release(String reason, Boolean replaceUnsent) {
        Boolean first = work.Id == root.Id;
        work.State__c = 'Released';
        work.Release_Reason__c = reason;
        String cached = reason == 'Cache Hit' ? confirmHit() : null;
        work.Outcome__c = cached == null ? 'Failed' : 'Ready';
        work.Result_Key__c = cached;
        work.In_Flight_Key__c = null;
        work.Request_Parameters__c = null;
        update as system work;
        if (replaceUnsent && instant < root.Work_Expires_At__c && allowed()) {
            API_Request_Log__c successor = nextAttempt(work.Attempt_Number__c.intValue());
            successor.State__c = 'Waiting';
            if (first) {
                successor.In_Flight_Key__c = root.In_Flight_Key__c;
                successor.Request_Parameters__c = root.Request_Parameters__c;
            } else {
                update as system new API_Request_Log__c(Id=root.Id,Outcome__c='Pending',Retry_Due_At__c=null);
            }
            insert as system successor;
            return 'REPLACED';
        }
        if (!first) { closeRoot(cached == null ? 'Failed' : 'Ready',cached); }
        return 'RELEASED';
    }
}
