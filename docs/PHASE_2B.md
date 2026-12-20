# Phase 2B · Local schema and access controls

Local DX source only, API 65.0. The [contract](PHASE_2A_CONTRACTS.md) refines [Data Model v1.2](Nexus_Data_Model_v1.2.md) §§4.21–4.23 and appendix A. No Salesforce connection, deployment, assignment or runtime changes were made in this phase.

## Schema

| Source | Fields | Controls |
| --- | ---: | --- |
| [API_Cache__c](../force-app/main/default/objects/API_Cache__c) | 6 | Required unique external cache key, 32,768-character projection, expiration and provider validation. Other allows internal, caller-bound mappings. |
| [API_Usage__c](../force-app/main/default/objects/API_Usage__c) | 15 | Required unique external usage key, UTC boundaries, counters, pacing and provider-operation circuits. Four rules check provider scope, period, window and counters. |
| [API_Request_Log__c](../force-app/main/default/objects/API_Request_Log__c) | 31 | Separate unique attempt and active digest keys. Four rules check attempt identity, reservation and dispatch bindings, user charging and reconciliation evidence. |
| [Nexus_Settings__mdt](../force-app/main/default/objects/Nexus_Settings__mdt) | 16 | One Default record for global policy. UTC user quotas remain separate from Asia/Kolkata analytics. |
| [API_Provider_Config__mdt](../force-app/main/default/objects/API_Provider_Config__mdt) | 26 | Five [disabled records](../force-app/main/default/customMetadata) with the approved monthly budgets and available pacing. All operation, caching, persistence and artwork flags are false. |

Canonical keys use case-insensitive uniqueness. Preserve case-sensitive input in the material used to compute digests. Cache-hit diagnostics omit attempt number, attempt key, state, lease, job and active digest. Use the first attempt as the logical root. Set its logical outcome independently of the per-attempt state. Populate fixed-window labels and boundaries together. Keep provider pacing and circuit rows on Rolling periods.

TTL ceilings are 900 seconds for search, 3,600 for browse and 86,400 for details. Kitsu pacing, provider daily limits, billing rules, credential aliases, base URLs, attribution and policy versions remain unset pending evidence. Missing policy or required limits must fail closed. The settings contain no secrets.

## Security boundary

- All operational objects use private internal and external defaults, auto-number names and disabled reporting and search. No new tabs, list views, sharing rules or direct operational CRUD/FLS grants.
- [Worker](../force-app/main/default/permissionsets/Nexus_Integration_Worker.permissionset-meta.xml) receives only Nexus_Integration_Persist_Catalogue and read access to the two configuration types. No direct catalogue rights, member rights, system privileges, Apex access or credential principals. Defer any catalogue DML grants until the job-bound guard and negative tests exist.
- [Admin](../force-app/main/default/permissionsets/Nexus_Admin.permissionset-meta.xml) adds configuration type read access only. Existing human permissions are unchanged. Member and moderator sets are untouched. Public metadata type visibility is for non-secret policy. Verify org-level custom metadata access restrictions and effective permissions before use.
- Private defaults do not assign a steward or prevent privileged platform access. Later services must verify the unique worker, assign ownership, constrain state transitions, issue receipts, enforce dual configuration grants, lock counters and protect unresolved evidence. The dedicated permission alone cannot perform automated persistence.

## Verification

Offline source conversion succeeded. Parsed all 117 changed metadata XML files and checked namespaces, converted field counts, validation references, unique keys, configuration record fields and default values, private sharing and permission inventory. No org-side compiler, formula evaluation, assignment or access tests were run. Salesforce check-only validation requires separate authorization. No Phase 2C work started.
