#!/usr/bin/env python3
"""The design-token check passes on this tree and fails on the invented light palette.

Commit bb9d680 (the parent of 3f5c933) typed chrome-bg's light value as the
invented cream `#ECE9E2` inside `ViewerPalette.swift`. 3f5c933 had to replace
that hex in the viewer palette, the host palette and the design-system doc
together, and later copies in the Linux host typed the pairs out again.
"""

import importlib.util
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location(
    "check_design_tokens", ROOT / "Scripts" / "check-design-tokens.py"
)
checker = importlib.util.module_from_spec(spec)
spec.loader.exec_module(checker)

current = checker.findings()
assert current == [], "the working tree should agree with docs/design-system.md, got:\n" + "\n".join(current)

# chrome-bg at bb9d680, the parent of 3f5c933, when its light value was the
# invented cream. Copied here because CI checks the pull request out with
# fetch-depth 1, so that commit is not in the clone.
historical = """
    public static let chromeBg = ViewerColor(dark: 0x07070A, light: 0xECE9E2)
"""
historical_findings = checker.palette_hex_findings(
    "Sources/SensoriumClient/ViewerPalette.swift", historical
)
assert any("0xECE9E2" in item for item in historical_findings), (
    "the check should reject chrome-bg's invented light value from bb9d680, got:\n"
    + "\n".join(historical_findings)
)
assert all("DesignTokens.swift" in item and "docs/design-system.md" in item for item in historical_findings), (
    "the failure should name where the pair belongs"
)

# A DesignTokens pair that still carries that cream value disagrees with the doc.
cream = (ROOT / "Sources" / "SensoriumCore" / "DesignTokens.swift").read_text().replace(
    "public static let chromeBg = DesignTokenPair(dark: 0x07070A, light: 0xEDEDF0)",
    "public static let chromeBg = DesignTokenPair(dark: 0x07070A, light: 0xECE9E2)",
)
doc = (ROOT / "docs" / "design-system.md").read_text()
disagreements = checker.token_doc_findings(doc, cream)
assert any("chromeBg" in item and "#ECE9E2" in item and "#EDEDF0" in item for item in disagreements), (
    "a DesignTokens pair that keeps the invented light value should name both hexes, got:\n"
    + "\n".join(disagreements)
)

print("PASS: design tokens are written once, and the invented light palette from bb9d680 is rejected")
