# Security Policy

## Scope

This project handles industrial asset data, maintenance records, operational documents, user identities, and potentially safety-related evidence. Security defects must be treated seriously.

## Reporting a vulnerability

Do not publish exploitable vulnerabilities, credentials, customer data, or sensitive facility details in public issues or pull requests.

Until a private security contact is published, report a suspected vulnerability through the repository owner's private GitHub contact route. Include:
- affected component and version/commit;
- impact and conditions required;
- safe reproduction steps using synthetic data;
- suggested mitigation, if known.

Do not conduct testing against a real industrial customer environment without written authorization.

## Secret handling

Never commit:
- passwords, API keys, access tokens, connection strings or private endpoints;
- Android signing keystores or Windows code-signing certificates/private keys;
- private CA keys or production certificates with private key material;
- real customer databases, maintenance records, drawings, P&IDs or photos;
- backup archives or logs containing personal or sensitive operational information.

Use managed secrets for CI and deployment. Use synthetic fixtures in tests and examples.

## Release security expectations

Before a public production release:
- review dependencies and their licenses;
- run secret and dependency scanning;
- test authorization and tenant isolation;
- review secure local storage and offline sync;
- test backup and restore;
- sign release binaries using owner-controlled keys kept outside the repository;
- publish a security contact and vulnerability response process.
