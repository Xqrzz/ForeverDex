local _, ns = ...
ns.Module(function()
local L, Art, Settings, Collection, CaptureVisuals, Util = ns.L, ns.Art, ns.Settings, ns.Collection, ns.CaptureVisuals, ns.Util
local PortraitCapture = {}
ns.PortraitCapture = PortraitCapture

-- Capture ball on the target portrait ---------------------------------------------
--
-- A ball on the target frame (Blizzard, ElvUI or another interface) captures the
-- target in one click, and its guild alone with a right-click; a small checked orb
-- says the player is already collected. When only the guild is left to capture,
-- that orb becomes the purple guild ball.
-- UI.lua decides what the target is worth (PortraitCapture.Update); this file finds
-- the frame, places the markers and shows them.

-- Region where the ball sits, and the target frame holding it (set by Attach).
local capturePortrait, attachedHost, attachedRegion

-- Target frame of another interface (EllesmereUI, oUF layouts…): the frame showing
-- the "target" unit whose parent is on screen. Blizzard's frame is skipped, and so
-- are frames left under a hidden parent. The result is kept until it stops matching;
-- a failed search is only tried again after a short delay.
local otherTarget, lastSearch
local function showsTarget(frame)
    if frame == TargetFrame or (frame.IsForbidden and frame:IsForbidden()) then return false end
    local unit = frame.unit
    if unit ~= "target" and frame.GetAttribute then unit = frame:GetAttribute("unit") end
    local parent = frame:GetParent()
    return unit == "target" and parent ~= nil and parent:IsVisible() and frame:GetWidth() > 40
end

local function findOtherTarget()
    if otherTarget and showsTarget(otherTarget) then return otherTarget end
    otherTarget = nil
    local now = GetTime()
    if lastSearch and now - lastSearch < 2 then return end
    lastSearch = now
    local best, bestArea = nil, 0
    local frame = EnumerateFrames()
    while frame do
        if showsTarget(frame) then
            local area = frame:GetWidth() * frame:GetHeight()
            if area > bestArea then best, bestArea = frame, area end
        end
        frame = EnumerateFrames(frame)
    end
    otherTarget = best
    return best
end

-- Displayed target frame and region where the ball sits. ElvUI creates its own after
-- the addon loads and reparents Blizzard's to a hidden parent, so the choice is
-- made again on every update. Without an ElvUI portrait, we aim at the whole frame.
local function targetAnchor()
    local elvFrame, blizzard = _G.ElvUF_Target, TargetFrame
    if elvFrame and not (blizzard and blizzard:GetParent() == UIParent) then
        local portrait = elvFrame.Portrait
        return elvFrame, portrait and portrait:IsShown() and portrait or elvFrame
    end
    -- Blizzard's frame is hidden while there is a target: another interface replaced it.
    local replaced = not blizzard or blizzard:GetParent() ~= UIParent
        or (UnitExists("target") and not blizzard:IsShown())
    local other = replaced and findOtherTarget()
    if other then
        local portrait = other.Portrait
        return other, portrait and portrait.IsShown and portrait:IsShown() and portrait or other
    end
    if not blizzard then return end
    local container = blizzard.TargetFrameContainer
    -- Forever uses the modern container. Some frames still expose the old portrait.
    local portrait = (container and container.Portrait) or TargetFramePortrait
    if portrait then return blizzard, portrait end
end

-- Guild of the target, for the tooltips: what a right-click would do with it.
-- guild: the target's guild (nil without one), guildOwned: already captured.
local function addGuildLine(marker, clickLine)
    local guild = marker.guild
    if not guild then
        if marker.player then GameTooltip:AddLine(L.GUILD_NONE, 0.6, 0.6, 0.6) end
        return
    end
    if marker.guildOwned then
        GameTooltip:AddLine(L.GUILD_OWNED:format(ns.Guilds.ColoredName(guild)), 0.7, 0.7, 0.7)
    else
        GameTooltip:AddLine(clickLine:format(ns.Guilds.ColoredName(guild)), 0.78, 0.6, 1)
    end
end

local function createPortraitCapture()
    local badge = CreateFrame("Button", nil, UIParent)
    badge:SetSize(22, 22)
    badge:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    badge:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then ns.Guilds.Capture() else Collection.Capture() end
    end)
    badge:Hide()
    local badgeBall = CaptureVisuals.DrawBadge(badge)
    -- Gray checked ball: the combination is already taken, a click would replace it.
    local badgeCheck = badge:CreateTexture(nil, "OVERLAY")
    badgeCheck:SetSize(14, 14)
    badgeCheck:SetPoint("BOTTOMRIGHT", 4, -3)
    badgeCheck:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    badgeCheck:Hide()
    -- The ball breathes gently to signal a name to capture.
    local pulse = badge:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local grow = pulse:CreateAnimation("Scale")
    if grow.SetScaleFrom then
        grow:SetScaleFrom(1, 1)
        grow:SetScaleTo(1.15, 1.15)
    else
        grow:SetScale(1.15, 1.15)
    end
    grow:SetDuration(0.6)
    grow:SetSmoothing("IN_OUT")
    -- Only a card still to discover makes the ball breathe.
    function badge:SetHolder(holder)
        self.holder = holder
        badgeBall:SetDesaturated(holder ~= nil)
        badgeCheck:SetShown(holder ~= nil)
        if holder then
            pulse:Stop()
        elseif self:IsShown() and not pulse:IsPlaying() then
            pulse:Play()
        end
    end
    badge:SetScript("OnShow", function(self)
        if not self.holder then pulse:Play() end
    end)
    badge:SetScript("OnHide", function() pulse:Stop() end)
    badge:SetScript("OnEnter", function(self)
        if self:GetScript("OnUpdate") then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("ForeverDex")
        if self.holder then
            GameTooltip:AddLine(L.COMBINATION_OWNED:format(self.holder.name), 1, 1, 1)
            -- A favorite is never replaced: the click can only add a bonus card.
            GameTooltip:AddLine(self.holder.favorite and L.FAVORITE_HELD_TIP or L.CLICK_TO_REPLACE, 0.7, 0.7, 0.7)
        else
            GameTooltip:AddLine(L.LEFT_CLICK_CAPTURE, 1, 1, 1)
        end
        addGuildLine(self, L.GUILD_RIGHT_CLICK)
        GameTooltip:AddLine(L.PORTRAIT_BALL_DRAG, 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    badge:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Small checked orb: this player is already in the collection. It is gray
    -- when another player holds the card for this combination. While the target's
    -- guild is still to capture, it is the guild ball, breathing: any click captures it.
    local owned = CreateFrame("Button", nil, UIParent)
    owned:SetSize(18, 18)
    owned:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    owned:SetScript("OnClick", function(self)
        if self.guild and not self.guildOwned then ns.Guilds.Capture() end
    end)
    owned:Hide()
    local orb = owned:CreateTexture(nil, "ARTWORK")
    orb:SetAllPoints()
    Art.SmoothTexture(orb, CaptureVisuals.BALL)
    local orbHighlight = owned:CreateTexture(nil, "HIGHLIGHT")
    orbHighlight:SetAllPoints()
    Art.SmoothTexture(orbHighlight, CaptureVisuals.GUILD_BALL)
    orbHighlight:SetBlendMode("ADD")
    orbHighlight:SetAlpha(0)
    local check = owned:CreateTexture(nil, "OVERLAY")
    check:SetSize(14, 14)
    check:SetPoint("BOTTOMRIGHT", 5, -4)
    check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    local orbPulse = owned:CreateAnimationGroup()
    orbPulse:SetLooping("BOUNCE")
    local orbGrow = orbPulse:CreateAnimation("Scale")
    if orbGrow.SetScaleFrom then
        orbGrow:SetScaleFrom(1, 1)
        orbGrow:SetScaleTo(1.15, 1.15)
    else
        orbGrow:SetScale(1.15, 1.15)
    end
    orbGrow:SetDuration(0.6)
    orbGrow:SetSmoothing("IN_OUT")
    function owned:SetHolder(holder)
        self.holder = holder
        local guildBall = self.guild ~= nil and not self.guildOwned
        Art.SmoothTexture(orb, guildBall and CaptureVisuals.GUILD_BALL or CaptureVisuals.BALL)
        orb:SetDesaturated(holder ~= nil and not guildBall)
        orbHighlight:SetAlpha(guildBall and 0.35 or 0)
        if guildBall and self:IsShown() then
            if not orbPulse:IsPlaying() then orbPulse:Play() end
        else
            orbPulse:Stop()
        end
    end
    owned:SetScript("OnShow", function(self) self:SetHolder(self.holder) end)
    owned:SetScript("OnHide", function() orbPulse:Stop() end)
    owned:SetScript("OnEnter", function(self)
        if self:GetScript("OnUpdate") then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("ForeverDex")
        GameTooltip:AddLine(self.holder and L.COMBINATION_OWNED:format(self.holder.name) or L.ALREADY_ADDED, 1, 1, 1)
        addGuildLine(self, L.GUILD_CLICK)
        GameTooltip:AddLine(L.PORTRAIT_BALL_DRAG, 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    owned:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return badge, owned
end

local capture, owned = createPortraitCapture()
capture:Hide()
owned:Hide()

-- Place around the portrait ----------------------------------------------------------
--
-- Shift + drag moves the ball and the orb around the portrait; the angle is saved in
-- ForeverDexDB.portraitBallAngle (degrees, 0 = right, 90 = top). Without a saved angle
-- they keep the top right corner. A round portrait is circled; a frame without a
-- portrait (as wide as a bar) is followed along its edge.

local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
local abs, cos, sin, rad, deg, min = math.abs, math.cos, math.sin, math.rad, math.deg, math.min

local function readableSize(region)
    local width, height = region:GetWidth(), region:GetHeight()
    if not (Util.Readable(width) and Util.Readable(height)) or not width or not height then return end
    if width <= 0 or height <= 0 then return end
    return width, height
end

-- Offset of the ball from the center of the region, for an angle.
local function offset(region, angle)
    local width, height = readableSize(region)
    if not width then return end
    local x, y = cos(rad(angle)), sin(rad(angle))
    local halfWidth, halfHeight = width / 2, height / 2
    local ratio = width / height
    if ratio > 0.8 and ratio < 1.25 then
        -- Round portrait: the circle passes where the top right corner used to be.
        local radius = (halfWidth + halfHeight) / 2 + 4
        return x * radius, y * radius
    end
    -- Rectangle: the ray from the center meets the edge, a little inside it.
    local reach = min(abs(x) > 0.001 and (halfWidth - 6) / abs(x) or math.huge,
        abs(y) > 0.001 and (halfHeight - 6) / abs(y) or math.huge)
    return x * reach, y * reach
end

local function placeMarkers()
    local region = attachedRegion
    if not region then return end
    local angle = ForeverDexDB and ForeverDexDB.portraitBallAngle
    local x, y
    if type(angle) == "number" then x, y = offset(region, angle) end
    for _, marker in ipairs({ capture, owned }) do
        marker:ClearAllPoints()
        if x then
            marker:SetPoint("CENTER", region, "CENTER", x, y)
        else
            marker:SetPoint("CENTER", region, "TOPRIGHT", -6, -6)
        end
    end
end

-- While dragged, the angle follows the cursor around the center of the portrait.
local function follow()
    local centerX, centerY = CaptureVisuals.Center(attachedRegion)
    if not centerX then return end
    local cursorX, cursorY = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    local angle = deg(atan2(cursorY / scale - centerY, cursorX / scale - centerX))
    if ForeverDexDB then ForeverDexDB.portraitBallAngle = angle end
    placeMarkers()
end

for _, marker in ipairs({ capture, owned }) do
    marker:RegisterForDrag("LeftButton")
    marker:SetScript("OnDragStart", function(self)
        if not IsShiftKeyDown() or not attachedRegion then return end
        GameTooltip:Hide()
        self.dragged = true
        self:SetScript("OnUpdate", follow)
    end)
    marker:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        -- The button is released over the ball: that click must not capture.
        C_Timer.After(0, function() self.dragged = nil end)
    end)
    local click = marker:GetScript("OnClick")
    marker:SetScript("OnClick", function(self, ...)
        if self.dragged then return end
        click(self, ...)
    end)
end

-- Attaches the ball and orb to the current target frame; returns false if there is none.
local function attachCapture()
    local host, region = targetAnchor()
    capturePortrait = region
    if not host then return false end
    if host == attachedHost and region == attachedRegion then return true end
    attachedHost, attachedRegion = host, region
    for _, marker in ipairs({ capture, owned }) do
        marker:SetParent(host)
        -- Wide margin: ElvUI puts its text on raised layers.
        marker:SetFrameLevel(host:GetFrameLevel() + 120)
    end
    placeMarkers()
    return true
end

-- Shows the ball or the orb for the target. current: card of its combination (or of
-- the pet), alreadySaved: that card is this very player, holder: the other player
-- holding the card, if any. guild: the target's guild, if it has one, guildOwned:
-- that guild is already captured. Returns whether the ball is shown.
local function update(anchored, target, current, alreadySaved, holder, guild, guildOwned)
    -- Setting: always (new card or replacement), empty card only, or never.
    local buttonMode = Settings.Get("portraitButton")
    local showCapture = anchored and target ~= nil and not alreadySaved
    if buttonMode == "missing" then showCapture = anchored and target ~= nil and current == nil end
    if buttonMode == "off" then showCapture = false end
    -- Tooltips of both markers: a pet has no guild line at all.
    local player = target ~= nil and target.key ~= nil and target.owner == nil
    for _, marker in ipairs({ capture, owned }) do
        marker.guild, marker.guildOwned, marker.player = guild, guildOwned, player
    end
    capture:SetHolder(holder)
    capture:SetShown(showCapture)
    -- Without a clickable ball, the orb still shows that the combination is taken,
    -- or offers the guild still to capture.
    local guildLeft = guild ~= nil and not guildOwned and buttonMode ~= "off"
    owned:SetHolder(holder)
    owned:SetShown(anchored and current ~= nil and not showCapture
        and (Settings.Get("ownedMarker") or guildLeft) or false)
    return showCapture
end

PortraitCapture.Attach = attachCapture
PortraitCapture.Update = update
-- The ball (where a capture throw starts), the region it sits on (where the throw
-- lands) and the target frame.
PortraitCapture.Ball = capture
-- The orb: where a guild throw starts when the ball is hidden.
PortraitCapture.Orb = owned
function PortraitCapture.Region() return capturePortrait end
function PortraitCapture.Host() return attachedHost end
end)
