# Phase 2B.6 live verification

NexusDev, Developer Edition, 20 December 2026. B24-01 closed at the deployed validation-rule level. No unexpected product behavior was observed.

The connected administrator performed committed Salesforce DML on five synthetic API_Request_Log__c rows with prefix NX26J48-. Separate SOQL queries checked stored values after accepted and denied writes. All 14 request rules were active and matched source before and after testing.

## Released digest

| Operation | Observed result |
| --- | --- |
| Replace digest while moving Reserved to Released | Protect_Released_Digest rejected the write with FIELD_CUSTOM_VALIDATION_EXCEPTION |
| Release retaining the same digest, then update outcome to Failed | Both accepted |
| Replace on Released with an unused value or change only case | Both rejected |
| Clear to null | Accepted |
| Acquire an unused digest or restore the original after clearing | Both rejected |

Denied writes left the selected fields unchanged. Using unused values isolated the rule from the unique constraint on In_Flight_Key__c.

## Retry and generations

A settled root with simulated HTTP 503 retained its digest and Pending outcome through a retry deadline change. Attempt 2 used the same logical request and a distinct attempt key. Check_Attempt_Identity rejected a child digest. Adding a user day key triggered both Freeze_Attempt_Binding and Protect_Global_User_Charge. The diagnostic initially expected one error. Reviewing both errors and requerying confirmed correct enforcement.

The child moved from Reserved through Dispatching to Settled with simulated HTTP 200. The root remained unchanged until explicitly marked Ready with deadline and digest cleared, still Settled.

Generation 1 moved from Reserved through Dispatching and Unknown to Released with Reconciled Unsent evidence and a cleared digest. Reusing its attempt key returned DUPLICATE_VALUE. Generation 2 reserved the same digest under a distinct key for the same logical request and attempt ordinal 1. The released row rejected digest acquisition, evidence edits and reopening. Readbacks confirmed both generations retained their respective identity, timestamps and accounting evidence.

These were sequential writes with synthetic job references. No provider calls or background jobs ran for these requests. Scheduling, evidence authenticity, atomic handoff and concurrent quota enforcement remain unverified.

## Regression and cleanup

RunLocalTests job 707aj00001boWqV passed all 14 test methods and three setup executions. NexusAccessTest covered six methods, NexusFoundationTest seven and NexusBulkTest one.

NxB26FixtureFields temporarily granted only 21 request-log field permissions to the connected administrator. Validation 0Afaj00000vy6BOCAY preceded installation 0Afaj00000vy6JRCAY. All five rows were deleted without purging. Assignment 0Paaj00001Is3qsCAB was removed. Removal validation 0Afaj00000vy72bCAA passed 14 tests and removal job 0Afaj00000vy74DCAQ succeeded for the single set.

Final queries found zero active cache, request and usage rows, no temporary set or assignment, the original four visible custom request fields and unchanged Nexus_Admin and Nexus_User assignments. Providers remained disabled and the pilot worker inactive. Local temporary files were removed. Phase 2C awaits approval.
