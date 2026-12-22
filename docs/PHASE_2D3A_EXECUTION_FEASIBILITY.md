# Phase 2D.3A | Execution feasibility

22 December 2026 • NexusDev • Architecture review only

**Decision — conditional feasibility, hold Phase 2D.3B.** The earlier pilot demonstrated the transport pattern. The current candidate cannot move a member's first cold request through reservation to publication. Approve a bootstrap design and a bounded verification scope before implementation. Keep every provider disabled.

## Evidence and scope

Reviewed PROJECT_STATUS, all Phase 2A through 2C reports and the three 2D documents against force-app/main/default. Read-only Salesforce CLI checks covered Organization, ApexClass, ApexTrigger, metadata inventories, PlatformEventSubscriberConfig, CronTrigger, permission assignments, object/field grants, setup entity access, licenses, configuration and org limits. Observations apply to the inspection snapshot of Developer Edition 00Daj00001KSq7hEAD. No Apex tests or runtime experiments were executed in this assessment.

| Evidence | What carries forward |
|---|---|
| [2A.1](PHASE_2A1_FEASIBILITY.md), [pilot plan](PHASE_2A2_RUNTIME.md), [results](PHASE_2A2_RESULTS.md), [final contracts](PHASE_2A_CONTRACTS.md) | Use the final contracts over exploratory designs. Local SQLite simulations cannot establish Salesforce lock behaviour. |
| [2B schema](PHASE_2B.md), 2B.1–2B.6 | The deployed private operational objects have 14 request, five usage and two cache rules. The [final digest test](PHASE_2B6_RUNTIME.md) closed B24-01. Rules constrain shapes and transitions. Trusted services must prove delivery and preserve evidence. Platform administrators retain exceptional access. |
| [2C](PHASE_2C.md), 2C.1–2C.3 | Discovery was deployed in 0Afaj00000w2cCgCAI. [Runtime verification](PHASE_2C3_RUNTIME.md) records 25 tests, 96% stored coverage and synthetic checks. Enabled-provider paths still depend on fixtures. |
| [2D candidate](PHASE_2D.md), [2D.1](PHASE_2D1_VALIDATION.md), [2D.2](PHASE_2D2_HARDENING.md) | Check-only progression from 43 tests at 94.86% to 52/52 at 95.07% (1,158/1,218) in 0Afaj00000w2rYHCAY. Includes 27 quota, 11 discovery and 14 foundation methods. Injected clocks and runtime doubles establish sequential behaviour only. |

NexusDev returned 14 valid API_/Nexus classes at API 65 and seven foundation triggers. Discovery classes are installed. No API_Quota classes were installed. Local cache and test changes belong to the candidate. No custom event among 403 CustomObject entries, subscriber configuration, scheduled Apex job (type 7), Named Credential or External Credential was found. Source contains no production publisher, subscriber, Queueable or scheduler. The nested Queueable in NexusFoundationTest is unrelated.

### What the earlier Salesforce pilot established

The temporary API-only integration user ran both subscriber and job for eight completions with batch size one. Nine jobs included one deliberate pre-send failure. Six competing duplicates produced one claim, job and charge. Six transactions on one surrogate locked row produced one debit and five denials. A missing notification was repeated and a pre-send failure manually recovered. First-pass median was 8.878 seconds across six samples (4.315–21.859 seconds). This cannot support a latency guarantee.

The pilot used an administrator submitter, synthetic delivery, separate HttpCalloutMock tests and different temporary grants and records. Those resources were retired. It did not exercise today's multi-row ledger, member entry, principal access, scheduled identity or production provider transport.

## Dispatch decisions and missing handoffs

| Stage | Current source finding | Required production behaviour |
|---|---|---|
| 1. Interactive entry | API_ManagementService and API_CacheService.resolve enforce route, member and catalogue access. Reviewed routes are empty and transport availability depends on an unbound test-visible static RuntimePort. No public member controller is wired. | Authorize at every entry. Recheck current membership, CRUD, required FLS and optional redaction before joining or serving. Bind receipts to actor, operation, resource and exact projection. Treat stale fallback separately. |
| 2. First reservation | claimCold can persist Waiting with no holds under test conditions. Only API_QuotaTest calls API_QuotaService.process, which requires the worker. No caller bridges those contexts. | Reserve atomically before publication. A subscriber waiting for a reserved attempt cannot create that first reservation. See decision below. |
| 3. Publish | notifyAfterCommit receives Attempt_Key__c derived from logical identity, ordinal and generation. No concrete event exists. | Approve one opaque, generation-bound lookup reference. Expose no business attributes. Verify lookup uniqueness and reference encoding before adding fields. Configure Publish After Commit and observe enqueue and final publish outcomes separately. |
| 4–5. Subscribe | No handler exists to certify payload safety or running identity. process accepts a key and action. | Use a configured worker and batch one. Verify actor before access. Hardcode the action. Resolve the reference, lock root then attempt, re-read generation, status, lease and holds. Reject missing, stale, duplicate and terminal work. Never accept event actor, provider, amounts, state or commands. |
| 6. Enqueue | Dispatch state logic uses an injected port. | Enqueue one AllowsCallouts job and bind its job ID in the claim transaction. Roll back both on failure. Reconstruct trusted dependencies in each transaction because static bindings do not survive handoff. |
| 7–8. Send | maySend checks Queueable context, clean DML state and job evidence including ID, creator, type and Processing. activeInitiator checks direct assignment and permission mapping. No concrete authorization adapter or callout exists. | Verify actual job class, context ID, actor, route, current member entitlement, reservation, generation and remaining time immediately before send. Do no pre-callout DML or reliance on locks across HTTP. Restrict endpoint and principal by reviewed route. Persist no raw credentials or private payloads. |
| 9. Settle | Ledger and service model confirmed, unsent and uncertain outcomes. No production result encoder exists. | Re-lock and match job, attempt and holds after send. Charge confirmed delivery even if access was revoked during HTTP. Withhold unauthorized results. Approve the result-v1 stamped projection and exact receipt fingerprint before cache publication or digest release. Older unstamped pages must miss safely. |
| 10. Recover | recover depends on runtime.inspect. Missing or mismatched job evidence and Running can leave holds pending. No sweep exists. | Inspect local evidence only while locked. Escalate stuck jobs without inferring non-delivery. Separate bounded scheduled recovery from interactive submission. |

**Decision requested.** Prefer a narrow internal reservation operation in the already authorized member transaction. Derive the payer from the session, accept only newly validated roots, apply the same locked ledger and rollback rules, and keep worker dispatch and settlement inaccessible to members. Prove governor and global lock ordering across up to five category groups before adopting this path. Define whether admission denial rolls back the root or leaves an explicitly recoverable Waiting record. An alternative worker wake before reservation changes the approved ordering and needs a separate contract decision. Neither option is implemented.

### Identity and permissions

Readback showed zero active worker assignments. Salesforce Integration and Salesforce API Integration permission-set license each showed one seat with zero used. Six Salesforce Platform seats were unused. Recheck availability before provisioning. Retain the pilot's Minimum Access - API Only Integrations profile and matching entitlement as the first candidate. [Salesforce integration user guidance](https://developer.salesforce.com/blogs/2024/02/invoke-rest-apis-with-the-salesforce-integration-user-and-oauth-client-credentials) supports a dedicated identity. Actual grants, scheduled execution and principal use still need license tests. Stop on incompatibility.

* All four sets have zero operational object or field grants. API objects are Private with search and reporting disabled. Preserve this boundary. Use narrowly authorized internal repositories for exact request, usage and cache fields. Test denial through direct API separately from server-side success.
* Nexus_User grants Nexus_Access and class access to NexusProfileService and NexusLibraryPrivacyService. Grant only a future reviewed member entry class if needed. Nexus_Moderator grants moderation. Nexus_Admin has human catalogue and configuration permissions and read access to both configuration types.
* Nexus_Integration_Worker has Nexus_Integration_Persist_Catalogue and both configuration reads, no catalogue CRUD, principal or class grants. The worker gate checks a single active direct assignee, identity, persistence permission and human privilege exclusions. It does not exhaustively detect license, member access or excess system grants. Verify effective privileges including profile, groups, View/Modify All Data and personal records. Do not use catalogue authority alone as proof of dispatch identity.
* Test publisher create and subscriber read requirements in their actual contexts. Keep direct member event access denied. Verify required entry-class and scheduler access separately from trigger-internal execution. NexusCatalogueHandler currently authorizes human managers only. Before persistence require a verified job-scoped service, allowlisted catalogue fields and independent authorization tests. Never grant human management to bridge this gap.
* A future [Named Credential](https://developer.salesforce.com/docs/platform/named-credentials/references/named-credentials-reference/nc-glossary.html) binds the endpoint to an External Credential. Map only the required principal to the worker, verify protocol-specific User External Credential access and negative tests for other actors. [Principal setup](https://developer.salesforce.com/docs/platform/named-credentials/guide/nc-create-oauth-cred.html) and real authentication remain outside this review.

## Platform constraints and recovery

Use [Publish After Commit](https://developer.salesforce.com/docs/platform/platform-events/guide/platform-events-define-ui.html) so rollback cannot expose pending work. A successful publish return acknowledges enqueue only. Correlate EventUuid with the durable attempt and capture [publication callbacks](https://developer.salesforce.com/blogs/2024/08/track-platform-event-publishing-using-apex-callbacks) under Automated Process with minimal evidence access. Callback authority must never imply worker authority. Recheck durable state on late callbacks. A successful publication cannot prove consumption.

Set [PlatformEventSubscriberConfig](https://developer.salesforce.com/docs/platform/api-metadata/references/meta-types/metadata-platformeventsubscriberconfig.html) explicitly and fail closed on Automated Process fallback or wrong actor. The [after-insert subscriber](https://developer.salesforce.com/docs/platform/platform-events/guide/platform-events-subscribe-apex.html) runs asynchronously with synchronous governor limits. Keep it short. [Apex limits](https://developer.salesforce.com/docs/platform/apex-dev/references/apex-dev/apex-gov-limits.html) allow 50 enqueues in synchronous context and one in asynchronous context, 100 callouts and 120 cumulative callout seconds per transaction. Design for one enqueue and one bounded callout per attempt. [Queueable chaining](https://trailhead.salesforce.com/content/learn/modules/asynchronous_apex/async_apex_queueable) allows one child with default Developer Edition depth five. Avoid retry chains. Use a single bounded [scheduled sweep](https://developer.salesforce.com/docs/platform/apex-dev/references/apex-dev/apex-scheduler.html) within the 100 scheduled job limit. Verify scheduler actor separately and never make interactive search wait for a cron tick.

Org limits snapshot showed full remaining allocations of 250,000 daily asynchronous Apex executions, 50,000 hourly published events, 10,000 daily delivered events and five parallel event triggers. These shared allocations have different consumers. Do not apply external delivery metering as an internal trigger throughput estimate. Measure actual usage, backlog and scheduler drift.

| Incident | Safe response and evidence |
|---|---|
| Immediate publish rejection, callback failure or missing notification | Roll back admission on synchronous rejection where possible. Sweep committed unclaimed reservations. Re-notify the same valid attempt after locked recheck. On proven unsent expiry release once and create a distinct generation. Retain old evidence. |
| Duplicate delivery, subscriber outage or lock timeout | Ignore completed or already claimed work. Roll back partial writes and retry contention with bounded jitter under the same identity. Monitor subscriber state and last progress. Reconcile from durable rows even after replay retention ends. |
| Failed Queueable, timeout or post-send DML failure | Match AsyncApexJob and independent delivery evidence. Job failure alone proves neither sent nor unsent. Move uncertain work to Unknown, preserve holds and provider slot, forbid blind resend. Resolve once to Settled on proof of send or Released on proof of non-send. Escalate conflicting or absent evidence. |
| Throttle, transient error or authentication failure | Charge confirmed attempts. First interactive send charges user once, retries consume provider capacity again. At most two retries for 429/500/502/503/504 with jitter and no earlier than normalized Retry-After. After three transient failures allow one probe after 300 seconds per provider/operation. Authentication 401/403 pauses without a timed probe. Do not retry permanent validation failures. 403 needs a dedicated test. |

Monitor oldest Waiting, Reserved, Dispatching and Unknown age, quota headroom, holds versus ledger, duplicate skips, breaker state, publish failures, queue lag and completion percentiles with sample counts. Correlate opaque attempt, event and job IDs with actor, timestamps and sanitized reason codes. Retain unresolved evidence beyond ordinary retention. Restrict diagnostics and exclude queries, tokens and raw responses.

## Independent transaction verification plan

Future approval required. Start with isolated synthetic routes and deterministic no-network outcomes. Keep all real providers disabled. Use Apex unit tests for clock injection, transition matrices, rollback, mocked HTTP, replay, stale stamps and authorization negatives. Use separate authenticated clients with a release barrier and independent Salesforce transactions for contention. Record UTC start, lock acquisition, commit, subscriber, job and settlement times, actor, generation, IDs and results. Confirm overlap from server evidence. Repeat each race with reversed arrival order and fresh keys. Read back all affected rows in a third transaction. Mark non-overlapping runs inconclusive.

| Race or fault | Required observation |
|---|---|
| Same user, two providers at 99/100 daily then 999/1,000 monthly, other windows open | Exactly one remaining slot reserved in each race. Committed plus active holds never exceed either global cap. Repeat at full capacity and across UTC reset. |
| Two users, same provider one slot left and simultaneous missing usage rows | One slot and one canonical bucket. Verify unique-key collision recovery, pacing and single active provider separately. Repeat at half-open cooldown with one probe winner. |
| Same receipt, identical requests and duplicate settlement callers | One root/attempt per intended deduplication scope, authorized joins only, one dispatch claim, one charge and no negative holds. Replaying an expired receipt cannot return a replacement projection. |
| Hold a competing lock across lease expiry or reset | Use an approved bounded test harness without callouts to hold locks. Verify root, attempt, provider pace, operation circuit, provider month, user day and month ordering. Re-read capacity and time after locks. Reject stale generations. Prove actual timeout by observed lock error and zero partial debits. |
| Rollback after publication request, delayed or lost acknowledgement, repeated events with different UUIDs | No delivery on rollback. Committed work visible before subscriber. Recovery of missed publication and simultaneous original/replay must produce one job and one settlement. |
| Wrong subscriber actor, revoked initiator, duplicate job and interrupted send | Verify configured subscriber and job actor independently, job class and creator. Deny wrong actors before send. Simulate crash before and after synthetic delivery. Require evidence before release, preserve Unknown and reconcile once. |
| Sweep overlaps dispatch or settlement | Scheduler cannot steal a live lease, recycle a released generation or clear unresolved evidence. Verify one replacement generation and unchanged historical release. |

Use real event delivery and separate job transactions only under later authorization. Capture failures as well as successes. Clean only identified synthetic fixtures after reconciliation, verify grants and configuration unchanged and preserve redacted results.

## Provider policy and paused routes

All five configuration rows remain disabled, including caching and operation switches. The following values are Nexus monthly budgets and pacing settings. UTC day/month buckets and pacing cannot establish provider billing alignment or rolling-window compliance. Analytics remains Asia/Kolkata.

| Provider | Internal month and pace | External evidence and unresolved gates |
|---|---|---|
| TMDB | 5,000 • 5/s | [Rate guidance](https://developer.themoviedb.org/docs/rate-limiting) describes variable protection around 40/s and 429. Verify token method, actual headers, cache rights and [logo and notice](https://developer.themoviedb.org/docs/faq). |
| RAWG | 16,000 • 2/s | [Plan terms](https://rawg.io/apidocs) describe 20,000/month for qualifying free use and backlinks. Confirm account reset and attribution per page. Resolve safe query-key injection and log redaction before use. |
| AniList | 5,000 • 20/60s | [Limits](https://docs.anilist.co/guide/rate-limiting) describe 90/min and degraded 30/min with Retry-After. Verify burst and current limits. [Terms](https://docs.anilist.co/guide/terms-of-use) restrict competing trackers. Obtain applicable permission or exclude the route. Confirm public query scope and storage restrictions. |
| Kitsu | 5,000 • no configured pace | [Documentation repository](https://github.com/hummingbird-me/api-docs) does not settle current endpoint terms, authentication, rolling limits or reset headers for this assessment. Block until confirmed. |
| MangaDex | 5,000 • 1/s | [Historical documentation](https://gitlab.com/mangadex-pub/mangadex-api-docs/-/blob/4d25c46c7df46c8c8be5f0384262b26ef66ae77c/rate-limits.md) describes IP and endpoint limits and epoch retry timestamps. Reverify shared egress, metadata-only scope, authorization and current restrictions. Do not treat epoch values as delay seconds. |

Require route-specific evidence of fixed reset anchor, rolling interval, shared consumer scope, authentication, attribution and retention as applicable. Normalize delay seconds, HTTP dates and documented provider reset formats against UTC. Reject unsafe or ambiguous timing and defer when uncertain. A stricter external rule always wins.

**Paused route procedure (proposed, no reset interface today)**

1. Freeze affected admissions and retries. Check shared credential impact. Preserve holds and inspect outstanding jobs. Record incident ID, scope, actor, time and sanitized evidence.
2. Require Nexus_Manage_Configuration and applicable setup authorization for correction. A credential custodian checks principal mapping, expiration, terms and policy. Record reviewed changes without secrets. Workers cannot reset their own pause.
3. Obtain explicit reactivation approval. Under lock verify the original pause version and current policy, then authorize one controlled half-open probe. Keep unrelated routes isolated. A failed or ambiguous probe keeps the pause and triggers reconciliation.
4. Restore only the approved scope after confirmed success. Audit approver, operator, previous and new state, probe reference, result and rollback action. Monitor the next window. No reactivation is authorized here.

## PMD comparison

Offline Salesforce Code Analyzer PMD scan of API_Quota*.cls, API_CacheService.cls and API_DiscoveryTest.cls reproduced 2D.2. No critical or high findings. The added discovery test file contributed zero. Current totals by file are cache 36, ledger 29, quota service 33 and quota tests 29. The [2D.1 baseline](PHASE_2D1_VALIDATION.md) supports net rule changes, not exact attribution of each new line.

| Severity and rule | 2D.1 → current | Classification and action |
|---|---|---|
| Moderate cognitive / cyclomatic / standard cyclomatic | 11 → 13 / 14 → 17 / 10 → 12 | Complexity requiring refactoring. Prioritize cache run (41 cognitive), project (36), claimCold (28), service recover (31), reserve (25) and ledger held (22). Pin rollback, authorization and timing invariants before extraction. |
| Moderate NCSS / excessive parameter list | 4 → 4 / 5 → 4 | Maintainability and argument-order risk. Preserve typed settlement outcomes and review remaining long signatures. |
| Moderate Boolean parameters / field count | 4 → 1 / 1 → 1 | Delivery enum reduced ambiguity. Accept remaining counts for this assessment with explicit call-site review and cohesive state ownership. |
| Low ApexDoc / test runAs | 36 → 41 / 16 → 24 | Documentation and test context. Document trust boundaries and clock units. Fixture-only tests cannot prove real worker isolation. |
| Low constructor / method / type NCSS | 1 → 1 / 6 → 8 / 0 → 1 | Complexity and maintainability. Accept constructor size provisionally. Split lifecycle responsibilities only with characterization tests. |

Net moderate 49 → 52, low 59 → 75. No suppression or refactoring. Highest correctness risks are duplicate sends, misclassified uncertainty and authorization drift at handoff.

## Phase 2D.3B decision gate

**No-go today.** Proceed to a bounded synthetic verification build only after explicit approval of the bootstrap and admission failure semantics, opaque reference and projection encoding, transaction-local runtime binding, worker authority and audit model, and a scoped harness with cleanup and rollback. Identify separately which resources may be deployed, which identity may run them and how to prove zero external traffic. Stop if the license or required grants break isolation.

Production remains blocked until independent races, callback loss, real actor and scheduler checks, reconciliation, operator pause recovery, principal controls and provider terms pass with recorded evidence. A synthetic pass alone cannot enable a route. No deployment, assignment, credential, provider call, event publication, scheduled execution, Phase 2E work or Git publication occurred.
