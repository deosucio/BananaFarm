local _, ns = ...

local Price = {}
ns.Price = Price

local function HasModernAuctionator()
    return type(Auctionator) == "table"
        and type(Auctionator.API) == "table"
        and type(Auctionator.API.v1) == "table"
        and (
            type(Auctionator.API.v1.GetAuctionPriceByItemLink) == "function"
            or type(Auctionator.API.v1.GetAuctionPriceByItemID) == "function"
        )
end

local function HasLegacyAuctionator()
    return type(Atr_GetAuctionBuyout) == "function"
        or (type(Auctionator) == "table" and type(Auctionator.Database) == "table" and type(Auctionator.Database.GetPrice) == "function")
end

function Price:IsAddonAvailable(source)
    if source == "vendor" or source == "auto" then
        return true
    elseif source == "tsm" then
        return type(TSM_API) == "table"
            and type(TSM_API.ToItemString) == "function"
            and type(TSM_API.GetCustomPriceValue) == "function"
    elseif source == "auctionator" then
        return HasModernAuctionator() or HasLegacyAuctionator()
    elseif source == "auctioneer" then
        return type(AucAdvanced) == "table"
            and type(AucAdvanced.API) == "table"
            and type(AucAdvanced.API.GetMarketValue) == "function"
    end
    return false
end

function Price:ResolveEffectiveSource(preferred)
    preferred = preferred or "auto"
    if preferred == "vendor" then
        return "vendor"
    elseif preferred ~= "auto" then
        if self:IsAddonAvailable(preferred) then
            return preferred
        end
        return "vendor"
    end

    if self:IsAddonAvailable("tsm") then
        return "tsm"
    elseif self:IsAddonAvailable("auctionator") then
        return "auctionator"
    elseif self:IsAddonAvailable("auctioneer") then
        return "auctioneer"
    end
    return "vendor"
end

function Price:GetActiveSourceShortName(preferred)
    local L = ns.L
    if preferred == "custom" then
        return L["GOLD_SOURCE_SHORT_CUSTOM"] or "Custom"
    elseif preferred == "ignored" then
        return L["GOLD_SOURCE_SHORT_IGNORED"] or "Ignored"
    end
    local src = self:ResolveEffectiveSource(preferred)
    if src == "tsm" then
        return L["GOLD_SOURCE_SHORT_TSM"]
    elseif src == "auctionator" then
        return L["GOLD_SOURCE_SHORT_ATR"]
    elseif src == "auctioneer" then
        return L["GOLD_SOURCE_SHORT_AUC"]
    end
    return L["GOLD_SOURCE_SHORT_VENDOR"]
end

local function QueryAuctionatorValue(itemLink, itemName, itemID)
    -- 1) Modern Auctionator API v1 by ItemLink
    if type(Auctionator) == "table" and type(Auctionator.API) == "table" and type(Auctionator.API.v1) == "table" then
        local v1 = Auctionator.API.v1
        if type(v1.GetAuctionPriceByItemLink) == "function" then
            local ok, val = pcall(v1.GetAuctionPriceByItemLink, "BananaFarm", itemLink)
            if ok and type(val) == "number" and val > 0 then
                return val
            end
        end
        -- 2) Modern Auctionator API v1 by ItemID (handles links with scaling/bonus IDs)
        if itemID and type(v1.GetAuctionPriceByItemID) == "function" then
            local ok, val = pcall(v1.GetAuctionPriceByItemID, "BananaFarm", itemID)
            if ok and type(val) == "number" and val > 0 then
                return val
            end
        end
    end

    -- 3) Classic / Legacy Auctionator global function
    if type(Atr_GetAuctionBuyout) == "function" then
        local ok, val = pcall(Atr_GetAuctionBuyout, itemLink)
        if ok and type(val) == "number" and val > 0 then
            return val
        end
        if itemName then
            local ok2, val2 = pcall(Atr_GetAuctionBuyout, itemName)
            if ok2 and type(val2) == "number" and val2 > 0 then
                return val2
            end
        end
    end

    -- 4) Auctionator internal database fallback
    if itemID and type(Auctionator) == "table" and type(Auctionator.Database) == "table" and type(Auctionator.Database.GetPrice) == "function" then
        local ok, val = pcall(Auctionator.Database.GetPrice, Auctionator.Database, tostring(itemID))
        if ok and type(val) == "number" and val > 0 then
            return val
        end
    end

    return nil
end

local function QueryMarketValue(source, itemLink, itemName, itemID)
    if source == "tsm" and Price:IsAddonAvailable("tsm") then
        local ok, val = pcall(function()
            local itemStr = TSM_API.ToItemString(itemLink)
            if itemStr then
                return TSM_API.GetCustomPriceValue("dbmarket", itemStr)
            end
            return nil
        end)
        if ok and type(val) == "number" and val > 0 then
            return val
        end
    elseif source == "auctionator" and Price:IsAddonAvailable("auctionator") then
        return QueryAuctionatorValue(itemLink, itemName, itemID)
    elseif source == "auctioneer" and Price:IsAddonAvailable("auctioneer") then
        local ok, val = pcall(AucAdvanced.API.GetMarketValue, itemLink)
        if ok and type(val) == "number" and val > 0 then
            return val
        end
    end
    return nil
end

local function ComputeKnownItemValue(itemLink, preferredSource)
    local getItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not getItemInfo then
        return 0, "vendor", true
    end

    local itemName, _, itemQuality, _, _, _, _, _, _, _, vendorPrice, _, _, bindType = getItemInfo(itemLink)
    if not itemName then
        return 0, "vendor", false
    end

    vendorPrice = tonumber(vendorPrice) or 0
    local itemID = tonumber(itemLink:match("item:(%d+)"))

    -- Check user custom price overrides / AH exclusions (LootLedger)
    if itemID and ns.LootLedger and ns.LootLedger.GetItemOverride then
        local ov = ns.LootLedger:GetItemOverride(itemID)
        if ov then
            if ov.mode == "ignore" then
                return 0, "ignored", true
            elseif ov.mode == "custom" then
                return tonumber(ov.copper) or 0, "custom", true
            elseif ov.mode == "vendor_only" then
                return vendorPrice, "vendor", true
            end
        end
    end

    -- Poor (gray, quality 0), Bind on Pickup (1), and Quest items (4) cannot be auctioned -> always use Vendor price
    if itemQuality == 0 or bindType == 1 or bindType == 4 then
        return vendorPrice, "vendor", true
    end

    local source = Price:ResolveEffectiveSource(preferredSource)
    if source ~= "vendor" then
        local marketVal = QueryMarketValue(source, itemLink, itemName, itemID)
        if marketVal and marketVal > 0 then
            return marketVal, source, true
        end
    end

    return vendorPrice, "vendor", true
end

-- Synchronous evaluation for chat filters (returns unitValue, usedSource, isCached)
function Price:EvaluateItemSync(itemLink, preferredSource)
    if not itemLink then
        return 0, "vendor", false
    end
    return ComputeKnownItemValue(itemLink, preferredSource)
end

-- Evaluates an itemLink (supports async item cache warm-up if item is uncached on first drop)
function Price:EvaluateItem(itemLink, preferredSource, callback)
    if not itemLink or type(callback) ~= "function" then
        return
    end

    local unitValue, usedSource, isCached = ComputeKnownItemValue(itemLink, preferredSource)
    if isCached then
        callback(unitValue, usedSource)
        return
    end

    if Item and type(Item.CreateFromItemLink) == "function" then
        local ok, itemObj = pcall(Item.CreateFromItemLink, Item, itemLink)
        if ok and itemObj and type(itemObj.ContinueOnItemLoad) == "function" then
            itemObj:ContinueOnItemLoad(function()
                local loadedVal, loadedSrc = ComputeKnownItemValue(itemLink, preferredSource)
                callback(loadedVal or 0, loadedSrc or "vendor")
            end)
            return
        end
    end

    callback(0, "vendor")
end
