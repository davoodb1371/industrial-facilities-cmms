# Contributing to Industrial Facilities CMMS

This is a commercial-intent product with a public development repository. Contributions must follow the project charter and roadmap.

## Before changing code

1. Read `README_FA.md`, `docs/PROJECT_CHARTER_FA.md`, and the relevant roadmap/architecture document.
2. Check whether an existing issue or decision already covers the change.
3. For scope, data, security, standards, architecture, or release changes, propose an update to the relevant document and append a decision-log entry.
4. Never use real customer data, secrets, private keys, signed certificates, or proprietary manuals without permission.

## Branch and pull request workflow

- Use a short branch name such as `feature/asset-register`, `fix/work-order-sync`, or `docs/iso-matrix`.
- Keep changes focused and reviewable.
- Include the problem, intended behavior, screenshots where useful, test evidence, and migration impact.
- Link the relevant issue and acceptance criteria.
- Do not merge a failing CI check.
- Do not force-push shared branches unless explicitly coordinated.

## Engineering expectations

- Add or update automated tests for behavior changes.
- Add regression tests for fixed defects.
- Validate authorization on the server, not only in the UI.
- Use UTC instants for event timestamps and site timezone/calendar for display and scheduling.
- Keep API contracts backward-compatible where possible.
- Treat synchronization, migrations, audit history, and document integrity as high-risk areas.
- Do not include proprietary code/text/UI copied from competing products.
- Do not hard-code OEM service intervals or legal limits without a verified source and approval workflow.

## Commit messages

Use clear imperative messages, optionally with a scope:
- `feat(assets): add equipment hierarchy`
- `fix(sync): make work-order updates idempotent`
- `docs(standards): update Iran inspection mapping`
- `test(forms): cover multi-page Persian PDF output`

## Testing

Follow `docs/TEST_STRATEGY_FA.md`. A successful build alone does not demonstrate production readiness. Add relevant unit, integration, contract, end-to-end, offline, security, print, and backup/recovery tests.

## Licensing

The repository is public, but no open-source license is granted yet. Do not assume permission to reuse or redistribute project code.
