NEXUS

# Software Requirements Specification (SRS)

Version 1.4  •  Approved decisions  •  Salesforce  •  Personal, non-commercial

## 1. Project Overview

### 1.1 Purpose

Nexus is a unified entertainment discovery, tracking, rating, recommendation and social platform built on Salesforce.

It allows users to discover entertainment, maintain personal libraries, track progress, write reviews, create collections, follow other users and explore personalised recommendations.

The project will demonstrate Salesforce architecture and development capabilities through Apex, Lightning Web Components, REST integrations, asynchronous processing, security, data modelling and automation.

### 1.2 Entertainment Categories

Nexus supports five distinct categories:

Movies

TV Series

Anime

Manga

Video Games

Anime and Manga must remain separate categories throughout the application, including their metadata, tracking, ratings, recommendations and calendar entries.

### 1.3 Target Users

Salesforce users within the organisation.

The project owner and invited friends or colleagues with access to the Salesforce organisation.

Nexus is a personal, non-commercial project. External-user authentication, public registration and commercial expansion are out of scope.

## 2. Product Scope

### 2.1 Included Features

Entertainment discovery and catalogue.

Personal entertainment libraries.

Category-specific progress tracking.

Personal ratings and reviews.

Public user profiles.

Approval-based following.

Social activity feed.

Likes and comments.

Personal collections.

Collaborative watchlists.

Basic personalised recommendations.

Analytics dashboard.

Nexus Wrapped annual recap.

In-app notifications.

Lightweight moderation.

Monthly release calendar.

External API integrations.

Centralised API consumption management.

### 2.2 Excluded Features

Native mobile applications.

External authentication.

Email and external messaging notifications.

Payment processing.

Commercial subscriptions.

Automated AI moderation.

External AI recommendation services.

Episode-by-episode calendar events.

Mass importing entire entertainment catalogues.

Commercialisation.

## 3. User Interface

### 3.1 Design

Desktop-first.

Dark-only theme.

Modern entertainment-platform appearance.

Artwork, posters and visual title cards.

Modular Lightning Web Components.

Reusable UI components.

Consistent navigation.

Responsive behaviour where practical.

### 3.2 Main Navigation

Home

Discover

My Library

Calendar

Collections

Shared Watchlists

Recommendations

Social Feed

Profile

Notifications

Settings

## 4. Functional Requirements

### 4.1 Entertainment Discovery and Catalogue

Construct keys such as TMDB:MOVIE:12345, TMDB:TV:12345, RAWG:GAME:12345, ANILIST:ANIME:12345 and ANILIST:MANGA:12345. Normalize provider and resource type, retain the native identifier exactly and reject ambiguous or oversized keys. Do not merge by title similarity. No mapping object is proposed.

Users must be able to search and discover entertainment titles across all five categories.

Search Features

Search by title.

Search within a selected category.

Browse trending and popular titles.

Filter by genre.

Filter by release year.

Filter by external rating.

Paginate search results.

Open title details.

Catalogue Fields

Nexus will maintain a deliberately lightweight catalogue rather than attempting to reproduce the complete database of every external provider.

Core fields:

| Field | Description |
| --- | --- |
| Title | Primary title |
| Alternative Title | Optional alternative or original title |
| Category | Movie, TV, Anime, Manga or Game |
| Release Date | Initial global release/publication date |
| Description | Short synopsis, where available |
| Genre | Associated genres |
| Artwork URL | Poster or cover reference, subject to provider terms |
| External Provider | Source of metadata |
| External Provider ID | Unique identifier from the source |
| Last Synced | Last successful metadata update |

Additional category-specific information may be stored only where it adds meaningful functionality.

Catalogue Rules

Persist unique successful search results where provider terms permit.

Reuse records through external provider identifiers.

Prevent duplicate catalogue entries.

Search results and full-detail metadata must be distinguishable.

Do not automatically add searched titles to personal libraries.

Do not store unnecessary provider data.

Respect API-specific caching, attribution, retention and redistribution restrictions.

Do not assume artwork can be stored permanently merely because its URL was returned.

### 4.2 Personal Entertainment Library

Personal_Notes__c and Tags__c are owner-only at every visibility level. Select them only on an authenticated owner path. Shared library responses may include title, new status, approved progress and approved completion date. Exclude keys, personal fields and raw records from shared queries, activity text, notifications and exports. Check the source again on every read, including after an unfollow. Never rely on LWC hiding.

Record meaningful changes as private Activity__c events in the same transaction as the change. Capture actor, item, event time and applicable before/after status, progress, unit, volume or rating values. Skip no-op saves. Keep history private even when publishing an approved activity projection. Never include notes, tags or review text. Consider Library_History__c only if independent retention, audit integrity or scale requires separation and approval.

For Manga, store chapter progress independently from optional Volumes_Read__c and Total_Volumes__c, both Number(8,0). Reject negative values or progress above the corresponding known total. An unknown total remains blank. A volume update must not change chapters.

Each user maintains an independent library.

Movies

Watchlist

Watched

TV Series

Watchlist

Watched

Episode progress, where available

Anime

Plan to Watch

Watching

Completed

On Hold

Dropped

Manga

Plan to Read

Reading

Completed

On Hold

Dropped

Track chapters read and volumes where available.

Video Games

Backlog

Currently Playing

Completed

Abandoned

General Library Capabilities

Add and remove titles.

Update tracking status.

Update progress.

Add personal notes.

Add personal tags.

Mark favourites.

View personal tracking history.

Library records must remain independent between users.

### 4.3 Personal Ratings and Reviews

Keep provider, community and personal scores independent. Count one current Public score per user and title. Exclude Private, Followers, hidden, moderated and removed scores. Recalculate on edits, visibility changes, moderation, restoration and deletion. Suppress the community average below the configured eligible count. Set the minimum to three eligible Public scores in Nexus_Settings__mdt. Read it at runtime without hardcoding it in Apex.

Ratings and reviews are entirely user-controlled.

Requirements

Rating scale: 1–10.

Optional written review.

Edit and delete existing reviews.

One rating/review per user per title.

Updating a review must update the existing record.

No automatic ratings or reviews generated by Nexus.

Three Independent Rating Sources

External provider rating.

Nexus community aggregate rating.

Individual user's personal rating.

These sources must remain separate.

Nexus must not modify external provider scores or represent a user's personal rating as an external worldwide score.

Visibility

Each rating and review supports:

Private – visible only to the owner.

Followers – visible to accepted followers.

Public – visible to users who can access the public profile.

Private is the default.

Visibility must be enforced server-side.

### 4.4 Public User Profiles

Nexus_Profile__c has Private OWD. Exclude inactive profiles from discovery. A controlled Apex response may contain only Nexus username, display name, biography, profile image, explicitly selected public genre labels, explicitly public favourite titles and accepted follower and following counts. Count each direction separately. Never return Salesforce login names, IDs, private preferences, private favourites or internal fields. Resolve public titles only while favourite, expressly opted in and Public. Do not infer public genres from preferences.

Public_Genres__c stores only explicitly selected Entertainment_Genre__c references. Validate type, existence and access on save and read, deduplicate and return labels only. Ignore stale references. Never infer public choices from library genres or private preferences. User_Library__c.Show_As_Public_Favourite__c is a Checkbox defaulting to false. Require this flag, Is_Favourite__c and Public visibility together. Opt-in never changes visibility or grants access to the library row, notes or tags.

Every Nexus user has a public profile.

Profile Information

Unique Nexus username.

Display name.

Profile image.

Bio.

Explicitly selected public genres.

Explicitly public favourite titles.

Public ratings and reviews.

Public collections.

Follower count.

Following count.

Profile Rules

Profiles are public and discoverable.

Users can view basic profile information without following.

Profile visibility is independent of individual activity visibility.

Private content remains private.

Followers-only content is available only to accepted followers.

Public profiles do not make every rating, review or collection public.

Salesforce Identity

Profiles will be represented by a dedicated Nexus_Profile__c record linked to Salesforce User.

This is preferred over exposing Salesforce User records directly because it provides a controlled profile data model and a clearer public/private field boundary.

Proposed profile fields:

User__c

Nexus_Username__c

Display_Name__c

Bio__c

Profile_Image_URL__c

The Nexus username must be unique and case-insensitive where supported.

Salesforce login usernames must never be displayed as public Nexus identities.

### 4.5 Following and Social Relationships

Following is unidirectional and approval-based.

Follow Workflow

User A visits User B's public profile.

User A sends a follow request.

User B receives an in-app notification.

User B accepts or rejects the request.

If accepted, A becomes a follower of B.

If rejected, no follow relationship is created.

Relationship Rules

Following is not automatically reciprocal.

Accepting A's request does not make B follow A.

B must separately request to follow A.

If both requests are accepted, two independent directed relationships exist.

Rejected requests do not affect follower counts.

Rejected requests do not grant feed or followers-only access.

Users can unfollow.

Users can cancel pending requests.

Duplicate pending requests are prohibited.

Rejected Request Cooldown

The default cooldown is 48 hours.

Requirements:

Cooldown duration is configurable through Custom Metadata.

A rejected request cannot be immediately resubmitted.

The requester receives an in-app notification when eligible to request again.

A new request follows the normal approval process.

No automatic follow relationship is created after cooldown expiry.

The system must retain sufficient request history to enforce cooldowns and prevent duplicate or abusive requests.

### 4.6 Social Activity Feed

The social feed is based strictly on accepted follow relationships.

Eligible Activities

New ratings and reviews.

Titles added to collections.

Entertainment completion updates.

Progress updates.

Other approved entertainment-related activities.

Access Rules

No global activity feed.

Public activities may appear on public profiles.

Followers-only activities are visible only to accepted followers.

Private activities are visible only to their owner.

Unfollowing removes the user's activities from the viewer's eligible feed.

Rejected follow requests grant no feed access.

Interactions

Like eligible activities.

Comment on eligible activities.

Remove own likes and comments where permitted.

All feed access and interaction checks must be performed server-side.

### 4.7 Collections

Users can create personal entertainment collections.

Examples:

My Top 10 Movies.

Favourite Anime.

Best Psychological Thrillers.

Games to Complete.

Features

Create, edit and delete collections.

Add and remove titles.

Add descriptions.

Set cover artwork.

Browse eligible public collections.

Like and comment on eligible collections.

Visibility

Private

Followers

Public

Private is the default.

### 4.8 Shared Watchlists

Nexus supports collaborative watchlists for small groups.

Features

Create a shared watchlist.

Invite participants.

Add and remove titles.

Suggest titles.

Vote on suggested titles.

View participant activity.

Rules

Maximum five participants, including the creator.

All participants can add and remove titles.

All participants can suggest titles.

Only active participants may Upvote or Downvote. Recheck membership on insert and edit. Upsert by unique Vote_Key__c (watchlist item and user) so changing a vote replaces the existing choice.

The creator manages participants.

The creator can delete the entire watchlist.

Only authorised participants may access shared watchlists.

### 4.9 Recommendations

Recommendations are a discovery feature, not a rating or review feature.

Nexus will suggest titles that a user may enjoy based on information already available in their personal library and preferences.

Inputs

Favourite genres.

Personal ratings.

Completed titles.

Watch/read/play history.

Similar title metadata.

User-selected preferences.

Initial Recommendation Behaviour

The first version will use straightforward rules:

Match titles against the user's favourite genres.

Suggest titles similar to highly rated titles.

Suggest titles from categories the user actively enjoys.

Exclude titles already completed or already present in the user's library where appropriate.

Use provider-supplied related-title information where available.

Recommendations will not automatically rate titles, write reviews or change user records.

No complex scoring engine, machine learning model or external AI service is required for the first release.

### 4.10 Analytics Dashboard

Use Asia/Kolkata for daily snapshots, monthly reporting, activity periods and Nexus Wrapped. Convert each Salesforce DateTime instant to the reporting zone before deriving a date. Use inclusive local starts and exclusive next-period boundaries independent of viewer and job settings. For example, 18:30 UTC on 31 December starts 1 January in Kolkata. Leave date-only values unchanged.

Count distinct completed Entertainment_Item__c identities per user across retained history. Record every genuine transition back to completion as a separate private Activity__c event for trends and Wrapped. A repeat, even after removal and re-addition, never increments the lifetime unique total. Group by user and stable item reference, never the replaceable library entry. Preserve previous and new status, units and progress. Historical events never automatically enter the feed.

Upsert one cumulative snapshot per user and date. Store compact totals and the current personal average, never full library rows or review text. Use dated private events for monthly activity counts and annual completion transitions, counting each qualifying transition once. Rank categories by period activity and derive genre frequency from linked titles. Compare dated averages for rating trends. Wrapped combines these period results with year-end totals. Do not sum daily cumulative totals.

Removing a library entry ends current membership and shared access. Preserve dated, owner-only facts with the item reference and clear the removed source lookup. Deleting review text removes the text without changing a retained score. Deleting the score excludes it from current statistics and community results. Record the removal and retain previous closed snapshots and numeric events for private historical analysis. Never recreate deleted text. A hidden or missing source cannot produce a shared event.

Each user will have a personal analytics dashboard.

Metrics

Total movies watched.

TV series tracked.

Anime completed.

Manga completed.

Manga chapters read.

Games completed.

Favourite genres.

Highest-rated titles.

Average personal rating.

Monthly activity.

Comparison of personal and community ratings.

Refresh Strategy

Nexus will use a hybrid analytics architecture.

Daily scheduled refresh

Recalculate heavier statistics.

Update user analytics snapshots.

Prepare annual recap data.

Reduce repeated expensive aggregate queries.

Manual refresh

Users can trigger a dashboard refresh.

The refresh will queue asynchronous recalculation where required.

Users should see the last successful refresh time.

A refresh must not create duplicate snapshots.

Live calculations

Smaller personal statistics may be calculated dynamically.

Newly created ratings and library changes should be reflected promptly where practical.

The dashboard must not rely exclusively on yesterday's snapshot.

Analytics Data

A Nexus_Analytics_Snapshot__c object will store daily per-user summary data where appropriate.

Historical snapshots can support monthly and yearly activity trends.

### 4.11 Nexus Wrapped

An annual entertainment recap will display:

Most-used entertainment categories.

Favourite genres.

Most-rated titles.

Highest-rated titles.

Completed titles.

Monthly activity trends.

Similar-taste insights, where sufficient data exists.

Wrapped will use the user's own Nexus activity and analytics snapshots.

### 4.12 Notifications

Notifications are strictly in-app.

Email and external messaging notifications are excluded.

Interface

Notification bell.

Unread count.

Notification dropdown or page.

Mark individual notification as read.

Mark all as read.

Clear or delete notifications.

Events

New follow request.

Follow request accepted or rejected.

Eligibility to resend a rejected follow request.

Shared watchlist invitation.

Likes and comments.

Collection interactions.

Watchlist votes and collaboration events.

Follow-request notifications must allow the recipient to accept or reject.

### 4.13 Moderation

Use Temporary Restriction on Moderation_Action__c. Require subject, type, start, expiry and responsible Moderator__c. On every create or edit, including automated paths, deny covered posting or commenting when any matching restriction has started, has not expired and is not revoked. Require revocation reason, moderator and time. Enforce hide and restore decisions on reads and aggregates. Reporters receive only their own submission status (Open, Reviewed or Resolved). Investigation notes, moderator identities and audit details remain restricted to authorized moderators.

Lightweight moderation will support the personal community.

Reportable Content

Reviews.

Comments.

Profiles.

Collections.

Spam.

Harassment or inappropriate behaviour.

Report Statuses

Open

Reviewed

Resolved

Moderator Capabilities

Review reports.

Dismiss reports.

Hide inappropriate content.

Restore content.

Temporarily restrict posting or commenting.

Record moderation actions and reasons.

Automated AI moderation and complex appeals are excluded.

### 4.14 Release Calendar

Nexus will provide a monthly release calendar.

Interface

Display all days of the selected month.

Previous and next month navigation.

Highlight the current day.

Display events on release dates.

Open the relevant title when an event is selected.

Categories

Movies

TV Series

Anime

Manga

Video Games

Release Rules

One global release date per title.

No country selector.

TV series and anime appear on initial premiere date only.

No episode-specific entries.

Manga uses initial publication date or relevant volume release date.

Where regional dates differ, use a consistent documented global-date selection rule.

## 5. External API Providers

### 5.1 Provider List

The intended provider set is:

| Provider | Purpose | Implementation status |
| --- | --- | --- |
| TMDB | Movies and TV series | Planned |
| RAWG | Video games | Planned |
| AniList | Anime and manga metadata | Permission-dependent |
| Kitsu | Anime and manga metadata | Planned, subject to terms verification |
| MangaDex | Manga metadata | Planned, subject to terms verification |

Provider Rules

TMDB

Non-commercial usage must follow its attribution requirements.

Display the approved TMDB logo.

Include the required non-endorsement notice in the About/Credits section.

Respect data and image usage restrictions.

RAWG

Personal and hobby use must follow its attribution requirements.

Provide an active RAWG link on pages using its data.

Do not redistribute RAWG data as a separate service.

Free personal plan currently advertises up to 20,000 requests per month.

AniList

Retain an integration adapter in the planned provider architecture.

Public anime and manga metadata is available through its GraphQL API.

Its current terms prohibit use in competing anime/manga list or tracker services without authorisation.

Nexus's use must therefore be treated as permission-dependent.

Do not activate the provider for Nexus tracker functionality unless permission is obtained or the provider's terms change.

Do not use AniList as a backup or data storage service.

Do not mass collect its data.

Kitsu

Retain as an anime/manga metadata candidate.

Verify the correct anime/manga API, current service terms, caching and data-retention permissions before implementation.

Do not confuse unrelated Kitsu production-management API documentation with the anime catalogue API.

MangaDex

Use for manga metadata where permitted.

Provide required attribution.

Do not serve manga chapters or scanlation content in the initial Nexus release.

Respect provider request limits and content restrictions.

Provider integrations must remain modular so one provider can be disabled or replaced without changing the entire application.

## 6. API Consumption Management

Centralised API management is mandatory.

### 6.1 Architecture

All external requests must pass through the API management layer.

Responsibilities:

Provider routing.

Cache lookup.

Request validation.

Duplicate request prevention.

Per-user request limits.

Global provider quota management.

Request logging.

Retry handling.

Response normalisation.

No direct external API callouts from LWC.

### 6.2 Nexus quotas and provider evidence

### Provider evidence

Source review dated 20 December 2026 (Asia/Kolkata). These are external restrictions or documented uncertainties. Recheck before enabling providers and when policies or responses change. Apply the strictest applicable provider, endpoint and internal controls.

TMDB • approximate throughput. The former 40 requests per 10 seconds rule was disabled. The approximate upper range of 40 requests per second can change. No fixed monthly quota was established here. https://developer.themoviedb.org/docs/rate-limiting

TMDB • attribution. Use an approved logo and the required notice in About or Credits. https://developer.themoviedb.org/docs/faq

RAWG • plan allowance and attribution. The free personal/hobby tier allows up to 20,000 requests per month. Provide attribution and an active backlink on every page using its data. https://rawg.io/apidocs

AniList • normal and degraded throughput. The guide lists 90 requests per minute normally and warns of a temporary 30 per minute ceiling. Observe temporary limits. Keep the adapter disabled pending terms and permission validation. https://docs.anilist.co/guide/rate-limiting

AniList • use restrictions. Retain the tracker permission gate and prohibit mass collection or backup use. Revalidate terms before activation. The terms page could not be independently retrieved in this review. https://docs.anilist.co/guide/terms-of-use

Kitsu • unknown quotas. The anime documentation repository was identified, but no numeric monthly or per-second ceiling was verified. Use https://kitsu.io/api/edge for the anime catalogue, never CGWire’s production-management API. Verify live responses and provider terms before activation. https://github.com/hummingbird-me/api-docs

MangaDex • historical IP and endpoint restrictions. Published guidance starts at 5 requests per second per IP, with further endpoint limits. Recheck current rules and shared IP conditions. Historical source reviewed at https://gitlab.com/mangadex-pub/mangadex-api-docs/-/blob/4d25c46c7df46c8c8be5f0384262b26ef66ae77c/rate-limits.md

### 6.3 Nexus internal controls

| Provider | Internal monthly budget | Initial Nexus pacing |
| --- | --- | --- |
| TMDB | 5,000 | 5 requests/second |
| RAWG | 16,000 | 2 requests/second |
| AniList | 5,000 | 20 requests/minute |
| Kitsu | 5,000 provisional | Conservative, configurable. No fixed value approved |
| MangaDex | 5,000 provisional | 1 request/second |

Configure all internal budgets and pacing through API_Provider_Config__mdt. These are Nexus controls only. A provider without a documented monthly limit still has a Nexus budget. Unknown limits never imply unlimited usage.

Nexus_Settings__mdt defines 100 actual external requests per user daily and 1,000 monthly across all providers combined. Omit provider from both user keys. Background refreshes consume provider capacity only. An interactive request remains user-initiated when queued. A cache hit costs neither budget.

### 6.4 Caching

Shared cache across users.

Reuse existing catalogue data.

Avoid repeated external requests for identical queries.

Configurable cache expiry.

Configurable refresh intervals.

Separate search-result cache and full-detail cache.

Respect each provider's storage and retention terms.

Use Platform Cache where available.

Use persistent cache only where provider terms permit.

### 6.5 Request Optimisation

Debounce search.

Minimum search query length.

Pagination.

Provider-specific routing.

Duplicate request prevention.

Avoid external calls when valid cached data is available.

Use bulk or combined queries where supported.

### 6.6 Quota management and recovery

1. Check authorization and permitted cache freshness. Deduplicate simultaneous misses by provider, endpoint, normalized parameters and response scope. A unique active digest on API_Request_Log__c elects one initiating request. Joiners recheck access and reuse the result without a second charge. Hold the claim through backoff until final settlement.

2. Create missing API_Usage__c rows by unique key, resolving concurrent inserts before proceeding. Lock provider pacing, monthly provider and applicable user rows in consistent key order. Recheck cache, circuit, time window, committed plus reserved counts and dispatch slot. Reserve all applicable units and enqueue atomically or roll back. Unused reservations expire after five minutes.

3. Under lock, bind a single job ID to the attempt and commit before callout. Reject stale workers and revalidate expiry, period, pace and circuit before sending. Re-reserve unsent work crossing a window. Never hold a database lock over the network. Keep one logical ID across attempts and a distinct unique attempt key per send.

4. Settle once under lock. The first actual interactive send converts one daily and one monthly user hold to committed usage even on failure. Automatic retries never reserve or charge additional user units, including across a reset. Every outbound attempt, including failed calls, HTTP 429 and retries, consumes a separate internal provider unit and pacing slot. Reconcile external billing against provider evidence. Never assume failures are free.

5. Allow at most two automatic retries after the initial send for eligible transient failures only. For HTTP 429 respect Retry-After and any longer provider delay. Use bounded exponential backoff with jitter. Recheck cache and acquire fresh provider capacity before each retry. Never retry authentication, validation or other permanent failures. Repeated transient failures open a provider circuit. Pause calls until cooldown, permit one paced recovery probe and close on success or reopen on failure.

6. Recovery sweeps expired leases and failed jobs under lock. Fence stale jobs, release proven unused holds and reconcile late results idempotently. For uncertain delivery keep a separate Unknown accounting hold pending evidence. Do not refund or replay automatically. Reconcile confirmed sends once and release only confirmed unsent capacity. Clear the active digest on terminal resolution.

Concurrency-safe quota reservations.

Remaining quota monitoring where supported.

Configurable warning thresholds.

Prevent new requests when the applicable budget is exhausted.

### 6.7 Failure Handling

HTTP 429 handling.

Retry-After support.

Exponential backoff.

Controlled retries.

Circuit breaker.

Provider failure logging.

Graceful fallback to existing catalogue records.

User-friendly error messages.

### 6.8 Scheduled Refresh

Scheduled Apex may refresh permitted data such as:

Trending titles.

Popular titles.

Release calendar information.

Expiring metadata.

Refreshes must be staggered and must respect provider quotas.

## 7. Salesforce Architecture

### 7.1 Technology Stack

Salesforce Platform.

Lightning Web Components.

Apex.

SOQL.

Named Credentials.

External Credentials.

Queueable Apex.

Scheduled Apex.

Batch Apex where appropriate.

Custom Metadata Types.

Platform Cache where available.

Salesforce DX.

Git and GitHub.

### 7.2 Architecture Principles

Modular component design.

Separation of UI, business logic and integrations.

Centralised API services.

Reusable Apex services.

Bulk-safe processing.

Governor-limit-aware implementation.

Secure server-side authorisation.

Configurable provider settings.

Testable integration logic.

Minimal unnecessary data storage.

### 7.3 Proposed Apex Services

| Service | Responsibility |
| --- | --- |
| API_ManagementService | Central API orchestration |
| API_CacheService | Cache lookup and persistence |
| API_QuotaService | User and provider quota management |
| EntertainmentIntegrationService | Provider routing and callouts |
| EntertainmentCatalogueService | Catalogue operations |
| UserLibraryService | Personal library operations |
| RatingService | Ratings and reviews |
| FollowService | Follow request lifecycle |
| ActivityFeedService | Feed retrieval and access |
| CollectionService | Collection operations |
| WatchlistService | Shared watchlists |
| RecommendationService | Basic recommendation rules |
| NotificationService | In-app notifications |
| ModerationService | Reports and moderation |
| CalendarService | Release calendar |
| AnalyticsService | Statistics and snapshots |
| NexusAccessService | Central authorization, visibility and restriction checks |

### 7.4 Asynchronous Processing

Use Queueable Apex for appropriate asynchronous tasks:

API callout processing.

Heavy analytics refresh.

Scheduled metadata refresh.

Notification processing.

Other operations that should not block the UI.

Use Scheduled Apex for recurring jobs and Batch Apex only where data volume justifies it.

## 8. Salesforce Data Model

The final field-level data dictionary will be prepared before development.

### 8.1 Catalogue

| Object | Purpose |
| --- | --- |
| Entertainment_Item__c | Shared entertainment catalogue |
| Entertainment_Genre__c | Genre master |
| Entertainment_Item_Genre__c | Title-to-genre junction |

### 8.2 Personal Data

Enforce one profile and one preference per user with a server-managed User_Key__c on each, Text(18), Unique and External ID. Use the canonical Salesforce User ID and block manual edits.

| Object | Purpose |
| --- | --- |
| User_Library__c | Personal tracking and progress |
| User_Rating__c | Personal rating and review |
| User_Preference__c | Favourite genres and preferences |

### 8.3 Profiles and Social

| Object | Purpose |
| --- | --- |
| Nexus_Profile__c | Public Nexus profile |
| User_Follow__c | Directed follow relationship and request lifecycle |
| Activity__c | User-generated activity |
| Activity_Like__c | Likes |
| Activity_Comment__c | Comments |

User_Follow__c

Proposed fields:

Requester__c

Recipient__c

Status__c

Requested_At__c

Responded_At__c

Cooldown_Until__c

Last_Rejected_At__c

Statuses:

Pending

Accepted

Rejected

Cancelled

Unfollowed

The record represents one directed relationship between two users.

The implementation must prevent duplicate pending requests and enforce cooldown rules server-side.

### 8.4 Collections

| Object | Purpose |
| --- | --- |
| Collection__c | User collection |
| Collection_Item__c | Titles in collections |

### 8.5 Shared Watchlists

| Object | Purpose |
| --- | --- |
| Shared_Watchlist__c | Collaborative watchlist |
| Watchlist_Participant__c | Participants |
| Watchlist_Item__c | Watchlist titles |
| Watchlist_Vote__c | Votes |

### 8.6 Notifications and Moderation

| Object | Purpose |
| --- | --- |
| Nexus_Notification__c | In-app notifications |
| Content_Report__c | Reports |
| Moderation_Action__c | Moderation audit history |

### 8.7 API Management

| Object / Metadata | Purpose |
| --- | --- |
| API_Provider_Config__mdt | Provider settings and limits |
| API_Usage__c | Request consumption |
| API_Cache__c | Permitted persistent cache |
| API_Request_Log__c | Request and error history |

### 8.8 Analytics

| Object | Purpose |
| --- | --- |
| Nexus_Analytics_Snapshot__c | Daily user analytics summaries |

The analytics object should store only useful summary values, not duplicate the entire underlying library or rating data.

## 9. Sharing and Security Architecture

### 9.1 General Approach

Nexus will use a private-by-default architecture for user-generated records.

Public profiles and public activities will be made available through controlled access paths.

The application must not depend on hiding UI elements as its security mechanism.

### 9.2 Record Access

Use OwnerId and the explicit business-user lookup together on user-owned records. On insert, reassignment and automated writes derive both from the authorized subject, never the running job user. Reject mismatches. A child inherits access from its master. Retain its actor or participant lookup for attribution and enforce action rights separately. Reports are restricted operational records with Reported_By__c for attribution.

Personal library records: Private.

Personal ratings and reviews: Private by default.

Collections: Private by default.

Activities: Private by default.

Follow requests: Private.

Notifications: Private to recipient.

Shared watchlists: Restricted to participants.

Reports and moderation actions are restricted to authorized moderators. A reporter can retrieve only their own submission status.

### 9.3 Public Profiles

Nexus_Profile__c has Private OWD. Exclude inactive profiles from discovery. A controlled Apex response may contain only Nexus username, display name, biography, profile image, explicitly selected public genre labels, explicitly public favourite titles and accepted follower and following counts. Count each direction separately. Never return Salesforce login names, IDs, private preferences, private favourites or internal fields. Resolve public titles only while favourite, expressly opted in and Public. Do not infer public genres from preferences.

Public_Genres__c stores only explicitly selected Entertainment_Genre__c references. Validate type, existence and access on save and read, deduplicate and return labels only. Ignore stale references. Never infer public choices from library genres or private preferences. User_Library__c.Show_As_Public_Favourite__c is a Checkbox defaulting to false. Require this flag, Is_Favourite__c and Public visibility together. Opt-in never changes visibility or grants access to the library row, notes or tags.

Only approved profile fields will be exposed.

Salesforce login details, internal identifiers and private user information must never be exposed through the profile.

### 9.4 Public and Followers-Only Content

Use Salesforce sharing mechanisms and Apex-managed sharing where appropriate.

Public content can be shared with the Nexus user community.

Followers-only content can be shared with accepted followers.

Private content remains accessible only to its owner and authorised administrators.

Removing a follow relationship must revoke the corresponding follower access.

### 9.5 Server-Side Enforcement

NexusAccessService evaluates view and edit separately, checks accepted viewer-to-author follows, active watchlist membership, moderator authority and related-record visibility. Check active Nexus membership, object and field permissions, sharing and action scope on every path. Deny by default. Never infer authority from profile names or hardcoded IDs.

Use explicit sharing and user-mode operations where applicable. For cross-owner access, authorize the requested operation first, scope any necessary elevated query to the permitted records and fields, and return only allowlisted response DTOs. Use reason-specific Apex-managed shares on private watchlist parents for active participants, revoke on removal and recheck membership immediately. No direct social sharing of raw library or profile rows. Keep hierarchy grants off for sensitive user data where supported and audit broad access, reports, exports and APIs.

| Permission set | Custom permissions | Scope |
| --- | --- | --- |
| Nexus_User | Nexus_Access | Member actions within authorized records |
| Nexus_Moderator | Nexus_Moderate_Content | Supplement member access for reports, restrictions and audit |
| Nexus_Admin | Nexus_Manage_Configuration, Nexus_Manage_Catalogue | Supplement member access for settings and shared catalogue only |

Require Nexus_User for standard membership with Nexus_Access. Catalogue management requires Nexus_Admin and Nexus_Manage_Catalogue. Integration configuration requires Nexus_Admin and Nexus_Manage_Configuration. Moderation requires Nexus_Moderator and Nexus_Moderate_Content. Verify both the assigned permission set and matching custom permission on privileged paths. Administration alone grants no moderation or private-content access. Assign operational ownership to authorized role holders without hardcoded IDs or named administrators.

Apex controllers and services must validate:

Record ownership.

Accepted follow relationships.

Visibility settings.

Shared watchlist membership.

Moderator permissions.

Follow request ownership.

Cooldown eligibility.

Use secure Apex patterns, with sharing where appropriate, explicit access checks and user-mode operations where applicable.

Any elevated-privilege operation must have a narrowly defined purpose and explicit authorisation checks.

## 10. Non-Functional Requirements

### 10.1 Performance

Minimise external callouts.

Use permitted caching.

Paginate large results.

Avoid unnecessary database queries.

Use asynchronous processing for heavier operations.

Optimise SOQL and aggregate calculations.

### 10.2 Reliability

Handle API failures gracefully.

Avoid duplicate processing.

Prevent quota overspending.

Maintain useful logs.

Preserve user data when providers are unavailable.

### 10.3 Scalability

Modular Apex services.

Configurable integrations.

Efficient data relationships.

Separation of provider-specific code.

Support future category or provider additions.

### 10.4 Maintainability

Consistent naming conventions.

Reusable components.

Documented service responsibilities.

Git-based version control.

Structured deployment.

Centralised configuration.

### 10.5 Data Integrity

Unique catalogue identifiers per provider.

One personal rating per user per title.

No duplicate active follow requests.

Correct follow cooldown enforcement.

Valid progress values.

Independent rating sources.

Maximum five shared watchlist participants.

## 11. Testing Requirements

### 11.1 Apex Tests

Unit tests for service classes.

Bulk-processing tests.

Validation tests.

Exception-handling tests.

Security tests.

Duplicate prevention tests.

Quota and cache tests.

### 11.2 Integration Tests

Use HttpCalloutMock for automated tests.

Test:

Successful provider responses.

Malformed responses.

HTTP errors.

HTTP 429 responses.

Retry-After handling.

Quota exhaustion.

Cache hits and misses.

Provider unavailability.

Controlled live smoke tests.

### 11.3 Social Tests

Public profile access.

Follow request creation.

Acceptance and rejection.

No automatic reciprocal following.

Cooldown enforcement.

Retry eligibility notification.

Cancellation.

Duplicate prevention.

Unfollowing.

Private content restrictions.

Followers-only access.

Feed access after unfollowing.

### 11.4 Analytics Tests

Correct personal statistics.

Daily snapshot generation.

Manual refresh.

No duplicate snapshots.

Monthly and yearly calculations.

Correct handling of newly changed user data.

## 12. Deployment and Version Control

Salesforce DX development.

Git and GitHub source control.

Structured metadata deployment.

Separate configuration from application logic.

Named Credentials for integrations.

Automated tests before deployment.

README documentation.

Architecture and integration documentation.

## 13. Acceptance Criteria

Verify the same native ID in different resource types stays distinct. Race two profile inserts for one user. Reject spoofed OwnerId and User_Key__c on job and interactive writes.

Inspect DTOs, direct queries and reports as another member. A public completion must never reveal notes or tags. Deactivate a profile, revoke a follow and remove a watchlist participant, then retry stale links.

Change only manga volumes and verify chapter totals. Replay a daily job without duplicate snapshots. Remove a public rating at the threshold and verify immediate suppression.

Race identical misses across providers and users. Verify global user budgets, free cache hits, one send per identical request, bounded retries and safe recovery before and after dispatch.

Test restriction start, expiry, overlap and revocation on edits and creates. Verify the reporter cannot see the moderator or investigation details.

Nexus is considered functionally complete when:

Users can discover titles in all five categories.

Unique search results can be persisted where provider terms permit.

Users can maintain independent personal libraries.

Category-specific progress can be tracked.

Users can rate and review titles themselves.

External, community and personal ratings remain separate.

Users have public Nexus profiles.

Users can send approval-based follow requests.

Following remains unidirectional.

Rejected requests enforce a 48-hour default cooldown.

Eligible users receive retry notifications.

Private and followers-only content is protected server-side.

The social feed contains eligible activities from accepted follows only.

Users can create and manage collections.

Shared watchlists support a maximum of five participants.

Users can receive basic personalised recommendations.

Users can view analytics and Nexus Wrapped.

Analytics support scheduled and manual refresh.

Notifications operate entirely within Nexus.

Moderation reports can be reviewed and actioned.

Users can view the monthly release calendar.

External API usage is centrally managed.

Per-user and global provider quotas are enforced.

API failures and quota limits are handled gracefully.

Automated tests validate core business logic, integrations and access control.

## 14. Finalised Product and Architecture Decisions

| Area | Decision |
| --- | --- |
| Project purpose | Personal, non-commercial |
| Platform | Salesforce |
| Target users | Salesforce users only |
| Interface | Desktop-first, dark-only |
| Categories | Movies, TV, Anime, Manga, Games |
| Profiles | Private OWD, controlled public DTO |
| Following | Approval-based |
| Mutual following | Two independent directed relationships |
| Rejected request cooldown | 48 hours by default |
| Cooldown configuration | Custom Metadata |
| Retry notification | In-app |
| Default activity visibility | Private |
| Social feed | Accepted-follow based |
| Notifications | In-app only |
| Shared watchlists | Five participants including creator |
| Calendar | Monthly, global release dates |
| Recommendation logic | Simple preference and similarity rules |
| Ratings and reviews | Entirely user-controlled |
| Analytics | Daily snapshots plus live calculations and manual refresh |
| Moderation | Lightweight |
| API providers | TMDB, RAWG, AniList, Kitsu, MangaDex |
| AniList integration | Permission-dependent |
| API management | Centralised, cache-driven, quota-aware |
| Per-user API limit | 100/day and 1,000/month initially |
| RAWG application budget | 16,000/month |
| Other provider budgets | Configurable initial application-side budgets |
| External users | Out of scope |
| Commercialisation | Out of scope |

## 15. Review before implementation

Review the 24-object Data Model v1.2 and its ownership matrix before authorizing metadata development. These revisions grant no implementation or deployment approval.

Before activation, validate provider permissions, attribution, artwork and retention terms. Test stale jobs and ambiguous network outcomes, confirm provider reset boundaries and tune circuit thresholds and Kitsu pacing using live evidence. Analytics timezone does not establish provider billing windows. These are implementation checks, not authorization to begin development.

## Appendix A — Gap traceability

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

## Final decision traceability

| Decision | Approved behavior | Model § | SRS § |
| --- | --- | --- | --- |
| 01 | Validated public genre selections | 4.1, 7.3 | 4.4 |
| 02 | Explicit favourite checkbox | 4.5, 7.3 | 4.4 |
| 03 | Public scores only, minimum three | 7.3, App A | 4.3 |
| 04 | Retained private transitions | 4.9, 9.1 | 4.2, 4.10 |
| 05 | Asia/Kolkata reporting | 9.1 | 4.10 |
| 06 | Unique titles and separate repeats | 4.24, 9.1 | 4.10–11 |
| 07 | Active member Upvote or Downvote | 4.17 | 4.8 |
| 08 | Provider evidence vs internal controls | 8 | 6.2–3 |
| 09 | Shared user budgets | 4.22, 8 | 6.2 |
| 10 | Five-minute leases, two retries | 4.23, 8.1 | 6.6 |
| 11 | Role and permission checks | 7.3 | 9.5 |

## Verification scenarios

At two eligible scores suppress the average. At three show it. Hide one score and suppress it again. Opt a private favourite into display and confirm it stays absent. Reject invalid genre IDs.

Complete a title, remove it, add it again and complete it again across a Kolkata year boundary. Expect one lifetime title, two dated events and no automatic posts. Change an Upvote to Downvote and confirm one row. Reject edits after membership ends.

Test a cache hit, simultaneous misses, unused expiry at five minutes and a worker failure after dispatch. For an interactive send and two transient retries expect one user unit and three provider units. A permanent failure stops after one attempt. Block configuration changes when either required grant is missing.
