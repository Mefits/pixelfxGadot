"""Run Astra Performance 001 in the shared Windows workspace, sequentially.

The benchmark is measurement-only: existing strict performance/functional gates
remain separate. Keep the generated evidence outside tracked source files.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
from datetime import datetime, timezone

REPO = Path(__file__).resolve().parent.parent
ROOT = REPO.parent.parent
def git(*args):
    return subprocess.check_output(["git", "-C", str(REPO), *args], text=True).strip()
def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()
def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--rounds", type=int, choices=range(1, 6), default=2)
    ap.add_argument("--mode", choices=["both", "headless", "graphical"], default="both")
    ap.add_argument("--compare", type=Path, help="Baseline JSON with mode-specific reference digests")
    a = ap.parse_args()
    if sys.platform != "win32" or REPO.parent.name != "worktrees" or not (ROOT / "workspace.cmd").is_file():
        raise SystemExit("Use shared Windows workspace or documented direct Godot commands.")
    if git("status", "--porcelain", "--untracked-files=no"):
        raise SystemExit("Commit tracked changes before timing.")
    revision = git("rev-parse", "HEAD")
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S%fZ")
    out = ROOT / "artifacts" / ("astra-perf-" + revision[:7] + "-" + stamp)
    out.mkdir(parents=True)
    dll = REPO / "godot/addons/pixelfx/bin/pixelfx.windows.x86_64.dll"
    bundle = REPO / "godot/generated/original_bundle.txt"
    fingerprint = {"dll_sha256": sha(dll), "original_bundle_sha256": sha(bundle)}
    report = {"schema": 1, "sha": revision, "branch": git("branch", "--show-current"),
              "upstream": git("submodule", "status", "original/pixelfx"),
              "fingerprint": fingerprint, "modes": {}, "failures": []}
    modes = ["headless", "graphical"] if a.mode == "both" else [a.mode]
    for mode in modes:
        cmd = ["cmd.exe", "/d", "/c", "workspace.cmd", "test", REPO.name,
               "astra_performance_001", "--output", "--arg=" + str(a.rounds)]
        if mode == "graphical":
            cmd.append("--graphical")
        print("RUN", mode, subprocess.list2cmdline(cmd), flush=True)
        log = out / (mode + ".log")
        with log.open("w", encoding="utf-8") as f:
            p = subprocess.Popen(cmd, cwd=ROOT, stdout=subprocess.PIPE,
                                 stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace")
            for line in p.stdout:
                print(line, end="", flush=True)
                f.write(line)
            rc = p.wait()
        found = re.findall(r"^PASS (.+)$", log.read_text(encoding="utf-8"), re.M)
        if rc or len(found) != 1:
            report["failures"].append(mode + " runner failed; see " + str(log))
            break
        artifact = Path(found[0].strip())
        result = json.loads((artifact / "metrics.json").read_text(encoding="utf-8"))
        if result["mode"] != mode or result["rounds"] != a.rounds or result["failures"]:
            report["failures"].append(mode + " invalid metrics")
            break
        expected = {"idle", "ordinary", "bolt", "electric_trade", "vortex_miss"}
        if {x["case"] for x in result["results"]} != expected or any(
            x["reference_frames"] != 180 or x["timings_us"]["step_view"]["n"] != 180*a.rounds
            for x in result["results"]):
            report["failures"].append(mode + " incomplete reference/sample counts")
            break
        report["modes"][mode] = {"artifact": str(artifact.relative_to(ROOT)), "metrics": result}
        if git("rev-parse", "HEAD") != revision or git("status", "--porcelain", "--untracked-files=no") or fingerprint != {"dll_sha256":sha(dll), "original_bundle_sha256":sha(bundle)}:
            report["failures"].append("Source or binary changed during benchmark")
            break
    if a.compare:
        baseline = json.loads(a.compare.read_text(encoding="utf-8-sig"))
        for mode, entry in report["modes"].items():
            old = {r["case"]:r for r in baseline["modes"][mode]["metrics"]["results"]}
            for row in entry["metrics"]["results"]:
                for field in ["spec", "contacts", "reference_world_sha256", "reference_rgba_sha256"]:
                    if row[field] != old[row["case"]][field]:
                        report["failures"].append(f"{mode}/{row['case']} changed {field}")
    (out / "report.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print("ASTRA REPORT", out / "report.json", "failures", len(report["failures"]), flush=True)
    for failure in report["failures"]:
        print(failure, file=sys.stderr)
    return int(bool(report["failures"]))
if __name__ == "__main__":
    raise SystemExit(main())
