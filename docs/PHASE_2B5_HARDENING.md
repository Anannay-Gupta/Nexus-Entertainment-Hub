# Phase 2B.5 · Released request digest integrity

**Validated locally and in Salesforce check-only mode on 20 December 2026. No deployment.** The correction for B24-01 is ready for review. The live NexusDev rules still allow the behavior observed in [Phase 2B.4](PHASE_2B4_RUNTIME.md).

## Finding and scope

A released generation could acquire an unused In_Flight_Key__c. Database uniqueness rejected an occupied key but allowed the orphan claim, potentially blocking an unrelated request. The original row remained Released.

Before editing, the NexusDev API_Request_Log__c definition showed private internal and external sharing, 32 fields and 13 active rules. All 13 formulas and messages matched local source. In_Flight_Key__c is optional Text(64), unique with case-insensitive uniqueness. State__c is a restricted picklist. Existing rules protect state, bound attempt identity and terminal accounting evidence but leave the digest available for retry coordination.

The [single-rule manifest](../manifest/phase-2b5.xml) contains only [API_Request_Log__c.Protect_Released_Digest](../force-app/main/default/objects/API_Request_Log__c/validationRules/Protect_Released_Digest.validationRule-meta.xml). The active rule displays its error on In_Flight_Key__c.

```text
AND(
    ISPICKVAL(State__c, "Released"),
    ISCHANGED(In_Flight_Key__c),
    NOT(ISBLANK(In_Flight_Key__c))
)
```

The resulting state controls the check. This closes the same-update replacement path when a request first becomes Released. A blank or unchanged value remains valid. The existing state-transition rule continues to reject creation directly in Released. No earlier rule or permission set was changed.

## Targeted Salesforce tests

Temporary NxB25Probe used isolated Salesforce test records, DML and fresh SOQL reads by ID in rolled-back test transactions. The checks used unused replacement keys and matched the new validation message, so a uniqueness collision could not masquerade as success. There were no live committed fixtures or provider calls.

| Scenario | Observed result |
| --- | --- |
| Released, blank → new or previously cleared digest | Rejected. Readback stayed blank. |
| Released, existing → different unused digest | Rejected. Original digest retained. |
| Released, case-only replacement | Rejected. Original digest retained. |
| Released, unchanged digest and outcome update | Accepted. Readback confirmed both values. |
| Released, nonblank → blank | Accepted. Readback confirmed clearing. |
| Reserved → Released while changing the digest | Replacement rejected with state and digest preserved. Clearing during release succeeded. |
| Settled root during retry backoff | A synthetic 503 settlement retained the digest while Retry_Due_At__c was set. A separate retry row used no digest or user keys. Root clearing on completion succeeded. |
| Released generation and successor | After Unknown → Released with Unsent evidence, the new reservation acquired the cleared digest with the same logical key and attempt number but a different attempt key. Reopening and orphan acquisition failed. The original evidence snapshot matched after both attempts. |
| Existing lifecycle | All 36 state pairs covered across the matrix and positive path tests. Cache-hit separation, lease, settlement, reconciliation, retry and quota boundary checks also passed. |

## Validation and cleanup

Offline CLI conversion at API 65.0 selected one active rule and no fields. Local checks verified the two referenced fields and manifest scope. Both jobs ran against NexusDev Developer Edition with RunLocalTests and returned Succeeded, checkOnly=true and zero component or test errors.

| Job | Completed UTC | Scope | Passed |
| --- | --- | --- | ---: |
| 0Afaj00000vy41VCAQ | 12:15:07 | Exact rule-only manifest | 14/14 |
| 0Afaj00000vy4KrCAI | 12:16:04 | Rule plus temporary diagnostic class | 29/29 |

The second result includes 15 diagnostics and the same 14 Phase 1 methods as the first run. NexusAccessTest passed 6, NexusBulkTest 1 and NexusFoundationTest 7.

```powershell
sf project deploy validate --manifest manifest/phase-2b5.xml --target-org NexusDev --api-version 65.0 --test-level RunLocalTests --wait 10 --json
```

After validation, the original 13 deployed request rules still matched their local definitions. NxB25Probe was absent from NexusDev and the temporary local package was removed. Cache, usage and request counts were zero before and after. The worker remained inactive, no providers were enabled and only the existing administrator held Nexus_User and Nexus_Admin. No credential or assignment changes occurred.

## Remaining trusted Apex responsibilities

The rule cannot verify the rightful digest owner, schedule retries, fence stale callbacks or atomically transfer a claim. The future service must lock the root and counters, verify evidence and eligibility, preserve the digest through authorized backoff, release it at final resolution and transfer it safely for a proven unsent generation. Concurrent claims and actual retry execution remain untested. No Phase 2C implementation was added.
