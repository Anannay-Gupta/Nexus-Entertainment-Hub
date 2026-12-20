# Development plan

The [SRS](Nexus_SRS_v1.4.md) §§4–15 defines behavior and review expectations. The [Data Model](Nexus_Data_Model_v1.2.1.md) §§4–10 defines the schema and implementation order. Phase 0 precedes the five build phases. Each phase depends on the preceding exit criteria unless a narrower dependency is documented and reviewed.

## 0 · Prepare and review

This documentation establishes the [architecture](ARCHITECTURE.md), [access model](SECURITY_DESIGN.md), [standards](DEVELOPMENT_STANDARDS.md) and [status](PROJECT_STATUS.md). No build or deployment is included.

Review the [decision register](ARCHITECTURE_REVIEW.md) first. Before implementation, review the relationship map and field dictionary in Data Model §§4–6 against the SRS. Confirm field lengths, required values, category statuses, unique keys, ownership and deletion behavior. Resolve the open access decisions in the security design. Review service boundaries, component hierarchy, callout sequencing, asynchronous jobs and test strategy. Record decisions and remaining risks in project status.

**Exit criteria** — The owner has reviewed the model and security design, and the first implementation scope is agreed. Document creation alone does not complete this review.

## 1 · Establish the data foundation

Cover Data Model §§4.1–4.7. Start with profiles, catalogue and genres, then the genre junction, library, ratings and preferences. Define permissions and sharing alongside each object.

**Acceptance** — A second user cannot retrieve private notes. Duplicate catalogue keys and duplicate user/title pairs are rejected or resolved to the existing row. Invalid progress, category statuses and ratings fail. All five categories pass valid examples.

## 2 · Connect discovery providers

Follow the [subphase plan](PHASE_2_PLAN.md) and [final integration contracts](PHASE_2A_CONTRACTS.md). The [temporary pilot](PHASE_2A2_RESULTS.md) verified the worker handoff. [Phase 2B](PHASE_2B.md) covers local metadata only. Validate remaining controls under §8 before enabling their respective paths.

Cover SRS §§4.1, 5–6 and Data Model §§4.21–4.23. Establish usage counters, diagnostics and cache before enabling adapters. Review provider terms individually. Start with mocked search and details, then normalize permitted results into the catalogue.

**Acceptance** — A cache hit costs no external quota. Concurrent identical misses produce one request. Exhausted budgets prevent calls. Timeout, HTTP 429 and outage tests show recoverable errors without exposing credentials. Keep AniList disabled pending permission.

## 3 · Deliver personal features

Bring private Activity history into scope before tracking writes start. Phase 4 adds social projections. Enforce restrictions before enabling public posting or comments and complete the moderation workflow before release.

Cover SRS §§4.2–4.3, 4.7 and 4.14. Build library progress, favourites, manual ratings and reviews, collections and the monthly global release calendar. Use catalogue dates for premieres, not episode schedules.

**Acceptance** — Editing a review updates one record without changing provider scores. Completing an item never generates a rating. Private collections stay private. Calendar tests cover month boundaries and separate Anime and Manga filters.

## 4 · Deliver social features

Cover SRS §§4.4–4.6, 4.8 and 4.12. Implement profiles, directed follow approval, cooldowns, in-app notifications, filtered feed, likes, comments and shared watchlists. Reuse the visibility rules from Phase 1.

**Acceptance** — Rejection blocks early retries. Unfollowing revokes follower access. A private source cannot leak through a feed entry. Two competing additions cannot exceed five participants including the creator. A changed vote replaces the previous vote.

## 5 · Complete analytics, moderation and release checks

Cover SRS §§4.9–4.11 and 4.13. Add preference and similarity recommendations, live metrics, daily snapshots, queued manual refresh, Nexus Wrapped, reporting and audited moderation. Run the full security and governor-limit regression suite.

**Acceptance** — A repeated daily run produces one snapshot per user and date. Annual totals reconcile with test fixtures. Unauthorized users cannot moderate content or access another user's snapshots.

## Release planning

For a future authorized release, inventory dependencies and target settings, prepare a validation manifest and rollback plan, and review test results. Sequence schema and access controls before dependent services and UI. Verify credentials are configured by an authorized operator before enabling provider jobs. After separately approved deployment, smoke-test with distinct users and inspect sanitized job outcomes. Stop on access regressions and apply the reviewed rollback plan.
