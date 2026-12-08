local _, ns = ...

local MinimapButton = {
    button = nil,
}
ns.MinimapButton = MinimapButton

local ICON_PATH = "Interface\\AddOns\\" .. (ns.addonName or "BananaFarm") .. "\\Media\\Icon"

local function GetMinimapDB()
    if ns.DB and ns.DB.Init then
        ns.DB:Init()
    end
    BananaFarmDB = BananaFarmDB or {}
    if type(BananaFarmDB.minimap) ~= "table" then
        BananaFarmDB.minimap = {}
    end
    local mdb = BananaFarmDB.minimap
    if type(mdb.angle) ~= "number" then
        mdb.angle = 220
    end
    if mdb.hide == nil then
        mdb.hide = false
    end
    return mdb
end

local function UpdateButtonPosition(btn, angleDeg)
    if not btn or not Minimap then
        return
    end
    local rad = math.rad(angleDeg or 220)
    local radius = ((Minimap:GetWidth() or 140) / 2) + 8
    local x = math.cos(rad) * radius
    local y = math.sin(rad) * radius
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

function MinimapButton:Init()
    if self.button or not Minimap then
        return
    end

    local mdb = GetMinimapDB()

    local btn = CreateFrame("Button", "BananaFarmMinimapButton", Minimap)
    btn:SetSize(31, 31)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:EnableMouse(true)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(20, 20)
    bg:SetPoint("CENTER", btn, "CENTER", 0, 0)
    bg:SetColorTexture(0.05, 0.06, 0.05, 0.95)

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
    icon:SetTexture(ICON_PATH)
    if type(icon.SetMaskTexture) == "function" then
        icon:SetMaskTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    else
        icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    end
    btn.icon = icon

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    local isDragging = false

    btn:SetScript("OnDragStart", function(self)
        isDragging = true
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local scale = Minimap:GetEffectiveScale() or 1
            local cx, cy = GetCursorPosition()
            cx = cx / scale
            cy = cy / scale
            local angle = math.deg(math.atan2(cy - my, cx - mx))
            mdb.angle = angle
            UpdateButtonPosition(self, angle)
        end)
    end)

    btn:SetScript("OnDragStop", function(self)
        isDragging = false
        self:SetScript("OnUpdate", nil)
    end)

    btn:SetScript("OnClick", function(self)
        if isDragging then
            return
        end
        if ns.StackManager and ns.StackManager.OpenMainMenu then
            ns.StackManager:OpenMainMenu(self, true)
        end
    end)

    btn:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("|T" .. ICON_PATH .. ":16:16:0:0|t " .. (ns.L["ADDON_NAME"] or "Banana Farm"), 0.96, 0.84, 0.26)
        GameTooltip:AddLine(ns.L["MINIMAP_TOOLTIP_CLICK"], 0.90, 0.90, 0.90)
        GameTooltip:AddLine(ns.L["MINIMAP_TOOLTIP_DRAG"], 0.65, 0.65, 0.65)
        GameTooltip:Show()
    end)

    btn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    UpdateButtonPosition(btn, mdb.angle)

    if mdb.hide then
        btn:Hide()
    else
        btn:Show()
    end

    self.button = btn
end

function MinimapButton:SetShown(shown)
    local mdb = GetMinimapDB()
    mdb.hide = not shown
    if self.button then
        if shown then
            self.button:Show()
        else
            self.button:Hide()
        end
    end
end

function MinimapButton:IsShown()
    return not GetMinimapDB().hide
end
