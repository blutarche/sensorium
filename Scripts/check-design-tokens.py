#!/usr/bin/env python3
"""Fail when a design-system colour is typed in more than one place.

`docs/design-system.md` records every opaque token. `DesignTokens.swift` is
the only code that writes those hex pairs. The host, the viewer and the
Linux host read that file. A palette that types its own 6-digit hex, or a
pair in `DesignTokens.swift` that disagrees with the doc, fails. The message
names the token and the edit that fixes it.

Black (`0x000000`) is the viewer's scrim, the same in both appearances, and
is not a token in the doc. It is the one hex a palette may still write.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DOC = ROOT / "docs" / "design-system.md"
TOKENS = ROOT / "Sources" / "SensoriumCore" / "DesignTokens.swift"
PALETTES = (
    ROOT / "Sources" / "SensoriumClient" / "ViewerPalette.swift",
    ROOT / "Sources" / "SensoriumHost" / "CanvasDesignSystem.swift",
    ROOT / "Sources" / "SensoriumLinuxHost" / "Windows" / "HostWindowStyle.swift",
    ROOT / "Sources" / "SensoriumLinuxHost" / "Indicator" / "IndicatorPillRenderer.swift",
)

# The scrim. Not a doc token; both appearances are black.
ALLOWED_PALETTE_HEX = frozenset({"000000"})

DOC_ROW = re.compile(
    r"\|\s*([a-z0-9-]+)\s*\|\s*`#([0-9A-Fa-f]{6})`\s*\|\s*`#([0-9A-Fa-f]{6})`"
)
TOKEN_ROW = re.compile(
    r"public static let (\w+) = DesignTokenPair\(dark: 0x([0-9A-Fa-f]{6}), light: 0x([0-9A-Fa-f]{6})\)"
)
HEX = re.compile(r"0x([0-9A-Fa-f]{6})\b")


def swift_name(token: str) -> str:
    """`chrome-bg-2` to `chromeBg2`, the member name `DesignTokens` uses."""
    parts = token.split("-")
    name = parts[0]
    for part in parts[1:]:
        name += part if part.isdigit() else part.capitalize()
    return name


def doc_tokens(text: str) -> dict[str, tuple[str, str]]:
    found: dict[str, tuple[str, str]] = {}
    for name, dark, light in DOC_ROW.findall(text):
        found[swift_name(name)] = (dark.upper(), light.upper())
    return found


def code_tokens(text: str) -> dict[str, tuple[str, str]]:
    return {
        name: (dark.upper(), light.upper())
        for name, dark, light in TOKEN_ROW.findall(text)
    }


def strip_comments(text: str) -> str:
    no_block = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    return "\n".join(line.split("//", 1)[0] for line in no_block.splitlines())


def palette_hex_findings(relative: str, text: str) -> list[str]:
    findings = []
    for hex_value in HEX.findall(strip_comments(text)):
        if hex_value.upper() in ALLOWED_PALETTE_HEX:
            continue
        findings.append(
            f"{relative} types palette hex 0x{hex_value.upper()}. "
            "Delete it and read the colour from DesignTokens. "
            "The pair belongs in Sources/SensoriumCore/DesignTokens.swift "
            "and in the matching row of docs/design-system.md."
        )
    return findings


def token_doc_findings(doc_text: str, tokens_text: str) -> list[str]:
    documented = doc_tokens(doc_text)
    coded = code_tokens(tokens_text)
    findings = []
    if not documented:
        findings.append(
            "docs/design-system.md has no opaque token rows. "
            "Each token needs a row `| name | `#RRGGBB` | `#RRGGBB` |`."
        )
    if not coded:
        findings.append(
            "Sources/SensoriumCore/DesignTokens.swift has no DesignTokenPair values. "
            "Write each docs/design-system.md opaque token as "
            "`public static let name = DesignTokenPair(dark: 0xRRGGBB, light: 0xRRGGBB)`."
        )
    for name in sorted(set(documented) - set(coded)):
        dark, light = documented[name]
        findings.append(
            f"docs/design-system.md records {name} as #{dark} / #{light}, "
            "but DesignTokens.swift does not. Add "
            f"`public static let {name} = DesignTokenPair(dark: 0x{dark}, light: 0x{light})` "
            "and have palettes read DesignTokens." + name + "."
        )
    for name in sorted(set(coded) - set(documented)):
        dark, light = coded[name]
        findings.append(
            f"DesignTokens.{name} is #{dark} / #{light}, which docs/design-system.md "
            "does not record. Add the row to the doc, or delete the member. "
            "Palettes must not keep a private copy of the hex."
        )
    for name in sorted(set(documented) & set(coded)):
        if documented[name] == coded[name]:
            continue
        doc_dark, doc_light = documented[name]
        code_dark, code_light = coded[name]
        findings.append(
            f"{name} is #{code_dark} / #{code_light} in DesignTokens.swift "
            f"and #{doc_dark} / #{doc_light} in docs/design-system.md. "
            "Make the Swift pair match the doc. Palettes read DesignTokens."
            f"{name} and do not restate the hex."
        )
    return findings


def findings() -> list[str]:
    found = token_doc_findings(DOC.read_text(), TOKENS.read_text())
    for path in PALETTES:
        relative = path.relative_to(ROOT).as_posix()
        found.extend(palette_hex_findings(relative, path.read_text()))
    return found


def main() -> int:
    found = findings()
    if found:
        print("FAIL: design-system colours are typed in more than one place", file=sys.stderr)
        for item in found:
            print(f"  {item}", file=sys.stderr)
        return 1
    print("PASS: design-system colours are written once, in DesignTokens.swift and docs/design-system.md")
    return 0


if __name__ == "__main__":
    sys.exit(main())
