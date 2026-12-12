local _, ns = ...
ns.Module(function()
local L, Art = ns.L, ns.Art
local Catalog = {}
ns.Catalog = Catalog

-- The order of combinations sets the displayed numbers. Saved keys use the game IDs.
local races = {
    { 1, 1, 2, 3, 4, 5, 8, 9 },
    { 3, 1, 2, 3, 4, 5, 7 },
    { 4, 1, 3, 4, 5, 11 },
    { 7, 1, 4, 5, 8, 9 },
    { 2, 1, 3, 4, 7, 8, 9 },
    { 5, 1, 2, 4, 5, 8, 9 },
    { 6, 1, 3, 7, 11 },
    { 8, 1, 3, 4, 5, 7, 8, 9 },
    { 95, 1, 3, 4, 8, 11 },
    { 96, 1, 3, 4, 7, 11 },
}

-- 1 race icon, 2 Adventure Guide map, 3-5 background color,
-- 6 dressing room backdrop, 7 fallback icon,
-- 8 loading screen for the cards and detail page, picked in game for the mood of
-- each race. Without a suitable screen, the dressing room backdrop replaces it.
local raceThemes = {
    [1] = { "human", 291, 0.32, 0.24, 0.15, "Human", nil, "LoadScreenScarletMonastery2" },
    [2] = { "orc", 213, 0.34, 0.16, 0.09, "Orc", nil, "LoadScreenRagefireChasm" },
    [3] = { "dwarf", 230, 0.34, 0.25, 0.15, "Dwarf", nil, "LoadScreenBlackrockDepths" },
    [4] = { "nightelf", 221, 0.13, 0.25, 0.22, "NightElf", nil, 7963776 },
    [5] = { "undead", 310, 0.20, 0.24, 0.23, "Scourge", nil, "LoadScreenShadowFangKeep" },
    [6] = { "tauren", 279, 0.25, 0.27, 0.14, "Tauren", nil, 7963784 },
    [7] = { "gnome", 226, 0.22, 0.27, 0.29, "Gnome", nil, "LoadScreenGnomeregan" },
    [8] = { "troll", 219, 0.25, 0.28, 0.16, "Troll", nil, "LoadScreenZulGurub" },
    [95] = { "elf", 221, 0.17, 0.25, 0.32, "NightElf", "Interface\\Icons\\INV_BannerPVP_02", 7963777 },
    [96] = { "elf", 221, 0.23, 0.18, 0.31, "BloodElf", "Interface\\Icons\\INV_BannerPVP_01", 7963777 },
}

-- Skyborne do not always have their own icon: we try the one of the elf
-- whose backdrop they borrow.
local function raceIcon(theme, sex)
    local suffix = sex == 3 and "female" or "male"
    local own = ("raceicon-%s-%s"):format(theme[1], suffix)
    local borrowed = ("raceicon-%s-%s"):format(theme[6]:lower(), suffix)
    if Art.HasAtlas(own) or not Art.HasAtlas(borrowed) then return own end
    return borrowed
end

local slots, byKey, slotByKey, raceList, classList, seenClass = {}, {}, {}, {}, {}, {}
local standardSlots = {}
function Catalog.SlotKey(race, class, sex)
    return race .. ":" .. class .. ":" .. sex
end

for _, race in ipairs(races) do
    local raceID, theme = race[1], raceThemes[race[1]]
    local info = {
        id = raceID, name = L.RACES[raceID], theme = theme, total = 0,
        icon = raceIcon(theme, 2), fallbackIcon = theme[7],
    }
    raceList[#raceList + 1] = info
    for i = 2, #race do
        local class = C_CreatureInfo.GetClassInfo(race[i])
        local className = L.CLASSES[class.classFile] or class.className
        if not seenClass[class.classFile] then
            seenClass[class.classFile] = true
            classList[#classList + 1] = { token = class.classFile, name = className }
        end
        for sex = 2, 3 do
            local slot = {
                index = #slots + 1,
                key = Catalog.SlotKey(raceID, race[i], sex),
                raceID = raceID,
                race = L.RACES[raceID],
                class = className,
                token = class.classFile,
                sex = sex == 2 and L.MALE or L.FEMALE,
                sexID = sex,
                fallbackIcon = theme[7],
                theme = theme,
                portraitAtlas = raceIcon(theme, sex),
            }
            slots[slot.index], byKey[slot.key], slotByKey[slot.key] = slot, slot, slot
            standardSlots[#standardSlots + 1] = slot
            info.total = info.total + 1
        end
    end
end

-- Bonus slots have no limit. The journal always shows at least BONUS_MINIMUM of them,
-- and one more appears whenever the last one is filled. They come after the standard
-- cards, so bonus n keeps the number #standardSlots + n.
local BONUS_MINIMUM, BONUS_MAXIMUM = 139, 99999
local bonusSlots = {}
-- Bonus keys known only from another player's collection: they show in the comparison
-- without adding empty slots to this journal, and join it if the slot is created later.
local detachedBonus = {}

local function bonusIndex(key)
    local index = type(key) == "string" and tonumber(key:match("^bonus:([1-9]%d*)$"))
    if index and index <= BONUS_MAXIMUM then return index end
end

local function newBonusSlot(index)
    local key = "bonus:" .. index
    local slot = detachedBonus[key] or { key = key, race = L.BONUS, class = "" }
    slot.index = #standardSlots + index
    detachedBonus[key] = nil
    return slot
end

local function addBonusSlots(count)
    for i = #bonusSlots + 1, math.min(count, BONUS_MAXIMUM) do
        local slot = newBonusSlot(i)
        slots[#slots + 1], slotByKey[slot.key] = slot, slot
        bonusSlots[i] = slot
    end
end
addBonusSlots(BONUS_MINIMUM)

-- Hunter pets: free slots in their own section, outside the player collection
-- and its progress. Every pet card shares the hunter look, over a forest backdrop.
local PET_DETAILS = {
    race = L.PETS, class = "", token = "HUNTER",
    theme = { nil, nil, 0.16, 0.22, 0.11, "NightElf" },
    fallbackIcon = "Interface\\Icons\\Ability_Hunter_BeastTaming",
}
local petSlots = {}
for i = 1, 60 do
    local slot = { index = i, key = "pet:" .. i, race = L.PETS, class = "", pet = true }
    slotByKey[slot.key] = slot
    petSlots[i] = slot
end

Catalog.slots = slots
Catalog.standardSlots = standardSlots
Catalog.byKey = byKey
Catalog.bonusSlots = bonusSlots
Catalog.petSlots = petSlots
Catalog.slotByKey = slotByKey
Catalog.races = raceList
table.sort(classList, function(a, b) return a.name < b.name end)
Catalog.classes = classList

-- Keeps a free slot after the last bonus card. Cheap: it only looks at the last slot.
function Catalog.KeepFreeBonus(entries)
    while #bonusSlots < BONUS_MAXIMUM and entries[bonusSlots[#bonusSlots].key] do
        addBonusSlots(#bonusSlots + 1)
    end
end

-- Creates the slots of every saved bonus card, then keeps one free slot after the last.
function Catalog.SyncBonus(entries)
    local highest = 0
    for key in pairs(entries) do
        local index = bonusIndex(key)
        if index and index > highest then highest = index end
    end
    addBonusSlots(highest)
    Catalog.KeepFreeBonus(entries)
end
if ForeverDexDB then Catalog.SyncBonus(ForeverDexDB.cards) end

-- Slot of a card key, including a bonus this journal has not created yet.
function Catalog.SlotForKey(key)
    local slot = slotByKey[key]
    if slot then return slot end
    local index = bonusIndex(key)
    if not index then return end
    slot = detachedBonus[key] or newBonusSlot(index)
    detachedBonus[key] = slot
    return slot
end

-- A filled bonus borrows the combination of the captured character.
-- A pet is described by its family (Raptor, Boar…).
function Catalog.Describe(slot, entry)
    if slot.pet then return PET_DETAILS, entry and entry.family or L.PET_DESCRIPTION end
    local details = slot.sex and slot or (entry and byKey[entry.combination])
    local description = details and (details.race .. L.SEPARATOR .. details.class .. L.SEPARATOR .. details.sex)
        or L.BONUS_DESCRIPTION
    return details, description
end

-- Filled slots of a list (Catalog.slots or Catalog.petSlots).
function Catalog.Filled(entries, list)
    local count = 0
    for _, slot in ipairs(list) do
        if entries[slot.key] then count = count + 1 end
    end
    return count
end

function Catalog.StandardProgress(entries)
    return Catalog.Filled(entries, standardSlots), #standardSlots
end

-- Standard cards filled for each race (bonuses do not count).
function Catalog.RaceProgress(entries)
    local counts = {}
    for _, slot in ipairs(standardSlots) do
        if entries[slot.key] then
            counts[slot.raceID] = (counts[slot.raceID] or 0) + 1
        end
    end
    return counts
end

-- Card matching the file names returned by GetPlayerInfoByGUID.
-- Several races can share a file name (Skyborne Alliance and Horde): the GUID
-- does not give the faction. faction (optional) picks among them; otherwise the
-- player's faction. The second value tells whether several cards were possible.
local raceIDsByFile
-- Server races unknown to the client API: their faction is written by hand.
local KNOWN_FACTIONS = {
    [1] = "Alliance", [3] = "Alliance", [4] = "Alliance", [7] = "Alliance", [95] = "Alliance",
    [2] = "Horde", [5] = "Horde", [6] = "Horde", [8] = "Horde", [96] = "Horde",
}

function Catalog.RaceFaction(raceID)
    if KNOWN_FACTIONS[raceID] then return KNOWN_FACTIONS[raceID] end
    local info = C_CreatureInfo.GetFactionInfo and C_CreatureInfo.GetFactionInfo(raceID)
    return info and info.groupTag
end

function Catalog.SlotForFiles(raceFile, classToken, sex, faction)
    if not raceIDsByFile then
        raceIDsByFile = {}
        for _, info in ipairs(raceList) do
            local race = C_CreatureInfo.GetRaceInfo(info.id)
            local file = race and race.clientFileString
            if file then
                raceIDsByFile[file] = raceIDsByFile[file] or {}
                table.insert(raceIDsByFile[file], info.id)
            end
        end
    end
    local candidates = {}
    for _, raceID in ipairs(raceIDsByFile[raceFile] or {}) do
        for _, slot in ipairs(slots) do
            if slot.raceID == raceID and slot.token == classToken and slot.sexID == sex then
                candidates[#candidates + 1] = slot
            end
        end
    end
    if #candidates > 1 then
        faction = faction or UnitFactionGroup("player")
        for _, slot in ipairs(candidates) do
            if Catalog.RaceFaction(slot.raceID) == faction then return slot, true end
        end
    end
    return candidates[1], #candidates > 1
end

-- Standard cards filled and available for a class.
function Catalog.ClassProgress(entries, token)
    local have, total = 0, 0
    for _, slot in ipairs(slots) do
        if slot.token == token then
            total = total + 1
            if entries[slot.key] then have = have + 1 end
        end
    end
    return have, total
end

local accents = {
    ["à"] = "a", ["â"] = "a", ["ä"] = "a", ["ç"] = "c", ["é"] = "e", ["è"] = "e",
    ["ê"] = "e", ["ë"] = "e", ["î"] = "i", ["ï"] = "i", ["ô"] = "o", ["ö"] = "o",
    ["ù"] = "u", ["û"] = "u", ["ü"] = "u", ["ÿ"] = "y", ["œ"] = "oe",
    ["À"] = "a", ["Â"] = "a", ["Ç"] = "c", ["É"] = "e", ["È"] = "e", ["Ê"] = "e",
    ["Ë"] = "e", ["Î"] = "i", ["Ï"] = "i", ["Ô"] = "o", ["Ù"] = "u", ["Û"] = "u",
    ["á"] = "a", ["ã"] = "a", ["í"] = "i", ["ì"] = "i", ["ñ"] = "n", ["ó"] = "o", ["ò"] = "o",
    ["õ"] = "o", ["ú"] = "u", ["ß"] = "ss", ["Á"] = "a", ["Ã"] = "a", ["Ä"] = "a", ["Í"] = "i",
    ["Ñ"] = "n", ["Ó"] = "o", ["Õ"] = "o", ["Ö"] = "o", ["Ú"] = "u", ["Ü"] = "u",
}
-- string.lower only knows ASCII: Cyrillic capitals are mapped by hand.
for offset = 0, 15 do accents[string.char(0xD0, 0x90 + offset)] = string.char(0xD0, 0xB0 + offset) end
for offset = 0, 15 do accents[string.char(0xD0, 0xA0 + offset)] = string.char(0xD1, 0x80 + offset) end
accents["Ё"] = "е"
accents["ё"] = "е"
-- Filter value for cards captured before the capturer was recorded.
Catalog.UNKNOWN_CAPTURER = "?"

local function normalize(value)
    -- Literal search, insensitive to case and common accents.
    return value:lower():gsub("[\194-\244][\128-\191]+", accents)
end

-- Card matching a race name written in the client language, as the battleground
-- scoreboard gives it: always the masculine form, the one GetRaceInfo returns too.
local raceIDsByName
function Catalog.SlotForRaceName(raceName, classToken, sex, faction)
    if not raceIDsByName then
        raceIDsByName = {}
        for _, info in ipairs(raceList) do
            local race = C_CreatureInfo.GetRaceInfo(info.id)
            if race and race.raceName then
                local key = normalize(race.raceName)
                raceIDsByName[key] = raceIDsByName[key] or {}
                table.insert(raceIDsByName[key], info.id)
            end
        end
    end
    -- Both Skyborne races can share a name: the faction picks between them.
    local found
    for _, raceID in ipairs(raceIDsByName[(normalize(raceName))] or {}) do
        for _, slot in ipairs(standardSlots) do
            if slot.raceID == raceID and slot.token == classToken and slot.sexID == sex then
                if not found or Catalog.RaceFaction(raceID) == faction then found = slot end
            end
        end
    end
    return found
end

-- Produces the filtered view without changing the collection.
-- filters holds checked sets: races, classes, sexes and, optionally, capturers. Within a
-- category, one box is enough; across categories, all must match (Orc AND Shaman).
-- Empty bonuses have no combination: when filtering, they only remain in the Bonus tab.
local function allowed(set, value)
    return next(set) == nil or set[value]
end

-- What the search reads of each card, normalized once and kept until the card changes:
-- the search box runs the query on every letter typed. The language only changes with
-- a reload, so the names of races and classes stay valid.
local searchCache = {} -- [slot] = { entry, its fields below, details, description, ... }
local CACHED_FIELDS = { "name", "guild", "zone", "owner", "capturedBy", "combination", "family" }

local function searchable(slot, entry)
    local cached = searchCache[slot]
    if cached and cached.entry == entry then
        local same = true
        if entry then
            for _, field in ipairs(CACHED_FIELDS) do
                if cached[field] ~= entry[field] then same = false break end
            end
        end
        if same then return cached end
    end
    cached = { entry = entry }
    if entry then
        for _, field in ipairs(CACHED_FIELDS) do cached[field] = entry[field] end
    end
    local details, description = Catalog.Describe(slot, entry)
    local name = entry and entry.name or ""
    cached.details, cached.description = details, description
    cached.haystack = normalize(slot.race .. " " .. description .. " " .. name .. " " .. (cached.guild or "")
        .. " " .. (cached.zone or "") .. " " .. (cached.owner or "") .. " " .. (cached.capturedBy or ""))
    cached.name = normalize(name)
    cached.race = normalize((details or slot).race)
    cached.class = normalize((details or slot).class)
    searchCache[slot] = cached
    return cached
end

function Catalog.Query(entries, searchText, viewMode, sortMode, filters, guildID)
    local query = normalize(searchText):match("^%s*(.-)%s*$")
    local rows, filled = {}, 0
    local function add(slot, entry)
        if guildID and (not entry or entry.guildID ~= guildID) then return end
        local card = searchable(slot, entry)
        local details = card.details
        -- Capturer filter: only filled cards have one, older captures count as unknown.
        local capturers = filters.capturers
        if capturers and next(capturers)
            and not (entry and capturers[entry.capturedBy or Catalog.UNKNOWN_CAPTURER]) then
            return
        end
        -- The race, class and sex filters do not apply to pets.
        if not slot.pet then
            if details then
                if not (allowed(filters.races, details.raceID) and allowed(filters.classes, details.token)
                    and allowed(filters.sexes, details.sexID)) then
                    return
                end
            elseif viewMode ~= 4 and (next(filters.races) or next(filters.classes) or next(filters.sexes)) then
                return
            end
        end
        if query == "" or card.haystack:find(query, 1, true) then
            rows[#rows + 1] = {
                slot = slot, entry = entry, details = details, description = card.description,
                name = card.name, race = card.race, class = card.class,
            }
        end
    end
    if ForeverDexDB and entries == ForeverDexDB.cards then Catalog.KeepFreeBonus(entries) end
    for _, slot in ipairs(slots) do
        local entry = entries[slot.key]
        if entry then filled = filled + 1 end
        if viewMode == 1 or (viewMode == 2 and entry) or (viewMode == 3 and not entry)
            or (viewMode == 4 and not slot.sex) or (viewMode == 5 and entry and entry.favorite) then
            add(slot, entry)
        end
    end
    -- Pets have their own tab, and also show among the favorites.
    for _, slot in ipairs(petSlots) do
        local entry = entries[slot.key]
        if viewMode == 6 or (viewMode == 5 and entry and entry.favorite) then add(slot, entry) end
    end
    table.sort(rows, function(a, b)
        if sortMode == 1 then
            -- Bonuses stay at the end of the catalog. For the same class, the index
            -- keeps the male then female order set at creation.
            local aBonus, bBonus = not a.slot.sex, not b.slot.sex
            if aBonus ~= bBonus then return not aBonus end
            if not aBonus then
                if a.race ~= b.race then return a.race < b.race end
                if a.class ~= b.class then return a.class < b.class end
            end
        end
        if sortMode == 3 and a.name ~= b.name then
            if a.name == "" then return false end
            if b.name == "" then return true end
            return a.name < b.name
        end
        if sortMode == 4 and a.race ~= b.race then return a.race < b.race end
        if sortMode == 5 and a.class ~= b.class then return a.class < b.class end
        -- Cards without a date or level come after the others.
        if sortMode == 6 then
            local first, second = a.entry and a.entry.capturedAt or 0, b.entry and b.entry.capturedAt or 0
            if first ~= second then return first > second end
        end
        if sortMode == 7 then
            local first, second = a.entry and a.entry.level or 0, b.entry and b.entry.level or 0
            if first ~= second then return first > second end
        end
        return a.slot.index < b.slot.index
    end)
    return rows, filled
end
end)
