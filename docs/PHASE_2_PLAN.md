# Phase 2 discovery and provider integrations

**Local schema checkpoint.** [Final integration contracts](PHASE_2A_CONTRACTS.md) control the design. See [Phase 2B](PHASE_2B.md) for the offline inventory and remaining checks.

Baseline [SRS v1.4](Nexus_SRS_v1.4.md) §§4.1, 5–6, 8 and acceptance tests, [Data Model v1.2](Nexus_Data_Model_v1.2.md) §§4.2–4.4, 4.21–4.23, 8 and settings appendix, [provider controls](API_PROVIDER_LIMITS.md) and [Phase 1F evidence](PHASE_1F_LIVE_MEMBERS.md). Preserve the [v1.2.1 ownership correction](Nexus_Data_Model_v1.2.1.md) already implemented. Keep the 24-object design. No live provider or org work is authorized by this plan.

## Phase 2A outcome

The [runtime pilot](PHASE_2A2_RESULTS.md) verified the API-only identity and event handoff. All temporary components were removed. The [historical assessment](PHASE_2A1_FEASIBILITY.md) and [runtime plan](PHASE_2A2_RUNTIME.md) preserve the original rationale.

## Decisions carried into delivery

Use immediate authorized local results and asynchronous cold dispatch. Keep the scheduler separate. Preserve the five-minute lease, independent provider-operation circuits and UTC user windows. Protect durable inputs from direct edits. The pilot used substitutes for catalogue writes and HTTP delivery. Verify production boundaries before activation.

## Delivery sequence and acceptance

| Stage | Work proposed | Evidence required to advance |
| --- | --- | --- |
| 2A · Contracts and feasibility | Completed design and isolated pilot. | Review §8 of the final contract for outstanding verification. |
| 2B · Private storage and configuration | Define API_Cache__c, API_Usage__c and API_Request_Log__c with Private OWD and steward ownership. Define Nexus_Settings__mdt and API_Provider_Config__mdt without secrets. Default providers off. | Verify unique keys, scope validation, least privilege, no direct member access and denial when either Nexus_Admin or Nexus_Manage_Configuration is missing. Require Nexus_Admin plus Nexus_Manage_Catalogue for human catalogue management. Restrict automated writes to the dedicated worker and Nexus_Integration_Persist_Catalogue under the final contract. |
| 2C · Authorized search and cache | NexusAccessService verifies Nexus_User and Nexus_Access. API_ManagementService validates bounded input, routes and returns allowlisted results or opaque pending handles. API_CacheService separates search, details and trending by provider, endpoint, normalized filters, page, locale and response scope. Use optional Platform Cache and permitted persistent data. | Mock hit, miss, expired, oversized and forbidden storage cases. Verify zero-cost hits and reauthorize each poll or join. Prevent another member from reading request history. |
| 2D · Quotas and recovery | API_QuotaService implements the lifecycle below. Test independently of provider code. | Two users racing identical requests produce one send. Different providers share the same user's remaining capacity. Exhaustion, resets, rollback, expired leases, delayed jobs and duplicate settlement preserve counts. |
| 2E · Mock adapters and catalogue | EntertainmentIntegrationService routes allowlisted operations. Start with TMDB Movie and TV fixtures, then RAWG games and permitted Anime and Manga fixtures. Exercise title, genre, year, external score, pagination, trending, popular and detail contracts. | Upsert by provider, resource type and exact native ID. Same numeric movie and TV IDs remain distinct. No title matching or library writes. Preserve Detailed fields on Basic refresh, use Stale or Unavailable appropriately, update successful sync times only and deduplicate genre links. |
| 2F · First live route | After separate approval, validate owner-configured TMDB, then test Movie and TV search and details through the quota path. Enable attribution before display. | Verify principal isolation, one charged miss, free repeat, correct persisted fields where allowed and safe offline fallback. Simulate failures with mocks. Never induce real throttling. |
| 2G · Remaining routes and discovery experience | Gate each route independently. Games via RAWG after secure key transport. Evaluate Kitsu for Anime and Manga and MangaDex for Manga metadata only. Keep AniList disabled pending tracker permission. Implement search controls, category filters, pages, details, credits, pending, empty and degraded states. | Demonstrate each category separately. No chapters, silent provider switching, stale response replacing a newer query or hidden fan-out. Track blocked routes explicitly. Mock success alone cannot close five-category acceptance. |
| 2H · Operations and sign-off | Stagger approved trending, popular, calendar and expiring detail refreshes. Add sanitized monitoring, cleanup and provider disable controls. Repeat Phase 1F privacy regressions and concurrent API tests in an approved environment. | Record actual budgets, recovery, attribution, latency and permission results. Disable a route safely, preserve personal records, reconcile holds and document unresolved routes before requesting release approval. |

## Accounting contract

Keep the [approved budgets and pacing table](API_PROVIDER_LIMITS.md). User daily 100 and monthly 1,000 span all providers. Monthly provider budgets are TMDB 5,000, RAWG 16,000, AniList 5,000, Kitsu and MangaDex provisionally 5,000 each. No increases proposed.

1. Follow [contract §4](PHASE_2A_CONTRACTS.md). Validate caller and scope, reuse permitted cache and deduplicate misses. Reserve under lock before requesting after-commit publication. Only an opaque reference travels on the event.
2. Bind one job per attempt in a committed transaction. In a separate callout transaction verify job identity, lease, period, circuit and dispatch eligibility before sending. Never hold locks across the network. Release proven unsent reservations after five minutes and re-reserve across period changes. Fence stale workers.
3. Settle once per attempt. Interactive first send costs one user unit in each window even on failure. Scheduled refreshes consume provider capacity only. Every actual attempt costs provider capacity and pacing. Keep one logical ID and the active digest through backoff. Two transient retries maximum give one user charge and three provider charges. Recheck cache and capacity, honor Retry-After and longer delays, use bounded backoff with jitter. Stop on permanent errors. Allow a single paced probe after circuit cooldown.
4. Sweep expired and failed jobs. Hold uncertain sends as Unknown without replay or refund until evidence establishes delivery. Reconcile late outcomes exactly once and clear the claim on terminal resolution. Return permitted catalogue fallback and a sanitized message during outages.

## Owner credential checklist for 2F

**Nothing to create for planning or mocks.** Wait for explicit live-route approval and recheck license availability. Proposed first connection uses [TMDB application authentication](https://developer.themoviedb.org/docs/authentication-application) and Salesforce's [custom credential setup pattern](https://developer.salesforce.com/docs/platform/sf-connect-amazon-rds/guide/setup-SF.html).

1. In [TMDB API settings](https://www.themoviedb.org/settings/api), request application access for the actual private tracker use. Review terms. Keep the API Read Access Token private.
2. In NexusDev Setup → Named Credentials → External Credentials → New, use name Nexus_TMDB_EC and Custom authentication. Create a Named Principal called NexusTMDB, sequence 1. Add authentication parameter ReadToken and enter only the token as its value.
3. On the external credential add custom header Authorization with value `{!'Bearer ' & $Credential.Nexus_TMDB_EC.ReadToken}`. Never paste the actual token into the header formula.
4. In Named Credentials create Nexus_TMDB with URL `https://api.themoviedb.org/3`, linked to Nexus_TMDB_EC. Allow formulas in HTTP headers and disable automatic Authorization header generation. Keep application routing disabled during setup.
5. Under the approved worker permission set, grant External Credential Principal Access only to that principal and assign only to the approved worker. Verify the dedicated worker assignment first. Do not grant it generally to Nexus_User.
6. Report only the credential names and readiness. With authorization, verify the target, linkage, principal grants and a single metered read under the intended identity. Check the response shape, sanitized errors and repeat cache hit. Never export secret values.

[RAWG](https://rawg.io/apidocs) documents a query-string key. Defer key creation until secure injection and URL redaction are demonstrated or a supported alternative is confirmed. Do not put keys in Apex, metadata, endpoint strings or logs. No credentials requested for Kitsu, MangaDex or AniList pending route review.
