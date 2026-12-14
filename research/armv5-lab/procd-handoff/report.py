#!/usr/bin/env python3
"""Observations only; no report-driven admission gate."""
import json
import pathlib
import re
import sys
out = pathlib.Path(sys.argv[1])
serial = (out / "serial.log").read_text(errors="replace").replace("\r", "")
mode = (out / "mode.txt").read_text().strip()
case = (out / "case.txt").read_text().strip()
def observe(pattern):
    return re.findall(pattern, serial, re.MULTILINE)
obs = {
    "case": case, "mode": mode,
    "qemu_rc": int((out / "qemu-exit-code.txt").read_text()),
    "expected_final_action": "native reboot" if mode == "disabled" else "mock reboot; host timeout",
    "markers": observe(r"^PHR_(?!PRE_BEGIN|PRE_END|POST_BEGIN|POST_END).*$"),
    "native_reboot": observe(r"^.*Restarting system.*$"),
    "panic": observe(r"^.*Kernel panic.*$"),
}
for phase in ("PRE", "POST"):
    blocks = {}
    for path, data in re.findall(
        rf"^PHR_{phase}_BEGIN ([^\n]+)\n(.*?)^PHR_{phase}_END \1$",
        serial, re.MULTILINE | re.DOTALL
    ):
        blocks[path] = data.strip()
    obs[phase.lower()] = blocks
    stat = blocks.get("/proc/1/stat")
    try:
        obs[phase.lower() + "_starttime"] = int(stat.rsplit(")", 1)[1].split()[19])
    except (AttributeError, IndexError, ValueError):
        obs[phase.lower() + "_starttime"] = None
        obs[phase.lower() + "_starttime_reason"] = "stat missing or unparsable"
(out / "observations.json").write_text(json.dumps(obs, indent=2) + "\n")
print(json.dumps(obs, indent=2))
