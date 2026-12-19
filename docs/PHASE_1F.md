# Phase 1F · Foundation automation and test evidence

**Release status** — NexusDev deployment `0Afaj00000vsuSdCAI` succeeded after check-only validation. The deployment report confirmed 111 components, 14 passing tests and zero errors. Read-back confirmed every class and trigger active and valid and both expected service grants. The [earlier runtime evidence](FOUNDATION_RUNTIME.md) describes the previous Phase 1E.1 baseline.

## Baseline and scope

GitHub tag `phase-1f-start` points to `384d7206f28ef62ca20f54241540a3d85aeb85f0`. This commit preserves the runtime evidence and pre-implementation status. The validated implementation was pushed and verified at tag `phase-1f-pre-deploy`, commit `c79bd790358a51caae9361a7d015a2c86d4e85b6`, before deployment.

References are [SRS v1.4](Nexus_SRS_v1.4.md) §§4, 7, 9–11, [Data Model v1.2.1](Nexus_Data_Model_v1.2.1.md) §§4.1–4.7, 6–7 and the [security design](SECURITY_DESIGN.md). API 65.0 matches the existing project. No new object, field, grant on protected fields, validation rule, role, configuration, integration or UI was introduced.

## Execution path and identity

Seven before triggers dispatch batches to two handlers. No trigger issues DML, and no mutable recursion flag suppresses retries or the second trigger chunk. NexusAccessService checks the current user's active direct assignments and custom permissions. Its transaction-local role cache is keyed by actor. Membership requires Nexus_User and Nexus_Access. Shared catalogue writes also require Nexus_Admin and Nexus_Manage_Catalogue. The genre trigger is for this authorization check only.

NexusPersonalHandler checks membership, then NexusOwnershipService sets OwnerId and User__c to the authenticated actor on insert. Missing values are derived. Conflicting supplied values fail. On update both the previous and proposed pair must match the actor. Clearing, reassigning or claiming another user's record fails. No approved role grants a right to transfer personal data. An authorized migration would need a separate reviewed path to align ownership and keys. Verify platform transfer operations that can bypass normal update triggers separately.

System-context DML and queue jobs receive no automatic bypass. Use the actual member context for self-service work. An unattended process cannot nominate another person or act as a proxy. The queueable test exercises creation for its submitting member. No production asynchronous job was added.

NexusCatalogueHandler handles catalogue insert, update and delete authorization. NexusKeyService checks caller-supplied changes against the previous key with case-sensitive equality, derives the expected identity and writes only when different. A previously valid key therefore stays untouched on unrelated changes. Invalid source values fail rather than falling back to a display label. Existing unique external IDs remain the final duplicate guard. No pre-insert duplicate query or automatic merge is performed.

| Object | Key field | Canonical value |
| --- | --- | --- |
| Nexus_Profile__c | User_Key__c | 18-character user ID |
| User_Preference__c | User_Key__c | 18-character user ID |
| User_Library__c | Library_Key__c | User ID + colon + item ID |
| User_Rating__c | Rating_Key__c | User ID + colon + item ID |
| Entertainment_Item__c | Provider_Record_Key__c | Uppercase provider, uppercase trimmed resource type and case-preserved native ID separated by colons |
| Entertainment_Item_Genre__c | Item_Genre_Key__c | Item ID + colon + genre ID |
| Entertainment_Genre__c | None | No synthetic key. Existing provider validation remains active |

Pairs use canonical 18-character IDs in the indicated order. Library and rating keys follow title changes. Profile and preference identity is stable. Master-detail reparenting remains disabled. The provider key rejects empty components, embedded delimiters and lengths over 150 characters. Repeated saves use ordinary DML, not a client-supplied protected external ID for upsert.

## Controlled access and limitations

Only NexusLibraryPrivacyService and NexusProfileService were added to Nexus_User class access. The two supplemental roles are unchanged. No View All or Modify All grants, permanent assignments or moderator privileges were added.

- **Private details.** readDetails and saveDetails enforce membership, object access, record sharing and OwnerId = User__c = caller. The ownership query locks the row. Explicit system-mode access to only Personal_Notes__c and Tags__c is the deliberate exception to missing field permissions. The response contains only notes and tags. A missing or foreign row produces the same denial. Writes replace both values.
- **Genre selection.** selectGenres operates only on the caller's own profile. Validate object type, existence and user-mode visibility. Deduplicate and store selected IDs as comma-separated values in the existing protected long-text field. Empty input clears selections. Raw IDs never appear in public results.
- **Public projection.** publicSelections accepts a Nexus handle. A private inner reader crosses record sharing only for an active owner-consistent profile and matching Public library rows with both favourite flags. It returns genre labels and titles only. Catalogue lookups run in user mode and inactive or unknown profiles return empty lists. Direct favourite edits remain subject to the existing validation rule. The service does not publish personal favourites implicitly.
- **Deployment boundaries.** Service grants were verified, but live restricted-user behavior remains untested. Large public favourite lists are currently read in one request. Assess pagination before large-scale use. Changes to parent categories, concurrent duplicate races and administrative bypasses need separate operational testing. Sharing and any future elevated system code must not expose raw records. No automation here implements history, deletion workflows, moderation, social feeds or provider access.

## Salesforce test results

Final job `0Afaj00000vsUoICAU` on NexusDev, RunLocalTests, checkOnly true. All 111 components validated, zero component errors, 14 of 14 tests passed. No permanent records or grants were created. An earlier compiler check found an exception naming issue which was corrected before the passing runs.

| Production component | Coverage | Executable lines covered |
| --- | ---: | ---: |
| NexusAccessService | 100% | 19/19 |
| NexusOwnershipService | 100% | 14/14 |
| NexusKeyService | 94.1% | 32/34 |
| NexusPersonalHandler | 100% | 8/8 |
| NexusCatalogueHandler | 100% | 11/11 |
| NexusLibraryPrivacyService | 96.3% | 26/27 |
| NexusProfileService | 97.2% | 69/71 |
| All production classes | 97.3% | 179/184 |
| Seven triggers | 100% | 7/7 |

NexusTestDataFactory creates isolated Minimum Access Salesforce users and temporary test assignments. NexusFoundationTest passed seven methods covering user-mode creation, six duplicate keys, rekeying, mixed success DML, tampering, ownership, non-owner changes and queued work. NexusAccessTest passed six methods covering member-only, admin-only, combined and unassigned users, two-member private access, genre selection and favourite projection. No moderator was assigned.

NexusBulkTest.multipleBatches passed in 4,957 ms. The test inserted 251 titles, 251 library entries, 251 ratings, 251 genre assignments and one genre. It updated 251 titles, 251 library entries and 251 ratings. Assertions verified saved counts, edited values and each library key across the 200-row boundary. This is not a concurrency or load benchmark.

## Remaining restricted-user test plan

Run only after separate deployment and live test approval. Use two dedicated non-admin members without broad profile, hierarchy or permission grants. Use synthetic records and remove only test data.

1. Verify Nexus_User alone can create and edit owned records without submitting keys. Confirm catalogue reads but deny catalogue writes. Verify personal records, technical keys, raw genre IDs, notes and tags cannot be obtained by the other member via direct API, reports or shared links.
2. Save notes and tags through the owner service. Verify the second member cannot read or change them before or after public opt-in. Test invalid handles, profile deactivation, visibility downgrade and public favourite withdrawal.
3. Separately verify Nexus_Admin alone does not authorize catalogue action without membership. With both grants test steward-owned catalogue records, duplicate keys, changed provider ID case and restricted parent access. Confirm no moderation or personal record override.
4. Attempt cross-owner transfers through supported UI, API and bulk paths. Check for stale keys after any administrative action. Race two simultaneous creates for one user/title and confirm only one persists. Verify all temporary assignments and fixtures are removed. Keep Nexus_Moderator unassigned.

## Exact working-tree inventory

Created relative to the checkpoint. Each Apex component has a source and companion metadata file.

- `force-app/main/default/classes/NexusAccessService.cls`
- `force-app/main/default/classes/NexusAccessService.cls-meta.xml`
- `force-app/main/default/classes/NexusAccessTest.cls`
- `force-app/main/default/classes/NexusAccessTest.cls-meta.xml`
- `force-app/main/default/classes/NexusBulkTest.cls`
- `force-app/main/default/classes/NexusBulkTest.cls-meta.xml`
- `force-app/main/default/classes/NexusCatalogueHandler.cls`
- `force-app/main/default/classes/NexusCatalogueHandler.cls-meta.xml`
- `force-app/main/default/classes/NexusFoundationTest.cls`
- `force-app/main/default/classes/NexusFoundationTest.cls-meta.xml`
- `force-app/main/default/classes/NexusKeyService.cls`
- `force-app/main/default/classes/NexusKeyService.cls-meta.xml`
- `force-app/main/default/classes/NexusLibraryPrivacyService.cls`
- `force-app/main/default/classes/NexusLibraryPrivacyService.cls-meta.xml`
- `force-app/main/default/classes/NexusOwnershipService.cls`
- `force-app/main/default/classes/NexusOwnershipService.cls-meta.xml`
- `force-app/main/default/classes/NexusPersonalHandler.cls`
- `force-app/main/default/classes/NexusPersonalHandler.cls-meta.xml`
- `force-app/main/default/classes/NexusProfileService.cls`
- `force-app/main/default/classes/NexusProfileService.cls-meta.xml`
- `force-app/main/default/classes/NexusTestDataFactory.cls`
- `force-app/main/default/classes/NexusTestDataFactory.cls-meta.xml`
- `force-app/main/default/triggers/EntertainmentGenreTrigger.trigger`
- `force-app/main/default/triggers/EntertainmentGenreTrigger.trigger-meta.xml`
- `force-app/main/default/triggers/EntertainmentItemGenreTrigger.trigger`
- `force-app/main/default/triggers/EntertainmentItemGenreTrigger.trigger-meta.xml`
- `force-app/main/default/triggers/EntertainmentItemTrigger.trigger`
- `force-app/main/default/triggers/EntertainmentItemTrigger.trigger-meta.xml`
- `force-app/main/default/triggers/NexusProfileTrigger.trigger`
- `force-app/main/default/triggers/NexusProfileTrigger.trigger-meta.xml`
- `force-app/main/default/triggers/UserLibraryTrigger.trigger`
- `force-app/main/default/triggers/UserLibraryTrigger.trigger-meta.xml`
- `force-app/main/default/triggers/UserPreferenceTrigger.trigger`
- `force-app/main/default/triggers/UserPreferenceTrigger.trigger-meta.xml`
- `force-app/main/default/triggers/UserRatingTrigger.trigger`
- `force-app/main/default/triggers/UserRatingTrigger.trigger-meta.xml`
- `docs/PHASE_1F.md`

Modified relative to the checkpoint.

- `force-app/main/default/permissionsets/Nexus_User.permissionset-meta.xml`
- `docs/PROJECT_STATUS.md`
