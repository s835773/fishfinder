-- The FishFinder window (/ff): a tab bar and a content area for each page.
local _, ns = ...
local UI = ns.UI

local Main = { pages = {}, order = {} }
ns.Main = Main

local WIDTH, HEIGHT = 800, 520

-- Pages register themselves: page:Build(frame) once, page:Refresh() on show.
function Main:Register(name, title, page)
	page.name, page.title = name, title
	self.pages[name] = page
	self.order[#self.order + 1] = name
end

function Main:Build()
	local f = CreateFrame("Frame", "FishFinderFrame", UIParent, "BasicFrameTemplateWithInset")
	self.frame = f
	f:SetSize(WIDTH, HEIGHT)
	f:SetPoint("CENTER")
	f:SetFrameStrata("HIGH")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	f.TitleText:SetText("FishFinder " .. ns.VERSION)
	f:Hide()
	table.insert(UISpecialFrames, "FishFinderFrame") -- Escape closes it

	for i, name in ipairs(self.order) do
		local page = self.pages[name]
		local tab = UI.Button(f, page.title, 104, function() Main:Show(name) end)
		tab:SetPoint("TOPLEFT", 10 + (i - 1) * 108, -30)
		page.tab = tab
	end

	local content = CreateFrame("Frame", nil, f)
	content:SetPoint("TOPLEFT", 12, -60)
	content:SetPoint("BOTTOMRIGHT", -12, 10)
	for _, name in ipairs(self.order) do
		local page = self.pages[name]
		page.frame = CreateFrame("Frame", nil, content)
		page.frame:SetAllPoints()
		page.frame:Hide()
		page:Build(page.frame)
	end

	f:SetScript("OnShow", function() Main:Refresh() end)
	self.current = self.order[1]
end

function Main:Show(name)
	if not self.frame then self:Build() end
	self.current = name
	for _, other in ipairs(self.order) do
		local page = self.pages[other]
		page.frame:SetShown(other == name)
		if other == name then
			page.tab:LockHighlight()
		else
			page.tab:UnlockHighlight()
		end
	end
	if self.frame:IsShown() then
		self:Refresh()
	else
		self.frame:Show() -- OnShow refreshes
	end
end

function Main:Toggle(name)
	if not self.frame then self:Build() end
	if self.frame:IsShown() and (not name or name == self.current) then
		self.frame:Hide()
	else
		self:Show(name or self.current)
	end
end

function Main:Refresh()
	if not (self.frame and self.frame:IsShown()) then return end
	local page = self.pages[self.current]
	if page and page.Refresh then
		page:Refresh()
	end
end

-- Refresh at most twice a second while new data is coming in.
local queued = false
function Main:QueueRefresh()
	if queued or not (self.frame and self.frame:IsShown()) then return end
	queued = true
	C_Timer.After(0.5, function()
		queued = false
		Main:Refresh()
	end)
end

for _, message in ipairs({ "CATCH", "ESCAPED", "PLAYER_CHANGED", "SESSION_RESET", "SKILL_UP" }) do
	ns:Listen(message, function() Main:QueueRefresh() end)
end
-- The setup steps and Options page show your cast key.
ns:On("UPDATE_BINDINGS", function() Main:QueueRefresh() end)

-- Global entry points: key binding and the minimap addon menu.
function FishFinder_Toggle()
	Main:Toggle()
end

function FishFinder_OnAddonCompartmentClick()
	Main:Toggle()
end

function FishFinder_OnAddonCompartmentEnter(_, button)
	GameTooltip:SetOwner(button or UIParent, "ANCHOR_LEFT")
	GameTooltip:SetText("FishFinder", 1, 1, 1)
	local t = ns.db and ns.db.totals
	if t then
		GameTooltip:AddLine(("%d catches, %d got away"):format(t.catches, t.escapes), nil, nil, nil, true)
	end
	GameTooltip:AddLine("Click to open. /ff help lists commands.", 0.6, 0.6, 0.6, true)
	GameTooltip:Show()
end

function FishFinder_OnAddonCompartmentLeave()
	GameTooltip:Hide()
end
