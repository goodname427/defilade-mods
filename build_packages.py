import argparse
import hashlib
import json
import re
import shutil
import tempfile
import time
from graphlib import TopologicalSorter
from pathlib import Path
from unicodedata import category
from urllib.parse import quote
from urllib.request import urlopen
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo


ROOT = Path(__file__).resolve().parent
COMPONENTS = ROOT / "components"
OWNER = "goodname427"
RELEASE_URL = "https://github.com/goodname427/defilade-mods/releases/download"
BOOTSTRAP = json.loads((COMPONENTS / "manager-bootstrap.json").read_text(encoding="utf-8"))
BOOTSTRAP_HASHES = {
    "avrt.dll": "c39116e6ef4fbaa683cd9f63167a1ed952ca94877d9b0f693b6632fa7fa676a8",
    "icudt_godot.dat": "64e407b570a21a4b740531a14cd95f0cefc46cef3d8224fd09a0dd386fb7016a",
}
MANAGER_ID = "defilade_manager"
PACKAGE_ID = re.compile(r"[a-z][a-z0-9_]{1,47}")
VERSION = re.compile(r"[0-9]+\.[0-9]+\.[0-9]+")
RESERVED_NAMES = {"CON", "PRN", "AUX", "NUL", *(f"{prefix}{i}" for prefix in ("COM", "LPT") for i in range(1, 10))}

def digest(data):
    return hashlib.sha256(data).hexdigest()


def directory_files(directory, exclude=()):
    contents = {}
    if directory.is_symlink():
        raise ValueError(f"Source directory must not be a symbolic link: {directory}")
    for file in sorted(directory.rglob("*")):
        path = file.relative_to(directory)
        if any(part in exclude for part in path.parts):
            continue
        if file.is_symlink():
            raise ValueError(f"Cannot package a symbolic link: {file}")
        if file.is_file():
            contents[path.as_posix()] = file.read_bytes()
    return contents


def json_bytes(value):
    return (json.dumps(value, ensure_ascii=False, indent=2) + "\n").encode()


def description_bytes(manifest):
    description = {key: manifest[key] for key in ("schema", "id", "version", "title", "maintainer", "game_edition", "game_app_id", "game_versions", "game_version", "steam_build_id")}
    description.update(
        builds=[manifest["game_sha256"], *manifest.get("additional_game_sha256", [])],
        authors=manifest.get("credits", []),
        description=manifest.get("description", ""),
        hot_reload=manifest.get("hot_reload", False),
    )
    data = json_bytes(description)
    if len(data) > 64 * 1024:
        raise ValueError(f"Description for {manifest['id']} exceeds 64 KiB")
    return data


def write_description(path, manifest):
    path.with_suffix(".json").write_bytes(description_bytes(manifest))


def validate_payload(metadata, payload, folders):
    identifier = metadata["id"]
    if identifier not in folders or any(not PACKAGE_ID.fullmatch(folder) or folder == MANAGER_ID for folder in folders):
        raise ValueError(f"{identifier} must contain its own valid mod folder in mods/")
    for folder in folders:
        for name in ("mod.cfg", "main.gd"):
            if f"{folder}/{name}" not in payload:
                raise ValueError(f"{identifier} is missing {folder}/{name}")
    if metadata.get("hot_reload") and (
        len(folders) != 1 or metadata["requires"] or f"{identifier}/main.gd" not in payload
    ):
        raise ValueError(f"Hot reload requires a single independent mod with main.gd: {identifier}")

    seen = set()
    for name in payload:
        folders_and_file = name.split("/")
        if len(folders_and_file) < 2 or any(
            not part or part[-1] in ". " or part.split(".", 1)[0].upper() in RESERVED_NAMES or
            any(char not in "_.()- " and category(char)[0] not in "LN" for char in part)
            for part in folders_and_file
        ):
            raise ValueError(f"Invalid package path for {identifier}: {name}")
        key = name.casefold()
        if key in seen:
            raise ValueError(f"Duplicate package path for {identifier}: {name}")
        seen.add(key)


def write_package(out, metadata, payload, *, extras=None):
    is_mod = metadata["kind"] == "mod"
    folders = sorted({name.split("/")[0] for name in payload}) if is_mod else []
    if is_mod:
        validate_payload(metadata, payload, folders)
    manifest = {
        **metadata, "schema": 1, "folders": folders,
        "files": {name: digest(data) for name, data in sorted(payload.items())},
    }
    entries = {"manifest.json": json_bytes(manifest), **{f"payload/{name}": data for name, data in payload.items()}}
    entries.update(extras or {})
    if len(entries) > 12000 or sum(map(len, entries.values())) > 512 * 1024 * 1024:
        raise ValueError(f"Package {metadata['id']} exceeds the manager's ZIP limits")
    description = description_bytes(manifest) if is_mod else None
    path = out / f"{metadata['id']}--{metadata['version']}.zip"
    with tempfile.NamedTemporaryFile(dir=out, delete=False) as file:
        temporary = Path(file.name)
        try:
            with ZipFile(file, "w", ZIP_DEFLATED) as archive:
                for name, data in sorted(entries.items()):
                    archive.writestr(ZipInfo(name), data, compress_type=ZIP_DEFLATED)
            file.close()
            if description is not None:
                path.with_suffix(".json").write_bytes(description)
            temporary.replace(path)
        finally:
            file.close()
            temporary.unlink(missing_ok=True)
    return path


def release_archive(reference, cache):
    name = reference["name"]
    if not re.fullmatch(r"[a-z][a-z0-9_]{1,47}--[0-9]+\.[0-9]+\.[0-9]+\.zip", name):
        raise ValueError(f"Invalid release asset name: {name}")
    expected = reference["sha256"]
    path = cache / name
    if path.is_file():
        if digest(path.read_bytes()) != expected:
            raise ValueError(f"Cached release archive failed its SHA-256 check: {path}")
        return path
    cache.mkdir(parents=True, exist_ok=True)
    url = f"{RELEASE_URL}/{quote(reference['tag'], safe='')}/{quote(name, safe='')}"
    for attempt in range(3):
        with tempfile.NamedTemporaryFile(dir=cache, delete=False) as file:
            temporary = Path(file.name)
            try:
                with urlopen(url, timeout=30) as response:
                    shutil.copyfileobj(response, file)
                file.close()
                if digest(temporary.read_bytes()) != expected:
                    raise ValueError(f"Downloaded release archive failed its SHA-256 check: {name}")
                temporary.replace(path)
                return path
            except OSError as exc:
                if attempt == 2:
                    raise OSError(f"Could not download {url}; place the verified archive in {cache}") from exc
                time.sleep(1)
            finally:
                file.close()
                temporary.unlink(missing_ok=True)


def release_files(reference, cache, *, payload_prefix="", local_paths=()):
    files = {name: sha for name, sha in reference["files"].items() if name not in local_paths}
    if not files:
        return {}
    with ZipFile(release_archive(reference, cache)) as archive:
        contents = {name: archive.read(payload_prefix + name) for name in files}
    for name, expected in files.items():
        if digest(contents[name]) != expected:
            raise ValueError(f"Release asset failed its SHA-256 check: {name}")
    return contents


def game_version_matcher(rule):
    def number(v):
        if not re.fullmatch(r"(?:0|[1-9][0-9]{0,5})(?:\.(?:0|[1-9][0-9]{0,5})){2}", v):
            raise ValueError(f"Invalid game version: {v}")
        return tuple(map(int, v.split(".")))

    if not isinstance(rule, str) or len(rule) > 256:
        raise ValueError("Missing or invalid game_versions")
    if rule == "*":
        return lambda version: bool(number(version))
    if rule.startswith(">="):
        if " " not in rule:
            minimum = number(rule[2:])
            return lambda version: number(version) >= minimum
        bounds = re.fullmatch(r">=(\S+) (<=?)(\S+)", rule)
        if bounds:
            low, high = number(bounds[1]), number(bounds[3])
            inclusive = bounds[2] == "<="
            if low < high or (low == high and inclusive):
                return lambda version: low <= number(version) and (number(version) <= high if inclusive else number(version) < high)
        raise ValueError(f"Invalid game version range: {rule}")
    values = {number(item) for item in rule.split(" || ")}
    return lambda version: number(version) in values


def validate_game_target(metadata, supported):
    edition = metadata.get("game_edition")
    version = metadata.get("game_version")
    build = metadata.get("steam_build_id")
    if edition != "抢先体验" or not isinstance(version, str) or not VERSION.fullmatch(version) or type(build) is not int or build < 1:
        raise ValueError(f"Invalid game_edition, game_version or steam_build_id for {metadata['id']}")
    matches = game_version_matcher(metadata.get("game_versions"))
    if metadata.get("game_app_id") != 5246700 or not matches(version):
        raise ValueError("Reference build is outside the declared edition or version range")
    if supported.get(metadata.get("game_sha256")) != f"{edition} {version} · {build}":
        raise ValueError(f"Declared game build does not match the PCK fingerprint for {metadata['id']}")


def build_component(out, component, cache):
    spec = json.loads((component / "package.json").read_text(encoding="utf-8"))
    metadata = {
        "maintainer": OWNER, "credits": [], "description": "", "distribution": "github",
        "game_sha256": None, "requires": [], **spec["metadata"], "kind": "mod",
    }
    if metadata.get("id") != component.name or not PACKAGE_ID.fullmatch(component.name) or component.name == MANAGER_ID:
        raise ValueError(f"Package ID does not match a valid component directory: {component}")
    version = metadata.get("version")
    if not isinstance(version, str) or not VERSION.fullmatch(version) or any(int(part) > 2147483647 for part in version.split(".")):
        raise ValueError(f"{component.name} needs a version in major.minor.patch form")
    for field in ("title", "maintainer", "description"):
        value = metadata.get(field)
        if not isinstance(value, str) or (field != "description" and not value.strip()):
            raise ValueError(f"Invalid {field} for {component.name}")
    for field in ("credits", "requires"):
        if not isinstance(metadata[field], list) or any(not isinstance(value, str) for value in metadata[field]):
            raise ValueError(f"{field} must be an array of strings for {component.name}")
    if any(not PACKAGE_ID.fullmatch(dep) or dep == component.name for dep in metadata["requires"]):
        raise ValueError(f"Invalid dependency for {component.name}")
    if not isinstance(metadata.get("hot_reload", False), bool):
        raise ValueError(f"hot_reload must be true or false for {component.name}")
    supported = json.loads((ROOT / "manager/version.json").read_text(encoding="utf-8"))["builds"]
    validate_game_target(metadata, supported)
    matches = game_version_matcher(metadata["game_versions"])
    # Older managers still need explicit PCKs. Derive these from the same declaration.
    metadata["additional_game_sha256"] = [
        sha for sha, name in supported.items()
        if sha != metadata["game_sha256"] and name.startswith(metadata["game_edition"] + " ") and matches(name.split()[1])
    ]
    payload = directory_files(component / "mods", {"__pycache__", ".git", "host-data"})
    # Reuse the menu's matcher without adding files to the legacy manager update protocol.
    manager = (ROOT / "manager/main.gd").read_text(encoding="utf-8")
    shared = manager[manager.index("class GameVersions:"):manager.index("# End GameVersions")]
    guard = (
        "extends RefCounted\n\n" + shared + "\n"
        f'const MOD_VERSION := "{version}"\n'
        f'const GAME_VERSIONS := "{metadata["game_versions"]}"\n\n'
        "static func supports_current_game() -> bool:\n"
        f'\treturn GameVersions.app_id() == {metadata["game_app_id"]} and GameVersions.matches(GAME_VERSIONS, GameVersions.current())\n'
    )
    payload[f"{component.name}/compatibility.gd"] = guard.encode("utf-8")
    if "shared" in spec or "release_assets" in spec:
        raise ValueError("EA components must contain their own files")
    if not payload:
        raise ValueError(f"Empty component: {component}")
    license_files = {}
    if spec.get("includes_legacy_component"):
        license_files["THIRD-PARTY.txt"] = release_files(BOOTSTRAP, cache)["bootstrap/LICENSE.txt"]
    if spec.get("third_party_notice"):
        license_files["NOTICE.txt"] = spec["third_party_notice"].encode("utf-8")
    return write_package(out, metadata, payload, extras=license_files)


def original_bootstrap(source):
    with ZipFile(source, metadata_encoding="gb18030") as archive:
        folders = {name.split("/", 1)[0] for name in archive.namelist() if not name.endswith("/")}
        if len(folders) != 1:
            raise ValueError("Expected the original v2.80 archive with one top-level folder")
        folder = folders.pop()
        game = f"{folder}/game/"
        support = {name: archive.read(game + name) for name in BOOTSTRAP_HASHES}
        for name, data in support.items():
            if digest(data) != BOOTSTRAP_HASHES[name]:
                raise ValueError(f"Original loader file failed its hash check: {name}")
        license_name = next((n for n in archive.namelist() if n.lower().endswith("/license.txt")
                             and digest(archive.read(n)) == BOOTSTRAP["files"]["bootstrap/LICENSE.txt"]), None)
        if not license_name:
            raise ValueError("Missing original bootstrap license")
        support["LICENSE.txt"] = archive.read(license_name)
        return {f"bootstrap/{name}": data for name, data in support.items()}


def build_manager(out, cache, source_bundle):
    version = json.loads((ROOT / "manager/version.json").read_text(encoding="utf-8"))["version"]
    bootstrap = {name: (ROOT / name).read_bytes() for name in ("Setup.ps1", "Install Manager.cmd", "Uninstall Manager.cmd", "Update Manager.cmd", "README.md")}
    if source_bundle:
        bootstrap.update(original_bootstrap(source_bundle))
    else:
        bootstrap.update(release_files(BOOTSTRAP, cache))
    metadata = {
        "id": "defilade_manager", "kind": "manager", "title": "Defilade 模组管理器", "version": version,
        "maintainer": OWNER, "credits": [OWNER], "distribution": "github", "game_sha256": None,
        "description": "", "requires": [],
    }
    payload = directory_files(ROOT / "manager")
    return write_package(out, metadata, payload, extras=bootstrap)


def offline_bundle(out, assets, edition=""):
    packages = {identifier: file for identifier, file in assets.items() if identifier != MANAGER_ID}
    dependencies = {}
    for identifier, file in packages.items():
        with ZipFile(file) as archive:
            manifest = json.loads(archive.read("manifest.json"))
        dependencies[identifier] = [dep for dep in manifest["requires"] if dep in packages]
    order = tuple(TopologicalSorter(dependencies).static_order())
    manager_version = assets[MANAGER_ID].stem.split("--", 1)[1]
    bundle = out / f"Defilade-Mod-Collection{edition}-v{manager_version}.zip"
    with ZipFile(bundle, "w", ZIP_DEFLATED) as archive, ZipFile(assets[MANAGER_ID]) as manager:
        for name in manager.namelist():
            archive.writestr(name, manager.read(name))
        for index, identifier in enumerate(order):
            file = packages[identifier]
            archive.write(file, f"packages/{index:02d}-{file.name}")
    return bundle


def main():
    components = {path.parent.name: path.parent for path in sorted(COMPONENTS.glob("*/package.json"))}
    choices = [*components, MANAGER_ID]
    parser = argparse.ArgumentParser()
    parser.add_argument("--early-access", action="store_true", help=argparse.SUPPRESS)
    parser.add_argument("--out", required=True, type=Path)
    selection = parser.add_mutually_exclusive_group()
    selection.add_argument("--component", action="append", choices=choices, help="Build a component. Repeat to select several.")
    selection.add_argument("--offline-bundle", action="store_true", help="Bundle the manager and all repository mod packages")
    selection.add_argument("--offline-game", type=Path, metavar="LEGACY_PATH", help="Compatibility alias for --offline-bundle; content comes from the repository")
    parser.add_argument("--asset-cache", type=Path, help="Directory containing verified release archives (default: OUT/.release-assets)")
    parser.add_argument("--source-bundle", type=Path, help="Original v2.80 archive as an alternative source of the Steam bootstrap files")
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    cache = args.asset_cache or args.out / ".release-assets"
    wanted = args.component or choices
    assets = {
        identifier: build_manager(args.out, cache, args.source_bundle) if identifier == MANAGER_ID
        else build_component(args.out, components[identifier], cache)
        for identifier in dict.fromkeys(wanted)
    }
    notes = []
    for identifier, path in assets.items():
        if identifier != MANAGER_ID:
            data = json.loads(path.with_suffix(".json").read_text(encoding="utf-8"))
            meta = json.loads((components[identifier] / "package.json").read_text(encoding="utf-8"))["metadata"]
            for dep, minimum in meta.get("minimum_versions", {}).items():
                if dep not in meta.get("requires", []) or not re.fullmatch(r"\d+\.\d+\.\d+", minimum):
                    raise ValueError(f"Invalid minimum version for {dep}")
                notes.append(f"<!-- defilade:requires {path.stem} {dep}--{minimum} -->")
            notes.append(f"<!-- defilade:versions {path.stem} {data['game_app_id']} {data['game_versions']} -->")
            notes.append(f"<!-- defilade:builds {path.stem} {','.join(data['builds'])} -->")
    if notes:
        (args.out / "release-builds.md").write_text("\n".join(notes) + "\n", encoding="utf-8")
    if args.offline_bundle or args.offline_game is not None:
        print(offline_bundle(args.out, assets, "-EA"))
    print("\n".join(str(asset) for asset in assets.values()))


if __name__ == "__main__":
    main()
