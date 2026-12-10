#!/usr/bin/env python3
"""
Package BananaFarm into CurseForge-ready ZIP archives.

Outputs (by default, both targets):
    _Release/Version/BananaFarm-<version>.zip         (rooted under BananaFarm/)
    _Release/Version/XPTrackerForever-<version>.zip   (rooted under XPTrackerForever/)
"""

from __future__ import annotations

import argparse
import os
import re
import sys
import zipfile
from pathlib import Path

PRIMARY_ADDON_NAME = "BananaFarm"
LEGACY_ADDON_NAME = "XPTrackerForever"
ALL_TARGETS = (PRIMARY_ADDON_NAME, LEGACY_ADDON_NAME)
RELEASE_TOC_FILENAME = f"{PRIMARY_ADDON_NAME}.toc"
INIT_RELPATH = Path("Core") / "Init.lua"
RUNTIME_DIRS = ("Core", "Locales", "Media", "Modules", "UI")
IGNORED_FILENAMES = {".DS_Store", "Thumbs.db", "desktop.ini"}
IGNORED_SUFFIXES = (".bak", ".tmp", ".orig", ".swp", "~")


def find_repo_root() -> tuple[Path, Path]:
    for candidate in (Path.cwd().resolve(), Path(__file__).resolve().parents[4]):
        folder_toc = candidate / f"{candidate.name}.toc"
        if folder_toc.is_file():
            return candidate, folder_toc
        release_toc = candidate / RELEASE_TOC_FILENAME
        if release_toc.is_file():
            return candidate, release_toc
        dev_toc = candidate / f"{PRIMARY_ADDON_NAME}Dev.toc"
        if dev_toc.is_file():
            return candidate, dev_toc
    raise SystemExit(
        f"ERROR: Could not locate <folder>.toc or {RELEASE_TOC_FILENAME} from {Path.cwd().resolve()}"
    )


def read_toc_info(toc_path: Path) -> tuple[str | None, list[str]]:
    version = None
    declared_files: list[str] = []
    for raw_line in toc_path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line:
            continue
        if line.startswith("##"):
            m = re.match(r"^##\s*Version\s*:\s*(.+?)\s*$", line, re.IGNORECASE)
            if m:
                version = m.group(1)
            continue
        if line.startswith("#"):
            continue
        declared_files.append(line.replace("\\", "/"))
    return version, declared_files


def read_init_version(init_path: Path) -> str | None:
    content = init_path.read_text(encoding="utf-8")
    m = re.search(r'ns\.VERSION\s*=\s*"([^"]+)"', content)
    return m.group(1) if m else None


def collect_runtime_files(root: Path, toc_path: Path) -> list[Path]:
    files: list[Path] = [toc_path]
    for dirname in RUNTIME_DIRS:
        dir_path = root / dirname
        if not dir_path.is_dir():
            continue
        for current_root, dirnames, filenames in os.walk(dir_path):
            dirnames[:] = sorted(d for d in dirnames if not d.startswith("."))
            for fname in sorted(filenames):
                if fname.startswith(".") or fname in IGNORED_FILENAMES:
                    continue
                if fname.endswith(IGNORED_SUFFIXES):
                    continue
                files.append(Path(current_root) / fname)
    return sorted(files, key=lambda p: p.relative_to(root).as_posix())


def get_arcname(fpath: Path, root: Path, toc_path: Path, target_addon: str) -> str:
    if fpath == toc_path:
        return f"{target_addon}/{target_addon}.toc"
    return f"{target_addon}/{fpath.relative_to(root).as_posix()}"


def render_toc_for_target(toc_path: Path, target_addon: str) -> str:
    raw = toc_path.read_text(encoding="utf-8")
    if target_addon == PRIMARY_ADDON_NAME:
        return raw

    out_lines: list[str] = []
    for line in raw.splitlines():
        if re.match(r"^##\s*IconTexture\s*:", line, re.IGNORECASE):
            line = re.sub(
                r"Interface\\AddOns\\[^\\]+\\",
                f"Interface\\\\AddOns\\\\{target_addon}\\\\",
                line,
                flags=re.IGNORECASE,
            )
        elif re.match(r"^##\s*OptionalDeps\s*:", line, re.IGNORECASE):
            prefix, deps_raw = line.split(":", 1)
            deps = [d.strip() for d in deps_raw.split(",") if d.strip()]
            deps = [d for d in deps if d.lower() != target_addon.lower()]
            if deps:
                line = f"{prefix}: {', '.join(deps)}"
            else:
                continue
        out_lines.append(line)

    trailing_newline = "\n" if raw.endswith("\n") else ""
    return "\n".join(out_lines) + trailing_newline


def build_target_zip(
    root: Path,
    toc_path: Path,
    runtime_files: list[Path],
    target_addon: str,
    target_version: str,
    dry_run: bool,
    force: bool,
) -> int:
    source_toc_name = toc_path.name
    target_toc_name = f"{target_addon}.toc"
    output_dir = root / "_Release" / "Version"
    output_zip = output_dir / f"{target_addon}-{target_version}.zip"

    print(f"Addon:   {target_addon}")
    print(f"TOC:     {source_toc_name} -> {target_addon}/{target_toc_name}")
    print(f"Version: {target_version} (verified in {source_toc_name} & {INIT_RELPATH})")
    print(f"Files:   {len(runtime_files)}")
    print(f"Target:  {output_zip.relative_to(root)}")

    if dry_run:
        print(f"\n[DRY RUN] Files that would be packaged for {target_addon}:")
        for fpath in runtime_files:
            arcname = get_arcname(fpath, root, toc_path, target_addon)
            print(f"  {arcname}")
        return 0

    if output_zip.exists() and not force:
        print(
            f"ERROR: {output_zip.relative_to(root)} already exists. Pass --force to overwrite.",
            file=sys.stderr,
        )
        return 1

    output_dir.mkdir(parents=True, exist_ok=True)
    rendered_toc = render_toc_for_target(toc_path, target_addon)

    with zipfile.ZipFile(output_zip, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
        for fpath in runtime_files:
            arcname = get_arcname(fpath, root, toc_path, target_addon)
            if fpath == toc_path:
                zf.writestr(arcname, rendered_toc.encode("utf-8"))
            else:
                zf.write(fpath, arcname=arcname)

    with zipfile.ZipFile(output_zip, "r") as zf:
        bad_file = zf.testzip()
        if bad_file is not None:
            print(f"ERROR: ZIP integrity check failed on {bad_file}", file=sys.stderr)
            return 1
        names = zf.namelist()
        expected_toc_arc = f"{target_addon}/{target_toc_name}"
        if expected_toc_arc not in names:
            print(f"ERROR: {expected_toc_arc} missing from archive", file=sys.stderr)
            return 1
        if source_toc_name != target_toc_name and f"{target_addon}/{source_toc_name}" in names:
            print(
                f"ERROR: Unexpected dev TOC {target_addon}/{source_toc_name} found in archive",
                file=sys.stderr,
            )
            return 1
        if not all(n.startswith(f"{target_addon}/") for n in names):
            print("ERROR: Archive contains entries outside root addon folder", file=sys.stderr)
            return 1
        archived_toc = zf.read(expected_toc_arc).decode("utf-8")
        if f"Interface\\AddOns\\{target_addon}\\Media\\Icon" not in archived_toc:
            print(
                f"ERROR: IconTexture in {expected_toc_arc} does not reference {target_addon}",
                file=sys.stderr,
            )
            return 1

    size_kb = output_zip.stat().st_size / 1024
    print(f"OK: Created {output_zip.relative_to(root)} ({len(runtime_files)} files, {size_kb:.1f} KB)")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Build CurseForge-ready ZIP packages for BananaFarm and XPTrackerForever."
    )
    parser.add_argument(
        "--version",
        help="Expected release version (e.g. 1.1.0). Defaults to version in .toc.",
    )
    parser.add_argument(
        "--target",
        choices=("all", PRIMARY_ADDON_NAME, LEGACY_ADDON_NAME),
        default="all",
        help="Which addon package(s) to build (default: all).",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Validate versions and list files without writing ZIPs.",
    )
    parser.add_argument(
        "--force",
        action="store_true",
        help="Overwrite existing ZIP(s) for the same version if they already exist.",
    )
    args = parser.parse_args()

    root, toc_path = find_repo_root()
    source_toc_name = toc_path.name
    init_path = root / INIT_RELPATH

    toc_version, declared_files = read_toc_info(toc_path)
    init_version = read_init_version(init_path)

    if not toc_version:
        print(f"ERROR: Could not find '## Version:' in {source_toc_name}", file=sys.stderr)
        return 1
    if not init_version:
        print(f"ERROR: Could not find 'ns.VERSION' in {INIT_RELPATH}", file=sys.stderr)
        return 1

    target_version = args.version or toc_version

    errors: list[str] = []
    if toc_version != target_version:
        errors.append(
            f"Version mismatch in {source_toc_name}: found '{toc_version}', expected '{target_version}'"
        )
    if init_version != target_version:
        errors.append(
            f"Version mismatch in {INIT_RELPATH}: found '{init_version}', expected '{target_version}'"
        )

    for rel in declared_files:
        if not (root / rel).is_file():
            errors.append(f"File declared in {source_toc_name} does not exist: {rel}")

    if errors:
        for err in errors:
            print(f"ERROR: {err}", file=sys.stderr)
        return 1

    runtime_files = collect_runtime_files(root, toc_path)
    runtime_rel_set = {p.relative_to(root).as_posix() for p in runtime_files}
    declared_set = set(declared_files)

    unreferenced_lua = sorted(
        rel for rel in runtime_rel_set if rel.endswith(".lua") and rel not in declared_set
    )
    if unreferenced_lua:
        print("WARNING: .lua files present on disk but not active in .toc:")
        for rel in unreferenced_lua:
            print(f"  - {rel}")

    targets = ALL_TARGETS if args.target == "all" else (args.target,)
    for idx, target_addon in enumerate(targets):
        if idx > 0:
            print()
        rc = build_target_zip(
            root=root,
            toc_path=toc_path,
            runtime_files=runtime_files,
            target_addon=target_addon,
            target_version=target_version,
            dry_run=args.dry_run,
            force=args.force,
        )
        if rc != 0:
            return rc

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
