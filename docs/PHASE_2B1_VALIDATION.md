# Phase 2B.1 · Salesforce check-only validation

Target **NexusDev**, Developer Edition. Salesforce CLI 2.158.7, API 65.0. The organization ID matched the Phase 2A.2 target before submission.

**Passed on 20 December 2026 at 05:39:58 UTC (11:09:58 IST). No metadata was deployed.** Both Salesforce reports returned `checkOnly=true`. No quick deployment or other promotion was performed. A subsequent read-only EntityDefinition query returned zero matches for the three objects and two custom metadata types. No users, assignments, credentials or provider settings were changed in NexusDev.

| Check-only job | Submitted → completed (UTC, 20 Dec 2026) | Result |
| --- | --- | --- |
| `0Afaj00000vwMk5CAE` | 05:31:21 → 05:38:17 | Failed. 116 of 117 components accepted, one error. Tests did not run. |
| `0Afaj00000vwAuGCAU` | 05:39:02 → 05:39:58 | Succeeded. 118 of 118 accepted, zero component errors. All 14 tests passed. |

The successful test breakdown was NexusAccessTest (6), NexusBulkTest (1) and NexusFoundationTest (7). These existing regression tests do not exercise new operational permissions.

## Failure and local resolution

**Metadata compatibility.** Salesforce CLI returned `FailedValidationError`, exit code 1. Salesforce identified CustomField `API_Cache__c.Response_Data__c` in `objects/API_Cache__c.object` at line 124, column 13, problem type `Error`. No separate component status code was supplied. The exact message was

> Can not specify 'required' for a CustomField of type LongTextArea

Removed only the unsupported required flag from the [field](../force-app/main/default/objects/API_Cache__c/fields/Response_Data__c.field-meta.xml). Kept LongTextArea and length 32,768. Added the active [Require_Response_Data rule](../force-app/main/default/objects/API_Cache__c/validationRules/Require_Response_Data.validationRule-meta.xml) with `ISBLANK(Response_Data__c)` to reject empty projections or bindings. The extra rule explains the count change from the original [Phase 2B inventory](PHASE_2B.md). No access control changed. Confirm blank-value rejection with actual DML after authorization.

## Submission

Both attempts used this command from the Salesforce DX project root in PowerShell.

```powershell
sf project deploy validate --manifest manifest/phase-2b.xml --target-org NexusDev --api-version 65.0 --test-level RunLocalTests --wait 10 --json
```

The final [scoped manifest](../manifest/phase-2b.xml) explicitly lists all 118 members without wildcards. The generic package.xml remains unchanged. The initial manifest differed only by omission of API_Cache__c.Require_Response_Data. Offline conversion matched the manifest before and after correction. Salesforce's final typed success entries also matched the final manifest by type and name. Field names, validation references, User lookup targets and configuration record fields were checked against the local schema.

| Included metadata | Fields | Validation rules |
| --- | ---: | ---: |
| API_Cache__c | 6 | 2 |
| API_Request_Log__c | 31 | 4 |
| API_Usage__c | 15 | 4 |
| API_Provider_Config__mdt | 26 | 0 |
| Nexus_Settings__mdt | 16 | 0 |

Also included six configuration records (Default, TMDB, RAWG, AniList, Kitsu and MangaDex), the Nexus_Integration_Persist_Catalogue custom permission, Nexus_Integration_Worker and Nexus_Admin. The five provider switches and all capability flags are false.

Excluded all seven Phase 1 objects and their fields, rules and views, existing custom permissions, member and moderator sets, profiles, sharing rules, Apex, triggers, LWCs, event metadata, credentials and destructive changes. RunLocalTests runs existing org tests without including Apex source in the manifest.

## Security review

- Nexus_Admin is the sole shared Phase 1 component in the manifest. Its complete file is included. The Git diff adds only enabled read access to both configuration types. The referenced Nexus_Manage_Catalogue and Nexus_Manage_Configuration permissions already exist in NexusDev.
- Nexus_Integration_Worker references both configuration types and the dedicated permission in this package. It grants no system permissions, operational or catalogue CRUD/FLS, personal data access, Apex execution, credential principal access, human administration or moderation permissions.
- Unchanged Nexus_User and Nexus_Moderator source grants no direct operational object or field access. All three operational objects specify Private internal and external defaults with reporting and search disabled.

## Runtime verification still required

The check-only review cannot establish effective permissions. After separately authorized provisioning and deployment, verify assignment and license compatibility, custom metadata visibility under org settings, direct API and report denials, steward ownership, and cross-user isolation. Exercise missing-role and missing-custom-permission cases separately. Verify job-bound persistence, protected state transitions, concurrency and recovery against the permanent schema when server-side implementation is authorized. The [Phase 2A.2 pilot](PHASE_2A2_RESULTS.md) used isolated substitutes.
