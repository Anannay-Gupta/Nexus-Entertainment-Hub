# Phase 2B.3 · Request lifecycle and accounting controls

Local metadata only. [Delta manifest](../manifest/phase-2b3.xml) adds one field and ten rules to the deployed Phase 2B baseline. [Prior observations](PHASE_2B2_RUNTIME.md) remain applicable in NexusDev until an authorized deployment. No new grants, Apex implementation or Phase 2C work.

## GAP-2B-01 through 04 · Attempt lifecycle

Each cell describes the allowed change to State__c. A dash means reject. Keep means allow an update only if all other checks still pass. A cache hit is a separate diagnostic with no attempt state and cannot become a send. The cache-hit flag and attempt identity are fixed at creation.

| From / to | Waiting | Reserved | Dispatching | Unknown | Settled | Released |
| --- | --- | --- | --- | --- | --- | --- |
| New attempt | Create | Create | — | — | — | — |
| Waiting | Keep | Reserve | — | — | — | Cancel |
| Reserved | — | Keep | Bind | — | — | Unsent |
| Dispatching | — | — | Keep | Hold | Sent | Unsent |
| Unknown | — | — | — | Keep | Reconcile sent | Reconcile unsent |
| Settled | — | — | — | — | Keep | — |
| Released | — | — | — | — | — | Keep |

The [request rules](../force-app/main/default/objects/API_Request_Log__c/validationRules) apply to privileged DML too. They constrain stored values and prior state. They cannot prove an event, callout, authorization, quota debit or reconciliation happened.

| Finding | Metadata protection | Required trusted Apex behavior |
| --- | --- | --- |
| 01 · Premature settlement | Enforce_State_Transitions, Validate_Reservation_Lease, Check_Dispatch_Window and Require_Settlement_Proof require a valid reservation, in-window job binding and ordered send/settlement evidence. An evidence-backed Sent resolution may lack an exact send time. | Verify actual job ownership, phase, grant, attempt key and provider outcome. Settle accounting once under lock. Never fabricate a send time. |
| 02 · Terminal replay | Freeze_Attempt_Binding and Freeze_Terminal_Evidence protect identity, original usage keys, lease, job, resolution, release and settlement evidence. No backwards state transitions. | Recheck the active digest and job, fence stale callbacks, authorize outcome and persistence changes independently. A later provider retry uses a distinct row. |
| 03 · Unsubstantiated release | Require_Release_Reason and Require_Unknown_Resolution supplement Require_Resolution_Evidence. Unknown exits need the matching Sent or Unsent determination, steward, time and evidence reference. Terminal evidence cannot be erased. | Verify the decision maker and evidence source. Release only confirmed unsent holds. Never auto-refund or replay an uncertain request based on elapsed time. |
| 04 · Waiting with holds | No_Unreserved_Details excludes job, reservation, lease and provider/user period keys from Waiting and cache diagnostics. No pre-set send or settlement evidence. | Acquire the actual holds and write their keys in one transaction before requesting after-commit publication. Reject partial acquisition. |

Release_Reason__c is a restricted picklist. Expired, Cancelled, Cache Hit, Access Revoked, Window Changed and Confirmed Unsent explain ordinary release of proven unsent work. Reconciled Unsent requires an Unsent determination. A bound job requires proof it cannot still send, even when its lease expired. The job ID format check only checks syntax. The server must verify the actual AsyncApexJob and correlate the job and request.

Attempt state is independent of the logical root outcome. Updating permitted result or persistence fields after settlement need not reopen the attempt. For an unsent re-reservation, retain the released evidence and create a new reservation generation under lock. Keep the same logical key and send ordinal, fence the old job, use a distinct generation-specific attempt key and transfer the active claim atomically. No extra user charge. This refines the earlier in-place rebinding proposal.

## GAP-2B-05 · Capacity and races

The [user quota rule](../force-app/main/default/objects/API_Usage__c/validationRules/Check_User_Quota_Total.validationRule-meta.xml) rejects a single row whose committed plus reserved count exceeds its configured user limit. Daily capacity is the lesser of the configured value and the absolute ceiling of 100. Monthly capacity uses the existing 1,000 setting. Missing limits fail closed. This prevents the observed invalid totals but cannot prevent stale writes, duplicate logical periods, or two callers publishing against the same unit.

**Future atomic reservation contract.** No production quota service was added or concurrency certification claimed.

1. Authorize the request and resolve the canonical scope keys and UTC user periods on the server. Exclude provider from user keys. Resolve missing counters through unique insertion and restart after competing creation. Never treat contention as a zero count.
2. Lock the request root, provider pacing slot, operation circuit, provider month, user day and user month in that order on every applicable path. Re-read the locked values. Recheck cache, active digest, expiry, window, circuit and dispatch eligibility.
3. For every applicable budget require committed + reserved + proposed units ≤ limit. Include Unknown in reserved exactly once. A fresh hit or join costs zero. Initial interactive send reserves a daily and monthly user unit. Each outbound attempt reserves a provider unit. Automatic retries and trusted background work do not reserve user units.
4. Apply all holds, period keys, dispatch slot and lease atomically. Only then request publication after commit. Roll back all changes on any failure before commit. Reconcile missed delivery using the same reservation. Never hold a lock across a network call.
5. Reacquire locks for settlement. Match the current job, attempt and prior state. Convert one hold to one committed unit per applicable counter on confirmed send. Release only proven unsent units. Preserve unresolved holds and reject duplicate callbacks. A retry never moves prior charges to a new window.

**Required independent-transaction tests when the service exists.** Race distinct requests across two providers at 99/100 daily and 999/1,000 monthly. Expect one winner and one publication, with no partial provider debit for the loser. Race identical submissions, missing counter creation and the last provider unit. Inject enqueue failure, contention, rollover, lost delivery, duplicate settlement, two automatic retries and concurrent recovery. Check counts and event cardinality after commit. The earlier pilot used a substitute single counter.

## GAP-2B-06 · Retention, archival and exceptional deletion

Keep application roles without direct operational Delete permissions. Provide no generic deletion endpoint. Future retention code must deny unresolved or linked active requests and require a dedicated authorized archival operation. Preserve resolution evidence and audit history independently of the row being removed. System Administrator privileges remain unchanged. A platform administrator can delete rows or alter enforcement. The org alone cannot provide absolute immutability against that authority.

**Exceptional removal procedure**

1. Record an incident or change reference, exact record and period keys, justification, affected counts, requester and named approver. Confirm the request is resolved, no pending or Unknown holds or linked jobs depend on it, and no retention hold applies. Stop if any dependency remains.
2. Apply 30 days for resolved diagnostics and 90 days for closed counters. Keep evidence and linked rows beyond those windows when necessary. Record explicit approval of any early exception. Remove transient personal inputs separately from accounting retention.
3. Archive the minimum sanitized evidence in a restricted location with independent access controls. Preserve resolution, evidence references, actor, UTC times, accounting before and after, affected IDs and approval reference. Verify archive readability and integrity before removal. Never archive secrets or raw searches.
4. The designated administrator reviews the exact IDs and performs only the approved removal. Avoid purge. Record executor, UTC timestamp, outcome per ID and archive verification in a separate audit record. Reconcile remaining totals and have a reviewer verify the scope. On discrepancy stop, recover where possible and retain the incident evidence.

This is a documented procedure. Automated archival, audit export and a protected service deletion path remain future work.

## Check-only evidence · NexusDev · 20 December 2026 UTC

| Job | Contents | Outcome |
| --- | --- | --- |
| 0Afaj00000vxvmHCAQ | Delta and initial temporary tests | 23 passed |
| 0Afaj00000vxywzCAA | Delta plus temporary NxB23LifecycleProbe, 11 focused and 14 existing tests | 25 passed at 11:54:32 |
| 0Afaj00000vxzBVCAY | Exact 11-component delta alone, RunLocalTests | 14 passed at 11:55:24, zero component errors |

Final command from the project root

```powershell
sf project deploy validate --manifest manifest/phase-2b3.xml --target-org NexusDev --api-version 65.0 --test-level RunLocalTests --wait 10 --json
```

The temporary test package used the same delta and a check-only test class outside the project. All 21 forbidden state pairs, six same-state updates and nine permitted forward edges were exercised. Tests covered invalid creation, cache isolation, leases, evidence conflicts, both reconciliation outcomes, terminal tampering, background and retry bindings, 99+1 versus 99+2, 101+1, 100+0 and 999+1 versus 999+2. The deletion test confirmed no operational Delete grant from the four Nexus permission sets and deliberately demonstrated that the platform administrator could delete a synthetic Unknown row in a rolled-back test.

Regression breakdown per final run was NexusAccessTest 6, NexusFoundationTest 7 and NexusBulkTest 1. Readback confirmed checkOnly=true, no probe class, no Release_Reason__c on the org, the four original request rules, zero operational records and zero enabled providers. No deployment, assignments, provider traffic or Phase 2C implementation.
