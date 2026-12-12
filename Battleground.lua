local _, ns = ...
ns.Module(function()
local Util = ns.Util
local Battleground = {}
ns.Battleground = Battleground

-- In a battleground, the client hides the race, class and gender of the opponents from
-- addons: UnitRace, UnitClass, UnitSex and UnitFullName answer secret values. UnitName
-- stays readable for players, and the scoreboard never hides these details: a player
-- is then identified by finding their name on it.

local RETRY_DELAY = 5
local FACTIONS = { [0] = "Horde", [1] = "Alliance" }

local function inBattleground()
    return C_PvP ~= nil and C_PvP.GetScoreInfo ~= nil and Util.Safe(C_PvP.IsActiveBattlefield) == true
end

-- The scoreboard may be empty or out of date: it is asked again, once per player
-- every few seconds, and the target is read again when the answer arrives.
local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(self)
    self:UnregisterEvent("UPDATE_BATTLEFIELD_SCORE")
    -- Later: the game can answer before the request returns.
    C_Timer.After(0, function() ns.UI.UpdateTarget() end)
end)

local askedFor, askedAt
local function request(address)
    local now = GetTime()
    if not RequestBattlefieldScoreData or (askedFor == address and now - askedAt < RETRY_DELAY) then return end
    askedFor, askedAt = address, now
    events:RegisterEvent("UPDATE_BATTLEFIELD_SCORE")
    RequestBattlefieldScoreData()
end

-- The scoreboard can add the realm after the full name ("First Surname-Realm").
local function sameName(name, address)
    if Util.PlayerAddress(name) == address then return true end
    local withoutRealm = name:match("^(.+%s.+)%-[^%-]+$")
    return withoutRealm ~= nil and Util.PlayerAddress(withoutRealm) == address
end

-- Scoreboard line of a player, from their full name: localized race name, class token,
-- gender (same values as UnitSex) and faction. nil outside a battleground.
function Battleground.Find(fullName)
    if not inBattleground() then return end
    local address = Util.PlayerAddress(fullName)
    if not address then return end
    for i = 1, Util.Safe(GetNumBattlefieldScores) or 0 do
        local info = Util.Safe(C_PvP.GetScoreInfo, i)
        if info and Util.Readable(info.name) and sameName(info.name, address) then
            if Util.Readable(info.raceName) and Util.Readable(info.classToken) and Util.Readable(info.gender) then
                local faction = Util.Readable(info.faction) and FACTIONS[info.faction] or nil
                return { race = info.raceName, class = info.classToken, sex = info.gender, faction = faction }
            end
            return
        end
    end
    request(address)
end
end)
