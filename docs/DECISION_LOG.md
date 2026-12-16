# Project Decision Log — IF-CMMS

This file is the durable record of decisions that affect product scope, architecture, safety, standards, data, or release policy. New decisions must be appended; do not silently rewrite history.

## Decision record format

- ID
- Date
- Status: Proposed / Accepted / Superseded / Rejected
- Context
- Decision
- Consequences and risks
- Evidence and review date

---

## D-001 — Project independence

- **Date:** 2026-12-14
- **Status:** Accepted
- **Context:** The product discussed in this project is not the existing DABERIA application.
- **Decision:** Create and maintain a completely independent repository named `davoodb1371/industrial-facilities-cmms`. No source code, backend, database schema, branding, or configuration is imported from DABERIA or `DABERIA-Mobile-Connect`.
- **Consequences:** Separate repository, roadmap, architecture, release identity, tests, and product documentation.
- **Review:** Only revisit if the product owner explicitly requests a documented integration.

## D-002 — Public repository without an automatic open-source grant

- **Date:** 2026-12-14
- **Status:** Accepted
- **Context:** Public visibility makes review and CI artifacts accessible, but the product is intended for commercial sale.
- **Decision:** Keep the repository Public. Do not add a license file until the owner chooses a licensing and commercial distribution policy.
- **Consequences:** Public repository visibility does not grant reuse or redistribution permission. No credentials, real customer data, private certificates, signing keys, or sensitive facility documents may be committed.
- **Review:** Before first external contribution or commercial release.

## D-003 — Android and Windows are first-class clients

- **Date:** 2026-12-14
- **Status:** Accepted
- **Context:** Both mobile field operations and desktop planning/reporting are required product outcomes.
- **Decision:** Android and Windows Desktop must be supported as first-class deliverables. Core business rules, permissions, history, and data contracts must remain consistent.
- **Consequences:** A capability parity matrix and platform-specific acceptance tests are required. The user experience may differ by device and persona.
- **Review:** At MVP architecture gate.

## D-004 — Global capability benchmark

- **Date:** 2026-12-14
- **Status:** Accepted
- **Context:** The product must be informed by established CMMS/EAM capabilities worldwide.
- **Decision:** Maintain a live benchmark of global products and official references. Translate requirements independently; do not copy proprietary code, protected text, trademarks, or distinctive UI.
- **Consequences:** Product requirements must cite benchmark source and explain our independent implementation and acceptance test.
- **Review:** At least each major release.

## D-005 — Evidence-based maintenance plans

- **Date:** 2026-12-14
- **Status:** Accepted
- **Context:** Maintenance intervals and acceptance limits vary by equipment model, OEM instructions, service conditions, criticality, and applicable requirements.
- **Decision:** Generic daily/weekly/monthly/seasonal/semiannual/annual/overhaul schedules are templates only. Each enabled Job Plan must record its technical source, revision, owner/approver, trigger, work method, competency, and acceptance criteria.
- **Consequences:** No universal maintenance interval will be hard-coded as a legal or technical requirement.
- **Review:** During every family-library approval.

## D-006 — Proposed cross-platform technology baseline

- **Date:** 2026-12-14
- **Status:** Proposed pending proof of concept
- **Context:** The product must deliver Android and Windows clients, central APIs, offline work, controlled sync, and commercial distribution.
- **Decision:** Evaluate Flutter 3.50 for client applications, ASP.NET Core on .NET 10 LTS for backend APIs, and PostgreSQL 18 for the central database. SQLite is the local-store candidate.
- **Consequences:** Before acceptance, test printer integration, Persian PDF/RTL, Windows packaging, Android camera/QR, local encryption, offline conflict handling, API contracts, and deployment.
- **Review:** Before committing the main application scaffold.

## D-007 — Modular monolith first

- **Date:** 2026-12-14
- **Status:** Accepted as an architectural principle
- **Context:** Early microservices would increase deployment and support complexity before scale and boundaries are understood.
- **Decision:** Begin with a modular monolith and explicit domain boundaries. Extract services only when measurable scale, team ownership, or operational requirements justify it.
- **Consequences:** Domain boundaries, APIs, migrations, and module ownership must be documented and tested.
- **Review:** Architecture reviews at each major phase.

## D-008 — Audit and document integrity

- **Date:** 2026-12-14
- **Status:** Accepted as a product requirement
- **Context:** Maintenance evidence and signed reports may be used in audits, safety reviews, or contractual disputes.
- **Decision:** Approved records must not be silently overwritten or deleted. Corrections create linked amendments/events with actor, timestamp, reason, and approval. Final document versions carry identifiers and integrity hashes.
- **Consequences:** Append-oriented audit history, controlled access, retention, export, backup, and restoration tests are required. Legal suitability of electronic signatures must be separately reviewed.
- **Review:** Before approval workflow and document generation are released.

## D-009 — Offline-first field work

- **Date:** 2026-12-14
- **Status:** Accepted as a product requirement
- **Context:** Industrial areas may have weak or no network access.
- **Decision:** Critical field workflows must run offline from a deliberately scoped local cache and synchronize safely later.
- **Consequences:** Outbox/inbox, idempotency keys, version checks, conflict workflows, secure local storage, and visible sync state are required.
- **Review:** During mobile architecture proof of concept.

## D-010 — No claim of ISO certification or legal compliance by software alone

- **Date:** 2026-12-14
- **Status:** Accepted
- **Context:** Software forms and features cannot certify a customer’s management system or replace a competent inspection authority.
- **Decision:** The product may support evidence collection, document control, approvals, audit trails, and requirement mapping. Claims of certification or regulatory compliance require the customer’s processes and appropriate external/competent assessment.
- **Consequences:** Marketing, forms, and documentation must use precise language.
- **Review:** Before public beta and marketing release.

## D-011 — PostgreSQL-backed asset registry and dynamic equipment specifications

- **Date:** 2026-12-14
- **Status:** Accepted for the first asset-registry implementation
- **Context:** The product must support new equipment families and equipment-specific technical fields without changing application code, while isolating each customer's records.
- **Decision:** Implement a tenant-scoped asset registry using PostgreSQL, EF Core 10.0.16, and Npgsql EF provider 10.0.4. Separate Site, Functional Location, Asset Family, Asset Type, and physical Asset. Asset Type owns a versionable JSON specification schema; Asset stores validated values. Use composite tenant/site foreign keys, server-side tenant claims, append-only audit events, and optimistic version checks.
- **Consequences:** Schema migrations, PostgreSQL integration tests, JWT/OIDC issuer configuration, dynamic field validation, and migration review are required. The initial specification DSL is deliberately smaller than full JSON Schema and will evolve with backward-compatibility rules.
- **Evidence:** NuGet compatibility metadata and docs/ASSET_REGISTRY_SPEC_FA.md.
- **Review:** Before merging the asset-registry feature and before the next migration.

## D-012 — Pin patched Microsoft.Bcl.Cryptography dependency

- **Date:** 2026-12-14
- **Status:** Accepted; CI verification pending
- **Context:** Product CI run 14 blocked .NET restore because NuGet Audit found Microsoft.Bcl.Cryptography 10.0.2 (GHSA-jhxf-6qff-p2jg, high severity) as a transitive dependency.
- **Decision:** Pin Microsoft.Bcl.Cryptography 10.0.16 directly in the API project. The official advisory identifies 10.0.16 as patched for the affected 10.0.x line.
- **Consequences:** Restore must be rerun and dependency audit must pass. Do not suppress NU1903 or disable NuGet Audit. Review transitive dependencies whenever the .NET runtime or auth packages are upgraded.
- **Evidence:** https://github.com/advisories/GHSA-jhxf-6qff-p2jg and https://www.nuget.org/packages/Microsoft.Bcl.Cryptography
- **Review:** After Product CI on the updated asset-registry branch.

## D-013 — Align Entity Framework Core patch versions

- **Date:** 2026-12-14
- **Status:** Accepted; CI verification pending
- **Context:** The first PostgreSQL integration-test build reported an assembly reference conflict between Microsoft.EntityFrameworkCore.Relational 10.0.15 and 10.0.16. The test authentication handler also exposed a compiler warning/error because its `Scheme` constant hid a base-class member.
- **Decision:** Pin Microsoft.EntityFrameworkCore, Microsoft.EntityFrameworkCore.Relational, and Microsoft.EntityFrameworkCore.Design to 10.0.16 across API and test projects. Rename the test scheme constant to `SchemeName` and import ILoggerFactory explicitly.
- **Consequences:** All EF Core assemblies use the same servicing patch; future package updates must be applied consistently and verified by integration CI.
- **Review:** After Product CI confirms restore, build, migration, and PostgreSQL integration tests.

## D-014 — Validate the first asset-registry slice with PostgreSQL integration tests

- **Date:** 2026-12-14
- **Status:** Accepted for the current PR; production readiness remains out of scope
- **Context:** The first asset-registry implementation needed evidence beyond compilation and smoke tests.
- **Decision:** Add integration tests for site and functional-location hierarchy, tenant visibility, AssetViewer write prohibition, duplicate family codes, invalid and undefined dynamic specification values, and audit details after asset update.
- **Evidence:** Product CI run 21 passed all five jobs; 12 API tests passed against PostgreSQL 18 with zero skipped. Run: https://github.com/davoodb1371/industrial-facilities-cmms/actions/runs/49233158708
- **Consequences:** Preserve PostgreSQL integration testing as a required CI gate for future schema and asset-registry changes.
- **Review:** When authentication issuance and the Flutter UI integration are implemented.

## D-015 — Tenant-scoped membership is the authorization source of truth

- **Date:** 2026-12-14
- **Status:** Accepted for the API authorization model
- **Context:** A user can work for multiple factories/tenants and have different permissions in each. Role claims in a long-lived token can be stale after a role change or membership revocation.
- **Decision:** Store one TenantMembership per TenantId/UserId pair and one or more TenantMembershipRole rows per membership. AssetRead/AssetWrite authorization queries the active membership and allowed roles in PostgreSQL on each request. Token role claims are not the authorization source of truth.
- **Consequences:** Membership revocation and role changes take effect on the next API request. Identity provisioning must create memberships through a trusted workflow; client-supplied tenant/user/role fields are never trusted.
- **Review:** After the OIDC issuer and tenant membership administration workflow are implemented.

## D-016 — Standard OIDC authorization code with PKCE for mobile and desktop

- **Date:** 2026-12-14
- **Status:** Accepted architecture direction; proof of concept pending
- **Context:** Android and Windows are public native clients. Secrets embedded in APK/desktop binaries cannot be treated as confidential, and a proprietary username/password endpoint would complicate security and interoperability.
- **Decision:** Use ASP.NET Core Identity for account lifecycle and OpenIddict stable 7.10.1 for OAuth 2.0/OpenID Connect server capabilities. Native clients use Authorization Code with PKCE S256 through the external system browser. Public clients have no embedded client secret. Refresh tokens rotate and replay/reuse is detected.
- **Consequences:** Implement exact redirect URI registration, state/nonce validation, audience/scope restrictions, short-lived access tokens, revocation, secure OS token storage, signing/encryption key rotation, and integration tests. Do not use ROPC/password grant or implicit flow.
- **Evidence:** RFC 9700 and official OpenIddict ASP.NET Core/EF Core documentation; see `docs/IDENTITY_ACCESS_SPEC_FA.md`.
- **Review:** Before enabling external sign-in or shipping a client that stores refresh tokens.

## D-017 — Validate tenant membership authorization against PostgreSQL

- **Date:** 2026-12-14
- **Status:** Accepted for the membership authorization foundation
- **Context:** The tenant-scoped authorization handler must not rely on role claims that can become stale or be over-privileged.
- **Decision:** Add PostgreSQL integration tests for an authenticated user without membership, revoked membership, different per-tenant roles, and a test token carrying `TenantAdmin` while database membership is only `AssetViewer`. The write operation must be rejected based on the database membership.
- **Evidence:** Product CI run 27 passed all five jobs; 15 API integration tests passed against PostgreSQL 18 with zero failed/skipped. https://github.com/davoodb1371/industrial-facilities-cmms/actions/runs/49237337690
- **Consequences:** Database-backed membership authorization remains mandatory for tenant-scoped API policies. OIDC account/token issuance is a separate follow-up.
- **Review:** After OpenIddict OIDC endpoints and membership administration workflow are implemented.

## D-018 — DABERIA brand and operations-first engineering workspace

- **Date:** 2026-12-16
- **Status:** Accepted by product owner
- **Context:** The first command-center presentation relied too heavily on generic KPI cards, a derived 0–100 readiness gauge, and a reliability-indicator section whose source data definitions are not yet mature enough for operational use.
- **Decision:** The product brand is **DABERIA | دابریا**. Keep the technical repository, package identifier, and existing QR payload prefix stable for compatibility. Remove MTTR/MTBF/Availability and other reliability-index panels from the current dashboard and report screen. Present operational facts instead: overdue PM, critical/emergency orders, unassigned work, incomplete asset identity, and a traceable engineering work queue with work-order number, equipment reference, priority, status, and due date. Do not present an arbitrary 0–100 score as a measured engineering result.
- **Consequences:** Android launcher and Windows title use DABERIA; PDF outputs and API product information use the same brand. Reliability formulas remain in the reporting specification for future approval but are not exposed as dashboard KPI cards in this product iteration.
- **Review:** After engineering work-planning, measurement records, failure coding, operating hours, and downtime definitions are mature enough to support formally approved reliability reporting.


## D-019 — Stable local-demo signing key and explicit 401 recovery

- **Date:** 2026-12-16
- **Status:** Accepted for the Windows local demo only
- **Context:** The Windows launcher generated a new JWT signing key on every start, while the Flutter client persisted its bearer token in Windows secure storage. After an API restart, the old token was signed with a different key and protected API requests returned 401.
- **Decision:** Generate a 256-bit key once under the current user's `%LOCALAPPDATA%\\IFCMMS` directory and reuse it across demo restarts. Before launching Flutter, the Windows launcher must obtain a demo token and call one protected endpoint. The loopback-only demo access token is valid for one 8-hour shift; the client clears a rejected/expired bearer token and directs the user to sign in again. Production identity remains OIDC/PKCE with rotating refresh tokens, not a long-lived demo token.
- **Security boundary:** The local-demo key remains outside Git and logs; the demo login remains Development-only and loopback-only. This is not a production identity system and does not replace OIDC/PKCE, refresh-token rotation, or key management for a hosted deployment.
- **Acceptance:** Restarting the local API must not invalidate an unexpired saved demo token; an expired/rejected token must not be retried on every launch; the launcher must fail visibly before opening the client if the login or protected API smoke test fails.

## D-020 — Refresh CMMS/EAM benchmark and prioritize field execution

- **Date:** 2026-12-16
- **Status:** Accepted as the next product-planning baseline
- **Context:** Current CMMS/EAM products emphasize offline field execution, QR/barcode access, dispatch and technician workload, checklists with evidence, labor/parts capture, inventory, condition/meter triggers, reliability analytics, and increasingly data-grounded AI support.
- **Decision:** Use `docs/COMPETITIVE_BENCHMARK_REFRESH_FA.md` as the current comparison and prioritize product work in this order: (1) authentication/session reliability and diagnostics, (2) technician work queue, QR and request/approval flow, (3) offline write queue and conflict-safe synchronization, (4) meter/condition triggers and failure coding, (5) parts/inventory/cost, (6) permit-to-work/LOTO, and (7) explainable AI grounded in approved maintenance records.
- **Consequences:** Each feature must have an end-to-end acceptance scenario covering API, permissions, persistence, audit, mobile/desktop behavior, and field usability. Marketing claims must distinguish implemented, tested, and planned capabilities.
- **Evidence:** Official sources listed in `docs/COMPETITIVE_BENCHMARK_REFRESH_FA.md`.
- **Review:** After the next field-work pilot and offline synchronization proof of concept.
