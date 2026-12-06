#!/usr/bin/env python3
"""The control-label check passes on this tree and fails on the old refusal.

Commit d605d439 (the parent of e481e61) told the viewer "Screen sharing is
off for this viewer" while Sensorium Host labeled the switch "Share host
screen". e481e61 typed that label into the viewer as its own string, and
2fb1695 typed it again for the Linux host.
"""

import importlib.util
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location(
    "check_host_control_labels", ROOT / "Scripts" / "check-host-control-labels.py"
)
checker = importlib.util.module_from_spec(spec)
spec.loader.exec_module(checker)

current = checker.findings()
assert current == [], "the working tree should read HostControlLabels, got:\n" + "\n".join(current)

# The host-screen-not-allowed line at d605d439, the parent of e481e61.
# Copied here because CI checks the pull request out with fetch-depth 1,
# so that commit is not in the clone.
historical = """
        case "host-screen-not-allowed":
            return "Screen sharing is off for this viewer. Enable it in Sensorium Host on the other machine, then connect from Your Machines."
"""
assert "Screen sharing is off for this viewer" in historical
catalog = checker.labels((ROOT / "Sources" / "SensoriumCore" / "HostControlLabels.swift").read_text())
historical_findings = checker.reference_findings(
    "Sources/SensoriumClient/HostScreenRefusalCopy.swift", historical, catalog
)
assert any("HostControlLabels.shareHostScreen" in item for item in historical_findings), (
    "the check should reject the refusal from d605d439, got:\n" + "\n".join(historical_findings)
)

retyped = 'private static let hostScreenSwitchName = "Share host screen"\n'
retyped_findings = checker.literal_findings(
    "Sources/SensoriumClient/HostScreenRefusalCopy.swift", retyped, catalog
)
assert any("Share host screen" in item and "HostControlLabels.shareHostScreen" in item for item in retyped_findings), (
    "typing the label again should name the symbol to use, got:\n" + "\n".join(retyped_findings)
)

print("PASS: host control labels are written once, and the refusal from d605d439 is rejected")
