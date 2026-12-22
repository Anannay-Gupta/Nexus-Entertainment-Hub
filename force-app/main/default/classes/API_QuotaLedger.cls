/** Internal accounting engine. Root lock must precede these five fixed-order locks.
 * No endpoint. Only the quota coordinator can supply the private permit.
 */
public without sharing class API_QuotaLedger {
    private API_Usage__c pace;
    private API_Usage__c circuit;
    private List<API_Usage__c> budgets = new List<API_Usage__c>();
    private List<API_Usage__c> changes = new List<API_Usage__c>();
    private API_Request_Log__c attempt;
    private API_Provider_Config__mdt policy;
    private Nexus_Settings__mdt settings = Nexus_Settings__mdt.getInstance('Default');
    private Datetime instant;
    private Id steward;
    private Boolean interactive;
    private Map<String,API_Usage__c> pool;

    public class IntegrityException extends Exception {}

    private static void check(Boolean ok) {
        if (ok != true) {
            throw new IntegrityException('Inconsistent quota state');
        }
    }

    /** Lock exactly one key at a time. A competing first insert aborts this transaction. */
    private API_Usage__c lockRow(String key, API_Usage__c seed) {
        if (pool != null && pool.containsKey(key)) {
            changes.add(pool.get(key));
            return pool.get(key);
        }
        List<API_Usage__c> rows = [SELECT Id, OwnerId, Usage_Key__c, Scope_Key__c, Scope_Type__c,
            Provider__c, Period_Type__c, Window_Start_UTC__c, Window_End_UTC__c, Request_Count__c,
            Reserved_Count__c, Next_Allowed_At__c, Active_Attempt_Key__c, Circuit_State__c,
            Failure_Streak__c, Probe_After__c FROM API_Usage__c WHERE Usage_Key__c = :key
            WITH SYSTEM_MODE LIMIT 1 FOR UPDATE];
        if (rows.isEmpty()) {
            check(seed != null);
            seed.OwnerId = steward;
            seed.Usage_Key__c = key;
            seed.Request_Count__c = 0;
            seed.Reserved_Count__c = 0;
            insert as system seed;
            if (pool != null) { pool.put(key,seed); }
            changes.add(seed);
            return seed;
        }
        API_Usage__c row = rows[0];
        check(row.OwnerId == steward && key.equals(row.Usage_Key__c));
        if (pool != null) { pool.put(key,row); }
        changes.add(row);
        return row;
    }

    private API_Usage__c slot(String scope, String subject, Boolean creating) {
        API_Usage__c seed = new API_Usage__c(Scope_Type__c=scope, Scope_Key__c=subject,
            Provider__c=attempt.Provider__c, Period_Type__c='Rolling', Failure_Streak__c=0,
            Circuit_State__c='Closed');
        API_Usage__c row = lockRow(scope + ':' + subject, creating ? seed : null);
        check(row.Scope_Type__c == scope && row.Scope_Key__c == subject &&
            row.Provider__c == attempt.Provider__c && row.Period_Type__c == 'Rolling');
        return row;
    }

    private API_Usage__c budget(String scope, String subject, Datetime first, Datetime last, String frozen) {
        String prefix = scope + ':' + subject + ':';
        String key = frozen ?? (prefix + first.getTime() + ':' + last.getTime());
        API_Usage__c seed = new API_Usage__c(Scope_Type__c=scope, Scope_Key__c=subject,
            Provider__c=scope == 'Provider Monthly' ? subject : null,
            Period_Type__c=scope == 'User Daily' ? 'Daily' : 'Monthly',
            Period_Start__c=first.dateGmt(), Window_Start_UTC__c=first, Window_End_UTC__c=last);
        API_Usage__c row = lockRow(key, frozen == null ? seed : null);
        check(row.Scope_Type__c == scope && row.Scope_Key__c == subject && row.Provider__c == seed.Provider__c
            && row.Period_Type__c == seed.Period_Type__c && key.equals(prefix +
                row.Window_Start_UTC__c.getTime() + ':' + row.Window_End_UTC__c.getTime()));
        budgets.add(row);
        return row;
    }

    /** For recovery always use frozen keys, even after UTC rollover. */
    public API_QuotaLedger(API_QuotaService.Permit permit, API_Request_Log__c work,
            API_Provider_Config__mdt config, Datetime nowUtc, Boolean creating) {
        check(API_QuotaService.valid(permit));
        steward = work.OwnerId;
        attempt = work;
        policy = config;
        instant = nowUtc;
        interactive = work.Initiated_By__c != null && work.Attempt_Number__c == 1;
        if (!creating) {
            check(work.Provider_Month_Key__c != null && (!interactive ||
                (work.User_Day_Key__c != null && work.User_Month_Key__c != null)));
        }
        pace = slot('Provider Pacing',work.Provider__c,creating);
        circuit = slot('Operation Circuit',work.Provider__c + ':' + work.Request_Type__c,creating);
        lockBudget(creating,0);
        if (interactive) {
            lockBudget(creating,1);
            lockBudget(creating,2);
        }
    }

    private void lockBudget(Boolean creating, Integer tier) {
        Date day = instant.dateGmt();
        Time midnight = Time.newInstance(0,0,0,0);
        Datetime startDay = Datetime.newInstanceGmt(day,midnight);
        Datetime startMonth = Datetime.newInstanceGmt(day.toStartOfMonth(),midnight);
        Datetime endMonth = Datetime.newInstanceGmt(day.toStartOfMonth().addMonths(1),midnight);
        if (creating) {
            check(policy.Billing_Window_Rule__c == 'UTC_CALENDAR_MONTH' && policy.Billing_Timezone__c == 'UTC');
        }
        if (tier == 0) {
            budget('Provider Monthly',attempt.Provider__c,startMonth,endMonth,attempt.Provider_Month_Key__c);
        } else if (tier == 1) {
            budget('User Daily',String.valueOf(attempt.Initiated_By__c),startDay,startDay.addDays(1),attempt.User_Day_Key__c);
        } else {
            budget('User Monthly',String.valueOf(attempt.Initiated_By__c),startMonth,endMonth,attempt.User_Month_Key__c);
        }
    }

    private API_QuotaLedger(API_QuotaService.Permit permit) {
        check(API_QuotaService.valid(permit));
    }

    /** Input is sorted by provider, operation and digest. Each distinct key is locked once. */
    public static List<API_QuotaLedger> initialLocks(API_QuotaService.Permit permit,
            List<API_Request_Log__c> roots, Map<String,API_Provider_Config__mdt> configs) {
        check(API_QuotaService.valid(permit) && roots.size() <= 5 && !roots.isEmpty());
        Datetime nowUtc = System.now();
        List<API_QuotaLedger> plans = new List<API_QuotaLedger>();
        Map<String,API_Usage__c> commonRows = new Map<String,API_Usage__c>();
        for (API_Request_Log__c row : roots) {
            check(row.Initiated_By__c == UserInfo.getUserId() && row.OwnerId == roots[0].OwnerId);
            API_QuotaLedger plan = new API_QuotaLedger(permit);
            plan.attempt = row;
            plan.steward = row.OwnerId;
            plan.policy = configs.get(row.Provider__c);
            plan.instant = nowUtc;
            plan.interactive = true;
            plan.pool = commonRows;
            plan.pace = plan.slot('Provider Pacing',row.Provider__c,true);
            plans.add(plan);
        }
        for (API_QuotaLedger plan : plans) {
            plan.circuit = plan.slot('Operation Circuit',plan.attempt.Provider__c + ':' + plan.attempt.Request_Type__c,true);
        }
        for (Integer tier = 0; tier < 3; tier++) {
            for (API_QuotaLedger plan : plans) { plan.lockBudget(true,tier); }
        }
        // Refresh all preimages before planning. Reuse a common mutable instance for shared holds.
        commonRows.clear();
        for (API_QuotaLedger plan : plans) {
            plan.refresh(System.now());
            for (Integer i = 0; i < plan.changes.size(); i++) {
                API_Usage__c row = plan.changes[i];
                if (!commonRows.containsKey(row.Usage_Key__c)) { commonRows.put(row.Usage_Key__c,row); }
                plan.changes[i] = commonRows.get(row.Usage_Key__c);
            }
            plan.pace = plan.changes[0];
            plan.circuit = plan.changes[1];
            for (Integer i = 0; i < 3; i++) { plan.budgets[i] = plan.changes[i+2]; }
        }
        return plans;
    }

    /** Flush the planned batch once, after every group passed integrity checks. */
    public static void flushInitial(API_QuotaService.Permit permit, List<API_QuotaLedger> plans) {
        check(API_QuotaService.valid(permit));
        Map<Id,API_Usage__c> rows = new Map<Id,API_Usage__c>();
        for (API_QuotaLedger plan : plans) {
            if (plan.attempt.State__c == 'Reserved') { rows.putAll(plan.changes); }
        }
        List<API_Usage__c> updates = rows.values();
        update as system updates;
    }

    /** Reload the locked set in one query. Never derive a new period after acquiring locks. */
    public void refresh(Datetime atTime) {
        instant = atTime;
        Set<Id> ids = new Map<Id,API_Usage__c>(changes).keySet();
        Map<Id,API_Usage__c> currentRows = new Map<Id,API_Usage__c>([
            SELECT Id,OwnerId,Usage_Key__c,Scope_Key__c,Scope_Type__c,Provider__c,Period_Type__c,
                Window_Start_UTC__c,Window_End_UTC__c,Request_Count__c,Reserved_Count__c,
                Next_Allowed_At__c,Active_Attempt_Key__c,Circuit_State__c,Failure_Streak__c,Probe_After__c
            FROM API_Usage__c WHERE Id IN :ids AND OwnerId = :steward WITH SYSTEM_MODE LIMIT 5]);
        check(currentRows.size() == changes.size());
        for (Integer i = 0; i < changes.size(); i++) {
            API_Usage__c prior = changes[i];
            API_Usage__c row = currentRows.get(prior.Id);
            check(row.Usage_Key__c.equals(prior.Usage_Key__c) && row.Scope_Type__c == prior.Scope_Type__c &&
                row.Scope_Key__c == prior.Scope_Key__c && row.Provider__c == prior.Provider__c &&
                row.Period_Type__c == prior.Period_Type__c && row.Window_Start_UTC__c == prior.Window_Start_UTC__c &&
                row.Window_End_UTC__c == prior.Window_End_UTC__c);
            changes[i] = row;
        }
        pace = changes[0];
        circuit = changes[1];
        for (Integer i = 0; i < budgets.size(); i++) { budgets[i] = changes[i+2]; }
    }

    private Boolean full(Integer position, Decimal ceiling) {
        API_Usage__c b = budgets[position];
        return ceiling == null || b.Request_Count__c + b.Reserved_Count__c >= ceiling;
    }

    public Boolean current(Datetime atTime) {
        for (API_Usage__c b : budgets) {
            if (b.Window_Start_UTC__c > atTime || b.Window_End_UTC__c <= atTime) {
                return false;
            }
        }
        return true;
    }

    /** Return a safe admission reason before changing any holds. */
    public String reserve(Datetime lockedAt) {
        instant = lockedAt;
        if (attempt.Work_Expires_At__c <= instant) { return 'WORK_EXPIRED'; }
        if (pace.Active_Attempt_Key__c != null || pace.Next_Allowed_At__c > instant) {
            return 'PACED';
        }
        if (circuit.Circuit_State__c != 'Closed' && !(circuit.Circuit_State__c == 'Open' &&
            circuit.Probe_After__c != null && circuit.Probe_After__c <= instant)) {
            return 'CIRCUIT_OPEN';
        }
        if (full(0,policy.Monthly_Budget__c)) {
            return 'PROVIDER_LIMIT';
        }
        if (interactive && (full(1,settings.Per_User_Daily_Limit__c) || full(1,100) ||
                full(2,1000) || full(2,settings.Per_User_Monthly_Limit__c))) {
            return 'USER_LIMIT';
        }
        Datetime expiry = instant.addSeconds(settings.Lease_Duration_Seconds__c.intValue());
        if (!current(instant) || !current(expiry)) {
            return 'WINDOW_CHANGED';
        }
        check(pace.Reserved_Count__c == 0 && circuit.Active_Attempt_Key__c == null);
        pace.Active_Attempt_Key__c = attempt.Attempt_Key__c;
        pace.Reserved_Count__c = 1;
        if (circuit.Circuit_State__c == 'Open') {
            circuit.Circuit_State__c = 'HalfOpen';
            circuit.Active_Attempt_Key__c = attempt.Attempt_Key__c;
        }
        for (API_Usage__c b : budgets) {
            b.Reserved_Count__c++;
        }
        attempt.Provider_Month_Key__c = budgets[0].Usage_Key__c;
        if (interactive) {
            attempt.User_Day_Key__c = budgets[1].Usage_Key__c;
            attempt.User_Month_Key__c = budgets[2].Usage_Key__c;
        }
        attempt.State__c = 'Reserved';
        attempt.Reserved_At__c = instant;
        attempt.Lease_Until__c = expiry;
        if (pool == null) { update as system changes; }
        return 'RESERVED';
    }

    /** Inspect the frozen slot and holds without obtaining any row locks in a sender. */
    public static Boolean held(API_QuotaService.Permit permit, API_Request_Log__c work, Id owner, Datetime nowUtc) {
        check(API_QuotaService.valid(permit));
        String pacing = 'Provider Pacing:' + work.Provider__c;
        String operation = 'Operation Circuit:' + work.Provider__c + ':' + work.Request_Type__c;
        Set<String> keys = new Set<String>{pacing,operation,work.Provider_Month_Key__c};
        Boolean userCharge = work.Attempt_Number__c == 1 && work.Initiated_By__c != null;
        if (userCharge) {
            keys.add(work.User_Day_Key__c);
            keys.add(work.User_Month_Key__c);
        }
        if (keys.contains(null) || keys.size() != (userCharge ? 5 : 3)) { return false; }
        List<API_Usage__c> rows = [SELECT Usage_Key__c,Next_Allowed_At__c,Active_Attempt_Key__c,
            Reserved_Count__c,Window_Start_UTC__c,Window_End_UTC__c,Circuit_State__c
            FROM API_Usage__c WHERE Usage_Key__c IN :keys AND OwnerId = :owner WITH SYSTEM_MODE LIMIT 5];
        if (rows.size() != keys.size()) { return false; }
        for (API_Usage__c row : rows) {
            if (row.Usage_Key__c == pacing) {
                if (row.Next_Allowed_At__c > nowUtc || row.Reserved_Count__c != 1 ||
                    !work.Attempt_Key__c.equals(row.Active_Attempt_Key__c)) { return false; }
            } else if (row.Usage_Key__c == operation) {
                if (row.Circuit_State__c != 'Closed' && !(row.Circuit_State__c == 'HalfOpen' &&
                    work.Attempt_Key__c.equals(row.Active_Attempt_Key__c))) { return false; }
            } else if (!(row.Reserved_Count__c > 0 && row.Window_Start_UTC__c <= nowUtc &&
                    row.Window_End_UTC__c > nowUtc)) { return false; }
        }
        return true;
    }

    public void verifySlot() {
        check(attempt.Attempt_Key__c.equals(pace.Active_Attempt_Key__c) && pace.Reserved_Count__c == 1);
        if (circuit.Circuit_State__c == 'HalfOpen') {
            check(attempt.Attempt_Key__c.equals(circuit.Active_Attempt_Key__c));
        }
        for (API_Usage__c b : budgets) {
            check(b.Reserved_Count__c > 0);
        }
    }

    /** Only confirmed sends advance pacing. Unknown delivery never enters this method. */
    public Datetime finish(API_QuotaService.Delivery disposition, Datetime providerDelay) {
        check(disposition != null);
        Boolean sent = disposition != API_QuotaService.Delivery.UNSENT;
        Boolean transientFailure = disposition == API_QuotaService.Delivery.RETRYABLE;
        Boolean success = disposition == API_QuotaService.Delivery.SUCCESS;
        verifySlot();
        for (API_Usage__c b : budgets) {
            b.Reserved_Count__c--;
            if (sent) {
                b.Request_Count__c++;
            }
        }
        pace.Active_Attempt_Key__c = null;
        pace.Reserved_Count__c = 0;
        Boolean probe = circuit.Circuit_State__c == 'HalfOpen';
        circuit.Active_Attempt_Key__c = null;
        if (sent) {
            Integer spacing = (policy.Window_Seconds__c / policy.Requests_Per_Window__c)
                .setScale(0,System.RoundingMode.CEILING).intValue();
            pace.Next_Allowed_At__c = instant.addSeconds(Math.max(1,spacing));
            if (providerDelay > pace.Next_Allowed_At__c) {
                pace.Next_Allowed_At__c = providerDelay;
            }
            circuit.Failure_Streak__c = transientFailure ? circuit.Failure_Streak__c + 1 : 0;
        }
        if (disposition == API_QuotaService.Delivery.AUTH_FAILURE) {
            // No timed probe until the operation has been reviewed by an administrator.
            circuit.Circuit_State__c = 'Open';
            circuit.Probe_After__c = null;
        } else if ((probe && !success) || circuit.Failure_Streak__c >= policy.Circuit_Threshold__c) {
            circuit.Circuit_State__c = 'Open';
            circuit.Probe_After__c = instant.addSeconds(policy.Circuit_Cooldown_Seconds__c.intValue());
        } else if (success) {
            circuit.Circuit_State__c = 'Closed';
            circuit.Probe_After__c = null;
        }
        update as system changes;
        return pace.Next_Allowed_At__c;
    }
}
