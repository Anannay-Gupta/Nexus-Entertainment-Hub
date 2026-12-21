# Phase 2C authorized discovery and cache

Local source review checkpoint. [Plan](PHASE_2_PLAN.md) and [final contracts](PHASE_2A_CONTRACTS.md) sections 1, 2 and 4 govern this slice. No Salesforce validation, deployment or activation occurred.

## Calling contract

API_ManagementService.discover accepts a string map. Supply mode, category and a random 32–64 hex character submissionKey. For Search supply title. Optional year, minimumScore, genre, locale and cursor are validated. Browse omits title. All returns five independent groups. Continue a single category with its cursor and the same filters. Use a fresh submission key for a new action. The future client owns the 350 ms debounce and suppression of late responses.

Use details(itemRef, submissionKey) for one item and poll(receipt, renew) for previously admitted work. Only explicit renewal of a pending receipt updates its expiry and the submission binding. API_ManagementService returns typed allowlisted results. No client endpoint is exposed.

## Authorization and storage

NexusAccessService rechecks the active caller, direct active Nexus_User assignment and Nexus_Access for every resolve. API_CacheService enforces catalogue read access, rejects missing or ambiguous stewards and limits privileged operations to the following purposes.

- Read the worker assignment and steward-owned cache entries or root status by internal keys. No caller-selected record IDs, provider, raw SOQL or job controls.
- Write only private Other mappings under the steward in one all-or-none operation. Random item, cursor and receipt handles are fingerprinted. A submission binds the caller and grouped request signature to per-digest outcomes. Existing bindings lock for replay. A unique-key contention failure returns TEMPORARY_FAILURE without a send. Normal polls do not renew.
- Resolve a hidden catalogue key for a permitted detail fallback. Read display fields with user mode before returning a stale item. No provider identifiers, request rows or accounting counters are returned.

The durable cache works without Platform Cache. A shared digest partitions version, scope, provider, resource, operation, policy, filters, page, page size and ordering. Only a strict normalized projection with matching category, native-ID positions, age, count and size is accepted. Never persist raw provider responses. Cache hits can write caller bindings without charging quota.

## Boundaries before activation

The production route and filter review lists are empty. All five provider metadata records are disabled. Tests supply synthetic policies in memory. A permitted cache miss can join an existing pending root. With no eligible root it returns TEMPORARY_FAILURE or a permitted stale detail. Phase 2D must implement new waiting claims, capacity checks, contention recovery, reservation, publication and settlement. Until then a new miss cannot produce new work. Provider adapters and trusted projection writes are future work. No member-facing cache writer exists.

## Local verification

Seven API_DiscoveryTest methods cover authorization, disabled groups, input validation, normalized replay, key conflicts, handle isolation, expiry, size, malformed projections, TTL, forbidden storage, partial coverage, filter partitioning and pending joins with renewal. They use NexusTestDataFactory and synthetic data. They have not run in Salesforce.

Salesforce Code Analyzer PMD reported 39 findings across four classes, 27 moderate and 12 low. No high or critical PMD findings remained. Review complexity, class size, documentation, style and the runAs recommendation before release. Flow analysis was excluded because its Python dependency was unavailable. Checked API 65.0 class descriptors, disabled provider defaults, source boundaries and Git whitespace locally.

Next checkpoint requires separate authorization for Salesforce check-only compilation, API_DiscoveryTest, Phase 1 regressions and coverage. Verify real permissions, concurrent replay, revocation, transition to Ready, cursor continuation and stale catalogue fallback before enabling any path. No runtime security, concurrency or coverage claim is made.
