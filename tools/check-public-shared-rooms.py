"""Verify the published room route with actual clients, without admin commands."""
import argparse
import importlib.util
import json
from pathlib import Path
import time

spec = importlib.util.spec_from_file_location("shared_checks", Path(__file__).with_name("check-shared-rooms.py"))
checks = importlib.util.module_from_spec(spec)
spec.loader.exec_module(checks)

parser = argparse.ArgumentParser()
parser.add_argument("--engine", type=Path, required=True)
parser.add_argument("--output", type=Path, required=True)
args = parser.parse_args()
receipt = {}
for map_name in ("wards", "field"):
    session = checks.Session(args.engine, Path(__file__).resolve().parents[1], args.output / map_name, map_name, 0)
    session.url = f"wss://blackward.saganweb.com/rooms/{map_name}"
    try:
        status = session.probe()
        assert status["online"] and status["players"] == 0 and status.get("reserved", 0) == 0, status
        for name in ("one", "two", "three"):
            session.start(name)
            session.wait(name, lambda r: r["joined"], "public admission", 25)
        for name in ("one", "two", "three"):
            session.wait(name, lambda r: len(r["avatars"]) == 2, "public peer replication", 20)
        occupied = session.probe()
        assert occupied["players"] == 3 and occupied["phase"] == "full", occupied
        for name in ("one", "two", "three"):
            session.command(name, "leave")
            session.processes[name].wait(15)
        empty = session.probe()
        assert empty["players"] == 0 and empty.get("reserved", 0) == 0, empty
        receipt[map_name] = {"url":session.url,"initial":status,"occupied":occupied,"after_leave":empty}
        print(f"PUBLIC PASS {map_name}: three secure WebSocket clients joined, peers replicated, deliberate leave released all places", flush=True)
    finally:
        session.close()
args.output.mkdir(parents=True, exist_ok=True)
(args.output / "public-receipt.json").write_text(json.dumps(receipt, indent=2), encoding="utf-8")
