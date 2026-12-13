"""Local edge checks complementing the shared-room multi-process gameplay suite."""
import argparse
import importlib.util
import json
import subprocess
from pathlib import Path

spec = importlib.util.spec_from_file_location("room_checks", Path(__file__).with_name("check-shared-rooms.py"))
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)

def one_shot(session, mode):
    env = session.environment("edge-" + mode)
    env["BLACKWARD_FIELD_ROOM_URL"] = session.url
    env["BLACKWARD_WARDS_ROOM_URL"] = session.url
    result = subprocess.run([str(session.engine), "--headless", "--path", str(session.project),
        "--script", "res://shared_room_admission_checks.gd", "--", f"--check-mode={mode}",
        f"--check-map={session.map}", f"--check-url={session.url}"],
        env=env, capture_output=True, text=True, timeout=35,
        creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0))
    (session.root / (mode+".log")).write_text(result.stdout+result.stderr, encoding="utf-8")
    assert result.returncode==0 and "EDGE PASS" in result.stdout and "SCRIPT ERROR" not in result.stderr, result.stdout+result.stderr

def exercise(session):
    session.start("server","server")
    session.wait("server",lambda r:r["joined"],"server startup")
    session.command("server","freeze")
    assert session.probe()["online"], "Edge test room must be reachable"
    one_shot(session,"version")
    one_shot(session,"map")
    assert session.probe()["players"]==0
    one_shot(session,"leave")
    status=session.probe()
    assert status["players"]==0 and status["reserved"]==0, status
    print(f"PASS {session.map}: distinct version/map rejection; acknowledged Leave releases immediately",flush=True)
    session.start("one")
    client=session.wait("one",lambda r:r["joined"],"first admission")
    peer=client["peer"]
    if session.map=="wards":
        session.command("server","clear_ward")
        session.command("server","position",peer=peer,position=session.report("server")["trigger"])
        session.wait("server",lambda r:r["ward"]==1,"progress to ward two")
    else:
        session.command("server","position",peer=peer,position=session.report("server")["breaker"])
        session.wait("one",lambda r:module.math.dist(r["position"],session.report("server")["breaker"])<.6,"at breaker")
        session.command("one","use")
        session.wait("server",lambda r:r["powered"],"restored power")
    session.start("late")
    session.wait("late",lambda r:r["joined"] and (r["ward"]==1 if session.map=="wards" else r["powered"]),"late join active run")
    print(f"PASS {session.map}: new late join receives current progression and full world",flush=True)
    generation=session.report("server")["generation"]
    session.stop("late")
    session.stop("one")
    session.wait("server",lambda r:len(r["members"])==0,"empty room")
    session.wait("server",lambda r:r["generation"]>generation and r["state"]=="waiting","empty room reset",45)
    status=session.probe()
    assert status["players"]==0 and status["reserved"]==0 and status["progress"]=="Fresh run",status
    print(f"PASS {session.map}: reconnect grace expires, empty room automatically resets fresh",flush=True)

if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("--engine",type=Path,required=True)
    parser.add_argument("--project",type=Path,default=Path(__file__).resolve().parents[1])
    parser.add_argument("--output",type=Path,required=True)
    parser.add_argument("--map",choices=["wards","field","both"],default="both")
    args=parser.parse_args()
    for i,name in enumerate(["wards","field"] if args.map=="both" else [args.map]):
        session=module.Session(args.engine,args.project,args.output/name,name,19177+i)
        try: exercise(session)
        finally: session.close()
    print("SHARED ROOM EDGES PASS",flush=True)
