"""Verify the committed maximal DRC audit using only the Python standard library."""

import argparse
from collections import Counter
import gzip
from hashlib import sha256
import json
from pathlib import Path
import sys


ROOT = Path(__file__).resolve().parents[2]
AUDIT = Path("layout/drc-maximal")
DECK = "ihp-sg13cmos5l/libs.tech/klayout/tech/drc/rule_decks/sg13cmos5l_maximal.drc"
DECK_HASH = "sha256:e793b434ff6a2fc0fd44a3bbad3688ca6019aa89bdb8367632a848d1b6586bf9"
# SHA-256 of the sorted, LF-terminated RDB category names in this audit.
# This detects a lost or swapped declaration. It does not assert rule execution.
CATEGORY_HASH = "434a24bfbe3a2e5321eb2628afb71c52cd9c3f57eb42e68bb7a5b16705527464"
OPTIONS = {
    "run_mode": "deep",
    "threads": "1",
    "fillerRules": "true",
    "latchUpRules": "true",
    "no_recommended": "false",
    "no_offgrid": "true",
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def check(report, cell):
    name = f"sg13cmos5l-bandgap_{cell}"
    stream = Path("layout", name, f"{name}.gds")
    top = f"sg13cmos5l_bandgap_{cell}"
    if cell == "control":
        stream = AUDIT / "short-extension.gds"
        top = "short_extension"

    prov = report["provenance"]
    require(report["engine"] == "klayout" and report["top"] == top, "wrong engine or top")
    require("engine_deck_errors" not in report, "partial engine run")
    require(prov["klt_version"] == "0.10.9" and prov["klayout_version"] == "0.30.12"
            and prov["klayout_module_version"] == "0.30.14", "wrong tool versions")
    require(report["file"] == {"path": stream.as_posix(), "scope": "repo"}, "wrong input")
    digest = sha256((ROOT / stream).read_bytes()).hexdigest()
    require(prov["input"]["content_hash"] == f"sha256:{digest}", f"stale hash for {stream}")
    require(report["deck"] == f"$PDK_ROOT/{DECK}" and prov["deck"]["content_hash"] == DECK_HASH,
            "maximal runset fingerprint mismatch")
    require(prov["deck"]["options"] == OPTIONS, "wrong runset switches")

    coverage = report["coverage"]
    require(any(row["reason"] == "unmeasured_rule_execution" for row in coverage["unknown"]),
            "missing native rule-execution uncertainty")
    categories = coverage["rule_categories"]
    names = "".join(f"{rule}\n" for rule in sorted(categories))
    require(sha256(names.encode()).hexdigest() == CATEGORY_HASH, "RDB category set changed")
    counts = Counter(marker["rule"] for marker in report["violations"])
    require(dict(counts) == report["rule_counts"] and counts.keys() <= set(categories),
            "per-rule counts disagree with markers or declared categories")
    total = sum(counts.values())
    require(total == report["violation_count"], "incomplete marker list")
    require(report["status"] == ("violations" if total else "coverage_unknown"),
            "status disagrees with findings")
    if cell == "control":
        require(counts == {"Act.c": 1}, "short extension must produce one Act.c marker")
    return total


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reports", type=Path, default=ROOT / AUDIT,
                        help="directory containing the five .json.gz envelopes")
    args = parser.parse_args()
    for cell in ("control", "core", "amp", "startup", "top"):
        path = args.reports / f"{cell}.json.gz"
        try:
            with gzip.open(path, "rt", encoding="utf-8") as src:
                report = json.load(src)
            total = check(report, cell)
        except (OSError, EOFError, ValueError, KeyError, TypeError) as exc:
            sys.exit(f"{path}: {exc}")
        print(f"{cell}: {report['status']}, {total} marker(s)")


if __name__ == "__main__":
    main()
