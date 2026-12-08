local _, ns = ...

local function HandleSlashCommand(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")

    if msg == "help" or msg == "?" then
        ns:Print(ns.L["CHAT_HELP_HEADER"])
        ns:Print(ns.L["CHAT_HELP_TOGGLE"])
        ns:Print(ns.L["CHAT_HELP_RESET"])
        ns:Print(ns.L["CHAT_HELP_RESETSESSION"])
        ns:Print(ns.L["CHAT_HELP_PAUSE"])
        ns:Print(ns.L["CHAT_HELP_LOCK"])
        ns:Print(ns.L["CHAT_HELP_HISTORY"])
        ns:Print(ns.L["CHAT_HELP_GOAL"])
        ns:Print(ns.L["CHAT_HELP_LOOT"])
        ns:Print(ns.L["CHAT_HELP_FARM"])
        ns:Print(ns.L["CHAT_HELP_PROGRESS"])
        ns:Print(ns.L["CHAT_HELP_OPTIONS"])
        return
    end

    if msg == "pause" or msg == "resume" then
        ns.Session:TogglePause(true)
        return
    end

    if msg == "loot" or msg == "lootlog" then
        if ns.LootLogWindow then
            ns.LootLogWindow:Toggle()
        end
        return
    end

    local rawCmd, rawRest = (msg or ""):match("^(%S+)%s*(.-)$")
    if rawCmd == "farm" or rawCmd == "farms" then
        local subCmd, subRest = rawRest:match("^(%S+)%s*(.-)$")
        if subCmd == "start" and ns.FarmSessions then
            ns.FarmSessions:CreateAndStart(subRest)
            return
        elseif subCmd == "pause" and ns.FarmSessions then
            ns.FarmSessions:PauseActive()
            return
        elseif subCmd == "resume" and ns.FarmSessions then
            ns.FarmSessions:ResumeRun()
            return
        elseif (subCmd == "stop" or subCmd == "finish") and ns.FarmSessions then
            ns.FarmSessions:FinishRun()
            return
        end
        if ns.FarmWindow then
            ns.FarmWindow:Toggle()
        end
        return
    end

    if msg == "progress" or msg == "stats" or msg == "chart" or msg == "daily" then
        if ns.ProgressWindow then
            ns.ProgressWindow:Toggle()
        end
        return
    end

    if msg == "options" or msg == "config" or msg == "settings" then
        if ns.OptionsWindow then
            ns.OptionsWindow:Toggle()
        end
        return
    end

    local cmd, rest = msg:match("^(%S+)%s*(.-)$")
    if cmd == "goal" then
        local goldMod = ns:GetModule("gold")
        if goldMod then
            if rest == "" then
                goldMod:OpenGoalPrompt()
            elseif rest == "clear" or rest == "off" or rest == "reset" then
                goldMod:SetGoalGold(0, true)
            else
                local amount = tonumber(rest)
                if amount then
                    goldMod:SetGoalGold(amount, true)
                else
                    goldMod:OpenGoalPrompt()
                end
            end
        end
        return
    end

    if msg == "reset" or msg == "center" then
        if ns.StackManager then
            ns.StackManager:CenterWindow()
        end
        return
    end

    if msg == "resetsession" or msg == "resetall" or msg == "resetxp" then
        if msg == "resetxp" then
            local xpMod = ns:GetModule("xp")
            if xpMod and xpMod.ResetSession then
                xpMod:ResetSession()
                return
            end
        end
        ns.Session:ResetAll(true)
        return
    end

    if msg == "lock" then
        local newLocked = not ns.DB:IsWindowLocked()
        ns.DB:SetWindowLocked(newLocked)
        ns:Print(newLocked and ns.L["CHAT_WINDOW_LOCKED"] or ns.L["CHAT_WINDOW_UNLOCKED"])
        return
    end

    if msg == "history" then
        local xpMod = ns:GetModule("xp")
        if xpMod and xpMod.PrintHistory then
            xpMod:PrintHistory()
        end
        return
    end

    if ns.StackManager then
        ns.StackManager:ToggleWindow()
    end
end

if not ns.isDuplicateDisabled then
    SLASH_BANANAFARM1 = "/bfarm"
    SLASH_BANANAFARM2 = "/bananafarm"
    SlashCmdList["BANANAFARM"] = HandleSlashCommand
end
