# Phase 2B.4 · Live verification in NexusDev

20 December 2026 · Developer Edition · Salesforce API 65.0

**One finding remains open.** All 20 active rules rejected their targeted invalid inputs and the full [lifecycle matrix](PHASE_2B3_HARDENING.md) matched. A privileged caller could place a previously unused in-flight digest on a released row. No permanent rule changes were made.

## Method and limits

The connected administrator initially lacked field access, including Response_Data__c. With approval, NxB24FixtureFields temporarily supplied only 30 missing field grants on the three operational objects. No object, system, app role or credential grants were added. The tests used committed Salesforce record inserts, updates and independent SOQL reads in the deployed org. Only synthetic data with the NX24Q71F- prefix was used. Job identifiers, timestamps, provider codes and evidence references were fixtures. No event, integration worker, real job binding, outbound provider call or credential was used.

## Lifecycle results

Each cell used its own live request row. Yes means accepted and persisted. No means rejected with the transition rule message and the prior state retained. All 36 outcomes were checked by ID after DML.

| From / to | Waiting | Reserved | Dispatching | Unknown | Settled | Released |
| --- | --- | --- | --- | --- | --- | --- |
| Waiting | Yes | Yes | No | No | No | Yes |
| Reserved | No | Yes | Yes | No | No | Yes |
| Dispatching | No | No | Yes | Yes | Yes | Yes |
| Unknown | No | No | No | Yes | Yes | Yes |
| Settled | No | No | No | No | Yes | No |
| Released | No | No | No | No | No | Yes |

All nine forward transitions and six same-state updates succeeded. All 21 prohibited transitions failed. Unknown → Settled included a Sent reconciliation with no precise send time. Unknown → Released used Reconciled Unsent with an Unsent decision. Missing job ID, missing reconciliation for either outcome and conflicting Sent evidence on release were also rejected.

## Rule-by-rule checks

For every row below a separate negative probe returned FIELD_CUSTOM_VALIDATION_EXCEPTION and the exact deployed rule message. Some writes also violated another rule. Positive controls included a permitted cache projection, fixed daily and monthly counters, and the lifecycle records above.

| Active rule | Rejected input |
| --- | --- |
| Require_Projection_Provider | Search result without provider |
| Require_Response_Data | Missing cached data |
| Match_Period_To_Scope | Daily user scope with monthly period |
| Match_Provider_To_Scope | Global user scope with provider |
| Nonnegative_Counters | Negative reservation count |
| Require_Fixed_Window | Missing UTC start |
| Check_User_Quota_Total | 101 committed plus one held on the daily row |
| Check_Attempt_Identity | Fourth attempt |
| Check_Reservation_Binding | Reservation without provider period key |
| Protect_Global_User_Charge | Background work with user keys |
| Require_Resolution_Evidence | Evidence reference alone |
| Check_Dispatch_Window | Malformed job ID |
| Enforce_State_Transitions | New attempt starting in Unknown |
| Freeze_Attempt_Binding | Replacement of the dispatching job ID |
| Freeze_Terminal_Evidence | Change of release reason |
| No_Unreserved_Details | Waiting with reservation and period keys |
| Require_Release_Reason | Release without reason |
| Require_Settlement_Proof | Dispatching to Settled without send evidence |
| Require_Unknown_Resolution | Unknown to Released citing expiry alone |
| Validate_Reservation_Lease | Reservation exceeding the configured 300 seconds |

## Reservation generations and open finding B24-01

The same logical request NX24Q71F-Gen retained send ordinal 1. The first row a0Aaj00000JM4q1EAD reached Unknown and then Released with documented Unsent evidence. The second row a0Aaj00000JM4tFEAT used a distinct attempt key ending in Gen-2 and acquired the original digest. Generations were distinguished by attempt key, not a separate generation field. The old attempt key returned DUPLICATE_VALUE. Reopening the old row and rewriting its evidence failed. The original selected fields, including job, reservation timestamps, usage keys, release reason and reconciliation information matched the pre-generation snapshot.

**B24-01 · Released rows can acquire an unused digest.** The old row could not reclaim the second generation's occupied digest because of uniqueness. Assigning NX24Q71F-Orphan-D succeeded and was confirmed by SOQL while State__c remained Released. The test cleared the digest and verified the original snapshot again. Such a claim could block legitimate future work or cause an incorrect join. No duplicate charge, send or ordinary-member exploit was observed.

Recommend rejecting a new or replaced nonblank In_Flight_Key__c on Released rows while permitting the existing claim to be cleared. Preserve the separate contract for a Settled root that legitimately retains its digest through retry backoff. Verify release and claim transfer under lock in the future service. This pilot used separate transactions and did not test atomic transfer.

## Capacity, regression and cleanup

Daily 99+1 and 100+0 succeeded. Daily 99+2, 100+1 and 101+1 failed. Monthly 999+1 and 1000+0 succeeded. Monthly 999+2 and 1000+1 failed. Reads confirmed that rejected updates did not change the counters. These were sequential row checks only. Concurrency, server-calculated accounting, job authenticity and atomic multi-counter reservation remain unverified.

Standalone RunLocalTests job 707aj00001boWqV passed 17 reported executions with zero skipped or failed. Those comprised 14 test methods (NexusAccessTest 6, NexusFoundationTest 7, NexusBulkTest 1) and three setup methods. Both temporary permission package validations also passed all 14 tests.

Temporary field set validation 0Afaj00000vy1GXCAY and installation 0Afaj00000vxq0ACAQ. Removed assignment 0Paaj00001IrxdNCAR. Removal validation 0Afaj00000vy2J3CAI and cleanup 0Afaj00000vy2ZBCAY. Deleted only the 38 request rows, two usage rows and one cache row checked against this run's exact IDs, creator and prefix. No purge. Final active counts returned to the starting zero. The temporary set and assignment were absent, and the administrator's visible custom field counts returned to 3 cache, 4 request and 4 usage. All 20 rules remained active.

The original administrator retained Nexus_User and Nexus_Admin. The pilot worker remained inactive with zero integration seats used. All providers stayed disabled. No Phase 2C work was performed.
