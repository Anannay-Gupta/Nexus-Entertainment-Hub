# API provider restrictions and Nexus quotas

## 1. Limits and sources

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

## 2. Reservation and recovery

1. Check authorization and permitted cache freshness. Deduplicate simultaneous misses by provider, endpoint, normalized parameters and response scope. A unique active digest on API_Request_Log__c elects one initiating request. Joiners recheck access and reuse the result without a second charge. Hold the claim through backoff until final settlement.

2. Create missing API_Usage__c rows by unique key, resolving concurrent inserts before proceeding. Lock provider pacing, monthly provider and applicable user rows in consistent key order. Recheck cache, circuit, time window, committed plus reserved counts and dispatch slot. Reserve all applicable units and enqueue atomically or roll back. Unused reservations expire after five minutes.

3. Under lock, bind a single job ID to the attempt and commit before callout. Reject stale workers and revalidate expiry, period, pace and circuit before sending. Re-reserve unsent work crossing a window. Never hold a database lock over the network. Keep one logical ID across attempts and a distinct unique attempt key per send.

4. Settle once under lock. The first actual interactive send converts one daily and one monthly user hold to committed usage even on failure. Automatic retries never reserve or charge additional user units, including across a reset. Every outbound attempt, including failed calls, HTTP 429 and retries, consumes a separate internal provider unit and pacing slot. Reconcile external billing against provider evidence. Never assume failures are free.

5. Allow at most two automatic retries after the initial send for eligible transient failures only. For HTTP 429 respect Retry-After and any longer provider delay. Use bounded exponential backoff with jitter. Recheck cache and acquire fresh provider capacity before each retry. Never retry authentication, validation or other permanent failures. Repeated transient failures open a provider circuit. Pause calls until cooldown, permit one paced recovery probe and close on success or reopen on failure.

6. Recovery sweeps expired leases and failed jobs under lock. Fence stale jobs, release proven unused holds and reconcile late results idempotently. For uncertain delivery keep a separate Unknown accounting hold pending evidence. Do not refund or replay automatically. Reconcile confirmed sends once and release only confirmed unsent capacity. Clear the active digest on terminal resolution.

## 3. Operational controls

Require Nexus_User for standard membership with Nexus_Access. Catalogue management requires Nexus_Admin and Nexus_Manage_Catalogue. Integration configuration requires Nexus_Admin and Nexus_Manage_Configuration. Moderation requires Nexus_Moderator and Nexus_Moderate_Content. Verify both the assigned permission set and matching custom permission on privileged paths. Administration alone grants no moderation or private-content access. Assign operational ownership to authorized role holders without hardcoded IDs or named administrators.

Before activation, validate provider permissions, attribution, artwork and retention terms. Test stale jobs and ambiguous network outcomes, confirm provider reset boundaries and tune circuit thresholds and Kitsu pacing using live evidence. Analytics timezone does not establish provider billing windows. These are implementation checks, not authorization to begin development.
