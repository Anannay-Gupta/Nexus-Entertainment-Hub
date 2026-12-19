# Security design

See [Data Model v1.2.1](Nexus_Data_Model_v1.2.1.md) §§7.2–7.3 and [SRS v1.4](Nexus_SRS_v1.4.md) §9. Public means authenticated Nexus members only.

## Ownership and internal OWD

Use OwnerId and the explicit business-user lookup together on user-owned records. On insert, reassignment and automated writes derive both from the authorized subject, never the running job user. Reject mismatches. A child inherits access from its master. Retain its actor or participant lookup for attribution and enforce action rights separately. Reports are restricted operational records with Reported_By__c for attribution.

| Object | Owner or parent | Internal OWD |
| --- | --- | --- |
| Nexus_Profile__c | User__c | Private |
| Entertainment_Item__c | Catalogue steward | Public Read Only |
| Entertainment_Genre__c | Catalogue steward | Public Read Only |
| Entertainment_Item_Genre__c | Item and genre | Controlled by Parent |
| User_Library__c | User__c | Private |
| User_Rating__c | User__c | Private |
| User_Preference__c | User__c | Private |
| User_Follow__c | Requester__c | Private |
| Activity__c | Actor__c | Private |
| Activity_Like__c | Activity | Controlled by Parent |
| Activity_Comment__c | Activity | Controlled by Parent |
| Collection__c | Created_By__c | Private |
| Collection_Item__c | Collection | Controlled by Parent |
| Shared_Watchlist__c | Created_By__c | Private |
| Watchlist_Participant__c | Shared watchlist | Controlled by Parent |
| Watchlist_Item__c | Shared watchlist | Controlled by Parent |
| Watchlist_Vote__c | Watchlist item | Controlled by Parent |
| Nexus_Notification__c | Recipient__c | Private |
| Content_Report__c | Moderation steward | Private |
| Moderation_Action__c | Moderator__c | Private |
| API_Cache__c | Integration steward | Private |
| API_Usage__c | Integration steward | Private |
| API_Request_Log__c | Integration steward | Private |
| Nexus_Analytics_Snapshot__c | User__c | Private |

## Authorization and permissions

NexusAccessService evaluates view and edit separately, checks accepted viewer-to-author follows, active watchlist membership, moderator authority and related-record visibility. Check active Nexus membership, object and field permissions, sharing and action scope on every path. Deny by default. Never infer authority from profile names or hardcoded IDs.

Use explicit sharing and user-mode operations where applicable. For cross-owner access, authorize the requested operation first, scope any necessary elevated query to the permitted records and fields, and return only allowlisted response DTOs. Use reason-specific Apex-managed shares on private watchlist parents for active participants, revoke on removal and recheck membership immediately. No direct social sharing of raw library or profile rows. Keep hierarchy grants off for sensitive user data where supported and audit broad access, reports, exports and APIs.

| Permission set | Custom permissions | Scope |
| --- | --- | --- |
| Nexus_User | Nexus_Access | Member actions within authorized records |
| Nexus_Moderator | Nexus_Moderate_Content | Supplement member access for reports, restrictions and audit |
| Nexus_Admin | Nexus_Manage_Configuration, Nexus_Manage_Catalogue | Supplement member access for settings and shared catalogue only |

Require Nexus_User for standard membership with Nexus_Access. Catalogue management requires Nexus_Admin and Nexus_Manage_Catalogue. Integration configuration requires Nexus_Admin and Nexus_Manage_Configuration. Moderation requires Nexus_Moderator and Nexus_Moderate_Content. Verify both the assigned permission set and matching custom permission on privileged paths. Administration alone grants no moderation or private-content access. Assign operational ownership to authorized role holders without hardcoded IDs or named administrators.

Nexus_Profile__c has Private OWD. Exclude inactive profiles from discovery. A controlled Apex response may contain only Nexus username, display name, biography, profile image, explicitly selected public genre labels, explicitly public favourite titles and accepted follower and following counts. Count each direction separately. Never return Salesforce login names, IDs, private preferences, private favourites or internal fields. Resolve public titles only while favourite, expressly opted in and Public. Do not infer public genres from preferences.

Public_Genres__c stores only explicitly selected Entertainment_Genre__c references. Validate type, existence and access on save and read, deduplicate and return labels only. Ignore stale references. Never infer public choices from library genres or private preferences. User_Library__c.Show_As_Public_Favourite__c is a Checkbox defaulting to false. Require this flag, Is_Favourite__c and Public visibility together. Opt-in never changes visibility or grants access to the library row, notes or tags.

Personal_Notes__c and Tags__c are owner-only at every visibility level. Select them only on an authenticated owner path. Shared library responses may include title, new status, approved progress and approved completion date. Exclude keys, personal fields and raw records from shared queries, activity text, notifications and exports. Check the source again on every read, including after an unfollow. Never rely on LWC hiding.

Keep provider, community and personal scores independent. Count one current Public score per user and title. Exclude Private, Followers, hidden, moderated and removed scores. Recalculate on edits, visibility changes, moderation, restoration and deletion. Suppress the community average below the configured eligible count. Set the minimum to three eligible Public scores in Nexus_Settings__mdt. Read it at runtime without hardcoding it in Apex.

Use Temporary Restriction on Moderation_Action__c. Require subject, type, start, expiry and responsible Moderator__c. On every create or edit, including automated paths, deny covered posting or commenting when any matching restriction has started, has not expired and is not revoked. Require revocation reason, moderator and time. Enforce hide and restore decisions on reads and aggregates. Reporters receive only their own submission status (Open, Reviewed or Resolved). Investigation notes, moderator identities and audit details remain restricted to authorized moderators.

## Phase 1D · Local foundation grants

Assign Nexus_User as the baseline. Add Nexus_Moderator or Nexus_Admin only for the corresponding duties. The following table shows grants from these files alone. Other assignments and record sharing still affect actual access.

| Object | Nexus_User | Additional Nexus_Admin grants | Additional Nexus_Moderator grants |
| --- | --- | --- | --- |
| Nexus_Profile__c | Create, read, edit | None | None |
| Entertainment_Item__c | Read | Create, edit | None |
| Entertainment_Genre__c | Read | Create, edit | None |
| Entertainment_Item_Genre__c | Read | Create, edit, delete | None |
| User_Library__c | Create, read, edit | None | None |
| User_Rating__c | Create, read, edit | None | None |
| User_Preference__c | Create, read, edit | None | None |

Catalogue stewards still need record-level edit access to the relevant parents. The junction is the only direct delete grant. Route personal removals through a future service to preserve history. Moderation authority alone grants no access to raw records. No set grants View All, Modify All, setup administration or unrestricted field access.

Required and master-detail fields are omitted from field permissions. All six technical keys, Public_Genres__c, Is_Hidden__c, Personal_Notes__c and Tags__c receive no direct field grants. The owner-only notes and tags path and validated public genre selection require a future authorized service. The keys must be populated by trusted logic before the existing validation rules can pass. Date_Added__c and Review_Last_Updated__c are read-only for members. The four foundation User__c lookups now use SetNull and are permissionable. No Nexus set grants direct read or edit access. Trusted logic must populate them and enforce ownership.

Before production use, test the combined profile, permission sets, manual shares, hierarchy grants and API/report access with separate users. Verify hierarchy-based access is disabled for private objects where supported. Keep raw personal records unshared. Verify user-level restrictions with direct API attempts as well as UI tests. Custom permissions require explicit enforcement by future code.

## Authorization sequence

1. Determine acting user from the server session. Check Nexus access, object permissions, field permissions and record sharing. Never trust a supplied owner ID or a hidden UI control.
2. For ordinary content reads, allow the owner, a Nexus member viewing Public content, or a viewer with an Accepted follow directed from viewer to owner for Followers content. Default new content to Private. Restrict administrative exceptions to explicitly authorized purposes.
3. For feeds, require an accepted follow even for public posts. There is no global feed. Check both activity and linked source visibility before returning text, counts, comments or links. A public profile gives no extra rights.
4. Recheck access on mutation and navigation. Validate notification and report target type against an allowlist and verify the record ID matches. Restrict moderation actions to authorized moderators and preserve audit history.
5. Reject self-follows and duplicate pending requests. Enforce the configurable rejection cooldown (48 hours initially) server-side. Retry eligibility can trigger an in-app notification. A reverse follow is independent.

## Required access tests

Use owner A, viewer B, unrelated member C and a moderator. Test direct record access and service responses as well as UI behavior.

- B follows A while pending, rejected, accepted and unfollowed. Only Accepted grants follower access. A following B alone never qualifies B.
- A changes a linked review to Private while its activity remains Public. B and C lose access to the review and revealing activity details.
- Remove B from a watchlist. A stale link must fail for both reading and voting. C cannot join by submitting a participant ID.
- Deny C access to another user's notifications, preferences and snapshots. Reject spoofed moderator actions and inaccessible fields. Verify a legitimate moderator action leaves an audit record.

Only active participants may Upvote or Downvote. Recheck membership on insert and edit. Upsert by unique Vote_Key__c (watchlist item and user) so changing a vote replaces the existing choice.
