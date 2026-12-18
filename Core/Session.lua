local _, ns = ...

local Session = {}
ns.Session = Session

local accumulatedSeconds = 0
local segmentStartTime = nil
local isStarted = false
local isPaused = false
local autoPausedSessionByAFK = false
local autoPausedFarmRunId = nil

local totalTimeBase = nil
local levelTimeBase = nil
local timePlayedSyncAt = nil
local waitingSilentTimePlayed = false

-- Suppress chat output only when we requested a silent /played sync
if ChatFrame_DisplayTimePlayed then
    local origDisplayTimePlayed = ChatFrame_DisplayTimePlayed
    ChatFrame_DisplayTimePlayed = function(...)
        if waitingSilentTimePlayed then
            waitingSilentTimePlayed = false
            return
        end
        return origDisplayTimePlayed(...)
    end
end

function Session:RequestSilentTimePlayed()
    if not RequestTimePlayed then
        return
    end
    waitingSilentTimePlayed = true
    RequestTimePlayed()
    if C_Timer and C_Timer.After then
        C_Timer.After(5, function()
            waitingSilentTimePlayed = false
        end)
    end
end

function Session:Start(syncTimePlayed)
    accumulatedSeconds = 0
    segmentStartTime = GetTime()
    isStarted = true
    isPaused = false
    autoPausedSessionByAFK = false

    for _, mod in ns:IterateModules() do
        if type(mod.OnSessionReset) == "function" then
            mod:OnSessionReset()
        end
    end
    if ns.StackManager and ns.StackManager.RefreshPauseState then
        ns.StackManager:RefreshPauseState()
    end
    if syncTimePlayed then
        self:RequestSilentTimePlayed()
    end
end

function Session:ResetAll(announce)
    self:Start(false)
    if ns.StackManager then
        ns.StackManager:RefreshValues()
    end
    if announce then
        ns:Print(ns.L["CHAT_SESSIONS_RESET"])
    end
end

function Session:IsStarted()
    return isStarted
end

function Session:IsPaused()
    return isPaused
end

function Session:Pause(announce)
    if not isStarted or isPaused then
        return
    end
    if segmentStartTime then
        accumulatedSeconds = accumulatedSeconds + math.max(0, GetTime() - segmentStartTime)
        segmentStartTime = nil
    end
    isPaused = true
    autoPausedSessionByAFK = false

    for _, mod in ns:IterateModules() do
        if type(mod.OnSessionPaused) == "function" then
            mod:OnSessionPaused()
        end
    end
    if ns.StackManager then
        if ns.StackManager.RefreshPauseState then
            ns.StackManager:RefreshPauseState()
        end
        ns.StackManager:RefreshValues()
    end
    if announce then
        ns:Print(ns.L["CHAT_SESSIONS_PAUSED"])
    end
end

function Session:Resume(announce)
    if not isStarted or not isPaused then
        return
    end
    segmentStartTime = GetTime()
    isPaused = false
    autoPausedSessionByAFK = false

    for _, mod in ns:IterateModules() do
        if type(mod.OnSessionResumed) == "function" then
            mod:OnSessionResumed()
        end
    end
    if ns.StackManager then
        if ns.StackManager.RefreshPauseState then
            ns.StackManager:RefreshPauseState()
        end
        ns.StackManager:RefreshValues()
    end
    if announce then
        ns:Print(ns.L["CHAT_SESSIONS_RESUMED"])
    end
end

function Session:TogglePause(announce)
    if isPaused then
        self:Resume(announce)
    else
        self:Pause(announce)
    end
end

function Session:GetElapsed()
    if not isStarted then
        return 0
    end
    if isPaused or not segmentStartTime then
        return accumulatedSeconds
    end
    return accumulatedSeconds + math.max(0, GetTime() - segmentStartTime)
end

function Session:GetTotalTimePlayed()
    if totalTimeBase ~= nil and timePlayedSyncAt ~= nil then
        return math.max(0, totalTimeBase + (GetTime() - timePlayedSyncAt))
    end
    return nil
end

function Session:HasSyncedLevelTime()
    return levelTimeBase ~= nil and timePlayedSyncAt ~= nil
end

function Session:GetLevelTimePlayed(fallbackElapsed)
    if levelTimeBase ~= nil and timePlayedSyncAt ~= nil then
        return math.max(1, levelTimeBase + (GetTime() - timePlayedSyncAt))
    elseif fallbackElapsed and fallbackElapsed > 0 then
        return math.max(1, fallbackElapsed)
    elseif isStarted then
        return math.max(1, self:GetElapsed())
    end
    return 1
end

function Session:ResetLevelClockOnLevelUp()
    if totalTimeBase ~= nil and timePlayedSyncAt ~= nil then
        totalTimeBase = totalTimeBase + (GetTime() - timePlayedSyncAt)
    end
    levelTimeBase = 0
    timePlayedSyncAt = GetTime()
end

ns:RegisterEvent("TIME_PLAYED_MSG", function(_, totalTime, levelTime)
    totalTimeBase = tonumber(totalTime) or 0
    levelTimeBase = tonumber(levelTime) or 0
    timePlayedSyncAt = GetTime()

    for _, mod in ns:IterateModules() do
        if type(mod.OnTimePlayedSynced) == "function" then
            mod:OnTimePlayedSynced(totalTimeBase, levelTimeBase)
        end
    end

    if ns.StackManager then
        ns.StackManager:RefreshValues()
    end
end)

-- =============================================================================
-- Auto-Pause All Timers on AFK
-- =============================================================================

local function IsPlayerAFK()
    if type(UnitIsAFK) ~= "function" then
        return nil
    end
    local ok, afk = pcall(UnitIsAFK, "player")
    if not ok then
        return nil
    end
    if ns.Compat and ns.Compat.Readable then
        afk = ns.Compat.Readable(afk)
    elseif type(issecretvalue) == "function" and issecretvalue(afk) == true then
        return nil
    end
    if type(afk) ~= "boolean" then
        return nil
    end
    return afk
end

function Session:SyncAFKState(silent)
    local afk = IsPlayerAFK()
    if afk == nil then
        return
    end

    if afk then
        if not (ns.DB and ns.DB.IsAutoPauseAFKEnabled and ns.DB:IsAutoPauseAFKEnabled()) then
            return
        end

        local pausedAny = false
        if isStarted and not isPaused then
            self:Pause(false)
            autoPausedSessionByAFK = true
            pausedAny = true
        end

        if ns.FarmSessions and ns.FarmSessions.GetActiveState and ns.FarmSessions.PauseActive then
            local state, activeRun = ns.FarmSessions:GetActiveState()
            if state == "running" and activeRun and activeRun.id then
                if ns.FarmSessions:PauseActive(true) then
                    autoPausedFarmRunId = activeRun.id
                    pausedAny = true
                end
            end
        end

        if pausedAny and not silent then
            ns:Print(ns.L["CHAT_AFK_PAUSED"] or "All timers paused automatically (AFK).")
        end
    else
        local resumedAny = false
        if autoPausedSessionByAFK then
            autoPausedSessionByAFK = false
            if isStarted and isPaused then
                self:Resume(false)
                resumedAny = true
            end
        end

        if autoPausedFarmRunId then
            local runId = autoPausedFarmRunId
            autoPausedFarmRunId = nil
            if ns.FarmSessions and ns.FarmSessions.GetActiveState and ns.FarmSessions.ResumeRun then
                local state, activeRun = ns.FarmSessions:GetActiveState()
                if state == "paused" and activeRun and activeRun.id == runId then
                    if ns.FarmSessions:ResumeRun(runId, true) then
                        resumedAny = true
                    end
                end
            end
        end

        if resumedAny and not silent then
            ns:Print(ns.L["CHAT_AFK_RESUMED"] or "Timers resumed after returning from AFK.")
        end
    end
end

function Session:OnAutoPauseAFKSettingChanged()
    local enabled = ns.DB and ns.DB.IsAutoPauseAFKEnabled and ns.DB:IsAutoPauseAFKEnabled()
    if enabled then
        self:SyncAFKState(false)
    else
        -- If user disabled the option while timers were auto-paused by AFK, restore them cleanly
        local resumedAny = false
        if autoPausedSessionByAFK then
            autoPausedSessionByAFK = false
            if isStarted and isPaused then
                self:Resume(false)
                resumedAny = true
            end
        end
        if autoPausedFarmRunId then
            local runId = autoPausedFarmRunId
            autoPausedFarmRunId = nil
            if ns.FarmSessions and ns.FarmSessions.GetActiveState and ns.FarmSessions.ResumeRun then
                local state, activeRun = ns.FarmSessions:GetActiveState()
                if state == "paused" and activeRun and activeRun.id == runId then
                    if ns.FarmSessions:ResumeRun(runId, true) then
                        resumedAny = true
                    end
                end
            end
        end
        if resumedAny then
            ns:Print(ns.L["CHAT_AFK_RESUMED"] or "Timers resumed after returning from AFK.")
        end
    end
end

ns:RegisterEvent("PLAYER_FLAGS_CHANGED", function(_, unit)
    if ns.Compat and ns.Compat.Readable then
        unit = ns.Compat.Readable(unit)
    end
    if unit == "player" then
        Session:SyncAFKState(false)
    end
end)
