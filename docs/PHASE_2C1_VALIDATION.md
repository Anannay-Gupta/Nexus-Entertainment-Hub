# Phase 2C.1 validation · NexusDev

Developer Edition, 21 December 2026 at 18:32:15 UTC. **Succeeded, checkOnly true, 21/21 passed, zero component and test errors. No deployment occurred.** The candidate remains local.

## Scope and reproduction

The first dry run 0Afaj00000w2fYjCAI stopped before tests with “Identifier name is reserved: group” at API_CacheService line 140. API_DiscoveryTest and API_ManagementService reported dependent compilation failures. Renamed only the local variable to categoryResult on lines 140–142. The identical command and package passed as **0Afaj00000w2fldCAA**. PMD had missed this compiler restriction.

The following PowerShell commands ran from the DX root. The manifest was a local scratch file. The four classes used the existing API cache, request log, catalogue and settings schema, worker and member role definitions, custom permissions, Phase 1 classes, test factory and triggers already in NexusDev. No dependency metadata was submitted.

```powershell
$d=Join-Path $env:TEMP 'Nx2C1-review'
New-Item -ItemType Directory -Path $d
Set-Content "$d/package.xml" '<Package xmlns="http://soap.sforce.com/2006/04/metadata"><types><members>API_CacheService</members><members>API_DiscoveryTest</members><members>API_ManagementService</members><members>NexusAccessService</members><name>ApexClass</name></types><version>65.0</version></Package>' -Encoding ascii
sf data query -o NexusDev -q "SELECT Id,OrganizationType FROM Organization" --json
sf project deploy start --dry-run --manifest "$d/package.xml" --target-org NexusDev --api-version 65.0 --test-level RunLocalTests --wait 10 --json
sf apex run test --target-org NexusDev --test-level RunLocalTests --code-coverage --wait 10 --result-format json --json
sf data query -o NexusDev --use-tooling-api -q "SELECT PercentCovered FROM ApexOrgWideCoverage"
sf data query -o NexusDev -q "SELECT DeveloperName,Enabled__c,Allow_Cache__c FROM API_Provider_Config__mdt"
sf data query -o NexusDev -q "SELECT DeveloperName,Page_Size_Limit__c,Receipt_Window_Seconds__c FROM Nexus_Settings__mdt"
sf data query -o NexusDev --use-tooling-api -q "SELECT PercentCovered FROM ApexOrgWideCoverage"
sf data query -o NexusDev --use-tooling-api -q "SELECT ApexClassOrTrigger.Name,NumLinesCovered,NumLinesUncovered FROM ApexCodeCoverageAggregate LIMIT 25"
sf data query -o NexusDev --use-tooling-api -q "SELECT Name FROM ApexClass WHERE Name LIKE 'API_%'"
sf data query -o NexusDev -q "SELECT count() FROM API_Request_Log__c"
sf data query -o NexusDev --use-tooling-api -q "SELECT MethodName,Outcome FROM ApexTestResult WHERE AsyncApexJobId='707aj00001c6OMR'"
$cfg=Join-Path $env:TEMP ('nexus2c-'+[guid]::NewGuid().ToString()+'.yaml');Set-Content -LiteralPath $cfg -Value "engines:`n  flow:`n    disable_engine: true" -Encoding ascii;try{$env:SF_AUTOUPDATE_DISABLE='true';$env:SF_DISABLE_TELEMETRY='true';sf code-analyzer run --target "force-app/main/default/classes/API_*.cls" --target force-app/main/default/classes/NexusAccessService.cls --rule-selector pmd --view table --config-file $cfg}finally{Remove-Item -LiteralPath $cfg}
```

## Functional evidence

The seven API_DiscoveryTest methods passed in the dry run. Only existing isolated test fixtures were used. No provider response was generated or fetched.

| Method | Evidence and limits |
| --- | --- |
| denyBeforeReadingPrivateCache | Nonmember denied discover, details and poll without writes. |
| validateInputsAndDisabledGroups | Normalization, unknown fields, bounds, controls, browse rejection and five disabled groups. Client provider selection is invalid. |
| hitsAreFreeAndHandlesArePrivate | Shared hit, replay, conflict, private item and cursor handles, missing details and no usage or request rows. |
| neverServeExpiredMalformedOrForbiddenStorage | Replayed expired result, fresh miss, malformed projection and revoked caching. |
| pendingJoinRenewAndForeignPoll | Two callers join one test root. Separate receipt rows persist inside the transaction. Normal poll has no DML. Explicit renewal writes once. Foreign and expired renewals fail. |
| rejectOversizeStaleAndUnapprovedProjections | Rejects shared item handles, over-age data and oversized valid JSON. |
| separateFiltersAndPartialCoverage | Unsupported filter, year key separation and partial All response. |

Read-only SOQL confirmed five disabled providers with caching off and Default page limit 20 and receipt window 600 seconds. The disabled-route result alone cannot distinguish a missing config from a disabled one. No independent test for an unknown metadata provider, live steward selection, concurrent duplicate insertion, trusted projection writes, successful cursor continuation, Ready polling or stale catalogue fallback. The fixture inserts a normalized cache record directly. Sequential replay and joins do not certify concurrent uniqueness.

Phase 1 passed NexusAccessTest 6/6, NexusBulkTest 1/1 and NexusFoundationTest 7/7. A separate run of installed tests 707aj00001c6OMR passed 17 executions including three setup methods. No other installed API test classes were found.

## Coverage

Dry-run RunLocalTests returned **536/580 executable locations (92.41%)** across the candidate and its local dependencies. Test classes have no production coverage denominator.

| Component | Covered/total | Percent |
| --- | ---: | ---: |
| API_CacheService | 269/303 | 88.78% |
| API_ManagementService | 78/83 | 93.98% |
| NexusAccessService | 22/22 | 100.00% |
| NexusProfileService | 69/71 | 97.18% |
| NexusKeyService | 32/34 | 94.12% |
| NexusPersonalHandler | 8/8 | 100.00% |
| NexusLibraryPrivacyService | 26/27 | 96.30% |
| NexusOwnershipService | 14/14 | 100.00% |
| NexusCatalogueHandler | 11/11 | 100.00% |
| UserPreferenceTrigger | 1/1 | 100.00% |
| UserLibraryTrigger | 1/1 | 100.00% |
| UserRatingTrigger | 1/1 | 100.00% |
| EntertainmentItemTrigger | 1/1 | 100.00% |
| NexusProfileTrigger | 1/1 | 100.00% |
| EntertainmentItemGenreTrigger | 1/1 | 100.00% |
| EntertainmentGenreTrigger | 1/1 | 100.00% |

**Stored org-wide coverage was 0%** before and after the independent suite. The CLI also returned 0% test-run coverage for that separate run. All 14 installed ApexCodeCoverageAggregate entries showed zero covered locations. The cause remains undetermined. Review coverage collection and storage settings before relying on that metric. No settings were changed. The dry-run calculation comes from the Metadata API job only.

## PMD and contract review

PMD on the four classes returned 0 critical, 0 high, 27 moderate and 12 low. The unrelated Flow engine was excluded locally because Python was unavailable.

| Severity | Categories and counts | Review |
| --- | --- | --- |
| Moderate | CognitiveComplexity 6, CyclomaticComplexity 5, StdCyclomaticComplexity 4, NcssCount 3 | Branch-heavy parsing, policy, projection and replay merit smaller functions and focused negative tests before expansion. |
| Moderate | FieldDeclarationsShouldBeAtStart 5, OneDeclarationPerLine 1, TooManyFields 1 | Improve state layout and separate request context from mappings. |
| Moderate | AvoidBooleanMethodParameters 1, ExcessiveParameterList 1 | Review explicit renewal intent and handle binding parameters to avoid argument mistakes. |
| Low | ApexDoc 7, NcssMethodCount 4, ApexUnitTestClassShouldHaveRunAs 1 | Improve method contracts and test context. Service tests use runAs. The decoder test exercises isolated in-memory inputs. |

No PMD suppressions, authorization relaxations or scoring refactors were made. PMD findings remain open. The explicit privileged cache boundary requires continued review even with no high findings.

- [Contracts](PHASE_2A_CONTRACTS.md) §§1–2 require current direct membership and private handles. The service rechecks access and filters private reads by steward and caller. Catalogue fallback uses a user-mode requery. Test the unexecuted fallback and revocation paths before activation.
- Review receipt replay before enabling a route. A Ready work binding checks a result digest, but a later projection can replace the same digest. Verify that a previous receipt cannot return a newer snapshot. Also verify every optional projected field under reduced field permissions. Current cache admission checks catalogue object, title and category access.
- Sections 3–4 remain gated. Production code only writes private cache mappings. No new work creation, quota reservations, settlement, provider calls or dispatch. A cold miss without eligible work fails safely. No Phase 2D implementation.
- Post-check queries found zero installed API_* classes and zero request logs. No temporary org metadata, manual grants, provider changes, credential setup or worker activation. No Git commit or push.
