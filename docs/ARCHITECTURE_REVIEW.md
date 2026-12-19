# Architecture review and decision register

[Data Model v1.2.1](Nexus_Data_Model_v1.2.1.md) and [SRS v1.4](Nexus_SRS_v1.4.md) are review editions. The root Word files remain the original baseline. This review affects documentation only. It adds no objects to the 24-object inventory.

## Traceability

| Gap | Resolution | Model § | SRS § |
| --- | --- | --- | --- |
| GAP-01 | Ownership aligned on all writes | 7.2 | 9.2 |
| GAP-02 | Hybrid authorization and scoped sharing | 7.3 | 7.3, 9.5 |
| GAP-03 | Private profile OWD | 7.2–3 | 9.3 |
| GAP-04 | Resource-aware provider keys | 4.2, 6 | 4.1 |
| GAP-05 | Canonical user keys | 4.1, 4.7 | 8.2 |
| GAP-06 | Owner-only notes and tags | 4.5, 7.3 | 4.2 |
| GAP-07 | Structured private events | 4.9, 9.1 | 4.2 |
| GAP-08 | Independent volumes and chapters | 4.5 | 4.2 |
| GAP-09 | Eligible public scores only | 4.6, 7.3 | 4.3 |
| GAP-10 | Explicit profile selections | 4.1, 4.5 | 4.4 |
| GAP-11 | Global budgets and recovery | 4.22–23, 8.1 | 6.2, 6.6 |
| GAP-12 | Cumulative totals and dated history | 4.24, 9.1 | 4.10–11 |
| GAP-13 | Restrictions and reporter status | 4.19–20, 7.3 | 4.13, 9.2 |

## Reconciliation of previous editions

The earlier model used Public_Favourite__c while the SRS described an opt-in without a field name. Use Show_As_Public_Favourite__c exclusively. The model offered four vote values while the SRS only specified voting. Both now require Upvote or Downvote. The former snapshot dictionary left period versus cumulative counts open. The SRS and model now separate lifetime distinct titles from dated repeat events.

Both prior editions used example quotas, fixed Kitsu pacing and ambiguous retry charges. The approved limits and per-attempt accounting replace these assumptions. Kitsu pacing remains configurable without a fixed numeric target.

## Integration readiness

Before activation, validate provider permissions, attribution, artwork and retention terms. Test stale jobs and ambiguous network outcomes, confirm provider reset boundaries and tune circuit thresholds and Kitsu pacing using live evidence. Analytics timezone does not establish provider billing windows. These are implementation checks, not authorization to begin development.

## Acceptance checks planned

Verify the same native ID in different resource types stays distinct. Race two profile inserts for one user. Reject spoofed OwnerId and User_Key__c on job and interactive writes.

Inspect DTOs, direct queries and reports as another member. A public completion must never reveal notes or tags. Deactivate a profile, revoke a follow and remove a watchlist participant, then retry stale links.

Change only manga volumes and verify chapter totals. Replay a daily job without duplicate snapshots. Remove a public rating at the threshold and verify immediate suppression.

Race identical misses across providers and users. Verify global user budgets, free cache hits, one send per identical request, bounded retries and safe recovery before and after dispatch.

Test restriction start, expiry, overlap and revocation on edits and creates. Verify the reporter cannot see the moderator or investigation details.

## Final decision traceability

| Decision | Approved behavior | Model § | SRS § |
| --- | --- | --- | --- |
| 01 | Validated public genre selections | 4.1, 7.3 | 4.4 |
| 02 | Explicit favourite checkbox | 4.5, 7.3 | 4.4 |
| 03 | Public scores only, minimum three | 7.3, App A | 4.3 |
| 04 | Retained private transitions | 4.9, 9.1 | 4.2, 4.10 |
| 05 | Asia/Kolkata reporting | 9.1 | 4.10 |
| 06 | Unique titles and separate repeats | 4.24, 9.1 | 4.10–11 |
| 07 | Active member Upvote or Downvote | 4.17 | 4.8 |
| 08 | Provider evidence vs internal controls | 8 | 6.2–3 |
| 09 | Shared user budgets | 4.22, 8 | 6.2 |
| 10 | Five-minute leases, two retries | 4.23, 8.1 | 6.6 |
| 11 | Role and permission checks | 7.3 | 9.5 |

## Verification scenarios

At two eligible scores suppress the average. At three show it. Hide one score and suppress it again. Opt a private favourite into display and confirm it stays absent. Reject invalid genre IDs.

Complete a title, remove it, add it again and complete it again across a Kolkata year boundary. Expect one lifetime title, two dated events and no automatic posts. Change an Upvote to Downvote and confirm one row. Reject edits after membership ends.

Test a cache hit, simultaneous misses, unused expiry at five minutes and a worker failure after dispatch. For an interactive send and two transient retries expect one user unit and three provider units. A permanent failure stops after one attempt. Block configuration changes when either required grant is missing.
