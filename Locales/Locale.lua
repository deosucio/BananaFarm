local _, ns = ...

ns.Locales = ns.Locales or {}
ns.currentLocale = "enUS"

ns.L = setmetatable({}, {
    __index = function(_, key)
        return key
    end,
})

function ns:RegisterLocale(localeCode, strings)
    if not localeCode or type(strings) ~= "table" then
        return
    end
    ns.Locales[localeCode] = ns.Locales[localeCode] or {}
    for k, v in pairs(strings) do
        ns.Locales[localeCode][k] = v
    end
end

local function ResolveClientLocale()
    local clientLocale = (type(GetLocale) == "function" and GetLocale()) or "enUS"
    if clientLocale == "esMX" and not ns.Locales["esMX"] then
        return "esES"
    end
    if ns.Locales[clientLocale] then
        return clientLocale
    end
    return "enUS"
end

function ns:ApplyLocale(localeSetting)
    for k in pairs(ns.L) do
        ns.L[k] = nil
    end

    -- Base fallback is always enUS
    local base = ns.Locales["enUS"]
    if base then
        for k, v in pairs(base) do
            ns.L[k] = v
        end
    end

    local target = localeSetting or "enUS"
    if target == "auto" then
        target = ResolveClientLocale()
    end

    if target ~= "enUS" and ns.Locales[target] then
        for k, v in pairs(ns.Locales[target]) do
            ns.L[k] = v
        end
        ns.currentLocale = target
    else
        ns.currentLocale = "enUS"
    end

    if ns.OnLocaleChanged then
        ns:OnLocaleChanged()
    end
end
