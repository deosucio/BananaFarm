#!/usr/bin/env python3
"""
Static multi-version WoW compatibility auditor for BananaFarm.

Inspects BananaFarm.toc and all runtime Lua files for cross-flavor
compatibility risks across Forever, Classic Era, TBC, Cata, MoP, and Retail
(The War Within 11.x & Midnight 12.x).
"""

from __future__ import annotations

import re
import sys
from dataclasses import dataclass
from pathlib import Path

ADDON_NAME = "BananaFarm"
TOC_FILENAME = f"{ADDON_NAME}.toc"
RUNTIME_DIRS = ("Core", "Locales", "Modules", "UI")


@dataclass
class Finding:
    severity: str  # HIGH, MEDIUM, INFO
    category: str
    flavors: str
    path: str
    line: int
    snippet: str
    advice: str


def find_repo_root() -> Path:
    cwd = Path.cwd().resolve()
    if (cwd / TOC_FILENAME).is_file():
        return cwd
    script_root = Path(__file__).resolve().parents[4]
    if (script_root / TOC_FILENAME).is_file():
        return script_root
    raise SystemExit(f"ERROR: Could not locate {TOC_FILENAME} from {cwd}")


def classify_interface(iface: int) -> str:
    if 16000 <= iface < 20000:
        return "WoW Forever (PRIMARY)"
    if 11000 <= iface < 16000:
        return "Classic Era / Anniversary"
    if 20000 <= iface < 30000:
        return "TBC Classic"
    if 30000 <= iface < 40000:
        return "WotLK Classic"
    if 40000 <= iface < 50000:
        return "Cataclysm Classic"
    if 50000 <= iface < 60000:
        return "MoP Classic"
    if 110000 <= iface < 120000:
        return "Retail (The War Within 11.x)"
    if iface >= 120000:
        return "Retail (Midnight 12.x)"
    return "Other / Unknown"


def parse_toc_interfaces(toc_path: Path) -> list[int]:
    interfaces: list[int] = []
    for raw in toc_path.read_text(encoding="utf-8").splitlines():
        m = re.match(r"^##\s*Interface\s*:\s*(.+)$", raw.strip(), re.IGNORECASE)
        if m:
            for part in m.group(1).split(","):
                part = part.strip()
                if part.isdigit():
                    interfaces.append(int(part))
    return interfaces


def strip_lua_comment(line: str) -> str:
    idx = line.find("--")
    if idx != -1:
        return line[:idx]
    return line


def audit_lua_file(path: Path, root: Path) -> list[Finding]:
    findings: list[Finding] = []
    rel = path.relative_to(root).as_posix()
    lines = path.read_text(encoding="utf-8").splitlines()
    full_text = "\n".join(lines)

    has_secret_guard = "issecretvalue" in full_text

    for lineno, raw_line in enumerate(lines, start=1):
        code = strip_lua_comment(raw_line)
        if not code.strip():
            continue

        # 1. Raw :RegisterEvent outside Core/Init.lua (not pcall-protected)
        if rel != "Core/Init.lua" and re.search(r"(?<!\bns):RegisterEvent\s*\(", code):
            findings.append(
                Finding(
                    severity="HIGH",
                    category="Unprotected Event Registration",
                    flavors="All non-Forever flavors",
                    path=rel,
                    line=lineno,
                    snippet=raw_line.strip(),
                    advice="Use ns:RegisterEvent() (pcall-guarded) instead of raw :RegisterEvent().",
                )
            )

        # 2. Legacy bag APIs without C_Container fallback in file
        if re.search(r"\bGetContainer(NumSlots|ItemInfo|ItemLink|ItemCooldown)\b", code):
            if "C_Container" not in full_text:
                findings.append(
                    Finding(
                        severity="HIGH",
                        category="Removed Legacy Bag API",
                        flavors="Retail 10.0+ (TWW / Midnight)",
                        path=rel,
                        line=lineno,
                        snippet=raw_line.strip(),
                        advice="Use (C_Container and C_Container.GetContainer*) or GetContainer*.",
                    )
                )

        # 3. Legacy item APIs without C_Item fallback in file
        if re.search(r"\bGetItemInfo(Instant)?\s*\(", code):
            if "C_Item" not in full_text:
                findings.append(
                    Finding(
                        severity="MEDIUM",
                        category="Deprecated Legacy Item API",
                        flavors="Retail 11.0+ / Midnight",
                        path=rel,
                        line=lineno,
                        snippet=raw_line.strip(),
                        advice="Prefer (C_Item and C_Item.GetItemInfo*) or GetItemInfo*.",
                    )
                )

        # 4. Legacy AddOn metadata APIs without C_AddOns fallback in file
        if re.search(r"\b(GetAddOnMetadata|IsAddOnLoaded|LoadAddOn)\b", code):
            if "C_AddOns" not in full_text:
                findings.append(
                    Finding(
                        severity="HIGH",
                        category="Removed Legacy AddOn API",
                        flavors="Retail 11.0+ / Midnight",
                        path=rel,
                        line=lineno,
                        snippet=raw_line.strip(),
                        advice="Use (C_AddOns and C_AddOns.<Fn>) or <Fn>.",
                    )
                )

        # 5. Removed Retail globals: GetSpellInfo, GetMouseFocus
        if re.search(r"\bGetSpellInfo\s*\(", code) and "C_Spell" not in code:
            findings.append(
                Finding(
                    severity="HIGH",
                    category="Removed Global API (GetSpellInfo)",
                    flavors="Retail 11.0+ / Midnight",
                    path=rel,
                    line=lineno,
                    snippet=raw_line.strip(),
                    advice="Use C_Spell.GetSpellInfo fallback on Retail.",
                )
            )
        if re.search(r"\bGetMouseFocus\s*\(", code) and "GetMouseFoci" not in code:
            findings.append(
                Finding(
                    severity="HIGH",
                    category="Removed Global API (GetMouseFocus)",
                    flavors="Retail 11.0+ / Midnight",
                    path=rel,
                    line=lineno,
                    snippet=raw_line.strip(),
                    advice="Use GetMouseFoci fallback on Retail 11.0+.",
                )
            )

        # 6. InterfaceOptions_AddCategory without Settings fallback in file
        if re.search(r"\bInterfaceOptions_AddCategory\b", code):
            if "Settings.RegisterCanvasLayoutCategory" not in full_text:
                findings.append(
                    Finding(
                        severity="HIGH",
                        category="Removed Options API",
                        flavors="Retail 11.0+ / Midnight",
                        path=rel,
                        line=lineno,
                        snippet=raw_line.strip(),
                        advice="Use Settings.RegisterCanvasLayoutCategory when available.",
                    )
                )

        # 7. OnTooltipSetUnit / OnTooltipSetItem without TooltipDataProcessor in file
        if re.search(r"OnTooltipSet(Unit|Item)", code):
            if "TooltipDataProcessor" not in full_text:
                findings.append(
                    Finding(
                        severity="HIGH",
                        category="Removed Tooltip Script",
                        flavors="Retail 10.0.2+ (TWW / Midnight)",
                        path=rel,
                        line=lineno,
                        snippet=raw_line.strip(),
                        advice="Use TooltipDataProcessor.AddTooltipPostCall with HookScript fallback.",
                    )
                )

        # 8. SetBackdrop without BackdropTemplate anywhere in file
        if re.search(r":SetBackdrop\s*\(", code):
            if "BackdropTemplate" not in full_text:
                findings.append(
                    Finding(
                        severity="HIGH",
                        category="Missing BackdropTemplate Mixin",
                        flavors="Retail / Modern Classic",
                        path=rel,
                        line=lineno,
                        snippet=raw_line.strip(),
                        advice="Ensure frames calling :SetBackdrop use 'BackdropTemplate' when BackdropTemplateMixin exists.",
                    )
                )

        # 9. Retail 12.0+ (Midnight) Secret Values: UnitHealth / UnitHealthMax / UnitPower
        if re.search(r"\b(UnitHealth|UnitHealthMax|UnitPower|UnitPowerMax)\s*\(", code):
            if not has_secret_guard:
                findings.append(
                    Finding(
                        severity="MEDIUM",
                        category="Midnight Secret Value Risk (Unit Health/Power)",
                        flavors="Retail Midnight (12.0+)",
                        path=rel,
                        line=lineno,
                        snippet=raw_line.strip(),
                        advice="Guard with issecretvalue() before comparisons/math, or disable this sub-feature on Retail 12.0+ while keeping Forever intact.",
                    )
                )

        # 10. Retail 12.0+ Secret Values: CHAT_MSG_* handlers without issecretvalue guard
        if re.search(r"CHAT_MSG_(COMBAT_XP_GAIN|LOOT|MONEY|COMBAT_HONOR_GAIN)", code):
            if not has_secret_guard:
                findings.append(
                    Finding(
                        severity="INFO",
                        category="Midnight Secret String Check (CHAT_MSG_*)",
                        flavors="Retail Midnight (12.0+)",
                        path=rel,
                        line=lineno,
                        snippet=raw_line.strip(),
                        advice="Verify message string with `issecretvalue and issecretvalue(msg)` before pattern matching.",
                    )
                )

        # 11. Hardcoded Classic level cap or Classic-only XP formula assumptions
        if re.search(r"\bUnitLevel\s*\(\s*[\"']player[\"']\s*\)\s*(>=|==)\s*60\b", code):
            findings.append(
                Finding(
                    severity="MEDIUM",
                    category="Hardcoded Level 60 Cap",
                    flavors="TBC / Cata / MoP / Retail",
                    path=rel,
                    line=lineno,
                    snippet=raw_line.strip(),
                    advice="Use GetMaxLevelForPlayerExpansion() / MAX_PLAYER_LEVEL instead of hardcoded 60.",
                )
            )

    return findings


def main() -> int:
    root = find_repo_root()
    toc_path = root / TOC_FILENAME
    interfaces = parse_toc_interfaces(toc_path)

    print(f"=== WoW Multi-Version Compatibility Audit: {ADDON_NAME} ===\n")
    print("Declared ## Interface targets:")
    by_flavor: dict[str, list[int]] = {}
    for iface in interfaces:
        by_flavor.setdefault(classify_interface(iface), []).append(iface)
    for flavor, nums in by_flavor.items():
        print(f"  - {flavor}: {', '.join(str(n) for n in nums)}")

    all_findings: list[Finding] = []
    lua_count = 0
    for dirname in RUNTIME_DIRS:
        dir_path = root / dirname
        if not dir_path.is_dir():
            continue
        for lua_file in sorted(dir_path.rglob("*.lua")):
            lua_count += 1
            all_findings.extend(audit_lua_file(lua_file, root))

    print(f"\nScanned {lua_count} Lua files across {', '.join(RUNTIME_DIRS)}/.\n")

    if not all_findings:
        print("OK: No static compatibility issues detected.")
        return 0

    order = {"HIGH": 0, "MEDIUM": 1, "INFO": 2}
    all_findings.sort(key=lambda f: (order.get(f.severity, 9), f.path, f.line))

    counts = {"HIGH": 0, "MEDIUM": 0, "INFO": 0}
    for f in all_findings:
        counts[f.severity] = counts.get(f.severity, 0) + 1

    print(
        f"Findings: {counts['HIGH']} HIGH, {counts['MEDIUM']} MEDIUM, {counts['INFO']} INFO\n"
    )
    for f in all_findings:
        print(f"[{f.severity}] {f.category} ({f.flavors})")
        print(f"  Location: {f.path}:{f.line}")
        print(f"  Code:     {f.snippet}")
        print(f"  Advice:   {f.advice}\n")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
