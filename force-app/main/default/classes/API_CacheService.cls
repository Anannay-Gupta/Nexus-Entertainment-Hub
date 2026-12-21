/** Private operational storage. The only entry accepts member input, never a digest or owner. */
public without sharing class API_CacheService {
    private static final Map<String,String> PROVIDERS = new Map<String,String>{
        'Movie'=>'TMDB','TV Series'=>'TMDB','Anime'=>'Kitsu','Manga'=>'Kitsu','Video Game'=>'RAWG'};
    private static final Map<String,String> RESOURCES = new Map<String,String>{
        'Movie'=>'MOVIE','TV Series'=>'TV','Anime'=>'ANIME','Manga'=>'MANGA','Video Game'=>'GAME'};
    // Empty until each operation has reviewed sharing, retention, locale and display rights.
    @TestVisible private static Map<String,String> reviewed = new Map<String,String>();
    @TestVisible private static Map<String,API_Provider_Config__mdt> configs = API_Provider_Config__mdt.getAll();
    @TestVisible private static Set<String> filters = new Set<String>();
    @TestVisible private static Id testOwner;
    @TestVisible private Id steward;
    // Tests can only narrow actual describe permissions.
    @TestVisible private static Set<Schema.SObjectField> withheld = new Set<Schema.SObjectField>();
    private Id caller = UserInfo.getUserId();
    private Datetime clock = System.now();
    private Integer windowSeconds;
    private List<API_Cache__c> changes = new List<API_Cache__c>();
    @TestVisible private API_ManagementService.Criteria criteria;
    private Binding reference;
    private String submission;

    private SubmissionRecord recovery;
    private API_Cache__c bindingRow;
    private API_Cache__c receiptRow;
    private Boolean replay = false;

    // Reuse describe decisions only inside this single authorized request.
    private Map<Schema.SObjectField,Boolean> visibility = new Map<Schema.SObjectField,Boolean>();
    private Boolean readable(Schema.SObjectField field) {
        if (!visibility.containsKey(field)) {
            visibility.put(field,field.getDescribe().isAccessible() && !withheld.contains(field));
        }
        return visibility.get(field);
    }

    private class Binding {
        public Id member;
        public String mode;
        public String category;
        public String policy;
        public String baseKey;
        public String digest;
        public String nativeId;
        public String logical;
        public String submission;
        public Integer page;
        public Integer pageSize;
    }
    @TestVisible private class Projection {
        public Integer version = 1;
        public Datetime observed;
        public Boolean more = false;
        public List<String> nativeIds = new List<String>();
        public List<API_ManagementService.Item> items = new List<API_ManagementService.Item>();
    }
    @TestVisible private class Route {
        public String category;
        public String provider;
        public String baseKey;
        public String digest;
        public String reason;
        Integer page = 1;
        Integer ttl;
        API_Provider_Config__mdt policy;
    }

    /** Repeat authorization even for calls made directly by other Apex.
     * @param operation Discover, details or poll.
     * @param input User parameters without execution privileges.
     * @return Member-scoped groups and opaque references.
     */
    public static API_ManagementService.Response resolve(String operation, Map<String,String> input) {
        NexusAccessService.requireCurrentMember();
        if (!new Set<String>{'discover','details','poll'}.contains(operation)) {
            throw new API_ManagementService.InvalidException('INVALID_INPUT');
        }
        API_CacheService cache = new API_CacheService();
        cache.criteria = API_ManagementService.parse(operation, input);
        return cache.run();
    }

    private static String hash(String value) {
        return EncodingUtil.convertToHex(Crypto.generateDigest('SHA-256',Blob.valueOf(value)));
    }
    private static String randomKey() {
        return EncodingUtil.convertToHex(Crypto.generateAesKey(256));
    }
    private static void check(Boolean ok) {
        if (ok != true) {
            throw new API_ManagementService.InvalidException('INVALID_REFERENCE');
        }
    }

    private void selectOwner() {
        if (Test.isRunningTest() && testOwner != null) {
            steward = testOwner;
            return;
        }
        List<PermissionSetAssignment> workers = [
            SELECT AssigneeId FROM PermissionSetAssignment WHERE IsActive = true AND Assignee.IsActive = true
            AND PermissionSetGroupId = null AND PermissionSet.Name = 'Nexus_Integration_Worker' WITH SYSTEM_MODE LIMIT 2
        ];
        if (workers.size() == 1) {
            steward = workers[0].AssigneeId;
        }
    }

    private API_ManagementService.Response run() {
        API_ManagementService.Criteria c = criteria;
        if (!Schema.sObjectType.Entertainment_Item__c.isAccessible() ||
            !readable(Entertainment_Item__c.Title__c) ||
            !readable(Entertainment_Item__c.Category__c)) {
            return API_ManagementService.failure('ACCESS_DENIED');
        }
        Decimal window = Nexus_Settings__mdt.getInstance('Default').Receipt_Window_Seconds__c;
        if (window == null || window <= 0 || window > 600) {
            return API_ManagementService.failure('ROUTE_DISABLED');
        }
        windowSeconds = window.intValue();
        selectOwner();
        if (c.receipt != null || c.cursor != null || c.itemRef != null) {
            String kind = c.receipt != null ? 'receipt' : (c.cursor != null ? 'cursor' : 'item');
            String token = c.receipt ?? (c.cursor ?? c.itemRef);
            reference = loadReference(kind, token);
            check(c.category == null || reference.category.equals(c.category));
            c.category = reference.category;
            if (c.receipt != null) {
                c.mode = reference.mode;
                c.pageSize = c.mode == 'Details' ? 1 : Nexus_Settings__mdt.getInstance('Default').Page_Size_Limit__c.intValue();
            }
        }
        List<String> categories = c.category == 'All' ?
            new List<String>{'Movie','TV Series','Anime','Manga','Video Game'} : new List<String>{c.category};
        List<Route> routes = new List<Route>();
        Set<String> digests = new Set<String>();
        for (String category : categories) {
            Route r = route(category);
            routes.add(r);
            if (r.reason == null) {
                digests.add(r.digest);
            }
        }
        API_ManagementService.Response result = new API_ManagementService.Response();
        Map<String,API_Cache__c> pages = new Map<String,API_Cache__c>();
        Map<String,API_Request_Log__c> claims = new Map<String,API_Request_Log__c>();
        if (!digests.isEmpty()) {
            bindSubmission(routes);
            for (API_Cache__c row : [SELECT Cache_Key__c, Provider__c, Request_Type__c, Expires_At__c,
                    Response_Data__c FROM API_Cache__c WHERE OwnerId = :steward AND Cache_Key__c IN :digests
                    AND Expires_At__c > :clock WITH SYSTEM_MODE LIMIT 5]) {
                pages.put(row.Cache_Key__c,row);
            }
            claims = activeWork(digests);
        }
        for (Route r : routes) {
            API_ManagementService.GroupResult categoryResult = project(r, pages.get(r.digest), claims.get(r.digest));
            result.groups.add(categoryResult);
            result.state = result.state == null ? categoryResult.state : (result.state == categoryResult.state ? categoryResult.state : 'PARTIAL');
        }
        if (c.receipt == null && c.mode == 'Details' && result.groups[0].errorCode == 'TEMPORARY_FAILURE' &&
                routes[0].reason == null && routes[0].policy.Allow_Persistence__c == true) {
            fallback(routes[0],result.groups[0]);
            result.state = result.groups[0].state;
        }
        if (!changes.isEmpty()) {
            // One all-or-none write, including submission and every issued handle.
            upsert as system changes;
        }
        return result;
    }

    @TestVisible private Route route(String category) {
        Route r = new Route();
        r.category = category;
        r.provider = PROVIDERS.get(category);
        API_ManagementService.Criteria c = criteria;
        API_Provider_Config__mdt p = configs.get(r.provider);
        r.policy = p;
        if (c.receipt != null) {
            check(c.pageSize == reference.pageSize && c.pageSize > 0 && c.pageSize <= 20);
        }
        if (p == null || !p.Enabled__c || !p.Allow_Cache__c || !r.provider.equals(p.Provider__c) ||
            String.isBlank(p.Attribution__c) || String.isBlank(p.Policy_Version__c) ||
            !p.Policy_Version__c.equals(reviewed.get(category + '/' + c.mode)) ||
            (Boolean)p.get('Allow_' + c.mode + '__c') != true) {
            r.reason = 'ROUTE_DISABLED';
            return r;
        }
        if (reference != null) {
            check(p.Policy_Version__c.equals(reference.policy));
        }
        // Filter capabilities are endpoint-specific. Never drop a requested filter.
        String scope = category + '/' + c.mode + '/';
        if ((c.genre != null && !filters.contains(scope + 'genre/' + c.genre)) ||
            (c.locale != null && !filters.contains(scope + 'locale/' + c.locale)) ||
            (c.year != null && !filters.contains(scope + 'year')) ||
            (c.minimumScore != null && !filters.contains(scope + 'score'))) {
            r.reason = 'UNSUPPORTED_FILTER';
            return r;
        }
        Boolean detail = c.mode == 'Details';
        Boolean search = c.mode == 'Search';
        Decimal ttl = detail ? p.Detail_TTL_Seconds__c : (search ? p.Search_TTL_Seconds__c : p.Browse_TTL_Seconds__c);
        if (ttl == null || ttl <= 0 || steward == null) {
            r.reason = 'TEMPORARY_FAILURE';
            return r;
        }
        r.ttl = Math.min(ttl.intValue(), detail ? 86400 : (search ? 900 : 3600));
        if (c.receipt != null) {
            r.digest = reference.digest;
            r.baseKey = reference.baseKey;
            r.page = reference.page;
            return r;
        }
        r.baseKey = hash(JSON.serialize(new List<Object>{'v1','shared',r.provider,RESOURCES.get(category),
            c.mode,p.Policy_Version__c,c.title,c.genre,c.year,c.minimumScore,c.locale,'default',c.pageSize,
            detail ? reference.nativeId : null}));
        if (c.cursor != null) {
            check(r.baseKey.equals(reference.baseKey) && reference.page > 1);
            r.page = reference.page;
        }
        r.digest = hash(r.baseKey + '/' + r.page);
        return r;
    }

    private class SubmissionRecord {
        public String signature;
        public Map<String,String> delivered = new Map<String,String>();
        public Map<String,String> outcomes = new Map<String,String>();
    }
    // Resolve the hidden provider key privately. Only a user-mode requery may supply display fields.
    private void fallback(Route r, API_ManagementService.GroupResult g) {
        if (!readable(Entertainment_Item__c.Metadata_Last_Synced__c) ||
            !readable(Entertainment_Item__c.Metadata_Status__c)) {
            return;
        }
        String key = r.provider.toUpperCase() + ':' + RESOURCES.get(r.category) + ':' + reference.nativeId;
        List<Entertainment_Item__c> candidates = [SELECT Id, Provider_Record_Key__c FROM Entertainment_Item__c
            WHERE Provider_Record_Key__c = :key WITH SYSTEM_MODE LIMIT 1];
        if (candidates.isEmpty() || !key.equals(candidates[0].Provider_Record_Key__c)) {
            return;
        }
        Id itemId = candidates[0].Id;
        List<Entertainment_Item__c> visible = [SELECT Title__c, Category__c, Metadata_Last_Synced__c,
            Metadata_Status__c FROM Entertainment_Item__c WHERE Id = :itemId WITH USER_MODE LIMIT 1];
        if (!visible.isEmpty() && visible[0].Category__c == r.category &&
                visible[0].Metadata_Last_Synced__c != null && visible[0].Metadata_Status__c != 'Unavailable') {
            API_ManagementService.Item item = new API_ManagementService.Item();
            item.category = r.category;
            item.title = visible[0].Title__c;
            item.metadataStatus = 'Stale';
            item.lastSuccessfulSync = visible[0].Metadata_Last_Synced__c;
            item.itemRef = issue('item',r,reference.nativeId,null);
            g.items.add(item);
            g.asOfUtc = item.lastSuccessfulSync;
            g.state = 'STALE';
        }
    }

    private Binding loadReference(String kind, String token) {
        check(steward != null);
        String key = kind + ':' + hash(token);
        List<API_Cache__c> rows = [SELECT Id, Response_Data__c, Expires_At__c FROM API_Cache__c
            WHERE OwnerId = :steward AND Cache_Key__c = :key AND Request_Type__c = 'Other' WITH SYSTEM_MODE LIMIT 1 FOR UPDATE];
        check(!rows.isEmpty() && rows[0].Expires_At__c > clock);
        receiptRow = rows[0];
        Binding b;
        try {
            b = (Binding)JSON.deserializeStrict(receiptRow.Response_Data__c, Binding.class);
        } catch (Exception malformed) {
            throw new API_ManagementService.InvalidException('INVALID_REFERENCE');
        }
        check(b != null && b.member == caller && PROVIDERS.containsKey(b.category));
        if (kind == 'receipt') {
            check(String.isNotBlank(b.logical) && String.isNotBlank(b.submission) &&
                new Set<String>{'Search','Details','Trending','Popular'}.contains(b.mode));
        }
        return b;
    }

    /** Lock existing bindings. The unique cache key arbitrates concurrent first submissions. */
    private void bindSubmission(List<Route> routes) {
        Boolean polling = criteria.receipt != null;
        submission = polling ? reference.submission : 'submit:' + hash(caller + '/' + criteria.submissionKey);
        List<API_Cache__c> rows = [SELECT Id, Response_Data__c, Expires_At__c FROM API_Cache__c
            WHERE OwnerId = :steward AND Cache_Key__c = :submission AND Request_Type__c = 'Other' WITH SYSTEM_MODE LIMIT 1 FOR UPDATE];
        bindingRow = rows.isEmpty() ? mapping(submission) : rows[0];
        List<String> parts = new List<String>{criteria.category,criteria.mode,criteria.title,criteria.genre,
            criteria.locale,String.valueOf(criteria.year),String.valueOf(criteria.minimumScore)};
        for (Route r : routes) {
            parts.add(r.digest ?? r.reason);
        }
        String signature = hash(JSON.serialize(parts));
        replay = !rows.isEmpty() && bindingRow.Expires_At__c > clock;
        if (replay) {
            recovery = (SubmissionRecord)JSON.deserializeStrict(bindingRow.Response_Data__c, SubmissionRecord.class);
            if (polling) {
                check(('work:' + reference.logical).equals(recovery.outcomes.get(reference.digest)));
            } else if (!signature.equals(recovery.signature)) {
                throw new API_ManagementService.InvalidException('IDEMPOTENCY_CONFLICT');
            }
        } else {
            check(!polling);
            recovery = new SubmissionRecord();
            recovery.signature = signature;
            bindingRow.Expires_At__c = clock.addSeconds(windowSeconds);
            changes.add(bindingRow);
        }
    }

    private API_Cache__c mapping(String key) {
        return new API_Cache__c(OwnerId=steward, Cache_Key__c=key, Request_Type__c='Other',
            Expires_At__c=clock.addSeconds(windowSeconds));
    }
    private String issue(String kind, Route r, String nativeId, String logical) {
        Binding b = new Binding();
        b.member = caller;
        b.category = r.category;
        b.mode = criteria.mode;
        b.policy = r.policy.Policy_Version__c;
        b.baseKey = r.baseKey;
        b.pageSize = criteria.pageSize;
        b.page = kind == 'cursor' ? r.page + 1 : r.page;
        b.digest = r.digest;
        b.nativeId = kind == 'receipt' && criteria.mode == 'Details' ? reference.nativeId : nativeId;
        b.logical = logical;
        b.submission = submission;
        String token = randomKey();
        API_Cache__c row = mapping(kind + ':' + hash(token));
        row.Response_Data__c = JSON.serialize(b,true);
        if (kind == 'receipt') {
            row.Expires_At__c = bindingRow.Expires_At__c;
        }
        changes.add(row);
        return token;
    }

    private Map<String,API_Request_Log__c> activeWork(Set<String> digests) {
        Map<String,API_Request_Log__c> found = new Map<String,API_Request_Log__c>();
        Set<String> logicalKeys = new Set<String>();
        for (String outcome : recovery.outcomes.values()) {
            if (outcome.startsWith('work:')) {
                logicalKeys.add(outcome.substring(5));
            }
        }
        for (API_Request_Log__c row : [SELECT In_Flight_Key__c, Logical_Request_Key__c, Provider__c,
                Request_Type__c, State__c, Outcome__c, Work_Expires_At__c, Result_Key__c
                FROM API_Request_Log__c WHERE OwnerId = :steward AND Attempt_Number__c = 1
                AND (In_Flight_Key__c IN :digests OR Logical_Request_Key__c IN :logicalKeys)
                AND State__c != 'Released' WITH SYSTEM_MODE LIMIT 10]) {
            if (!replay && row.In_Flight_Key__c != null) {
                found.put(row.In_Flight_Key__c,row);
            } else if (replay) {
                for (String digest : digests) {
                    if (('work:' + row.Logical_Request_Key__c).equals(recovery.outcomes.get(digest))) {
                        found.put(digest,row);
                    }
                }
            }
        }
        return found;
    }

    /** Fingerprint one exact projection.
     * @param digest Canonical route digest.
     * @param logical Logical work key.
     * @param payload Exact stored JSON.
     * @return Result identity for the existing Result_Key__c field.
     */
    @TestVisible private static String resultKey(String digest, String logical, String payload) {
        return hash(JSON.serialize(new List<String>{'result-v1',digest,logical,hash(payload)}));
    }

    private Boolean canReplay(Route r, API_Request_Log__c work, API_Cache__c row) {
        if (work == null || work.Provider__c != r.provider || work.Request_Type__c != criteria.mode) {
            return false;
        }
        if (work.Outcome__c == 'Ready') {
            return validResult(r,work,row);
        }
        return recovery.delivered != null && !recovery.delivered.containsKey(r.digest);
    }

    private Boolean validResult(Route r, API_Request_Log__c work, API_Cache__c row) {
        if (row == null || work.State__c != 'Settled' || String.isBlank(row.Response_Data__c) ||
                String.isBlank(work.Result_Key__c) || recovery.delivered == null) {
            return false;
        }
        String pinned = recovery.delivered.get(r.digest);
        return (pinned == null || pinned.equals(work.Result_Key__c)) &&
            work.Result_Key__c.equals(resultKey(r.digest,work.Logical_Request_Key__c,row.Response_Data__c));
    }

    /** Reapply current field visibility after validating shared bytes, before issuing the DTO. */
    private void redact(API_ManagementService.Item item) {
        if (!readable(Entertainment_Item__c.Alternative_Title__c)) { item.alternativeTitle = null; }
        if (!readable(Entertainment_Item__c.Description__c)) { item.synopsis = null; }
        if (!readable(Entertainment_Item__c.Release_Date__c)) { item.releaseDate = null; }
        if (!readable(Entertainment_Item__c.External_Rating__c)) { item.externalScore = null; }
        if (!readable(Entertainment_Item__c.External_Rating_Count__c)) { item.externalVoteCount = null; }
        if (!readable(Entertainment_Item__c.Metadata_Status__c)) { item.metadataStatus = null; }
        if (!readable(Entertainment_Item__c.Metadata_Last_Synced__c)) { item.lastSuccessfulSync = null; }
        if (!Schema.sObjectType.Entertainment_Genre__c.isAccessible() ||
            !Schema.sObjectType.Entertainment_Item_Genre__c.isAccessible() ||
            !readable(Entertainment_Genre__c.Name) ||
            !readable(Entertainment_Item_Genre__c.Entertainment_Genre__c) ||
            !readable(Entertainment_Item_Genre__c.Entertainment_Item__c)) {
            item.genres = null;
        }
    }

    private void present(API_ManagementService.GroupResult g, Route r, Projection page) {
        g.state = 'READY';
        g.asOfUtc = page.observed;
        for (Integer i = 0; i < page.items.size(); i++) {
            API_ManagementService.Item item = page.items[i];
            item.itemRef = issue('item',r,page.nativeIds[i],null);
            redact(item);
            g.items.add(item);
        }
        if (page.more == true) {
            g.nextCursor = issue('cursor',r,null,null);
        }
    }

    private API_ManagementService.GroupResult project(Route r, API_Cache__c row, API_Request_Log__c work) {
        API_ManagementService.GroupResult g = new API_ManagementService.GroupResult();
        g.category = r.category;
        g.provider = r.provider;
        g.state = 'UNAVAILABLE';
        g.errorCode = r.reason;
        if (r.reason != null) {
            return g;
        }
        g.attribution = r.policy.Attribution__c;
        String previous = recovery.outcomes.get(r.digest);
        String snapshot = row == null ? null : 'page:' + hash(row.Response_Data__c);
        if (replay && (previous == null || previous == 'miss' || (previous.startsWith('page:') &&
                !previous.equals(snapshot)))) {
            g.errorCode = previous == 'miss' ? 'TEMPORARY_FAILURE' : 'RESULT_EXPIRED';
            return g;
        }
        Boolean boundWork = previous != null && previous.startsWith('work:');
        Boolean matches = work != null && work.Provider__c == r.provider && work.Request_Type__c == criteria.mode;
        Boolean ready = matches && work.Outcome__c == 'Ready';
        if (boundWork && !canReplay(r,work,row)) {
            g.errorCode = 'RESULT_EXPIRED';
            return g;
        }
        Projection page = boundWork && !ready ? null : decode(row,r);
        String outcome = 'miss';
        if (page != null) {
            if (boundWork && !recovery.delivered.containsKey(r.digest)) {
                // The submission is locked. Pin first delivery without renewing its expiry.
                recovery.delivered.put(r.digest,work.Result_Key__c);
                bindingRow.Response_Data__c = JSON.serialize(recovery);
                changes.add(bindingRow);
            }
            present(g,r,page);
            outcome = snapshot;
        } else if (matches && (work.State__c == 'Unknown' || work.Outcome__c == 'Unknown')) {
            g.errorCode = 'DELIVERY_UNKNOWN';
            outcome = 'work:' + work.Logical_Request_Key__c;
        } else if (matches && work.Outcome__c == 'Pending' && r.digest.equals(work.In_Flight_Key__c)
                && work.Work_Expires_At__c > clock) {
            outcome = 'work:' + work.Logical_Request_Key__c;
            g.state = 'PENDING';
            g.receipt = criteria.receipt != null ? criteria.receipt : issue('receipt',r,null,work.Logical_Request_Key__c);
            if (criteria.renew) {
                receiptRow.Expires_At__c = clock.addSeconds(windowSeconds);
                bindingRow.Expires_At__c = receiptRow.Expires_At__c;
                changes.add(receiptRow);
                changes.add(bindingRow);
            }
        } else {
            g.errorCode = (ready || (previous == snapshot && previous != null)) ? 'RESULT_EXPIRED' : 'TEMPORARY_FAILURE';
        }
        if (!replay) {
            recovery.outcomes.put(r.digest,outcome);
            bindingRow.Response_Data__c = JSON.serialize(recovery);
        }
        return g;
    }

    /** Only fully validated, normalized projections can cross the private storage boundary. */
    @TestVisible private Projection decode(API_Cache__c row, Route r) {
        if (row == null || row.Expires_At__c <= clock || row.Provider__c != r.provider || row.Request_Type__c != criteria.mode ||
            String.isBlank(row.Response_Data__c) || row.Response_Data__c.length() > 32768) {
            return null;
        }
        try {
            Projection p = (Projection)JSON.deserializeStrict(row.Response_Data__c,Projection.class);
            if (p == null || p.version != 1 || p.observed == null || p.observed > clock ||
                p.observed.addSeconds(r.ttl) <= clock || p.items == null || p.nativeIds == null ||
                p.items.size() != p.nativeIds.size() || p.items.size() > criteria.pageSize ||
                (criteria.mode == 'Details' && (p.items.size() != 1 || p.more == true ||
                    !p.nativeIds[0].equals(reference.nativeId)))) {
                return null;
            }
            for (Integer i = 0; i < p.items.size(); i++) {
                API_ManagementService.Item item = p.items[i];
                if (item == null || String.isBlank(item.title) || !r.category.equals(item.category) ||
                    item.itemRef != null || String.isBlank(p.nativeIds[i]) ||
                    !Pattern.matches('[a-zA-Z0-9_-]{1,100}',p.nativeIds[i]) ||
                    (item.externalScore != null && (item.externalScore < 0 || item.externalScore > 10 ||
                        item.externalScore.scale() > 2)) || item.externalVoteCount < 0) {
                    return null;
                }
            }
            return p;
        } catch (Exception malformed) {
            return null;
        }
    }
}
