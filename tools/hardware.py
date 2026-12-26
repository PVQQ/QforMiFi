#!/usr/bin/env python3
"""Local QforMiFi field reports. Run on a computer with Python 3.8+."""
import argparse
import json
import os
from pathlib import Path
import re
import sys
import tempfile

DATABASE = Path(__file__).resolve().parents[1] / "hardware" / "devices.json"
MODELS = ("t9", "t10", "a10", "linkzone2", "tmohs1", "turbo2")
ENGINES = ("ss", "xray")
TESTS = ("install", "tcp", "udp", "dns", "ipv6", "lte", "boot", "rollback", "uninstall")
RESOURCES = ("ram_total_KiB", "ram_available_KiB", "data_free_KiB", "run_free_KiB")
FIELDS = {"model", "firmware", "software", "revision", "version", "engine", "physical", "tests",
          *RESOURCES, "peak_KiB", "download_Mbps"}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def unique(pairs):
    obj = dict(pairs)
    require(len(obj) == len(pairs), "Duplicate JSON field.")
    return obj


def load(path):
    return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique)


def validate(run):
    require(type(run) is dict and run.keys() == FIELDS, "Unexpected or missing report fields.")
    require(run["physical"] is True, "Only physical tests belong in this database.")
    require(run["model"] in MODELS and run["engine"] in ENGINES, "Invalid model or engine.")
    for key in ("firmware", "software", "revision"):
        value = run[key]
        if key != "firmware" and value is None:
            continue
        if key == "revision" and isinstance(value, str) and re.fullmatch("[A-Za-z]{1,3}", value):
            continue
        require(isinstance(value, str) and re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]{0,47}", value)
                and re.search("[0-9]", value) and not re.search("[0-9]{10}", value)
                and not re.search("[A-Fa-f0-9]{12}", re.sub("[._-]", "", value))
                and not re.fullmatch(r"[0-9]{1,3}(\.[0-9]{1,3}){3}", value),
                "Use a public firmware or board version code only.")
    require(isinstance(run["version"], str) and re.fullmatch(r"v[0-9]{1,3}(\.[0-9]{1,3}){2}", run["version"]),
            "Use a numbered QforMiFi version, e.g. v1.3.0.")
    tests = run["tests"]
    require(type(tests) is dict and "install" in tests and tests.keys() <= set(TESTS)
            and all(x in ("pass", "fail") for x in tests.values()), "Check the test names and outcomes.")
    for name in (*RESOURCES, "peak_KiB"):
        value = run[name]
        require(value is None or (type(value) is int and 0 <= value <= 999999999),
                "Invalid KiB measurement.")
    total, available = run["ram_total_KiB"], run["ram_available_KiB"]
    if total is not None and available is not None:
        require(available <= total, "Available memory exceeds total memory.")
    speed = run["download_Mbps"]
    require(speed is None or (type(speed) in (int, float) and 0 <= speed <= 10000),
            "Invalid download rate.")
    if tests["install"] == "fail":
        require(len(tests) == 1 and run["peak_KiB"] is None and speed is None,
                "A failed installation cannot include runtime tests or measurements.")
    if speed is not None:
        require(tests.get("tcp") == "pass", "Download rate requires a successful TCP test.")
        run["download_Mbps"] = float(speed)


def check_database(db):
    require(type(db) is dict and db.keys() == {"schema", "profiles", "reports"}
            and type(db["schema"]) is int and db["schema"] == 1
            and type(db["profiles"]) is dict and db["profiles"].keys() == set(MODELS)
            and all(isinstance(x, str) and re.fullmatch(r"[A-Za-z0-9 ()&-]{1,64}", x)
                    for x in db["profiles"].values())
            and type(db["reports"]) is list, "Invalid hardware database or missing model.")
    seen = set()
    for run in db["reports"]:
        validate(run)
        key = json.dumps(run, sort_keys=True)
        require(key not in seen, "Duplicate report.")
        seen.add(key)


def record(args):
    require(not set(args.passed).intersection(args.failed), "Contradictory test outcomes.")
    outcomes = dict.fromkeys(args.passed, "pass")
    outcomes.update(dict.fromkeys(args.failed, "fail"))
    run = {key: getattr(args, key) for key in ("model", "firmware", "software", "revision",
                                              "version", "engine", "physical")}
    run.update(tests=outcomes, download_Mbps=args.download_mbps, peak_KiB=args.peak_kib,
               **dict.fromkeys(RESOURCES))
    if args.layout:
        fields = {name: name for name in RESOURCES}
        if args.peak_kib is None and outcomes.get("install") == "pass":
            fields[args.engine + "_peak_KiB"] = "peak_KiB"
        for line in args.layout.read_text(encoding="utf-8").splitlines():
            key, _, value = line.partition("=")
            if key in fields and re.fullmatch("[0-9]{1,9}", value):
                run[fields[key]] = int(value)
    validate(run)
    return run


def summary(db, args):
    zh = args.lang == "zh"
    print("模拟覆盖六款机型的 SS、Xray 和 IPv6 自动模式。下表仅统计真机记录。" if zh else
          "Simulation covers SS, Xray and automatic IPv6 on six profiles. Counts below are physical reports only.")
    print()
    print("| 型号 | 设备 | SS 记录 | Xray 记录 |" if zh else "| Model | Device | SS reports | Xray reports |")
    print("|---|---|---:|---:|")
    runs = [r for r in db["reports"] if (not args.model or r["model"] == args.model)
            and (not args.firmware or r["firmware"] == args.firmware)]
    for model, label in db["profiles"].items():
        if not args.model or model == args.model:
            counts = [sum(r["engine"] == e and r["model"] == model for r in runs) for e in ENGINES]
            print(f"| {model} | {label} | {counts[0]} | {counts[1]} |")
    if not runs:
        print("\n没有匹配的真机记录。" if zh else "\nNo matching physical reports.")
        return
    print()
    print("| 型号 | 固件 | 软件 | 硬件 | QforMiFi | 引擎 | 通过 | 失败 | 峰值 KiB | 下载 Mbps |" if zh else
          "| Model | Firmware | Software | Board | QforMiFi | Engine | Passed | Failed | Peak KiB | Download Mbps |")
    print("|---|---|---|---|---|---|---|---|---:|---:|")
    for run in runs:
        cells = [run[k] for k in ("model", "firmware", "software", "revision", "version", "engine")]
        for status in ("pass", "fail"):
            cells.append(", ".join(t for t in TESTS if run["tests"].get(t) == status) or None)
        cells.extend([run["peak_KiB"], run["download_Mbps"]])
        print("| " + " | ".join("—" if v is None else str(v) for v in cells) + " |")


class Parser(argparse.ArgumentParser):
    def error(self, message):
        # argparse normally echoes rejected arguments, which could be private.
        self.print_usage(sys.stderr)
        raise ValueError("Invalid or missing argument. Check --help.")


def main():
    parser = Parser(description=__doc__)
    commands = parser.add_subparsers(dest="action", required=True)
    show = commands.add_parser("summary", help="show physical reports as Markdown")
    show.add_argument("--lang", choices=("en", "zh"), default="en")
    show.add_argument("--model", choices=MODELS)
    show.add_argument("--firmware")
    new = commands.add_parser("record", help="write one physical report to standard output")
    new.add_argument("--physical", required=True, action="store_true", help="confirm real hardware")
    new.add_argument("--model", choices=MODELS, required=True)
    new.add_argument("--firmware", required=True)
    new.add_argument("--software")
    new.add_argument("--revision")
    new.add_argument("--version", required=True, help="QforMiFi release tag")
    new.add_argument("--engine", choices=ENGINES, required=True)
    new.add_argument("--layout", type=Path)
    new.add_argument("--peak-kib", type=int)
    new.add_argument("--download-mbps", type=float)
    for flag, dest in (("--pass", "passed"), ("--fail", "failed")):
        new.add_argument(flag, dest=dest, choices=TESTS, nargs="+", action="extend", default=[])
    commands.add_parser("check", help="validate database and optional report").add_argument("file", nargs="?", type=Path)
    commands.add_parser("add", help="append one validated report locally").add_argument("file", type=Path)
    args = parser.parse_args()
    if args.action == "record":
        print(json.dumps(record(args), indent=2, allow_nan=False))
        return
    db = load(DATABASE)
    check_database(db)
    if args.action == "summary":
        summary(db, args)
        return
    if args.file:
        run = load(args.file)
        validate(run)
        if args.action == "add":
            db["reports"].append(run)
            check_database(db)
            with tempfile.NamedTemporaryFile(dir=DATABASE.parent, delete=False, mode="w", encoding="utf-8") as tmp:
                json.dump(db, tmp, indent=2)
                tmp.write("\n")
            os.replace(tmp.name, DATABASE)
    count = len(db["reports"])
    print(f"OK. {len(MODELS)} profiles, {count} physical report{'s' if count != 1 else ''}.")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, RecursionError, OSError) as exc:
        sys.exit(str(exc) if type(exc) is ValueError else "Cannot read or write hardware data.")
