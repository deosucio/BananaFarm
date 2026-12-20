---
name: publish-release
description: >-
  Publishes a new release of the BananaFarm World of Warcraft addon for
  CurseForge. Use this skill when the user asks to release, publish, package,
  or prepare a new version of the addon — including bumping versions, building
  the CurseForge ZIP package, generating the versioned CurseForge description,
  writing release notes, updating the release registry, uploading the release
  automatically to CurseForge via API, and syncing the commit and tag to GitHub.
---

# Publish Release (BananaFarm — CurseForge)

Use this workflow to prepare a complete, verified CurseForge release for **BananaFarm**.

For formatting rules, CurseForge description structure, and release-note conventions, read [references/release-formats.md](./references/release-formats.md).

---

## Workflow Steps

### 1. Gather Context & Confirm Target Version

1. Read the current version in both locations:
   - `BananaFarmDev.toc` (`## Version: ...`) — the local workspace TOC matching the `BananaFarmDev` folder name
   - `Core/Init.lua` (`ns.VERSION = "..."`)
2. Inspect all changes since the previous release:
   - Run `git status -s`, `git diff`, and `git log -n 10 --oneline` (or diff against the last release commit/tag).
   - Check `_Release/ScreenShots/links.txt` to see if new CurseForge CDN screenshot URLs are available.
   - Check `_Release/Release Notes.txt` to see what was already shipped in the previous version.
3. Determine the new semantic version (`MAJOR.MINOR.PATCH`). If the user did not specify one, propose the appropriate version bump based on the scope of changes and confirm before modifying files.

### 2. Bump Version Metadata

Update the version string in **both** files so they match `<version>` exactly:

- `BananaFarmDev.toc` → `## Version: <version>`
- `Core/Init.lua` → `ns.VERSION = "<version>"`

If WoW client interface versions changed, verify `## Interface:` in `BananaFarmDev.toc`.

### 3. Build & Validate the CurseForge ZIP Packages

Run the packaging helper script from the repository root (builds **both** `BananaFarm` and `XPTrackerForever` packages by default; pass `--target BananaFarm` or `--target XPTrackerForever` to build only one):

```bash
python3 .agents/skills/publish-release/scripts/package_release.py --version <version>
```

What the script enforces:
- Auto-detects the workspace `.toc` matching the folder name (`BananaFarmDev.toc`) and verifies both it and `Core/Init.lua` declare `<version>`.
- Verifies every non-comment file listed in `BananaFarmDev.toc` exists on disk and warns about unreferenced `.lua` files.
- Packages **only** runtime addon files (`BananaFarmDev.toc`, `Core/`, `Locales/`, `Media/`, `Modules/`, `UI/`) into two ZIP archives:
  - `_Release/Version/BananaFarm-<version>.zip` — rooted under `BananaFarm/`, renaming `BananaFarmDev.toc` to `BananaFarm/BananaFarm.toc`.
  - `_Release/Version/XPTrackerForever-<version>.zip` — rooted under `XPTrackerForever/`, renaming `BananaFarmDev.toc` to `XPTrackerForever/XPTrackerForever.toc`, rewriting `## IconTexture:` to `Interface\AddOns\XPTrackerForever\Media\Icon`, removing self-reference from `## OptionalDeps:`, and preserving `## Title: Banana Farm` plus `BananaFarmDB`/`XPTrackerForeverDB` SavedVariables so existing `XPTrackerForever` users seamlessly keep their stats.
- Excludes all non-runtime files (`.git/`, `.agents/`, `_Release/`, `dist/`, `README.md`, `Pendiente de Implementar.txt`, hidden/temp files).
- Runs ZIP integrity checks on both archives.

If the script reports any error or missing `.toc` file, stop and fix it before continuing.

### 4. Generate the CurseForge Description

1. Read the most recent file in `_Release/Descriptions/` (e.g., `_Release/Descriptions/curseforge-description-0.4.0.md`), `_Release/Distribution details.txt`, and `_Release/ScreenShots/links.txt`.
2. Create `_Release/Descriptions/curseforge-description-<version>.md` in **English Markdown** (CurseForge format).
3. Update feature highlights, module sections, and the `/bfarm` slash commands table to accurately reflect `<version>`.
4. Embed only verified image URLs from `_Release/ScreenShots/links.txt` — never invent or guess screenshot URLs. If new screenshots exist in `links.txt` that match new/updated features, integrate them into the appropriate sections.

### 5. Write Release Notes & Update the Release Registry

1. Draft a concise, user-facing **English** release note block for `<version>` following the format in [references/release-formats.md](./references/release-formats.md) (`v<version> — <Short Headline>` with `+` / `*` / `-` bullet points).
2. Update the cumulative release registry at `_Release/Release Notes.txt` by **prepending** the new version block at the top of the file (separated by `=======`), preserving all previous version entries intact.
3. Check whether `_Release/Distribution details.txt` (Summary) still accurately reflects the addon; update only if a major capability changed.

### 6. Upload the Releases Automatically to CurseForge

Use the upload script in `_Release/Upload Curseforge/upload_curseforge.py` (reads `CURSEFORGE_API_TOKEN`, `CURSEFORGE_PROJECT_ID`, and `CURSEFORGE_PROJECT_ID_XPTRACKER` from `.env` — never print or expose the token). By default (`--target all`) it uploads to **both** CurseForge projects (`BananaFarm` and `XPTrackerForever`) using the same Banana Farm display name and changelog.

1. **Run a dry-run first** to verify `.env` credentials, both ZIP files, and extracted changelog:
   ```bash
   python3 "_Release/Upload Curseforge/upload_curseforge.py" --version <version> --dry-run
   ```
2. **Confirm with the user** before executing the live upload (unless the user already explicitly requested immediate upload to CurseForge in the same prompt).
3. **Execute the live upload (both projects):**
   ```bash
   python3 "_Release/Upload Curseforge/upload_curseforge.py" --version <version>
   ```
   - Automatically maps `## Interface:` values from `BananaFarmDev.toc` to CurseForge `gameVersions` IDs via `/api/game/versions`.
   - Uploads `_Release/Version/BananaFarm-<version>.zip` to `CURSEFORGE_PROJECT_ID` and `_Release/Version/XPTrackerForever-<version>.zip` to `CURSEFORGE_PROJECT_ID_XPTRACKER`, both with the `v<version>` changelog **plus the 3 previous version entries** from `_Release/Release Notes.txt` (`--previous-versions 3` by default) and display name `BananaFarm v<version>`.
   - Returns the published CurseForge File ID and URL for each project.
4. **Update Project Description Pages on CurseForge (for `X.Y.0` releases):**
   - CurseForge's Upload API only uploads the ZIP and changelog — it has no endpoint to update the main project Description page.
   - Whenever `<version>` is a major or minor feature release (`MAJOR.MINOR.0`, i.e. `PATCH == 0` such as `1.5.0` or `2.0.0`), **delegate to the `browser` subagent** to update the main Description page on **both** CurseForge projects (`BananaFarm` / project ID `CURSEFORGE_PROJECT_ID` and `XPTrackerForever` / project ID `CURSEFORGE_PROJECT_ID_XPTRACKER`) via the CurseForge Author Dashboard (`https://authors.curseforge.com`), replacing the description with the full Markdown contents of `_Release/Descriptions/curseforge-description-<version>.md` and saving both. (If the browser is not signed in to CurseForge, pause and ask the user to log in, then resume the same browser subagent).
   - For patch releases (`PATCH > 0`, e.g. `1.4.2`), skip updating the web Description pages unless the user explicitly asks for it.

### 7. Commit Release, Create Git Tag & Sync with GitHub

After verifying all release artifacts and completing the CurseForge uploads:

1. Stage all release and addon changes (`BananaFarmDev.toc`, `Core/Init.lua`, `_Release/Version/BananaFarm-<version>.zip`, `_Release/Version/XPTrackerForever-<version>.zip`, `_Release/Descriptions/curseforge-description-<version>.md`, `_Release/Release Notes.txt`, and any related addon updates — **never** stage `.env` or any secret/credential files).
2. Create the release commit:
   ```bash
   git commit -m "release: v<version>"
   ```
3. Create an annotated git tag for the version:
   ```bash
   git tag -a v<version> -m "Release v<version>"
   ```
4. Push the commit and tags to GitHub so the remote repository stays in sync with every published CurseForge release:
   ```bash
   git push && git push --tags
   ```

### 8. Final Validation & Handoff

Verify all artifacts exist and are consistent:
- `_Release/Version/BananaFarm-<version>.zip` and `_Release/Version/XPTrackerForever-<version>.zip` exist and passed integrity checks.
- `_Release/Descriptions/curseforge-description-<version>.md` exists and has valid markdown & image links.
- `_Release/Release Notes.txt` contains the new `v<version>` entry at the top.
- `BananaFarmDev.toc` and `Core/Init.lua` both match `<version>`.
- CurseForge uploads succeeded for both projects (with File IDs & URLs) or dry-run is ready if awaiting confirmation.
- For `MAJOR.MINOR.0` releases (`PATCH == 0`), both CurseForge project Description pages were updated via the `browser` subagent (or clearly noted if awaiting user login).
- Release commit and `v<version>` git tag have been created and pushed to GitHub (`origin`).

In your final response to the user:
1. Provide clickable links to both generated ZIPs, the Description file, updated `_Release/Release Notes.txt`, and both CurseForge file URLs (once uploaded).
2. Include the ready-to-paste CurseForge Release Note block (`v<version>` plus the 3 previous versions) in a fenced code block (as backup) and confirm whether both CurseForge Description pages were updated (for `X.Y.0` releases).
3. Confirm the commit hash, `v<version>` tag, and that changes were pushed to GitHub.
