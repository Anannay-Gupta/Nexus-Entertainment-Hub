# Phase 2D · Quotas and recovery

Local Apex review checkpoint. Follow the [integration contracts](PHASE_2A_CONTRACTS.md) §§1–6, [lifecycle matrix](PHASE_2B3_HARDENING.md) and [receipt protection](PHASE_2C2_HARDENING.md). No org validation, deployment, credential work or provider activation.

## Components and transactions

- API_CacheService adds cold admission after the existing member, policy, cache and submission checks. A short-lived private guard serializes the five-group member cap. The unique root digest elects a winner across members. Duplicate insert handling rereads claims and cache. Savepoint rollback protects receipt and claim consistency. Fresh hits, joins and polls never create quota holds.
- API_QuotaService.process takes one attempt key and action per transaction. The worker path checks the assigned steward and scoped permission, locks the current digest owner then the specific generation, and checks the initiating member's direct active grant. Scheduled work has no initiator. No member-facing method accepts a billing identity, price or outcome.
- API_QuotaLedger locks provider pacing, operation circuit, provider month, then applicable user day and month. Fixed keys preserve exact UTC intervals. User keys exclude providers. Missing buckets use unique inserts. On lock or first-insert conflict the caller must abort and retry in a bounded fresh transaction. Committed plus held capacity includes uncertain deliveries. The service defers a lease that would cross a boundary.
- reserve acquires holds before requesting an after-commit notification. An immediate rejection rolls back the transaction. renotify uses the same live hold. bind calls the trusted enqueue operation and stores its job ID together. maySend checks the actual Queueable context and job, reauthorizes and rereads cache, intervals and slot without DML or locks.
- recover inspects delivery evidence. Expired unbound work can release. Elapsed time alone never refunds Dispatching. Unknown retains the slot and counters until a trusted Sent or Unsent decision with an audit reference. Proven unsent replacement keeps its ordinal, advances generation and preserves the old evidence. Terminal duplicates are ignored.
- A confirmed send consumes the original holds even on error or access revocation. Only the first interactive send consumes member capacity. retry creates a provider-only child after eligible backoff. Retry-After, completion pacing, per-operation circuit cooldown and one exclusive half-open probe constrain traffic. Only a matching persisted result fingerprint can become Ready. A cache fill before bind releases the hold and preserves the original receipt.

## Activation boundary

RuntimePort has a test implementation only. Production admission and execution fail closed. No event, subscriber, Queueable transport, scheduled sweep, provider adapter or publisher was installed. The future binding must select due work, bound contention retries, verify the API-only identity, principal and current rights, publish after commit, enqueue one sender, and supply independently verified delivery and job evidence. Never accept these decisions from an event payload. No scheduler or HTTP traffic runs from this change.

Only an explicitly reviewed UTC calendar month is understood by the current provider window guard. All real provider windows remain unapproved. Support for other resets, provider-specific pauses and stricter rolling limits requires review before activation. No billing assumptions or credentials were added to the five disabled provider records.

## Offline checks and remaining work

API_QuotaTest contains 18 unexecuted methods covering membership, duplicate claims and callbacks, last-unit user capacity across providers, provider limits, cache races, rollback, expiry, retries, pacing, circuits, unknown delivery, reconciliation, revocation and generation fencing. Synthetic dispatch and evidence are isolated to tests. Sequential contention scenarios do not prove concurrent Salesforce behavior.

Local PMD on the four affected Apex files reported 0 critical, 0 high, 49 moderate and 59 low findings. Most relate to complexity, documentation, test actor context, parameter counts and class size. API 65.0 descriptors, local object and field names, disabled provider flags and whitespace were checked. PMD does not establish Salesforce compilation or coverage.

Next validation should compile the four classes check-only, execute the 18 new methods and 25 existing methods, and examine limits, access and coverage. Independently exercise true simultaneous claims, last-unit races, midnight rollover, provider pacing under queue delays, evidence verification and event rollback before any live use.
