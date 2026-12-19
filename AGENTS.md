# Nexus – EntertainmentHub

Work from the Salesforce DX project root in Codex desktop using PowerShell. The default package is `force-app`, with source under `force-app/main/default`. Keep the project and manifest API versions aligned (currently 65.0). No IDE extension is required.

## Before changing anything

1. Read [project status](docs/PROJECT_STATUS.md) and the relevant [phase](docs/DEVELOPMENT_PLAN.md). The current user request determines scope. A roadmap entry does not authorize implementation.
2. Consult [SRS v1.2](SRS.docx) for behavior and [Data Model v1.0](Nexus_Data_Model.docx) for schema and constraints. Preserve both originals in place. Flag conflicts with section references and defer only the affected decision.
3. Inspect existing work and preserve unrelated edits. Review the data model and [security design](docs/SECURITY_DESIGN.md) before production Apex or LWC work.
4. Treat `NexusDev` as the owner-reported Developer Org alias. Before authorized org operations, verify the intended target and specify it explicitly where supported. Never infer a target from saved authorizations. Do not initiate login or deploy without explicit permission for that action.

## Implementation rules

- Follow the [architecture](docs/ARCHITECTURE.md) and [development standards](docs/DEVELOPMENT_STANDARDS.md). Keep UI, authorization, domain rules, queries and provider calls separate.
- Enforce record access, CRUD and field permissions server-side. Default user content to Private. Check both activity and source record. Public means within Nexus.
- Keep triggers thin, bulkify Apex and bound queries. Enforce uniqueness and capacity under concurrent writes.
- Route all external calls through central Apex services. Use Named Credentials and External Credentials. Never put secrets in source, reports, logs or chat.
- Preserve all five categories, including distinct Anime and Manga. Keep personal, community and provider ratings separate.
- Test allowed and denied paths. Record checks actually run, unresolved decisions and next steps in project status. Update affected documentation with approved design changes.
