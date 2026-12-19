# Nexus architecture

Review editions are [SRS v1.4](Nexus_SRS_v1.4.md) and [Data Model v1.2.1](Nexus_Data_Model_v1.2.1.md). All services are planned.

## Application layers

Proposed LWC hierarchy, grouped by responsibility rather than final navigation labels.

```text
Nexus shell
├── Discovery → search results → title details → library and rating controls
├── Library → progress editor, collections, release calendar
├── Community → profile, follow requests, feed → comments and likes
├── Shared watchlists → participants, titles and votes
├── Insights → recommendations, dashboard and Wrapped
└── Inbox → notifications and authorized moderation actions
```

LWCs send intent to small Apex controllers. Controllers validate input and return only approved fields. Services authorize the operation, enforce invariants and coordinate queries or writes. Query helpers select bounded data under the [access rules](SECURITY_DESIGN.md). Provider adapters translate external payloads into a common catalogue representation.

## Domain and service map

The 24 planned objects below use their API names without the common `__c` suffix. Service names follow SRS §7.3.

| Services or responsibility | Records and relationships |
| --- | --- |
| Profile access | Nexus_Profile links to Salesforce User through a lookup |
| EntertainmentCatalogueService, CalendarService | Entertainment_Item and Entertainment_Genre joined through Entertainment_Item_Genre. Calendar uses item category and release date |
| UserLibraryService, RatingService, RecommendationService | User_Library and User_Rating link user and item independently. User_Preference supplies recommendation inputs |
| FollowService, ActivityFeedService | User_Follow links requester to recipient. Activity_Like and Activity_Comment belong to Activity |
| CollectionService | Collection contains Collection_Item rows referencing catalogue items |
| WatchlistService | Shared_Watchlist owns Watchlist_Participant and Watchlist_Item rows. Watchlist_Vote belongs to a watchlist item |
| NotificationService, ModerationService | Nexus_Notification links to recipient. Moderation_Action records decisions on Content_Report |
| API_ManagementService, API_CacheService, API_QuotaService, EntertainmentIntegrationService | API_Cache stores permitted results, API_Usage tracks budgets and API_Request_Log holds sanitized diagnostics |
| AnalyticsService | Nexus_Analytics_Snapshot stores daily aggregates per user |

Use User lookups for user references. Review the exact relationship types in Data Model §5 before building. A profile is a presentation record. Salesforce User remains the identity for authorization.

## Authorization and service boundaries

NexusAccessService evaluates view and edit separately, checks accepted viewer-to-author follows, active watchlist membership, moderator authority and related-record visibility. Check active Nexus membership, object and field permissions, sharing and action scope on every path. Deny by default. Never infer authority from profile names or hardcoded IDs.

Controllers call NexusAccessService before domain operations. FollowService and WatchlistService maintain membership and shares. UserLibraryService records private transitions. RatingService filters aggregate inputs. ModerationService owns restrictions and invalidates visibility on changes. AnalyticsService combines events and snapshots. API_ManagementService coordinates cache claims, API_QuotaService reservations and EntertainmentIntegrationService dispatch.

Construct keys such as TMDB:MOVIE:12345, TMDB:TV:12345, RAWG:GAME:12345, ANILIST:ANIME:12345 and ANILIST:MANGA:12345. Normalize provider and resource type, retain the native identifier exactly and reject ambiguous or oversized keys. Do not merge by title similarity. No mapping object is proposed.

## Search and detail requests

1. Controller authenticates the caller's Nexus access and validates category, endpoint and parameters. Route Movies and TV Series to TMDB, Video Games to RAWG, and Anime and Manga to permitted providers. Preserve the requested category across normalization.
2. API_ManagementService checks provider availability and permitted cache use. Key by provider, endpoint and normalized parameters. A fresh hit returns immediately without charging quota. Coalesce concurrent identical misses.
### Provider evidence

Source review dated 20 December 2026 (Asia/Kolkata). These are external restrictions or documented uncertainties. Recheck before enabling providers and when policies or responses change. Apply the strictest applicable provider, endpoint and internal controls.

TMDB • approximate throughput. The former 40 requests per 10 seconds rule was disabled. The approximate upper range of 40 requests per second can change. No fixed monthly quota was established here. https://developer.themoviedb.org/docs/rate-limiting

TMDB • attribution. Use an approved logo and the required notice in About or Credits. https://developer.themoviedb.org/docs/faq

RAWG • plan allowance and attribution. The free personal/hobby tier allows up to 20,000 requests per month. Provide attribution and an active backlink on every page using its data. https://rawg.io/apidocs

AniList • normal and degraded throughput. The guide lists 90 requests per minute normally and warns of a temporary 30 per minute ceiling. Observe temporary limits. Keep the adapter disabled pending terms and permission validation. https://docs.anilist.co/guide/rate-limiting

AniList • use restrictions. Retain the tracker permission gate and prohibit mass collection or backup use. Revalidate terms before activation. The terms page could not be independently retrieved in this review. https://docs.anilist.co/guide/terms-of-use

Kitsu • unknown quotas. The anime documentation repository was identified, but no numeric monthly or per-second ceiling was verified. Use https://kitsu.io/api/edge for the anime catalogue, never CGWire’s production-management API. Verify live responses and provider terms before activation. https://github.com/hummingbird-me/api-docs

MangaDex • historical IP and endpoint restrictions. Published guidance starts at 5 requests per second per IP, with further endpoint limits. Recheck current rules and shared IP conditions. Historical source reviewed at https://gitlab.com/mangadex-pub/mangadex-api-docs/-/blob/4d25c46c7df46c8c8be5f0384262b26ef66ae77c/rate-limits.md

### Nexus internal controls

| Provider | Internal monthly budget | Initial Nexus pacing |
| --- | --- | --- |
| TMDB | 5,000 | 5 requests/second |
| RAWG | 16,000 | 2 requests/second |
| AniList | 5,000 | 20 requests/minute |
| Kitsu | 5,000 provisional | Conservative, configurable. No fixed value approved |
| MangaDex | 5,000 provisional | 1 request/second |

Configure all internal budgets and pacing through API_Provider_Config__mdt. These are Nexus controls only. A provider without a documented monthly limit still has a Nexus budget. Unknown limits never imply unlimited usage.

Nexus_Settings__mdt defines 100 actual external requests per user daily and 1,000 monthly across all providers combined. Omit provider from both user keys. Background refreshes consume provider capacity only. An interactive request remains user-initiated when queued. A cache hit costs neither budget.

### Reservation and recovery

1. Check authorization and permitted cache freshness. Deduplicate simultaneous misses by provider, endpoint, normalized parameters and response scope. A unique active digest on API_Request_Log__c elects one initiating request. Joiners recheck access and reuse the result without a second charge. Hold the claim through backoff until final settlement.

2. Create missing API_Usage__c rows by unique key, resolving concurrent inserts before proceeding. Lock provider pacing, monthly provider and applicable user rows in consistent key order. Recheck cache, circuit, time window, committed plus reserved counts and dispatch slot. Reserve all applicable units and enqueue atomically or roll back. Unused reservations expire after five minutes.

3. Under lock, bind a single job ID to the attempt and commit before callout. Reject stale workers and revalidate expiry, period, pace and circuit before sending. Re-reserve unsent work crossing a window. Never hold a database lock over the network. Keep one logical ID across attempts and a distinct unique attempt key per send.

4. Settle once under lock. The first actual interactive send converts one daily and one monthly user hold to committed usage even on failure. Automatic retries never reserve or charge additional user units, including across a reset. Every outbound attempt, including failed calls, HTTP 429 and retries, consumes a separate internal provider unit and pacing slot. Reconcile external billing against provider evidence. Never assume failures are free.

5. Allow at most two automatic retries after the initial send for eligible transient failures only. For HTTP 429 respect Retry-After and any longer provider delay. Use bounded exponential backoff with jitter. Recheck cache and acquire fresh provider capacity before each retry. Never retry authentication, validation or other permanent failures. Repeated transient failures open a provider circuit. Pause calls until cooldown, permit one paced recovery probe and close on success or reopen on failure.

6. Recovery sweeps expired leases and failed jobs under lock. Fence stale jobs, release proven unused holds and reconcile late results idempotently. For uncertain delivery keep a separate Unknown accounting hold pending evidence. Do not refund or replay automatically. Reconcile confirmed sends once and release only confirmed unsent capacity. Clear the active digest on terminal resolution.

## Background work

Scheduled Apex selects due catalogue refreshes and daily analytics work. Queueable Apex handles callouts, heavier manual recalculations and deferred notifications. Use Batch Apex only when volumes justify it. Keep inexpensive metrics live. Upsert snapshots by user and date for historical charts and Wrapped. Avoid copying full personal records. Use Platform Cache only when available and suitable for the provider's retention rules.

Record meaningful changes as private Activity__c events in the same transaction as the change. Capture actor, item, event time and applicable before/after status, progress, unit, volume or rating values. Skip no-op saves. Keep history private even when publishing an approved activity projection. Never include notes, tags or review text. Consider Library_History__c only if independent retention, audit integrity or scale requires separation and approval.

Use Asia/Kolkata for daily snapshots, monthly reporting, activity periods and Nexus Wrapped. Convert each Salesforce DateTime instant to the reporting zone before deriving a date. Use inclusive local starts and exclusive next-period boundaries independent of viewer and job settings. For example, 18:30 UTC on 31 December starts 1 January in Kolkata. Leave date-only values unchanged.

Count distinct completed Entertainment_Item__c identities per user across retained history. Record every genuine transition back to completion as a separate private Activity__c event for trends and Wrapped. A repeat, even after removal and re-addition, never increments the lifetime unique total. Group by user and stable item reference, never the replaceable library entry. Preserve previous and new status, units and progress. Historical events never automatically enter the feed.

Upsert one cumulative snapshot per user and date. Store compact totals and the current personal average, never full library rows or review text. Use dated private events for monthly activity counts and annual completion transitions, counting each qualifying transition once. Rank categories by period activity and derive genre frequency from linked titles. Compare dated averages for rating trends. Wrapped combines these period results with year-end totals. Do not sum daily cumulative totals.

Removing a library entry ends current membership and shared access. Preserve dated, owner-only facts with the item reference and clear the removed source lookup. Deleting review text removes the text without changing a retained score. Deleting the score excludes it from current statistics and community results. Record the removal and retain previous closed snapshots and numeric events for private historical analysis. Never recreate deleted text. A hidden or missing source cannot produce a shared event.

Require Nexus_User for standard membership with Nexus_Access. Catalogue management requires Nexus_Admin and Nexus_Manage_Catalogue. Integration configuration requires Nexus_Admin and Nexus_Manage_Configuration. Moderation requires Nexus_Moderator and Nexus_Moderate_Content. Verify both the assigned permission set and matching custom permission on privileged paths. Administration alone grants no moderation or private-content access. Assign operational ownership to authorized role holders without hardcoded IDs or named administrators.

Public_Genres__c stores only explicitly selected Entertainment_Genre__c references. Validate type, existence and access on save and read, deduplicate and return labels only. Ignore stale references. Never infer public choices from library genres or private preferences. User_Library__c.Show_As_Public_Favourite__c is a Checkbox defaulting to false. Require this flag, Is_Favourite__c and Public visibility together. Opt-in never changes visibility or grants access to the library row, notes or tags.

Only active participants may Upvote or Downvote. Recheck membership on insert and edit. Upsert by unique Vote_Key__c (watchlist item and user) so changing a vote replaces the existing choice.
