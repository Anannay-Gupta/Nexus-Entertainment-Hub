# Phase 2B.2 · NexusDev runtime findings

**Review required before enabling writes.** On 20 December 2026 the final check-only job `0Afaj00000vxuesCAA` completed at 11:44:12 UTC with 27 successful tests. Thirteen temporary diagnostic tests exercised the deployed schema and fourteen existing tests covered Phase 1. Some diagnostic assertions deliberately confirm that undesirable writes succeed. A green test count does not certify lifecycle enforcement.

## Observed gaps

| System-mode synthetic operation | Observed behavior | Required protection before use |
| --- | --- | --- |
| Reserved → Dispatching without a job | Rejected | Retain the binding rule. |
| Reserved → Settled without dispatch or send evidence, followed by Settled → Reserved | Both updates accepted | Enforce allowed prior states, job binding and one settlement per attempt. |
| Unknown → Released without evidence | Accepted | Require an authorized resolution, timestamp and evidence before release. Keep unresolved accounting out of purge operations. |
| Waiting with reservation details and user usage keys | Accepted | Reject waiting work with active holds. |
| User Daily with 101 committed units plus one hold against a limit of 100 | Accepted | Enforce capacity atomically across applicable counters under lock, including held units. |

The tests above used intentionally privileged fixture DML. They establish missing invariants on the objects. None demonstrated a member or worker bypass. No deployed Phase 2 operational service exists to validate grant combinations, drive the state machine, reserve quota or reconcile jobs. Review which static restrictions should be added at the schema layer. Test the remaining service controls before enabling dispatch. No fixes or Phase 2C work were performed.

## Roles and access paths

Only the connected System Administrator had a live CLI session. Direct REST describe, SOQL, composite writes, SOSL and Analytics requests used that identity. Other role checks used Salesforce test-only identities with System.runAs, schema describes, WITH USER_MODE, user-mode DML and calls into deployed services. No additional API, admin or reporting privileges were added. No independent non-admin OAuth sessions were tested.

| Test identity | Assignments | Observed result |
| --- | --- | --- |
| Minimum Access member | Nexus_User | Member check passed. Catalogue management denied. |
| Minimum Access moderator | Nexus_User + Nexus_Moderator | Moderation permission present. Catalogue management denied. |
| Minimum Access Nexus administrator | Nexus_User + Nexus_Admin | Human catalogue manager and configuration permission present. |
| Minimum Access - API Only Integrations worker | Salesforce API Integration entitlement + Nexus_Integration_Worker | Automated persistence permission present. Membership, human catalogue, moderation and configuration privileges absent. |

All four roles lacked object CRUD and custom field read/create/update rights on all three operational objects. User-mode reads returned no data or were denied, and inserts, updates and deletes were denied on synthetic fixtures. This checks the combined access boundary. Private sharing in isolation cannot be demonstrated without object read permission. No such grant was added.

The worker read five provider records and the global settings in user mode. Metadata type describes denied create, update and delete. Its profile and assignments had no Modify All Data, View All Data, Manage Users, Customize Application, Author Apex or Manage Profiles and Permission Sets. Permission set assignment creation was denied by describe. No real administrative mutation was attempted.

The worker lacked read access to all four personal objects. NexusAccessService rejected worker membership and catalogue authority. NexusLibraryPrivacyService denied both reading and overwriting another member's synthetic notes. The owner could still read the original value. Actual catalogue trigger execution rejected a worker insert with the management permission error. The dedicated permission does not by itself authorize persistence.

**Separate System Administrator boundary.** The existing Salesforce System Administrator has Modify All Data. REST describe exposed object CRUD on all three objects, with only 3 cache, 4 request and 4 usage custom fields visible. User-mode tests read all three synthetic rows and deleted a request log. Direct edits to State__c, Request_Count__c and Response_Data__c were denied. Restrict and audit privileged deletion of accounting evidence. The ordinary Nexus_Admin set alone did not confer this access.

## Data integrity

Tooling API returned all ten rules active. Each negative test checked for FIELD_CUSTOM_VALIDATION_EXCEPTION and the matching rule message.

| Rule | Rejected example |
| --- | --- |
| Require_Projection_Provider | Search projection without provider |
| Require_Response_Data | Missing response data |
| Match_Provider_To_Scope | User daily counter with provider |
| Match_Period_To_Scope | User daily scope with monthly period |
| Require_Fixed_Window | Equal window boundaries |
| Nonnegative_Counters | Negative reserved, committed or failure counts |
| Check_Attempt_Identity | Fourth attempt or cache hit containing attempt data |
| Check_Reservation_Binding | Missing dispatch job or nonpositive lease |
| Protect_Global_User_Charge | Background or retry attempt carrying user keys |
| Require_Resolution_Evidence | Partial resolution without the other evidence fields |

Valid base fixtures inserted. All 11 required custom fields were individually omitted and rejected. Duplicate cache, usage, attempt and active digest keys returned DUPLICATE_VALUE. Initial job `0Afaj00000vxw8nCAA` expected only REQUIRED_FIELD_MISSING for Period_Type__c. A validation rule rejected the omission first. The corrected diagnostic accepts either rejection code, checks all 11 omissions and preserves the independent rule assertions. Intermediate job `0Afaj00000vxwC1CAI` passed 25 tests before the final expanded run.

Direct admin REST composite requests used allOrNone and an intentionally malformed second row to ensure rollback. The first row for each object failed its expected validation for missing response, attempt or fixed window. All three describes reported searchable false. Each explicit SOSL search failed with MALFORMED_SEARCH. Live metadata confirmed private internal and external sharing and disabled reporting and search. Analytics returned no matching standard type in the inventory and rejected all three object names as report types. No UI or exhaustive custom report traversal was tested.

## Configuration, regression and cleanup

All 109 explicitly populated values matched the six local records (93 provider settings and 16 defaults). TMDB, RAWG, AniList, Kitsu and MangaDex remained disabled, with no capability flags true. Monthly budgets were 5000, 16000, 5000, 5000 and 5000 respectively. Kitsu pacing remained unset. User limits were 100/day and 1000/month UTC.

NexusAccessTest (6), NexusFoundationTest (7) and NexusBulkTest (1) passed. Check-only validation rolled back the temporary NxB22Probe class, synthetic fixtures, users and grants. Follow-up checks found zero rows on all three operational objects, matching baseline. No probe class or temporary worker remained. The previous pilot user remained inactive. Both integration entitlements had zero usage. Only the original administrator retained Nexus_User and Nexus_Admin. The three temporary local packages were removed. No provider call, credential change, assignment change outside tests, deployment or Git operation altered the baseline.
