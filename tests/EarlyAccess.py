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
from build_packages import validate_game_target, game_version_matcher

for rule, include, exclude in (
    (">=0.1.238", ["0.1.238", "0.1.241", "0.2.0", "2.0.0"], ["0.1.9", "0.1.237"]),
    ("*", ["0.1.238", "2.0.0"], []),
    ("0.1.9 || 0.1.11", ["0.1.9", "0.1.11"], ["0.1.10"]),
    (">=0.1.9 <=0.1.11", ["0.1.9", "0.1.10", "0.1.11"], ["0.1.8", "0.1.12"]),
    (">=0.1.238 <0.2.0", ["0.1.238", "0.1.240"], ["0.1.237", "0.2.0"]),
):
    match = game_version_matcher(rule)
    assert all(match(v) for v in include) and not any(match(v) for v in exclude)
for bad in (">=", ">= 0.1.238", ">=0.1.238 ", ">=0.1.238 || 0.1.0", "", None, "* || 0.2.0", "0.1.1 || ", "0.1.01", "0.1.1-beta", ">=0.2.0 <0.1.9", ">=0.1.1 <0.1.1"):
    try:
        game_version_matcher(bad)
    except ValueError:
        continue
    raise AssertionError(bad)

for spec in (root / "components").rglob("package.json"):
    target = json.loads(spec.read_text("utf-8"))["metadata"]
    assert spec.parent.parent == root / "components"
    validate_game_target(target, versions["builds"])
    for change in [{"game_version": "0.0.0"}, {"steam_build_id": 1}, {"game_edition": ""}, {"game_sha256": ""}, {"game_versions": "0.1.9"}, {"game_app_id": 5592220}]:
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
    match = game_version_matcher(data["game_versions"])
    builds = [game] + [sha for sha, name in versions["builds"].items()
                       if sha != game and name.startswith("抢先体验 ") and match(name.split()[1])]
    assert versions["demo_hash"] not in builds
    assert f"<!-- defilade:builds {stem} {','.join(builds)} -->" in notes
    assert f"<!-- defilade:versions {stem} {data['game_app_id']} {data['game_versions']} -->" in notes
    with ZipFile(dist / (stem + ".zip")) as z:
        m = json.loads(z.read("manifest.json"))
        assert m["version"] == data["version"] and m["game_sha256"] == game
        info = json.loads((dist / (stem + ".json")).read_text("utf-8"))
        assert info["builds"] == [m["game_sha256"], *m["additional_game_sha256"]] == builds
        for field in ("game_edition", "game_version", "steam_build_id", "game_app_id", "game_versions"):
            assert m[field] == info[field] == data[field]
        assert m["credits"] == info["authors"] == [m["maintainer"]] == ["goodname427"]
        main = z.read(f"payload/{key}/main.gd").decode()
        runtime = z.read(f"payload/{key}/survival.gd").decode() if key == "defilade_zombie_survival" else main
        assert 'preload("compatibility.gd").supports_current_game()' in runtime
        guard = z.read(f"payload/{key}/compatibility.gd").decode()
        assert f'const GAME_VERSIONS := "{data["game_versions"]}"' in guard
        assert f'const MOD_VERSION := "{data["version"]}"' in guard
        assert "扩展联机" not in main and "双人训练" not in main
        assert m["folders"] == [key] and key + "/main.gd" in m["files"]
        assert m["requires"] == data.get("requires", [])
        if key == "defilade_zombie_survival":
            assert m["minimum_versions"]["defilade_play_modes"] == json.loads((root / "components/defilade_play_modes/package.json").read_text("utf-8"))["metadata"]["version"]
            assert "defilade_play_modes" in m["requires"]
            assert key + "/coop.gd" in m["files"]
            assert "func launch_lobby(" in main and "func lobby_presets(" in main
        if key == "defilade_play_modes":
            room = z.read(f"payload/{key}/room.gd").decode()
            assert "_host_page" in room and "_join_page" in room and "_on_play" in room
            assert not any(token in room for token in ("扩展联机", ".host(", ".join(\"127.", "ENetMultiplayerPeer", "create_server("))
            lobby = z.read(f"payload/{key}/steam_lobby.gd").decode()
            assert "steam_lobby.gd" in main and "_lobby_page" in main
            assert '"set:game"' in lobby and '"set:mode"' in lobby and 'launch_lobby' in lobby
            assert 'defilade_zombie_survival' not in lobby and 'create_server(' not in lobby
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
