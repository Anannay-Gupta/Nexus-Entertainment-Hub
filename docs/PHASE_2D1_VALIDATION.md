# Phase 2D.1 · NexusDev check-only validation

Developer Edition · 21 December 2026, 19:15:55 UTC. **Succeeded, checkOnly true. No deployment occurred.** Final job 0Afaj00000w2ogrCAA compiled four classes with zero component errors and passed all 43 methods. [Implementation](PHASE_2D.md) and [contract §§1–6](PHASE_2A_CONTRACTS.md) remain subject to the limits below.

## Reproduction

The same local scratch manifest and validation command were used for each run. RunLocalTests included the installed discovery, access, bulk and foundation suites. The three API objects, 21 active-rule definitions, existing triggers, settings types, records, membership and worker permissions were dependencies only. No org setup changes or temporary grants.

```powershell
$d=Join-Path $env:TEMP 'Nx2D1-review'
New-Item -ItemType Directory -Path $d
Set-Content "$d/package.xml" '<Package xmlns="http://soap.sforce.com/2006/04/metadata"><types><members>API_CacheService</members><members>API_QuotaTest</members><members>API_QuotaService</members><members>API_QuotaLedger</members><name>ApexClass</name></types><version>65.0</version></Package>' -Encoding ascii
sf data query -o NexusDev -q "SELECT Id, OrganizationType FROM Organization"
sf project deploy start --dry-run --manifest "$d/package.xml" --target-org NexusDev --api-version 65.0 --test-level RunLocalTests --wait 10 --json
sf data query -o NexusDev -q "SELECT Per_User_Daily_Limit__c,Per_User_Monthly_Limit__c,Lease_Duration_Seconds__c FROM Nexus_Settings__mdt"
sf data query -o NexusDev -q "SELECT DeveloperName,Enabled__c,Monthly_Budget__c FROM API_Provider_Config__mdt"
sf data query -o NexusDev --use-tooling-api -q "SELECT PercentCovered FROM ApexOrgWideCoverage"
sf data query -o NexusDev --use-tooling-api -q "SELECT COUNT() FROM ApexClass WHERE Name LIKE 'API_Quota%'"
sf data query -o NexusDev -q "SELECT count() FROM PermissionSetAssignment WHERE PermissionSet.Name='Nexus_Integration_Worker' AND IsActive=true AND Assignee.IsActive=true"
$out=Join-Path $env:TEMP ("nx2d-"+[guid]::NewGuid().ToString()+".json");$cfg=Join-Path $env:TEMP ('nexus2c-'+[guid]::NewGuid().ToString()+'.yaml');Set-Content -LiteralPath $cfg -Value "engines:`n  flow:`n    disable_engine: true" -Encoding ascii;try{$env:SF_AUTOUPDATE_DISABLE='true';$env:SF_DISABLE_TELEMETRY='true';sf code-analyzer run --target "force-app/main/default/classes/API_Quota*.cls" --target force-app/main/default/classes/API_CacheService.cls --rule-selector pmd --view table --output-file $out --config-file $cfg } finally { Remove-Item -LiteralPath $cfg }
```

The PMD command uses an isolated configuration excluding the unrelated Flow engine. The scratch analyzer output was removed after inspection.

## Runs and corrections

| Job | Result |
| --- | --- |
| 0Afaj00000w2f8wCAA | 41 passed, two test assertions failed. All classes compiled. |
| 0Afaj00000w2oQjCAI | 43 passed after fixture corrections and additional monthly assertions. |
| 0Afaj00000w2ogrCAA | 43 passed after adding explicit duplicate reservation checks. |

Only API_QuotaTest changed during validation. The first run reported System.AssertException in closedWithoutRuntimeAndNoForgedPermit at line 88 (expected 0, actual 2). Capture the existing DML count immediately before denial and require an unchanged count. In unverifiedBillingAndResetGuard at line 294, expected WINDOW_CHANGED but got RELEASED. Advancing the clock to 23:59 left the original ten-minute work deadline in the past. Move the synthetic deadline to ten minutes after the simulated instant to isolate the five-minute lease boundary. No security or accounting rule was relaxed.

## All test methods

**API_DiscoveryTest (11 passed)**

- denyBeforeReadingPrivateCache — passed
- hitsAreFreeAndHandlesArePrivate — passed
- neverServeExpiredMalformedOrForbiddenStorage — passed
- pendingJoinRenewAndForeignPoll — passed
- reauthorizeCachedFieldsOnEveryRead — passed
- receiptPinsFirstDeliveryAndRejectsReplacement — passed
- rejectMissingAndSubstitutedPageBeforeFirstPoll — passed
- rejectOversizeStaleAndUnapprovedProjections — passed
- separateFiltersAndPartialCoverage — passed
- staleDetailRequiresCurrentAccess — passed
- validateInputsAndDisabledGroups — passed

**API_QuotaTest (18 passed)**

- cacheRaceReleasesUnsentReservation — passed
- closedWithoutRuntimeAndNoForgedPermit — passed
- duplicateDeliveryAndSettlement — passed
- expiredLeaseReleasesWithoutSend — passed
- globalLastUnitAcrossProviders — passed
- nonMemberCannotConsumeCapacity — passed
- providerCapacityAndRetryAfter — passed
- providerSlotAndHalfOpenElection — passed
- readOnlySendGateAndRevocationAfterSend — passed
- rejectedPublicationRollsBack — passed
- releasedGenerationCannotBeReused — passed
- reservedThenCachedReceiptStaysFree — passed
- revokedBeforeBindAndBackgroundIsolation — passed
- sameDigestTwoMembersOneClaim — passed
- staleWaitingCannotBind — passed
- twoRetriesOneUserDebitAndOpenCircuit — passed
- uncertainDeliveryKeepsCapacity — passed
- unverifiedBillingAndResetGuard — passed

**NexusAccessTest (6 passed)**

- adminIsSupplemental — passed
- deletedGenreReferenceIsNotPublished — passed
- memberCannotManageCatalogue — passed
- noProfileOrInvalidHandle — passed
- nonMemberDenied — passed
- ownerOnlyAndExplicitSelections — passed

**NexusBulkTest (1 passed)**

- multipleBatches — passed

**NexusFoundationTest (7 passed)**

- asyncCreationUsesSubmittingMember — passed
- catalogueIdentityAndGenre — passed
- denySpoofAndTransfer — passed
- memberCreatesPersonalRecords — passed
- protectCaseSensitiveKeyDuringMixedBatch — passed
- rejectMemberEditingAnotherUsersRecordEvenInSystemMode — passed
- rejectMissingAndSpoofedKeys — passed

## Functional evidence

- Settings readback confirmed 100 daily, 1,000 monthly and a 300-second lease. One TMDB hold plus 99 daily committed rejected RAWG. With room in the day, 999 monthly committed plus that hold rejected a second reservation. With 98 daily and 998 monthly committed, two holds reached exactly 100 and 1,000.
- A synthetic one-unit provider ceiling blocked another request after one confirmed send. A 429 set the pacing deadline from Retry-After. Sequential slot exclusion, cooldown, a half-open probe and successful close passed. Real configured monthly values were 5,000 for TMDB, AniList, Kitsu and MangaDex and 16,000 for RAWG. No test spent those actual budgets.
- Duplicate reserve did not publish or hold twice. Explicit re-notification, duplicate binding, duplicate settlement, immediate notification rejection and rollback passed. Two sequential members joined one root with distinct receipts. Fresh hits and a cache fill after reservation incurred zero user debit.
- Three synthetic 503 sends consumed one member unit and three provider units, opened the circuit and stopped retries. A 401 stopped after the first send. Tests advance selected deadlines directly. Wall-clock backoff and actual inter-send spacing remain unmeasured.
- Waiting expiry, unbound lease expiry, rejection near midnight, retained Unknown holds and slot, reconciled Sent and Unsent, independent successor generation and stale-generation fencing passed. Background work omitted user holds. A revoked sender lost permission to continue, while its confirmed send remained charged.
- Existing discovery and Phase 1 tests covered membership, cache replay integrity, private handles, stale fallback, field redaction, privacy, identity and bulk behavior. Reduced field access uses the [existing denial-only mechanism](PHASE_2C2_HARDENING.md). No actual grant rotation occurred.

## Coverage

Validation locations from the final job are separate from Tooling ApexOrgWideCoverage, which returned **96%** for installed code before and after. Test classes have no production denominator.

| Component | Covered | Percent |
| --- | ---: | ---: |
| API_CacheService | 386/413 | 93.46% |
| API_ManagementService | 78/83 | 93.98% |
| API_QuotaLedger | 158/160 | 98.75% |
| API_QuotaService | 223/240 | 92.92% |
| NexusProfileService | 69/71 | 97.18% |
| NexusKeyService | 32/34 | 94.12% |
| NexusPersonalHandler | 8/8 | 100.00% |
| NexusLibraryPrivacyService | 26/27 | 96.30% |
| NexusOwnershipService | 14/14 | 100.00% |
| NexusCatalogueHandler | 11/11 | 100.00% |
| NexusAccessService | 22/22 | 100.00% |
| Seven triggers | 7/7 | 100.00% |
| Total | 1034/1090 | 94.86% |

Each trigger covered 1/1 locations. These were EntertainmentGenreTrigger, EntertainmentItemGenreTrigger, EntertainmentItemTrigger, NexusProfileTrigger, UserLibraryTrigger, UserPreferenceTrigger and UserRatingTrigger.

## PMD review

Zero critical, zero high, 49 moderate and 59 low. API_CacheService 32, API_QuotaLedger 28, API_QuotaService 28 and API_QuotaTest 20.

| Severity | Counts | Review |
| --- | --- | --- |
| Moderate | CognitiveComplexity 11, CyclomaticComplexity 14, StdCyclomaticComplexity 10, NcssCount 4 | Highest maintenance risk lies in branch ordering across retries, release and reconciliation. Preserve state and debit assertions during any future simplification. |
| Moderate | AvoidBooleanMethodParameters 4, ExcessiveParameterList 5, TooManyFields 1 | Multiple flags for settlement and outcomes can be misordered. Prefer a typed decision in future hardening. |
| Low | ApexUnitTestClassShouldHaveRunAs 16 | Most ledger tests inject a fixture steward. These tests cannot prove actual worker authority. |
| Low | ApexDoc 36, NcssConstructorCount 1, NcssMethodCount 6 | Documentation and size debt. No PMD rule was suppressed to improve the result. |

## Open findings before activation

1. **Lock timing and contention.** Source inspection shows root and child locking before pacing, operation circuit, provider month, user day and month. The ledger checks committed plus reserved counts after locking. The timestamp is captured before all usage locks complete. Recheck deadlines and window boundaries after lock waits before publishing or binding. Simultaneous misses, first-row insert conflicts, actual contention, cross-reset settlement, deadlock handling and bounded retries in new transactions need independent validation.
2. **Transport and identity.** Production RuntimePort is unbound and admission stays closed. Test doubles supply notification, job ID, authorization and delivery evidence. Real Platform Event commit ordering, subscriber identity, API-only profile and principal restrictions, Queueable execution, stale job fencing, recovery sweeps and verified reconciliation evidence remain pending. The earlier temporary pilot does not certify this candidate.
3. **Provider policy.** Only the explicit UTC calendar month guard is implemented. Provider-specific reset rules, tighter rolling limits and pausing an entire misconfigured route after authentication failure remain outstanding. An individual permanent failure stops retrying. The midnight fixture proves a guard rather than real rollover. Ordinary time-dependent reservation tests can also defer in the last five minutes of a UTC period.
4. **Cache and publication.** The quota lookup checks owner, route, key and row expiry before computing a fingerprint. Full projection and TTL validation occurs later on delivery. A malformed or over-age row with future row expiry could suppress work and later fail delivery. Verify the stricter projection check at admission and recovery before activation. Actual publisher availability, grant revocation and result persistence are unproven.

No installed API_Quota classes or active worker assignments were found in final readback. All five provider records were disabled. No production dispatch, credentials, external provider requests, permissions, Git checkpoint or Phase 2E work were introduced.
