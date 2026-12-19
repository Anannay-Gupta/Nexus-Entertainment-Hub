# Development standards

Apply these conventions to future approved work. See [project rules](../AGENTS.md), [architecture](ARCHITECTURE.md) and [security design](SECURITY_DESIGN.md).

## Source and naming

- Use Salesforce DX source format under `force-app/main/default`. Match the [Data Model](Nexus_Data_Model_v1.2.1.md) API names exactly. Preserve proposed service names from SRS §7.3.
- For new names use PascalCase Apex classes, lowerCamelCase methods and LWC bundles, and descriptive test class names ending in Test. Keep one responsibility per module.
- Keep feature limits, category rules and provider routing in Custom Metadata. Reference Named Credentials and External Credentials for authentication. Exclude secrets, local authorization state and raw provider responses from version control.

## Apex and data integrity

- Use explicit sharing declarations, user-mode operations where applicable and CRUD/FLS checks. Document any privileged path and test its authorization separately.
- Delegate trigger logic to bulk handlers. Collect IDs in sets, query once per operation and write collections outside loops. Select only required fields and paginate feeds and searches using a stable order.
- Normalize composite keys consistently before writes. Enforce unique provider plus resource type plus native provider ID, user plus item for each library and rating, ordered follow pair, and participant plus watchlist item for votes. Preserve direction for follows. Test duplicate retries and competing inserts.
- Validate ratings from 1 to 10 and nonnegative progress bounded by known totals. Check status against category. Keep reviews optional and user-authored.
- Lock the watchlist parent before counting participants and inserting membership. Include the creator in the limit of five. Update existing votes rather than appending duplicates.

## UI and tests

- Keep business decisions in Apex. Give each LWC explicit loading, empty, success and recoverable error states. Clear stale content after permission changes. Never call providers directly from the browser.
- Use isolated fixtures and mocked callouts. Cover single and bulk operations, denied access, boundary values, retries, asynchronous completion and partial failures. Check query and DML growth with increasing input size.
- Exercise LWC behavior with mocked service outcomes. Verify concurrency in an authorized test environment where unit tests cannot reproduce competing transactions.
- For each change report scope, checks run, results and untested risks. Review the diff for unintended metadata and sensitive values. Never count a planned test as passed.

Personal_Notes__c and Tags__c are owner-only at every visibility level. Select them only on an authenticated owner path. Shared library responses may include title, new status, approved progress and approved completion date. Exclude keys, personal fields and raw records from shared queries, activity text, notifications and exports. Check the source again on every read, including after an unfollow. Never rely on LWC hiding.

Enforce one profile and one preference per user with a server-managed User_Key__c on each, Text(18), Unique and External ID. Use the canonical Salesforce User ID and block manual edits.
