#!/usr/bin/env python3
"""Check repository-local Markdown links without making network requests."""

from __future__ import annotations

import re
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[1]
MARKDOWN_LINK = re.compile(r"!?\[[^\]]*\]\((<[^>]+>|[^)]+)\)")
REFERENCE_LINK = re.compile(r"^\[[^\]]+\]:\s*(\S+)", re.MULTILINE)
FENCE = re.compile(r"^\s*\x60{3,}.*?^\s*\x60{3,}\s*$", re.MULTILINE | re.DOTALL)

REQUIRED_FILES = [
    "README.md",
    "README_FA.md",
    "CONTRIBUTING.md",
    "SECURITY.md",
    "docs/PROJECT_CHARTER_FA.md",
    "docs/MASTER_ROADMAP_FA.md",
    "docs/GLOBAL_CMMS_BENCHMARK_FA.md",
    "docs/EQUIPMENT_CLASSIFICATION_FA.md",
    "docs/MAINTENANCE_LIBRARY_FA.md",
    "docs/ISO_COMPLIANCE_MATRIX_FA.md",
    "docs/ARCHITECTURE_DECISIONS_FA.md",
    "docs/TEST_STRATEGY_FA.md",
    "docs/RESEARCH_REGISTER_FA.md",
    "docs/DECISION_LOG.md",
    "docs/PRINT_FORM_STANDARD_FA.md",
    "docs/REPORTING_SPEC_FA.md",
    "docs/CONCEPTUAL_DATA_MODEL_FA.md",
    "docs/ASSET_REGISTRY_SPEC_FA.md",
    "docs/IDENTITY_ACCESS_SPEC_FA.md",
]


def clean_target(raw: str) -> str:
    target = raw.strip().strip("<>").strip()
    if target.startswith(("http://", "https://", "mailto:", "tel:", "#")):
        return ""
    target = target.split("#", 1)[0].split("?", 1)[0]
    return unquote(target)


def main() -> int:
    errors: list[str] = []

    for required in REQUIRED_FILES:
        if not (ROOT / required).is_file():
            errors.append(f"Missing required file: {required}")

    markdown_files = sorted(ROOT.rglob("*.md"))
    for source in markdown_files:
        try:
            content = source.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            errors.append(f"Not UTF-8: {source.relative_to(ROOT)}")
            continue

        content = FENCE.sub("", content)
        targets = [m.group(1) for m in MARKDOWN_LINK.finditer(content)]
        targets.extend(m.group(1) for m in REFERENCE_LINK.finditer(content))

        for raw in targets:
            target = clean_target(raw)
            if not target:
                continue
            resolved = (source.parent / target).resolve()
            try:
                resolved.relative_to(ROOT)
            except ValueError:
                errors.append(
                    f"Link escapes repository: {source.relative_to(ROOT)} -> {raw}"
                )
                continue
            if not resolved.exists():
                errors.append(
                    f"Broken local link: {source.relative_to(ROOT)} -> {raw}"
                )

    if errors:
        print("Documentation checks failed:")
        for error in errors:
            print(f" - {error}")
        return 1

    print(f"Documentation checks passed: {len(markdown_files)} Markdown files checked.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
