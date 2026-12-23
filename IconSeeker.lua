-- Adds a search box, colour swatches and Theme/Class filters to the game's icon pickers.
-- Our own grid is laid over Blizzard's one. Picking an icon only changes the preview texture, which is
-- what the Okay button saves, so no addon values end up in Blizzard's picker tables.
local ADDON, ns = ...

local STRIDE, BAR_HEIGHT = 10, 60
local SWATCHES = {
	red = { .85, .12, .1 }, orange = { 1, .5, .05 }, yellow = { 1, .85, .15 }, green = { .2, .75, .2 },
	teal = { .1, .75, .72 }, blue = { .2, .4, 1 }, purple = { .58, .25, .9 }, pink = { 1, .45, .75 },
	brown = { .48, .3, .15 }, black = { .04, .04, .04 }, white = { .95, .95, .95 }, grey = { .5, .5, .5 },
}
local CLASS_NAMES = { deathknight = "Death Knight", demonhunter = "Demon Hunter" }
local THEME_NAMES = { pvp = "PvP" }

local function Title(word)
	return CLASS_NAMES[word] or THEME_NAMES[word] or (word:gsub("^%l", string.upper))
end

local function TitleList(words)
	local out = {}
	for i, word in ipairs(words) do out[i] = Title(word) end
	return table.concat(out, ", ")
end

local overlays = {}

---------------------------------------------------------------------------------------------------
-- Tag editor (right-click an icon)
---------------------------------------------------------------------------------------------------
local editor
local HELP_TEXT = "Add or delete keywords, separated by spaces."

local function RefreshAll()
	for _, overlay in pairs(overlays) do
		if overlay:IsVisible() then overlay:ApplyFilter(true) end
	end
end

local function CreateEditor()
	editor = CreateFrame("Frame", "IconSeekerTagEditor", UIParent, "BackdropTemplate")
	editor:SetSize(380, 256)
	editor:SetFrameStrata("DIALOG")
	editor:SetToplevel(true)
	editor:SetClampedToScreen(true)
	editor:EnableMouse(true)
	editor:SetBackdrop({
		bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true, tileSize = 32, edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 },
	})

	editor.icon = editor:CreateTexture(nil, "ARTWORK")
	editor.icon:SetSize(36, 36)
	editor.icon:SetPoint("TOPLEFT", 14, -14)
	editor.name = editor:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	editor.name:SetPoint("TOPLEFT", editor.icon, "TOPRIGHT", 8, -2)
	editor.name:SetPoint("RIGHT", -14, 0)
	editor.name:SetJustifyH("LEFT")
	editor.name:SetWordWrap(false)
	editor.help = editor:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	editor.help:SetPoint("TOPLEFT", 16, -86)
	editor.idText = editor:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	editor.idText:SetPoint("TOPLEFT", editor.name, "BOTTOMLEFT", 0, -5)

	local box = CreateFrame("Frame", nil, editor, "BackdropTemplate")
	box:SetPoint("TOPLEFT", 12, -102)
	box:SetPoint("BOTTOMRIGHT", -12, 42)
	box:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 },
	})
	box:SetBackdropColor(0, 0, 0, .6)
	box:EnableMouse(true)

	local edit = CreateFrame("EditBox", nil, box)
	edit:SetPoint("TOPLEFT", 8, -8)
	edit:SetPoint("BOTTOMRIGHT", -8, 8)
	edit:SetMultiLine(true)
	edit:SetAutoFocus(false)
	edit:SetMaxLetters(600)
	edit:SetFontObject("ChatFontNormal")
	box:SetScript("OnMouseDown", function() edit:SetFocus() end)
	editor.edit = edit

	local function Save()
		ns.SetTags(editor.id, edit:GetText())
		editor:Hide()
		RefreshAll()
	end
	edit:SetScript("OnEnterPressed", Save)
	edit:SetScript("OnEscapePressed", function() editor:Hide() end)

	local function Button(text, width, ...)
		local button = CreateFrame("Button", nil, editor, "UIPanelButtonTemplate")
		button:SetSize(width, 22)
		button:SetText(text)
		button:SetPoint(...)
		return button
	end

	-- Addons may not write to the clipboard, so show the text selected and let the player press Ctrl+C.
	local copy = CreateFrame("EditBox", nil, editor, "InputBoxTemplate")
	copy:SetPoint("TOPLEFT", 192, -56)
	copy:SetPoint("TOPRIGHT", -14, -56)
	copy:SetHeight(22)
	copy:SetAutoFocus(false)
	copy:SetFontObject("GameFontHighlightSmall")
	copy:Hide()
	editor.copy = copy
	local function StartCopy(text)
		copy.value = text
		copy:SetText(text)
		copy:Show()
		copy:SetFocus()
		copy:HighlightText()
		editor.help:SetText("|cff19ff19Press Ctrl+C to copy.|r")
	end
	function editor.StopCopy(message)
		copy:Hide()
		editor.help:SetText(message or HELP_TEXT)
	end
	copy:SetScript("OnTextChanged", function(self, userInput)
		if userInput then
			self:SetText(self.value)
			self:HighlightText()
		end
	end)
	copy:SetScript("OnKeyDown", function(self, key)
		if key == "C" and (IsControlKeyDown() or IsMetaKeyDown()) then
			local value = self.value
			-- Wait until the game has done the copy before taking the field away.
			C_Timer.After(.1, function()
				if copy:IsShown() and copy.value == value then
					editor.StopCopy("|cff19ff19Copied.|r " .. HELP_TEXT)
					edit:SetFocus()
				end
			end)
		end
	end)
	local function Cancel()
		editor.StopCopy()
		edit:SetFocus()
	end
	copy:SetScript("OnEnterPressed", Cancel)
	copy:SetScript("OnEscapePressed", Cancel)
	editor.copyName = Button("Copy name", 88, "TOPLEFT", 12, -56)
	editor.copyName:SetScript("OnClick", function() StartCopy(ns.entries[editor.id].name) end)
	editor.copyID = Button("Copy ID", 76, "TOPLEFT", 104, -56)
	editor.copyID:SetScript("OnClick", function() StartCopy(tostring(editor.id)) end)

	editor.save = Button("Save", 80, "BOTTOMRIGHT", -98, 13)
	editor.save:SetScript("OnClick", Save)
	editor.cancel = Button("Cancel", 80, "BOTTOMRIGHT", -12, 13)
	editor.cancel:SetScript("OnClick", function() editor:Hide() end)
	editor.reset = Button("Undo my changes", 130, "BOTTOMLEFT", 12, 13)
	editor.reset:SetScript("OnClick", function()
		ns.ResetTags(editor.id)
		editor:Hide()
		RefreshAll()
	end)
	editor:Hide()
end

local function OpenEditor(item, overlay)
	if not item.id then return end
	if not editor then CreateEditor() end
	local entry = ns.entries[item.id]
	editor.id = item.id
	editor.icon:SetTexture(item.icon)
	editor.name:SetText(entry and entry.name or ("Icon " .. item.id))
	editor.idText:SetText("ID: " .. item.id)
	editor.copyName:SetEnabled(entry ~= nil)
	editor.StopCopy()
	editor.edit:SetText(table.concat(ns.GetTags(item.id), " "))
	editor.reset:SetEnabled(IconSeekerDB.tags[item.id] ~= nil)
	editor:ClearAllPoints()
	editor:SetPoint("CENTER", overlay, "CENTER")
	editor:Show()
	editor:Raise()
	editor.edit:SetFocus()
end

---------------------------------------------------------------------------------------------------
-- Grid buttons
---------------------------------------------------------------------------------------------------
local function ShowIconTooltip(button)
	local item = button.item
	if not item then return end
	GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
	local entry = item.id and ns.entries[item.id]
	GameTooltip:SetText(entry and entry.name or ("Icon " .. tostring(item.id or item.icon)), 1, 1, 1)
	if entry then
		for _, row in ipairs({ { "Colour", "colors" }, { "Theme", "themes" }, { "Class", "classes" } }) do
			local list = ns.GetList(entry, row[2])
			if #list > 0 then GameTooltip:AddDoubleLine(row[1], TitleList(list), 1, .82, 0, 1, 1, 1) end
		end
	end
	if item.id then
		local tags = ns.GetTags(item.id)
		if #tags > 0 then GameTooltip:AddLine(table.concat(tags, ", "), .75, .75, .75, true) end
		GameTooltip:AddLine("Right-click to edit keywords", .1, 1, .1)
	end
	GameTooltip:Show()
end

local function SetupButton(button)
	button:SetSize(36, 36)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button.Icon = button:CreateTexture(nil, "ARTWORK")
	button.Icon:SetAllPoints()
	button.Selected = button:CreateTexture(nil, "OVERLAY")
	button.Selected:SetAllPoints()
	button.Selected:SetTexture("Interface\\Buttons\\CheckButtonHilight")
	button.Selected:SetBlendMode("ADD")
	button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	button:SetScript("OnEnter", ShowIconTooltip)
	button:SetScript("OnLeave", function() GameTooltip:Hide() end)
	button:SetScript("OnClick", function(self, mouse)
		if mouse == "RightButton" then
			OpenEditor(self.item, self.overlay)
		else
			self.overlay:Pick(self.item)
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Overlay on one picker window
---------------------------------------------------------------------------------------------------
local OverlayMixin = {}

function OverlayMixin:SelectedIcon()
	local texture = self.popup.BorderBox.SelectedIconArea.SelectedIconButton:GetIconTexture()
	return texture and (ns.ResolveID(texture) or texture)
end

function OverlayMixin:IsSelected(item)
	return self.selected ~= nil and (item.id or item.icon) == self.selected
end

function OverlayMixin:UpdateSelection(scroll)
	self.selected = self:SelectedIcon()
	self.ScrollBox:ForEachFrame(function(button)
		if button.item then button.Selected:SetShown(self:IsSelected(button.item)) end
	end)
	if scroll then
		for i, item in ipairs(self.results) do
			if self:IsSelected(item) then
				self.ScrollBox:ScrollToElementDataIndex(i, ScrollBoxConstants.AlignCenter)
				return
			end
		end
	end
end

function OverlayMixin:Pick(item)
	local area = self.popup.BorderBox.SelectedIconArea
	area.SelectedIconButton:SetIconTexture(item.icon)
	area.SelectedIconText.SelectedIconDescription:SetText(ICON_SELECTION_CLICK)
	area.SelectedIconText.SelectedIconDescription:SetFontObject(GameFontHighlightSmall)
	PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	self:UpdateSelection()
end

function OverlayMixin:ApplyFilter(keepScroll)
	self.results, self.filtered = ns.Filter(self.icons, self.filter)
	self.ScrollBox:SetDataProvider(CreateIndexRangeDataProvider(#self.results),
		keepScroll and ScrollBoxConstants.RetainScrollPosition or ScrollBoxConstants.DiscardScrollPosition)
	self.Empty:SetShown(#self.results == 0)
	self.Count:SetText(BreakUpLargeNumbers(#self.results) .. (#self.results == 1 and " icon" or " icons"))
	self.Reset:SetShown(self.filtered)
	self:UpdateSelection()
end

-- Copy the game's list (known spells first, then everything), once per open or Spells/Items switch.
function OverlayMixin:RebuildIcons()
	ns.LoadData()
	local popup, icons, seen = self.popup, {}, {}
	if popup.iconDataProvider then
		for i = 1, popup:GetNumIcons() do
			local icon = popup:GetIconByIndex(i)
			if icon then
				local id = ns.ResolveID(icon)
				local key = id or icon
				if not seen[key] then
					seen[key] = true
					icons[#icons + 1] = { id = id, icon = icon }
				end
			end
		end
	end
	self.icons = icons
	self:ApplyFilter()
	self:UpdateSelection(true)
end

function OverlayMixin:QueueRebuild()
	if self.queued then return end
	self.queued = true
	C_Timer.After(0, function()
		self.queued = false
		if self:IsVisible() then self:RebuildIcons() end
	end)
end

function OverlayMixin:ClearFilter()
	self.filter = { text = "", colors = {} }
	self.Search:SetText("")
	self.Search:ClearFocus()
	for _, swatch in ipairs(self.swatches) do swatch.Ring:Hide() end
	self.Theme:GenerateMenu()
	self.Class:GenerateMenu()
end

local function CreateSwatch(overlay, color, index)
	local swatch = CreateFrame("Button", nil, overlay)
	swatch:SetSize(18, 18)
	swatch:SetPoint("TOPLEFT", 8 + (index - 1) * 22, -34)
	swatch.Ring = swatch:CreateTexture(nil, "BACKGROUND")
	swatch.Ring:SetPoint("TOPLEFT", -2, 2)
	swatch.Ring:SetPoint("BOTTOMRIGHT", 2, -2)
	swatch.Ring:SetColorTexture(1, .82, 0)
	swatch.Ring:Hide()
	local edge = swatch:CreateTexture(nil, "BORDER")
	edge:SetAllPoints()
	edge:SetColorTexture(.35, .35, .35)
	local fill = swatch:CreateTexture(nil, "ARTWORK")
	fill:SetPoint("TOPLEFT", 1, -1)
	fill:SetPoint("BOTTOMRIGHT", -1, 1)
	fill:SetColorTexture(unpack(SWATCHES[color]))
	swatch:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	swatch:SetScript("OnClick", function()
		local on = not overlay.filter.colors[color]
		overlay.filter.colors[color] = on or nil
		swatch.Ring:SetShown(on)
		overlay:ApplyFilter()
	end)
	swatch:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(Title(color), 1, 1, 1)
		GameTooltip:AddLine("Pick more than one to find icons that have them all.", nil, nil, nil, true)
		GameTooltip:Show()
	end)
	swatch:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return swatch
end

local function CreateFilterDropdown(overlay, field, list, anyText)
	local sorted = CopyTable(list)
	table.sort(sorted, function(a, b) return Title(a) < Title(b) end)
	local dropdown = CreateFrame("DropdownButton", nil, overlay, "WowStyle1DropdownTemplate")
	dropdown:SetWidth(122)
	local function IsSelected(value) return (overlay.filter[field] or "") == value end
	local function SetSelected(value)
		overlay.filter[field] = value ~= "" and value or nil
		overlay:ApplyFilter()
	end
	dropdown:SetupMenu(function(_, root)
		root:SetScrollMode(320)
		root:CreateRadio(anyText, IsSelected, SetSelected, "")
		for _, value in ipairs(sorted) do root:CreateRadio(Title(value), IsSelected, SetSelected, value) end
	end)
	return dropdown
end

local function CreateOverlay(popup)
	local selector = popup.IconSelector
	local overlay = Mixin(CreateFrame("Frame", nil, selector), OverlayMixin)
	overlay.popup, overlay.icons, overlay.results = popup, {}, {}
	overlay.filter, overlay.swatches = { text = "", colors = {} }, {}
	overlay:SetAllPoints(selector)
	overlay:SetFrameLevel(selector:GetFrameLevel() + 60)
	-- Covers Blizzard's invisible grid, so it must swallow the mouse.
	overlay:EnableMouse(true)
	overlay:EnableMouseWheel(true)
	overlay:SetScript("OnMouseWheel", function() end)

	local search = CreateFrame("EditBox", nil, overlay, "SearchBoxTemplate")
	search:SetSize(184, 22)
	search:SetPoint("TOPLEFT", 12, -4)
	search:SetMaxLetters(80)
	search.Instructions:SetText("holy shield, red fire, wolf...")
	search:HookScript("OnTextChanged", function(self)
		local text = self:GetText()
		if text == overlay.filter.text then return end
		overlay.filter.text = text
		if overlay.timer then overlay.timer:Cancel() end
		overlay.timer = C_Timer.NewTimer(.15, function()
			overlay.timer = nil
			if overlay:IsVisible() then overlay:ApplyFilter() end
		end)
	end)
	search:SetScript("OnEnterPressed", search.ClearFocus)
	search:SetScript("OnEscapePressed", search.ClearFocus)
	search:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText("Search icons", 1, 1, 1)
		GameTooltip:AddLine("Type any mix of theme, colour, class, ability type or what is pictured. All words must match.", nil, nil, nil, true)
		GameTooltip:AddLine("Put - in front of a word to leave it out: fire -red", nil, nil, nil, true)
		GameTooltip:Show()
	end)
	search:HookScript("OnLeave", function() GameTooltip:Hide() end)
	overlay.Search = search

	overlay.Theme = CreateFilterDropdown(overlay, "theme", ns.THEMES, "Any theme")
	overlay.Theme:SetPoint("LEFT", search, "RIGHT", 10, 0)
	overlay.Class = CreateFilterDropdown(overlay, "class", ns.CLASSES, "Any class")
	overlay.Class:SetPoint("LEFT", overlay.Theme, "RIGHT", 8, 0)
	for i, color in ipairs(ns.COLORS) do overlay.swatches[i] = CreateSwatch(overlay, color, i) end

	overlay.Reset = CreateFrame("Button", nil, overlay, "UIPanelButtonTemplate")
	overlay.Reset:SetSize(60, 20)
	overlay.Reset:SetPoint("TOPRIGHT", -32, -33)
	overlay.Reset:SetText("Clear")
	overlay.Reset:SetScript("OnClick", function()
		overlay:ClearFilter()
		overlay:ApplyFilter()
		overlay:UpdateSelection(true)
	end)
	overlay.Count = overlay:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	overlay.Count:SetPoint("RIGHT", overlay.Reset, "LEFT", -8, 0)
	overlay.Empty = overlay:CreateFontString(nil, "ARTWORK", "GameFontDisable")
	overlay.Empty:SetPoint("CENTER", 0, -20)
	overlay.Empty:SetText("No icons match. Try fewer words.")
	overlay.Empty:Hide()

	overlay.ScrollBar = CreateFrame("EventFrame", nil, overlay, "MinimalScrollBar")
	overlay.ScrollBar:SetPoint("TOPRIGHT", -14, -BAR_HEIGHT - 4)
	overlay.ScrollBar:SetPoint("BOTTOMRIGHT", -14, 6)
	overlay.ScrollBox = CreateFrame("Frame", nil, overlay, "WowScrollBoxList")
	overlay.ScrollBox:SetPoint("TOPLEFT", 0, -BAR_HEIGHT)
	overlay.ScrollBox:SetPoint("BOTTOMRIGHT", overlay.ScrollBar, "BOTTOMLEFT", 0, -6)

	local view = CreateScrollBoxListGridView(STRIDE, 5, 5, 5, 5, 10, 10)
	view:SetElementSize(36, 36)
	view:SetElementInitializer("Button", function(button, index)
		if not button.Icon then SetupButton(button) end
		button.overlay, button.item = overlay, overlay.results[index]
		button.Icon:SetTexture(button.item and button.item.icon)
		button.Selected:SetShown(button.item ~= nil and overlay:IsSelected(button.item))
		if GameTooltip:IsOwned(button) then ShowIconTooltip(button) end
	end)
	ScrollUtil.InitScrollBoxListWithScrollBar(overlay.ScrollBox, overlay.ScrollBar, view)

	-- Blizzard changes the list when the window opens, the Spells/Items filter changes or a bank tab is switched.
	hooksecurefunc(selector, "UpdateSelections", function() overlay:QueueRebuild() end)
	-- Dragging a spell or item onto the window selects its icon.
	hooksecurefunc(selector, "SetSelectedIndex", function()
		C_Timer.After(0, function()
			if overlay:IsVisible() then overlay:UpdateSelection(true) end
		end)
	end)
	popup.BorderBox.SelectedIconArea.SelectedIconButton:HookScript("OnClick", function() overlay:UpdateSelection(true) end)
	popup:HookScript("OnHide", function()
		overlay:ClearFilter()
		overlay.icons, overlay.results = {}, {}
		if editor then editor:Hide() end
	end)
	return overlay
end

local function OnPopupShow(popup)
	local selector = popup.IconSelector
	-- The gamepad layout moves focus through Blizzard's own buttons, so leave that mode alone.
	local gamepad = InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled()
	if not overlays[popup] and not gamepad then overlays[popup] = CreateOverlay(popup) end
	local overlay = overlays[popup]
	if not overlay then return end
	overlay:SetShown(not gamepad)
	selector.ScrollBox:SetAlpha(gamepad and 1 or 0)
	selector.ScrollBar:SetAlpha(gamepad and 1 or 0)
	if not gamepad then overlay:QueueRebuild() end
end

local attached = {}
local function Attach(popup)
	if not popup or attached[popup] or not popup.IconSelector or not popup.BorderBox then return end
	attached[popup] = true
	popup:HookScript("OnShow", OnPopupShow)
	if popup:IsVisible() then OnPopupShow(popup) end
end

-- Most of these windows load on demand, so look again whenever an addon loads.
local function AttachAll()
	Attach(MacroPopupFrame)
	Attach(GearManagerPopupFrame)
	Attach(GuildBankPopupFrame)
	Attach(BankPanel and BankPanel.TabSettingsMenu)
	Attach(TransmogFrame and TransmogFrame.OutfitPopup)
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, name)
	if event == "ADDON_LOADED" and name == ADDON then
		IconSeekerDB = IconSeekerDB or {}
		IconSeekerDB.tags = IconSeekerDB.tags or {}
		ns.ready = true
	end
	if ns.ready then AttachAll() end
end)

SLASH_ICONSEEKER1 = "/iconseeker"
SlashCmdList.ICONSEEKER = function()
	ns.LoadData()
	local known, edited, windows = 0, 0, 0
	for _ in pairs(ns.entries) do known = known + 1 end
	for _ in pairs(IconSeekerDB.tags) do edited = edited + 1 end
	for _ in pairs(attached) do windows = windows + 1 end
	print(("|cff33ff99IconSeeker|r: %d icons with keywords, %d edited by you, %d icon windows found so far. Open /macro and click New or Change Name/Icon to search."):format(known, edited, windows))
end
