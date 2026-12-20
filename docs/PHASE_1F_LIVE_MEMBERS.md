# Phase 1F live member verification

NexusDev Developer Edition, Salesforce API 65.0. Real CLI OAuth sessions were checked against the org and the expected Salesforce user IDs. The administrator verified assignments, ownership and record counts independently. No administrator impersonation or test-context runAs was used for the member requests.

## Identities and privileges

| Role | Salesforce user | User ID | Profile | Nexus assignments during testing |
| --- | --- | --- | --- | --- |
| A | Nexus Test Member A | 005aj00000joQBuAAM | Minimum Access - Salesforce | Nexus_User, Nexus_E2E_1F |
| B | Nexus Test Member B | 005aj00000joQBvAAM | Minimum Access - Salesforce | Nexus_User, Nexus_E2E_1F |
| Administrative verification | Anannay Gupta | 005aj00000jnvRSAAY | System Administrator | Nexus_User, Nexus_Admin |

Both members had only their profile-backed access and the two listed sets. Neither had View All Data or Modify All Data. The temporary set contained API Enabled, Run Reports and access to NexusMemberProbe. It had no field grants. The probe accepted only the two test identities and delegated to the existing owner-checked Apex service. No direct access to protected fields was granted. No Nexus_Moderator assignment was made.

## Evidence

The administrator created a synthetic movie, genre and junction. A and B each used the direct Salesforce API to create a profile, library entry, rating and preference. Both used the same movie. Requests omitted OwnerId, User__c and all generated keys. All 11 inserts succeeded. The administrator matched the eight personal record IDs and owners against both sessions.

| Test | A | B |
| --- | --- | --- |
| Personal records visible through SOQL | Own four only | Own four only |
| Catalogue reads and attempted title edit | Three reads, edit denied | Three reads, edit denied |
| Duplicate profile, library, rating and preference | All four DUPLICATE_VALUE | All four DUPLICATE_VALUE |
| Create with other member's OwnerId | Four validation denials | Four validation denials |
| Create with forged User__c | Four INVALID_FIELD | Four INVALID_FIELD |
| Transfer own library entry to other member | Validation denied | Validation denied |
| Edit foreign profile, library, rating and preference | Four access denials | Four access denials |
| Edit six technical keys | Six INVALID_FIELD | Six INVALID_FIELD |
| Save and read own notes and tags through service | Exact match | Exact match |
| Read or overwrite foreign notes through service | HTTP 403 both ways | HTTP 403 both ways |
| Query notes or tags as raw fields | INVALID_FIELD | INVALID_FIELD |
| All-records lists | Seven expected rows across seven views | Seven expected rows across seven views |
| Unsaved all-records reports | Expected rows across seven objects | Expected rows across seven objects |

All six canonical key rules and four ownership rules were confirmed active. Successful inserts without keys, concurrent existence of both members' title records and sequential duplicate rejection establish functional generation and uniqueness. We did not extract protected key values or run a concurrent-write race.

Both CLI sessions were explicitly logged out, separately reauthorized in the browser and checked against the same user IDs. Both retained the expected seven-object visibility, owner notes and tags, cross-user denial, protected library key denial, foreign rating edit denial and library report/list isolation. This tested fresh OAuth sessions, not browser-cookie expiration.

Both members then opted their synthetic favourites into Public visibility. Their own private details remained available. Foreign notes still returned HTTP 403, foreign raw library retrieval returned NOT_FOUND and each list and report still showed only its owner's library row.

## Test surfaces and limitations

Tests used the direct REST, Apex REST, list-view results and Analytics report query APIs. No UI was implemented. The baseline had reporting disabled, no saved views and no REST adapter for the notes service. Temporary enablement was required. The junction was verified using the child name in the item-to-genre relationship report because a standalone report type was unavailable. The original all-records views were tested under both sessions. Replacement views were verified by metadata inventory after deactivation.

## Cleanup and persistent changes

- Temporary setup job 0Afaj00000vt6TlCAI. Deleted the 11 exact synthetic records in dependency order. Verified zero active rows on all seven objects. No recycle-bin purge or historical evidence deletion.
- Logged both members out of CLI, removed both sets from each, and confirmed both users inactive. Their profile-backed entries remain. The administrator was unchanged.
- Salesforce rejected deletion of the last filter on each object in job 0Afaj00000vw0lBCAQ. Separate job 0Afaj00000vvbWjCAI restored reporting to disabled on all seven objects and removed the temporary notes probe and permission set. Confirmed absence and original sharing defaults.
- With approval, job 0Afaj00000vw1ZBCAY deployed seven name-only All views and removed seven temporary views. Verified exactly one All view per object. Local source is under force-app/main/default/objects/<object>/listViews/All.listView-meta.xml. Views respect existing sharing and introduce no new privileges.

No cross-member exposure was observed in the tested paths. Phase 2 remains paused.
