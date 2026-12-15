"""Validate a complete --early-access build without launching either game."""
import hashlib
import json
from pathlib import Path
import sys
from zipfile import ZipFile

root = Path(__file__).resolve().parents[1]
dist = Path(sys.argv[1])
versions = json.loads((root / "manager/version.json").read_text("utf-8"))
sys.path.insert(0, str(root))
from build_packages import validate_game_target
for spec in (root / "components").rglob("package.json"):
    target = json.loads(spec.read_text("utf-8"))["metadata"]
    assert spec.parent.parent == root / "components"
    validate_game_target(target, versions["builds"])
    for change in [{"game_version": "0.0.0"}, {"steam_build_id": 1}, {"game_edition": ""}, {"game_sha256": ""}]:
        try:
            validate_game_target({**target, **change}, versions["builds"])
        except ValueError:
            continue
        raise AssertionError(change)
notes = (dist / "release-builds.md").read_text("utf-8").splitlines()
ids = set()
requires = set()
for spec in (root / "components").glob("*/package.json"):
    data = json.loads(spec.read_text("utf-8"))["metadata"]
    game = data["game_sha256"]
    assert game in versions["builds"] and game != versions["demo_hash"]
    assert not data.get("additional_game_sha256")
    key = data["id"]
    assert key == spec.parent.name
    ids.add(key)
    requires.update(data.get("requires", []))
    stem = key + "--" + data["version"]
    assert f"<!-- defilade:builds {stem} {game} -->" in notes
    assert json.loads((dist / (stem + ".json")).read_text("utf-8"))["builds"] == [game]
    with ZipFile(dist / (stem + ".zip")) as z:
        m = json.loads(z.read("manifest.json"))
        assert m["version"] == data["version"] and m["game_sha256"] == game
        info = json.loads((dist / (stem + ".json")).read_text("utf-8"))
        for field in ("game_edition", "game_version", "steam_build_id"):
            assert m[field] == info[field] == data[field]
        assert m["credits"] == info["authors"] == [m["maintainer"]] == ["goodname427"]
        main = z.read(f"payload/{key}/main.gd").decode()
        runtime = z.read(f"payload/{key}/survival.gd").decode() if key == "defilade_zombie_survival" else main
        assert data["game_version"] in runtime
        assert "扩展联机" not in main and "双人训练" not in main
        assert m["folders"] == [key] and key + "/main.gd" in m["files"]
        assert m["requires"] == data.get("requires", [])
        if key == "defilade_zombie_survival":
            assert m["minimum_versions"]["defilade_play_modes"] == json.loads((root / "components/defilade_play_modes/package.json").read_text("utf-8"))["metadata"]["version"]
            assert "defilade_play_modes" in m["requires"]
            assert key + "/coop.gd" in m["files"]
        if key == "defilade_play_modes":
            room = z.read(f"payload/{key}/room.gd").decode()
            assert "_host_page" in room and "_join_page" in room and "_on_play" in room
            assert not any(token in room for token in ("扩展联机", ".host(", ".join(\"127.", "ENetMultiplayerPeer", "create_server("))
            assert key + "/rosters.gd" not in m["files"]
        for name, digest in m["files"].items():
            assert name.startswith(key + "/")
            assert hashlib.sha256(z.read("payload/" + name)).hexdigest() == digest
            assert not name.endswith((".gdc", ".pck", "game_hook.json"))
assert ids == {"defilade_play_modes", "defilade_zombie_survival", "defilade_gameplay_assists", "defilade_match_trainer"}
assert requires <= ids
assert not (root / "components/ea").exists()
assert not ids.intersection({"defilade_lan", "defilade_annihilation", "defilade_display", "defilade_performance_hosting"})
assert len([n for n in notes if "defilade:builds" in n]) == len(ids) and len(ids) > 0
print(f"PASS {len(ids)} EA packages, dependencies, metadata, files and release notes")
