#!/usr/bin/env python3
"""Fail when a host control label is typed anywhere but `HostControlLabels`.

The viewer quotes these words when a refusal tells someone which control to
use. A second string literal, or a refusal that stops reading
`HostControlLabels`, means the viewer can name a switch the host does not
show. The message names the symbol to use instead.

The README, the host-screen design and the UX spec quote these labels
where they name the control, so a rename has to update that quote too.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / "Sources" / "SensoriumCore" / "HostControlLabels.swift"
REFUSAL = ROOT / "Sources" / "SensoriumClient" / "HostScreenRefusalCopy.swift"
# Docs that already quote a label. A rename of that label has to update them.
DOC_LABELS = {
    "README.md": ("shareHostScreen", "askMeFirstIfThisMachineIsInUse"),
    "docs/host-screen-design.md": ("shareHostScreen", "askMeFirstIfThisMachineIsInUse"),
    "docs/ux-spec.md": ("askMeFirstIfThisMachineIsInUse",),
}

LABEL = re.compile(r'public static let (\w+) = "([^"\\]+)"')
LITERAL = re.compile(r'"((?:\\.|[^"\\])*)"')


def code_only(text: str) -> str:
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    lines = []
    for line in text.splitlines():
        out = []
        quoted = False
        i = 0
        while i < len(line):
            character = line[i]
            if character == '"' and (i == 0 or line[i - 1] != "\\"):
                quoted = not quoted
            if not quoted and line.startswith("//", i):
                break
            out.append(character)
            i += 1
        lines.append("".join(out))
    return "\n".join(lines)


def labels(catalog_text: str) -> dict[str, str]:
    return {name: text for name, text in LABEL.findall(catalog_text)}


def literal_findings(relative: str, text: str, catalog: dict[str, str]) -> list[str]:
    findings = []
    for literal in LITERAL.findall(code_only(text)):
        for name, label in catalog.items():
            if label not in literal:
                continue
            findings.append(
                f"{relative} types the host control label \"{label}\". "
                f"Use HostControlLabels.{name}. The viewer quotes the same words."
            )
    return findings


def reference_findings(relative: str, text: str, catalog: dict[str, str]) -> list[str]:
    findings = []
    source = code_only(text)
    for name, label in catalog.items():
        symbol = f"HostControlLabels.{name}"
        if symbol in source:
            continue
        findings.append(
            f"{relative} does not read {symbol}. "
            f"Quote \"{label}\" from that symbol when a refusal names the control, "
            "instead of typing a different phrase."
        )
    return findings


def doc_findings(catalog: dict[str, str]) -> list[str]:
    findings = []
    for relative, names in DOC_LABELS.items():
        text = (ROOT / relative).read_text()
        for name in names:
            label = catalog[name]
            if label in text:
                continue
            findings.append(
                f"{relative} does not quote the host control label \"{label}\". "
                f"It is HostControlLabels.{name}. Update this doc to that spelling."
            )
    return findings


def production_swift_files() -> list[Path]:
    sources = ROOT / "Sources"
    files = []
    for path in sources.rglob("*.swift"):
        relative = path.relative_to(ROOT).as_posix()
        if "TestRunner/" in relative or path == CATALOG:
            continue
        files.append(path)
    return files


def findings() -> list[str]:
    catalog_text = CATALOG.read_text()
    catalog = labels(catalog_text)
    found: list[str] = []
    if not catalog:
        found.append(
            "Sources/SensoriumCore/HostControlLabels.swift defines no control labels. "
            "Write each one as `public static let name = \"the words the host shows\"`."
        )
        return found
    for path in production_swift_files():
        relative = path.relative_to(ROOT).as_posix()
        found.extend(literal_findings(relative, path.read_text(), catalog))
    found.extend(reference_findings(
        REFUSAL.relative_to(ROOT).as_posix(), REFUSAL.read_text(), catalog
    ))
    found.extend(doc_findings(catalog))
    return found


def main() -> int:
    found = findings()
    if found:
        print("FAIL: a host control label is typed in more than one place", file=sys.stderr)
        for item in found:
            print(f"  {item}", file=sys.stderr)
        return 1
    print("PASS: host control labels are written once, in HostControlLabels.swift")
    return 0


if __name__ == "__main__":
    sys.exit(main())
