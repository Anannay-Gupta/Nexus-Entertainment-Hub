/** Member-facing discovery contract. No provider, user or execution options are accepted. */
public with sharing class API_ManagementService {
    /** Versioned response with one group per selected category. */
    public class Response {
        public Integer version = 1;
        public String state;
        public String errorCode;
        public List<GroupResult> groups = new List<GroupResult>();
    }
    /** Caller-specific presentation data for a single route. */
    public class GroupResult {
        public String category;
        public String state;
        public String provider;
        public String attribution;
        public String nextCursor;
        public String receipt;
        public String errorCode;
        public Integer retryAfterSeconds;
        public Datetime asOfUtc;
        public List<Item> items = new List<Item>();
    }
    /** Permitted display fields only. No provider or Salesforce keys. */
    public class Item {
        public String itemRef;
        public String category;
        public String title;
        public String alternativeTitle;
        public String synopsis;
        public String metadataStatus;
        public List<String> genres;
        public Date releaseDate;
        public Decimal externalScore;
        public Long externalVoteCount;
        public Datetime lastSuccessfulSync;
    }
    /** Carries only service-defined validation codes. */
    public class InvalidException extends Exception {}
    /** Normalized input used by cache admission. */
    public class Criteria {
        public String mode;
        public String category;
        public String title;
        public String genre;
        public String locale;
        public String cursor;
        public String submissionKey;
        public String itemRef;
        public String receipt;
        public Integer year;
        public Integer pageSize;
        public Decimal minimumScore;
        public Boolean renew = false;
    }

    /** Search or browse an explicit category selection.
     * @param input Validated by the discovery boundary.
     * @return Discovery response.
     */
    public static Response discover(Map<String,String> input) {
        return execute('discover', input);
    }
    /** Resolve one private item handle.
     * @param itemRef Server-issued item reference.
     * @param submissionKey Random hex key for this action.
     * @return Discovery response.
     */
    public static Response details(String itemRef, String submissionKey) {
        return execute('details', new Map<String,String>{'itemRef'=>itemRef,'submissionKey'=>submissionKey});
    }
    /** Read existing work without initiating a send.
     * @param receipt Caller-bound work reference.
     * @param renew Explicitly extend pending recovery.
     * @return Discovery response.
     */
    public static Response poll(String receipt, Boolean renew) {
        return execute('poll', new Map<String,String>{'receipt'=>receipt,'renew'=>String.valueOf(renew == true)});
    }

    private static Response execute(String operation, Map<String,String> input) {
        try {
            return API_CacheService.resolve(operation, input);
        } catch (NexusAccessService.DeniedException denied) {
            return failure('ACCESS_DENIED');
        } catch (InvalidException invalid) {
            return failure(invalid.getMessage());
        } catch (Exception unexpected) {
            return failure('TEMPORARY_FAILURE');
        }
    }

    /** Create a safe error envelope.
     * @param code Service error code.
     * @return Discovery response.
     */
    public static Response failure(String code) {
        Response result = new Response();
        result.state = 'UNAVAILABLE';
        result.errorCode = code;
        return result;
    }

    private static void require(Boolean valid, String code) {
        if (valid != true) {
            throw new InvalidException(code);
        }
    }
    private static Boolean handle(String value) {
        return value != null && Pattern.matches('[a-f0-9]{64}', value);
    }

    /** Null optional values must be omitted. Preserve case and accents in the canonical title.
     * @param operation Contract operation.
     * @param input Named parameters.
     * @return Normalized criteria.
     */
    public static Criteria parse(String operation, Map<String,String> input) {
        require(input != null, 'INVALID_INPUT');
        Criteria c = new Criteria();
        if (operation == 'poll') {
            require(input.size() == 2 && input.containsKey('renew'), 'INVALID_INPUT');
            c.receipt = input.get('receipt');
            require(handle(c.receipt), 'INVALID_REFERENCE');
            c.renew = input.get('renew') == 'true';
            return c;
        }
        require(input != null && input.size() <= 9, 'INVALID_INPUT');
        c.submissionKey = input.get('submissionKey');
        require(c.submissionKey != null && Pattern.matches('[a-fA-F0-9]{32,64}', c.submissionKey), 'INVALID_INPUT');
        if (operation == 'details') {
            require(input.size() == 2, 'INVALID_INPUT');
            c.itemRef = input.get('itemRef');
            require(handle(c.itemRef), 'INVALID_REFERENCE');
            c.mode = 'Details';
            c.pageSize = 1;
            return c;
        }
        Set<String> allowed = new Set<String>{'submissionKey','mode','category','title','year',
            'minimumScore','genre','locale','cursor'};
        for (String key : input.keySet()) {
            String value = input.get(key);
            require(allowed.contains(key) && String.isNotBlank(value) && value.length() <= 512 &&
                !Pattern.compile('[\\p{Cc}\\p{Cf}]').matcher(value).find(), 'INVALID_INPUT');
        }
        c.mode = input.get('mode');
        c.category = input.get('category');
        require(new Set<String>{'Search','Trending','Popular'}.contains(c.mode) &&
            new Set<String>{'Movie','TV Series','Anime','Manga','Video Game','All'}.contains(c.category),
            'INVALID_INPUT');
        Nexus_Settings__mdt settings = Nexus_Settings__mdt.getInstance('Default');
        c.pageSize = settings.Page_Size_Limit__c.intValue();
        require(c.pageSize > 0 && c.pageSize <= 20, 'ROUTE_DISABLED');
        c.title = input.get('title')?.replaceAll('[\\s\\p{Z}]+',' ').trim();
        if (c.mode == 'Search') {
            require(c.title != null && c.title.length() >= 2 && c.title.length() <= 100 &&
                c.title.length() >= settings.Search_Min_Length__c &&
                c.title.length() <= settings.Search_Max_Length__c, 'INVALID_INPUT');
        } else {
            require(c.title == null, 'INVALID_INPUT');
        }
        if (input.containsKey('year')) {
            require(Pattern.matches('[1-9][0-9]{0,3}', input.get('year')), 'INVALID_INPUT');
            c.year = Integer.valueOf(input.get('year'));
        }
        if (input.containsKey('minimumScore')) {
            require(Pattern.matches('([0-9]|10)(\\.[0-9]{1,2})?', input.get('minimumScore')), 'INVALID_INPUT');
            c.minimumScore = Decimal.valueOf(input.get('minimumScore')).setScale(2);
            require(c.minimumScore <= 10, 'INVALID_INPUT');
        }
        c.genre = input.get('genre');
        c.locale = input.get('locale');
        require(c.locale == null || Pattern.matches('[a-z]{2}(-[A-Z]{2})?',c.locale), 'INVALID_INPUT');
        require(c.genre == null || (c.genre.length() <= 80 &&
            Pattern.matches('[\\p{L}0-9 &-]+',c.genre)), 'INVALID_INPUT');
        c.cursor = input.get('cursor');
        require(c.cursor == null || (handle(c.cursor) && c.category != 'All'), 'INVALID_REFERENCE');
        return c;
    }
}
