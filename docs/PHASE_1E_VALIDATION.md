# Phase 1E foundation validation

**Phase 1E.1 resolved the metadata blocker.** Salesforce accepted the actual force-app/main/default source against NexusDev, API 65.0, job 0Afaj00000vsOm6CAE. Check-only was true. All 93 components passed with zero component errors and zero Apex tests. No deployment or assignments occurred.

The four User__c fields now use SetNull and required false. Their active ownership rules reject missing and mismatched users with a record-level message. No Nexus permission set grants direct access to these fields. Keep assignment in trusted server logic and test effective access before release. See [Data Model v1.2.1](Nexus_Data_Model_v1.2.1.md) §6.

## Original Phase 1E review

**Original source failed Salesforce validation.** Scope is SRS v1.4 §§4, 9–11 and 13, Data Model v1.2 §§4.1–4.7, 5–7 and the Phase 1D grants. Salesforce CLI targeted NexusDev (Developer Edition) at API 65.0 with check-only validation and RunLocalTests. No metadata was deployed. No permissions were assigned or business records created by this review.

## Inventory and local results

| Object | Fields | Active rules | Internal default | External default |
| --- | ---: | ---: | --- | --- |
| Entertainment_Item__c | 14 | 3 | Read | Private |
| Entertainment_Item_Genre__c | 3 | 2 | ControlledByParent | ControlledByParent |
| Entertainment_Genre__c | 3 | 1 | Read | Private |
| Nexus_Profile__c | 8 | 2 | Private | Private |
| User_Library__c | 16 | 9 | Private | Private |
| User_Preference__c | 5 | 2 | Private | Private |
| User_Rating__c | 8 | 3 | Private | Private |

All 93 source files parsed as Salesforce metadata. The seven objects, 57 fields and 22 rules were checked alongside three permission sets and four custom permissions. Read denotes Public Read Only. The source directory was used because manifest/package.xml declares API 65.0 but has no component members.

The field inventory matched the approved model, including the four required User lookups that Salesforce rejected. Checks covered names, types, lengths, precision, required and unique flags, external IDs, lookups, defaults and picklist values. All 153 locally simulated rule cases passed, including all five categories, blank totals, zero bounds, rating endpoints, mixed-case provider IDs and public favourite eligibility. The simulation uses canonical IDs and approximates formula functions. It cannot prove platform behavior.

## Blocking field definition

The original check (0Afaj00000vso8gCAA) returned 12 errors. Nexus_Profile__c, User_Library__c, User_Rating__c and User_Preference__c each define User__c with required true and Restrict. Salesforce disallows both Restrict and Cascade on User targets. Four fields failed and the owner rule and canonical key rule on each then failed to resolve User__c.

A temporary copy with only the delete constraint removed (0Afaj00000vssk9CAA) also failed. Salesforce requires Restrict or Cascade for a schema-required lookup. This combination cannot satisfy the current model literally.

## Tested correction for review

Temporary check 0Afaj00000vsRjzCAE succeeded with checkOnly true, 93 components, zero component errors and zero Apex tests. Only the temporary copy changed. In each affected object, set User__c to required false with deleteConstraint SetNull. Change Owner_Must_Match_User to `OR(ISBLANK(User__c), OwnerId <> User__c)`. This preserves the business requirement on validated saves while changing how requiredness is represented. Update the data dictionary if adopted.

Revisit field permissions before using this design. The four lookups become permissionable, but the current sets omit them as previously required fields. Prefer trusted population from the authorized subject and evaluate any necessary read access. Do not grant arbitrary user reassignment. Retest the real source after changes.

## Security and functional readiness

- Nexus_User has 33 explicit field grants, reads the three catalogue objects and can create, read and edit accessible personal records. Nexus_Admin adds 14 catalogue field grants and can delete junctions only. Nexus_Moderator adds a custom permission only. Neither supplemental set expands personal object access. All four custom permission mappings matched the design. No View All or Modify All grant was found.
- Six unique keys are protected from direct writes. Required key rules reject missing keys and no generator exists yet. Without trusted writes, members cannot create personal records and catalogue stewards cannot create keyed items or junctions through these sets. Keep keys protected.
- No direct grants exist for notes, tags, public genre IDs or the rating moderation flag. The owner-only access path and moderation operations remain unimplemented. Permission sets alone cannot verify isolation against other profiles, hierarchy access or manual shares.
- Updates to a parent category can leave existing library statuses and genre assignments inconsistent until those child records are saved. Exercise parent changes and dependent-record checks before release.
- Acceptance remains open for concurrent duplicate inserts, ownership transfers, cross-user reads through reports and APIs, owner-only reads, public projections, and bulk edits. Check-only validation does not exercise those scenarios. No Apex, trigger or LWC files were added.
