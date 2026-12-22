/** Internal transport. All privileged instance operations require the coordinator's private permit. */
public without sharing class API_DispatchRuntime implements API_QuotaService.RuntimePort {
    private API_QuotaService.Permit permit;
    private static API_QuotaService.Evidence currentProof;
    @TestVisible private static Sender sender;
    @TestVisible private static Reconciliation auditSource;

    public API_DispatchRuntime(API_QuotaService.Permit authority) {
        permit = authority;
    }

    private void guard() {
        if (!API_QuotaService.valid(permit)) {
            throw new API_QuotaService.QuotaException('Invalid dispatch authority');
        }
    }

    public static Boolean ready() { return sender != null; }

    /** Only server-reviewed routes with a bound sender may admit work. */
    public Boolean authorized(API_Request_Log__c root) {
        guard();
        return sender != null && API_CacheService.validRoute(permit,root) && sender.permitted(root);
    }

    /** No provider implementation or client-supplied factory in this phase. */
    public interface Sender {
        Boolean permitted(API_Request_Log__c root);
        API_QuotaService.Evidence send(String attemptKey);
    }

    /** Only a trusted local audit source can resolve uncertainty. No action accepts client evidence. */
    public interface Reconciliation {
        API_QuotaService.Evidence confirmed(String attemptKey, String jobKey);
    }

    private static String fingerprint(String token) {
        return 'dispatch:' + EncodingUtil.convertToHex(Crypto.generateDigest('SHA-256',Blob.valueOf(token)));
    }

    public Boolean notifyAfterCommit(String key) {
        guard();
        // Caller holds the root lock. One marker per generation bounds duplicate wake-ups.
        Id actor = API_QuotaService.requireWorker();
        String markerKey = 'wake:' + fingerprint(key);
        List<API_Cache__c> existing = [SELECT Id,Expires_At__c FROM API_Cache__c
            WHERE OwnerId = :actor AND Request_Type__c = 'Other' AND Cache_Key__c = :markerKey
            WITH SYSTEM_MODE LIMIT 1 FOR UPDATE];
        if (!existing.isEmpty() && existing[0].Expires_At__c > System.now()) { return true; }
        API_Cache__c marker = new API_Cache__c(OwnerId=actor,Cache_Key__c=markerKey,
            Request_Type__c='Other',Response_Data__c='wake',Expires_At__c=System.now().addSeconds(30));
        if (!existing.isEmpty()) { marker.Id = existing[0].Id; }
        upsert as system marker;
        return publish(new List<String>{key});
    }

    /** Publish After Commit is mandatory on the event definition. */
    public Boolean publish(List<String> keys) {
        guard();
        if (keys.isEmpty()) { return true; }
        if (keys.size() > 5) { return false; }
        List<API_Cache__c> mappings = new List<API_Cache__c>();
        List<Nexus_Dispatch__e> events = new List<Nexus_Dispatch__e>();
        Map<String,String> correlations = new Map<String,String>();
        Set<String> expected = new Set<String>(keys);
        for (API_Request_Log__c row : [SELECT OwnerId,Attempt_Key__c,Lease_Until__c,Work_Expires_At__c
            FROM API_Request_Log__c WHERE Attempt_Key__c IN :expected AND State__c = 'Reserved'
            AND Job_Key__c = null WITH SYSTEM_MODE LIMIT 5]) {
            if (row.Lease_Until__c <= System.now() || row.Work_Expires_At__c <= System.now()) { return false; }
            String token = EncodingUtil.convertToHex(Crypto.generateAesKey(256));
            Nexus_Dispatch__e notice = (Nexus_Dispatch__e)Nexus_Dispatch__e.SObjectType.newSObject(null,true);
            notice.Work_Reference__c = token;
            String lookupKey = fingerprint(token);
            correlations.put(notice.EventUuid,lookupKey);
            mappings.add(new API_Cache__c(OwnerId=row.OwnerId,Cache_Key__c=lookupKey,Request_Type__c='Other',
                Response_Data__c=JSON.serialize(new List<String>{row.Attempt_Key__c,notice.EventUuid,'Queued'}),
                Expires_At__c=row.Work_Expires_At__c.addDays(1)));
            events.add(notice);
        }
        if (events.size() != keys.size() || correlations.size() != events.size()) { return false; }
        insert as system mappings;
        List<Database.SaveResult> results = EventBus.publish(events,new PublishFailure(correlations));
        for (Database.SaveResult item : results) {
            if (!item.isSuccess()) { return false; }
        }
        return results.size() == events.size();
    }

    /** A callback may record publication failure only. Recovery always reads the durable attempt. */
    private without sharing class PublishFailure implements EventBus.EventPublishFailureCallback {
        private Map<String,String> refs;
        public PublishFailure(Map<String,String> correlations) { refs = correlations; }
        public void onFailure(EventBus.FailureResult result) {
            Set<String> failed = new Set<String>(result.getEventUuids());
            Set<String> keys = new Set<String>();
            for (String uuid : failed) { if (refs.containsKey(uuid)) { keys.add(refs.get(uuid)); } }
            List<API_Cache__c> updates = new List<API_Cache__c>();
            for (API_Cache__c row : [SELECT Cache_Key__c,Response_Data__c FROM API_Cache__c
                WHERE Cache_Key__c IN :keys AND Request_Type__c = 'Other' WITH SYSTEM_MODE LIMIT 5 FOR UPDATE]) {
                List<String> parts = (List<String>)JSON.deserialize(row.Response_Data__c,List<String>.class);
                if (parts.size() == 3 && failed.contains(parts[1]) && row.Cache_Key__c == refs.get(parts[1])) {
                    parts[2] = 'Failed';
                    row.Response_Data__c = JSON.serialize(parts);
                    updates.add(row);
                }
            }
            update as system updates;
        }
    }

    /** Batch size one. Excess notifications remain recoverable from the ledger. */
    public static void receive(List<Nexus_Dispatch__e> notices) {
        Id actor = API_QuotaService.requireWorker();
        if (notices.size() != 1 || Limits.getQueueableJobs() >= Limits.getLimitQueueableJobs()) { return; }
        String token = notices[0].Work_Reference__c;
        if (String.isBlank(token) || !Pattern.matches('[0-9a-f]{64}',token)) { return; }
        String lookupKey = fingerprint(token);
        Datetime nowUtc = System.now();
        List<API_Cache__c> rows = [SELECT Response_Data__c FROM API_Cache__c WHERE OwnerId = :actor
            AND Cache_Key__c = :lookupKey AND Request_Type__c = 'Other' AND Expires_At__c > :nowUtc
            WITH SYSTEM_MODE LIMIT 1];
        if (rows.isEmpty()) { return; }
        List<String> parts = (List<String>)JSON.deserialize(rows[0].Response_Data__c,List<String>.class);
        if (parts.size() == 3 && parts[2] == 'Queued' && String.isNotBlank(parts[0])) {
            API_QuotaService.process(parts[0],'bind');
        }
    }

    public String enqueue(String key) {
        guard();
        API_QuotaService.requireWorker();
        return jobKey(System.enqueueJob(new API_SendJob(key)));
    }

    /** Native Queueable IDs may stringify to 15 characters in test transactions. */
    public static String jobKey(Id job) {
        if (job == null || job.getSObjectType() != AsyncApexJob.SObjectType) {
            throw new API_QuotaService.QuotaException('Expected an AsyncApexJob ID');
        }
        String raw = String.valueOf(job);
        String canonical = String.valueOf(Id.valueOf(raw.substring(0,15)));
        if (canonical.length() != 18 || Id.valueOf(canonical) != job) {
            throw new API_QuotaService.QuotaException('Invalid Queueable identity');
        }
        return canonical;
    }

    /** Only the bound Queueable can contribute synchronous evidence. Never infer a send from job status. */
    public static void executeBound(String key, QueueableContext context) {
        Id actor = API_QuotaService.requireWorker();
        if (!System.isQueueable() || context == null || currentProof != null) { return; }
        String job = jobKey(context.getJobId());
        List<API_Request_Log__c> bound = [SELECT Id FROM API_Request_Log__c WHERE OwnerId = :actor
            AND Attempt_Key__c = :key AND State__c = 'Dispatching' AND Job_Key__c = :job WITH SYSTEM_MODE LIMIT 1];
        if (bound.isEmpty()) { return; }
        API_QuotaService.Evidence proof = new API_QuotaService.Evidence();
        proof.delivery = 'Unsent';
        if (sender != null && API_QuotaService.maySend(key,context)) {
            proof.delivery = 'Unknown';
            try {
                API_QuotaService.Evidence response = sender.send(key);
                if (response != null && response.delivery == 'Sent' && response.sentAt != null &&
                    response.status != null && response.status >= 100 && response.status <= 599) {
                    proof = response;
                }
            } catch (Exception uncertain) {
                proof.delivery = 'Unknown';
            }
        }
        proof.job = job;
        currentProof = proof;
        try {
            API_QuotaService.process(key,'recover');
        } finally {
            currentProof = null;
        }
    }

    public API_QuotaService.Evidence inspect(API_Request_Log__c attempt) {
        guard();
        Id actor = API_QuotaService.requireWorker();
        if (currentProof != null && currentProof.job == attempt.Job_Key__c) { return currentProof; }
        if (attempt.State__c == 'Unknown') {
            return auditSource == null ? null : auditSource.confirmed(attempt.Attempt_Key__c,attempt.Job_Key__c);
        }
        API_QuotaService.Evidence proof = new API_QuotaService.Evidence();
        proof.job = attempt.Job_Key__c;
        proof.delivery = 'Unknown';
        List<AsyncApexJob> jobs = [SELECT Status FROM AsyncApexJob WHERE Id = :attempt.Job_Key__c
            AND CreatedById = :actor AND ApexClass.Name = 'API_SendJob' AND JobType = 'Queueable'
            WITH SYSTEM_MODE LIMIT 1];
        if (!jobs.isEmpty() && new Set<String>{'Holding','Queued','Preparing','Processing'}.contains(jobs[0].Status)) {
            proof.delivery = 'Running';
        }
        return proof;
    }
}
