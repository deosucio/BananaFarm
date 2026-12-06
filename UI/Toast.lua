local _, ns = ...

local Theme = ns.Theme

local Toast = {}
ns.Toast = Toast

local HOLD_SECONDS = 8
local FADE_SECONDS = 2
local TOAST_WIDTH = 290

local toastFrame = nil
local toastElapsed = 0

local function EnsureToastFrame()
    if toastFrame then
        return toastFrame
    end

    local frame = CreateFrame("Frame", "BananaFarmToastFrame", UIParent)
    frame:SetSize(TOAST_WIDTH, 110)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
    frame:SetFrameStrata("HIGH")
    frame:EnableMouse(true)
    frame:Hide()
    Theme:ApplyCardStyle(frame, 0.80, 0.28)

    local green = Theme.COLORS.ACCENT_GREEN
    local divGreen = Theme.COLORS.DIVIDER_GREEN

    local title = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(title, green[1], green[2], green[3])
    title:SetPoint("TOPLEFT", frame, "TOPLEFT", Theme.PADDING_X, -Theme.PADDING_Y)
    title:SetJustifyH("LEFT")
    frame.titleText = title

    local brand = frame:CreateFontString(nil, "OVERLAY")
    Theme:ApplyFont(brand, green[1], green[2], green[3])
    brand:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -Theme.PADDING_X, -Theme.PADDING_Y)
    brand:SetJustifyH("RIGHT")
    frame.brandText = brand

    local divider = Theme:CreateSolidTexture(frame, "ARTWORK", divGreen[1], divGreen[2], divGreen[3], 0.45)
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", frame, "TOPLEFT", Theme.PADDING_X, -Theme.PADDING_Y - Theme.ROW_HEIGHT - 1)
    divider:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -Theme.PADDING_X, -Theme.PADDING_Y - Theme.ROW_HEIGHT - 1)

    frame.rows = {}

    frame:SetScript("OnMouseUp", function(self)
        self:Hide()
    end)

    frame:SetScript("OnUpdate", function(self, elapsed)
        toastElapsed = toastElapsed + elapsed
        if toastElapsed <= HOLD_SECONDS then
            self:SetAlpha(1)
            return
        end
        local fadeProgress = (toastElapsed - HOLD_SECONDS) / FADE_SECONDS
        if fadeProgress >= 1 then
            self:SetAlpha(0)
            self:Hide()
        else
            self:SetAlpha(1 - fadeProgress)
        end
    end)

    toastFrame = frame
    return frame
end

local function GetOrCreateToastRow(frame, index)
    if not frame.rows[index] then
        local yOffset = -Theme.PADDING_Y - Theme.ROW_HEIGHT - Theme.DIVIDER_GAP - 2 - ((index - 1) * Theme.ROW_HEIGHT)

        local label = frame:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(label, 1, 1, 1)
        label:SetPoint("TOPLEFT", frame, "TOPLEFT", Theme.PADDING_X, yOffset)
        label:SetJustifyH("LEFT")

        local value = frame:CreateFontString(nil, "OVERLAY")
        Theme:ApplyFont(value, 1, 1, 1)
        value:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -Theme.PADDING_X, yOffset)
        value:SetJustifyH("RIGHT")

        label:SetPoint("RIGHT", value, "LEFT", -8, 0)
        label:SetWordWrap(false)

        frame.rows[index] = {
            label = label,
            value = value,
        }
    end
    return frame.rows[index]
end

function Toast:Show(data)
    if type(data) ~= "table" then
        return
    end

    local frame = EnsureToastFrame()
    frame.titleText:SetText(data.title or "")
    frame.brandText:SetText(data.brand or ns.L["XP_TOAST_BRAND"])

    local rowList = data.rows or {}
    for i, rowData in ipairs(rowList) do
        local row = GetOrCreateToastRow(frame, i)
        row.label:SetText(rowData.label or "")
        row.value:SetText(rowData.value or "-")
        local c = rowData.color
        row.value:SetTextColor(c and c[1] or 1, c and c[2] or 1, c and c[3] or 1)
        row.label:Show()
        row.value:Show()
    end

    for i = #rowList + 1, #frame.rows do
        frame.rows[i].label:Hide()
        frame.rows[i].value:Hide()
    end

    local totalHeight = (Theme.PADDING_Y * 2) + (Theme.ROW_HEIGHT * (#rowList + 1)) + Theme.DIVIDER_GAP + 6
    frame:SetSize(TOAST_WIDTH, totalHeight)

    toastElapsed = 0
    frame:SetAlpha(1)
    frame:Show()
end
