# Phase 2C.2 coverage and security hardening

NexusDev · 21 December 2026 · Local changes only. [Phase 2C.1](PHASE_2C1_VALIDATION.md) and [contracts §§1–2](PHASE_2A_CONTRACTS.md) are the baseline.

## Validation evidence

Both Metadata API jobs returned checkOnly true and 25 passing tests. Initial job 0Afaj00000w2hp3CAA covered the security changes. Final job 0Afaj00000w2hvVCAQ completed at 18:44:08 UTC after the field-check and presentation cleanup. Four components compiled, zero errors. The same API 65.0 package contained only API_CacheService, API_DiscoveryTest, API_ManagementService and NexusAccessService.

```powershell
$d=Join-Path $env:TEMP 'Nx2C1-review'
sf project deploy start --dry-run --manifest "$d/package.xml" --target-org NexusDev --api-version 65.0 --test-level RunLocalTests --wait 10 --json
sf apex run test -o NexusDev --class-names NexusAccessTest --synchronous --code-coverage --result-format json --json
sf apex run test -o NexusDev --class-names NexusFoundationTest --synchronous --code-coverage --result-format json --json
sf apex run test -o NexusDev --class-names NexusBulkTest --synchronous --code-coverage --result-format json --json
sf data query -o NexusDev --use-tooling-api -q "SELECT PercentCovered FROM ApexOrgWideCoverage"
sf data query -o NexusDev --use-tooling-api -q "SELECT SUM(NumLinesCovered), SUM(NumLinesUncovered) FROM ApexCodeCoverageAggregate"
sf data query -o NexusDev --use-tooling-api -q "SELECT ApexTestClass.Name,TestMethodName,ApexClassOrTrigger.Name,ApexClassOrTriggerId,NumLinesCovered FROM ApexCodeCoverage LIMIT 500"
```

All seven original discovery tests and four new methods passed. Phase 1 regressions passed 14/14 including six access and privacy tests, seven foundation tests and one bulk test. Final validation covered 606/629 executable locations (96.34%).

| Component | Covered | Percent |
| --- | ---: | ---: |
| API_CacheService | 339/352 | 96.31 |
| API_ManagementService | 78/83 | 93.98 |
| NexusAccessService | 22/22 | 100 |
| NexusCatalogueHandler | 11/11 | 100 |
| NexusKeyService | 32/34 | 94.12 |
| NexusLibraryPrivacyService | 26/27 | 96.30 |
| NexusOwnershipService | 14/14 | 100 |
| NexusPersonalHandler | 8/8 | 100 |
| NexusProfileService | 69/71 | 97.18 |
| EntertainmentGenreTrigger, EntertainmentItemGenreTrigger, EntertainmentItemTrigger, NexusProfileTrigger, UserLibraryTrigger, UserPreferenceTrigger, UserRatingTrigger | 1/1 each | 100 |

## Stored coverage investigation

The previous 536/580 was the dry-run candidate measurement. Tooling initially returned 0% for installed Apex, 14 aggregate entries with zero covered locations and no ApexCodeCoverage rows. Queue records for 707aj00001c6OMR confirmed completed Phase 1 tests. The stored numerator was missing despite successful tests. Installed NexusAccessService had 19 executable locations versus 22 in validation. The API classes were absent from the installed class query.

Without changing any settings or coverage records, synchronous runs with coverage enabled passed 6, 7 and 1 methods respectively. ApexOrgWideCoverage moved to 89% after NexusAccessTest, then 97% after NexusFoundationTest and stayed at 97% after NexusBulkTest. Aggregates measured 186 covered and 5 uncovered. Per-method records matched the installed classes and test methods (74 access, 83 foundation, 12 bulk). For example nonMemberDenied covered 8 locations on 01paj00000fcQTJAA2, the installed NexusAccessService ID. After both dry runs Tooling still returned 97% and 169 records.

This isolates the discrepancy to missing stored coverage and different execution scopes. Check-only results cannot establish installed coverage. The evidence does not identify why the earlier asynchronous run left no detail rows. No evidence that the dry run erased coverage. For a recurrence, compare installed class IDs, run the installed suites synchronously with coverage and verify Tooling readbacks. Preserve the candidate job separately.

## Receipt integrity

The old Ready check compared Result_Key__c with a reusable route digest. A later page could replace the original before the first poll. The existing result field now requires a 64-character fingerprint. Compute SHA-256 hex over Apex JSON serialization of the ordered string list [result-v1, canonical digest, logical work key, SHA-256 hex of exact persisted projection JSON]. Cache_Key__c remains the route lookup. Future trusted publication must supply that fingerprint. A route digest alone fails closed. No production publisher exists in this phase.

Ready replay requires the matching logical root, operation, provider, Settled state, valid projection and fingerprint. The locked submission pins the first delivered fingerprint without extending expiry. Even a later change to both the row and result key cannot replace that delivery. Detail receipts retain the private native ID for validation. Receipt polls cannot substitute catalogue fallback. Invalid or missing results return RESULT_EXPIRED without items. Expired or foreign handles return INVALID_REFERENCE.

- receiptPinsFirstDeliveryAndRejectsReplacement verified initial association, repeat success, replacement, submission replay and repeated denial after changing both associations.
- rejectMissingAndSubstitutedPageBeforeFirstPoll verified missing data, replacement before first delivery and an invalid route-only key.
- Existing pendingJoinRenewAndForeignPoll verified separate member handles, ordinary polling, renewal and expiry. State changes in the new tests are rollback-only fixtures. No service reserves, dispatches or settles work.

## Field access and fallback

Current membership and required title/category access gate each request. Optional DTO fields are cleared if corresponding catalogue fields are unreadable. Genre labels also require genre and junction access. Describe results are reused only within one authorized request. Stale detail fallback requires readable sync and status fields plus the existing user-mode query. The private provider key stays internal.

- reauthorizeCachedFieldsOnEveryRead verified optional redaction on replay, required-field denial, nonmember denial and rejection of private-field JSON.
- staleDetailRequiresCurrentAccess verified a visible catalogue fallback, no Salesforce ID, withheld sync time and missing required category.

Tests use existing runAs fixtures and real describe checks. A private test-only denial set subtracts field access for negative scenarios. It cannot grant access. This simulates reduced grants without changing permissions. Actual assignment revocation and independently restricted live profiles remain unverified.

## PMD review

Same four-file PMD scope as Phase 2C.1. Zero critical or high. Moderate 27 → 23, low 12 → 12. No rules suppressed. Separated presentation and replay checks, grouped declarations and removed a combined declaration. Improved the decoder test context and generated a synthetic job-shaped value in test code.

| Severity | Remaining categories | Assessment |
| --- | --- | --- |
| Moderate | CognitiveComplexity 6, CyclomaticComplexity 6, StdCyclomaticComplexity 4, NcssCount 3 | Branch-heavy validation and projection remain the primary review risk. Preserve negative tests before further extraction. |
| Moderate | AvoidBooleanMethodParameters 1, ExcessiveParameterList 1, FieldDeclarationsShouldBeAtStart 1, TooManyFields 1 | Keep renewal explicit and check handle argument ordering. No contract change for style. |
| Low | ApexDoc 8, NcssMethodCount 4 | Documentation and size debt. No independent proof of security from PMD. |

No deployment, new metadata components, temporary grants, provider requests, credentials, worker activation, Phase 2D orchestration, quota service or Git operations changing history. The final request-log count was zero. No concurrency claim. Review the fingerprint contract before future publication work.
