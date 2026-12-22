/** Unscheduled worker-only sweep. Durable cursor rotates past blocked attempts. */
public without sharing class API_DispatchSweep implements Schedulable {
    public void execute(SchedulableContext context) {
        scan(System.now().addSeconds(-30));
    }

    /** Tests advance only the eligibility cutoff. All lease checks use the actual service clock. */
    @TestVisible private static void scan(Datetime cutoff) {
        Id actor = API_QuotaService.requireWorker();
        String scope = 'dispatch-sweep:' + actor;
        List<API_Cache__c> cursors = [SELECT Id,Response_Data__c FROM API_Cache__c WHERE OwnerId = :actor
            AND Request_Type__c = 'Other' AND Cache_Key__c = :scope WITH SYSTEM_MODE LIMIT 1 FOR UPDATE];
        API_Cache__c marker = cursors.isEmpty() ? new API_Cache__c(OwnerId=actor,Request_Type__c='Other',
            Cache_Key__c=scope) : cursors[0];
        Id resumeId = marker.Response_Data__c == null || marker.Response_Data__c == 'start' ?
            null : Id.valueOf(marker.Response_Data__c);
        Datetime nowUtc = System.now();
        if (resumeId == null) {
            List<API_Request_Log__c> first = [SELECT Id FROM API_Request_Log__c WHERE OwnerId = :actor
                WITH SYSTEM_MODE ORDER BY Id LIMIT 1];
            if (first.isEmpty()) { return; }
            resumeId = first[0].Id;
        }
        List<API_Request_Log__c> due = [SELECT Id,Attempt_Key__c,State__c,Logical_Request_Key__c
            FROM API_Request_Log__c WHERE OwnerId = :actor AND Id >= :resumeId
            AND (State__c = 'Waiting' OR (State__c IN ('Reserved','Dispatching','Unknown') AND LastModifiedDate <= :cutoff)
                OR (State__c = 'Settled' AND Retry_Due_At__c <= :nowUtc AND In_Flight_Key__c != null))
            WITH SYSTEM_MODE ORDER BY Id LIMIT 4];
        marker.Response_Data__c = due.size() < 4 ? 'start' : String.valueOf(due[3].Id);
        if (due.size() == 4) { due.remove(3); }
        marker.Expires_At__c = nowUtc.addDays(1);
        upsert as system marker;
        for (API_Request_Log__c row : due) {
            runOne(row,actor);
        }
    }

    private static void runOne(API_Request_Log__c row, Id actor) {
        String key = row.Attempt_Key__c;
        String action = 'recover';
        if (row.State__c == 'Waiting') { action = 'reserve'; }
        if (row.State__c == 'Reserved') { action = 'renotify'; }
        if (row.State__c == 'Settled') {
            List<API_Request_Log__c> attempts = [SELECT Attempt_Key__c FROM API_Request_Log__c
                WHERE OwnerId = :actor AND Logical_Request_Key__c = :row.Logical_Request_Key__c
                AND State__c = 'Settled' WITH SYSTEM_MODE ORDER BY Attempt_Number__c DESC LIMIT 1];
            if (attempts.isEmpty()) { return; }
            key = attempts[0].Attempt_Key__c;
            action = 'retry';
        }
        API_QuotaService.process(key,action);
    }
}
