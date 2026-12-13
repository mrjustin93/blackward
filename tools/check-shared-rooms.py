"""Exercise real dedicated rooms and separate Godot clients on loopback.

Each process has isolated user data. No public room, tunnel or live source is
modified. The companion test driver is excluded from exported games.
"""
from __future__ import annotations
import argparse
import json
import math
import os
from pathlib import Path
import subprocess
import time


class Session:
    def __init__(self, engine: Path, project: Path, root: Path, map_name: str, port: int):
        self.engine, self.project, self.root = engine, project, root
        self.map, self.port = map_name, port
        self.processes: dict[str, subprocess.Popen] = {}
        self.sequences: dict[str, int] = {}
        self.handles = []
        self.url = f"ws://127.0.0.1:{port}"

    def environment(self, name):
        env = os.environ.copy()
        for key, directory in (("APPDATA", "roaming"), ("LOCALAPPDATA", "local")):
            folder = self.root / name / directory
            folder.mkdir(parents=True, exist_ok=True)
            env[key] = str(folder)
        return env

    def start(self, name, role="client"):
        folder = self.root / name
        folder.mkdir(parents=True, exist_ok=True)
        for filename in ("report.json", "command.json"):
            path = folder / filename
            if path.exists():
                path.unlink()
        output = (folder / "stdout.log").open("w", encoding="utf-8")
        errors = (folder / "stderr.log").open("w", encoding="utf-8")
        self.handles.extend((output, errors))
        args = [str(self.engine), "--headless", "--path", str(self.project),
                "--script", "res://shared_rooms_process_checks.gd", "--",
                f"--check-folder={folder.as_posix()}", f"--check-role={role}",
                f"--check-map={self.map}", f"--check-url={self.url}"]
        if role == "server":
            args += [f"--shared-room={self.map}", f"--room-port={self.port}"]
        self.processes[name] = subprocess.Popen(
            args, env=self.environment(name), stdout=output, stderr=errors,
            creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        self.sequences[name] = 0

    def report(self, name):
        try:
            return json.loads((self.root / name / "report.json").read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            return {}

    def wait(self, name, predicate, label, timeout=45):
        end = time.monotonic() + timeout
        last = {}
        while time.monotonic() < end:
            last = self.report(name)
            if last and predicate(last):
                return last
            process = self.processes[name]
            if process.poll() is not None:
                raise AssertionError(f"{name} exited {process.returncode} during {label}; {self.root/name}")
            errors = (self.root / name / "stderr.log").read_text(encoding="utf-8")
            if "ERROR:" in errors:
                raise AssertionError(f"{name} script error during {label}: {errors[:1800]}")
            time.sleep(.15)
        raise AssertionError(f"{label}: {name} timed out; last state={last}")

    def command(self, name, action, **values):
        self.sequences[name] += 1
        data = {"seq": self.sequences[name], "action": action, **values}
        folder = self.root / name
        temporary = folder / "command.next"
        temporary.write_text(json.dumps(data), encoding="utf-8")
        for attempt in range(40):
            try:
                temporary.replace(folder / "command.json")
                break
            except PermissionError:
                if attempt == 39:
                    raise
                time.sleep(.05)
        if action not in ("stop", "leave"):
            self.wait(name, lambda r: r["command"] == data["seq"], f"command {action}", 10)

    def probe(self):
        run = subprocess.run(
            [str(self.engine), "--headless", "--path", str(self.project), "--script",
             "res://shared_rooms_probe_checks.gd", "--", f"--check-url={self.url}",
             f"--check-map={self.map}"], env=self.environment("probe"),
            capture_output=True, text=True, timeout=20,
            creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        assert run.returncode == 0 and "SCRIPT ERROR" not in run.stderr, run.stderr
        lines = [line.removeprefix("PROBE ") for line in run.stdout.splitlines() if line.startswith("PROBE ")]
        assert lines, run.stdout + run.stderr
        return json.loads(lines[-1])

    def stop(self, name):
        process = self.processes[name]
        if process.poll() is None:
            self.command(name, "stop")
            try:
                process.wait(8)
            except subprocess.TimeoutExpired:
                process.terminate()
                process.wait(5)

    def close(self):
        for name in reversed(list(self.processes)):
            try:
                self.stop(name)
            except Exception:
                process = self.processes[name]
                if process.poll() is None:
                    process.terminate()
                    process.wait(5)
        for handle in self.handles:
            handle.close()

    def exercise(self):
        self.start("server", "server")
        self.wait("server", lambda r: r["joined"], "dedicated startup")
        self.command("server", "freeze")
        status = self.probe()
        assert status.get("online") and status["players"] == 0 and status["capacity"] == 3, status
        for name in ("one", "two", "three"):
            self.start(name)
        reports = {name: self.wait(name, lambda r: r["joined"], "admission") for name in ("one", "two", "three")}
        server = self.wait("server", lambda r: len(r["members"]) == 3, "three human slots")
        assert "1" not in server["members"], "A dedicated server must not consume a human slot"
        for name in reports:
            self.wait(name, lambda r: len(r["avatars"]) == 2 and 1 not in r["avatars"], "two remote humans")
        status = self.probe()
        assert status["players"] == 3, status
        self.start("four")
        self.wait("four", lambda r: not r["joined"] and "full" in r["message"].lower(), "capacity rejection")
        self.stop("four")
        assert len(self.report("server")["members"]) == 3
        print(f"PASS {self.map}: three human slots, room discovery without slots, fourth player rejected", flush=True)

        peer = reports["one"]["peer"]
        original = server["members"][str(peer)]["position"]
        self.command("one", "move", forward=True)
        self.wait("server", lambda r: math.dist(original, r["members"][str(peer)]["position"]) > .6, "authoritative movement", 8)
        self.command("one", "move")
        elapsed = self.report("server")["elapsed"]
        self.command("one", "pause")
        self.wait("server", lambda r: r["elapsed"] > elapsed + .5, "personal pause keeps world running", 8)
        self.command("one", "pause")
        self.command("server", "position", peer=peer, position=original)
        self.wait("one", lambda r: math.dist(original, r["position"]) < .5, "position reconciliation")
        self.command("server", "target", peer=peer)
        server = self.report("server")
        target = server["target"]["position"]
        before_kills = server["kills"]
        stock = self.report("one")["ammo"][1]
        self.command("one", "aim", position=target)
        self.command("one", "fire", pressed=True)
        self.wait("server", lambda r: r["target"].get("dead", False), "authoritative enemy damage", 12)
        self.command("one", "fire", pressed=False)
        for name in reports:
            self.wait(name, lambda r: r["kills"] > before_kills, "shared kill replication")
        assert self.report("one")["ammo"][1] < stock
        print(f"PASS {self.map}: authoritative movement, ammo and combat; personal pause", flush=True)

        if self.map == "wards":
            self.command("server", "clear_ward")
            self.command("server", "position", peer=peer, position=self.report("server")["trigger"])
            for name in ("server", "one", "two", "three"):
                self.wait(name, lambda r: r["ward"] == 1, "shared ward progression")
            print("PASS wards: room progression and gate state reach all clients", flush=True)
        else:
            self.command("server", "position", peer=peer, position=self.report("server")["breaker"])
            self.wait("one", lambda r: math.dist(r["position"][::2], self.report("server")["breaker"][::2]) < .6, "breaker reconciliation")
            self.command("one", "use")
            for name in ("server", "one", "two", "three"):
                self.wait(name, lambda r: r["powered"], "shared power objective")
            print("PASS field: guest interaction updates shared objective", flush=True)

        self.command("server", "inventory", peer=peer)
        self.wait("one", lambda r: r["ammo"] == [17, 83], "inventory sync")
        self.command("one", "disconnect")
        self.wait("server", lambda r: len(r["members"]) == 2, "disconnect reservation")
        self.command("one", "reconnect")
        self.wait("one", lambda r: r["joined"] and r["ammo"] == [17, 83], "reconnect inventory", 30)
        print(f"PASS {self.map}: reconnect keeps inventory", flush=True)
        generation = self.report("server")["generation"]
        self.command("server", "wipe")
        for name in ("server", "one", "two", "three"):
            self.wait(name, lambda r: r["generation"] > generation and r["state"] == "run", "team wipe reset", 35)
        print(f"PASS {self.map}: automatic shared reset after wipe", flush=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--engine", type=Path, required=True)
    parser.add_argument("--project", type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--map", choices=("wards", "field", "both"), default="both")
    args = parser.parse_args()
    for index, map_name in enumerate(("wards", "field") if args.map == "both" else (args.map,)):
        session = Session(args.engine, args.project, args.output / map_name, map_name, 19077 + index)
        try:
            session.exercise()
        finally:
            session.close()
    print("SHARED ROOMS PROCESS PASS", flush=True)


if __name__ == "__main__":
    main()
