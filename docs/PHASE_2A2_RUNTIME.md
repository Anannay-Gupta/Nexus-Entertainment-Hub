# Phase 2A.2 · Salesforce runtime validation

**Historical acceptance plan.** The temporary pilot was completed and removed. See [observed results](PHASE_2A2_RESULTS.md) and the [final integration contract](PHASE_2A_CONTRACTS.md). No further provisioning or deployment is authorized.

## Observed in NexusDev

On 20 December 2026 at 10:21 IST the CLI organization ID matched the previously verified NexusDev ID. Read-only UserLicense and PermissionSetLicense queries found the following.

| Resource | Total | Used | Free |
| --- | ---: | ---: | ---: |
| Salesforce Integration user license | 1 | 0 | 1 |
| Salesforce API Integration permission-set license, active | 1 | 0 | 1 |
| Salesforce Platform user license | 6 | 0 | 6 |
| Salesforce user license | 4 | 2 | 2 |

The two integration rows represent different entitlements, not two users. Recheck before provisioning. PermissionSet and CustomPermission inventories returned the three original Nexus sets and four original Nexus permissions only. EntityDefinition returned no matches for API_Request_Log__c, API_Usage__c or API_Cache__c. The local [catalogue guard](../force-app/main/default/classes/NexusCatalogueHandler.cls) still uses only the human manager check. This snapshot predates the pilot.

## E · Dispatch approved for testing only

1. Authorize the member, normalize input, derive the initiator from the session and check permitted caches. On an eligible miss, claim the unique digest and bind the caller's idempotency key. Under deterministic locks recheck committed and reserved counts, pacing and circuit eligibility. Reserve the actual applicable units and persist the root, attempt, original period keys and lease **before event publication**. Joiners receive independent receipts without a second hold. Waiting work without capacity cannot dispatch.
2. In that same transaction request Publish After Commit with only an opaque work reference. Roll back on immediate enqueue rejection. A rollback must leave no dispatchable work. Publication acceptance alone does not prove delivery. Detect failed publication and missed delivery via callback or a sweep of unbound reservations. Re-notify the same eligible reservation without reserving again. Fence expired attempts before release or re-reservation.
3. Configure PlatformEventSubscriberConfig to select the actual worker. Reject any other context. Lock the referenced durable root and attempt. Ignore payload claims about member, provider, quota, state or authorization. Verify the stored initiator, membership, canonical input, enabled route, current reservation, lease, period, dispatch slot and absence of an active job. Unknown, forged, stale, duplicated and terminal references cannot dispatch. A valid reference confers no authority to change any request property.
4. The subscriber performs no HTTP callout. It enqueues a Queueable implementing Database.AllowsCallouts and binds its returned job ID to the attempt in the same transaction. On rollback there must be no live binding. Respect asynchronous batch and enqueue limits. Leave excess work durably recoverable.
5. In the separate Queueable transaction verify worker identity, bound job ID, authorization, current slot, period and eligibility again before any send. Do no reservation DML before the callout in this transaction. Settle once under lock using durable keys. Never replay an uncertain send. Return allowlisted results through caller-bound receipts. Persist authorized catalogue projections separately so a local write failure cannot cause another provider charge.

## F · Dedicated worker authorization approved with revision

| Authority | Required permission | Scope |
| --- | --- | --- |
| Human catalogue manager | Nexus_Manage_Catalogue | Preserve existing human membership and Nexus_Admin checks |
| Trusted worker | Nexus_Integration_Persist_Catalogue | Active direct Nexus_Integration_Worker assignment, designated identity and verified persistence operation only |
| Configuration administrator | Nexus_Manage_Configuration | Preserve existing membership and Nexus_Admin checks |

Future NexusCatalogueHandler logic must retain the human branch and accept the worker only within an internal, transaction-scoped persistence operation bound to a verified job, normalized result, allowed record keys, fields and insert/update actions. Clear context on all exits. Recheck every row and preserve existing key generation and validation. Reject direct API edits, deletes, arbitrary records, reentrant unrelated writes and permission-only attempts. A client flag or event field cannot establish the trusted context.

Exclude Nexus_Admin, Nexus_User, human catalogue management, configuration, moderation, personal object access, View All Data and Modify All Data from the worker. Grant only necessary operational and catalogue CRUD/FLS, execution access and approved credential principals. Verify actual effective rights including profile and license-derived access. Member authorization is checked against the stored initiator independently of worker authority.

## Runtime evidence required before 2B

The following is the original acceptance plan. See the results report for tested and deferred cases. No secret values.

| Test | Required Salesforce evidence |
| --- | --- |
| Integration license | Try the API-only integration seat first with the necessary permission-set license and grants. Test all three operational objects, catalogue insert/update, Apex execution, event subscription, Queueable, principal and scheduled dispatcher if assigned. Identify assignment versus execution failures. Evaluate Platform next if an essential capability fails. |
| Event identity | Compare actual subscriber identity to configured worker. Submit forged, replayed and unknown references. No unauthorized job or changed quota. |
| Queueable | Match subscriber job binding, actual running user and attempt. Demonstrate a separate callout transaction. |
| Principal | Separately authorize a controlled endpoint and owner-configured test principal. Verify successful worker access and denied member access. An HTTP mock cannot prove principal resolution. |
| Ordering | Compare committed reservation observed by subscriber with originating request. Force submission rollback and verify no event processing, holds or job. |
| Duplicate delivery | Replay the same event and submission concurrently. Expect one initial send, one settlement and no additional hold. Repeat a terminal delivery. |
| Concurrency | Use independent simultaneous Salesforce transactions for identical misses and distinct requests racing the final user and provider units. Verify unique claims, rollback, lock handling, no overspend and no stranded holds. |
| Recovery | Exercise publication failure, abandoned reservation, job rollback, lease expiry, uncertain send, late settlement and failed persistence. Preserve unresolved evidence. Confirm exactly one half-open probe. |
| Isolation | Test allowed job-bound persistence, direct writes, deletes, personal record reads, configuration and moderation denials. Remove the worker grant mid-flight and confirm fail-closed behavior. Rerun human catalogue tests. |
| Performance | Measure request-to-subscriber, subscriber-to-job, request-to-first-usable-result and background completion individually. Report sample count, failures, p50 and p95 for warm and cold paths. Pending is not a result. Apply 90-second p95 only to ordinary background work. |

## Authorization boundary

Temporary test resources also require approval. First agree on an isolated environment, temporary operational schema or representative fixtures, test identities, grants, event and subscriber configuration, Apex and deployment scope, plus rollback and evidence retention. Fixtures alone cannot certify final object access. A separate owner-managed test principal and outbound test authorization are needed for the real credential check. Preserve the Phase 1F baseline, restore temporary changes and verify cleanup. No Phase 2B schema freeze until the evidence is reviewed.
