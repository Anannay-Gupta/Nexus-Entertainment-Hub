NEXUS

# Salesforce Data Model

Logical architecture, custom objects, fields, relationships and security

Version 1.1  •  Architecture review  •  24 objects

## 1. Purpose and scope

This document defines the proposed Salesforce data model for Nexus, a private, friends-only entertainment discovery and tracking platform. It translates the agreed product requirements into Salesforce objects, fields, relationships, key constraints and security considerations. It is an implementation baseline, not a final metadata deployment package; field lengths, picklist values and provider-specific retention rules should be validated during build.

### 1.1 Product categories

Movies

TV Series

Anime

Manga

Video Games

Anime and Manga remain separate categories across catalogue metadata, personal tracking, ratings, recommendations and the release calendar.

### 1.2 Design principles

Separate shared catalogue metadata from each user's personal library, ratings and social activity.

Use provider identifiers and composite unique keys to prevent duplicate catalogue and user-owned records.

Do not automatically add a searched title to a user's personal library.

Keep provider ratings, Nexus community ratings and a user's personal rating independent.

Enforce privacy and relationship access in Apex/server-side logic, not only in the LWC interface.

Centralise external API access, caching, quota management, retries and logging in Apex services.

Keep the initial model appropriately lean for a small, non-commercial Salesforce-user community.

## 2. High-level logical domains

| Domain | Responsibility | Primary objects |
| --- | --- | --- |
| Identity & profile | Public Nexus identity mapped to a Salesforce user. | Nexus_Profile__c |
| Catalogue | Shared title records and genre classification. | Entertainment_Item__c; Entertainment_Genre__c; Entertainment_Item_Genre__c |
| Personal experience | User-specific status, progress, favourites, ratings and reviews. | User_Library__c; User_Rating__c; User_Preference__c |
| Social graph & feed | Approval-based follows and user-generated activities. | User_Follow__c; Activity__c; Activity_Like__c; Activity_Comment__c |
| Collections & groups | Personal collections and collaborative watchlists. | Collection__c; Collection_Item__c; Shared_Watchlist__c; Watchlist_Participant__c; Watchlist_Item__c; Watchlist_Vote__c |
| Notifications & moderation | In-app alerts, reporting and moderator actions. | Nexus_Notification__c; Content_Report__c; Moderation_Action__c |
| Integration platform | Provider cache, quota counters and diagnostics. | API_Cache__c; API_Usage__c; API_Request_Log__c |
| Analytics | Dated user metrics for trends and Nexus Wrapped. | Nexus_Analytics_Snapshot__c |

## 3. Object inventory

| API name | Purpose |
| --- | --- |
| Nexus_Profile__c | Public profile identity for one Salesforce user. |
| Entertainment_Item__c | Shared catalogue record for a movie, series, anime, manga or game. |
| Entertainment_Genre__c | Reusable genre taxonomy, category-specific where needed. |
| Entertainment_Item_Genre__c | Junction between a catalogue item and a genre. |
| User_Library__c | One user's tracking record for one entertainment item. |
| User_Rating__c | One user's rating and optional review for one entertainment item. |
| User_Preference__c | Recommendation and discovery preferences for a user. |
| User_Follow__c | One directed follow request/relationship between two users. |
| Activity__c | Feed activity with explicit visibility and optional related content. |
| Activity_Like__c | A user's like on an activity. |
| Activity_Comment__c | A user's comment on an activity. |
| Collection__c | A user's curated collection. |
| Collection_Item__c | Titles contained in a collection. |
| Shared_Watchlist__c | Collaborative list owned by its creator. |
| Watchlist_Participant__c | A user participating in a shared watchlist. |
| Watchlist_Item__c | A title proposed or selected in a shared watchlist. |
| Watchlist_Vote__c | A participant's vote on a watchlist item. |
| Nexus_Notification__c | In-app notification for a user. |
| Content_Report__c | A report against a supported Nexus content record. |
| Moderation_Action__c | An auditable moderator action against reported content. |
| API_Cache__c | Provider response/cache entry, subject to provider terms. |
| API_Usage__c | Quota counter for a user or global provider scope. |
| API_Request_Log__c | Operational log for provider requests. |
| Nexus_Analytics_Snapshot__c | Dated aggregate metrics for one user. |

## 4. Detailed object definitions

The 24 objects are unchanged. New supporting fields are proposed implementation details except for the required user keys and volume fields. Review the choices in §11 before implementation.

Field types below are recommended Salesforce field types. Standard fields such as Id, OwnerId, CreatedDate and LastModifiedDate are omitted unless they are especially relevant. Lookup(User) means a Lookup Relationship to the standard Salesforce User object.

### 4.1 Nexus_Profile__c — Nexus user profile

| Field API name | Recommended type | Purpose / notes |
| --- | --- | --- |
| User__c | Lookup(User), required | One profile per Salesforce user. |
| Nexus_Username__c | Text(30), required, Unique (case-insensitive) | Public Nexus handle; enforce normalised uniqueness. |
| Display_Name__c | Text(80) | Name shown in the interface. |
| Bio__c | Long Text Area (up to 1,000) | Optional public biography. |
| Profile_Image_URL__c | URL | External image URL; validate provider/host policy. |
| Is_Profile_Active__c | Checkbox, default true | Allows profile deactivation without deleting identity. |
| User_Key__c | Text(18), Unique, External ID | Server derives canonical 18-character User ID. Reject client changes and duplicate provisioning. |
| Public_Genres__c | Long Text Area | Proposed explicit selection of validated genre references. Empty by default. Resolve to labels only. Never copy private preferences. |

### 4.2 Entertainment_Item__c — shared catalogue

| Field API name | Recommended type | Purpose / notes |
| --- | --- | --- |
| Title__c | Text(255), required | Canonical display title. |
| Alternative_Title__c | Text(255) | Optional alternate/localised title. |
| Category__c | Picklist: Movie, TV Series, Anime, Manga, Video Game | Keep Anime distinct from TV Series and Manga. |
| Release_Date__c | Date | One agreed global/initial release date for calendar use. |
| Description__c | Long Text Area | Basic synopsis/description, subject to provider terms. |
| Artwork_URL__c | URL | Artwork reference; storage/display rights must be checked. |
| External_Provider__c | Picklist: TMDB, RAWG, AniList, Kitsu, MangaDex, Other | Primary source used for the record. |
| External_Provider_ID__c | Text(100) | Provider's identifier. |
| Provider_Record_Key__c | Text(150), Unique, External ID | Provider + resource type + native ID, colon-delimited. Preserve native ID case and validate total length. |
| External_Rating__c | Number(4,2) | Provider rating only; never overwrite Nexus/user ratings. |
| External_Rating_Count__c | Number(12,0) | Provider vote/review count when permitted. |
| Metadata_Last_Synced__c | Date/Time | Last successful metadata refresh. |
| Metadata_Status__c | Picklist: Basic, Detailed, Stale, Unavailable | Indicates metadata completeness/freshness. |
| Resource_Type__c | Text(40), required | Adapter-defined native resource namespace. Independent of display category. |

### 4.3 Entertainment_Genre__c — genre taxonomy

| Field API name | Recommended type | Purpose / notes |
| --- | --- | --- |
| Name | Standard Name field | Genre label. |
| Genre_Category__c | Picklist matching Nexus categories | Prevents ambiguous cross-category genre use. |
| External_Genre_ID__c | Text(100) | Provider genre identifier, if available. |
| Provider__c | Picklist: TMDB, RAWG, AniList, Kitsu, MangaDex, Nexus | Source of the genre mapping. |

### 4.4 Entertainment_Item_Genre__c — item/genre junction

| Field API name | Recommended type | Purpose / notes |
| --- | --- | --- |
| Entertainment_Item__c | Master-Detail(Entertainment_Item__c), required | Parent catalogue item. |
| Entertainment_Genre__c | Master-Detail(Entertainment_Genre__c), required | Parent genre. |
| Item_Genre_Key__c | Text(100), Unique, External ID | Composite key to prevent duplicate assignment. |

### 4.5 User_Library__c — personal tracking

| Field API name | Recommended type | Purpose / notes |
| --- | --- | --- |
| User__c | Lookup(User), required | The person whose library entry this is. |
| Entertainment_Item__c | Lookup(Entertainment_Item__c), required | The tracked title. |
| Status__c | Picklist; values depend on Category__c | Movie/TV: Watchlist, Watched. Anime: Plan to Watch, Watching, Completed, On Hold, Dropped. Manga: Plan to Read, Reading, Completed, On Hold, Dropped. Games: Backlog, Currently Playing, Completed, Abandoned. |
| Progress_Current__c | Number(8,0) | Episodes, chapters or other supported progress unit. |
| Progress_Total__c | Number(8,0) | Known total episodes/chapters when available. |
| Progress_Unit__c | Picklist: Episode, Chapter, Volume, Percent, None | Manga uses Chapter. Store volumes independently. |
| Is_Favourite__c | Checkbox, default false | Personal favourite flag. |
| Personal_Notes__c | Long Text Area | Owner only for every audience. Exclude from all shared queries and responses. |
| Tags__c | Long Text Area | Owner only for every audience. Exclude from all shared queries and responses. |
| Date_Added__c | Date/Time | When the title entered the user's library. |
| Date_Completed__c | Date | Completion date, when applicable. |
| Visibility__c | Picklist: Private, Followers, Public; default Private | Controls visibility of the library addition/activity. |
| Library_Key__c | Text(100), Unique, External ID | Composite UserId + EntertainmentItemId; guarantees one entry per user/title. |
| Volumes_Read__c | Number(8,0), optional | Manga only. Nonnegative and at most the known volume total. |
| Total_Volumes__c | Number(8,0), optional | Manga only. Nonnegative. Blank means unknown. |
| Public_Favourite__c | Checkbox, default false | Proposed explicit opt-in. Requires favourite and Public visibility. Clear on removal or reduced visibility. |

### 4.6 User_Rating__c — personal rating and review

| Field API name | Recommended type | Purpose / notes |
| --- | --- | --- |
| User__c | Lookup(User), required | Review author. |
| Entertainment_Item__c | Lookup(Entertainment_Item__c), required | Rated title. |
| Rating__c | Number(3,1), required | Personal score from 1.0 to 10.0; validate range. |
| Review__c | Long Text Area | Optional user-written review. |
| Visibility__c | Picklist: Private, Followers, Public; default Private | Controls who can view the rating/review. |
| Review_Last_Updated__c | Date/Time | Last review edit. |
| Rating_Key__c | Text(100), Unique, External ID | Composite UserId + ItemId; one rating/review per user/title. |
| Is_Hidden__c | Checkbox, default false | Proposed moderation flag. Suppress from shared reads and community statistics. |

### 4.7 User_Preference__c — user preferences

| Field API name | Recommended type | Purpose / notes |
| --- | --- | --- |
| User__c | Lookup(User), required | One preference record per user. |
| Preferred_Category__c | Multi-select Picklist or child preference records | Categories used for discovery. |
| Favourite_Genres__c | Long Text Area (initial option) | Simple initial storage; a normalised junction is preferable if querying becomes important. |
| Recommendation_Enabled__c | Checkbox, default true | Allows user to disable personalised suggestions. |
| User_Key__c | Text(18), Unique, External ID | Server derives canonical 18-character User ID. Reject client changes and duplicate provisioning. |

### 4.8 User_Follow__c — directed follow relationship

| Field API name | Recommended type | Purpose / notes |
| --- | --- | --- |
| Requester__c | Lookup(User), required | User initiating the follow. |
| Recipient__c | Lookup(User), required | User receiving the request. |
| Status__c | Picklist: Pending, Accepted, Rejected, Cancelled, Unfollowed | Current directed relationship state. |
| Requested_At__c | Date/Time | Latest request timestamp. |
| Responded_At__c | Date/Time | Latest accept/reject timestamp. |
| Last_Rejected_At__c | Date/Time | Used to enforce the retry cooldown. |
| Cooldown_Until__c | Date/Time | Default 48 hours after rejection; configurable using Custom Metadata. |
| Relationship_Key__c | Text(100), Unique, External ID | Directed key RequesterId:RecipientId; reverse direction is a separate record. |

### 4.9 Activity__c — social feed activity

| Field API name | Recommended type | Purpose / notes |
| --- | --- | --- |
| Actor__c | Lookup(User), required | User who performed the action. |
| Activity_Type__c | Picklist: Rating, Review, Library Addition, Progress Update, Collection Created, Collection Update, Completion, Status Change, Library Removal, Rating Removal | Allowed feed event types. |
| Visibility__c | Picklist: Private, Followers, Public; default Private | Activity-level audience. |
| Related_Item__c | Lookup(Entertainment_Item__c) | Optional title reference. |
| Related_Rating__c | Lookup(User_Rating__c) | Optional rating/review reference. |
| Related_Library_Entry__c | Lookup(User_Library__c) | Optional library/progress reference. |
| Related_Collection__c | Lookup(Collection__c) | Optional collection reference. |
| Activity_Message__c | Long Text Area | Optional user-authored context. |
| Is_Deleted__c | Checkbox, default false | Soft-hide activity where appropriate. |
| Previous_Status__c | Text(40) | Before the event. Owner history only. Leave null if inapplicable. |
| Previous_Progress__c | Number(8,0) | Before the event. Owner history only. Leave null if inapplicable. |
| Previous_Unit__c | Text(20) | Before the event. Owner history only. Leave null if inapplicable. |
| Previous_Volumes__c | Number(8,0) | Before the event. Owner history only. Leave null if inapplicable. |
| Previous_Rating__c | Number(3,1) | Before the event. Owner history only. Leave null if inapplicable. |
| New_Status__c | Text(40) | After the event. Owner history only. Leave null if inapplicable. |
| New_Progress__c | Number(8,0) | After the event. Owner history only. Leave null if inapplicable. |
| New_Unit__c | Text(20) | After the event. Owner history only. Leave null if inapplicable. |
| New_Volumes__c | Number(8,0) | After the event. Owner history only. Leave null if inapplicable. |
| New_Rating__c | Number(3,1) | After the event. Owner history only. Leave null if inapplicable. |
| Occurred_At__c | Date/Time, required | Server event instant for daily and period reporting. |

### 4.10 Activity_Like__c — activity likes

| Field API name | Recommended type | Purpose / notes |
| --- | --- | --- |
| Activity__c | Master-Detail(Activity__c), required | Liked activity. |
| User__c | Lookup(User), required | User who liked it. |
| Like_Key__c | Text(100), Unique, External ID | ActivityId + UserId; prevents duplicate likes. |

### 4.11 Activity_Comment__c — activity comments

| Field API name | Recommended type | Purpose / notes |
| --- | --- | --- |
| Activity__c | Master-Detail(Activity__c), required | Commented activity. |
| User__c | Lookup(User), required | Comment author. |
| Comment__c | Long Text Area, required | Comment content. |
| Is_Hidden__c | Checkbox, default false | Moderation hide flag. |

### 4.12 Collection__c — personal collections

| Field API name | Recommended type | Purpose / notes |
| --- | --- | --- |
| Created_By__c | Lookup(User), required | Collection owner. |
| Name | Standard Name field, required | Collection title. |
| Description__c | Long Text Area | Collection description. |
| Visibility__c | Picklist: Private, Followers, Public; default Private | Collection audience. |
| Cover_Image_URL__c | URL | Optional cover artwork URL. |

### 4.13 Collection_Item__c — collection membership

| Field API name | Recommended type | Purpose / notes |
| --- | --- | --- |
| Collection__c | Master-Detail(Collection__c), required | Parent collection. |
| Entertainment_Item__c | Lookup(Entertainment_Item__c), required | Included title. |
| Display_Order__c | Number(6,0) | User-defined ordering. |
| Added_At__c | Date/Time | When title was added. |
| Collection_Item_Key__c | Text(100), Unique, External ID | CollectionId + ItemId; prevents duplicates. |

### 4.14 Shared_Watchlist__c — collaborative watchlist

| Field API name | Recommended type | Purpose / notes |
| --- | --- | --- |
| Name | Standard Name field, required | Watchlist name. |
| Created_By__c | Lookup(User), required | Creator/administrator. |
| Description__c | Long Text Area | Purpose or notes. |
| Is_Active__c | Checkbox, default true | Inactive lists are archived/closed. |

### 4.15 Watchlist_Participant__c — watchlist participants

| Field API name | Recommended type | Purpose / notes |
| --- | --- | --- |
| Shared_Watchlist__c | Master-Detail(Shared_Watchlist__c), required | Parent shared list. |
| User__c | Lookup(User), required | Participant. |
| Role__c | Picklist: Creator, Participant | Creator controls participant management and deletion. |
| Joined_At__c | Date/Time | Join timestamp. |
| Participant_Key__c | Text(100), Unique, External ID | WatchlistId + UserId; one membership per user. |

### 4.16 Watchlist_Item__c — shared list titles

| Field API name | Recommended type | Purpose / notes |
| --- | --- | --- |
| Shared_Watchlist__c | Master-Detail(Shared_Watchlist__c), required | Parent shared list. |
| Entertainment_Item__c | Lookup(Entertainment_Item__c), required | Suggested/selected title. |
| Suggested_By__c | Lookup(User) | Participant who suggested it. |
| Status__c | Picklist: Suggested, Selected, Removed | Current list state. |
| Added_At__c | Date/Time | Suggestion timestamp. |

### 4.17 Watchlist_Vote__c — votes on shared titles

| Field API name | Recommended type | Purpose / notes |
| --- | --- | --- |
| Watchlist_Item__c | Master-Detail(Watchlist_Item__c), required | Item being voted on. |
| User__c | Lookup(User), required | Participant casting the vote. |
| Vote__c | Picklist: Upvote, Downvote, Yes, No | Choose one consistent voting model for the UI. |
| Vote_Key__c | Text(100), Unique, External ID | WatchlistItemId + UserId; one editable vote per participant/item. |

### 4.18 Nexus_Notification__c — in-app notifications

| Field API name | Recommended type | Purpose / notes |
| --- | --- | --- |
| Recipient__c | Lookup(User), required | Notification recipient. |
| Notification_Type__c | Picklist: Follow Request, Follow Accepted, Follow Rejected, Follow Retry Available, Like, Comment, Watchlist Invitation, Vote, Collection Interaction | Event category. |
| Message__c | Text(255) | Human-readable notification message. |
| Related_Record_Id__c | Text(18) | Optional record ID for navigation; validate object/type before use. |
| Is_Read__c | Checkbox, default false | Read state. |
| Created_At__c | Date/Time | Notification creation timestamp. |

### 4.19 Content_Report__c — user reports

| Field API name | Recommended type | Purpose / notes |
| --- | --- | --- |
| Reported_By__c | Lookup(User), required | Reporting user. |
| Reported_Record_Id__c | Text(18), required | Target record ID; polymorphic text reference. |
| Reported_Record_Type__c | Picklist: Review, Comment, Profile, Collection, Activity | Target object type; validate ID/type pairing. |
| Reason__c | Picklist: Spam, Harassment, Inappropriate Content, Impersonation, Other | Report reason. |
| Description__c | Long Text Area | Optional report detail. |
| Status__c | Picklist: Open, Reviewed, Resolved | Workflow state. |
| Assigned_Moderator__c | Lookup(User) | Moderator handling the report. |

### 4.20 Moderation_Action__c — moderation audit

| Field API name | Recommended type | Purpose / notes |
| --- | --- | --- |
| Content_Report__c | Lookup(Content_Report__c), required | Related report. |
| Moderator__c | Lookup(User), required | Moderator who took action. |
| Action_Type__c | Picklist: Dismiss, Hide Content, Restore Content, Temporary Restriction | Action performed. |
| Action_Reason__c | Long Text Area | Reason and context. |
| Action_Date__c | Date/Time | Action timestamp. |
| Affected_User__c | Lookup(User) | Restriction subject |
| Restriction_Type__c | Picklist | Posting, Commenting, Both |
| Starts_At__c | Date/Time | Inclusive start |
| Expires_At__c | Date/Time | Exclusive end after start |
| Is_Revoked__c | Checkbox, default false | Revocation ends enforcement immediately |
| Revocation_Reason__c | Long Text Area | Required on revocation |
| Revoked_By__c | Lookup(User) | Acting moderator on revocation |
| Revoked_At__c | Date/Time | Server revocation instant |

### 4.21 API_Cache__c — provider cache

| Field API name | Recommended type | Purpose / notes |
| --- | --- | --- |
| Cache_Key__c | Text(255), Unique, External ID | Normalised provider + endpoint + query/parameters key. |
| Provider__c | Picklist: TMDB, RAWG, AniList, Kitsu, MangaDex | External provider. |
| Request_Type__c | Picklist: Search, Details, Trending, Calendar, Other | Cached response category. |
| Response_Data__c | Long Text Area (or suitable large-data storage strategy) | Only data that provider terms permit Nexus to retain. |
| Expires_At__c | Date/Time | Cache expiry. |
| Last_Accessed_At__c | Date/Time | Last cache hit. |

### 4.22 API_Usage__c — quota counters

| Field API name | Recommended type | Purpose / notes |
| --- | --- | --- |
| Scope_Type__c | Picklist: User Daily, User Monthly, Provider Monthly, Provider Pacing | Counter scope. |
| Scope_Key__c | Text(100) | User ID or provider key, depending on scope. |
| Provider__c | Picklist: TMDB, RAWG, AniList, Kitsu, MangaDex | Blank for global user counters. Required for provider budgets and pacing. |
| Period_Type__c | Picklist: Daily, Monthly, Rolling | Counter period. |
| Period_Start__c | Date | Start date of the period. |
| Request_Count__c | Number(12,0), default 0 | Committed external requests. |
| Reserved_Count__c | Number(12,0), default 0 | In-flight quota reservations. |
| Usage_Key__c | Text(180), Unique, External ID | Unique scope, subject and period. No provider component for a user. See §8.1. |
| Next_Allowed_At__c | Date/Time | Proposed earliest dispatch time for this provider. |

### 4.23 API_Request_Log__c — API diagnostics

| Field API name | Recommended type | Purpose / notes |
| --- | --- | --- |
| Provider__c | Picklist: TMDB, RAWG, AniList, Kitsu, MangaDex | Provider called. |
| Request_Type__c | Text(80) or Picklist | Operation type. |
| Initiated_By__c | Lookup(User) | User for interactive calls; blank/system for scheduled jobs. |
| HTTP_Status__c | Number(3,0) | HTTP response status. |
| Requested_At__c | Date/Time | Request start. |
| Response_Time_Ms__c | Number(12,0) | Elapsed time. |
| Is_Cache_Hit__c | Checkbox | Whether request was served from cache. |
| Error_Message__c | Long Text Area | Sanitised diagnostic message; never log credentials or auth headers. |
| Attempt_Key__c | Text(80), Unique | Idempotent attempt token. New per retry. |
| In_Flight_Key__c | Text(64), Unique, optional | Digest of normalized request while active. Clear on settlement. |
| State__c | Picklist | Reserved, Dispatching, Settled, Released, Unknown |
| Lease_Until__c | Date/Time | Recovery deadline, configurable |
| Reserved_At__c | Date/Time | Identifies original counter periods |
| Job_Key__c | Text(18) | Bound queue job ID to reject stale workers |

### 4.24 Nexus_Analytics_Snapshot__c — daily analytics

| Field API name | Recommended type | Purpose / notes |
| --- | --- | --- |
| User__c | Lookup(User), required | Snapshot owner. |
| Snapshot_Date__c | Date, required | Snapshot date. |
| Movies_Watched__c | Number(8,0) | Cumulative or period metric; define consistently. |
| TV_Series_Tracked__c | Number(8,0) | Tracked series count. |
| Anime_Completed__c | Number(8,0) | Completed anime count. |
| Manga_Completed__c | Number(8,0) | Completed manga count. |
| Manga_Chapters_Read__c | Number(12,0) | Chapter progress aggregate. |
| Games_Completed__c | Number(8,0) | Completed games count. |
| Average_Personal_Rating__c | Number(4,2) | Average of the user's own ratings. |
| Snapshot_Key__c | Text(100), Unique, External ID | UserId + SnapshotDate; one snapshot per user/day. |

## 5. Relationship model

| Child object | Relationship field → parent | Type | Cardinality / intent |
| --- | --- | --- | --- |
| Nexus_Profile__c | User__c → User | Lookup | One profile per Salesforce user. |
| Entertainment_Item_Genre__c | Entertainment_Item__c → Entertainment_Item__c | Master-Detail | One item can have many genre links. |
| Entertainment_Item_Genre__c | Entertainment_Genre__c → Entertainment_Genre__c | Master-Detail | One genre can classify many items. |
| User_Library__c | User__c → User | Lookup | One user's tracking entry. |
| User_Library__c | Entertainment_Item__c → Entertainment_Item__c | Lookup | Many users can track the same item. |
| User_Rating__c | User__c → User | Lookup | One rating authored by a user. |
| User_Rating__c | Entertainment_Item__c → Entertainment_Item__c | Lookup | Many users can rate one item. |
| User_Follow__c | Requester__c / Recipient__c → User | Two Lookups | Directed relationship; reverse follow is separate. |
| Activity__c | Actor__c → User | Lookup | Activity owner. |
| Activity_Like__c | Activity__c → Activity__c | Master-Detail | Likes are children of an activity. |
| Activity_Comment__c | Activity__c → Activity__c | Master-Detail | Comments are children of an activity. |
| Collection_Item__c | Collection__c → Collection__c | Master-Detail | Collection owns its title links. |
| Collection_Item__c | Entertainment_Item__c → Entertainment_Item__c | Lookup | Catalogue title can appear in many collections. |
| Watchlist_Participant__c | Shared_Watchlist__c → Shared_Watchlist__c | Master-Detail | Participant membership belongs to a list. |
| Watchlist_Item__c | Shared_Watchlist__c → Shared_Watchlist__c | Master-Detail | Suggested titles belong to a list. |
| Watchlist_Vote__c | Watchlist_Item__c → Watchlist_Item__c | Master-Detail | Votes belong to a suggested title. |
| Nexus_Notification__c | Recipient__c → User | Lookup | Notifications belong to recipient. |
| Moderation_Action__c | Content_Report__c → Content_Report__c | Lookup | Actions are audit records for a report. |
| Nexus_Analytics_Snapshot__c | User__c → User | Lookup | Daily metrics belong to a user. |

Other relationships in the model are optional lookups from Activity__c to Entertainment_Item__c, User_Rating__c, User_Library__c and Collection__c; from Collection_Item__c and Watchlist_Item__c to Entertainment_Item__c; and from Content_Report__c to the reported target through a validated record ID/type pair.

## 6. Key constraints and validation rules

Catalogue uniqueness requires provider, resource type and provider ID. Construct keys such as TMDB:MOVIE:12345, TMDB:TV:12345, RAWG:GAME:12345, ANILIST:ANIME:12345 and ANILIST:MANGA:12345. Normalize provider and resource type, retain the native identifier exactly and reject ambiguous or oversized keys. Do not merge by title similarity. No mapping object is proposed.

Personal library uniqueness: one User_Library__c per User + Entertainment Item.

Rating uniqueness: one User_Rating__c per User + Entertainment Item; edits update the existing record.

Follow uniqueness: one directed relationship per requester/recipient pair; prevent self-follow and duplicate pending requests.

Follow cooldown: after rejection, retry is blocked until Cooldown_Until__c; default 48 hours, configurable via Custom Metadata.

Shared watchlist capacity: maximum five participants including creator. Enforce transactionally in Apex by locking the parent watchlist before adding a participant.

Watchlist voting: one current vote per participant per watchlist item; subsequent votes update the existing record.

Rating range: validate personal ratings from 1.0 to 10.0.

Progress: current progress must be zero or greater; when total is known, current progress should not exceed total unless a documented exception applies.

Category-specific status: validate status values against the related Entertainment_Item__c category in Apex/validation logic.

Visibility: default Private for library additions, ratings/reviews, collections and activities.

Soft deletion/moderation: hide content where auditability or restoration is required rather than immediately hard-deleting it.

## 7. Security and record access

The interface must not be treated as the security boundary. Apex services must verify the current user, record ownership, visibility, accepted-follow relationship and watchlist membership on every read or write.

| Data group | Suggested baseline | Access rule |
| --- | --- | --- |
| Nexus_Profile__c | Private OWD. Controlled Apex only | Profiles are discoverable; expose only approved public profile fields. Do not expose Salesforce login identifiers or private User fields. |
| Catalogue and genres | Public Read Only OWD | Shared reference data available to authenticated Nexus users. |
| Personal library and ratings | Private OWD | Owner by default; controlled sharing/query for Followers/Public visibility. |
| Collections and activities | Private OWD | Visibility is Private, Followers or Public; verify linked content visibility as well. |
| Follow relationships | Private OWD | Only requester/recipient and trusted server-side processes should access relationship details. |
| Shared watchlists | Private OWD | Only creator and active participants can read/write; creator controls membership. |
| Notifications | Private OWD | Recipient only. |
| Reports and moderation | Private OWD | Reporter receives own status only. Moderator access requires permission. |
| API cache and usage | Private/restricted | Apex integration services only; avoid exposing raw provider payloads or quota internals to clients. |
| Analytics snapshots | Private OWD | User and authorised analytics services only. |

### 7.1 Followers-only and public visibility

A public profile does not make the user's private activities, reviews or library entries public.

Followers-only content is available only to users with an Accepted directed follow relationship from viewer to content owner.

Public content may be shown on the owner's profile, but Nexus does not provide a global activity feed.

The feed is based only on accepted follows and eligible activities.

When a user unfollows another user, followers-only content access and feed visibility must be revoked.

An Activity__c record must not reveal a private related User_Rating__c, User_Library__c or Collection__c record. Check both activity visibility and referenced record visibility.

If Apex-managed sharing is used, define Apex Sharing Reasons on custom objects and implement share creation/removal when follow status changes. Consider query-time access checks for lower-volume objects to avoid excessive share rows.

### 7.2 Ownership and internal defaults

Use OwnerId and the explicit business-user lookup together on user-owned records. On insert, reassignment and automated writes derive both from the authorized subject, never the running job user. Reject mismatches. A child inherits access from its master. Retain its actor or participant lookup for attribution and enforce action rights separately. Reports are restricted operational records with Reported_By__c for attribution.

The owner column names the lookup that must equal OwnerId, the responsible service owner or the controlling master. Stewards are designated operational owners. Catalogue reads still require Nexus object permissions.

| Object | Owner or parent | Internal OWD |
| --- | --- | --- |
| Nexus_Profile__c | User__c | Private |
| Entertainment_Item__c | Catalogue steward | Public Read Only |
| Entertainment_Genre__c | Catalogue steward | Public Read Only |
| Entertainment_Item_Genre__c | Item and genre | Controlled by Parent |
| User_Library__c | User__c | Private |
| User_Rating__c | User__c | Private |
| User_Preference__c | User__c | Private |
| User_Follow__c | Requester__c | Private |
| Activity__c | Actor__c | Private |
| Activity_Like__c | Activity | Controlled by Parent |
| Activity_Comment__c | Activity | Controlled by Parent |
| Collection__c | Created_By__c | Private |
| Collection_Item__c | Collection | Controlled by Parent |
| Shared_Watchlist__c | Created_By__c | Private |
| Watchlist_Participant__c | Shared watchlist | Controlled by Parent |
| Watchlist_Item__c | Shared watchlist | Controlled by Parent |
| Watchlist_Vote__c | Watchlist item | Controlled by Parent |
| Nexus_Notification__c | Recipient__c | Private |
| Content_Report__c | Moderation steward | Private |
| Moderation_Action__c | Moderator__c | Private |
| API_Cache__c | Integration steward | Private |
| API_Usage__c | Integration steward | Private |
| API_Request_Log__c | Integration steward | Private |
| Nexus_Analytics_Snapshot__c | User__c | Private |

### 7.3 Authorization and permissions

NexusAccessService evaluates view and edit separately, checks accepted viewer-to-author follows, active watchlist membership, moderator authority and related-record visibility. Check active Nexus membership, object and field permissions, sharing and action scope on every path. Deny by default. Never infer authority from profile names or hardcoded IDs.

Use explicit sharing and user-mode operations where applicable. For cross-owner access, authorize the requested operation first, scope any necessary elevated query to the permitted records and fields, and return only allowlisted response DTOs. Use reason-specific Apex-managed shares on private watchlist parents for active participants, revoke on removal and recheck membership immediately. No direct social sharing of raw library or profile rows. Keep hierarchy grants off for sensitive user data where supported and audit broad access, reports, exports and APIs.

| Permission set | Custom permissions | Scope |
| --- | --- | --- |
| Nexus_User | Nexus_Access | Member actions within authorized records |
| Nexus_Moderator | Nexus_Moderate_Content | Supplement member access for reports, restrictions and audit |
| Nexus_Admin | Nexus_Manage_Configuration, Nexus_Manage_Catalogue | Supplement member access for settings and shared catalogue only |

Nexus_Profile__c has Private OWD. Exclude inactive profiles from discovery. A controlled Apex response may contain only Nexus username, display name, biography, profile image, explicitly selected public genre labels, explicitly public favourite titles and accepted follower and following counts. Count each direction separately. Never return Salesforce login names, IDs, private preferences, private favourites or internal fields. Resolve public titles only while favourite, expressly opted in and Public. Do not infer public genres from preferences.

Personal_Notes__c and Tags__c are owner-only at every visibility level. Select them only on an authenticated owner path. Shared library responses may include title, new status, approved progress and approved completion date. Exclude keys, personal fields and raw records from shared queries, activity text, notifications and exports. Check the source again on every read, including after an unfollow. Never rely on LWC hiding.

Keep provider, community and personal scores independent. Count one current Public score per user and title. Exclude Private, Followers, hidden, moderated and removed scores. Recalculate on edits, visibility changes, moderation, restoration and deletion. Suppress the community average below the configured eligible count. Three is proposed for review, not a fixed threshold.

Use Temporary Restriction on Moderation_Action__c. Require subject, type, start, expiry and responsible Moderator__c. On every create or edit, including automated paths, deny covered posting or commenting when any matching restriction has started, has not expired and is not revoked. Require revocation reason, moderator and time. Enforce hide and restore decisions on reads and aggregates. Reporters receive only their own submission status (Open, Reviewed or Resolved). Investigation notes, moderator identities and audit details remain restricted to authorized moderators.

## 8. Integration and API management data model

User daily and monthly limits span ALL providers. A user key contains scope, user and period only. Provider monthly keys contain provider and month. A separate pacing row per provider controls dispatch. Scheduled jobs consume only provider capacity. All listed numbers are unchanged planning examples pending approval for use. Enforce stricter provider rules.

All provider calls originate from centralised Apex services. LWCs call Nexus Apex controllers; they do not call external providers directly. API_Cache__c, API_Usage__c and API_Request_Log__c support caching, quota enforcement and operations.

| Provider | Nexus usage | Initial internal guardrail (not provider guarantee) |
| --- | --- | --- |
| TMDB | Movies and TV metadata, including anime TV entries where appropriate. | 5,000 requests/month; target pacing 5 requests/second. |
| RAWG | Video game metadata. | 16,000 requests/month; target pacing 2 requests/second. |
| AniList | Anime and Manga metadata. | 5,000 requests/month; conservative application pacing 20 requests/minute. |
| Kitsu | Supplementary anime/manga metadata. | 5,000 requests/month; target pacing 1 request/second. |
| MangaDex | Supplementary manga metadata. | 5,000 requests/month; target pacing 1 request/second. |

Planning examples across all providers combined are 100 requests per user per day and 1,000 per month.

Cache hits do not consume external request quota. Scheduled/background jobs consume provider-level quota but not a per-user quota.

Reserve quota transactionally before a callout; lock the relevant API_Usage__c row to prevent concurrent requests exceeding a budget.

Deduplicate simultaneous identical requests; use provider + endpoint + normalised parameters as the cache key.

Respect provider-specific rate limits, retention, attribution and artwork rules. Nexus guardrails never override stricter provider terms.

Handle HTTP 429 using Retry-After where supplied; use controlled exponential backoff and a circuit breaker for provider outages.

Never log API keys, bearer tokens, external credential values or authentication headers.

Persist catalogue/cache data only to the extent allowed by the relevant provider's current terms. AniList use remains a provider-terms risk to validate; private/non-commercial use should not be represented as automatic permission.

### 8.1 Reservation and recovery

1) Normalize provider, endpoint and result-affecting parameters. Check authorization and a fresh permitted cache entry first. Hits cost zero. Claim a unique active request digest on API_Request_Log__c. Concurrent callers join the same work and recheck access when retrieving results. Proposed billing assigns the single call to its initiator.

2) Create missing usage rows by unique key with bounded collision retries. Lock the pacing, provider and applicable user rows in a consistent order. Recheck cache, pacing and committed plus reserved counts under lock. If any limit fails, defer or deny without charging. Otherwise reserve one unit per budget and enqueue one bound job atomically. Roll back all changes if enqueue fails.

3) In a separate dispatch transaction verify the lease, job identity, period and provider slot under lock. Release and re-reserve if the period changed. Bind one callout worker, mark Dispatching and commit. Before sending, verify the bound job, current slot and deadline without prior DML. Serialize dispatch per provider and space subsequent attempts from actual sends. Do not hold database locks across the network.

4) On an actual outbound attempt, including HTTP errors and retries, settle once by attempt key under lock. Convert each reservation to one committed request, persist permitted cache data and release the active key. A confirmed unsent cancellation releases capacity without a charge. Respect Retry-After, bounded backoff and circuit breaking. Each retry needs a new reservation.

5) A scheduled recovery job checks expired leases and failed jobs. Release only proven unsent work after invalidating the old worker. For uncertain delivery retain the hold in Unknown, prevent duplicate dispatch and reconcile against job or provider evidence before settling or releasing. Never automatically refund or replay ambiguous attempts.

## 9. Analytics and release calendar

### 9.1 Analytics

Record meaningful changes as private Activity__c events in the same transaction as the change. Capture actor, item, event time and applicable before/after status, progress, unit, volume or rating values. Skip no-op saves. Keep history private even when publishing an approved activity projection. Never include notes, tags or review text. Consider Library_History__c only if independent retention, audit integrity or scale requires separation and approval.

Upsert one cumulative snapshot per user and date. Store compact totals and the current personal average, never full library rows or review text. Use dated private events for monthly activity counts and annual completion transitions, counting each qualifying transition once. Rank categories by period activity and derive genre frequency from linked titles. Compare dated averages for rating trends. Wrapped combines these period results with year-end totals. Do not sum daily cumulative totals.

Proposed history policy for approval: removing a library entry ends current membership and shared access. Preserve dated, owner-only facts with the item reference and clear the removed source lookup. Deleting review text removes the text without changing a retained score. Deleting the score excludes it from current statistics and community results. Record the removal and retain previous closed snapshots and numeric events only under the approved retention policy. Never recreate deleted text. A hidden or missing source cannot produce a shared event.

Calculate lightweight personal statistics live where query cost is modest.

Use scheduled daily Apex processing for heavier aggregates and write one Nexus_Analytics_Snapshot__c per user per day.

Provide a manual refresh action that queues recalculation rather than performing heavy work synchronously.

Use dated snapshots for historical charts and annual Nexus Wrapped; avoid duplicating full library or rating records in snapshot rows.

### 9.2 Release calendar

Use Entertainment_Item__c.Category__c and Release_Date__c as the initial calendar source.

Show the initial premiere date for TV Series and Anime, not individual episode releases.

For Manga, use initial publication date or a relevant volume release date according to available metadata.

Use one consistent global date rule; no country selector is in scope.

The five calendar categories are Movies, TV Series, Anime, Manga and Video Games.

## 10. Recommended implementation sequence

Phase 1 — Foundation: Create profile, catalogue, genre, library, rating and preference objects. Configure keys, relationships, picklists, permissions and baseline sharing.

Phase 2 — Catalogue and integrations: Build API management, cache, quota and logging services; integrate provider search/details; implement normalisation and permitted persistence.

Phase 3 — Personal features: Build personal library, progress tracking, favourites, ratings/reviews, collections and release calendar.

Phase 4 — Social features: Build follow requests/cooldown, notifications, feed, likes/comments, profile pages and shared watchlists.

Phase 5 — Analytics and hardening: Add recommendations, snapshots, Wrapped, moderation, security tests, governor-limit tests and deployment automation.

## 11. Decisions to confirm before creating metadata

Before Phase 1, confirm the proposed public genre reference list, separate favourite opt-in, resource-type field and steward assignments. Confirm permission boundaries and field access for the intended users.

Before tracking launches, approve retaining private numeric history and closed snapshots after removal, the retention period and reporting time zone. Decide whether repeated completions count separately.

Before publishing community ratings, confirm the configurable minimum (proposed three). Before social features, choose Yes/No or Upvote/Downvote for votes.

Before integration, confirm example quotas and pacing, reset time zone, lease duration, retry ceilings, initiator charging for shared misses and handling of unverifiable sends. Validate each provider’s terms. AniList remains disabled pending permission.

## Appendix A — Suggested Custom Metadata

| Custom Metadata Type | Suggested fields | Purpose |
| --- | --- | --- |
| API_Provider_Config__mdt | Provider, Enabled, Base URL, Daily/Monthly Budget, Requests Per Window, Window Seconds, Cache TTL, Retry Limit | Provider configuration without hard-coding values. |
| Nexus_Settings__mdt | Follow Cooldown Hours, Per-User Daily Limit, Per-User Monthly Limit, Shared Watchlist Participant Limit, Community Minimum (Number, proposed 3), Lease Duration (Number, seconds to confirm) | Central feature limits and defaults. |
| Nexus_Category_Config__mdt | Category, Provider Routing, Progress Unit, Supported Status Values | Category-specific behaviour and validation. |

## Appendix B — Important Salesforce implementation notes

Unique composite keys should be populated by Apex before insert/update; use a stable normalisation strategy and handle case consistently.

A custom object can have two Master-Detail relationships when acting as a junction object, as proposed for Entertainment_Item_Genre__c.

A Salesforce User cannot be the Master-Detail parent; use Lookup(User) for user references.

A polymorphic relationship is not available as a generic custom lookup. Report targets and notification navigation therefore use record ID plus a validated object/type value.

Use the ownership matrix in §7.2 for every write, including automation.

Use bulkified Apex, selective queries, sharing-aware service methods and CRUD/FLS enforcement. Add tests for cross-user data isolation and visibility transitions.

## Appendix C — Gap traceability

| Gap | Resolution | Model § | SRS § |
| --- | --- | --- | --- |
| GAP-01 | Ownership aligned on all writes | 7.2 | 9.2 |
| GAP-02 | Hybrid authorization and scoped sharing | 7.3 | 7.3, 9.5 |
| GAP-03 | Private profile OWD | 7.2–3 | 9.3 |
| GAP-04 | Resource-aware provider keys | 4.2, 6 | 4.1 |
| GAP-05 | Canonical user keys | 4.1, 4.7 | 8.2 |
| GAP-06 | Owner-only notes and tags | 4.5, 7.3 | 4.2 |
| GAP-07 | Structured private events | 4.9, 9.1 | 4.2 |
| GAP-08 | Independent volumes and chapters | 4.5 | 4.2 |
| GAP-09 | Eligible public scores only | 4.6, 7.3 | 4.3 |
| GAP-10 | Explicit profile selections | 4.1, 4.5 | 4.4 |
| GAP-11 | Global budgets and recovery | 4.22–23, 8.1 | 6.2, 6.6 |
| GAP-12 | Cumulative totals and dated history | 4.24, 9.1 | 4.10–11 |
| GAP-13 | Restrictions and reporter status | 4.19–20, 7.3 | 4.13, 9.2 |
