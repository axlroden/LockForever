-- Lock Forever - UI kit in the NaowhForever house look. Follows NaowhForever's
-- live theme and fonts when it is loaded, otherwise its "Midnight" palette.
local _, ns = ...
local UI = {}
ns.UI = UI

local format, floor, max = string.format, math.floor, math.max

local FALLBACK_THEME = {
	bg         = { r = 0x0b / 255, g = 0x10 / 255, b = 0x20 / 255 },
	panel      = { r = 0x15 / 255, g = 0x1c / 255, b = 0x30 / 255 },
	line       = { r = 0x2a / 255, g = 0x35 / 255, b = 0x50 / 255 },
	fg         = { r = 0xee / 255, g = 0xf2 / 255, b = 0xff / 255 },
	muted      = { r = 0x9b / 255, g = 0xa7 / 255, b = 0xc8 / 255 },
	accent     = { r = 0x5b / 255, g = 0x8c / 255, b = 0xff / 255 },
	accentSoft = { r = 0x8f / 255, g = 0xb0 / 255, b = 0xff / 255 },
}
UI.GOOD    = { r = 0.30, g = 0.82, b = 0.48 }   -- Naowh "have" green
UI.BAD     = { r = 0.97, g = 0.44, b = 0.44 }   -- Naowh red
UI.WARN    = { r = 0.98, g = 0.80, b = 0.08 }   -- Naowh "time low" amber
UI.SHADOW  = { r = 0.67, g = 0.40, b = 1.00 }   -- warlock purple
local FALLBACK_MEDIA = { chevron = "Interface\\Buttons\\Arrow-Down-Up", cog = "Interface\\Buttons\\UI-OptionsButton" }

UI.HEADER, UI.PAD, UI.FOOTER = 52, 12, 20
UI.CARD_PAD = 10
local HEADER, PAD = UI.HEADER, UI.PAD
local DISABLED_ALPHA = 0.4
UI.ICON = "Interface\\AddOns\\LockForever\\Media\\Icon.tga"

local function Naowh()
	local N = _G.NaowhForever
	if type(N) == "table" and type(N.THEME) == "table" then return N end
end

-- HUD boxes sit next to the chat window, so they use EllesmereUI chat's
-- background: its default color at the opacity set in the chat settings.
UI.HUD_BG = { r = 0.03, g = 0.045, b = 0.05, a = 0.55 }

local function BaseTheme()
	local T = Naowh() and _G.NaowhForever.THEME
	if T and T.bg and T.fg and T.accent then return T end
	return FALLBACK_THEME
end

-- NaowhForever's text and accent colors (live), on the panel's surfaces:
-- every window, section, button and field is drawn in the chat-box colors.
local BOX_THEME = setmetatable({
	bg    = { r = UI.HUD_BG.r, g = UI.HUD_BG.g, b = UI.HUD_BG.b },
	panel = { r = 0.10, g = 0.115, b = 0.125 },
	line  = { r = 0.22, g = 0.24, b = 0.26 },
	-- The selected tab and primary buttons: a lighter grey of the same family.
	selected     = { r = 0.20, g = 0.22, b = 0.24 },
	selectedHover = { r = 0.25, g = 0.27, b = 0.29 },
	selectedEdge = { r = 0.40, g = 0.43, b = 0.46 },
}, { __index = function(_, k) return BaseTheme()[k] end })

function UI.Theme() return BOX_THEME end
local Theme = UI.Theme

-- The game's own fonts, for when no addon brings SharedMedia (which has these too).
local GAME_FONTS = { ["Friz Quadrata TT"] = "Fonts\\FRIZQT__.TTF", ["Arial Narrow"] = "Fonts\\ARIALN.TTF",
	["Morpheus"] = "Fonts\\MORPHEUS.TTF", ["Skurri"] = "Fonts\\SKURRI.TTF" }
local function SharedFonts()
	local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
	return LSM and LSM:HashTable("font") or GAME_FONTS
end

-- For the font dropdown: { name, text, file } each, by name.
function UI.FontList()
	local list = {}
	for name, path in pairs(SharedFonts()) do list[#list + 1] = { name, name, path } end
	table.sort(list, function(a, b) return a[1]:lower() < b[1]:lower() end)
	table.insert(list, 1, { "", Naowh() and "Same as Naowh Forever" or "Game default" })
	return list
end

function UI.FontPath(heading)
	local own = ns.db and ns.Get("font")
	own = own and own ~= "" and SharedFonts()[own]   -- nil when the addon that brought it is gone
	if own then return own end
	local N = Naowh()
	local fn = N and (heading and N.HeadingFontPath or N.UIFontPath)
	if fn then
		local ok, path = pcall(fn)
		if ok and type(path) == "string" and path ~= "" then return path end
	end
	return STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
end
local FontPath = UI.FontPath

function UI.Px(region)
	return PixelUtil.GetPixelToUIUnitFactor() / max(region:GetEffectiveScale(), 0.01)
end
local Px = UI.Px

function UI.Hex(c)
	return format("|cff%02x%02x%02x", floor(c.r * 255 + 0.5), floor(c.g * 255 + 0.5), floor(c.b * 255 + 0.5))
end
local Hex = UI.Hex

function UI.SetRGB(fs, c) fs:SetTextColor(c.r, c.g, c.b, 1) end
local SetRGB = UI.SetRGB

-- Widgets register a painter; RepaintAll re-runs them (theme, font, scale).
local painters = {}
function UI.Paint(fn)
	painters[#painters + 1] = fn
	fn(Theme())
end
local Paint = UI.Paint
function UI.RepaintAll()
	local T = Theme()
	for i = 1, #painters do painters[i](T) end
end

function UI.Border(frame, layer)
	local e = {}
	for i = 1, 4 do e[i] = frame:CreateTexture(nil, layer or "BORDER", nil, 7) end
	e[1]:SetPoint("TOPLEFT"); e[1]:SetPoint("TOPRIGHT")
	e[2]:SetPoint("BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT")
	e[3]:SetPoint("TOPLEFT"); e[3]:SetPoint("BOTTOMLEFT")
	e[4]:SetPoint("TOPRIGHT"); e[4]:SetPoint("BOTTOMRIGHT")
	local border = {}
	function border.SetColor(_, r, g, b, a) for i = 1, 4 do e[i]:SetColorTexture(r, g, b, a or 1) end end
	function border.Fit()
		local p = Px(frame)
		e[1]:SetHeight(p); e[2]:SetHeight(p); e[3]:SetWidth(p); e[4]:SetWidth(p)
	end
	border.Fit()
	return border
end
local Border = UI.Border

-- colorKey: a theme key repainted with the theme, or nil for caller-set color.
function UI.Text(parent, size, colorKey, heading, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	if heading then fs:SetShadowColor(0, 0, 0, 1); fs:SetShadowOffset(1, -1) end
	if justify then fs:SetJustifyH(justify) end
	Paint(function(T)
		if fs:SetFont(FontPath(heading), size, "") == false then fs:SetFont(STANDARD_TEXT_FONT, size, "") end
		if colorKey then SetRGB(fs, T[colorKey] or T.fg) end
	end)
	return fs
end
local Text = UI.Text

local function Click()
	if ns.SoundOn and ns.SoundOn() and SOUNDKIT and SOUNDKIT.U_CHAT_SCROLL_BUTTON then PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON) end
end
UI.Click = Click

function UI.Icon(parent, name, size)
	local tex, N = parent:CreateTexture(nil, "OVERLAY"), Naowh()
	tex:SetSize(size, size)
	if N and N.MEDIA then tex:SetTexture(N.MEDIA .. name, nil, nil, "TRILINEAR") else tex:SetTexture(FALLBACK_MEDIA[name]) end
	Paint(function(T) tex:SetVertexColor(T.muted.r, T.muted.g, T.muted.b, 1) end)
	return tex, N and N.MEDIA
end
local Icon = UI.Icon

local function ButtonRest(btn)
	local T = Theme()
	if btn.hud then
		-- On a HUD box (chat-colored): dark and see-through like the box itself.
		btn.bg:SetColorTexture(0, 0, 0, 0.35)
		btn.border:SetColor(0, 0, 0, 0.9)
		SetRGB(btn.label, T.fg)
		return
	end
	local fill = btn.primary and T.selected or T.panel
	btn.bg:SetColorTexture(fill.r, fill.g, fill.b, btn.primary and 1 or 0.9)
	local edge = btn.primary and T.selectedEdge or T.line
	btn.border:SetColor(edge.r, edge.g, edge.b, 1)
	SetRGB(btn.label, T.fg)
end

-- Marks a button as sitting on a HUD box and repaints it.
function UI.HudButton(btn)
	btn.hud = true
	ButtonRest(btn)
	return btn
end

local function ButtonHover(btn)
	if btn.disabled then return end
	local T = Theme()
	if btn.hud then
		btn.bg:SetColorTexture(0, 0, 0, 0.6)
	else
		local fill = btn.primary and T.selectedHover or T.panel
		btn.bg:SetColorTexture(fill.r, fill.g, fill.b, 1)
	end
	btn.border:SetColor(T.accent.r, T.accent.g, T.accent.b, 1)
	if btn.tip then
		GameTooltip:SetOwner(btn, "ANCHOR_TOP")
		GameTooltip:SetText(btn.tip, 1, 1, 1, 1, true)
		GameTooltip:Show()
	end
end

-- template: optional (e.g. "SecureActionButtonTemplate"); secure buttons keep
-- their own click handling and only get the look plus hover/leave.
function UI.Button(parent, text, w, h, onClick, primary, tip, template)
	local btn = CreateFrame("Button", nil, parent, template)
	btn:SetSize(w, h)
	btn.bg = btn:CreateTexture(nil, "BACKGROUND")
	btn.bg:SetAllPoints()
	btn.border = Border(btn)
	btn.label = Text(btn, 12, nil, true)
	btn.label:SetPoint("CENTER")
	btn.label:SetText(text)
	btn.primary, btn.tip = primary, tip
	btn:HookScript("OnEnter", ButtonHover)
	btn:HookScript("OnLeave", function(self) ButtonRest(self); GameTooltip:Hide() end)
	if not template then
		btn:SetScript("OnClick", function(self, button)
			if self.disabled then return end
			Click()
			if onClick then onClick(self, button) end
		end)
	end
	btn.SetText = function(self, t) self.label:SetText(t) end
	btn.SetDisabled = function(self, disabled)
		self.disabled = disabled and true or false
		self:SetAlpha(self.disabled and DISABLED_ALPHA or 1)
		if self.disabled then ButtonRest(self) end
	end
	Paint(function() ButtonRest(btn); btn.border.Fit() end)
	return btn
end
local Button = UI.Button

-- Buttons side by side across width w; specs = { { text, onClick, primary, tip }, ... }.
function UI.ButtonRow(parent, x, y, w, h, specs)
	local n, out = #specs, {}
	local bw = floor((w - 8 * (n - 1)) / n)
	for i, s in ipairs(specs) do
		out[i] = Button(parent, s[1], i == n and w - (bw + 8) * (n - 1) or bw, h, s[2], s[3], s[4])
		if i == 1 then out[i]:SetPoint("TOPLEFT", x, y) else out[i]:SetPoint("LEFT", out[i - 1], "RIGHT", 8, 0) end
	end
	return unpack(out)
end

-- An edit box that commits on Enter or focus loss; get() feeds :Refresh().
function UI.Field(parent, w, h, onCommit, get)
	local box = CreateFrame("EditBox", nil, parent)
	box:SetSize(w, h)
	box:SetAutoFocus(false)
	box:SetTextInsets(8, 8, 0, 0)
	box.bg = box:CreateTexture(nil, "BACKGROUND")
	box.bg:SetAllPoints()
	box.border = Border(box)
	local function Rest(self)
		local c = self:HasFocus() and Theme().accent or Theme().line
		self.border:SetColor(c.r, c.g, c.b, 1)
	end
	box:SetScript("OnEscapePressed", box.ClearFocus)
	box:SetScript("OnEnterPressed", box.ClearFocus)
	box:SetScript("OnEditFocusGained", Rest)
	box:SetScript("OnEditFocusLost", function(self)
		if not self.committing then
			self.committing = true
			onCommit(self, self:GetText())
			self.committing = nil
		end
		Rest(self)
	end)
	box.SetDisabled = function(self, disabled)
		self:SetEnabled(not disabled)
		self:SetAlpha(disabled and DISABLED_ALPHA or 1)
		if disabled then self:ClearFocus() end
	end
	box.Refresh = function(self) if get and not self:HasFocus() then self:SetText(tostring(get() or "")) end end
	Paint(function(T)
		box:SetFont(FontPath(false), 12, "")
		SetRGB(box, T.fg)
		box.bg:SetColorTexture(T.bg.r, T.bg.g, T.bg.b, 0.9)
		Rest(box)
		box.border.Fit()
	end)
	return box
end

-- options: array of { value, text, font file (to show it in) }, or a function returning one.
local menuFonts = {}
local function MenuFont(path)
	local f = menuFonts[path]
	if not f then
		f = CreateFont("LockForeverMenuFont" .. #menuFonts + 1)
		f:SetFont(path, 13, "")
		menuFonts[path], menuFonts[#menuFonts + 1] = f, f
	end
	return f
end
function UI.Dropdown(parent, w, h, options, getValue, setValue)
	local function List() return type(options) == "function" and options() or options end
	local dd = Button(parent, "", w, h)
	dd.label:ClearAllPoints()
	dd.label:SetPoint("LEFT", 10, 0)
	dd.label:SetPoint("RIGHT", -24, 0)
	dd.label:SetJustifyH("LEFT")
	dd.label:SetWordWrap(false)
	local arrow, naowh = Icon(dd, "chevron", 12)
	arrow:SetPoint("RIGHT", -8, 0)
	if naowh then arrow:SetRotation(-math.pi / 2) end
	function dd:Refresh()
		local v, text = getValue(), nil
		for _, o in ipairs(List()) do if o[1] == v then text = o[2] end end
		self.label:SetText(text or tostring(v or ""))
	end
	dd:SetScript("OnClick", function(self)
		if self.disabled then return end
		Click()
		MenuUtil.CreateContextMenu(self, function(_, root)
			local list = List()
			if #list > 20 and root.SetScrollMode then root:SetScrollMode(420) end
			for _, o in ipairs(list) do
				local item = root:CreateRadio(o[2], function() return getValue() == o[1] end, function() setValue(o[1]); dd:Refresh() end)
				if o[3] and item and item.AddInitializer then
					item:AddInitializer(function(button) if button.fontString then button.fontString:SetFontObject(MenuFont(o[3])) end end)
				end
			end
		end)
	end)
	dd:Refresh()
	return dd
end

-- A small on/off switch: a knob on the right and the accent color when on.
function UI.Switch(parent, get, set)
	local btn = CreateFrame("Button", nil, parent)
	btn:SetSize(34, 16)
	local bg, border = btn:CreateTexture(nil, "BACKGROUND"), Border(btn)
	bg:SetAllPoints()
	local knob = btn:CreateTexture(nil, "ARTWORK")
	knob:SetSize(12, 12)
	function btn:Refresh()
		local T, on = Theme(), get() and true or false
		local c = on and T.accent or T.bg
		bg:SetColorTexture(c.r, c.g, c.b, 1)
		local edge = on and T.accent or T.selectedEdge
		border:SetColor(edge.r, edge.g, edge.b, 1)
		border.Fit()
		local k = on and T.fg or T.muted
		knob:SetColorTexture(k.r, k.g, k.b, 1)
		knob:ClearAllPoints()
		knob:SetPoint(on and "RIGHT" or "LEFT", on and -2 or 2, 0)
	end
	btn:SetScript("OnClick", function(self) Click(); set(not get()); self:Refresh() end)
	Paint(function() btn:Refresh() end)
	return btn
end

-- A themed checkbox with a label. icon: a texture shown before the label.
function UI.Toggle(parent, text, get, set, width, icon)
	local btn = CreateFrame("Button", nil, parent)
	btn:SetSize(width or 260, 22)
	local box = CreateFrame("Frame", nil, btn)
	box:SetSize(16, 16)
	box:SetPoint("LEFT")
	local bg, border = box:CreateTexture(nil, "BACKGROUND"), Border(box)
	bg:SetAllPoints()
	local check = box:CreateTexture(nil, "ARTWORK")
	check:SetPoint("TOPLEFT", 4, -4)
	check:SetPoint("BOTTOMRIGHT", -4, 4)
	local label = Text(btn, 12, "fg", false, "LEFT")
	if icon then
		local tex = btn:CreateTexture(nil, "ARTWORK")
		tex:SetSize(16, 16)
		tex:SetPoint("LEFT", box, "RIGHT", 7, 0)
		tex:SetTexture(icon)
		tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		label:SetPoint("LEFT", tex, "RIGHT", 6, 0)
	else
		label:SetPoint("LEFT", box, "RIGHT", 8, 0)
	end
	label:SetPoint("RIGHT")
	label:SetWordWrap(false)
	label:SetText(text)
	function btn:Refresh()
		local T, on = Theme(), get() and true or false
		bg:SetColorTexture(T.bg.r, T.bg.g, T.bg.b, 0.9)
		local edge = on and T.accent or T.line
		border:SetColor(edge.r, edge.g, edge.b, 1)
		border.Fit()
		check:SetColorTexture(T.accent.r, T.accent.g, T.accent.b, 1)
		check:SetShown(on)
	end
	btn:SetScript("OnClick", function(self) Click(); set(not get()); self:Refresh() end)
	Paint(function() btn:Refresh() end)
	return btn
end

function UI.FieldLabel(parent, text, x, y, size, color)
	local fs = Text(parent, size or 11, color or "muted", false, "LEFT")
	fs:SetPoint("TOPLEFT", x, y)
	fs:SetText(text)
	return fs
end

-- A plain box for HUD frames such as the panel. solid: not see-through.
function UI.Box(parent, solid)
	local f = CreateFrame("Frame", nil, parent or UIParent)
	local bg, border = f:CreateTexture(nil, "BACKGROUND", nil, -8), Border(f, "OVERLAY")
	bg:SetAllPoints()
	Paint(function()
		local c = UI.HUD_BG
		bg:SetColorTexture(c.r, c.g, c.b, solid and 1 or c.a)
		border:SetColor(0, 0, 0, 1)
		border.Fit()
	end)
	return f
end

-- A few pixels from the edge of the screen means at the edge: by hand you never quite get there.
local SNAP = 5
local function Snap(point, relPoint, x, y)
	if point == relPoint then
		if (point:find("TOP") or point:find("BOTTOM")) and math.abs(y) <= SNAP then y = 0 end
		if (point:find("LEFT") or point:find("RIGHT")) and math.abs(x) <= SNAP then x = 0 end
	end
	return point, relPoint, x, y
end

-- Makes a frame draggable and remembers its spot: Shift + drag always moves it,
-- a plain drag while unlocked() is true. Frames holding secure buttons
-- (f.secureKids) can't move in combat. getPos/setPos read and write
-- { point, relPoint, x, y }; place() is the default.
function UI.Movable(f, getPos, setPos, place, unlocked)
	f:SetMovable(true)
	f:SetClampedToScreen(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self)
		if not (unlocked() or IsShiftKeyDown()) or (self.secureKids and InCombatLockdown()) then return end
		self.moving = true
		self:StartMoving()
	end)
	f:SetScript("OnDragStop", function(self)
		if not self.moving then return end
		self.moving = nil
		self:StopMovingOrSizing()
		self.dragEnd = GetTime()
		local point, _, relPoint, x, y = self:GetPoint()
		point, relPoint, x, y = Snap(point, relPoint or point, x or 0, y or 0)
		if not (self.secureKids and InCombatLockdown()) then
			self:ClearAllPoints()
			self:SetPoint(point, UIParent, relPoint, x, y)
		end
		setPos({ point, relPoint, x, y })
	end)
	function f:Place()
		self:ClearAllPoints()
		local pos = getPos()
		if type(pos) == "table" and pos[1] then
			local point, relPoint, x, y = Snap(pos[1], pos[2] or pos[1], pos[3] or 0, pos[4] or 0)
			self:SetPoint(point, UIParent, relPoint, x, y)
		else
			place(self)
		end
	end
	f:Place()
end

-- Whether a frame's middle is in the top half of the screen (menus and tooltips then open below it).
function UI.InTopHalf(f)
	local _, y = f:GetCenter()
	local h = UIParent:GetHeight()
	return y ~= nil and h ~= nil and y * f:GetEffectiveScale() > h * UIParent:GetEffectiveScale() / 2
end

-- Lets a drag that starts on a child (a row, an icon) move the frame f.
function UI.DragVia(child, f)
	child:RegisterForDrag("LeftButton")
	child:SetScript("OnDragStart", function() f:GetScript("OnDragStart")(f) end)
	child:SetScript("OnDragStop", function() f:GetScript("OnDragStop")(f) end)
end

-- Move mode ("Move frames"): each frame gets a box over it, bigger than the frame
-- and in front of everything in it, so you can grab it anywhere, small bars too.
-- shown() says whether the frame is in use.
local movers, moveBar = {}, nil
local STRIP, SIDE, MIN_W = 20, 6, 130   -- name strip on top, room around, smallest box

function UI.Mover(f, label, shown)
	local m = CreateFrame("Frame", nil, UIParent)
	m:Hide()
	m:SetFrameStrata("HIGH")
	m:SetFrameLevel(100)
	m:EnableMouse(true)
	UI.DragVia(m, f)
	m.f, m.shown = f, shown
	m.fill = m:CreateTexture(nil, "BACKGROUND")
	m.fill:SetAllPoints()
	m.strip = m:CreateTexture(nil, "BORDER")
	m.strip:SetPoint("TOPLEFT")
	m.strip:SetPoint("TOPRIGHT")
	m.strip:SetHeight(STRIP - 2)
	m.border = Border(m, "OVERLAY")
	m.label = Text(m, 12, nil, true, "CENTER")
	m.label:SetPoint("CENTER", m.strip, "CENTER")
	m.label:SetText(label)
	m.label:SetTextColor(1, 1, 1, 1)
	local function Look(over)
		local a = Theme().accent
		m.fill:SetColorTexture(a.r, a.g, a.b, over and 0.35 or 0.18)
		m.strip:SetColorTexture(a.r * 0.45, a.g * 0.45, a.b * 0.45, over and 1 or 0.85)
		m.border:SetColor(a.r, a.g, a.b, 1)
	end
	m.Look = Look
	m:SetScript("OnEnter", function() Look(true) end)
	m:SetScript("OnLeave", function() Look(false) end)
	movers[#movers + 1] = m
	return m
end

-- A bar at the top of the screen while the frames can be moved, to finish with.
local function MoveBar()
	if moveBar then return moveBar end
	moveBar = UI.Box(UIParent)
	moveBar:SetSize(380, 40)
	moveBar:SetPoint("TOP", 0, -90)
	moveBar:SetFrameStrata("DIALOG")
	moveBar:EnableMouse(true)
	local t = Text(moveBar, 13, "fg", true, "LEFT")
	t:SetPoint("LEFT", 14, 0)
	t:SetText("Drag the boxes where you want them")
	local done = UI.Button(moveBar, "Done", 84, 26, function() ns.MoveFrames(false) end, true)
	done:SetPoint("RIGHT", -8, 0)
	return moveBar
end

function UI.RefreshMovers(on)
	for _, m in ipairs(movers) do
		local show = on and m.shown() and true or false
		if show then
			local f = m.f
			local side = max(SIDE, (MIN_W - f:GetWidth()) / 2)
			m:SetScale(f:GetScale())
			m:ClearAllPoints()
			m:SetPoint("TOPLEFT", f, "TOPLEFT", -side, STRIP)
			m:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", side, -SIDE)
			m.Look(false)
			m.border.Fit()
		end
		m:SetShown(show)
	end
	if on or moveBar then MoveBar():SetShown(on and true or false) end
end

-- True right after f was dragged: the mouse-up that ends a drag is not a click.
function UI.JustDragged(f) return f.dragEnd ~= nil and GetTime() - f.dragEnd < 0.3 end

-- A bare window: the solid dark backdrop with a border, movable, nothing on it.
-- o = { getPos, setPos, place, unlocked, escClose }
function UI.Panel(name, w, h, o)
	local f = CreateFrame("Frame", name, UIParent)
	f:Hide()
	f:SetSize(w, h)
	f:SetToplevel(true)
	f:EnableMouse(true)
	UI.Movable(f, o.getPos, o.setPos, o.place, o.unlocked)
	if o.escClose then tinsert(UISpecialFrames, name) end
	local bg, border = f:CreateTexture(nil, "BACKGROUND", nil, -8), Border(f, "OVERLAY")
	bg:SetAllPoints()
	Paint(function(T)
		bg:SetColorTexture(T.bg.r, T.bg.g, T.bg.b, 0.97)
		border:SetColor(0, 0, 0, 1)
		border.Fit()
	end)
	return f
end

-- A window: backdrop, header with icon, two-word title, subtitle, settings
-- and close buttons, and two footer texts.
-- o = { title = { "Summon", "Queue" }, getPos, setPos, place, unlocked, onCog, escClose }
function UI.Window(name, w, h, o)
	local f = CreateFrame("Frame", name, UIParent)
	f:Hide()
	f:SetSize(w, h)
	f:SetFrameStrata("HIGH")
	f:SetToplevel(true)
	f:EnableMouse(true)
	UI.Movable(f, o.getPos, o.setPos, o.place, o.unlocked)
	if o.escClose then tinsert(UISpecialFrames, name) end

	local bg, tint, rule = f:CreateTexture(nil, "BACKGROUND", nil, -8), f:CreateTexture(nil, "BACKGROUND", nil, -7), f:CreateTexture(nil, "ARTWORK")
	bg:SetAllPoints()
	tint:SetPoint("TOPLEFT")
	tint:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 0, -HEADER)
	rule:SetPoint("TOPLEFT", 0, -HEADER)
	rule:SetPoint("TOPRIGHT", 0, -HEADER)
	local outer = Border(f, "OVERLAY")
	local title = Text(f, 20, "fg", true, "LEFT")
	Paint(function(T)
		bg:SetColorTexture(T.bg.r, T.bg.g, T.bg.b, 0.97)   -- the panel's color, but solid
		tint:SetColorTexture(T.panel.r, T.panel.g, T.panel.b, 0.6)
		outer:SetColor(0, 0, 0, 1)
		outer.Fit()
		rule:SetColorTexture(0, 0, 0, 1)
		rule:SetHeight(Px(f))
		title:SetText(o.title[1] .. " " .. Hex(T.accent) .. o.title[2] .. "|r")
	end)

	local logo = f:CreateTexture(nil, "ARTWORK")
	logo:SetSize(32, 32)
	logo:SetPoint("LEFT", f, "TOPLEFT", PAD, -HEADER / 2)
	logo:SetTexture(o.icon or UI.ICON)
	logo:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, 1)
	local close = Button(f, "x", 24, 24, function()
		if InCombatLockdown() and o.combatLocked then return print("|cff9482c9Lock|r Forever: can't close this window in combat.") end
		f:Hide()
	end)
	close:SetPoint("RIGHT", f, "TOPRIGHT", -8, -HEADER / 2)
	local anchor = close
	if o.onCog then
		local cog = Button(f, "", 24, 24, o.onCog, false, "Settings")
		cog:SetPoint("RIGHT", close, "LEFT", -6, 0)
		Icon(cog, "cog", 14):SetPoint("CENTER")
		anchor = cog
	end
	f.subtitle = Text(f, 11, "muted", false, "LEFT")
	f.subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
	f.subtitle:SetPoint("RIGHT", anchor, "LEFT", -10, 0)
	f.subtitle:SetWordWrap(false)
	f.footLeft = Text(f, 10, "muted", false, "LEFT")
	f.footLeft:SetPoint("BOTTOMLEFT", PAD + 2, 6)
	f.footRight = Text(f, 10, "muted", false, "RIGHT")
	f.footRight:SetPoint("BOTTOMRIGHT", -PAD - 2, 6)
	return f
end

-- A button that needs a second click within a few seconds to fire.
function UI.Arm(btn, armedText, restText, onConfirm)
	if btn.armed then
		btn.armed = nil
		btn:SetText(restText)
		return onConfirm()
	end
	btn.armed = true
	btn:SetText(armedText)
	C_Timer.After(3, function()
		if btn.armed then btn.armed = nil; btn:SetText(restText) end
	end)
end
