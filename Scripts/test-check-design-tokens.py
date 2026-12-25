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

# Synthetic inputs, so a legitimate token update never breaks this test.
def doc_row(dark: str, light: str) -> str:
    return f"| chrome-bg | `#{dark}` | `#{light}` | page |\n"


def token(dark: str, light: str) -> str:
    return f"    public static let chromeBg = DesignTokenPair(dark: 0x{dark}, light: 0x{light})\n"


assert checker.token_doc_findings(doc_row("111111", "AAAAAA"), token("111111", "AAAAAA")) == [], (
    "a token and a doc row that agree should pass"
)
assert checker.token_doc_findings(doc_row("111111", "ABABAB"), token("111111", "ABABAB")) == [], (
    "a token updated in both places should pass"
)
disagreements = checker.token_doc_findings(doc_row("111111", "AAAAAA"), token("111111", "BBBBBB"))
assert any("chromeBg" in item and "#BBBBBB" in item and "#AAAAAA" in item for item in disagreements), (
    "a DesignTokens pair that disagrees with the doc should name both hexes, got:\n"
    + "\n".join(disagreements)
)

# A commented-out stale declaration below the live one must not hide a mismatch.
for comment in (
    "    // " + token("111111", "AAAAAA").strip() + "\n",
    "    /* " + token("111111", "AAAAAA").strip() + " */\n",
):
    hidden = checker.token_doc_findings(doc_row("111111", "AAAAAA"), token("111111", "BBBBBB") + comment)
    assert any("#BBBBBB" in item for item in hidden), (
        "a commented declaration should not hide the live mismatch, got:\n" + "\n".join(hidden)
    )
    assert not any("more than once" in item for item in hidden), "comments are not declarations"

# Two live declarations of one token, or two doc rows, fail.
twice = checker.token_doc_findings(
    doc_row("111111", "AAAAAA"), token("111111", "BBBBBB") + token("111111", "AAAAAA")
)
assert any("chromeBg more than once" in item for item in twice), "duplicate declarations should fail, got: %r" % twice
twice_doc = checker.token_doc_findings(
    doc_row("111111", "AAAAAA") + doc_row("111111", "BBBBBB"), token("111111", "BBBBBB")
)
assert any("chromeBg more than once" in item for item in twice_doc), "duplicate doc rows should fail, got: %r" % twice_doc

# Literal guard: digit separators, CSS strings, and comments.
PALETTE = "Sources/SensoriumLinuxHost/Windows/HostWindowStyle.swift"
for sample, expected in (
    ("let a = 0x07_07_0A", "0x07070A"),
    ("let a = 0xEC_E9_E2", "0xECE9E2"),
    ('let css = "background-color: #EDEDF0;"', "#EDEDF0"),
):
    got = checker.palette_hex_findings(PALETTE, sample)
    assert any(expected in item for item in got), f"{sample!r} should be rejected, got: {got!r}"
for sample in (
    "let a = 0x000000",
    "let a = 0x0_00_000",
    'let css = "color: #FFFFFF;"',
    "let a = 0x434C_4950",
    "// 0xECE9E2 and #EDEDF0 in a comment",
    "/* 0x07_07_0A */",
):
    got = checker.palette_hex_findings(PALETTE, sample)
    assert got == [], f"{sample!r} should pass, got: {got!r}"

print("PASS: design tokens are written once, and the invented light palette from bb9d680 is rejected")
