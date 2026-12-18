#!/usr/bin/env python3
"""
Upload packaged BananaFarm release ZIP(s) to CurseForge via the WoW Upload API.

Supports publishing simultaneously to both:
  - BananaFarm       (CURSEFORGE_PROJECT_ID,           BananaFarm-<version>.zip)
  - XPTrackerForever (CURSEFORGE_PROJECT_ID_XPTRACKER, XPTrackerForever-<version>.zip)

Reads credentials from `.env` at the repository root (or environment variables):
  - CURSEFORGE_API_TOKEN            (required)
  - CURSEFORGE_PROJECT_ID           (required for BananaFarm)
  - CURSEFORGE_PROJECT_ID_XPTRACKER (required for XPTrackerForever)

API Docs:
  https://support.curseforge.com/support/solutions/articles/9000197321-curseforge-api
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
import urllib.error
import urllib.request
import uuid
from dataclasses import dataclass
from pathlib import Path

ADDON_NAME = "BananaFarm"
LEGACY_ADDON_NAME = "XPTrackerForever"
RELEASE_TOC_FILENAME = f"{ADDON_NAME}.toc"
API_BASE = "https://wow.curseforge.com/api"
PLACEHOLDER_TOKENS = {"", "XDFASE-ASDWEW", "your-curseforge-api-token-here"}


@dataclass(frozen=True)
class ReleaseTarget:
    name: str
    env_var: str
    zip_prefix: str
    slug: str | None


TARGETS: dict[str, ReleaseTarget] = {
    ADDON_NAME: ReleaseTarget(
        name=ADDON_NAME,
        env_var="CURSEFORGE_PROJECT_ID",
        zip_prefix=ADDON_NAME,
        slug="banana-farm",
    ),
    LEGACY_ADDON_NAME: ReleaseTarget(
        name=LEGACY_ADDON_NAME,
        env_var="CURSEFORGE_PROJECT_ID_XPTRACKER",
        zip_prefix=LEGACY_ADDON_NAME,
        slug=None,
    ),
}


def find_repo_root() -> tuple[Path, Path]:
    for candidate in (Path.cwd().resolve(), Path(__file__).resolve().parents[2]):
        folder_toc = candidate / f"{candidate.name}.toc"
        if folder_toc.is_file():
            return candidate, folder_toc
        release_toc = candidate / RELEASE_TOC_FILENAME
        if release_toc.is_file():
            return candidate, release_toc
        dev_toc = candidate / f"{ADDON_NAME}Dev.toc"
        if dev_toc.is_file():
            return candidate, dev_toc
    raise SystemExit(
        f"ERROR: Could not locate <folder>.toc or {RELEASE_TOC_FILENAME} from {Path.cwd().resolve()}"
    )


def load_dotenv(env_path: Path) -> dict[str, str]:
    values: dict[str, str] = {}
    if not env_path.is_file():
        return values
    for raw_line in env_path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, val = line.split("=", 1)
        key = key.strip()
        val = val.strip()
        if len(val) >= 2 and val[0] == val[-1] and val[0] in ("'", '"'):
            val = val[1:-1]
        values[key] = val
    return values


def get_env_value(dotenv: dict[str, str], key: str) -> str:
    return (os.environ.get(key) or dotenv.get(key, "")).strip()


def parse_toc(toc_path: Path) -> tuple[str | None, list[int]]:
    version = None
    interfaces: list[int] = []
    for raw in toc_path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        m_ver = re.match(r"^##\s*Version\s*:\s*(.+?)\s*$", line, re.IGNORECASE)
        if m_ver:
            version = m_ver.group(1)
        m_iface = re.match(r"^##\s*Interface\s*:\s*(.+)$", line, re.IGNORECASE)
        if m_iface:
            for part in m_iface.group(1).split(","):
                part = part.strip()
                if part.isdigit():
                    interfaces.append(int(part))
    return version, interfaces


def interface_to_version_name(iface: int) -> str:
    major = iface // 10000
    minor = (iface % 10000) // 100
    patch = iface % 100
    return f"{major}.{minor}.{patch}"


def extract_release_note(
    release_notes_path: Path,
    version: str,
    include_previous: int = 3,
) -> str | None:
    if not release_notes_path.is_file():
        return None
    text = release_notes_path.read_text(encoding="utf-8")
    entries = [sec.strip() for sec in re.split(r"(?m)^={3,}\s*$", text) if sec.strip()]
    target_re = re.compile(rf"(?m)^\s*v?{re.escape(version)}\b")
    for idx, entry in enumerate(entries):
        if target_re.search(entry):
            count = 1 + max(0, include_previous)
            selected = entries[idx : idx + count]
            return "\n\n---\n\n".join(selected)
    return None


def api_get_json(url: str, token: str) -> object:
    req = urllib.request.Request(
        url,
        headers={
            "X-Api-Token": token,
            "Accept": "application/json",
            "User-Agent": f"{ADDON_NAME}-ReleaseUploader/1.0",
        },
        method="GET",
    )
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            return json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        body = exc.read().decode("utf-8", errors="replace")
        raise SystemExit(f"ERROR: GET {url} failed with HTTP {exc.code}: {body}") from exc
    except urllib.error.URLError as exc:
        raise SystemExit(f"ERROR: Network error contacting {url}: {exc.reason}") from exc


def resolve_game_version_ids(interfaces: list[int], token: str) -> tuple[list[int], list[str], list[str]]:
    versions_data = api_get_json(f"{API_BASE}/game/versions", token)
    if not isinstance(versions_data, list):
        raise SystemExit("ERROR: Unexpected response from CurseForge /api/game/versions")

    by_name: dict[str, list[int]] = {}
    for entry in versions_data:
        name = str(entry.get("name", "")).strip()
        vid = entry.get("id")
        if name and isinstance(vid, int):
            by_name.setdefault(name, []).append(vid)

    matched_ids: list[int] = []
    matched_names: list[str] = []
    unmatched_names: list[str] = []

    seen_ids: set[int] = set()
    for iface in interfaces:
        vname = interface_to_version_name(iface)
        ids = by_name.get(vname)
        if ids:
            matched_names.append(f"{vname} (TOC {iface})")
            for vid in ids:
                if vid not in seen_ids:
                    seen_ids.add(vid)
                    matched_ids.append(vid)
        else:
            unmatched_names.append(f"{vname} (TOC {iface})")

    return matched_ids, matched_names, unmatched_names


def build_multipart(metadata_json: str, zip_path: Path) -> tuple[bytes, str]:
    boundary = f"----BananaFarmBoundary{uuid.uuid4().hex}"
    crlf = b"\r\n"
    parts: list[bytes] = []

    # Field 1: metadata
    parts.append(f"--{boundary}".encode("ascii"))
    parts.append(b'Content-Disposition: form-data; name="metadata"')
    parts.append(b"Content-Type: application/json; charset=utf-8")
    parts.append(b"")
    parts.append(metadata_json.encode("utf-8"))

    # Field 2: file
    parts.append(f"--{boundary}".encode("ascii"))
    parts.append(
        f'Content-Disposition: form-data; name="file"; filename="{zip_path.name}"'.encode("utf-8")
    )
    parts.append(b"Content-Type: application/zip")
    parts.append(b"")
    parts.append(zip_path.read_bytes())

    parts.append(f"--{boundary}--".encode("ascii"))
    parts.append(b"")

    body = crlf.join(parts)
    content_type = f"multipart/form-data; boundary={boundary}"
    return body, content_type


def upload_file(project_id: str, token: str, metadata: dict, zip_path: Path) -> dict:
    url = f"{API_BASE}/projects/{project_id}/upload-file"
    metadata_json = json.dumps(metadata, ensure_ascii=False)
    body, content_type = build_multipart(metadata_json, zip_path)

    req = urllib.request.Request(
        url,
        data=body,
        headers={
            "X-Api-Token": token,
            "Content-Type": content_type,
            "Content-Length": str(len(body)),
            "Accept": "application/json",
            "User-Agent": f"{ADDON_NAME}-ReleaseUploader/1.0",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=120) as resp:
            raw = resp.read().decode("utf-8", errors="replace")
            return json.loads(raw) if raw.strip() else {}
    except urllib.error.HTTPError as exc:
        err_body = exc.read().decode("utf-8", errors="replace")
        raise SystemExit(
            f"ERROR: CurseForge upload failed for project {project_id} with HTTP {exc.code}:\n{err_body}"
        ) from exc
    except urllib.error.URLError as exc:
        raise SystemExit(f"ERROR: Network error uploading to CurseForge: {exc.reason}") from exc


def format_file_url(target: ReleaseTarget, project_id: str, file_id: int | str) -> str:
    if target.slug:
        return f"https://www.curseforge.com/wow/addons/{target.slug}/files/{file_id}"
    return f"https://www.curseforge.com/projects/{project_id}/files/{file_id}"


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Upload packaged BananaFarm / XPTrackerForever ZIP releases to CurseForge."
    )
    parser.add_argument(
        "--version",
        help="Release version (e.g. 1.1.0). Defaults to ## Version in the workspace .toc file.",
    )
    parser.add_argument(
        "--target",
        choices=("all", ADDON_NAME, LEGACY_ADDON_NAME),
        default="all",
        help="Which CurseForge project(s) to upload to (default: all).",
    )
    parser.add_argument(
        "--zip",
        dest="zip_path",
        help="Optional custom ZIP path (only valid when --target is a single project).",
    )
    parser.add_argument(
        "--changelog-file",
        help="Optional file containing changelog text. Defaults to extracting v<version> plus previous versions from _Release/Release Notes.txt.",
    )
    parser.add_argument(
        "--previous-versions",
        type=int,
        default=3,
        help="Number of previous version entries from _Release/Release Notes.txt to include in the CurseForge changelog (default: 3).",
    )
    parser.add_argument(
        "--changelog-type",
        choices=("text", "markdown", "html"),
        default="text",
        help="CurseForge changelogType (default: text).",
    )
    parser.add_argument(
        "--release-type",
        choices=("release", "beta", "alpha"),
        default="release",
        help="CurseForge releaseType (default: release).",
    )
    parser.add_argument(
        "--display-name",
        help="Display name on CurseForge (default: BananaFarm v<version>).",
    )
    parser.add_argument(
        "--game-versions",
        help="Optional comma-separated CurseForge numeric gameVersion IDs (skips auto-lookup from .toc).",
    )
    parser.add_argument(
        "--list-versions",
        action="store_true",
        help="Fetch CurseForge WoW game versions, show which .toc interfaces match, and exit.",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Validate config, ZIP(s), and metadata without uploading to CurseForge.",
    )
    args = parser.parse_args()

    if args.zip_path and args.target == "all":
        print(
            "ERROR: --zip can only be used with a single --target (BananaFarm or XPTrackerForever).",
            file=sys.stderr,
        )
        return 1

    root, toc_path = find_repo_root()
    toc_filename = toc_path.name
    toc_version, toc_interfaces = parse_toc(toc_path)
    version = args.version or toc_version
    if not version:
        print(f"ERROR: Could not determine version from {toc_filename}. Pass --version.", file=sys.stderr)
        return 1

    dotenv = load_dotenv(root / ".env")
    token = get_env_value(dotenv, "CURSEFORGE_API_TOKEN")
    token_ok = bool(token) and token not in PLACEHOLDER_TOKENS

    if args.list_versions:
        if not token_ok:
            print("ERROR: Set a valid CURSEFORGE_API_TOKEN in .env first.", file=sys.stderr)
            return 1
        ids, matched, unmatched = resolve_game_version_ids(toc_interfaces, token)
        print(f"Matched {len(matched)} WoW versions ({len(ids)} CurseForge IDs):")
        for item in matched:
            print(f"  + {item}")
        if unmatched:
            print(f"Unmatched {len(unmatched)} TOC entries (skipped on CurseForge):")
            for item in unmatched:
                print(f"  - {item}")
        print(f"gameVersions IDs: {ids}")
        return 0

    selected_targets = (
        [TARGETS[ADDON_NAME], TARGETS[LEGACY_ADDON_NAME]]
        if args.target == "all"
        else [TARGETS[args.target]]
    )

    resolved_targets: list[tuple[ReleaseTarget, str, Path]] = []
    for target in selected_targets:
        project_id = get_env_value(dotenv, target.env_var)
        zip_path = (
            Path(args.zip_path).resolve()
            if args.zip_path
            else (root / "_Release" / "Version" / f"{target.zip_prefix}-{version}.zip")
        )
        if not zip_path.is_file():
            print(f"ERROR: ZIP file not found for {target.name}: {zip_path}", file=sys.stderr)
            return 1
        resolved_targets.append((target, project_id, zip_path))

    if args.changelog_file:
        changelog = Path(args.changelog_file).read_text(encoding="utf-8").strip()
    else:
        changelog = (
            extract_release_note(
                root / "_Release" / "Release Notes.txt",
                version,
                include_previous=args.previous_versions,
            )
            or ""
        )

    if not changelog:
        print(
            f"ERROR: No release note found for v{version} in _Release/Release Notes.txt. "
            "Add it first or pass --changelog-file.",
            file=sys.stderr,
        )
        return 1

    display_name = args.display_name or f"{ADDON_NAME} v{version}"

    game_version_ids: list[int] = []
    if args.game_versions:
        try:
            game_version_ids = [int(x.strip()) for x in args.game_versions.split(",") if x.strip()]
        except ValueError:
            print("ERROR: --game-versions must be comma-separated integers.", file=sys.stderr)
            return 1
    elif token_ok and not args.dry_run:
        game_version_ids, matched, unmatched = resolve_game_version_ids(toc_interfaces, token)
        print(f"Resolved {len(game_version_ids)} CurseForge gameVersion IDs from {toc_filename}.")
        if unmatched:
            print(f"Note: Skipped unrecognized TOC entries on CurseForge: {', '.join(unmatched)}")

    metadata = {
        "changelog": changelog,
        "changelogType": args.changelog_type,
        "displayName": display_name,
        "releaseType": args.release_type,
        "gameVersions": game_version_ids,
    }

    if args.dry_run:
        print("=== CurseForge Upload [DRY RUN] ===")
        print(f"  API Token:   {'<CONFIGURED>' if token_ok else '<MISSING or PLACEHOLDER in .env>'}")
        print(f"  TOC Targets: {', '.join(interface_to_version_name(i) for i in toc_interfaces)}")
        print("  Projects:")
        missing_any = not token_ok
        for target, project_id, zip_path in resolved_targets:
            project_ok = project_id.isdigit()
            if not project_ok:
                missing_any = True
            print(
                f"    - {target.name}: "
                f"Project ID={project_id if project_ok else f'<MISSING {target.env_var}>'} | "
                f"ZIP={zip_path.relative_to(root)} ({zip_path.stat().st_size / 1024:.1f} KB)"
            )
        print("\nMetadata payload preview (shared):")
        print(json.dumps(metadata, indent=2, ensure_ascii=False))
        if missing_any:
            print("\nNOTE: Fill in missing credentials/project IDs in .env before live upload.")
        return 0

    if not token_ok:
        print(
            "ERROR: CURSEFORGE_API_TOKEN is missing or still a placeholder in .env.",
            file=sys.stderr,
        )
        return 1
    for target, project_id, _ in resolved_targets:
        if not project_id.isdigit():
            print(
                f"ERROR: {target.env_var} must be set to a numeric CurseForge Project ID in .env.",
                file=sys.stderr,
            )
            return 1
    if not game_version_ids:
        print(
            f"ERROR: Could not resolve any CurseForge gameVersions from {toc_filename}.",
            file=sys.stderr,
        )
        return 1

    for target, project_id, zip_path in resolved_targets:
        print(f"Uploading {zip_path.name} to CurseForge project {target.name} ({project_id})...")
        result = upload_file(project_id, token, metadata, zip_path)
        file_id = result.get("id")
        print(f"OK [{target.name}]: Uploaded successfully! CurseForge File ID: {file_id}")
        if file_id:
            print(f"URL [{target.name}]: {format_file_url(target, project_id, file_id)}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
