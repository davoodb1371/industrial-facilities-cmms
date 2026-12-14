# Industrial Facilities CMMS

**Independent computerized maintenance management system for industrial facilities — Android + Windows.**

This repository is the source of truth for a new, standalone product focused on industrial utility and facility asset maintenance, inspection, repair, overhaul, reliability, and management reporting.

> **Project independence:** This product is unrelated to DABERIA and to the repository `DABERIA-Mobile-Connect`. No code, backend, database, branding, or configuration from that product is part of this project.

## Four non-negotiable product laws

1. **World-class capability benchmark:** continuously evaluate established CMMS/EAM products and translate relevant capabilities into an independently designed product. Do not copy proprietary code, protected text, or distinctive UI.
2. **Two first-class clients:** Android mobile and Windows desktop are both primary deliverables.
3. **Industrial reliability and commercial readiness:** traceable work orders, controlled records, offline operation, secure synchronization, audit history, backups, recovery, security, and tests are core requirements.
4. **Roadmap and durable project memory:** the documentation in this repository is the source of truth. Important decisions, research, requirements, tests, and changes must be recorded and versioned.

## Product scope

- Asset hierarchy, equipment register, technical documents, QR identification, criticality, and asset history.
- Preventive, corrective, condition-based, usage-based, statutory, and event-triggered maintenance.
- Work requests, work orders, planning, scheduling, technicians, labor, permits, approvals, and closeout.
- Inspections, checklists, measurements, calibration evidence, defects, and corrective actions.
- Shutdown planning, overhaul projects, commissioning, and return-to-service records.
- Spare parts, stock, procurement integration, costs, and warranties.
- Version-controlled print forms, configurable company letterheads, PDF/Excel exports.
- Management dashboards, reliability metrics, maintenance compliance, and audit evidence.
- Android and Windows clients, offline-first field execution, and controlled synchronization.
- On-premise and hosted deployment options, with tenant/data separation where multi-tenancy is enabled.

## Current status

The independent public repository and Phase 0 reference documents have been created. A small Flutter UI shell and .NET 10 API proof of concept are now tracked, with GitHub Actions workflows defined for documentation checks, API tests, Flutter tests, Android debug APK builds, and Windows desktop builds.

The proof of concept is not a production application. No successful CI run, signed installer, production Android APK, production Windows installer, certification, or regulatory approval is claimed until the corresponding workflow and device acceptance tests have passed.

## Documentation

- [Persian project overview](README_FA.md)
- [Project charter](docs/PROJECT_CHARTER_FA.md)
- [Master roadmap](docs/MASTER_ROADMAP_FA.md)
- [Global CMMS/EAM benchmark](docs/GLOBAL_CMMS_BENCHMARK_FA.md)
- [Equipment classification](docs/EQUIPMENT_CLASSIFICATION_FA.md)
- [Maintenance library rules](docs/MAINTENANCE_LIBRARY_FA.md)
- [ISO and Iran compliance mapping](docs/ISO_COMPLIANCE_MATRIX_FA.md)
- [Architecture decisions](docs/ARCHITECTURE_DECISIONS_FA.md)
- [Test strategy](docs/TEST_STRATEGY_FA.md)
- [Research register](docs/RESEARCH_REGISTER_FA.md)
- [Decision log](docs/DECISION_LOG.md)
- [Phase 0 and proof-of-concept status](docs/PHASE_ZERO_STATUS_FA.md)
- [Print form standard](docs/PRINT_FORM_STANDARD_FA.md)
- [Management reporting specification](docs/REPORTING_SPEC_FA.md)
- [Conceptual data model](docs/CONCEPTUAL_DATA_MODEL_FA.md)
- [Print form standard](docs/PRINT_FORM_STANDARD_FA.md)
- [Management reporting specification](docs/REPORTING_SPEC_FA.md)
- [Conceptual data model](docs/CONCEPTUAL_DATA_MODEL_FA.md)

## Repository and licensing

The repository is public for transparent development and testing. Public visibility does **not** grant permission to reuse, redistribute, or commercialize this software. No open-source license is granted unless a license file is deliberately added by the project owner. Do not commit credentials, private keys, signing keys, real customer data, or sensitive industrial documents.

## Working method

The documentation is the project's durable memory. Changes to scope, architecture, standards, maintenance rules, and release criteria must be recorded in the relevant document and in the decision log. Every feature must have acceptance criteria and automated tests appropriate to its risk.
