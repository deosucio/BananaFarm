local _, ns = ...

local Theme = {
    FONT_PATH = "Fonts\\ARIALN.TTF",
    FONT_SIZE = 13,
    ROW_HEIGHT = 15,
    TOPBAR_HEIGHT = 26,
    CARD_HEADER_HEIGHT = 24,
    FOOTER_HEIGHT = 20,
    PADDING_X = 10,
    PADDING_Y = 6,
    DIVIDER_GAP = 6,
    SECTION_DIVIDER_GAP = 7,
    MODULE_GAP = 4,
    DEFAULT_WIDTH = 225,
    MIN_WIDTH = 175,
    MAX_WIDTH = 450,
    FRAME_WIDTH = 225,

    COLORS = {
        ACCENT_GREEN = { 0.55, 0.95, 0.45 },
        VALUE_GREEN = { 0.15, 0.95, 0.15 },
        GAIN_GREEN = { 0.20, 1.00, 0.20 },
        RESTED_BLUE = { 0.35, 0.70, 1.00 },
        GOLD_YELLOW = { 1.00, 0.85, 0.28 },
        GOLD_BRIGHT = { 1.00, 0.95, 0.55 },
        MUTED_GRAY = { 0.62, 0.62, 0.62 },
        HEADER_BLUE = { 0.42, 0.76, 1.00 },
        HEADER_BLUE_TEXT = { 0.68, 0.88, 1.00 },
        HEADER_BLUE_BG = { 0.045, 0.09, 0.175 },
        DIVIDER_GREEN = { 0.55, 0.95, 0.45, 0.35 },
        DIVIDER_GOLD = { 1.00, 0.82, 0.25, 0.30 },
    },

    PALETTES = {
        default = {
            accent = { 0.55, 0.95, 0.45 },
            accentBright = { 0.88, 1.00, 0.82 },
            accentHex = "8cf273",
            shortLabelHex = "c8f7be",
            divider = { 0.55, 0.95, 0.45, 0.35 },
            sectionDivider = { 0.55, 0.95, 0.45, 0.24 },
            cardBg = { 0.05, 0.055, 0.05 },
            menuBg = { 0.05, 0.08, 0.055 },
            menuHover = { 0.55, 0.95, 0.45, 0.18 },
            menuBorder = { 0.55, 0.95, 0.45 },
        },
        xp = {
            accent = { 0.55, 0.95, 0.45 },
            accentBright = { 0.88, 1.00, 0.82 },
            accentHex = "8cf273",
            shortLabelHex = "c8f7be",
            divider = { 0.55, 0.95, 0.45, 0.35 },
            sectionDivider = { 0.55, 0.95, 0.45, 0.26 },
            cardBg = { 0.045, 0.065, 0.045 },
            menuBg = { 0.045, 0.095, 0.05 },
            menuHover = { 0.55, 0.95, 0.45, 0.20 },
            menuBorder = { 0.55, 0.95, 0.45 },
        },
        gold = {
            accent = { 1.00, 0.84, 0.28 },
            accentBright = { 1.00, 0.95, 0.62 },
            accentHex = "ffd647",
            shortLabelHex = "ffe999",
            divider = { 1.00, 0.84, 0.28, 0.40 },
            sectionDivider = { 1.00, 0.84, 0.28, 0.28 },
            cardBg = { 0.085, 0.065, 0.035 },
            menuBg = { 0.11, 0.08, 0.03 },
            menuHover = { 1.00, 0.84, 0.28, 0.22 },
            menuBorder = { 1.00, 0.84, 0.28 },
        },
        blue = {
            accent = { 0.42, 0.76, 1.00 },
            accentBright = { 0.68, 0.88, 1.00 },
            accentHex = "6bc2ff",
            shortLabelHex = "addbff",
            divider = { 0.42, 0.76, 1.00, 0.35 },
            sectionDivider = { 0.42, 0.76, 1.00, 0.24 },
            cardBg = { 0.045, 0.09, 0.175 },
            menuBg = { 0.045, 0.09, 0.175 },
            menuHover = { 0.42, 0.76, 1.00, 0.18 },
            menuBorder = { 0.42, 0.76, 1.00 },
        },
        honor = {
            accent = { 0.96, 0.38, 0.42 },
            accentBright = { 1.00, 0.70, 0.72 },
            accentHex = "f5616b",
            shortLabelHex = "ffb3b8",
            divider = { 0.96, 0.38, 0.42, 0.38 },
            sectionDivider = { 0.96, 0.38, 0.42, 0.26 },
            cardBg = { 0.095, 0.04, 0.045 },
            menuBg = { 0.11, 0.045, 0.05 },
            menuHover = { 0.96, 0.38, 0.42, 0.20 },
            menuBorder = { 0.96, 0.38, 0.42 },
        },
        reputation = {
            accent = { 0.74, 0.54, 1.00 },
            accentBright = { 0.88, 0.78, 1.00 },
            accentHex = "bd8aff",
            shortLabelHex = "e0c7ff",
            divider = { 0.74, 0.54, 1.00, 0.38 },
            sectionDivider = { 0.74, 0.54, 1.00, 0.26 },
            cardBg = { 0.075, 0.045, 0.10 },
            menuBg = { 0.09, 0.05, 0.12 },
            menuHover = { 0.74, 0.54, 1.00, 0.20 },
            menuBorder = { 0.74, 0.54, 1.00 },
        },
    },
}

ns.Theme = Theme

function Theme:GetModulePalette(modOrId)
    local key = nil
    if type(modOrId) == "table" then
        key = modOrId.themeId or modOrId.id
    elseif type(modOrId) == "string" then
        key = modOrId
    end
    if key and self.PALETTES[key] then
        return self.PALETTES[key]
    end
    return self.PALETTES.default
end

function Theme:SetSolidColor(tex, r, g, b, a)
    if tex.SetColorTexture then
        tex:SetColorTexture(r, g, b, a or 1)
    else
        tex:SetTexture(r, g, b, a or 1)
    end
end

function Theme:CreateSolidTexture(parent, layer, r, g, b, a)
    local tex = parent:CreateTexture(nil, layer or "ARTWORK")
    self:SetSolidColor(tex, r, g, b, a)
    return tex
end

function Theme:ApplyCardStyle(frame, bgAlpha, borderAlpha, borderColor, bgColor)
    local alpha = bgAlpha or 0.62
    local bAlpha = borderAlpha or 0.16
    local border = borderColor or self.COLORS.ACCENT_GREEN
    local bg = bgColor or { 0.05, 0.05, 0.05 }

    if not frame._bgTex then
        frame._bgTex = self:CreateSolidTexture(frame, "BACKGROUND", bg[1], bg[2], bg[3], alpha)
        frame._bgTex:SetAllPoints(frame)

        -- Subtle 1px border to separate stacked modular cards cleanly
        local top = self:CreateSolidTexture(frame, "BORDER", border[1], border[2], border[3], bAlpha)
        top:SetHeight(1)
        top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
        top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)

        local bottom = self:CreateSolidTexture(frame, "BORDER", border[1], border[2], border[3], bAlpha)
        bottom:SetHeight(1)
        bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
        bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)

        local left = self:CreateSolidTexture(frame, "BORDER", border[1], border[2], border[3], bAlpha)
        left:SetWidth(1)
        left:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -1)
        left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 1)

        local right = self:CreateSolidTexture(frame, "BORDER", border[1], border[2], border[3], bAlpha)
        right:SetWidth(1)
        right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -1)
        right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 1)

        frame._borderTextures = { top, bottom, left, right }
    else
        self:SetSolidColor(frame._bgTex, bg[1], bg[2], bg[3], alpha)
        if frame._borderTextures then
            for _, tex in ipairs(frame._borderTextures) do
                self:SetSolidColor(tex, border[1], border[2], border[3], bAlpha)
            end
        end
    end
end

function Theme:ApplyFont(fs, r, g, b, size)
    local fontSize = size or self.FONT_SIZE
    local ok = fs:SetFont(self.FONT_PATH, fontSize, "")
    if not ok then
        local fallbackFont = GameFontHighlight and GameFontHighlight:GetFont() or "Fonts\\FRIZQT__.TTF"
        fs:SetFont(fallbackFont, fontSize, "")
    end
    fs:SetTextColor(r or 1, g or 1, b or 1)
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.9)
end

function Theme:SetSingleLine(fs)
    if fs.SetWordWrap then
        fs:SetWordWrap(false)
    end
    if fs.SetNonSpaceWrap then
        fs:SetNonSpaceWrap(false)
    end
    if fs.SetMaxLines then
        fs:SetMaxLines(1)
    end
end

local function RefreshActiveTooltip(btn, tooltipGetter)
    if not tooltipGetter or not GameTooltip or not GameTooltip:IsOwned(btn) then
        return
    end
    local text = type(tooltipGetter) == "function" and tooltipGetter() or tooltipGetter
    if text then
        GameTooltip:SetText(text, 1, 1, 1)
        GameTooltip:Show()
    end
end

local function AttachTooltip(btn, tooltipGetter)
    if not tooltipGetter then
        return
    end
    btn:HookScript("OnEnter", function(self)
        local text = type(tooltipGetter) == "function" and tooltipGetter() or tooltipGetter
        if text and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(text, 1, 1, 1)
            GameTooltip:Show()
        end
    end)
    btn:HookScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
end

-- Pixel-crisp downward triangle button (no font glyph dependencies)
function Theme:CreateDropdownButton(parent, tooltipGetter, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(20, 20)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local hoverBg = self:CreateSolidTexture(btn, "BACKGROUND", 1.0, 0.85, 0.28, 0.16)
    hoverBg:SetAllPoints(btn)
    hoverBg:Hide()

    local slices = {}
    local widths = { 9, 7, 5, 3, 1 }
    local yOffsets = { 2, 1, 0, -1, -2 }
    local idle = self.COLORS.GOLD_YELLOW
    local bright = self.COLORS.GOLD_BRIGHT

    for i = 1, #widths do
        local bar = self:CreateSolidTexture(btn, "OVERLAY", idle[1], idle[2], idle[3], 0.95)
        bar:SetSize(widths[i], 1)
        bar:SetPoint("CENTER", btn, "CENTER", 0, yOffsets[i])
        slices[i] = bar
    end

    btn:SetScript("OnEnter", function()
        hoverBg:Show()
        for _, bar in ipairs(slices) do
            self:SetSolidColor(bar, bright[1], bright[2], bright[3], 1)
        end
    end)
    btn:SetScript("OnLeave", function()
        hoverBg:Hide()
        for _, bar in ipairs(slices) do
            self:SetSolidColor(bar, idle[1], idle[2], idle[3], 0.95)
        end
    end)
    btn:SetScript("OnClick", function(self, mouseButton)
        if onClick then
            onClick(self, mouseButton)
        end
    end)

    AttachTooltip(btn, tooltipGetter)
    return btn
end

-- Pixel-crisp menu / options button (3 horizontal bars)
function Theme:CreateOptionsButton(parent, tooltipGetter, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(20, 16)
    btn:RegisterForClicks("LeftButtonUp")

    local green = self.COLORS.ACCENT_GREEN
    local hoverBg = self:CreateSolidTexture(btn, "BACKGROUND", green[1], green[2], green[3], 0.18)
    hoverBg:SetAllPoints(btn)
    hoverBg:Hide()

    local bars = {}
    local yOffsets = { 4, 0, -4 }
    for i = 1, #yOffsets do
        local bar = self:CreateSolidTexture(btn, "OVERLAY", green[1], green[2], green[3], 0.92)
        bar:SetSize(10, 2)
        bar:SetPoint("CENTER", btn, "CENTER", 0, yOffsets[i])
        bars[i] = bar
    end

    btn:SetScript("OnEnter", function()
        hoverBg:Show()
        for _, bar in ipairs(bars) do
            self:SetSolidColor(bar, 0.90, 1.00, 0.85, 1)
        end
    end)
    btn:SetScript("OnLeave", function()
        hoverBg:Hide()
        for _, bar in ipairs(bars) do
            self:SetSolidColor(bar, green[1], green[2], green[3], 0.92)
        end
    end)
    btn:SetScript("OnClick", function(self)
        if onClick then
            onClick(self)
        end
        RefreshActiveTooltip(self, tooltipGetter)
    end)

    AttachTooltip(btn, tooltipGetter)
    return btn
end

-- Pixel-crisp minimize (-) / expand (+) toggle button
function Theme:CreateMinimizeButton(parent, tooltipGetter, onClick, accentColor, brightColor)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(18, 18)
    btn:RegisterForClicks("LeftButtonUp")

    local idle = accentColor or self.COLORS.ACCENT_GREEN
    local bright = brightColor or { 0.90, 1.00, 0.85 }

    local hoverBg = self:CreateSolidTexture(btn, "BACKGROUND", idle[1], idle[2], idle[3], 0.18)
    hoverBg:SetAllPoints(btn)
    hoverBg:Hide()

    local hBar = self:CreateSolidTexture(btn, "OVERLAY", idle[1], idle[2], idle[3], 0.9)
    hBar:SetSize(8, 2)
    hBar:SetPoint("CENTER", btn, "CENTER", 0, 0)

    local vBar = self:CreateSolidTexture(btn, "OVERLAY", idle[1], idle[2], idle[3], 0.9)
    vBar:SetSize(2, 8)
    vBar:SetPoint("CENTER", btn, "CENTER", 0, 0)
    vBar:Hide()

    function btn:SetMinimized(isMinimized)
        if isMinimized then
            vBar:Show()
        else
            vBar:Hide()
        end
    end

    btn:SetScript("OnEnter", function()
        hoverBg:Show()
        self:SetSolidColor(hBar, bright[1], bright[2], bright[3], 1)
        self:SetSolidColor(vBar, bright[1], bright[2], bright[3], 1)
    end)
    btn:SetScript("OnLeave", function()
        hoverBg:Hide()
        self:SetSolidColor(hBar, idle[1], idle[2], idle[3], 0.9)
        self:SetSolidColor(vBar, idle[1], idle[2], idle[3], 0.9)
    end)
    btn:SetScript("OnClick", function(self)
        if onClick then
            onClick(self)
        end
        RefreshActiveTooltip(self, tooltipGetter)
    end)

    AttachTooltip(btn, tooltipGetter)
    return btn
end

-- Pixel-crisp padlock button (open green shackle when unlocked, closed gold shackle when locked)
function Theme:CreateLockButton(parent, tooltipGetter, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(18, 16)
    btn:RegisterForClicks("LeftButtonUp")

    local green = self.COLORS.ACCENT_GREEN
    local gold = self.COLORS.GOLD_YELLOW
    local brightGold = self.COLORS.GOLD_BRIGHT

    local hoverBg = self:CreateSolidTexture(btn, "BACKGROUND", 1, 1, 1, 0.12)
    hoverBg:SetAllPoints(btn)
    hoverBg:Hide()

    -- Padlock body (8x6) + dark keyhole
    local body = self:CreateSolidTexture(btn, "ARTWORK", green[1], green[2], green[3], 0.92)
    body:SetSize(8, 6)
    body:SetPoint("CENTER", btn, "CENTER", 0, -2)

    local keyhole = self:CreateSolidTexture(btn, "OVERLAY", 0.05, 0.05, 0.05, 0.95)
    keyhole:SetSize(2, 2)
    keyhole:SetPoint("CENTER", body, "CENTER", 0, 0)

    -- Closed shackle parts
    local closedTop = self:CreateSolidTexture(btn, "ARTWORK", gold[1], gold[2], gold[3], 0.95)
    closedTop:SetSize(6, 1)
    closedTop:SetPoint("BOTTOM", body, "TOP", 0, 3)

    local closedLeft = self:CreateSolidTexture(btn, "ARTWORK", gold[1], gold[2], gold[3], 0.95)
    closedLeft:SetSize(1, 3)
    closedLeft:SetPoint("BOTTOMLEFT", body, "TOPLEFT", 1, 0)

    local closedRight = self:CreateSolidTexture(btn, "ARTWORK", gold[1], gold[2], gold[3], 0.95)
    closedRight:SetSize(1, 3)
    closedRight:SetPoint("BOTTOMRIGHT", body, "TOPRIGHT", -1, 0)

    -- Open shackle parts (lifted with visible gap on the left)
    local openTop = self:CreateSolidTexture(btn, "ARTWORK", green[1], green[2], green[3], 0.92)
    openTop:SetSize(6, 1)
    openTop:SetPoint("BOTTOM", body, "TOP", 0, 5)

    local openRight = self:CreateSolidTexture(btn, "ARTWORK", green[1], green[2], green[3], 0.92)
    openRight:SetSize(1, 5)
    openRight:SetPoint("BOTTOMRIGHT", body, "TOPRIGHT", -1, 0)

    local openLeftTip = self:CreateSolidTexture(btn, "ARTWORK", green[1], green[2], green[3], 0.92)
    openLeftTip:SetSize(1, 2)
    openLeftTip:SetPoint("TOPLEFT", openTop, "BOTTOMLEFT", 0, 0)

    btn._isLocked = false
    btn._isHovered = false

    local function UpdateVisual()
        local c
        if btn._isLocked then
            c = btn._isHovered and brightGold or gold
            closedTop:Show()
            closedLeft:Show()
            closedRight:Show()
            openTop:Hide()
            openRight:Hide()
            openLeftTip:Hide()
        else
            c = btn._isHovered and { 0.88, 1.00, 0.82 } or green
            closedTop:Hide()
            closedLeft:Hide()
            closedRight:Hide()
            openTop:Show()
            openRight:Show()
            openLeftTip:Show()
        end
        local alpha = btn._isHovered and 1 or 0.92
        Theme:SetSolidColor(body, c[1], c[2], c[3], alpha)
        Theme:SetSolidColor(closedTop, c[1], c[2], c[3], alpha)
        Theme:SetSolidColor(closedLeft, c[1], c[2], c[3], alpha)
        Theme:SetSolidColor(closedRight, c[1], c[2], c[3], alpha)
        Theme:SetSolidColor(openTop, c[1], c[2], c[3], alpha)
        Theme:SetSolidColor(openRight, c[1], c[2], c[3], alpha)
        Theme:SetSolidColor(openLeftTip, c[1], c[2], c[3], alpha)
    end

    function btn:SetLocked(isLocked)
        self._isLocked = isLocked and true or false
        UpdateVisual()
    end

    btn:SetScript("OnEnter", function(self)
        self._isHovered = true
        hoverBg:Show()
        UpdateVisual()
    end)
    btn:SetScript("OnLeave", function(self)
        self._isHovered = false
        hoverBg:Hide()
        UpdateVisual()
    end)
    btn:SetScript("OnClick", function(self)
        if onClick then
            onClick(self)
        end
        RefreshActiveTooltip(self, tooltipGetter)
    end)

    UpdateVisual()
    AttachTooltip(btn, tooltipGetter)
    return btn
end

-- Pixel-crisp horizontal resize grip (<->) button
function Theme:CreateResizeButton(parent, tooltipGetter)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(20, 16)
    btn:RegisterForClicks("LeftButtonUp")

    local green = self.COLORS.ACCENT_GREEN
    local muted = self.COLORS.MUTED_GRAY

    local hoverBg = self:CreateSolidTexture(btn, "BACKGROUND", green[1], green[2], green[3], 0.16)
    hoverBg:SetAllPoints(btn)
    hoverBg:Hide()

    local parts = {}
    local function AddBar(w, h, xOfs)
        local tex = self:CreateSolidTexture(btn, "OVERLAY", green[1], green[2], green[3], 0.9)
        tex:SetSize(w, h)
        tex:SetPoint("CENTER", btn, "CENTER", xOfs, 0)
        table.insert(parts, tex)
    end

    -- Left arrow (<), center shaft (-), right arrow (>)
    AddBar(1, 2, -6)
    AddBar(1, 4, -5)
    AddBar(1, 6, -4)
    AddBar(6, 2, 0)
    AddBar(1, 6, 4)
    AddBar(1, 4, 5)
    AddBar(1, 2, 6)

    btn._isLocked = false
    btn._isHovered = false

    local function UpdateVisual()
        local c, alpha
        if btn._isLocked then
            c = muted
            alpha = 0.35
            hoverBg:Hide()
        elseif btn._isHovered then
            c = { 0.90, 1.00, 0.85 }
            alpha = 1.0
            hoverBg:Show()
        else
            c = green
            alpha = 0.88
            hoverBg:Hide()
        end
        for _, tex in ipairs(parts) do
            Theme:SetSolidColor(tex, c[1], c[2], c[3], alpha)
        end
    end

    function btn:SetLocked(isLocked)
        self._isLocked = isLocked and true or false
        UpdateVisual()
    end

    btn:SetScript("OnEnter", function(self)
        self._isHovered = true
        UpdateVisual()
    end)
    btn:SetScript("OnLeave", function(self)
        self._isHovered = false
        UpdateVisual()
    end)

    UpdateVisual()
    AttachTooltip(btn, tooltipGetter)
    return btn
end

-- Pixel-crisp Pause (||) / Resume (>) toggle button
function Theme:CreatePauseButton(parent, tooltipGetter, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(18, 18)
    btn:RegisterForClicks("LeftButtonUp")

    local blue = self.COLORS.HEADER_BLUE
    local blueBright = self.COLORS.HEADER_BLUE_TEXT
    local gold = self.COLORS.GOLD_YELLOW
    local goldBright = self.COLORS.GOLD_BRIGHT

    local hoverBg = self:CreateSolidTexture(btn, "BACKGROUND", blue[1], blue[2], blue[3], 0.20)
    hoverBg:SetAllPoints(btn)
    hoverBg:Hide()

    -- Pause bars (||)
    local leftBar = self:CreateSolidTexture(btn, "OVERLAY", blue[1], blue[2], blue[3], 0.92)
    leftBar:SetSize(2, 8)
    leftBar:SetPoint("CENTER", btn, "CENTER", -2, 0)

    local rightBar = self:CreateSolidTexture(btn, "OVERLAY", blue[1], blue[2], blue[3], 0.92)
    rightBar:SetSize(2, 8)
    rightBar:SetPoint("CENTER", btn, "CENTER", 2, 0)

    -- Play triangle (>) when paused
    local playParts = {}
    local playHeights = { 9, 7, 5, 3, 1 }
    local playX = { -2, -1, 0, 1, 2 }
    for i = 1, #playHeights do
        local slice = self:CreateSolidTexture(btn, "OVERLAY", gold[1], gold[2], gold[3], 0.95)
        slice:SetSize(1, playHeights[i])
        slice:SetPoint("CENTER", btn, "CENTER", playX[i], 0)
        slice:Hide()
        playParts[i] = slice
    end

    btn._isPaused = false
    btn._isHovered = false

    local function UpdateVisual()
        if btn._isPaused then
            leftBar:Hide()
            rightBar:Hide()
            local c = btn._isHovered and goldBright or gold
            Theme:SetSolidColor(hoverBg, gold[1], gold[2], gold[3], 0.20)
            for _, slice in ipairs(playParts) do
                Theme:SetSolidColor(slice, c[1], c[2], c[3], btn._isHovered and 1 or 0.95)
                slice:Show()
            end
        else
            for _, slice in ipairs(playParts) do
                slice:Hide()
            end
            local c = btn._isHovered and blueBright or blue
            Theme:SetSolidColor(hoverBg, blue[1], blue[2], blue[3], 0.20)
            Theme:SetSolidColor(leftBar, c[1], c[2], c[3], btn._isHovered and 1 or 0.92)
            Theme:SetSolidColor(rightBar, c[1], c[2], c[3], btn._isHovered and 1 or 0.92)
            leftBar:Show()
            rightBar:Show()
        end
    end

    function btn:SetPaused(isPaused)
        self._isPaused = isPaused and true or false
        UpdateVisual()
    end

    btn:SetScript("OnEnter", function(self)
        self._isHovered = true
        hoverBg:Show()
        UpdateVisual()
    end)
    btn:SetScript("OnLeave", function(self)
        self._isHovered = false
        hoverBg:Hide()
        UpdateVisual()
    end)
    btn:SetScript("OnClick", function(self)
        if onClick then
            onClick(self)
        end
        RefreshActiveTooltip(self, tooltipGetter)
    end)

    UpdateVisual()
    AttachTooltip(btn, tooltipGetter)
    return btn
end

-- Slim draggable vertical scrollbar indicator for scrollable lists
function Theme:CreateScrollBar(parent, accentColor, onOffsetChanged)
    local c = accentColor or self.COLORS.HEADER_BLUE
    local track = CreateFrame("Frame", nil, parent)
    track:SetWidth(6)
    track:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -2, -3)
    track:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -2, 3)
    track:EnableMouse(true)

    local bg = self:CreateSolidTexture(track, "BACKGROUND", c[1], c[2], c[3], 0.12)
    bg:SetAllPoints(track)

    local thumb = CreateFrame("Button", nil, track)
    thumb:SetWidth(6)
    thumb:SetHeight(24)
    thumb:SetPoint("TOP", track, "TOP", 0, 0)
    thumb:EnableMouse(true)
    thumb:RegisterForClicks("LeftButtonUp")

    local thumbTex = self:CreateSolidTexture(thumb, "ARTWORK", c[1], c[2], c[3], 0.65)
    thumbTex:SetAllPoints(thumb)
    local thumbHover = self:CreateSolidTexture(thumb, "HIGHLIGHT", c[1], c[2], c[3], 0.95)
    thumbHover:SetAllPoints(thumb)

    track._maxScroll = 0
    track._offset = 0
    track._dragging = false
    track._dragStartY = 0
    track._dragStartOffset = 0

    thumb:SetScript("OnMouseDown", function(_, btn)
        if btn == "LeftButton" and track._maxScroll > 0 then
            track._dragging = true
            local _, curY = GetCursorPosition()
            local scale = track:GetEffectiveScale() or 1
            track._dragStartY = curY / scale
            track._dragStartOffset = track._offset
        end
    end)
    thumb:SetScript("OnMouseUp", function()
        track._dragging = false
    end)
    thumb:SetScript("OnUpdate", function()
        if not track._dragging or track._maxScroll <= 0 then
            return
        end
        if not IsMouseButtonDown("LeftButton") then
            track._dragging = false
            return
        end
        local _, curY = GetCursorPosition()
        local scale = track:GetEffectiveScale() or 1
        local dy = track._dragStartY - (curY / scale)
        local trackH = math.max(1, (track:GetHeight() or 100) - (thumb:GetHeight() or 20))
        local newOffset = math.floor(track._dragStartOffset + (dy / trackH) * track._maxScroll + 0.5)
        newOffset = math.max(0, math.min(track._maxScroll, newOffset))
        if newOffset ~= track._offset then
            track._offset = newOffset
            if onOffsetChanged then
                onOffsetChanged(newOffset)
            end
        end
    end)

    function track:Update(offset, visibleCount, totalCount)
        local maxScroll = math.max(0, (totalCount or 0) - (visibleCount or 1))
        self._maxScroll = maxScroll
        if maxScroll <= 0 then
            self._offset = 0
            self:Hide()
            return
        end
        self:Show()
        offset = math.max(0, math.min(maxScroll, offset or 0))
        self._offset = offset
        local trackH = math.max(24, self:GetHeight() or 100)
        local thumbH = math.max(18, math.floor(trackH * (visibleCount / totalCount)))
        thumb:SetHeight(thumbH)
        local avail = math.max(1, trackH - thumbH)
        local yOff = math.floor((offset / maxScroll) * avail + 0.5)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", self, "TOP", 0, -yOff)
    end

    track:Hide()
    return track
end
