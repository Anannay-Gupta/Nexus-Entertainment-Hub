# Phase 2D.2 · Quota integrity and recovery hardening

NexusDev Developer Edition · 21 December 2026. Local changes and check-only tests. No deployment occurred. The [2D.1 review](PHASE_2D1_VALIDATION.md) identified stale timing, insufficient projection checks and unsupported provider assumptions. [Contract §§1–4](PHASE_2A_CONTRACTS.md) and the [Phase 2C receipt design](PHASE_2C2_HARDENING.md) govern this change.

## Accounting

The coordinator still locks root, child if applicable, provider pacing, operation circuit, provider month, user day and user month in order. It rereads the locked request and usage sets, verifies identity, generation, state, frozen periods, lease and job bindings, and uses fresh counts. The lease starts from a new clock sample after locking. Both the current instant and proposed lease end must fall inside the frozen intervals. Expired work, delayed binding and new-window reservations cannot publish using an old decision. Recovery keeps the original accounting keys.

A denied reservation rolls back bucket initialization. Late hits and revocation roll back newly created buckets before recording the release. Immediate notification failure rolls back the full operation. Slot ownership, active digest and state checks fence stale and duplicate callbacks. The settlement API uses a typed disposition instead of combinations of Boolean flags.

## Cache integrity and compatibility

An unexpired row alone previously prevented a miss. Discovery now discards invalid entries before claim selection. The worker rebuilds the route from private request parameters including category, resource, filters, page, locale, detail ID and policy. Both paths validate the exact key, provider, operation, projection shape, category, observation time, TTL and absolute expiry. The worker rechecks the persisted projection under lock before a cache-based release. A changed association aborts the transaction. No cache lock is taken by the pre-send read-only check.

Normalized JSON now starts with a stamp field. The value is SHA-256 hex over the canonical route digest, a colon and the exact unstamped JSON object bytes. This detects changed or misrouted payloads. It is not a signature or proof of origin. Steward-only writes and trusted publication remain essential. Older unstamped pages become misses. Future producers must implement the encoding used by API_CacheService.stamped and enforce the complete 32,768-character limit. No production writer was introduced.

The existing result-v1 fingerprint still binds route digest, logical work and the entire persisted string. Valid replacement fixtures were restamped so receipt rejection still tests the original binding. Private handle expiry is checked again after lock waits and before projection. Member and field checks still apply. STALE is limited to authorized catalogue fallback. A stale page never counts as a fresh hit.

## Provider policy

These are disabled Nexus settings. Monthly budgets are internal caps. No external entitlement or production billing schedule was established.

| Provider | Internal monthly cap | Configured requests / seconds |
| --- | ---: | --- |
| TMDB | 5,000 | 5 / 1 |
| RAWG | 16,000 | 2 / 1 |
| AniList | 5,000 | 20 / 60 |
| Kitsu | 5,000 | Unset |
| MangaDex | 5,000 | 1 / 1 |

Only an explicit UTC calendar month policy is supported. Missing boundaries, unsupported billing rules, provider daily budgets without a matching counter, and missing pacing fail closed. No provider is authorized. Global member accounting remains 100/day and 1,000/month UTC. Pacing spaces sends conservatively from completion and respects a longer Retry-After. It cannot certify an independent rolling-window limit. Keep any route needing one disabled until implemented and verified.

401 and 403 pause the provider-operation circuit with no timed probe. Review is required before reopening. This does not disable unrelated operations or rotate credentials. Other permanent failures stop without automatic retries. 429 and eligible transient server errors use the existing bounded retries, pacing and cooldown with one half-open probe. No live failure was induced.

## Validation

Initial dry run 0Afaj00000w2qtxCAA passed 50 methods. Final dry run 0Afaj00000w2rYHCAY at 19:29:15 UTC passed 52 with zero failures and zero component errors. Both were check-only. The existing discovery test class was included for the stamped fixtures. No extra org metadata or grants.

```powershell
$d=Join-Path $env:TEMP 'Nx2D1-review'
Set-Content "$d/d2.xml" '<Package xmlns="http://soap.sforce.com/2006/04/metadata"><types><members>API_CacheService</members><members>API_QuotaTest</members><members>API_QuotaService</members><members>API_QuotaLedger</members><members>API_DiscoveryTest</members><name>ApexClass</name></types><version>65.0</version></Package>' -Encoding ascii
sf project deploy start --dry-run --manifest "$d/d2.xml" --target-org NexusDev --api-version 65.0 --test-level RunLocalTests --wait 10 --json
sf data query -o NexusDev --use-tooling-api -q "SELECT PercentCovered FROM ApexOrgWideCoverage"
sf data query -o NexusDev -q "SELECT DeveloperName,Enabled__c,Allow_Cache__c FROM API_Provider_Config__mdt"
```

All 18 existing quota tests and nine new cases passed. The 11 discovery methods, six access tests, seven foundation tests and one bulk test also passed. The three-send scenario now dispatches its initial attempt before Test.startTest so later synthetic jobs have separate governor headroom. The old synthetic cache race now uses a valid admitted request and a fully formed projection.

| New method | Passed assertion |
| --- | --- |
| lockDelayInvalidatesWindowAndRollsBackSeeds | Simulated wait would cross midnight during lease. No residual usage seeds or notification. |
| leaseOriginAndLateBind | Full five minutes from simulated acquisition. Late bind is fenced. |
| waitingExpiresWhileLocked | Expired work cannot reserve and no accounting changes persist. |
| authFailurePausesOnlyOperation | 401 charged once, open circuit without timed probe blocks another request for the same operation. |
| unsupportedPoliciesStayClosed | Rolling rule, provider daily restriction, over-cap budget and missing pacing rejected. |
| expiredPolicyAgeAndWrongDigestDoNotSuppressWork | Age cap beats future row expiry. Wrong association cannot cancel bind. |
| wrongProviderAndAlteredProjectionAreMisses | Provider mismatch and modified bytes do not suppress work. |
| invalidResourceCannotBlockColdAdmission | A TV projection cannot fulfill a Movie request or suppress its reservation. |
| permanentValidationFailureIsNotAnAuthPause | 400 is charged once without retry or an authentication pause. |

### Coverage

| Candidate scope | Covered | Percent |
| --- | ---: | ---: |
| API_CacheService | 434/465 | 93.33% |
| API_ManagementService | 78/83 | 93.98% |
| API_QuotaLedger | 184/186 | 98.92% |
| API_QuotaService | 273/290 | 94.14% |
| NexusProfileService | 69/71 | 97.18% |
| NexusKeyService | 32/34 | 94.12% |
| NexusPersonalHandler | 8/8 | 100.00% |
| NexusLibraryPrivacyService | 26/27 | 96.30% |
| NexusOwnershipService | 14/14 | 100.00% |
| NexusCatalogueHandler | 11/11 | 100.00% |
| NexusAccessService | 22/22 | 100.00% |
| Seven triggers | 7/7 | 100.00% |
| Total | 1158/1218 | 95.07% |

All seven Phase 1 triggers covered one location each. Stored org-wide coverage remained 96%. The final readback found no installed API_Quota classes, zero active worker assignments and all five provider and cache flags off.

### Offline review

Git whitespace check passed. Salesforce Code Analyzer PMD scanned the five candidate classes using the same Flow exclusion as 2D.1. No critical or high findings. Moderate 52 (13 cognitive, 17 cyclomatic, 12 standard cyclomatic, 4 excessive parameter lists, 4 NCSS, 1 Boolean parameter, 1 field count). Low 75 (41 documentation, 24 test runAs, 1 constructor size, 8 method size, 1 type size). This exceeds the prior four-file baseline of 49 moderate and 59 low. Replacing three settlement flags with one delivery enum reduced the Boolean warning count from four to one. The main remaining risks are branch complexity, long methods and reliance on simulated worker privileges. No PMD exclusions were added for Apex.

### Remaining gates

Timing injection tests ordering and rollback under controlled clocks. It cannot establish actual lock contention, simultaneous first inserts, deadlock recovery, reset races or competing half-open probes. Authorization tests use existing fixtures. A 403 shares the authentication branch but only 401 was directly exercised. Provider-specific reset evidence, genuine rolling-window enforcement, approved publication encoding, operator recovery of paused routes, trusted reconciliation, Platform Event delivery and Queueable identity remain unverified. The production runtime port stays unbound. No transport, provider implementation, callouts, activation, deployment or Phase 2E work occurred.
