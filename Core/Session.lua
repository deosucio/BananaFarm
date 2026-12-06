local _, ns = ...

local Session = {}
ns.Session = Session

local accumulatedSeconds = 0
local segmentStartTime = nil
local isStarted = false
local isPaused = false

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
