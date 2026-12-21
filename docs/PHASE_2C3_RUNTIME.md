# Phase 2C.3 post-deployment runtime verification

NexusDev Developer Edition · 21 December 2026 UTC · installed checkpoint 853cb7b. No unexpected behavior observed in the paths exercised.

## Live transaction

The connected administrator passed NexusAccessService.member(). A temporary anonymous Apex script run with sf apex run --target-org NexusDev --file <temporary file> --json inserted one synthetic stale Movie in user mode inside a savepoint. A query confirmed the unique NX2C3 marker before calling the installed API_ManagementService. The script compiled and completed successfully.

| Probe | Observed result |
| --- | --- |
| Search by synthetic title, Trending and Popular, each with All | Each returned UNAVAILABLE, five distinct categories, ROUTE_DISABLED for every group, empty items, no receipts or cursors and no marker in the response. |
| Repeat Movie search with the same submission key | Both calls returned ROUTE_DISABLED. |
| Caller-supplied provider | INVALID_INPUT |
| Unknown well-formed cursor, item reference and receipt including renewal, malformed receipt | INVALID_REFERENCE |
| Service side effects | DML count unchanged after fixture creation, zero callouts and zero Queueable submissions. |

The finally block rolled back the transaction. An in-transaction query then found no marker. The CLI reported NX2C3 PASS rollback verified. The temporary script was removed and its absence checked.

## Installed test suite

Command run against the deployed classes

```powershell
sf apex run test --target-org NexusDev --test-level RunLocalTests --code-coverage --wait 10 --result-format json --json
```

Job 707aj00001c57pU passed 25 methods plus four setup executions with no failures or skips. CLI test-run and org-wide coverage were both 96%. API_CacheService covered 339/352 locations and API_ManagementService 78/83.

| Suite | Passed | Evidence |
| --- | ---: | --- |
| API_DiscoveryTest | 11/11 | Authorization, disabled groups, cache sharing and expiry, malformed and oversized content, prohibited storage, unsupported filters, partial coverage, join and renewal, replay, redaction and fallback |
| NexusAccessTest | 6/6 | Membership, privacy and catalogue authority |
| NexusFoundationTest | 7/7 | Ownership, key integrity and cross-user restrictions |
| NexusBulkTest | 1/1 | Multiple batches |

The installed discovery tests use isolated synthetic data and in-memory policy fixtures. They verified valid duplicate replay, rejected replacement before and after first delivery, missing pages, invalid associations, expired and foreign handles, and separate receipts for two members. Optional field denial uses the [denial-only test mechanism](PHASE_2C2_HARDENING.md). No live permission changes were made.

## Limits and cleanup

The production route review list is empty, providers are disabled and no worker is assigned. Successful cache hits and Ready receipt replay were therefore tested in Salesforce test isolation only. The live probe establishes rejection behavior. It does not certify live positive publication, real grant revocation, concurrency or quota handling.

Independent SOQL counts before and after were zero for Entertainment_Item__c, API_Cache__c, API_Request_Log__c and API_Usage__c. All five provider records retained Enabled__c and Allow_Cache__c false. Active worker assignments remained zero. No deployment, metadata edits, credentials, provider requests or Phase 2D work.
