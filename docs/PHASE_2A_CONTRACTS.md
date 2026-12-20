# Phase 2A · Discovery integration contracts

**Final design baseline · Phase 2A.2.** This document consolidates decisions A–F. It controls over the earlier proposals in the [feasibility review](PHASE_2A1_FEASIBILITY.md) and [runtime plan](PHASE_2A2_RUNTIME.md). The [pilot results](PHASE_2A2_RESULTS.md) record the evidence and limitations. No implementation, deployment or credential setup is authorized by this checkpoint.

The decisions below refine [SRS v1.4](Nexus_SRS_v1.4.md) §§4.1, 5, 6.1–6.8 and 7–8, [Data Model v1.2](Nexus_Data_Model_v1.2.md) §§4.2–4.4, 4.21–4.23 and 8.1, and [security design](SECURITY_DESIGN.md). Preserve the [v1.2.1 ownership correction](Nexus_Data_Model_v1.2.1.md). The existing [budget table](API_PROVIDER_LIMITS.md) governs all routes. Keep the 24 persistent objects. The dispatch event is a notification only. All routes default off.

**Interactive response.** Return permitted cached or local results immediately, identify partial coverage and return a pending receipt for each eligible cold group. Never wait for a scheduled dispatcher as the normal search path. No synchronous provider route is cleared. A future synchronous route requires prior committed reservation, replay-safe exclusive dispatch and principal isolation.

## 1. Execution and authorization

API_Request_Log__c is authoritative. Submitters cannot select identities, credentials, URLs, charges, job IDs or background mode. The subscriber verifies work and enqueues a callout-capable Queueable. A separate scheduler coordinates retries, staggered refreshes and recovery. Catalogue persistence runs separately from result delivery.

| Boundary | Required checks and result |
| --- | --- |
| Submit and poll | [NexusAccessService](../force-app/main/default/classes/NexusAccessService.cls) checks the current active member, direct Nexus_User and Nexus_Access. Enforce readable fields and record access before projection. Reject unauthorized callers before cache lookup. |
| Operational data | Private OWD, steward ownership on all three API objects, no member CRUD or direct list/report access. A narrowly scoped internal repository may claim work and settle counters only after the service authorizes the operation. No generic privileged query or write interface. |
| Dispatch and persistence | Verify the designated active API-only worker, direct Nexus_Integration_Worker assignment, scoped principal where required and current job binding. Automated catalogue writes additionally require Nexus_Integration_Persist_Catalogue and the scoped operation below. Recheck active membership, direct Nexus_User and effective Nexus_Access for the stored interactive initiator before send and publication. Fail closed on uncertainty. |
| Revocation | Before send, cancel proven unsent work and release holds. After send, settle usage even if access changed. Withhold publication, return a safe failure to remaining joiners and require fresh authorized submission. A revoked joiner alone loses only its own access. |
| Configuration | Require membership, Nexus_Admin and Nexus_Manage_Configuration. Separate platform setup rights still apply. Bind provider codes to allowlisted Named Credentials. Reject arbitrary configuration URLs. Never put secrets in custom metadata. |

Select the steward through a unique active operational assignment, never a hardcoded user ID or profile. Missing or ambiguous selection pauses new work. Steward rotation requires draining or reconciling open attempts, transferring operational ownership, rescheduling and verifying grants. Scheduled refreshes originate only from trusted scheduling code and use a blank initiator.

**Separate authorities.** Human catalogue management retains membership, Nexus_Admin and Nexus_Manage_Catalogue. The worker receives none of those grants, configuration, moderation, personal object access, View All Data or Modify All Data. A future [catalogue guard](../force-app/main/default/classes/NexusCatalogueHandler.cls) extension must validate each insert or update against the authorized job, projected provider fields and exact record keys. Enforce CRUD/FLS and existing key validation. Restrict context to that operation and clear it on every exit. Deny direct edits, deletes, unrelated rows and reentry. Protect initiator, reservation, accounting, job and outcome fields from direct API mutation even by the worker. Scope privileged transitions to the internal service.

## 2. Public contract v1

These are logical Apex service operations for a future client. No public REST endpoint is implied. API_ManagementService validates and orchestrates. API_CacheService reads and projects permitted data. API_QuotaService owns accounting. EntertainmentIntegrationService resolves adapters. Only the adapter performs a callout.

| Operation | Input | Output |
| --- | --- | --- |
| discover | mode Search, Trending or Popular. Category Movie, TV Series, Anime, Manga, Video Game or All. Search requires title text. Browse modes reject text. Optional canonical genre, first global release year, minimum external score, supported locale and page cursor. | One group per selected category, including unavailable groups. Only an explicit All selection may start multiple routes. |
| details | One server-issued opaque item reference bound to a permitted provider, resource and native ID. | One detailed item or a marked fallback. No automatic library entry. |
| poll | One opaque receipt for a pending group. | Current group status and permitted result. Polling never initiates another provider call. |
| refresh | Internal operation for approved trending, popular, calendar or expiring detail work. | Metered background attempt. No client-accessible background flag. |

**Input rules.** Trim and collapse whitespace, preserve meaningful case and accents, reject controls and unknown keys. Search length 2–100 characters, debounce 350 ms, page size up to 20. Accept integer years 1–9999, scores 0–10 inclusive at most two decimals and allowlisted genre/locale values. Enforce pagination server-side. Bind each opaque cursor to category, filters, ordering, route, page size, caller and expiry. Change of filter starts a fresh search. No arbitrary offsets, provider URLs or raw query fragments. Ignore late UI responses for superseded requests.

**Response.** Return version, overall state and groups. Group fields are category, state, provider, attribution, items, nextCursor, receipt, retryAfterSeconds, asOfUtc and safe error code. Omit inapplicable fields. READY with zero items is a valid empty result. PENDING includes a receipt. STALE includes a permitted catalogue fallback and its age. UNAVAILABLE includes a safe reason. A mixed response is PARTIAL. Never promise complete coverage from a partial page.

Item allowlist consists of opaque item reference, category, title, alternative title, synopsis, first global release date, genre labels, permitted artwork URL, provider attribution, external score out of ten, external vote count, metadata status and last successful sync time. Missing values remain null. No Salesforce IDs, composite keys, member identifiers, private fields, usage rows, raw provider payloads or exception text.

Example request and two successive responses, using illustrative opaque references and synthetic data. A real response also carries the applicable attribution.

```json
{"mode":"Search","category":"Movie","text":"North Star","releaseYear":2024}
```
```json
{"version":1,"state":"PENDING","groups":[{"category":"Movie","state":"PENDING","receipt":"example-a","retryAfterSeconds":5}]}
```
```json
{"version":1,"state":"READY","groups":[{"category":"Movie","state":"READY","provider":"TMDB","attribution":"TMDB","items":[{"itemRef":"example-b","category":"Movie","title":"North Star","releaseDate":"2024-03-01","metadataStatus":"Basic","externalScore":null}]}]}
```

Use expiring, caller-bound receipts for both initiator and joiner. Issue a separate cryptographically random opaque handle per caller. Store only its fingerprint as the lookup key in a private, short-lived mapping to caller, logical request and scope. Never accept a caller ID from the UI. Invalid, expired and foreign handles return the same INVALID_REFERENCE response. No result retrieval by bare digest. Item references and cursors require equivalent validation. Share normalized data only and mint caller-specific handles after a cache hit. Never put handles into shared results.

**Recovery window.** Require a random submission key on discover and details. Bind its fingerprint atomically to caller, group, canonical digest and logical request for ten minutes. Replay returns the same work or outcome without a second charge. Changed input under a live key returns IDEMPOTENCY_CONFLICT. If the projection expired, return RESULT_EXPIRED without dispatch. An explicit authorized pending poll may renew receipt and binding under lock for ten minutes from server time before expiry. Normal polls never extend either. After expiry, reject the receipt and recheck active and Unknown claims and cache on fresh submission. Renewal never extends a reservation, work deadline or provider rights.

| Code | Client action |
| --- | --- |
| ACCESS_DENIED, INVALID_REFERENCE, INVALID_INPUT | Stop. Reauthorize or correct the input. No automatic resubmission. |
| ROUTE_DISABLED, UNSUPPORTED_FILTER | Show the affected group. Never silently substitute or drop filters. |
| USER_LIMIT, PROVIDER_LIMIT, CIRCUIT_OPEN | Present permitted fallback and next eligible time if known. No immediate retry. |
| TEMPORARY_FAILURE, RESULT_EXPIRED | Offer explicit retry only after prior work is resolved. |
| DELIVERY_UNKNOWN | Pause the affected work for reconciliation. Do not resubmit automatically. |

## 3. Adapter and catalogue contract

Each adapter declares allowed operations, filters, native namespace, locale, score scale, page bounds, authentication, response-size limit, attribution and retention policy. Pass only validated operation parameters. Return normalized items, continuation, permitted attribution, observation time, status class, retry delay and sanitized quota hints. Never follow provider-supplied absolute pagination URLs. Reject oversized or malformed responses before persistence. One outbound request per attempt. Additional detail pages or enrichment require separately authorized logical requests.

| Route | Scope and activation condition |
| --- | --- |
| TMDB | Movie → MOVIE, TV Series → TV. First pilot. Verify search, details, trending, popular and each filter independently. Require approved logo and non-endorsement notice in About/Credits. |
| RAWG | Video Game → GAME. [RAWG documents a query key](https://rawg.io/apidocs). Block activation until a supported secret transport and URL redaction are demonstrated. No plaintext endpoint key or external proxy assumed. Require active attribution link on each data page. |
| Kitsu | Candidate primary Anime and Manga routes, distinct ANIME and MANGA namespaces. Verify anime API terms, namespaces, rates and retention before implementation. No speculative pacing default. |
| MangaDex | Optional Manga metadata route after rights and rate review. No chapters or scans. Never silently query a second provider for a miss. |
| AniList | ANIME and MANGA adapter boundary only. Disabled until tracker use is authorized or terms permit it. No mass collection or backup. |

Route activation requires documented evidence for each operation, including rights to display, temporarily deliver shared results, cache, retain catalogue IDs and fields, handle linked library records, display artwork and delete expired data. Missing evidence disables that capability. If durable identity cannot be retained, disable catalogue persistence and library linkage. If temporary sharing is prohibited, keep the asynchronous route disabled. Disablement stops new calls and rechecks display rights on cached data.

Use canonical genre mappings reviewed per provider. Preserve unknown genres as unmapped and never guess links by label similarity. Support a filter only when the provider or a complete authorized local dataset can evaluate it before pagination. Release year means first global release or publication, excluding episode dates. Keep provider ordering per group. Trending and popular are distinct capabilities.

External score = round half up to two places after multiplying a verified zero-based score by 10 and dividing by its documented maximum. Thus 4/5 becomes 8.00 and 100/100 becomes 10.00. Record the documented provider and operation scale before enabling filters. Require a reviewed mapping for any non-zero-based scale. Reject out-of-range or unknown scales as unavailable. Do not infer zero from absent votes. Verify scale of any existing stored scores before mixed filtering. No automatic migration or writes to personal or community ratings.

Upsert through the Phase 1F key service using provider, uppercase resource and case-preserved native ID. Reject ambiguous or oversized keys. Never merge by title. Distinguish Basic and Detailed. A late summary cannot downgrade detail, erase known fields or extend detail freshness. Use the detail cache expiry for detail freshness. Only successful writes advance the relevant sync time. Refresh only provider-owned genre links when a complete mapping is known. Retain existing links on partial results. An outage never deletes a referenced title or personal data.

## 4. Work and accounting lifecycle

1. **Admission.** Validate access, route and scope. Digest a versioned canonical serialization of provider, resource, operation, normalized parameters, page, locale and permitted response scope. Exclude secrets and caller identity for shared public provider data. Separate details from search, Popular from Trending and scoped results from shared results. Check permitted Platform Cache then persistent cache. A fresh hit is free. Expired data is fallback only while display remains permitted.
2. **Claim.** On a miss insert one Waiting root with unique In_Flight_Key__c. On collision recheck cache and join the committed winner with an independent receipt. Retry a rolled-back claim in a bounded new transaction. Never send on unresolved contention. Waiting owns no quota. Limit outstanding work per initiator before inserting. Store minimal replay input privately. A waiting request expiring before reservation is Released.
3. **Reserve and publish.** Create missing counters by unique key and restart on conflicting inserts. Lock root, provider pacing, provider-operation circuit, provider month, user day and user month in consistent order where applicable. Recheck access, cache, circuit, time boundaries, dispatch slot and committed plus held capacity including Unknown. Atomically reserve the applicable units, store the period keys and five-minute lease and acquire the slot. Only then request Publish After Commit with an opaque work reference. Roll back on immediate rejection. A committed reservation without delivery is recoverable. Re-notify the same eligible unbound work without reserving twice.
4. **Verify and bind.** Configure PlatformEventSubscriberConfig with the dedicated worker. Reject any other identity. Lock and reload the request and attempt. Never trust event claims about member, provider, cost or status. Check grants, scope, route, current lease, period, reservation, slot and absence of an active job. Ignore invalid, duplicate or terminal work. Enqueue a Database.AllowsCallouts Queueable and bind its job ID with the Dispatching transition atomically. The trigger performs no HTTP calls. Respect enqueue limits and recover excess work. Start with the tested batch size of one.
5. **Send.** In a separate transaction, before DML, verify the ID, slot, lease, active policy, periods, authorization, cache and current pace. Abort proven unsent attempts if stale. Re-reserve across reset boundaries. No lock over the network. Serialize one outstanding callout per provider. Conservatively wait at least the configured window divided by allowed requests after completion, rounded up to scheduler precision. Apply stricter endpoint, rolling-window and provider delays. Never busy-wait or treat enqueue time as send time.
6. **Settle.** Reacquire locks and settle once by attempt key. First interactive send converts one daily and one monthly user hold, including failure. Background and automatic retries consume no user units. Every sent attempt consumes provider budget and pacing. Commit accounting independently of catalogue mapping success. Isolate publication failures and never resend to fix local DML. A committed result must be available before clearing the digest on success. Return controlled failure if publication fails. Make the permitted projection available before independent catalogue persistence. On a local write error retry only authorized idempotent upserts while the projection remains permitted.
7. **Retry.** Keep the root digest while waiting. A completed attempt remains Settled. Store retry due time on the root and create a separate attempt on reservation. At most two automatic retries after the initial send. Retry confirmed transient failures only, including 429 and eligible 5xx. Respect the longest applicable Retry-After, reset, pacing and bounded exponential delay with jitter. Recheck cache and provider capacity each time. Authentication, validation and unsupported operations stop. Pause a misconfigured route. One paced half-open probe after cooldown, close on success or reopen on failure. Scope the circuit to provider and operation. Three consecutive transient failures open it for five minutes. Success resets the streak. Elect one half-open probe under lock, fence stale results and reconcile uncertain delivery before re-election. Provider-wide limits and longer delays govern every operation.
8. **Recover.** Release expired Reserved holds when no callout worker could have sent. Never reclaim Dispatching solely by clock. Inspect bound job status, fence stale work and retain the slot while a sender might still execute. On ambiguous delivery keep affected units reserved as Unknown, pause replay and reconcile against provider evidence. Record actor, UTC time, evidence reference and outcome. Confirmed sends settle once. Release only proven unsent holds. Late results cannot double settle. Clear digest only on terminal resolution. Escalate unresolved cases to the steward.

User keys use scope, canonical user ID and day or month only. Provider monthly keys use provider and billing period. Pacing uses one stable provider key across resets. Never roll old holds into a new period. Date labels alone cannot resolve mid-day provider resets. Store exact UTC boundaries. If sending near a boundary cannot be assigned safely, defer until the next window. Provider windows require independent evidence.

## 5. Data Model v1.2 contract addendum

Keep existing types and constraints except the listed extensions. Names here describe future fields, not deployed metadata.

| Location | Proposed delta | Invariant |
| --- | --- | --- |
| API_Request_Log__c root | Add Waiting to State__c. Request_Parameters__c Long Text(4096), Work_Expires_At__c and Retry_Due_At__c Date/Time, Result_Key__c Text(64), Outcome__c Picklist Pending, Ready, Failed, Unknown, Persistence_State__c Picklist NotRequired, Pending, Complete, Failed | One root doubles as attempt 1. Attempt state and logical outcome are independent. Waiting and cache hits require no lease or job. Retry rows share Logical_Request_Key__c and never own the active digest. |
| API_Request_Log__c attempt | User_Day_Key__c, User_Month_Key__c, Provider_Month_Key__c Text(180) each, Sent_At__c and Settled_At__c Date/Time | Freeze applicable usage keys when reserving. Leave user keys blank on provider-only attempts. Unknown sends may lack an exact timestamp. Keep original periods through reconciliation. |
| API_Request_Log__c reconciliation | Resolved_By__c Lookup(User), Resolved_At__c Date/Time, Resolution__c Picklist Sent or Unsent, Evidence_Ref__c Text(255) | Restricted audit fields. No raw payloads, credentials or unredacted URLs. |
| API_Usage__c | Add Operation Circuit scope with a stable provider and operation key. Window_Start_UTC__c and Window_End_UTC__c Date/Time for fixed periods. Active_Attempt_Key__c Text(80), Circuit_State__c Picklist Closed, Open, HalfOpen, Failure_Streak__c Number(6,0), Probe_After__c Date/Time for the operation circuit | Reuse Next_Allowed_At__c and Reserved_Count__c. No double-counted Unknown counter. Half-open probe owns the same exclusive slot. |
| API_Cache__c | Add Popular to Request_Type__c. Use existing Other for explicitly permitted short-lived receipt, idempotency and cursor mappings. Response_Data__c Long Text(32768) | Versioned allowlisted projection or internal mapping, separate namespaces. Protect active bindings from response eviction. Mappings expire and bind to caller. No raw payloads. Never truncate JSON. Reduce configured page size before activation if the maximum projection cannot fit. |
| Existing settings types | Nexus_Settings__mdt holds user timezone, input limits, pending cap, expiry and retention settings. API_Provider_Config__mdt holds credential alias, capability flags, provider window rules, search/detail/browse TTLs, circuit settings, attribution and policy version | No secrets. Require enabled route and operation, reviewed terms and valid budgets. Reject unrecognized aliases and unsafe settings. No new configuration object. |

Use SHA-256 hex for fixed-length request digests. Keep attempt keys within 80 characters and deterministic per logical ID, attempt number and reservation generation. For a proven unsent re-reservation, fence the old job and retain the released row. Transfer the claim under lock to a new generation with the same attempt number and a distinct key. Follow the [Phase 2B.3 matrix](PHASE_2B3_HARDENING.md). A delayed worker must match the current job ID. Cache-hit diagnostics, if recorded, must omit user search text and never masquerade as sends. Delete request input immediately when no longer required, including on terminal failure. Purge expired responses independently of accounting. Keep unresolved records and evidence under restricted access until reconciliation and applicable retention requirements are met.

## 6. Walkthroughs and acceptance evidence

| Scenario | Required observable result |
| --- | --- |
| A and B search Movie simultaneously | One root, two independent receipts. If A wins, A daily/monthly +1, B +0, TMDB +1. B cannot poll A's receipt. Repeat fresh hit +0 for both budgets. |
| A submits All with five enabled category misses | Up to five initial sends, including two distinct TMDB resources. Charge only actual sends. If one user unit remains, at most one send wins. Other groups report limits. |
| Missing membership or spoofed worker | Deny before cache or reservation. A member cannot write the catalogue or select a credential. Revocation after send prevents publication without refunding usage. |
| Two confirmed transient failures then success across midnight | One user charge in the original period, three provider charges in their respective periods. No fourth send. A permanent 401 stops after one. |
| Delayed preparation, crash after send, duplicate callback | Unused five-minute hold released once. Ambiguous dispatch stays Unknown. Duplicate settlement changes no counters. No automatic replay. |
| Cache unavailable, stale data, partial catalogue write | Permitted persistent fallback works without Platform Cache. Expired rights suppress display. Existing detailed and personal records survive mapping failure. |
| Pacing and worker feasibility | Measure true execution identity, member grant revocation, credential isolation, cold-miss latency, queue delay, lease expiry, actual send spacing, slot recovery, queue depth and daily async consumption. Validate under parallel load before any live route. |

These scenarios are acceptance criteria. The [pilot](PHASE_2A2_RESULTS.md) proved the worker handoff and isolated locking patterns. Six first-pass synthetic requests had a median of 8.878 seconds and a maximum of 21.859 seconds. Measure cache hits and cold time to usable results separately. A receipt is not a result. No interactive SLA is established. Budget event delivery, Queueable jobs, recovery and scheduling against actual org limits.

## 7. Credential handoff

No credentials needed for design or mocked work. Follow the [owner checklist](PHASE_2_PLAN.md#owner-credential-checklist-for-2f) only after worker approval and route review. Grant principal access solely to the approved steward. Verify a non-steward denial and one authorized metered TMDB read followed by a free repeat. Keep token values out of chat, source and diagnostics. [Salesforce's header and body merge field reference](https://developer.salesforce.com/docs/platform/apex-dev/references/apex-dev/apex-callouts-named-credentials-merge-fields.html) alone does not establish secure URL injection for RAWG.

## 8. Decision register and outstanding verification

| Decision | Final contract |
| --- | --- |
| A · Execution | Separate interactive and background paths. Use Salesforce Integration with the appropriate permission-set license after rechecking availability. The 90-second p95 target applies only to ordinary background work measured from eligibility. Separate throttling and reconciliation delays. |
| B · Accounting | Three private API objects and two settings types. UTC user resets, independent provider billing windows and Asia/Kolkata analytics. Five pending groups per member. Ten-minute waiting and receipt windows. Keep resolved diagnostics 30 days and closed counters 90 days. Unresolved evidence and linked holds survive normal purge. |
| C · Search | Explicit grouped All, independent cursors and §2 input limits. Normalize only documented external scales under §3. Keep individual and community ratings separate. |
| D · Cache and retry | Maximum search TTL 15 minutes, trending and popular one hour, details 24 hours. Stricter provider rules override these defaults. Apply §4 circuit and retry rules. |
| E · Dispatch | Adopt the tested after-commit event and bound Queueable sequence in §4 as the design. The pilot authorization ended at cleanup. |
| F · Worker | Use the dedicated permission and narrow persistence operation in §1. Never substitute human management privileges. |

**Outstanding verification.** Before enabling permanent execution, test actual member submission, shared multi-counter races, revocation, immutable work fields, permanent catalogue authorization, scheduler identity, automatic reconciliation and the queue-delay outlier. Verify principal isolation and provider-specific rights, billing windows, scale, pacing and retention before each live route. RAWG transport, Kitsu pacing and AniList authorization remain open. Phase 2B requires separate owner approval.
