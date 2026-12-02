-- The fishing HUD: your skill against the water, a cast timer with your usual
-- bite window, lure status, session counts and one-click cast / lure buttons.
--
-- The game doesn't tell addons when a fish bites (on purpose, to stop bots),
-- so the HUD can't flash on the bite itself. What it does:
--   * the timer bar glows during the window where your past bites landed, so
--     you know when to watch the bobber;
--   * fishing mode makes the splash loud and marks the bobber;
--   * it tells you right away when you clicked too early or a fish got away.
local _, ns = ...
local Util, UI = ns.Util, ns.UI
local C = Util.Color

local HUD = {}
ns.HUD = HUD

local BAR_W, BAR_H = 280, 18
local IDLE_COLOR = { 0.31, 0.76, 0.97 }
local WINDOW_COLOR = { 1, 0.82, 0.25 }

local function SecureIconButton(name, parent, size)
	local b = CreateFrame("Button", name, parent, "SecureActionButtonTemplate")
	b:SetSize(size, size)
	b:RegisterForClicks("AnyUp", "AnyDown")
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetAllPoints()
	b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	b:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
	b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
	b.count:SetPoint("BOTTOMRIGHT", -2, 2)
	b.hotkey = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmallGray")
	b.hotkey:SetPoint("TOPRIGHT", -2, -2)
	b:SetScript("OnLeave", GameTooltip_Hide)
	return b
end

function HUD:Build()
	local f = CreateFrame("Frame", "FishFinderHUD", UIParent, "BackdropTemplate")
	self.frame = f
	f:SetSize(BAR_W + 24, 92)
	f:SetFrameStrata("MEDIUM")
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(frame)
		if not ns.db.settings.hudLocked and not InCombatLockdown() then frame:StartMoving() end
	end)
	f:SetScript("OnDragStop", function(frame)
		-- Combat may have started mid-drag; the HUD can't move until it ends.
		ns:AfterCombat("hudDrag", function()
			frame:StopMovingOrSizing()
			HUD:SavePosition()
		end)
	end)
	f:SetScript("OnEnter", function(frame)
		if not ns.db.settings.hudLocked then
			UI.ShowTooltip(frame, "FishFinder", "Drag to move. Lock it in the FishFinder options (/ff).")
		end
	end)
	f:SetScript("OnLeave", GameTooltip_Hide)
	f:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8X8",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		edgeSize = 12,
		insets = { left = 3, right = 3, top = 3, bottom = 3 },
	})
	f:SetBackdropColor(0.04, 0.07, 0.11, 0.82)
	f:SetBackdropBorderColor(IDLE_COLOR[1], IDLE_COLOR[2], IDLE_COLOR[3], 0.8)
	f:Hide()

	-- Row 1: where you are, and your skill against what the water needs.
	f.place = UI.Font(f, "GameFontNormalSmall", "LEFT")
	f.place:SetPoint("TOPLEFT", 12, -9)
	f.place:SetWidth(135)
	f.place:SetWordWrap(false)
	f.skill = UI.Font(f, "GameFontHighlightSmall", "RIGHT")
	f.skill:SetPoint("TOPRIGHT", -12, -9)

	-- Row 2: cast timer with the bite window.
	local bar = CreateFrame("StatusBar", nil, f)
	self.bar = bar
	bar:SetSize(BAR_W, BAR_H)
	bar:SetPoint("TOP", 0, -26)
	bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	bar:SetStatusBarColor(IDLE_COLOR[1], IDLE_COLOR[2], IDLE_COLOR[3])
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(0)
	bar.bg = bar:CreateTexture(nil, "BACKGROUND")
	bar.bg:SetAllPoints()
	bar.bg:SetColorTexture(0, 0, 0, 0.55)
	bar.window = bar:CreateTexture(nil, "OVERLAY")
	bar.window:SetColorTexture(WINDOW_COLOR[1], WINDOW_COLOR[2], WINDOW_COLOR[3], 0.3)
	bar.window:SetHeight(BAR_H)
	bar.median = bar:CreateTexture(nil, "OVERLAY", nil, 1)
	bar.median:SetColorTexture(1, 0.92, 0.5, 0.95)
	bar.median:SetSize(2, BAR_H + 6)
	bar.left = UI.Font(bar, "GameFontHighlightSmall", "LEFT")
	bar.left:SetPoint("LEFT", 6, 0)
	bar.rightText = UI.Font(bar, "GameFontHighlightSmall", "RIGHT")
	bar.rightText:SetPoint("RIGHT", -6, 0)
	bar:SetScript("OnEnter", function(widget)
		local early, typical, late, n = ns.Advisor.BiteWindow(ns.db.bites)
		if early then
			UI.ShowTooltip(widget, "Your bite window", ("From your last %d casts, you usually reel in %.0f-%.0f seconds after casting (typically %.0f). The bar glows in that window: watch the bobber."):format(n, early, late, typical))
		else
			UI.ShowTooltip(widget, "Your bite window", "After a few catches FishFinder learns when your fish usually bite and highlights that part of the bar.")
		end
	end)
	bar:SetScript("OnLeave", GameTooltip_Hide)
	-- The bar only takes hover (for its tooltip); clicks and drags go to the HUD.
	bar:SetMouseClickEnabled(false)

	-- Glowing ring around the bar while you're in the bite window.
	local glow = f:CreateTexture(nil, "BORDER")
	glow:SetPoint("TOPLEFT", bar, -3, 3)
	glow:SetPoint("BOTTOMRIGHT", bar, 3, -3)
	glow:SetColorTexture(WINDOW_COLOR[1], WINDOW_COLOR[2], WINDOW_COLOR[3], 1)
	glow:Hide()
	local pulse = glow:CreateAnimationGroup()
	pulse:SetLooping("BOUNCE")
	-- A slow, gentle pulse so it doesn't pull your eye off the bobber.
	local fade = pulse:CreateAnimation("Alpha")
	fade:SetFromAlpha(0.35)
	fade:SetToAlpha(0.8)
	fade:SetDuration(0.9)
	self.glow, self.pulse = glow, pulse

	-- Row 3: lure (left, takes the space the session text leaves) and session.
	f.session = UI.Font(f, "GameFontHighlightSmall", "RIGHT")
	f.session:SetPoint("TOPRIGHT", -12, -50)
	f.lure = UI.Font(f, "GameFontHighlightSmall", "LEFT")
	f.lure:SetPoint("TOPLEFT", 12, -50)
	f.lure:SetPoint("RIGHT", f.session, "LEFT", -8, 0)
	f.lure:SetWordWrap(false)

	-- Row 4: hint.
	f.hint = UI.Font(f, "GameFontDisableSmall", "CENTER")
	f.hint:SetPoint("BOTTOM", 0, 9)
	f.hint:SetWidth(BAR_W)
	f.hint:SetWordWrap(false)

	-- Popup text above the HUD for catches, escapes and skill-ups.
	local flash = f:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
	flash:SetPoint("BOTTOM", f, "TOP", 0, 6)
	flash:SetAlpha(0)
	local flashAnim = flash:CreateAnimationGroup()
	local flashFade = flashAnim:CreateAnimation("Alpha")
	flashFade:SetFromAlpha(1)
	flashFade:SetToAlpha(0)
	flashFade:SetStartDelay(1.4)
	flashFade:SetDuration(0.8)
	flashAnim:SetScript("OnFinished", function() flash:SetAlpha(0) end)
	self.flash, self.flashAnim = flash, flashAnim

	-- Cast button (left) and lure button (right).
	local cast = SecureIconButton("FishFinderHUDCastButton", f, 38)
	cast:SetPoint("RIGHT", f, "LEFT", -4, 0)
	cast.icon:SetTexture(C_Spell.GetSpellTexture(ns.FISHING) or "Interface\\Icons\\Trade_Fishing")
	cast:SetScript("OnEnter", function(widget)
		UI.ShowTooltip(widget, "Cast " .. ns.FISHING, "Bind one key to cast and reel in: Options > Keybindings > AddOns > FishFinder.")
	end)
	self.castButton = cast

	local lure = SecureIconButton("FishFinderHUDLureButton", f, 38)
	lure:SetPoint("LEFT", f, "RIGHT", 4, 0)
	lure:SetScript("OnEnter", function(widget) HUD:LureTooltip(widget) end)
	self.lureButton = lure

	ns:AfterCombat("hudCast", function()
		cast:SetAttribute("type", "spell")
		cast:SetAttribute("spell", ns.FISHING)
	end)

	self:ApplySettings()
	self:RestorePosition()
	self:ShowIdleBar()

	C_Timer.NewTicker(1, function()
		if f:IsShown() then HUD:UpdateInfo() end
	end)
end

---------------------------------------------------------------------------
-- Position and settings
---------------------------------------------------------------------------
function HUD:SavePosition()
	local point, _, relPoint, x, y = self.frame:GetPoint()
	ns.db.hudPos = { point, relPoint, x, y }
end

-- The HUD holds secure buttons, so the game won't let it move, scale or
-- change in combat. These wait until combat ends.
function HUD:RestorePosition()
	if InCombatLockdown() then
		ns:AfterCombat("hudPosition", function() HUD:RestorePosition() end)
		return
	end
	local f = self.frame
	f:ClearAllPoints()
	local pos = ns.db.hudPos
	if pos then
		f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
	else
		-- Low and centered: clear of where the bobber usually lands.
		f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 260)
	end
end

function HUD:ResetPosition()
	ns.db.hudPos = nil
	self:RestorePosition()
end

function HUD:ApplySettings()
	if InCombatLockdown() then
		ns:AfterCombat("hudSettings", function() HUD:ApplySettings() end)
		return
	end
	local s = ns.db.settings
	local f = self.frame
	local scale = s.hudScale or 1
	if f:GetScale() ~= scale then
		-- Keep the HUD's center where it is on screen while it changes size.
		local x, y = f:GetCenter()
		local before = f:GetEffectiveScale()
		f:SetScale(scale)
		if x then
			local after = f:GetEffectiveScale()
			f:ClearAllPoints()
			f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x * before / after, y * before / after)
			self:SavePosition()
		end
	end
	-- Locked = click-through, so it never blocks a click on the bobber.
	f:EnableMouse(not s.hudLocked)
	self.bar:SetMouseMotionEnabled(not s.hudLocked)
	self:UpdateVisibility()
end

---------------------------------------------------------------------------
-- Visibility
---------------------------------------------------------------------------
function HUD:ShouldShow()
	if self.preview then return true end
	local mode = ns.db.settings.hudMode
	if mode == "hidden" then return false end
	if mode == "always" or ns.Tracker.casting or ns.FishingMode.active then return true end
	return mode == "pole" and ns.Player.poleEquipped or false
end

function HUD:UpdateVisibility()
	if not self.frame then return end
	local show = self:ShouldShow()
	if show == self.frame:IsShown() then return end
	-- The HUD holds secure buttons, so it can only be shown or hidden out of combat.
	if InCombatLockdown() then
		ns:AfterCombat("hudVisibility", function() HUD:UpdateVisibility() end)
		return
	end
	self.frame:SetShown(show)
	if show then
		self:UpdateInfo()
	end
end

---------------------------------------------------------------------------
-- Timer bar
---------------------------------------------------------------------------
function HUD:PlaceWindow(duration)
	local bar = self.bar
	local early, typical, late = ns.Advisor.BiteWindow(ns.db.bites)
	if not early or not duration or duration <= 0 then
		bar.window:Hide()
		bar.median:Hide()
		self.window = nil
		return
	end
	local x1 = BAR_W * math.min(1, early / duration)
	local x2 = BAR_W * math.min(1, late / duration)
	bar.window:ClearAllPoints()
	bar.window:SetPoint("LEFT", bar, "LEFT", x1, 0)
	bar.window:SetWidth(math.max(2, x2 - x1))
	bar.window:Show()
	bar.median:ClearAllPoints()
	bar.median:SetPoint("CENTER", bar, "LEFT", BAR_W * math.min(1, typical / duration), 0)
	bar.median:Show()
	self.window = { early, late }
end

function HUD:SetInWindow(inWindow)
	if inWindow == self.inWindow then return end
	self.inWindow = inWindow
	local color = inWindow and WINDOW_COLOR or IDLE_COLOR
	self.bar:SetStatusBarColor(color[1], color[2], color[3])
	self.frame:SetBackdropBorderColor(color[1], color[2], color[3], inWindow and 1 or 0.8)
	if inWindow then
		self.glow:Show()
		self.pulse:Play()
	else
		self.pulse:Stop()
		self.glow:Hide()
	end
	self:UpdateHint()
end

function HUD:ShowIdleBar()
	self.bar:SetScript("OnUpdate", nil)
	self.lastTenth = nil
	self.bar:SetValue(0)
	self:PlaceWindow(self.lastDuration or 20)
	self:SetInWindow(false)
	local n = #ns.db.bites
	if self.window then
		self.bar.left:SetText(C(Util.GREY, "Ready"))
		self.bar.rightText:SetText(C(Util.GREY, ("bites %.0f-%.0fs"):format(self.window[1], self.window[2])))
	else
		self.bar.left:SetText(C(Util.GREY, "Ready"))
		self.bar.rightText:SetText(C(Util.GREY, ("learning bite timing %d/5"):format(math.min(n, 5))))
	end
end

function HUD:StartBar(start, finish, preview)
	self.preview = preview
	self.barStart = start
	self.barEnd = finish or (start + 20)
	local duration = self.barEnd - self.barStart
	self.lastDuration = duration
	self:PlaceWindow(duration)
	self:SetInWindow(false)
	self.bar:SetScript("OnUpdate", function() HUD:UpdateBar() end)
	self:UpdateVisibility()
	self:UpdateHint()
end

function HUD:UpdateBar()
	local now = GetTime()
	local duration = self.barEnd - self.barStart
	local elapsed = now - self.barStart
	if elapsed >= duration then
		self:StopBar()
		return
	end
	self.bar:SetValue(elapsed / duration)
	self:SetInWindow(self.window ~= nil and elapsed >= self.window[1] and elapsed <= self.window[2])
	-- Text changes ten times a second at most; skip the rest of the frames.
	local tenth = math.floor(elapsed * 10)
	if tenth ~= self.lastTenth then
		self.lastTenth = tenth
		self.bar.left:SetText(("%.1fs"):format(tenth / 10))
		self.bar.rightText:SetText(("%ds left"):format(math.ceil(duration - elapsed)))
	end
end

function HUD:StopBar()
	local wasPreview = self.preview
	self.preview = nil
	self:ShowIdleBar()
	self:UpdateHint()
	if wasPreview then
		self:UpdateVisibility()
	end
end

-- A fake 20 second cast so you can see and place the HUD.
function HUD:Preview()
	if not self.frame then return end
	if InCombatLockdown() then
		ns.Print("The preview can't start in combat.")
		return
	end
	-- The FishFinder window would cover the HUD.
	if ns.Main.frame and ns.Main.frame:IsShown() then
		ns.Main.frame:Hide()
	end
	self:StartBar(GetTime(), GetTime() + 20, true)
	self:Flash(C(Util.BLUE, "Preview"))
	if ns.db.settings.hudLocked then
		ns.Print("To move the HUD: /ff hud unlock, drag it, then /ff hud lock.")
	else
		ns.Print("Drag the HUD to move it, then /ff hud lock.")
	end
end

---------------------------------------------------------------------------
-- Text rows
---------------------------------------------------------------------------
function HUD:Flash(text)
	if not ns.db.settings.catchPopups then return end
	self.flash:SetText(text)
	self.flash:SetAlpha(1)
	self.flashAnim:Stop()
	self.flashAnim:Play()
end

function HUD:UpdateHint()
	local f = self.frame
	if not f then return end
	local keys = { ns.FishingMode.BindingKeys() }
	local key = keys[1] and GetBindingText(keys[1]) or nil
	local oneKey = key and ns.db.settings.oneKey
	local interactOn = ns.FishingMode.InteractKeyOn()
	local reelKey = oneKey and interactOn
	-- One line, about 50 characters at most, so it fits the HUD.
	local text
	if self.inWindow then
		text = C(Util.YELLOW, reelKey and ("Bite time: press %s on the splash"):format(key) or "Bite time: watch for the splash")
	elseif ns.Tracker.casting or self.preview then
		text = reelKey and ("Splash? Press %s to reel in"):format(key) or "Splash? Right-click the bobber"
	elseif oneKey and not interactOn then
		text = C(Util.ORANGE, "Turn on Interact Key: Gameplay > Controls")
	elseif key then
		text = ("Press %s to cast"):format(key)
	else
		text = "Bind a cast key: Keybindings > AddOns"
	end
	f.hint:SetText(text)
	self.castButton.hotkey:SetText(key or "")
end

local function LureLine(P, advice)
	if not P.poleEquipped then
		return C(Util.GREY, "No fishing pole equipped")
	end
	local active, left = P:LureState()
	if active then
		local name = P.lastLure and P.lastLure.name or "Lure"
		local color = left < 60 and Util.ORANGE or Util.GREEN
		return ("%s %s"):format(name, C(color, Util.Clock(left)))
	end
	if advice.status == "lure" then
		local verb = advice.inBags and "Use" or "Get"
		return C(advice.inBags and Util.YELLOW or Util.ORANGE, ("%s %s (+%d)"):format(verb, advice.lure.name, advice.lure.bonus))
	elseif advice.status == "ok" then
		return C(Util.GREY, "No lure needed here")
	elseif advice.status == "short" then
		return C(Util.ORANGE, "Skill too low, even with a lure")
	end
	return C(Util.GREY, "No lure")
end

function HUD:UpdateInfo()
	local f = self.frame
	if not f then return end
	local P = ns.Player
	local place = (P.sub and P.sub ~= "" and P.sub ~= P.zone) and P.sub or P.zone or ""
	f.place:SetText(place)

	local advice = P:Advice()
	self.advice = advice
	if not P.rank then
		f.skill:SetText(C(Util.GREY, "Fishing not learned"))
	elseif advice.noEscape then
		-- "Skill 180 (need 225) 45%": the % is how many bites you land here.
		f.skill:SetText(("Skill %s (need %d) %s"):format(
			C(Util.ChanceColor(advice.chance), advice.skill), advice.noEscape,
			C(Util.ChanceColor(advice.chance), advice.chance .. "%")))
	else
		f.skill:SetText(("Skill %d"):format(advice.skill))
	end

	f.lure:SetText(LureLine(P, advice))
	local s = ns.Tracker.session
	f.session:SetText(s and ("%d caught%s"):format(s.catches, s.escapes > 0 and C(Util.ORANGE, (", %d got away"):format(s.escapes)) or "") or "")
	self:UpdateHint()
	self:UpdateLureButton(advice)
	self:CheckLureTimer(P)
end

-- Lure button: applies the advised lure from your bags to your pole.
function HUD:UpdateLureButton(advice)
	local b = self.lureButton
	local P = ns.Player
	local lure = advice.status == "lure" and advice.lure or nil
	local usable = lure and advice.inBags and P.poleEquipped and not P:LureState()
	b.lure, b.usable = lure, usable
	local icon = lure and (P.lureIcons[lure.name] or UI.ItemIcon(lure.id)) or UI.ItemIcon(ns.Lures[1].id)
	b.icon:SetTexture(icon)
	b.icon:SetDesaturated(not usable)
	b.icon:SetAlpha(usable and 1 or 0.5)
	b.count:SetText(lure and (P.owned[lure.name] or 0) > 0 and P.owned[lure.name] or "")

	-- By item ID where known, so it works on every client language.
	local wanted = usable and (lure.id and ("item:" .. lure.id) or lure.name) or nil
	if wanted == b.attributeLure then return end
	ns:AfterCombat("hudLure", function()
		if wanted then
			b:SetAttribute("type", "item")
			b:SetAttribute("item", wanted)
			b:SetAttribute("target-slot", ns.MAINHAND_SLOT)
		else
			b:SetAttribute("type", nil)
		end
		b.attributeLure = wanted
	end)
end

function HUD:LureTooltip(owner)
	local b = self.lureButton
	local advice = self.advice or ns.Player:Advice()
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetText("Lure", 1, 1, 1)
	if b.usable then
		GameTooltip:AddLine(("Click to put %s (+%d) on your pole."):format(b.lure.name, b.lure.bonus), nil, nil, nil, true)
	elseif b.lure then
		GameTooltip:AddLine(("%s (+%d) would help here. %s"):format(b.lure.name, b.lure.bonus,
			(ns.Player.owned[b.lure.name] or 0) > 0 and "" or ("Source: " .. (b.lure.source or "unknown") .. ".")), nil, nil, nil, true)
	elseif advice.status == "ok" then
		GameTooltip:AddLine("Your skill is high enough here; a lure won't help.", nil, nil, nil, true)
	else
		GameTooltip:AddLine("No lure suggestion right now.", nil, nil, nil, true)
	end
	GameTooltip:Show()
end

-- Reminds you once when your lure is about to run out, and when it's gone.
function HUD:CheckLureTimer(P)
	if not ns.db.settings.lureReminder then return end
	local active, left = P:LureState()
	if active and left <= 30 and not self.warnedLure then
		self.warnedLure = true
		self:Flash(C(Util.ORANGE, "Lure running out"))
	elseif not active and self.hadLure and P.poleEquipped then
		self:Flash(C(Util.ORANGE, "Lure expired"))
	end
	if active and left > 30 then
		self.warnedLure = false
	end
	self.hadLure = active
end

---------------------------------------------------------------------------
-- Wiring
---------------------------------------------------------------------------
ns:Listen("LOGIN", function()
	HUD:Build()
end)

ns:Listen("PLAYER_CHANGED", function()
	HUD:UpdateVisibility()
	if HUD.frame and HUD.frame:IsShown() then HUD:UpdateInfo() end
end)

ns:Listen("CAST_START", function(start, finish)
	if HUD.frame then HUD:StartBar(start, finish) end
end)

ns:Listen("CAST_STOP", function()
	if HUD.frame and not HUD.preview then HUD:StopBar() end
end)

ns:Listen("FISHING_MODE", function()
	HUD:UpdateVisibility()
end)

ns:Listen("CATCH", function(items)
	if not HUD.frame then return end
	local parts = {}
	for _, item in ipairs(items) do
		parts[#parts + 1] = ("%s%s|r%s"):format(UI.QualityPrefix(item.quality), item.name, item.count > 1 and (" x" .. item.count) or "")
	end
	HUD:Flash(table.concat(parts, ", "))
	HUD:UpdateInfo()
end)

ns:Listen("ESCAPED", function()
	if not HUD.frame then return end
	local advice = ns.Player:Advice()
	if advice.status == "lure" then
		HUD:Flash(C(Util.RED, "Got away!") .. C(Util.YELLOW, (" Try %s"):format(advice.lure.name)))
	else
		HUD:Flash(C(Util.RED, "Got away!"))
	end
	HUD:UpdateInfo()
end)

ns:Listen("TOO_EARLY", function()
	if HUD.frame then HUD:Flash(C(Util.ORANGE, "Too early: wait for the splash")) end
end)

ns:Listen("SKILL_UP", function(rank)
	if HUD.frame then HUD:Flash(C(Util.BLUE, ("%s %d"):format(ns.FISHING, rank))) end
end)

ns:On("UPDATE_BINDINGS", function()
	HUD:UpdateHint()
end)
