# Phase 2A.2 · NexusDev feasibility results

20 December 2026 · Developer Edition · temporary package API 65.0

**[Final design decision](PHASE_2A_CONTRACTS.md).** The API-only worker executed the event → Queueable → isolated persistence path. The measured delays support keeping interactive search independent of scheduled dispatch. This pilot does not certify a production integration, real provider latency, permanent object permissions or an SLA. Phase 2B remains paused.

## Identity and scope

The temporary user NxF627 Pilot (alias nxf627, ID 005aj00000jpzynAAA) used Minimum Access - API Only Integrations with Salesforce Integration and the Salesforce API Integration permission-set license. One unused seat and one unused entitlement were verified first. No fallback license was needed. The entitlement assignment was 2LAaj00000E7zptGAB. The sole direct permission set assignment was NxF627Worker (0Paaj00001Io7eXCAR). The only custom permission was NxF627Persist, an isolated stand-in for Nexus_Integration_Persist_Catalogue.

Neither the profile nor the assigned set granted View All Data, Modify All Data or Author Apex. No Nexus role, human catalogue permission, configuration or moderation permission was granted. The only custom object grants observed were temporary work read/edit and fixture item read/create/edit. Event access was read only. No credential or external endpoint was used. Scheduled dispatch was optional and unassigned. The pilot proves neither scheduled execution nor Named Credential access.

## Runtime evidence

- A member-authorized administrator submitted synthetic work. The harness required the existing human manager check to drive tests. Ordinary member submission was not exposed. Each request used a unique claim and one reserved unit on a private row owned by the worker. It published an after-commit event with a random reference only. The subscriber checked the dedicated grant and direct assignment, locked the matching row, checked the running user against its owner, initiator assignment, lease, state, hold and job binding, and enqueued a Database.AllowsCallouts Queueable. Subscriber batch size was one.
- Subscriber actor and Queueable runner both matched **005aj00000jpzynAAA** on all eight completed work items. AsyncApexJob also recorded this identity. Nine live jobs ran, eight completed and one deliberately failed before simulated delivery. Live jobs processed deterministic local fixtures. HTTP behavior was tested separately with HttpCalloutMock in Salesforce Apex tests. No network call to a provider occurred.
- P999 was rolled back after submission. No work row remained and subscriber position stayed at 1412940 during the observation window. Committed requests reached the subscriber with a durable hold. P001 was published twice and replayed again after settlement. It retained one job, one charge and two rejections. An unknown reference created no extra job. P006 expired and released its unit without dispatch.
- Six parallel Salesforce requests for P010 returned successfully in an 869 ms client window. The unique claim produced one work row, one job and one charge. Six parallel Salesforce transactions using FOR UPDATE on P009 finished in a 940 ms client window. One consumed the unit and five recorded a rejection. These are separate claim and settlement races, not a demonstration of every multi-counter budget race or measured lock wait.
- P007 job 707aj00001biq2dAAA failed deliberately. It retained one hold and zero charges. An explicit recovery action checked the failed job before rebinding. P008 had a reservation but no notification. Re-notification recovered it. Both settled once with zero outstanding holds. This recovery was manually invoked for known unsent work. Unknown delivery reconciliation and automated sweeping remain unverified.
- The dedicated worker used user-mode insert and update on a private catalogue substitute. A trigger rejected direct worker and human writes outside the scoped operation. The human administrator retained the existing human manager check. The worker failed that check and a direct real catalogue insert failed. No permanent catalogue grant was needed. Apex tests denied worker reads of profile, library, preferences and ratings. A test-only standard member with Nexus_User could not read pilot work or create fixture items. No live non-admin member session was used.

## Timing observations

Milliseconds measured by the Apex harness. The first interval begins at the request timestamp immediately before work insertion and publication. It includes transaction overhead. The enqueue interval ends just after enqueue returns. The last timestamp precedes the final settlement DML. These are application timing boundaries, not exact event bus, commit or client-render timestamps.

| Request | Request to subscriber | Subscriber to enqueue | Queue wait | Queueable start to settlement marker | Overall |
| --- | ---: | ---: | ---: | ---: | ---: |
| P001 | 1459 | 155 | 10669 | 368 | 12651 |
| P002 | 928 | 139 | 2694 | 554 | 4315 |
| P003 | 1840 | 140 | 2199 | 335 | 4514 |
| P004 | 1275 | 167 | 6929 | 259 | 8630 |
| P005 | 1535 | 136 | 7048 | 407 | 9126 |
| P010 concurrent claim | 1434 | 11074 | 9121 | 230 | 21859 |
| P007 recovered failure | 27101 | 142 | 3146 | 385 | 30774 |
| P008 recovered abandonment | 27364 | 95 | 17314 | 222 | 44995 |

Six first-pass completions including P010 ranged from 4.315 to 21.859 seconds. Median overall was 8.878 seconds. Nearest-rank p95 was 21.859 seconds, the maximum of only six observations. The two recovery totals include operator delay. The 11.074-second subscriber interval warrants retesting under load. Its cause was not established. No 90-second guarantee follows.

## Apex validation

Final check-only deployment 0Afaj00000vwIADCA2 passed ten tests with zero failures. The last two additional tests were validation-only. The eight deployed tests had already passed validation. Test cases covered HTTP 200, HTTP 401 without retry, initial HTTP 503 returning to retryable state, third HTTP 503 stopping at the cap, access controls, unknown event reference, expired reservation, duplicate subscriber delivery, two Queueables against one bound job and test-member isolation. Mock tests additionally replayed dispatch and settlement and checked callout counts. The first and third attempts used separate seeded states. The full timed backoff chain was not run.

Early check-only failures exposed permission visibility during initial deployment, DML preceding a mocked callout, and an incompatible combined Queueable/Schedulable class. Staging grants separately and using committed test setup resolved the first two. Keep scheduling in a separate class if later required. A member-isolation test originally attempted to read the hidden row as the member. The corrected test verifies zero visible rows and checks the unchanged result as the fixture owner.

## Exact temporary inventory

- Private NxF627Work__c with Claim, Ref, Expiry, State, Scenario, Actor, Runner, Job, Held, Used, Attempts, Rejects, Pub, Sub, Enq, Start and End custom fields. Ten live rows P001–P010.
- Private NxF627Item__c with Value__c. Eight live rows P001–P005, P007, P008 and P010.
- NxF627Wake__e with Ref__c, NxF627Listen trigger and NxF627Config subscriber configuration 3JKaj000007W0FNGA0. NxF627Guard trigger on the item substitute.
- NxF627Pilot, NxF627Test, NxF627Worker and NxF627Persist. Worker and grant identifiers appear above. Temporary deploy jobs 0Afaj00000vvrYGCAY, 0Afaj00000vvzkJCAQ and 0Afaj00000vwHR3CAM. The last revision added administrator-only timing inspection without granting field access.

## Cleanup and verification

Removed the subscriber configuration, deleted ten work and eight item records and checked that both queries returned zero active records. Removed both grants and deactivated the worker. Cleanup validation 0Afaj00000vwIRxCAM passed 14 remaining Apex tests. Quick deployment 0Afaj00000vvZBXCA2 removed the nine named metadata components and their child fields. No purge was requested.

Post-cleanup inventories found no active pilot components, subscriber configuration, direct worker assignments, permission-set license assignments or permanent Phase 2 API objects. The inactive user remains as Salesforce history. Usage returned to zero for both integration entitlements. All 32 tracked Phase 1 parent component IDs and modification timestamps matched preflight (11 classes, seven triggers, seven objects, three sets and four custom permissions). The 136 local source files retained the same combined SHA-256 digest, fb61a9cea8ee493c99ce0fa73331428e73b5eb71c14c1faeefcf20cc7cc13f19. The org comparison used metadata inventory rather than a byte-level retrieval of every field.

## Before Phase 2B

Review the observed queue delays, especially the P010 outlier. Decide how the UI will present permitted immediate local results and pending groups. Carry forward atomic claim and job binding, test shared multi-counter contention and revocation, and reconcile uncertain outcomes before enabling real calls. The pilot's worker-owned editable fixture is not sufficient proof of immutable authorization inputs for production. Restrict durable request and quota fields against direct worker API mutation. Prove the real member submission and dedicated persistence boundary when permanent schema work is authorized. Verify scheduling separately if required. Defer owner-managed principal validation to an explicitly authorized credential stage. No credential is needed for this report.
