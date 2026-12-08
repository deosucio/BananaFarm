local _, ns = ...

local Format = {}
ns.Format = Format

function Format.Number(n)
    n = math.floor((n or 0) + 0.5)
    if BreakUpLargeNumbers then
        return BreakUpLargeNumbers(n)
    end
    local formatted = tostring(n)
    while true do
        local k
        formatted, k = formatted:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
        if k == 0 then
            break
        end
    end
    return formatted
end

function Format.Time(seconds)
    seconds = math.max(0, math.floor(seconds or 0))
    local hours = math.floor(seconds / 3600)
    local mins = math.floor((seconds % 3600) / 60)
    local secs = seconds % 60
    return string.format("%02d:%02d:%02d", hours, mins, secs)
end

function Format.Duration(seconds)
    seconds = math.max(0, math.floor((seconds or 0) + 0.5))
    local hours = math.floor(seconds / 3600)
    local mins = math.floor((seconds % 3600) / 60)
    local secs = seconds % 60
    if hours > 0 then
        return string.format("%dh %02dm", hours, mins)
    elseif mins > 0 then
        return string.format("%dm %02ds", mins, secs)
    else
        return string.format("%ds", secs)
    end
end

function Format.LongTime(seconds)
    seconds = math.max(0, math.floor(seconds or 0))
    local days = math.floor(seconds / 86400)
    local hours = math.floor((seconds % 86400) / 3600)
    local mins = math.floor((seconds % 3600) / 60)
    local secs = seconds % 60
    if days > 0 then
        return string.format("%dd %dh %02dm %02ds", days, hours, mins, secs)
    elseif hours > 0 then
        return string.format("%dh %02dm %02ds", hours, mins, secs)
    elseif mins > 0 then
        return string.format("%dm %02ds", mins, secs)
    else
        return string.format("%ds", secs)
    end
end

local MEDIA_BASE = "Interface\\AddOns\\" .. (ns.addonName or "BananaFarm") .. "\\Media\\"

local COIN_ICONS = {
    custom = {
        gold = "|T" .. MEDIA_BASE .. "CoinGold:12:12:1:0|t",
        silver = "|T" .. MEDIA_BASE .. "CoinSilver:12:12:1:0|t",
        copper = "|T" .. MEDIA_BASE .. "CoinCopper:12:12:1:0|t",
    },
    wow = {
        gold = "|TInterface\\MoneyFrame\\UI-GoldIcon:12:12:1:0|t",
        silver = "|TInterface\\MoneyFrame\\UI-SilverIcon:12:12:1:0|t",
        copper = "|TInterface\\MoneyFrame\\UI-CopperIcon:12:12:1:0|t",
    },
}

Format.COIN_GOLD = COIN_ICONS.custom.gold
Format.COIN_SILVER = COIN_ICONS.custom.silver
Format.COIN_COPPER = COIN_ICONS.custom.copper

function Format.GetCoinIcons(style)
    local key = style or (ns.DB and ns.DB:GetCoinIconStyle()) or "custom"
    return COIN_ICONS[key] or COIN_ICONS.custom
end

function Format.GetCoinIcon(kind, style)
    local icons = Format.GetCoinIcons(style)
    return icons[kind] or ""
end

-- Formats copper into gold/silver/copper with coin icons (custom or WoW default)
function Format.Money(copper, showSign)
    copper = math.floor((copper or 0) + 0.5)
    local isNegative = copper < 0
    local absCopper = math.abs(copper)

    local gold = math.floor(absCopper / 10000)
    local silver = math.floor((absCopper % 10000) / 100)
    local cop = absCopper % 100

    local icons = Format.GetCoinIcons()
    local parts = {}
    if gold > 0 then
        table.insert(parts, string.format("%s%s", Format.Number(gold), icons.gold))
    end
    if gold > 0 or silver > 0 then
        table.insert(parts, string.format("%d%s", silver, icons.silver))
    end
    table.insert(parts, string.format("%d%s", cop, icons.copper))

    local text = table.concat(parts, " ")
    if isNegative then
        return "-" .. text
    elseif showSign and copper > 0 then
        return "+" .. text
    end
    return text
end
