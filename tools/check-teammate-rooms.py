"""Verify late joins and teammate map data with isolated real room clients."""
import argparse
import importlib.util
import math
from pathlib import Path
import socket


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--engine", type=Path, required=True)
    parser.add_argument("--project", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    spec = importlib.util.spec_from_file_location("shared_checks", args.project / "tools/check-shared-rooms.py")
    checks = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(checks)
    for map_name in ("wards", "field"):
        with socket.socket() as listener:
            listener.bind(("127.0.0.1", 0))
            port = listener.getsockname()[1]
        session = checks.Session(args.engine, args.project, args.output / map_name, map_name, port)
        try:
            session.start("server", "server")
            session.wait("server", lambda r: r["joined"], "dedicated startup")
            session.command("server", "freeze")
            session.start("one")
            first = session.wait("one", lambda r: r["joined"], "first join")
            peer = first["peer"]
            server = session.wait("server", lambda r: str(peer) in r["members"], "first player admitted")
            destination = server["breaker"] if map_name == "field" else server["trigger"]
            session.command("server", "position", peer=peer, position=destination)
            session.wait("one", lambda r: math.dist(r["position"][::2], destination[::2]) < .6, "leader moved away from entry")
            for name in ("two", "three"):
                session.start(name)
                session.wait(name, lambda r: r["joined"], "late admission")
                session.wait(name, lambda r: math.dist(r["position"], session.report("one")["position"]) < 5, "late join beside leader")
            server = session.wait("server", lambda r: len(r["members"]) == 3, "all human slots")
            positions = [member["position"] for member in server["members"].values()]
            for i, left in enumerate(positions):
                for right in positions[i + 1:]:
                    assert math.dist(left[::2], right[::2]) >= .65, (map_name, positions)
            for name in ("one", "two", "three"):
                report = session.wait(name, lambda r: len(r.get("map_teammates", [])) == 2, "both teammates appear on map")
                assert all(marker["id"] != report["peer"] for marker in report["map_teammates"])
                for marker in report["map_teammates"]:
                    expected = server["members"][str(marker["id"])]["position"][::2]
                    assert math.dist(marker["position"], expected) < .8, (map_name, marker, expected)
            session.command("server", "down", peer=peer)
            session.wait("one", lambda r: r.get("revive", {}).get("mode") == "being_revived" and 0 < r["revive"]["progress"] < 1, "downed player sees live revive progress", 8)
            session.wait("two", lambda r: r.get("revive", {}).get("mode") == "reviving" and 0 < r["revive"]["progress"] < 1, "helper sees authoritative revive progress", 8)
            session.wait("one", lambda r: r["health"] >= 40, "revive completes", 8)
            session.wait("two", lambda r: not r.get("revive", {}), "revive progress clears after recovery", 8)
            session.command("server", "inventory", peer=peer)
            session.wait("one", lambda r: r["ammo"] == [17, 83], "saved inventory")
            session.command("one", "disconnect")
            session.wait("two", lambda r: len(r.get("map_teammates", [])) == 1, "disconnected marker removed")
            session.command("one", "reconnect")
            session.wait("one", lambda r: r["joined"] and r["ammo"] == [17, 83], "reconnect keeps inventory")
            session.wait("one", lambda r: math.dist(r["position"], session.report("two")["position"]) < 5, "reconnect beside teammate")
            for name in ("one", "two", "three"):
                session.wait(name, lambda r: len(r.get("map_teammates", [])) == 2, "reconnected markers restored")
            session.command("three", "leave")
            session.processes["three"].wait(15)
            for name in ("one", "two"):
                session.wait(name, lambda r: len(r.get("map_teammates", [])) == 1, "deliberate leave removes marker")
            print(f"TEAM ROOM PASS {map_name}: late joins beside leader, distinct spawns, map teammates, two-sided revive progress, reconnect inventory, departed marker cleanup", flush=True)
        finally:
            session.close()
        for log in (args.output / map_name).glob("*/stderr.log"):
            assert "ERROR:" not in log.read_text(encoding="utf-8"), str(log)


if __name__ == "__main__":
    main()
