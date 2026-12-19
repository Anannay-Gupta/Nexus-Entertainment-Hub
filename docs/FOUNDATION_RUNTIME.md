# Foundation runtime report

NexusDev Developer Edition · 20 December 2026 · Salesforce API 65.0

## Outcome

All seven objects accepted valid records in a controlled test. The 56 checks with temporary field access passed. This result does not establish that the normal roles can perform those writes. Phase 2 has not started.

## Permanent assignments and baseline

The connected System Administrator had no Nexus sets initially. Nexus_User and Nexus_Admin were assigned and confirmed in a fresh session. Nexus_Moderator was not assigned.

With these assignments, direct API queries could not access the four User__c fields, six technical keys, personal notes, tags, public genre references or the rating moderation flag. Genre create, read, edit and deletion succeeded. A missing provider for an external genre ID was rejected. An item without a key failed validation and supplying the key directly failed field access. Profile and preference inserts without their user and key failed. Incomplete child records also returned validation errors. Negative tests additionally confirmed provider format, negative rating count, invalid progress, volume and percentage bounds and public favourite checks.

## Controlled record tests

The temporary permission set granted read and edit only on four user lookups and six key fields. The test supplied canonical keys explicitly. The REST tests used the connected account and synthetic records. They did not call external providers.

| Object | Observed behavior |
| --- | --- |
| Nexus_Profile__c | Active by default. Display name edit succeeded. Duplicate user and incorrect key rejected. |
| Entertainment_Item__c | All five categories saved with distinct resource types sharing a native ID. Alternate title edit persisted. Duplicate and case-altered keys rejected. |
| Entertainment_Genre__c | Valid genre saved and served as a junction parent. Baseline tests also confirmed read and edit. |
| Entertainment_Item_Genre__c | Matching categories linked. Duplicate pair, wrong key and mismatched categories rejected. |
| User_Library__c | Private defaults verified. One valid and one invalid status per category tested. Duplicate pair rejected. Manga chapters stayed unchanged after volume edits. Wrong unit and excess totals rejected. Public favourite required eligible settings. |
| User_Rating__c | Private default verified. Scores 1 and 10 accepted. Scores 0.9 and 10.1 rejected. Edit persisted and duplicate pair rejected. |
| User_Preference__c | Multiple categories accepted. Recommendations enabled by default and could be disabled. Duplicate user rejected. |

## Cleanup and next decisions

Two isolated baseline genres and 15 controlled records were created and deleted by their returned IDs. All seven objects had zero active records before and after the tests. Standard deletion was used without purging the recycle bin. The temporary assignment was revoked and its permission set deleted. A new session confirmed its absence and restored field restrictions.

1. Implement trusted user and key population before relying on normal creation for the six keyed objects. Retain protected field permissions.
2. Provide controlled owner-only access for notes and tags and validate public genre choices. Current direct access is blocked even for the owner.
3. Verify isolation with distinct, non-admin members before relying on the security design. The System Administrator had Modify All Data and all seven objects reported delete access. This session cannot establish member restrictions, cross-user sharing or enforcement on ownership transfers.
4. Duplicate tests were sequential. Concurrent writes, downstream effects of parent category changes and moderation behavior remain untested.
