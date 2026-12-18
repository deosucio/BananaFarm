# Release Formats & Conventions (BananaFarm)

Reference guide for CurseForge descriptions, release notes, and repository metadata.

---

## 1. Project Metadata (`_Release/Distribution details.txt`)

- **Project Name:** `Banana Farm`
- **CurseForge Slug:** `banana-farm`
- **GitHub Repository:** `TBD (update once created)`
- **Local Dev Folder / Source TOC:** `BananaFarmDev` / `BananaFarmDev.toc`
- **Release Addon Folder / ZIP TOC Name:** `BananaFarm` / `BananaFarm.toc`

---

## 2. CurseForge Description (`_Release/Descriptions/curseforge-description-<version>.md`)

- **Language:** English (GitHub-flavored Markdown compatible with CurseForge).
- **Screenshots:** Always read `_Release/ScreenShots/links.txt` and embed ONLY verified `https://media.forgecdn.net/attachments/...` URLs from that file.
- **Recommended Structure:**
  1. `# Banana Farm` + concise pitch paragraph + hero screenshot.
  2. `## Why Banana Farm?` — 4–6 punchy bullet highlights.
  3. `## Compact & Expandable HUD` — minimized/expanded modes + screenshot.
  4. Feature/Module sections (e.g., `## Dedicated Farming Sessions (/bfarm farm)`, `## Gold & Loot Valuation Module`, `## Daily Progress Charts (/bfarm progress)`, `## Experience (XP) & Quest XP Module`, plus any new major features).
  5. `## Quick Controls & Slash Commands` — markdown table of `/bfarm` commands synced with `Core/SlashCommands.lua`.
  6. `## Feedback & Source Code` — CurseForge comments + GitHub link.

---

## 3. Release Notes & Registry (`_Release/Release Notes.txt`)

- **Language:** English, concise and user-facing (ready to paste directly into CurseForge's Changelog field).
- **Entry Format:**
  ```text
  =======

  v<version> — <Short Feature Headline>
  + <New Feature Title>: <Concise user-facing description>.
  + <Another Feature / Improvement>: <Concise description>.
  * <Adjustment / Polish>: <Concise description>.
  - <Bug Fix / Removal>: <Concise description>.


  =======
  ```
- **Registry Rule:** Always **prepend** the new `v<version>` block at the top of `_Release/Release Notes.txt` (newest version first) and keep all historical entries below untouched. Avoid markdown formatting quirks that break plain-text rendering in CurseForge (keep backticks or pipes clean).
- **CurseForge Changelog Window:** When uploading to CurseForge, `upload_curseforge.py` automatically includes the current `v<version>` block **plus the 3 previous version entries** (separated by `---`) so users can see recent changes at a glance.

---

## 4. ZIP Packaging Rules (`_Release/Version/BananaFarm-<version>.zip`)

- **Root folder inside ZIP:** `BananaFarm/` (required by CurseForge and WoW `Interface/AddOns/`).
- **Included:**
  - `BananaFarmDev.toc` → packaged and renamed as `BananaFarm/BananaFarm.toc`
  - `Core/`
  - `Locales/`
  - `Media/`
  - `Modules/`
  - `UI/`
- **Excluded (never ship):**
  - `.git/`, `.agents/`, `_Release/`, `dist/`
  - `README.md`, `Pendiente de Implementar.txt`
  - Hidden files (`.DS_Store`, etc.) and backup/temp files (`*.bak`, `*.tmp`, `*~`).
