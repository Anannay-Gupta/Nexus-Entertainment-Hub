# Phase 2D.3C.2 — Dispatch hardening

**Check-only passed on 22 December 2026.** NexusDev Developer Edition, job 0Afaj00000w6ORFCA2, checkOnly=true. All 11 components accepted, zero component errors, 76/76 tests passed, no Salesforce validation warnings. No deployment. Review with the [previous validation](PHASE_2D3C1_VALIDATION.md) and [approved design](PHASE_2D3B_DESIGN_AMENDMENT.md).

## Binding failure and correction

The previous direct fixture update failed Check_Dispatch_Window with FIELD_CUSTOM_VALIDATION_EXCEPTION, “Dispatch requires an unexpired lease and an 18-character AsyncApexJob ID.” That result alone did not isolate the failing predicate.

Reproduced through the coordinator using an authenticated synthetic member, a real reserved row and the native System.enqueueJob path. Job 0Afaj00000w60OxCAI showed **Reserved, 299,204 ms of lease remaining, and a 15-character 707 job identifier**. The rule requires 707 followed by 15 alphanumeric characters. The native string representation failed that format. The reservation association, order and lease were intact. This establishes the failure mechanism in check-only tests. The earlier job did not log its raw ID, and no assumption about every runtime's ID representation is necessary.

API_DispatchRuntime.jobKey checks AsyncApexJob type, converts the case-sensitive 15-character portion through Salesforce Id.valueOf and requires an 18-character round trip to the same ID. Enqueue, Queueable binding lookup, proof and API_QuotaService.maySend now use the same canonical identity. A non-job ID fails closed. No generated suffix, arbitrary operational update, validation rule change, grant or authorization exception. Only API_DispatchRuntime, API_QuotaService and API_QuotaTest changed for this phase.

### Required sequence

1. Discovery inserts a worker-owned Waiting root. Authenticate the initiator, lock and refresh usage, reserve applicable holds and the provider slot, and persist Reserved with a live lease and work deadline. Request after-commit notification. Roll back on immediate rejection.
2. The opaque event supplies only a lookup. Verify the worker, resolve the mapping, lock the current generation and reload state. Verify route, permission, windows, holds, slot, lease and cache. Only a live Reserved attempt may bind. Expiry releases unsent capacity and may create a new generation. Neither old key nor receipt authorizes a job.
3. Enqueue API_SendJob and persist its canonical ID in the Reserved → Dispatching update in the same transaction. Failure rolls back the enqueue and update. A duplicate cannot rebind. The positive test checked AsyncApexJob type and class, exact stored key and one enqueue, then rolled back before execution and confirmed Reserved.
4. In a separate Queueable transaction check actor, bound context, class, creator, status, authorization, active root and frozen reservation before any send. Re-lock for settlement. A failed or missing job cannot prove non-delivery. Hold Unknown until independent evidence permits resolution. Confirmed retries charge the provider, never a second user unit.

## Validation history and reproduction

All jobs were validation-only against the same 11 components (eight Apex classes, subscriber trigger, event and its field). The first three used RunSpecifiedTests for diagnosis. The final job used RunLocalTests.

| Job | Result |
|---|---|
| 0Afaj00000w6DlyCAE | Method selector API_QuotaTest.nativeBindingDiagnostic selected zero tests. Per-component coverage gate failed. Excluded from test evidence. |
| 0Afaj00000w60OxCAI | API_QuotaTest, 42 passed and one diagnostic failure before correction. Dispatch runtime 61.017%, below the specified-test threshold. |
| 0Afaj00000w6NerCAE | API_QuotaTest, 43 passed including corrected native binding. Job failed the per-class 75% gate at 61.905% runtime coverage. |
| 0Afaj00000w6ORFCA2 | Full regression passed. Final inventory 51 quota/dispatch, 11 discovery, six access, seven foundation and one bulk. All previous 67 retained plus nine new tests. |

```powershell
$d=Join-Path $env:TEMP 'nexus-3c2-51bf2'
New-Item -ItemType Directory -Path $d -Force | Out-Null
Set-Content "$d/package.xml" '<Package xmlns="http://soap.sforce.com/2006/04/metadata"><types><members>API_CacheService</members><members>API_DiscoveryTest</members><members>API_QuotaTest</members><members>API_QuotaLedger</members><members>API_QuotaService</members><members>API_DispatchRuntime</members><members>API_DispatchSweep</members><members>API_SendJob</members><name>ApexClass</name></types><types><members>Nexus_Dispatch__e</members><name>CustomObject</name></types><types><members>NexusDispatchSubscriber</members><name>ApexTrigger</name></types><version>65.0</version></Package>' -Encoding ascii
sf project deploy validate --manifest "$d/package.xml" --target-org NexusDev --api-version 65.0 --test-level RunLocalTests --wait 10 --json
sf data query --use-tooling-api -o NexusDev -q 'SELECT PercentCovered FROM ApexOrgWideCoverage' --result-format csv
```

## Dispatch, security and recovery evidence

| Scenario | Evidence and limits |
|---|---|
| Native bind, rollback, duplicates | nativeBindingPreservesJobIdentity uses the real enqueue behind the test port. Duplicate bind ignored. wrongObjectIdCannotBind rejects the wrong identifier type. No live worker. |
| Missing, ineligible and expired | nativeRejectsMissingAndWaitingAttempts and nativeRejectsExpiredAndObsoleteGeneration assert zero native enqueues. invalidAndExpiredNoticeCannotClaim rejects malformed and expired handles. disabledTransportRejectsUnreservedPublication denies missing and unreserved work and confirms the sender is absent. |
| No publication or missed subscriber | Immediate rejection tests roll back admission. sweepFindsUnboundReservationWithoutNotice and recoverySweepReusesReservation exercise durable selection and same-attempt re-notification. isolatedPublisherPersistsOnlyOneWake bounds duplicate wakes. |
| Deferred failure and duplicates | failedPublishCallbackPreservesReservation forces failure through the isolated Salesforce test bus, checks the matching mapping, no dispatch and a retained hold. testBusBindsDuplicateNotificationsOnce proves one synthetic bind. |
| Failed job and ambiguity | lostNativeJobRemainsUnknownUntilProven observes a real queued job and its disappearance after rollback. Running becomes Unknown in inspection, with no independent determination. sweepQuarantinesAmbiguousJob scans twice without another publication, job or debit. Actual remote timeout and crash remain untested. |
| Settlement and recovery | duplicateStaleQueueableCannotSettle rejects the wrong executing job. duplicateDeliveryAndSettlement proves one debit. uncertainDeliveryKeepsCapacity and releasedGenerationCannotBeReused cover synthetic evidence, holds and generation fencing. |
| Retry and pause | twoRetriesOneUserDebitAndOpenCircuit, providerCapacityAndRetryAfter, permanentValidationFailureIsNotAnAuthPause and authFailurePausesOnlyOperation cover bounded transient retries, accounting, permanent failures and route pauses through the coordinator. No production scheduler or timed retry was run. |
| Authority and privacy | Member command denial, spoofed payer, consumed capability replay, private receipt replay, fingerprint replacement, member isolation and Phase 1 regressions passed. Worker tests use fixture authority. No authenticated integration user was exercised. |

## Coverage

The prior job 0Afaj00000w6LunCAE reported 1,422/1,542 (92.22%) and runtime 68/118 (57.63%). Its missed locations included authorization, failure callback, native enqueue, matching send and job inspection. New tests raised runtime coverage to **109/126 (86.51%)**. Remaining uncovered lines 143, 156–164, 166–167, 170–173 and 175 include the defensive canonicalization exception and bound sender/proof handling. API_SendJob wrapper coverage does not prove external delivery. Stored org coverage stayed at 96%. The validation candidate is measured independently.

| Component | Covered / executable | Coverage |
|---|---:|---:|
| API_CacheService | 466/503 | 92.64% |
| API_DispatchRuntime | 109/126 | 86.51% |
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
| **Total** | 1463/1550 | 94.39% |

### Individual test results (final run)

#### API_DiscoveryTest (11 passed)

| Method | Result | ms |
|---|---|---:|
| denyBeforeReadingPrivateCache | Pass | 201 |
| hitsAreFreeAndHandlesArePrivate | Pass | 1356 |
| neverServeExpiredMalformedOrForbiddenStorage | Pass | 1004 |
| pendingJoinRenewAndForeignPoll | Pass | 1117 |
| reauthorizeCachedFieldsOnEveryRead | Pass | 876 |
| receiptPinsFirstDeliveryAndRejectsReplacement | Pass | 1373 |
| rejectMissingAndSubstitutedPageBeforeFirstPoll | Pass | 1078 |
| rejectOversizeStaleAndUnapprovedProjections | Pass | 166 |
| separateFiltersAndPartialCoverage | Pass | 402 |
| staleDetailRequiresCurrentAccess | Pass | 998 |
| validateInputsAndDisabledGroups | Pass | 841 |

#### API_QuotaTest (51 passed)

| Method | Result | ms |
|---|---|---:|
| authFailurePausesOnlyOperation | Pass | 629 |
| batchSharesCapacityAcrossCategories | Pass | 1059 |
| cacheRaceReleasesUnsentReservation | Pass | 1043 |
| cannotSupplyAnotherBeneficiary | Pass | 296 |
| closedWithoutRuntimeAndNoForgedPermit | Pass | 90 |
| consumedTicketCannotReenterEvenAfterFailure | Pass | 342 |
| disabledTransportRejectsUnreservedPublication | Pass | 210 |
| duplicateDeliveryAndSettlement | Pass | 970 |
| duplicateOpaqueNoticeBindsOnlyOnce | Pass | 1040 |
| duplicateStaleQueueableCannotSettle | Pass | 754 |
| expiredLeaseReleasesWithoutSend | Pass | 583 |
| expiredPolicyAgeAndWrongDigestDoNotSuppressWork | Pass | 1047 |
| failedPublishCallbackPreservesReservation | Pass | 1081 |
| forgedAdmissionIsRejected | Pass | 280 |
| forgedPublisherCannotPublish | Pass | 79 |
| globalLastUnitAcrossProviders | Pass | 1100 |
| invalidAndExpiredNoticeCannotClaim | Pass | 872 |
| invalidResourceCannotBlockColdAdmission | Pass | 859 |
| isolatedPublisherPersistsOnlyOneWake | Pass | 2375 |
| leaseOriginAndLateBind | Pass | 430 |
| lockDelayInvalidatesWindowAndRollsBackSeeds | Pass | 455 |
| lostNativeJobRemainsUnknownUntilProven | Pass | 1163 |
| memberAdmissionIsBoundAndReplaySafe | Pass | 790 |
| memberCannotConstructSender | Pass | 265 |
| memberCannotInvokeWorkerOperations | Pass | 359 |
| nativeBindingPreservesJobIdentity | Pass | 1030 |
| nativeRejectsExpiredAndObsoleteGeneration | Pass | 578 |
| nativeRejectsMissingAndWaitingAttempts | Pass | 154 |
| nonMemberCannotConsumeCapacity | Pass | 409 |
| permanentValidationFailureIsNotAnAuthPause | Pass | 456 |
| providerCapacityAndRetryAfter | Pass | 778 |
| providerSlotAndHalfOpenElection | Pass | 936 |
| publicationRejectionRollsBackMemberTransaction | Pass | 763 |
| readOnlySendGateAndRevocationAfterSend | Pass | 726 |
| recoverySweepReusesReservation | Pass | 498 |
| rejectedPublicationRollsBack | Pass | 465 |
| releasedGenerationCannotBeReused | Pass | 1034 |
| reservedThenCachedReceiptStaysFree | Pass | 1428 |
| revokedBeforeBindAndBackgroundIsolation | Pass | 1436 |
| sameDigestTwoMembersOneClaim | Pass | 1024 |
| staleWaitingCannotBind | Pass | 181 |
| sweepFindsUnboundReservationWithoutNotice | Pass | 902 |
| sweepQuarantinesAmbiguousJob | Pass | 632 |
| testBusBindsDuplicateNotificationsOnce | Pass | 1451 |
| twoRetriesOneUserDebitAndOpenCircuit | Pass | 1624 |
| uncertainDeliveryKeepsCapacity | Pass | 751 |
| unsupportedPoliciesStayClosed | Pass | 74 |
| unverifiedBillingAndResetGuard | Pass | 427 |
| waitingExpiresWhileLocked | Pass | 288 |
| wrongObjectIdCannotBind | Pass | 72 |
| wrongProviderAndAlteredProjectionAreMisses | Pass | 1095 |

#### NexusAccessTest (6 passed)

| Method | Result | ms |
|---|---|---:|
| adminIsSupplemental | Pass | 354 |
| deletedGenreReferenceIsNotPublished | Pass | 1043 |
| memberCannotManageCatalogue | Pass | 298 |
| nonMemberDenied | Pass | 254 |
| noProfileOrInvalidHandle | Pass | 283 |
| ownerOnlyAndExplicitSelections | Pass | 1602 |

#### NexusBulkTest (1 passed)

| Method | Result | ms |
|---|---|---:|
| multipleBatches | Pass | 4365 |

#### NexusFoundationTest (7 passed)

| Method | Result | ms |
|---|---|---:|
| asyncCreationUsesSubmittingMember | Pass | 278 |
| catalogueIdentityAndGenre | Pass | 565 |
| denySpoofAndTransfer | Pass | 350 |
| memberCreatesPersonalRecords | Pass | 904 |
| protectCaseSensitiveKeyDuringMixedBatch | Pass | 401 |
| rejectMemberEditingAnotherUsersRecordEvenInSystemMode | Pass | 414 |
| rejectMissingAndSpoofedKeys | Pass | 310 |


## PMD comparison

Offline Salesforce Code Analyzer PMD covered API_*.cls and NexusDispatchSubscriber.trigger. Used the earlier Flow-only engine exclusion with no PMD suppression. Git whitespace checks passed with existing line-ending notices.

| Phase | Critical | High | Moderate | Low |
|---|---:|---:|---:|---:|
| 2D.2 (narrower scope) | 0 | 0 | 52 | 75 |
| 2D.3C.1 | 0 | 0 | 67 | 118 |
| 2D.3C.2 | 0 | 0 | 68 | 129 |

One additional moderate class-level cognitive complexity finding in API_QuotaTest (60 overall, highest method 3). Eleven additional low findings include nine test runAs findings and two ApexDoc findings. Simulated authority is necessary for this isolated run and leaves a real-identity verification gap. No rule category was removed or reclassified. Runtime class cognitive complexity rose from 63 to 69 with maximum method score still 14. Retain the small identity guard. The subscriber remains a thin delegate. The production Queueable lacks a finalizer and relies on sweep quarantine, which needs operational monitoring. Recovery remains complex (recover score 31). Sweep cursor rollback under persistent failure, contention and stalled jobs still require runtime tests.

## Decision

**Pass local hardening and check-only validation. Hold activation.** Native binding was proven through reservation, actual enqueue, ID verification and rollback only. Production subscriber identity, after-commit delivery, matching Queueable execution, worker privileges, independent transaction races, scheduler behaviour and real reconciliation remain separate approval gates. No live sender or audit adapter was bound.

Post-run queries showed all five provider flags false, no active integration worker assignment, no scheduled Apex jobs and no installed API_QuotaService, API_DispatchRuntime, API_SendJob or API_DispatchSweep. No credentials, operational permissions, subscriber configuration or deployment changed. No Phase 2E or Git publication.
