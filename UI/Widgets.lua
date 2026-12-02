-- Small UI building blocks shared by the HUD and the main window.
local _, ns = ...

local UI = {}
ns.UI = UI

UI.ROW_HEIGHT = 20
UI.FISH_ICON = "Interface\\Icons\\INV_Misc_Fish_02"
UI.UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

function UI.Font(parent, template, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
	if justify then
		fs:SetJustifyH(justify)
	end
	return fs
end

function UI.Button(parent, text, width, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width or 110, 22)
	b:SetText(text)
	b:SetScript("OnClick", onClick)
	return b
end

local function ShowTooltip(owner, title, body)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetText(title, 1, 1, 1)
	if body then
		GameTooltip:AddLine(body, nil, nil, nil, true)
	end
	GameTooltip:Show()
end
UI.ShowTooltip = ShowTooltip

function UI.Check(parent, label, tooltip, get, set)
	local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	c:SetSize(24, 24)
	c.Text:SetFontObject("GameFontHighlight")
	c.Text:SetText(label)
	c.Refresh = function(self) self:SetChecked(get() and true or false) end
	c:SetScript("OnShow", c.Refresh)
	c:SetScript("OnClick", function(self)
		set(self:GetChecked() and true or false)
	end)
	if tooltip then
		c:SetScript("OnEnter", function(self) ShowTooltip(self, label, tooltip) end)
		c:SetScript("OnLeave", GameTooltip_Hide)
	end
	return c
end

-- Item quality color as a "|cffRRGGBB" prefix.
function UI.QualityPrefix(quality)
	local c = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
	return c and c.hex or "|cffffffff"
end

function UI.ItemIcon(id, fallback)
	local icon = id and C_Item.GetItemIconByID(id)
	return icon or fallback or UI.UNKNOWN_ICON
end

function UI.MapName(mapID)
	local info = mapID and C_Map.GetMapInfo(mapID)
	return info and info.name or ("Map " .. tostring(mapID))
end

-- Drops a map pin and turns on the arrow to it.
function UI.SetWaypoint(mapID, x, y, label)
	if not (UiMapPoint and C_Map.CanSetUserWaypointOnMap and C_Map.CanSetUserWaypointOnMap(mapID)) then
		ns.Print("Can't place a map pin on that map.")
		return
	end
	C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(mapID, x / 100, y / 100))
	if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
		C_SuperTrack.SetSuperTrackedUserWaypoint(true)
	end
	ns.Print("Map pin set: %s, %s (%d, %d)", label or "fishing spot", UI.MapName(mapID), x, y)
end

---------------------------------------------------------------------------
-- Scrolling list. Each element is a table:
--   text, right, icon, indent, header (bool), selected (bool),
--   onClick(element, mouseButton), tooltip(GameTooltip, element)
---------------------------------------------------------------------------
local function RowClick(row, button)
	local data = row.data
	if data and data.onClick then
		data.onClick(data, button)
	end
end

local function RowEnter(row)
	local data = row.data
	if data and data.tooltip then
		GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
		data.tooltip(GameTooltip, data)
		GameTooltip:Show()
	end
end

local function InitRow(row, data)
	if not row.label then
		row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		row.bg = row:CreateTexture(nil, "BACKGROUND")
		row.bg:SetAllPoints()
		row.hl = row:CreateTexture(nil, "HIGHLIGHT")
		row.hl:SetAllPoints()
		row.hl:SetColorTexture(1, 1, 1, 0.08)
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(16, 16)
		row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.label:SetJustifyH("LEFT")
		row.label:SetWordWrap(false)
		row.right = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.right:SetJustifyH("RIGHT")
		row.right:SetPoint("RIGHT", -6, 0)
		row:SetScript("OnClick", RowClick)
		row:SetScript("OnEnter", RowEnter)
		row:SetScript("OnLeave", GameTooltip_Hide)
	end
	row.data = data

	local left = 6 + (data.indent or 0)
	row.icon:ClearAllPoints()
	if data.icon then
		row.icon:SetPoint("LEFT", left, 0)
		row.icon:SetTexture(data.icon)
		row.icon:Show()
		left = left + 20
	else
		row.icon:Hide()
	end
	row.label:ClearAllPoints()
	row.label:SetPoint("LEFT", left, 0)
	row.label:SetPoint("RIGHT", row.right, "LEFT", -8, 0)
	row.label:SetFontObject(data.header and "GameFontNormal" or "GameFontHighlightSmall")
	row.label:SetText(data.text or "")
	row.right:SetText(data.right or "")

	if data.header then
		row.bg:SetColorTexture(0.31, 0.76, 0.97, 0.12)
	elseif data.selected then
		row.bg:SetColorTexture(1, 0.82, 0, 0.16)
	else
		row.bg:SetColorTexture(0, 0, 0, 0)
	end
	row.hl:SetShown(data.onClick ~= nil)
end

function UI.List(parent)
	local box = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
	local bar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
	bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 4, 0)
	bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 4, 0)
	local view = CreateScrollBoxListLinearView()
	view:SetElementExtent(UI.ROW_HEIGHT)
	view:SetElementInitializer("Button", InitRow)
	ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
	if ScrollUtil.AddManagedScrollBarVisibilityBehavior then
		ScrollUtil.AddManagedScrollBarVisibilityBehavior(box, bar)
	end

	function box:SetRows(rows, keepScroll)
		local retain = keepScroll and ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition
		self:SetDataProvider(CreateDataProvider(rows), retain or nil)
	end
	return box
end

-- Collects list rows: rows:Add(text, right, fields), rows:Header(text), and
-- rows:Wrap(text, width, fields) for paragraphs.
function UI.Rows()
	local rows = {}
	function rows:Add(text, right, fields)
		local row = fields or {}
		row.text, row.right = text, right
		self[#self + 1] = row
		return row
	end
	function rows:Header(text, right)
		return self:Add(text, right, { header = true })
	end
	function rows:Wrap(text, width, fields)
		for _, line in ipairs(ns.Util.Wrap(text, width or 90)) do
			local row = {}
			for k, v in pairs(fields or {}) do
				row[k] = v
			end
			self:Add(line, nil, row)
		end
	end
	function rows:Blank()
		return self:Add("")
	end
	return rows
end
