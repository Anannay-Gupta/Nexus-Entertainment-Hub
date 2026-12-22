# Phase 2D.3C.1 — NexusDev check-only validation

## Preflight recorded before validation

Verified Developer Edition 00Daj00001KSq7hEAD. Reviewed 2D through 2D.3C against local API 65 source. Inventory is 37 quota tests (18 original, nine hardening, ten handoff), 11 discovery, six access, seven foundation and one bulk. Total 62. The manifest selects eight classes and the event with its field and trigger. Existing foundations and API schema are org dependencies. No subscriber identity, grants or schedules included.

* Discovery derives the initiator from the session and rejects extraneous input. Only fresh insert winners enter reserveInitial. consume checks permit identity, the exact live ticket and member, then clears it. Forgery and submission replay have tests. Reusing the same consumed object needs direct evidence.
* The outer admission savepoint includes fresh roots, usage, mappings and publication. Integrity or publication failure rolls back the batch. An ordinary capacity denial cancels just that group per 2D.3B. Other eligible groups can succeed. This is group-level atomicity, not all-or-nothing admission across independent categories.
* Newly inserted roots are write-locked. Sorted plans acquire pacing, circuit, provider month, user day and month in tiers and share refreshed counters. Duplicate joins bypass reservation. Frozen windows, lease and settlement checks remain. Contention and independent first inserts need live proof.
* PublishAfterCommit carries one reference. Subscriber verifies worker before private lookup and locked bind. Enqueue acknowledgement cannot establish execution. Callback only marks failure. Duplicate binds and settlement are guarded. Queueable checks bound job and maySend before the sender. Missing evidence quarantines delivery. An unscheduled cursor sweep scans durable work including expired reservations, without requiring a notification. No sender or audit adapter bound. Subscriber identity and true job execution cannot be established by doubles.


## Validation record

Salesforce CLI used the existing alias with the following API 65 manifest. The CLI update notice (2.158.7 to 2.162.7) was informational. All jobs used checkOnly=true and RunLocalTests. No installed metadata changed.

```powershell
$d=Join-Path $env:TEMP 'nexus-3c1-7dd804'
Set-Content "$d/package.xml" '<Package xmlns="http://soap.sforce.com/2006/04/metadata"><types><members>API_CacheService</members><members>API_DiscoveryTest</members><members>API_QuotaTest</members><members>API_QuotaLedger</members><members>API_QuotaService</members><members>API_DispatchRuntime</members><members>API_DispatchSweep</members><members>API_SendJob</members><name>ApexClass</name></types><types><members>Nexus_Dispatch__e</members><name>CustomObject</name></types><types><members>NexusDispatchSubscriber</members><name>ApexTrigger</name></types><version>65.0</version></Package>' -Encoding ascii
sf project deploy validate --manifest "$d/package.xml" --target-org NexusDev --api-version 65.0 --test-level RunLocalTests --wait 10 --json
sf project deploy report --job-id 0Afaj00000w6GofCAE --target-org NexusDev --json
sf project deploy report --job-id 0Afaj00000w6JMjCAM --target-org NexusDev --json
sf data query --use-tooling-api -o NexusDev -q 'SELECT PercentCovered FROM ApexOrgWideCoverage' --json
```

| Job | Components accepted / errors | Tests passed / failed | Outcome |
|---|---|---|---|
| 0Afaj00000w6GofCAE | 11 / 0 | 62 / 0 | Failed coverage gate. NexusDispatchSubscriber warning “Test coverage of selected Apex Trigger is 0%, at least 1% test coverage is required”. Direct handler calls had skipped the trigger. |
| 0Afaj00000w6IqTCAU | 11 / 0 | 63 / 0 | Passed after adding duplicate isolated test-bus delivery. Candidate 1,373/1,541 (89.10%). Subscriber 1/1. |
| 0Afaj00000w6JMjCAM | 11 / 0 | 66 / 1 | Four additional diagnostic tests. API_QuotaTest.boundUnsentExecutionCannotReleaseTwice line 813 failed on direct fixture update. FIELD_CUSTOM_VALIDATION_EXCEPTION, “Dispatch requires an unexpired lease and an 18-character AsyncApexJob ID.” |
| 0Afaj00000w6LunCAE | 11 / 0 | 67 / 0 | Succeeded on 22 December 2026. No compile errors, test failures or Salesforce validation warnings. |

The dispatch rule checks both lease and ID format. The failure did not distinguish which predicate fired. Kept the rule intact. Replaced the direct update with duplicateStaleQueueableCannotSettle, which binds through the existing synthetic coordinator, invokes a different Queueable twice and verifies the hold survives, followed by one debit for repeated matching evidence. A positive native enqueue and matching production job ID remain unproven. Investigate the exact ID and lease at that boundary before production use.

## Test evidence and limits

The original 62 methods passed in the final run alongside five additions. Test changes are in API_QuotaTest. API_CacheService exposes its private ticket registry to tests only. API_DispatchSweep delegates to a private test-visible scan with the same 30-second production cutoff. No grants, users outside existing rollback fixtures, subscriber configuration, adapters or rules changed.

| Case | Passing evidence |
|---|---|
| Own admission, exact payer, replay and join | memberAdmissionIsBoundAndReplaySafe, sameDigestTwoMembersOneClaim and cannotSupplyAnotherBeneficiary. Only one hold and notice. |
| Denial and partial groups | batchSharesCapacityAcrossCategories, globalLastUnitAcrossProviders and publicationRejectionRollsBackMemberTransaction distinguish group denial from whole-transaction failure. |
| Internal ticket | forgedAdmissionIsRejected and consumedTicketCannotReenterEvenAfterFailure verify identity and invalidation even on failure. |
| Worker-only commands | memberCannotInvokeWorkerOperations, memberCannotConstructSender and forgedPublisherCannotPublish. No real worker was assigned. |
| Notification | duplicateOpaqueNoticeBindsOnlyOnce and testBusBindsDuplicateNotificationsOnce exercise duplicate mapping and the trigger. isolatedPublisherPersistsOnlyOneWake exercises the real publisher on the isolated test bus. No production event was published. |
| Lease and recovery | expiredLeaseReleasesWithoutSend, releasedGenerationCannotBeReused and sweepFindsUnboundReservationWithoutNotice cover expiry, prior generation fencing and discovery using an advanced scan cutoff. |
| Job and settlement | duplicateStaleQueueableCannotSettle, duplicateDeliveryAndSettlement and uncertainDeliveryKeepsCapacity verify stale job rejection, single settlement and retained uncertain holds. |
| Cache and regressions | cacheRaceReleasesUnsentReservation and reservedThenCachedReceiptStaysFree verify release before send. All 11 discovery tests including replay integrity and all 14 foundation methods passed. |

## Coverage

Stored org-wide coverage was 96% before and after. The candidate total below sums the final validation job's executable locations. It includes dependencies and all eight triggers. It does not update installed coverage. Test classes are excluded.

| Class or trigger | Covered / executable | Coverage |
|---|---:|---:|
| API_CacheService | 466/503 | 92.64% |
| API_DispatchRuntime | 68/118 | 57.63% |
| API_DispatchSweep | 33/38 | 86.84% |
| API_ManagementService | 80/83 | 96.39% |
| API_QuotaLedger | 234/236 | 99.15% |
| API_QuotaService | 346/364 | 95.05% |
| API_SendJob | 5/5 | 100% |
| EntertainmentGenreTrigger | 1/1 | 100% |
| EntertainmentItemGenreTrigger | 1/1 | 100% |
| EntertainmentItemTrigger | 1/1 | 100% |
| NexusAccessService | 22/22 | 100% |
| NexusCatalogueHandler | 11/11 | 100% |
| NexusDispatchSubscriber | 1/1 | 100% |
| NexusKeyService | 32/34 | 94.12% |
| NexusLibraryPrivacyService | 26/27 | 96.3% |
| NexusOwnershipService | 14/14 | 100% |
| NexusPersonalHandler | 8/8 | 100% |
| NexusProfileService | 69/71 | 97.18% |
| NexusProfileTrigger | 1/1 | 100% |
| UserLibraryTrigger | 1/1 | 100% |
| UserPreferenceTrigger | 1/1 | 100% |
| UserRatingTrigger | 1/1 | 100% |
| **Total** | 1422/1542 | 92.22% |

### Individual test results (final run)

#### API_DiscoveryTest (11 passed)

| Method | Result | ms |
|---|---|---:|
| denyBeforeReadingPrivateCache | Pass | 383 |
| hitsAreFreeAndHandlesArePrivate | Pass | 2117 |
| neverServeExpiredMalformedOrForbiddenStorage | Pass | 2119 |
| pendingJoinRenewAndForeignPoll | Pass | 3209 |
| reauthorizeCachedFieldsOnEveryRead | Pass | 1901 |
| receiptPinsFirstDeliveryAndRejectsReplacement | Pass | 3040 |
| rejectMissingAndSubstitutedPageBeforeFirstPoll | Pass | 3328 |
| rejectOversizeStaleAndUnapprovedProjections | Pass | 325 |
| separateFiltersAndPartialCoverage | Pass | 1080 |
| staleDetailRequiresCurrentAccess | Pass | 1525 |
| validateInputsAndDisabledGroups | Pass | 1233 |

#### API_QuotaTest (42 passed)

| Method | Result | ms |
|---|---|---:|
| authFailurePausesOnlyOperation | Pass | 992 |
| batchSharesCapacityAcrossCategories | Pass | 1640 |
| cacheRaceReleasesUnsentReservation | Pass | 2861 |
| cannotSupplyAnotherBeneficiary | Pass | 564 |
| closedWithoutRuntimeAndNoForgedPermit | Pass | 127 |
| consumedTicketCannotReenterEvenAfterFailure | Pass | 551 |
| duplicateDeliveryAndSettlement | Pass | 1741 |
| duplicateOpaqueNoticeBindsOnlyOnce | Pass | 1714 |
| duplicateStaleQueueableCannotSettle | Pass | 900 |
| expiredLeaseReleasesWithoutSend | Pass | 989 |
| expiredPolicyAgeAndWrongDigestDoNotSuppressWork | Pass | 1923 |
| forgedAdmissionIsRejected | Pass | 473 |
| forgedPublisherCannotPublish | Pass | 117 |
| globalLastUnitAcrossProviders | Pass | 2200 |
| invalidResourceCannotBlockColdAdmission | Pass | 1320 |
| isolatedPublisherPersistsOnlyOneWake | Pass | 3412 |
| leaseOriginAndLateBind | Pass | 750 |
| lockDelayInvalidatesWindowAndRollsBackSeeds | Pass | 722 |
| memberAdmissionIsBoundAndReplaySafe | Pass | 1313 |
| memberCannotConstructSender | Pass | 451 |
| memberCannotInvokeWorkerOperations | Pass | 575 |
| nonMemberCannotConsumeCapacity | Pass | 657 |
| permanentValidationFailureIsNotAnAuthPause | Pass | 857 |
| providerCapacityAndRetryAfter | Pass | 1155 |
| providerSlotAndHalfOpenElection | Pass | 1567 |
| publicationRejectionRollsBackMemberTransaction | Pass | 1218 |
| readOnlySendGateAndRevocationAfterSend | Pass | 1432 |
| recoverySweepReusesReservation | Pass | 887 |
| rejectedPublicationRollsBack | Pass | 1699 |
| releasedGenerationCannotBeReused | Pass | 1412 |
| reservedThenCachedReceiptStaysFree | Pass | 2286 |
| revokedBeforeBindAndBackgroundIsolation | Pass | 641 |
| sameDigestTwoMembersOneClaim | Pass | 1780 |
| staleWaitingCannotBind | Pass | 300 |
| sweepFindsUnboundReservationWithoutNotice | Pass | 1587 |
| testBusBindsDuplicateNotificationsOnce | Pass | 2753 |
| twoRetriesOneUserDebitAndOpenCircuit | Pass | 2860 |
| uncertainDeliveryKeepsCapacity | Pass | 1388 |
| unsupportedPoliciesStayClosed | Pass | 115 |
| unverifiedBillingAndResetGuard | Pass | 718 |
| waitingExpiresWhileLocked | Pass | 615 |
| wrongProviderAndAlteredProjectionAreMisses | Pass | 2778 |

#### NexusAccessTest (6 passed)

| Method | Result | ms |
|---|---|---:|
| adminIsSupplemental | Pass | 700 |
| deletedGenreReferenceIsNotPublished | Pass | 1771 |
| memberCannotManageCatalogue | Pass | 551 |
| nonMemberDenied | Pass | 476 |
| noProfileOrInvalidHandle | Pass | 732 |
| ownerOnlyAndExplicitSelections | Pass | 3423 |

#### NexusBulkTest (1 passed)

| Method | Result | ms |
|---|---|---:|
| multipleBatches | Pass | 8725 |

#### NexusFoundationTest (7 passed)

| Method | Result | ms |
|---|---|---:|
| asyncCreationUsesSubmittingMember | Pass | 723 |
| catalogueIdentityAndGenre | Pass | 1268 |
| denySpoofAndTransfer | Pass | 740 |
| memberCreatesPersonalRecords | Pass | 1813 |
| protectCaseSensitiveKeyDuringMixedBatch | Pass | 695 |
| rejectMemberEditingAnotherUsersRecordEvenInSystemMode | Pass | 816 |
| rejectMissingAndSpoofedKeys | Pass | 551 |


## PMD review

Reproduced 2D.2 using the preserved pre-handoff five-file source snapshot. Scanned the current API_*.cls and NexusDispatchSubscriber.trigger with Salesforce Code Analyzer PMD. Only the unrelated Flow engine was disabled. No PMD suppression. The wider scope includes the unchanged management service, contributing three moderate and one low.

| Snapshot | Critical | High | Moderate | Low |
|---|---:|---:|---:|---:|
| 2D.2 | 0 | 0 | 52 | 75 |
| 2D.3C | 0 | 0 | 67 | 109 |
| Final 2D.3C.1 | 0 | 0 | 67 | 118 |

Initial net increase was 15 moderate and 34 low. The five diagnostics added nine low findings (three ApexDoc, four runAs, one type size and one test Queueable finalizer). Compared by filename, rule and trimmed source line with duplicate occurrences counted. Sixty unmatched current findings and two retired locations (cache cyclomatic and ledger constructor size) explain the net 58. Moved or renamed methods can surface as replacements. Repeated line numbers reflect distinct warnings.

| File | Rule | Severity | Classification | Final lines |
|---|---|---|---|---|
| API_CacheService | ApexDoc | Low | Documentation | 470, 654, 654 |
| API_CacheService | CyclomaticComplexity | Moderate | Lifecycle complexity | 658 |
| API_CacheService | NcssCount | Moderate | Lifecycle complexity | 2 |
| API_CacheService | NcssMethodCount | Low | Lifecycle complexity | 658 |
| API_CacheService | StdCyclomaticComplexity | Moderate | Lifecycle complexity | 658 |
| API_DispatchRuntime | ApexDoc | Low | Documentation | 8, 18, 21, 21, 28, 29, 34, 41, 58, 58, 92, 93, 112, 129, 136, 166 |
| API_DispatchRuntime | CognitiveComplexity | Moderate | Lifecycle complexity | 2 |
| API_DispatchRuntime | CyclomaticComplexity | Moderate | Lifecycle complexity | 2, 58, 136 |
| API_DispatchRuntime | NcssMethodCount | Low | Lifecycle complexity | 58 |
| API_DispatchSweep | ApexDoc | Low | Documentation | 3, 8 |
| API_ManagementService | AvoidBooleanMethodParameters | Moderate | Maintainability | 76 |
| API_ManagementService | CognitiveComplexity | Moderate | Lifecycle complexity | 117 |
| API_ManagementService | NcssCount | Moderate | Lifecycle complexity | 117 |
| API_ManagementService | NcssMethodCount | Low | Lifecycle complexity | 117 |
| API_QuotaLedger | ApexDoc | Low | Documentation | 124, 124, 165 |
| API_QuotaLedger | CognitiveComplexity | Moderate | Lifecycle complexity | 124 |
| API_QuotaService | ApexDoc | Low | Documentation | 64, 145, 145 |
| API_QuotaService | CognitiveComplexity | Moderate | Lifecycle complexity | 185 |
| API_QuotaService | CyclomaticComplexity | Moderate | Lifecycle complexity | 185 |
| API_QuotaService | NcssCount | Moderate | Lifecycle complexity | 185 |
| API_QuotaService | StdCyclomaticComplexity | Moderate | Lifecycle complexity | 185 |
| API_QuotaTest | ApexDoc | Low | Documentation | 795, 796 |
| API_QuotaTest | ApexUnitTestClassShouldHaveRunAs | Low | Test context | 667, 686, 711, 721, 765, 777, 804 |
| API_QuotaTest | NcssCount | Moderate | Lifecycle complexity | 3 |
| API_QuotaTest | NcssTypeCount | Low | Lifecycle complexity | 3 |
| API_QuotaTest | QueueableWithoutFinalizer | Low | Accepted with conditions | 796 |
| API_SendJob | ApexDoc | Low | Documentation | 4, 8 |
| API_SendJob | QueueableWithoutFinalizer | Low | Accepted with conditions | 8 |


* Lifecycle risks concentrate in planInitial, tiered locking, cache route reconstruction and publish/executeBound. Protect transaction rollback, partial admission, proof matching and Unknown transitions with characterization tests before extracting smaller helpers. Verify contention, governor headroom and callback ordering independently. The trigger itself only delegates.
* The management Boolean is the pre-existing renewal option. Keep explicit caller consent. Documentation findings call for authority, time and evidence contracts. Test-context warnings identify simulations that cannot demonstrate actual integration identity.
* Accept the test Queueable without a finalizer because it only exercises stale execution. The production job relies on the sweep to quarantine uncertain delivery. This is acceptable for inactive validation only. A sweep exception can roll back its cursor and repeat a failing page. Prove recovery and alerting before scheduling. Never auto-resend solely on job failure.

## Recommendation

**Pass check-only. Hold production deployment and activation.** API_DispatchRuntime remains at 57.63%. API_SendJob's five covered lines demonstrate wrapper execution only. Prove successful native binding, actual worker and scheduler identities, callback loss, durable recovery and independent overlapping Salesforce transactions under separate authorization. Current evidence uses synthetic worker fixtures and isolated test delivery. It cannot establish after-commit delivery in production, concurrent quota safety, real principal access or remote delivery reconciliation.

Post-check queries found zero active worker assignments, zero type-7 scheduled Apex jobs, all five provider flags false and no installed API_QuotaService, API_DispatchRuntime, API_SendJob or API_DispatchSweep. No deployment, schedule, credential, adapter binding, live provider traffic, worker activation, Phase 2E or Git publication occurred.
