# Phase 2D.3C — Local reservation and worker dispatch

22 December 2026. Local candidate only, based on the [approved handoff](PHASE_2D3B_DESIGN_AMENDMENT.md). No org validation, installation, worker assignment, schedule, credential, event publication or provider traffic. Earlier 2D.2 check-only results do not cover this source.

## Implementation

* API_CacheService keeps a one-use private reference to successful inserts from the authenticated submission. Joined winners, replay, cache hits and polling are excluded. API_QuotaService.reserveInitial verifies the same reference, caller, fresh attempt, ownership and canonical route. It never accepts a member-supplied charge, identity or action. The existing discovery savepoint covers the guard, roots, ledger, private mappings and deferred events.
* API_QuotaLedger.initialLocks handles up to five newly inserted roots. These are already write-locked by their inserting transaction. Sort by provider, operation and digest, then lock distinct pacing rows, circuits, provider months and global user days/months in tiers. Refresh after locking, share planned counters, and flush once. Global hard ceilings are 100 daily and 1,000 monthly alongside configuration. A provider slot can admit only one of two categories on the same provider. Winners follow digest order within a route.
* Policy or capacity denial releases the provisional Waiting row as Cancelled and clears its digest. Late cache fills use Cache Hit and recheck the projection. Empty seeded counters may remain on an ordinary denial. No units are held for it. Integrity errors, stale windows, expired work and immediate publish rejection abort admission. Concurrent first-insert collisions on counters require a fresh transaction. Never retry ambiguous sends as new work.
* API_DispatchRuntime bulk publishes Nexus_Dispatch__e with PublishAfterCommit. Work_Reference__c carries only a random token. The private Other mapping holds a fingerprint key, exact attempt key, UUID and publication state until one day after work expiry. This mapping is a notification aid. Preserve unresolved ledger evidence independently. The failure callback can mark only matching mappings. Queued does not establish delivery.
* NexusDispatchSubscriber verifies the worker and resolves one notice before calling the fixed bind operation. Wrong actors fail closed. Unmapped, expired, duplicate and terminal work cannot initiate another claim. A batch larger than one is left to recovery. Bind and enqueue share a transaction. API_SendJob uses the existing job, identity, slot and lease checks before the sender boundary. The worker must hold the dedicated permission and unique direct assignment on the Salesforce Integration license without Nexus member or human management privileges. No direct operational CRUD grants were added.
* API_DispatchSweep is unscheduled. It pages by ID with a private cursor and attempts up to three candidates. A 30-second age filter applies to Reserved, Dispatching and Unknown. A separate per-generation wake marker limits repeated notices. Retry selects the latest settled ordinal under the existing root guard. A failed job without evidence becomes Unknown. Unresolved work retains its holds. No automatic release on job failure or automatic Queueable finalizer resend.
* Sender and independent reconciliation interfaces are intentionally unbound. Availability remains false without a sender. A future adapter must revalidate the initiator, principal, route and job, and return verified evidence. Unknown requires independently correlated evidence. No production provider adapter or administrative override exists. All five providers remain disabled.

## Environment-specific subscriber configuration

A worker username cannot be inferred from the repository. Keep this template outside the deployable package until a dedicated identity is approved and verified. Require a matching subscriber configuration before any activation. Never fall back to Automated Process for worker operations.

```xml
<PlatformEventSubscriberConfig xmlns="http://soap.sforce.com/2006/04/metadata">
    <batchSize>1</batchSize>
    <isProtected>false</isProtected>
    <masterLabel>Nexus Dispatch Worker</masterLabel>
    <platformEventConsumer>NexusDispatchSubscriber</platformEventConsumer>
    <user>REPLACE_WITH_VERIFIED_WORKER_USERNAME</user>
</PlatformEventSubscriberConfig>
```

Verify this template against the target API at configuration time. Confirm least privilege including effective system permissions, operational and personal CRUD denial and subscriber execution rights. No permission changes are bundled.

## Local validation and next gate

Salesforce CLI source conversion of force-app to a temporary Metadata API directory returned status 0. Converted event metadata has one required Text(64) field and PublishAfterCommit. Local XML parsing and git diff --check passed with line-ending warnings. Conversion does not compile Apex.

Analyzer — Salesforce Code Analyzer, PMD on API_*.cls and NexusDispatchSubscriber.trigger with the unrelated Flow engine disabled. No rules suppressed. Addressed eager describe, callback sharing and local cleanup findings. The scan scope includes management and transport code beyond the previous baseline.

```text
Found 176 violation(s) across 8 file(s):
    67 Moderate severity violation(s) found.
    109 Low severity violation(s) found.
```

No critical or high findings. Remaining warnings include 69 ApexDoc, 27 runAs, 52 complexity, 20 size, six parameter, one field count and one Queueable finalizer finding. Review recovery complexity and measure bulk governor use. The durable sweep handles failed jobs without assuming a resend is safe.

Testing — test_execution=unavailable: local-only scope. Salesforce compilation and execution require separate authorization. API_QuotaTest now contains 37 methods, including ten additions for member reservation/replay, beneficiary injection, forged capability, publish rejection rollback, shared capacity, worker command denial, duplicate notification, sweep recovery, sender construction and publisher authority. Existing admission assertions now expect the first hold during discovery. Planned suite includes 11 discovery and 14 foundation tests for 62 total. No coverage measurement yet.

Before deployment run check-only compilation and tests. Then independently authorize synthetic runtime checks for actual event delivery and callback loss, queue identity and job status, scheduler access, disabled and revoked actors, clock rollover, contention, duplicate delivery, recovery, multiple category groups and worst-case governor usage. Test doubles do not demonstrate independent transactions. Review sweep failures and cursor progress under contention before scheduling. No Phase 2E work.
