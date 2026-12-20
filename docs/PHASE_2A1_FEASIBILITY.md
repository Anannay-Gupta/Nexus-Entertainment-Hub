# Phase 2A.1 · Feasibility review

**Historical review.** The [final contract](PHASE_2A_CONTRACTS.md) supersedes the proposals below. The [Salesforce pilot](PHASE_2A2_RESULTS.md) followed this local assessment. Reserve before publication and use Nexus_Integration_Persist_Catalogue exclusively for automation.

20 December 2026, Asia/Kolkata. This amendment supersedes conflicting parts of the [2A contracts](PHASE_2A_CONTRACTS.md) and [plan](PHASE_2_PLAN.md). A–D are approved with the following refinements. Local model checks passed. Salesforce execution and performance remain unverified. No schema freeze.

## A. Two execution paths

1. Interactive requests authenticate the current member, validate scope and immediately return fresh authorized results from cache or the local catalogue where sufficient. Return available groups independently. On a cold miss, atomically claim work and return a caller-bound pending receipt. Never require the scheduled dispatcher for normal interactive delivery. Show permitted local fallback when the immediate route is unavailable.
2. **Proposed cold path requiring approval.** Publish a minimal after-commit platform event containing an opaque work reference. Configure the subscriber to run as the dedicated worker through PlatformEventSubscriberConfig. Reject the default Automated Process context or mismatched identity. Re-read the private root, permissions and active policy. Reserve and bind a callout Queueable atomically under lock. A duplicate or replayed notification cannot acquire an occupied slot. Commit before the worker sends. A bulk subscriber must respect the child-job limit, drain bounded batches and leave failed notifications recoverable. This adds event metadata and subscriber configuration outside the 24 stored objects. No event payload may contain query text, credentials or results. Measure event delivery limits and queue latency before adoption.
3. **Synchronous provider calls are conditional.** A member cannot use a worker-only credential. Reservation DML and a subsequent callout cannot share the same transaction. A second client action with a receipt alone cannot prevent concurrent sends. Allow a synchronous outbound path only after proving credential isolation, prior committed reservation and exclusive dispatch under replay. No current provider meets that proof. Do not grant members principal access or relax quotas. An event-driven miss is asynchronous and can still be delayed.
4. Background Queueable and scheduled work owns retries, refresh, reconciliation and catalogue persistence. For successful interactive results, settle accounting and make a permitted short-lived projection available before catalogue persistence. Track persistence independently on the root with proposed Persistence_State__c (NotRequired, Pending, Complete, Failed). Retry only local idempotent upserts after a persistence error. Recheck initiator and worker rights. Keep the permitted projection until persistence or expiry, whichever comes first. Missed wake-ups are recovery work. Never resend simply to repair local persistence.
5. Measure interactive cache-hit latency and time to first usable cold result separately, including queue time. A pending receipt is not a result. No interactive p95 has been approved. The 90-second p95 applies only to ordinary background completion, measured from eligibility to completion. Report delays for throttling, backoff and manual reconciliation separately.

Salesforce references for [callout ordering](https://help.salesforce.com/s/articleView?id=000394416&language=en_US&type=1), [principal access](https://developer.salesforce.com/docs/platform/named-credentials/references/named-credentials-reference/nc-glossary.html) and [subscriber identity](https://developer.salesforce.com/docs/platform/platform-events/guide/platform-events-trigger-config.html).

### License and authorization findings

NexusDev was connected. Read-only UserLicense and Profile queries returned the following snapshot.

| License | Total | Used | Free | Inspected candidate profile |
| --- | ---: | ---: | ---: | --- |
| Salesforce Integration | 1 | 0 | 1 | Minimum Access - API Only Integrations |
| Salesforce Platform | 6 | 0 | 6 | Standard Platform User |
| Salesforce | 4 | 2 | 2 | Minimum Access - Salesforce |

These profiles reported both View All Data and Modify All Data false. Counts do not prove license compatibility. Recheck availability immediately before provisioning. Evaluate the API-only seat first for supported usage, permission assignments, scheduling, subscriber execution, custom object access and credential grants. If unsuitable, review a minimal Platform profile before considering a full seat. No purchase or assignment assumed.

**Least-privilege decision.** Nexus_Admin includes Nexus_Manage_Configuration. The Phase 1F guard requires Nexus_Admin alongside catalogue grants. Recommend a narrowly bounded new worker authorization branch with an active direct Nexus_Integration_Worker assignment, explicit Nexus_Manage_Catalogue, verified designated identity, trusted job binding, approved object/field access and only required principals. No Nexus_Admin, unrestricted admin, configuration, moderation or personal data access. Keep the human manager path unchanged. Deny direct worker API edits outside the authorized persistence path. This changes the dual-grant rule for automation only and needs approval. Verify effective permissions after assignment. Never identify a worker by profile name.

## B. Accounting and recovery

Keep the three existing API objects. Use the contract's unique claim, deterministic row locks, conditional slot ownership and atomic reservation with rollback on any failed hold or enqueue. Recheck after obtaining locks. Settlement uses a locked state transition keyed to the attempt and job. Late outcomes reconcile once. Unknown holds, linked counters and evidence survive every normal purge until resolved. Purge transient input independently. Use UTC calendar boundaries for user quotas, provider-specific billing windows and Asia/Kolkata for analytics.

Use a random client submission key scoped to authenticated member and group. Persist its fingerprint plus canonical request digest and logical request binding in private API_Cache__c mappings. Enforce uniqueness atomically. Keep mapping namespaces separate from response caching. A repeat within ten minutes returns the same pending work or terminal outcome without charging again. Conflicting input with the same live key returns IDEMPOTENCY_CONFLICT. If the result expired, return RESULT_EXPIRED without a new send. Distinct members join by active digest with independent receipts. Cache eviction cannot erase active idempotency bindings.

An explicitly requested renewal on an authorized pending poll before expiry extends both mapping and receipt to ten minutes from server time. Recheck ownership and grant under lock. Ordinary polls do not extend either. Terminal results retain only the remaining recovery window. At or after expiry reject the old receipt. Fresh submission rechecks active or Unknown work and cache before any new charge. Renewal cannot extend queue lifetime, the five-minute reservation, retry count or provider retention. Never refund on receipt expiry.

## C. Discovery

Enforce 2–100 trimmed characters, 350 ms debounce, independent category cursors and up to 20 items per page per category. Record each provider's documented scale and operation in the adapter capability matrix before enabling scores. For a verified zero-based scale multiply by ten and divide by the documented maximum, rounding once to two decimal places. A different scale requires a reviewed mapping. Missing, malformed, unverified or out-of-range scores remain null. Zero is valid only when supplied and valid. Never read or update personal or community scores during normalization.

## D. Recovery policy

Search 15 minutes, trending and popular one hour, details 24 hours, shortened or disabled by provider rules. Two automatic retries maximum. Maintain separate circuit rows using proposed API_Usage__c scope Operation Circuit and a unique provider plus operation key. Keep the provider-wide pacing slot and monthly counts shared. Lock the circuit after provider pacing and before monthly counters. Three consecutive transient failures open only that operation for five minutes. Success resets the streak. Respect longer provider-wide delays across all operations.

On cooldown expiry elect one eligible half-open attempt under lock, binding its attempt key. All competing probes wait or receive fallback. Count the probe under normal quota rules. A matching success closes the circuit, a failed probe reopens it for five minutes. Fence stale probe results. Release a proven unsent probe for re-election and reconcile uncertain delivery before allowing another. Never treat cooldown expiry alone as recovery.

## Evidence and remaining gates

A second test released 12 Node worker threads using separate SQLite connections against a shared test database. Exactly one unique claim succeeded and exactly one conditional decrement won the final quota unit. SQLite serialized writes. The test did not measure Salesforce row locks.

Ran an in-memory Node 26 SQLite model locally. Both provider acquisition orders competed for the last user unit in serialized transactions. The second reservation rolled back, 100 repeated claims joined, Unknown preserved both holds and repeated settlement charged once. A simulated failing detail circuit left search open and admitted one of 20 sequential probe candidates. Renewal at second 599 extended expiry to 1199. Five score checks covered two scales, missing, zero and unknown maximum. These checks exercise model invariants only. They do not establish Salesforce locking behavior or concurrent throughput.

Before 2B, obtain approval for the event path and worker authorization change. Separately authorize an isolated Salesforce mock test to measure real dispatch identity, license compatibility, revocation, competing transactions, replay and crash recovery, API 65.0 limits and p95 latency. Use synthetic data and HttpCalloutMock. No live provider secret is required. Keep production routes disabled. Existing provider evidence gates remain unchanged.
