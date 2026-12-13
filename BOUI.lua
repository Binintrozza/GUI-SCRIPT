--[[
  Bonient UI
  A small UI library for Bonient Hub. It keeps YUI's API (Window / TabGroup / Tab / Section / Toggle ...),
  so scripts written for the Yuto template run on it with little or no change.

  Why it is light:
    - no per-frame loops at all; everything reacts to events
    - drag listeners exist only while something is being dragged
    - tabs that are not selected are hidden, so Roblox does not lay them out or draw them
    - dropdown options are created the first time the dropdown is opened
    - every connection is tracked and removed by Window:Unload()

  Differences from YUI:
    - AcrylicBlur functions exist but do nothing (the blur was the part that cost FPS)
    - the search (Ctrl+K) covers every tab like YUI's, but opens under the search box
    - Window({ ToggleButton = true }) adds a draggable logo button, for phones
    - Notify ignores Scale; it sizes itself to the screen
    - Notify({ Image = 18188883699 }) shows a picture beside the text: an asset id, "rbxassetid://..." or any image link Roblox accepts
]]

local Lib = { Options = {}, Folder = "BonientHub", Version = "1.0" }

local function Service(name)
	local service = game:GetService(name)
	return cloneref and cloneref(service) or service
end
local TweenService, UIS, Http, Players = Service("TweenService"), Service("UserInputService"), Service("HttpService"), Service("Players")

-- palette based on the Bonient key window. The background stays dark navy because it fills most of the screen;
-- bright blue is only for things you can press or have selected.
-- Kept soft on purpose: no pure white or black. Text stays above 4.5:1 and control borders around 3:1.
local C = {
	SkyTop = Color3.fromRGB(9, 12, 28),
	SkyMiddle = Color3.fromRGB(10, 14, 36),
	SkyBottom = Color3.fromRGB(12, 17, 50),
	Card = Color3.fromRGB(19, 25, 66), -- sections and popups: solid, so the sky never shows through behind text
	Edge = Color3.fromRGB(88, 106, 190), -- borders of things you can use
	CardEdge = Color3.fromRGB(46, 58, 124), -- borders of cards: quiet, they only separate
	Button = Color3.fromRGB(46, 62, 150),
	ButtonHover = Color3.fromRGB(58, 76, 174),
	Selected = Color3.fromRGB(46, 62, 150),
	Track = Color3.fromRGB(56, 68, 136),
	Field = Color3.fromRGB(11, 15, 42),
	FieldHover = Color3.fromRGB(26, 34, 88),
	White = Color3.fromRGB(226, 231, 246),
	Shine = Color3.fromRGB(142, 164, 236),
	Ink = Color3.fromRGB(5, 8, 40),
	Muted = Color3.fromRGB(170, 180, 216),
	Error = Color3.fromRGB(255, 146, 156),
}
Lib.Theme = C
-- corner sizes for the whole UI: change them here
local CORNER = { Window = 6, Card = 5, Control = 4, Small = 3, Line = 2 } -- toggles and sliders stay fully round
local REGULAR, BOLD, BLACK = Enum.Font.GothamMedium, Enum.Font.GothamBold, Enum.Font.GothamBlack
local LOGO_URL = "https://raw.githubusercontent.com/Binintrozza/GUI-SCRIPT/main/Logo.png"

------------------------------------------------------------------------
-- helpers
------------------------------------------------------------------------
local function New(class, props, parent)
	local object = Instance.new(class)
	if object:IsA("GuiObject") then object.BorderSizePixel = 0 end
	for key, value in pairs(props) do object[key] = value end
	object.Parent = parent
	return object
end
local function Round(object, radius) return New("UICorner", { CornerRadius = UDim.new(0, radius) }, object) end
local function Stroke(object, transparency, color)
	return New("UIStroke", { Color = color or C.Edge, Transparency = transparency or 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, object)
end
local function Pad(object, left, top, right, bottom)
	return New("UIPadding", {
		PaddingLeft = UDim.new(0, left), PaddingTop = UDim.new(0, top or left),
		PaddingRight = UDim.new(0, right or left), PaddingBottom = UDim.new(0, bottom or top or left),
	}, object)
end
local function List(object, gap, props)
	local list = New("UIListLayout", { Padding = UDim.new(0, gap), SortOrder = Enum.SortOrder.LayoutOrder }, object)
	for key, value in pairs(props or {}) do list[key] = value end
	return list
end
local reducedMotion = false
pcall(function() reducedMotion = Service("GuiService").ReducedMotionEnabled end)
local function Tween(object, time, goal, style)
	if reducedMotion then time = 0 end
	local tween = TweenService:Create(object, TweenInfo.new(time, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal)
	tween:Play()
	return tween
end
local function Text(parent, text, size, font, color, props)
	local label = New("TextLabel", {
		BackgroundTransparency = 1, Font = font or REGULAR, Text = tostring(text or ""), TextSize = size or 14, TextColor3 = color or C.White,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, nil)
	for key, value in pairs(props or {}) do label[key] = value end
	label.Parent = parent
	return label
end
local function Hex(color) return string.format("#%02X%02X%02X", math.round(color.R * 255), math.round(color.G * 255), math.round(color.B * 255)) end
local function FromHex(text)
	local hex = tostring(text):match("^%s*#?(%x%x%x%x%x%x)%s*$")
	return hex and Color3.fromRGB(tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16)) or nil
end
-- a broken callback prints a warning instead of breaking the window
local function Fire(callback, ...)
	if type(callback) ~= "function" then return end
	task.spawn(function(...)
		local ok, err = xpcall(callback, debug.traceback, ...)
		if not ok then warn("[Bonient UI] " .. tostring(err)) end
	end, ...)
end
local function IsPress(input) return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch end

local logoImage
function Lib:GetLogo()
	if logoImage then return logoImage end
	local ok, image = pcall(function()
		local path = "BonientHub/Logo.png" -- same file the key window saves
		if not isfolder("BonientHub") then makefolder("BonientHub") end
		if not isfile(path) or readfile(path):sub(1, 4) ~= "\137PNG" then
			local data = game:HttpGet(LOGO_URL)
			if data:sub(1, 4) ~= "\137PNG" then return nil end
			writefile(path, data)
		end
		return getcustomasset(path)
	end)
	if ok then logoImage = image end
	return logoImage
end

------------------------------------------------------------------------
-- window
------------------------------------------------------------------------
function Lib:Window(Settings)
	Settings = Settings or {}
	local env = getgenv and getgenv() or _G
	if env.BonientUI_Window then pcall(env.BonientUI_Window.Unload, env.BonientUI_Window) end
	Lib.Options = {}

	local Window = { Settings = Settings }
	env.BonientUI_Window = Window
	local connections, unloadCallbacks, binds = {}, {}, {}
	local unloaded, visible, menuKey = false, true, Settings.Keybind or Enum.KeyCode.RightControl
	local function Connect(signal, fn)
		local connection = signal:Connect(fn)
		table.insert(connections, connection)
		return connection
	end

	local host
	pcall(function() host = gethui and gethui() end)
	local screen = New("ScreenGui", { Name = "BonientUI", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 900, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
	if not (host and pcall(function() screen.Parent = host end)) and not pcall(function() screen.Parent = Service("CoreGui") end) then
		screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	end

	-- one drag at a time, and nothing is connected while idle
	local dragMove, dragEnd
	local function StopDrag()
		if dragMove then dragMove:Disconnect(); dragMove = nil end
		if dragEnd then dragEnd:Disconnect(); dragEnd = nil end
	end
	local function StartDrag(start, onMove, onDone)
		StopDrag()
		dragMove = UIS.InputChanged:Connect(function(input)
			if input == start or (start.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement) then onMove(input.Position) end
		end)
		dragEnd = UIS.InputEnded:Connect(function(input)
			if input == start or (start.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseButton1) then
				StopDrag()
				if onDone then onDone() end
			end
		end)
	end

	local base = New("Frame", {
		Name = "Base", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = Settings.Size or UDim2.fromOffset(868, 550),
		BackgroundColor3 = C.White, Active = true, ClipsDescendants = true,
	}, screen)
	Round(base, CORNER.Window); Stroke(base, 0, C.CardEdge)
	New("UIGradient", { Rotation = 90, Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, C.SkyTop), ColorSequenceKeypoint.new(0.55, C.SkyMiddle), ColorSequenceKeypoint.new(1, C.SkyBottom),
	}) }, base)
	local scale = New("UIScale", {}, base)
	do -- still stars: they cost nothing once drawn; kept out of the sidebar and title bar so none sit on text
		local random = Random.new(7)
		for _ = 1, 45 do
			local size = random:NextNumber() < 0.2 and 2 or 1
			New("Frame", { Position = UDim2.fromScale(random:NextNumber(0.26, 0.98), 0.12 + random:NextNumber() ^ 1.4 * 0.85), Size = UDim2.fromOffset(size, size), BackgroundColor3 = C.White, BackgroundTransparency = random:NextNumber(0.35, 0.8) }, base)
		end
	end

	local SIDE = 206
	local sidebar = New("Frame", { Name = "Sidebar", Size = UDim2.new(0, SIDE, 1, 0), BackgroundColor3 = C.SkyTop, BackgroundTransparency = 0.4 }, base)
	Round(sidebar, CORNER.Window)
	New("Frame", { Position = UDim2.fromOffset(SIDE, 0), Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = C.CardEdge }, base)
	local brand = New("Frame", { Size = UDim2.new(1, 0, 0, 76), BackgroundTransparency = 1, Active = true }, sidebar)
	local logo = New("ImageLabel", { Position = UDim2.fromOffset(10, 12), Size = UDim2.fromOffset(54, 54), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit }, brand)
	local letter = Text(logo, "B", 30, BLACK, C.White, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
	local title = Text(brand, Settings.Title or "Bonient Hub", 16, BLACK, C.White, { Position = UDim2.fromOffset(68, 20), Size = UDim2.new(1, -76, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd })
	local subtitle = Text(brand, Settings.Subtitle or "", 12, REGULAR, C.Muted, { Position = UDim2.fromOffset(68, 39), Size = UDim2.new(1, -76, 0, 16), TextTruncate = Enum.TextTruncate.AtEnd })
	local tabList = New("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 80), Size = UDim2.new(1, 0, 1, -90), BackgroundTransparency = 1, ScrollBarThickness = 0,
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
	}, sidebar)
	Pad(tabList, 10, 2); List(tabList, 12)

	local top = New("Frame", { Position = UDim2.fromOffset(SIDE + 1, 0), Size = UDim2.new(1, -SIDE - 1, 0, 56), BackgroundTransparency = 1, Active = true }, base)
	local tabTitle = Text(top, "", 18, BOLD, C.White, { Position = UDim2.fromOffset(18, 0), Size = UDim2.new(1, -330, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd })
	local searchHolder = New("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -92, 0.5, 0), Size = UDim2.fromOffset(190, 30), BackgroundColor3 = C.Card }, top)
	Round(searchHolder, CORNER.Control); Stroke(searchHolder)
	local search = New("TextBox", {
		Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -20, 1, 0), BackgroundTransparency = 1, Font = REGULAR, PlaceholderText = UIS.KeyboardEnabled and "Search   (Ctrl+K)" or "Search", PlaceholderColor3 = C.Muted,
		Text = "", TextSize = 13, TextColor3 = C.White, TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false, ClipsDescendants = true,
	}, searchHolder)
	local pages = New("Frame", { Position = UDim2.fromOffset(SIDE + 1, 56), Size = UDim2.new(1, -SIDE - 1, 1, -56), BackgroundTransparency = 1 }, base)

	local function Hover(button, idle, over, property)
		property = property or "BackgroundTransparency"
		button.MouseEnter:Connect(function() Tween(button, 0.12, { [property] = over }) end)
		button.MouseLeave:Connect(function() Tween(button, 0.12, { [property] = idle }) end)
	end
	local disabled = Settings.DisabledWindowControls or {}
	local function TopButton(text, right, name, fn)
		if table.find(disabled, name) then return end
		local button = New("TextButton", {
			AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -right, 0.5, 0), Size = UDim2.fromOffset(30, 30), BackgroundColor3 = C.Card,
			AutoButtonColor = false, Font = BOLD, Text = text, TextSize = 15, TextColor3 = C.White,
		}, top)
		Round(button, CORNER.Control); Stroke(button, 0, C.CardEdge); Hover(button, C.Card, C.Button, "BackgroundColor3")
		button.Activated:Connect(fn)
		return button
	end

	-- keep the title bar reachable
	local function DragWindow(input)
		if not IsPress(input) then return end
		local from, origin = input.Position, base.Position
		StartDrag(input, function(now)
			local limit = screen.AbsoluteSize / 2
			local x = math.clamp(origin.X.Offset + now.X - from.X, -limit.X, limit.X)
			local y = math.clamp(origin.Y.Offset + now.Y - from.Y, -limit.Y, limit.Y)
			base.Position = UDim2.new(0.5, x, 0.5, y)
		end)
	end
	top.InputBegan:Connect(DragWindow); brand.InputBegan:Connect(DragWindow)

	task.spawn(function()
		local image = Lib:GetLogo()
		if image and not unloaded then logo.Image = image; letter.Visible = false end
	end)

	--------------------------------------------------------------------
	-- notifications
	--------------------------------------------------------------------
	local toasts = New("Frame", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -18, 1, -18), Size = UDim2.new(1, -36, 1, -36), BackgroundTransparency = 1 }, screen)
	List(toasts, 10, { HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Bottom }) -- newest at the bottom
	local function ToastScale() return math.clamp(screen.AbsoluteSize.Y / 1080, 0.75, 1.3) end -- bigger screen, bigger toast
	local function ToastWidth(x) return math.min(math.clamp(x or 360, 300, 480), (screen.AbsoluteSize.X - 36) / ToastScale()) end
	local live = {}
	function Window:Notify(info)
		info = info or {}
		local Notification, closed = {}, false
		if unloaded then
			for _, name in ipairs({ "UpdateTitle", "UpdateDescription", "UpdateImage", "Resize", "Cancel" }) do Notification[name] = function() end end
			return Notification
		end
		local toast = New("TextButton", {
			Size = UDim2.fromOffset(ToastWidth(info.SizeX), 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = C.White, AutoButtonColor = false, Text = "",
		})
		Round(toast, CORNER.Card); Stroke(toast); Pad(toast, 18, 15)
		New("UIGradient", { Rotation = 90, Color = ColorSequence.new(C.Card, C.SkyMiddle) }, toast)
		local picture, column = nil, toast
		local function Asset(image) return tonumber(image) and "rbxassetid://" .. tostring(image) or tostring(image) end
		if info.Image and info.Image ~= "" then -- the text moves into its own column beside the picture
			List(toast, 14, { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center })
			picture = New("ImageLabel", { LayoutOrder = 1, Size = UDim2.fromOffset(52, 52), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Image = Asset(info.Image) }, toast)
			Round(picture, CORNER.Control)
			column = New("Frame", { LayoutOrder = 2, Size = UDim2.new(1, -66, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, toast)
		end
		List(column, 6)
		local heading = Text(column, info.Title or "Bonient Hub", 18, BOLD, C.White, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, LayoutOrder = 1 })
		local body = Text(column, info.Description or "", 15, REGULAR, C.Muted, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, LayoutOrder = 2 })
		local toastScale = New("UIScale", { Scale = 0.6 }, toast)
		function Notification:UpdateTitle(text) heading.Text = text end
		function Notification:UpdateDescription(text) body.Text = text end
		function Notification:UpdateImage(image) if picture then picture.Image = Asset(image) end end
		function Notification:Resize(x) toast.Size = UDim2.fromOffset(ToastWidth(x), 0) end
		function Notification:Cancel()
			if closed then return end
			closed = true
			local index = table.find(live, Notification); if index then table.remove(live, index) end
			Tween(toastScale, 0.15, { Scale = 0 })
			task.delay(0.17, function() toast:Destroy() end)
		end
		toast.Activated:Connect(function()
			if closed then return end
			Notification:Cancel()
			if info.Style == "Confirm" or info.Style == "Cancel" then Fire(info.Callback) end
		end)
		table.insert(live, Notification)
		if #live > 5 then live[1]:Cancel() end
		toast.Parent = toasts
		Tween(toastScale, 0.2, { Scale = ToastScale() }, Enum.EasingStyle.Back)
		local life = info.Lifetime or 3
		if life > 0 then task.delay(life, function() Notification:Cancel() end) end
		return Notification
	end
	function Window:SetNotificationsState(state) toasts.Visible = state end
	function Window:GetNotificationsState() return toasts.Visible end

	--------------------------------------------------------------------
	-- dialog
	--------------------------------------------------------------------
	function Window:Dialog(info)
		info = info or {}
		local Dialog = {}
		local shade = New("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.SkyTop, BackgroundTransparency = 0.35, AutoButtonColor = false, Text = "", ZIndex = 50 }, base)
		Round(shade, CORNER.Window)
		local box = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(340, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = C.Card }, shade)
		Round(box, CORNER.Card); Stroke(box); Pad(box, 18); List(box, 10)
		local heading = Text(box, info.Title or "", 17, BOLD, C.White, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, LayoutOrder = 1 })
		local body = Text(box, info.Description or "", 13, REGULAR, C.Muted, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, LayoutOrder = 2 })
		for index, option in ipairs(info.Buttons or { { Name = "OK" } }) do
			local button = New("TextButton", {
				Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = index == 1 and C.White or C.Button, AutoButtonColor = false, Font = BOLD, Text = option.Name or "OK", TextSize = 14,
				TextColor3 = index == 1 and C.Ink or C.White, LayoutOrder = 2 + index,
			}, box)
			Round(button, CORNER.Control); Hover(button, 0, 0.2)
			button.Activated:Connect(function() shade:Destroy(); Fire(option.Callback) end)
		end
		function Dialog:UpdateTitle(text) heading.Text = text end
		function Dialog:UpdateDescription(text) body.Text = text end
		function Dialog:Cancel() shade:Destroy() end
		return Dialog
	end

	--------------------------------------------------------------------
	-- tabs
	--------------------------------------------------------------------
	local tabs, current = {}, nil
	local CloseSearch
	local function Select(tab)
		CloseSearch()
		if current == tab then return end
		if current then
			current.page.Visible = false
			Tween(current.button, 0.15, { BackgroundTransparency = 1 }); Tween(current.label, 0.15, { TextColor3 = C.Muted }); current.mark.Visible = false
		end
		current = tab
		tab.page.Visible = true; tab.mark.Visible = true; tabTitle.Text = tab.name
		Tween(tab.button, 0.15, { BackgroundTransparency = 0 }); Tween(tab.label, 0.15, { TextColor3 = C.White })
	end
	local function FitPage(tab)
		local height = math.max(tab.leftList.AbsoluteContentSize.Y, tab.rightList.AbsoluteContentSize.Y) / math.max(scale.Scale, 0.01)
		tab.page.CanvasSize = UDim2.fromOffset(0, math.ceil(height) + 24)
	end

	--------------------------------------------------------------------
	-- search: every tab, section, element and dropdown option
	--------------------------------------------------------------------
	local MAX_RESULTS = 30
	local searchOpen, matches, picked, rows, recent = false, {}, 1, {}, {}
	local backdrop = New("TextButton", { Position = pages.Position, Size = pages.Size, BackgroundColor3 = C.SkyTop, BackgroundTransparency = 0.45, AutoButtonColor = false, Text = "", Visible = false, ZIndex = 29 }, base)
	local panel = New("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 52), Size = UDim2.fromOffset(380, 60), BackgroundColor3 = C.Card, Active = true, Visible = false, ZIndex = 30 }, base)
	Round(panel, CORNER.Card); Stroke(panel)
	local results = New("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3, ScrollBarImageColor3 = C.Edge,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, panel)
	Pad(results, 7); List(results, 2)
	local noResults = Text(panel, "Nothing found in any tab.", 13, REGULAR, C.Muted, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, Visible = false })

	local function DrawPicked()
		for index, row in ipairs(rows) do row.button.BackgroundTransparency = index == picked and 0 or 1; row.kind.TextColor3 = index == picked and C.White or C.Shine end
	end
	local function Jump(entry)
		CloseSearch()
		local index = table.find(recent, entry.key); if index then table.remove(recent, index) end
		table.insert(recent, 1, entry.key); recent[6] = nil
		local tab, item = entry.tab, entry.item
		Select(tab)
		if not item then tab.page.CanvasPosition = Vector2.zero; return end
		task.spawn(function()
			task.wait(); task.wait() -- the tab needs a frame to lay itself out
			local row, page = item.frame, tab.page
			if unloaded or not row.Parent then return end
			local y = page.CanvasPosition.Y + row.AbsolutePosition.Y - page.AbsolutePosition.Y - page.AbsoluteSize.Y * 0.3
			Tween(page, 0.2, { CanvasPosition = Vector2.new(0, math.clamp(y, 0, math.max(page.AbsoluteCanvasSize.Y - page.AbsoluteSize.Y, 0))) })
			if item.glow then item.glow:Destroy() end
			if not row:FindFirstChildOfClass("UICorner") then Round(row, CORNER.Control) end
			local glow = Stroke(row, 0, C.Shine); glow.Thickness = 2
			item.glow = glow
			task.wait(0.9)
			if glow.Parent then Tween(glow, 0.4, { Transparency = 1 }) end
			task.wait(0.45)
			glow:Destroy()
			if item.glow == glow then item.glow = nil end
		end)
	end
	local function ResultRow(index) -- made once, then reused
		local row = rows[index]
		if row then return row end
		row = {}
		row.button = New("TextButton", { LayoutOrder = index, Size = UDim2.new(1, 0, 0, 42), BackgroundColor3 = C.Selected, BackgroundTransparency = 1, AutoButtonColor = false, Text = "" }, results)
		Round(row.button, CORNER.Control)
		row.title = Text(row.button, "", 14, REGULAR, C.White, { Position = UDim2.fromOffset(10, 4), Size = UDim2.new(1, -100, 0, 18), TextTruncate = Enum.TextTruncate.AtEnd })
		row.path = Text(row.button, "", 12, REGULAR, C.Muted, { Position = UDim2.fromOffset(10, 22), Size = UDim2.new(1, -20, 0, 15), TextTruncate = Enum.TextTruncate.AtEnd })
		row.kind = Text(row.button, "", 11, BOLD, C.Shine, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 4), Size = UDim2.fromOffset(80, 18), TextXAlignment = Enum.TextXAlignment.Right })
		row.button.MouseEnter:Connect(function() picked = index; DrawPicked() end)
		row.button.Activated:Connect(function() if matches[index] then Jump(matches[index]) end end)
		rows[index] = row
		return row
	end
	local function Refresh()
		local query = search.Text:lower():match("^%s*(.-)%s*$")
		local words = query:split(" ")
		matches = {}
		local function Consider(entry, extra)
			local name = entry.name:lower()
			if query == "" then -- nothing typed yet: recent picks, then the tabs
				local index = table.find(recent, entry.key)
				if index then entry.score = 100 - index elseif not entry.item then entry.score = 0 else return end
			else
				local everything = (name .. " " .. entry.path .. " " .. entry.kind .. " " .. (extra or "")):lower()
				for _, word in ipairs(words) do if not everything:find(word, 1, true) then return end end
				local at = name:find(query, 1, true)
				entry.score = name == query and 100 or at == 1 and 80 or at and (name:sub(at - 1, at - 1):match("%W") and 60 or 40) or 20
				if entry.kind == "Text" then entry.score = entry.score - 45 end -- controls come before plain text
			end
			entry.order = #matches
			table.insert(matches, entry)
		end
		for _, tab in ipairs(tabs) do
			Consider({ key = tab, tab = tab, name = tab.name, path = "Open this tab", kind = "Tab" })
			for _, section in ipairs(tab.sections) do
				for _, item in ipairs(section.items) do
					if item.visible and item.name and item.name ~= "" then
						local header = item.header and item.header ~= item and item.header.name
						Consider({ key = item, tab = tab, item = item, name = item.name, kind = item.kind, path = tab.name .. (header and "  >  " .. header or "") }, item.extra and item.extra())
					end
				end
			end
		end
		table.sort(matches, function(x, y) if x.score ~= y.score then return x.score > y.score end return x.order < y.order end)
		local count = math.min(#matches, MAX_RESULTS)
		for index = 1, count do
			local row, entry = ResultRow(index), matches[index]
			row.title.Text, row.path.Text, row.kind.Text = entry.name, entry.path, entry.kind
			row.button.Visible = true
		end
		for index = count + 1, #rows do rows[index].button.Visible = false end
		picked = 1; DrawPicked()
		results.CanvasPosition = Vector2.zero
		noResults.Visible = count == 0
		panel.Size = UDim2.fromOffset(380, count == 0 and 60 or math.min(count * 44 + 12, 364))
	end
	local function OpenSearch()
		searchOpen = true; backdrop.Visible = true; panel.Visible = true
		Refresh()
	end
	function CloseSearch()
		if not searchOpen then return end
		searchOpen = false; backdrop.Visible = false; panel.Visible = false
		search:ReleaseFocus()
		search.Text = ""
	end
	local function MovePicked(step)
		local count = math.min(#matches, MAX_RESULTS)
		if count == 0 then return end
		picked = (picked - 1 + step) % count + 1
		DrawPicked()
		local size, top = scale.Scale, (picked - 1) * 44 * scale.Scale
		local view, now = results.AbsoluteSize.Y, results.CanvasPosition.Y
		if top < now then results.CanvasPosition = Vector2.new(0, top)
		elseif top + 56 * size > now + view then results.CanvasPosition = Vector2.new(0, top + 56 * size - view) end
	end
	backdrop.Activated:Connect(function() CloseSearch() end)
	search.Focused:Connect(OpenSearch)
	Connect(search:GetPropertyChangedSignal("Text"), function()
		if searchOpen then Refresh() elseif search.Text ~= "" then OpenSearch() end
	end)
	search.FocusLost:Connect(function(enter, input)
		if not searchOpen then return end
		if enter and matches[picked] then Jump(matches[picked])
		elseif input and input.KeyCode == Enum.KeyCode.Escape then CloseSearch() end
	end)

	function Window:TabGroup()
		local Group = {}
		local holder = New("Frame", { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, tabList)
		List(holder, 4)

		function Group:Tab(tabSettings)
			local Tab = { Settings = tabSettings }
			local tab = { name = tabSettings.Name or "Tab", sections = {} }
			tab.button = New("TextButton", { Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = C.Selected, BackgroundTransparency = 1, AutoButtonColor = false, Text = "" }, holder)
			Round(tab.button, CORNER.Control)
			tab.mark = New("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.fromOffset(3, 18), BackgroundColor3 = C.White, Visible = false }, tab.button)
			Round(tab.mark, CORNER.Line)
			local hasIcon = tabSettings.Image ~= nil and tabSettings.Image ~= ""
			if hasIcon then New("ImageLabel", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0), Size = UDim2.fromOffset(20, 20), BackgroundTransparency = 1, Image = tabSettings.Image, ScaleType = Enum.ScaleType.Fit }, tab.button) end
			tab.label = Text(tab.button, tab.name, 14, BOLD, C.Muted, { Position = UDim2.fromOffset(hasIcon and 38 or 14, 0), Size = UDim2.new(1, hasIcon and -44 or -20, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd })
			tab.page = New("ScrollingFrame", {
				Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, CanvasSize = UDim2.new(), ScrollBarThickness = 3, ScrollBarImageColor3 = C.Edge,
				ScrollingDirection = Enum.ScrollingDirection.Y,
			}, pages)
			local function Column(x)
				local column = New("Frame", { Position = UDim2.new(x, x == 0 and 16 or 5, 0, 2), Size = UDim2.new(0.5, -21, 1, 0), BackgroundTransparency = 1 }, tab.page)
				return column, List(column, 10)
			end
			local left, right
			left, tab.leftList = Column(0)
			right, tab.rightList = Column(0.5)
			local function fit() FitPage(tab) end
			tab.leftList:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fit)
			tab.rightList:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fit)
			tab.button.Activated:Connect(function() Select(tab) end)
			tab.button.MouseEnter:Connect(function() if current ~= tab then Tween(tab.button, 0.12, { BackgroundTransparency = 0.65 }) end end)
			tab.button.MouseLeave:Connect(function() if current ~= tab then Tween(tab.button, 0.12, { BackgroundTransparency = 1 }) end end)
			table.insert(tabs, tab)
			if not current then Select(tab) end

			function Tab:Select() Select(tab) end
			function Tab:IsSelected() return current == tab end

			function Tab:Section(sectionSettings)
				sectionSettings = sectionSettings or {}
				local Section = {}
				local frame = New("Frame", { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = C.Card }, sectionSettings.Side == "Right" and right or left)
				Round(frame, CORNER.Card); Stroke(frame, 0, C.CardEdge); Pad(frame, 14, 12); List(frame, 8)
				local section = { frame = frame, items = {} }
				table.insert(tab.sections, section)
				local order = 0

				-- one row per element
				local function Item(api, name, flag, height, kind)
					order = order + 1
					local row = New("Frame", { LayoutOrder = order, Size = UDim2.new(1, 0, 0, height or 0), AutomaticSize = height and Enum.AutomaticSize.None or Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, frame)
					local item = { frame = row, name = name, visible = true, kind = kind or api.Class or "Text", header = section.header }
					table.insert(section.items, item)
					function api:SetVisibility(state)
						item.visible = state and true or false
						row.Visible = item.visible
					end
					if flag then Lib.Options[flag] = api end
					return row, item
				end
				local function NameLabel(row, text, reserve)
					return Text(row, text, 14, REGULAR, C.White, { Size = UDim2.new(1, -(reserve or 0), 1, 0), TextTruncate = Enum.TextTruncate.AtEnd })
				end

				function Section:Button(s, flag)
					local Button = { Settings = s }
					local row, item = Item(Button, s.Name, flag, 34, "Button")
					local button = New("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.Button, AutoButtonColor = false, Font = BOLD, Text = s.Name or "Button", TextSize = 14, TextColor3 = C.White, TextTruncate = Enum.TextTruncate.AtEnd }, row)
					Round(button, CORNER.Control); Stroke(button); Hover(button, C.Button, C.ButtonHover, "BackgroundColor3")
					button.Activated:Connect(function() Fire(Button.Settings.Callback) end)
					function Button:UpdateName(text) button.Text = text; item.name = text end
					return Button
				end

				function Section:Toggle(s, flag)
					local Toggle = { Settings = s, IgnoreConfig = false, Class = "Toggle", State = s.Default and true or false }
					local row, item = Item(Toggle, s.Name, flag, 28)
					local name = NameLabel(row, s.Name, 50)
					local track = New("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5), Size = UDim2.fromOffset(38, 20), BackgroundColor3 = C.Field }, row)
					Round(track, 10); local stroke = Stroke(track)
					local knob = New("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 3, 0.5, 0), Size = UDim2.fromOffset(14, 14), BackgroundColor3 = C.Muted }, track)
					Round(knob, 7)
					local function Draw(time)
						local on = Toggle.State
						Tween(track, time, { BackgroundColor3 = on and C.White or C.Field })
						Tween(knob, time, { Position = UDim2.new(0, on and 21 or 3, 0.5, 0), BackgroundColor3 = on and C.Button or C.Muted })
						stroke.Color = on and C.White or C.Edge
					end
					Draw(0)
					local hit = New("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "" }, row)
					function Toggle:UpdateState(state) Toggle.State = state and true or false; Draw(0.15); Fire(Toggle.Settings.Callback, Toggle.State) end
					function Toggle:Toggle() Toggle:UpdateState(not Toggle.State) end
					function Toggle:GetState() return Toggle.State end
					function Toggle:UpdateName(text) name.Text = text; item.name = text end
					hit.Activated:Connect(function() Toggle:Toggle() end)
					return Toggle
				end

				function Section:Slider(s, flag)
					local Slider = { Settings = s, IgnoreConfig = false, Class = "Slider" }
					local min, max = s.Minimum or 0, s.Maximum or 100
					if max <= min then max = min + 1 end
					local row, item = Item(Slider, s.Name, flag, 48)
					local name = Text(row, s.Name, 14, REGULAR, C.White, { Size = UDim2.new(1, -80, 0, 24), TextTruncate = Enum.TextTruncate.AtEnd })
					-- the value sits in a field like every other input, so it looks editable
					local field = New("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(60, 24), BackgroundColor3 = C.Field }, row)
					Round(field, CORNER.Control); local fieldStroke = Stroke(field)
					local box = New("TextBox", { Position = UDim2.fromOffset(6, 0), Size = UDim2.new(1, -12, 1, 0), BackgroundTransparency = 1, Font = BOLD, Text = "", PlaceholderColor3 = C.Muted, TextSize = 13, TextColor3 = C.Shine, ClearTextOnFocus = false, ClipsDescendants = true }, field)
					local bar = New("Frame", { Position = UDim2.fromOffset(0, 35), Size = UDim2.new(1, 0, 0, 5), BackgroundColor3 = C.Track }, row)
					Round(bar, 3)
					local fill = New("Frame", { BackgroundColor3 = C.White, Size = UDim2.fromScale(0, 1) }, bar); Round(fill, 3)
					local head = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(13, 13), BackgroundColor3 = C.White }, bar); Round(head, 7)
					local hit = New("TextButton", { Position = UDim2.fromOffset(0, 26), Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, Text = "" }, row)
					local method, editing = s.DisplayMethod, false
					local digits = s.Precision or (method == "Round" and 0) or (method == "Tenths" and 1) or (method == "Hundredths" and 2) or (method == "Percent" and 0) or nil
					local function Snap(value)
						value = math.clamp(value, min, max)
						if not digits or method == "Percent" then return value end
						return math.clamp(tonumber(string.format("%." .. digits .. "f", value)), min, max)
					end
					local function Number(value) -- the bare number, as shown while typing
						if method == "Percent" then value = (value - min) / (max - min) * 100 end
						if digits then return string.format("%." .. digits .. "f", value) end
						local step = max - min <= 1 and 10000 or 100
						return tostring(math.round(value * step) / step)
					end
					local function Show(value)
						return (s.Prefix or "") .. Number(value) .. (method == "Percent" and "%" or method == "Degrees" and "°" or "") .. (s.Suffix or "")
					end
					local low, high = Number(min), Number(max)
					local decimals = digits ~= 0
					local limit = math.max(#low, #high) + (digits and 0 or max - min <= 1 and 5 or 3) -- longest number that makes sense here
					box.PlaceholderText = low .. "-" .. high
					do -- one fixed width that fits the longest value, so nothing moves while dragging
						local width = 0
						for _, text in ipairs({ Show(min) .. (digits and "" or ".00"), Show(max) .. (digits and "" or ".00"), box.PlaceholderText }) do
							width = math.max(width, Service("TextService"):GetTextSize(text, 13, BOLD, Vector2.new(1000, 24)).X)
						end
						width = math.clamp(math.ceil(width) + 22, 52, 130)
						field.Size = UDim2.fromOffset(width, 24)
						name.Size = UDim2.new(1, -width - 8, 0, 24)
					end
					local function Set(value, quiet)
						value = Snap(value)
						local changed = value ~= Slider.Value
						Slider.Value = value
						local alpha = (value - min) / (max - min)
						fill.Size = UDim2.fromScale(alpha, 1); head.Position = UDim2.fromScale(alpha, 0.5)
						if not editing then box.Text = Show(value) end
						if changed and not quiet then Fire(Slider.Settings.Callback, value) end -- only when the value really changes
					end
					Set(tonumber(s.Default) or min, true)
					hit.InputBegan:Connect(function(input)
						if not IsPress(input) then return end
						local function At(position) Set(min + math.clamp((position.X - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1), 0, 1) * (max - min)) end
						At(input.Position)
						tab.page.ScrollingEnabled = false
						StartDrag(input, At, function() tab.page.ScrollingEnabled = true; Fire(Slider.Settings.onInputComplete, Slider.Value) end)
					end)
					local function Look(active)
						Tween(field, 0.12, { BackgroundColor3 = active and C.FieldHover or C.Field })
						fieldStroke.Color = editing and C.White or active and C.Shine or C.Edge
						box.TextColor3 = editing and C.White or C.Shine
					end
					field.MouseEnter:Connect(function() Look(true) end)
					field.MouseLeave:Connect(function() Look(editing) end)
					box.Focused:Connect(function() -- show only the number, already selected, so typing replaces it
						editing = true; Look(true)
						box.Text = Number(Slider.Value)
						task.defer(function() if editing then box.CursorPosition = #box.Text + 1; box.SelectionStart = 1 end end)
					end)
					box:GetPropertyChangedSignal("Text"):Connect(function()
						if not editing then return end
						local raw = box.Text:gsub(",", ".")
						local clean = raw:gsub(decimals and "[^%d%.]" or "%D", "")
						local dot = clean:find(".", 1, true)
						if dot then clean = clean:sub(1, dot) .. clean:sub(dot + 1):gsub("%.", "") end
						if min < 0 and raw:match("^%s*%-") then clean = "-" .. clean end
						clean = clean:sub(1, limit)
						if clean ~= box.Text then box.Text = clean end
					end)
					box.FocusLost:Connect(function(_, input)
						local number = tonumber(box.Text)
						editing = false; Look(false)
						local cancelled = input and input.KeyCode == Enum.KeyCode.Escape
						if cancelled or not number or box.Text == Number(Slider.Value) then return Set(Slider.Value) end -- nothing new: keep the old value
						if method == "Percent" then number = min + number / 100 * (max - min) end
						Set(number)
						Fire(Slider.Settings.onInputComplete, Slider.Value)
					end)
					function Slider:UpdateName(text) name.Text = text; item.name = text end
					function Slider:UpdateValue(value) if tonumber(value) then Set(tonumber(value), true) end end
					function Slider:GetValue() return Slider.Value end
					return Slider
				end

				function Section:Input(s, flag)
					local Input = { Settings = s, IgnoreConfig = false, Class = "Input", Text = "" }
					local row, item = Item(Input, s.Name, flag, 32)
					local name = Text(row, s.Name, 14, REGULAR, C.White, { Size = UDim2.new(0.5, -6, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd })
					local holder2 = New("Frame", { Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromScale(0.5, 1), BackgroundColor3 = C.Field }, row)
					Round(holder2, CORNER.Control); local stroke = Stroke(holder2)
					local box = New("TextBox", { Position = UDim2.fromOffset(9, 0), Size = UDim2.new(1, -18, 1, 0), BackgroundTransparency = 1, Font = REGULAR, Text = "", PlaceholderText = s.Placeholder or "", PlaceholderColor3 = C.Muted, TextSize = 13, TextColor3 = C.White, TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false, ClipsDescendants = true }, holder2)
					local rules = {
						Numeric = function(t) local sign = t:sub(1, 1) == "-" and "-" or ""; return sign .. (t:gsub("%D", "")) end,
						Alphabetic = function(t) return (t:gsub("[^%a ]", "")) end,
						AlphaNumeric = function(t) return (t:gsub("%W", "")) end,
					}
					local rule = type(s.AcceptedCharacters) == "function" and s.AcceptedCharacters or rules[s.AcceptedCharacters]
					local function Clean(text)
						text = tostring(text or "")
						if rule then text = tostring(rule(text) or "") end
						return s.CharacterLimit and text:sub(1, s.CharacterLimit) or text
					end
					box.Text = Clean(s.Default); Input.Text = box.Text
					box:GetPropertyChangedSignal("Text"):Connect(function()
						local clean = Clean(box.Text)
						if clean ~= box.Text then box.Text = clean; return end -- the change above fires this again
						if clean == Input.Text then return end
						Input.Text = clean
						Fire(Input.Settings.onChanged, clean)
					end)
					box.Focused:Connect(function() stroke.Color = C.White end)
					box.FocusLost:Connect(function() stroke.Color = C.Edge; Fire(Input.Settings.Callback, Input.Text) end)
					function Input:UpdateName(text) name.Text = text; item.name = text end
					function Input:GetInput() return Input.Text end
					function Input:UpdatePlaceholder(text) box.PlaceholderText = text end
					function Input:UpdateText(text) box.Text = Clean(text); Input.Text = box.Text; Fire(Input.Settings.Callback, Input.Text) end
					return Input
				end

				function Section:Keybind(s, flag)
					local Keybind = { Settings = s, IgnoreConfig = false, Class = "Keybind", Bound = s.Default }
					local row, item = Item(Keybind, s.Name, flag, 30)
					local name = NameLabel(row, s.Name, 110)
					local button = New("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5), Size = UDim2.fromOffset(100, 26), BackgroundColor3 = C.Field, AutoButtonColor = false, Font = BOLD, TextSize = 12, TextColor3 = C.Shine, TextTruncate = Enum.TextTruncate.AtEnd }, row)
					Round(button, CORNER.Control); Stroke(button)
					local function Draw() button.Text = Keybind.Bound and Keybind.Bound.Name or "None" end
					Draw()
					button.Activated:Connect(function() button.Text = "Press a key..."; Window._capture = Keybind end)
					function Keybind:_captured(key) if key then Keybind.Bound = key; Fire(Keybind.Settings.onBinded, key) end; Draw() end
					function Keybind:Bind(key) Keybind.Bound = key; Draw() end
					function Keybind:Unbind() Keybind.Bound = nil; Draw() end
					function Keybind:GetBind() return Keybind.Bound end
					function Keybind:UpdateName(text) name.Text = text; item.name = text end
					table.insert(binds, Keybind)
					return Keybind
				end

				function Section:Dropdown(s, flag)
					local Dropdown = { Settings = s, IgnoreConfig = false, Class = "Dropdown" }
					local row, item = Item(Dropdown, s.Name, flag)
					List(row, 5)
					local head = New("TextButton", { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = C.Field, AutoButtonColor = false, Text = "" }, row)
					Round(head, CORNER.Control); Stroke(head)
					local caption = Text(head, "", 13, REGULAR, C.White, { Position = UDim2.fromOffset(11, 0), Size = UDim2.new(1, -22, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd })
					local options, buttons, selected, open, popup, filterBox, name = {}, {}, {}, false, nil, nil, s.Name or "Dropdown"

					item.extra = function() return table.concat(options, " ") end -- options can be searched too
					local function Draw()
						caption.Text = #selected > 0 and (name .. ": " .. table.concat(selected, ", ")) or (name .. "...")
						for option, button in pairs(buttons) do
							local on = table.find(selected, option) ~= nil
							button.BackgroundTransparency = on and 0 or 1
							button.TextColor3 = on and C.White or C.Muted
						end
						if s.Multi then Dropdown.Value = selected else Dropdown.Value = selected[1] end
					end
					local function Report()
						if s.Multi then
							local set = {}
							for _, option in ipairs(selected) do set[option] = true end
							Fire(Dropdown.Settings.Callback, set)
						else
							Fire(Dropdown.Settings.Callback, selected[1])
						end
					end
					local function Pick(option)
						local index = table.find(selected, option)
						if index then
							if s.Required and #selected <= 1 then return end
							table.remove(selected, index)
						elseif s.Multi then table.insert(selected, option)
						else selected = { option } end
						Draw(); Report()
					end
					-- Search = true / false decides; left out, long lists get a search box by themselves
					local function Clear()
						if popup then popup:Destroy(); popup = nil end
						filterBox = nil
						table.clear(buttons)
					end
					local function Build() -- only runs once the list is opened
						Clear()
						popup = New("Frame", { LayoutOrder = 2, Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = C.Field }, row) -- one box: search, line, options
						Round(popup, CORNER.Control); Stroke(popup, 0, C.CardEdge); List(popup, 0)
						local body = New("ScrollingFrame", { LayoutOrder = 3, Size = UDim2.fromScale(1, 0), BackgroundTransparency = 1, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3, ScrollBarImageColor3 = C.Edge, ScrollingDirection = Enum.ScrollingDirection.Y }, popup)
						Pad(body, 5); List(body, 3)
						local nothing = Text(body, "Nothing found", 13, REGULAR, C.Muted, { LayoutOrder = 0, Size = UDim2.new(1, 0, 0, 26), TextXAlignment = Enum.TextXAlignment.Center, Visible = false })
						local function Fit(count) body.Size = UDim2.new(1, 0, 0, math.min(7 + math.max(count, 1) * 29, 180)) end
						local search = s.Search
						if search == nil then search = #options > 7 end
						if search then -- sits above the list, so it stays put while scrolling
							local line = New("Frame", { LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.CardEdge }, popup)
							local holder = New("Frame", { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 32), BackgroundTransparency = 1 }, popup)
							filterBox = New("TextBox", { Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -24, 1, 0), BackgroundTransparency = 1, Font = REGULAR, Text = "", PlaceholderText = "Search options", PlaceholderColor3 = C.Muted, TextSize = 13, TextColor3 = C.White, TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false, ClipsDescendants = true }, holder)
							local box = filterBox
							box:GetPropertyChangedSignal("Text"):Connect(function()
								local query, count = box.Text:lower():match("^%s*(.-)%s*$"), 0
								for option, button in pairs(buttons) do
									button.Visible = option:lower():find(query, 1, true) ~= nil
									if button.Visible then count = count + 1 end
								end
								nothing.Visible = count == 0
								body.CanvasPosition = Vector2.zero
								Fit(count)
							end)
							box.Focused:Connect(function() line.BackgroundColor3 = C.Shine end)
							box.FocusLost:Connect(function(enter)
								line.BackgroundColor3 = C.CardEdge
								if not enter or box.Text == "" then return end
								for _, option in ipairs(options) do -- Enter picks the first match
									if buttons[option] and buttons[option].Visible then
										if not table.find(selected, option) then Pick(option) end
										return
									end
								end
							end)
						end
						for index, option in ipairs(options) do
							if not buttons[option] then
								local button = New("TextButton", { LayoutOrder = index, Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = C.Selected, BackgroundTransparency = 1, AutoButtonColor = false, Font = REGULAR, Text = "  " .. option, TextSize = 13, TextColor3 = C.Muted, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd }, body)
								Round(button, CORNER.Small)
								button.Activated:Connect(function() Pick(option) end)
								buttons[option] = button
							end
						end
						Fit(#options)
						Draw()
					end
					local function SetOpen(state)
						open = state
						if open and not popup then Build() end
						if popup then popup.Visible = open end
						if filterBox and not open then filterBox.Text = "" end
					end
					head.Activated:Connect(function() SetOpen(not open) end)
					local function Rebuild() Clear(); SetOpen(open); Draw() end
					for _, option in ipairs(type(s.Options) == "table" and s.Options or {}) do table.insert(options, tostring(option)) end
					if s.Multi and type(s.Default) == "table" then
						for key, value in pairs(s.Default) do -- accepts {"A","B"} and {A = true}
							local option = value == true and key or value
							if table.find(options, option) then table.insert(selected, option) end
						end
					elseif type(s.Default) == "number" then selected = { options[s.Default] }
					elseif type(s.Default) == "string" and table.find(options, s.Default) then selected = { s.Default } end
					Draw()

					function Dropdown:UpdateName(text) name = text; item.name = text; Draw() end
					function Dropdown:UpdateSelection(new)
						if new == nil then return end
						selected = {}
						if type(new) == "number" then selected = { options[new] }
						elseif type(new) == "string" then if table.find(options, new) then selected = { new } end
						elseif type(new) == "table" then
							for key, value in pairs(new) do
								local option = value == true and key or value
								if table.find(options, option) and not table.find(selected, option) then table.insert(selected, option) end
							end
						end
						Draw(); Report()
					end
					function Dropdown:InsertOptions(new)
						for _, option in ipairs(type(new) == "table" and new or {}) do
							option = tostring(option)
							if not table.find(options, option) then table.insert(options, option) end
						end
						Rebuild()
					end
					function Dropdown:ClearOptions() options, selected = {}, {}; Rebuild() end
					function Dropdown:RemoveOptions(remove)
						for _, option in ipairs(remove or {}) do
							local index = table.find(options, option); if index then table.remove(options, index) end
							index = table.find(selected, option); if index then table.remove(selected, index) end
						end
						Rebuild()
					end
					function Dropdown:GetOptions()
						local out = {}
						for _, option in ipairs(options) do out[option] = table.find(selected, option) ~= nil end
						return out
					end
					function Dropdown:IsOption(option) return table.find(options, option) ~= nil end
					return Dropdown
				end

				function Section:Colorpicker(s, flag)
					local Picker = { Settings = s, IgnoreConfig = false, Class = "Colorpicker", Color = s.Default or C.White, Alpha = s.Alpha }
					local row, item = Item(Picker, s.Name, flag)
					List(row, 6)
					local head = New("TextButton", { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1, AutoButtonColor = false, Text = "" }, row)
					local name = NameLabel(head, s.Name, 50)
					local swatch = New("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5), Size = UDim2.fromOffset(38, 20), BackgroundColor3 = Picker.Color }, head)
					Round(swatch, CORNER.Control); Stroke(swatch)
					local h, sat, v = Picker.Color:ToHSV()
					local body, bars, hexBox = nil, {}, nil
					local function Draw()
						swatch.BackgroundColor3 = Picker.Color; swatch.BackgroundTransparency = Picker.Alpha or 0
						if not body then return end
						bars.H.head.Position = UDim2.fromScale(h, 0.5); bars.S.head.Position = UDim2.fromScale(sat, 0.5); bars.V.head.Position = UDim2.fromScale(v, 0.5)
						bars.S.gradient.Color = ColorSequence.new(Color3.fromHSV(h, 0, v), Color3.fromHSV(h, 1, v))
						bars.V.gradient.Color = ColorSequence.new(Color3.new(), Color3.fromHSV(h, sat, 1))
						if bars.A then bars.A.head.Position = UDim2.fromScale(Picker.Alpha, 0.5) end
						if not hexBox:IsFocused() then hexBox.Text = Hex(Picker.Color) end
					end
					local function Report() Fire(Picker.Settings.Callback, Picker.Color, Picker.Alpha) end
					local function Bar(order2, key, apply)
						local bar = New("TextButton", { LayoutOrder = order2, Size = UDim2.new(1, 0, 0, 14), BackgroundColor3 = C.White, AutoButtonColor = false, Text = "" }, body)
						Round(bar, 7)
						local knob = New("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(6, 18), BackgroundColor3 = C.White }, bar); Round(knob, 3); Stroke(knob, 0, C.Ink)
						bars[key] = { head = knob, gradient = New("UIGradient", {}, bar) }
						bar.InputBegan:Connect(function(input)
							if not IsPress(input) then return end
							local function At(position)
								apply(math.clamp((position.X - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1), 0, 1))
								Picker.Color = Color3.fromHSV(h, sat, v); Draw(); Report()
							end
							At(input.Position); tab.page.ScrollingEnabled = false
							StartDrag(input, At, function() tab.page.ScrollingEnabled = true end)
						end)
					end
					head.Activated:Connect(function()
						if body then body.Visible = not body.Visible; return end
						body = New("Frame", { LayoutOrder = 2, Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, row)
						Pad(body, 4, 3); List(body, 9)
						hexBox = New("TextBox", { LayoutOrder = 9, Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = C.Field, Font = BOLD, TextSize = 13, TextColor3 = C.White, Text = "", ClearTextOnFocus = false, ClipsDescendants = true }, body)
						Round(hexBox, CORNER.Control); Stroke(hexBox)
						hexBox:GetPropertyChangedSignal("Text"):Connect(function() if #hexBox.Text > 7 then hexBox.Text = hexBox.Text:sub(1, 7) end end)
						hexBox.FocusLost:Connect(function() local color = FromHex(hexBox.Text); if color then Picker:SetColor(color) else Draw() end end)
						Bar(1, "H", function(x) h = x end); Bar(2, "S", function(x) sat = x end); Bar(3, "V", function(x) v = x end)
						local rainbow = {}
						for i = 0, 6 do rainbow[i + 1] = ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i / 6, 1, 1)) end
						bars.H.gradient.Color = ColorSequence.new(rainbow)
						if Picker.Alpha then Bar(4, "A", function(x) Picker.Alpha = x end); bars.A.gradient.Color = ColorSequence.new(C.White, C.Ink) end
						Draw()
					end)
					function Picker:SetColor(color) Picker.Color = color; h, sat, v = color:ToHSV(); Draw(); Report() end
					function Picker:SetAlpha(alpha) Picker.Alpha = alpha; Draw() end
					function Picker:UpdateName(text) name.Text = text; item.name = text end
					Draw()
					return Picker
				end

				local function Words(text, size, font, color)
					return function(s, flag)
						local api = { Settings = s }
						local row, item = Item(api, tostring(s.Text or s.Name or text), flag)
						if text == "Header" then section.header = item end
						local label = Text(row, s.Text or s.Name or text, size, font, color, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true })
						function api:UpdateName(new) new = tostring(new); item.name = new; if label.Text ~= new then label.Text = new end end
						return api
					end
				end
				local header, label, subLabel = Words("Header", 16, BOLD, C.White), Words("Label", 14, REGULAR, C.White), Words("Label", 12, REGULAR, C.Muted)
				function Section:Header(s, flag) return header(s, flag) end
				function Section:Label(s, flag) return label(s, flag) end
				function Section:SubLabel(s, flag) return subLabel(s, flag) end
				function Section:Paragraph(s, flag)
					local api = { Settings = s }
					local row, item = Item(api, s.Header or "", flag); List(row, 4)
					local wrap = { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true }
					local heading, text = Text(row, s.Header or "", 15, BOLD, C.White, wrap), Text(row, s.Body or "", 13, REGULAR, C.Muted, wrap)
					heading.LayoutOrder, text.LayoutOrder = 1, 2
					item.extra = function() return text.Text end
					function api:UpdateHeader(new) heading.Text = new; item.name = new end
					function api:UpdateBody(new) text.Text = new end
					return api
				end
				function Section:Divider()
					local api = {}
					local row, item = Item(api, nil, nil, 1)
					row.BackgroundTransparency = 0; row.BackgroundColor3 = C.CardEdge
					function api:Remove() table.remove(section.items, table.find(section.items, item)); row:Destroy() end
					return api
				end
				function Section:Spacer()
					local api = {}
					local row, item = Item(api, nil, nil, 6)
					function api:Remove() table.remove(section.items, table.find(section.items, item)); row:Destroy() end
					return api
				end
				if sectionSettings.Name then Section:Header({ Text = sectionSettings.Name }) end
				return Section
			end

			function Tab:InsertConfigSection(side)
				local section = Tab:Section({ Side = side or "Left", Name = "Configs" })
				if not (writefile and readfile and isfile and listfiles) then section:Label({ Text = "This executor can't save files." }); return section end
				local typed, picker, autoLabel = "", nil, nil
				local function Say(text) Window:Notify({ Title = "Configs", Description = text }) end
				local function Refresh() picker:ClearOptions(); picker:InsertOptions(Lib:RefreshConfigList()) end
				section:Input({ Name = "Config name", Placeholder = "Name", AcceptedCharacters = function(t) return (t:gsub("[^%w _%-]", "")) end, onChanged = function(t) typed = t end })
				picker = section:Dropdown({ Name = "Config", Options = Lib:RefreshConfigList() })
				section:Button({ Name = "Create", Callback = function()
					if typed:gsub(" ", "") == "" then return Say("Type a name first.") end
					local ok, err = Lib:SaveConfig(typed); Say(ok and ("Saved " .. typed) or tostring(err)); Refresh()
				end })
				section:Button({ Name = "Load", Callback = function() local ok, err = Lib:LoadConfig(picker.Value); Say(ok and ("Loaded " .. picker.Value) or tostring(err)) end })
				section:Button({ Name = "Overwrite", Callback = function() local ok, err = Lib:SaveConfig(picker.Value); Say(ok and ("Saved " .. picker.Value) or tostring(err)) end })
				section:Button({ Name = "Load this one on start", Callback = function()
					if not picker.Value then return Say("Pick a config first.") end
					writefile(Lib.Folder .. "/settings/autoload.txt", picker.Value); autoLabel:UpdateName("Loads on start: " .. picker.Value)
				end })
				local auto = isfile(Lib.Folder .. "/settings/autoload.txt") and readfile(Lib.Folder .. "/settings/autoload.txt") or "none"
				autoLabel = section:SubLabel({ Text = "Loads on start: " .. auto })
				return section
			end
			return Tab
		end
		return Group
	end

	-- quick settings popup behind the "..." button
	local quick
	function Window:GlobalSetting(s)
		if not quick then
			quick = New("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 52), Size = UDim2.fromOffset(230, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = C.Card, Visible = false, ZIndex = 20 }, base)
			Round(quick, CORNER.Card); Stroke(quick); Pad(quick, 8); List(quick, 4)
			searchHolder.Position = UDim2.new(1, -126, 0.5, 0)
			TopButton("...", 82, "Settings", function() quick.Visible = not quick.Visible end)
		end
		local api, state = {}, s.Default and true or false
		local button = New("TextButton", { Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = C.Selected, BackgroundTransparency = 1, AutoButtonColor = false, Font = REGULAR, TextSize = 13, TextColor3 = C.White, TextXAlignment = Enum.TextXAlignment.Left }, quick)
		Round(button, CORNER.Control); Pad(button, 8, 0); Hover(button, 1, 0)
		local name = s.Name or "Setting"
		local function Draw() button.Text = (state and "[x]  " or "[  ]  ") .. name end
		Draw()
		button.Activated:Connect(function() state = not state; Draw(); Fire(s.Callback, state) end)
		function api:UpdateName(text) name = text; Draw() end
		function api:UpdateState(new) state = new and true or false; Draw() end
		return api
	end

	--------------------------------------------------------------------
	-- window functions
	--------------------------------------------------------------------
	local wanted = 1
	local floating
	function Window:SetState(state)
		visible = state and true or false
		if visible then base.Visible = true; Tween(scale, 0.18, { Scale = wanted })
		else
			StopDrag(); CloseSearch()
			Tween(scale, 0.12, { Scale = wanted * 0.92 })
			task.delay(0.12, function() if not visible and not unloaded then base.Visible = false end end)
		end
	end
	function Window:GetState() return visible end
	function Window:SetScale(value)
		wanted = math.clamp(tonumber(value) or 1, 0.3, 2)
		scale.Scale = wanted
		for _, tab in ipairs(tabs) do FitPage(tab) end
	end
	function Window:GetScale() return wanted end
	-- biggest scale that fits the screen, never above 1.25
	function Window:FitScale()
		local view, size = screen.AbsoluteSize, base.Size
		return math.clamp(math.min((view.X - 30) / size.X.Offset, (view.Y - 60) / size.Y.Offset, 1.25), 0.3, 1.25)
	end
	function Window:SetSize(size) base.Size = size end
	function Window:GetSize() return base.Size end
	function Window:SetKeybind(key) menuKey = key end
	function Window:UpdateTitle(text) title.Text = text end
	function Window:UpdateSubtitle(text) subtitle.Text = text end
	function Window:SetAcrylicBlurState() end
	function Window:GetAcrylicBlurState() return false end
	function Window:SetUserInfoState() end
	function Window:GetUserInfoState() return false end
	function Window.onUnloaded(callback) table.insert(unloadCallbacks, type(callback) == "function" and callback or nil) end
	function Window:Unload()
		if unloaded then return end
		unloaded = true
		StopDrag()
		for _, callback in ipairs(unloadCallbacks) do
			local ok, err = pcall(callback)
			if not ok then warn("[Bonient UI] unload: " .. tostring(err)) end
		end
		for _, connection in ipairs(connections) do connection:Disconnect() end
		screen:Destroy()
		if env.BonientUI_Window == Window then env.BonientUI_Window = nil end
	end
	function Window:IsUnloaded() return unloaded end

	local function Minimize()
		Window:SetState(not visible)
		if not visible then
			Window:Notify({ Title = Settings.Title or "Bonient Hub", Description = floating and "Tap the logo to open the menu again." or ("Press " .. menuKey.Name .. " to open the menu again."), Lifetime = 4 })
		end
	end
	TopButton("X", 14, "Exit", function()
		Window:Dialog({ Title = "Close " .. (Settings.Title or "Bonient Hub") .. "?", Description = "This stops the script. Your settings stay saved.", Buttons = { { Name = "Close", Callback = function() Window:Unload() end }, { Name = "Stay" } } })
	end)
	TopButton("-", 48, "Minimize", Minimize)

	if Settings.ToggleButton then
		-- sky gradient like the window, with a light that runs once around the border on hover
		floating = New("TextButton", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 37), Size = UDim2.fromOffset(48, 48), BackgroundColor3 = Color3.fromRGB(205, 210, 230), AutoButtonColor = false, Text = "" }, screen)
		Round(floating, CORNER.Card)
		New("UIGradient", { Rotation = 90, Color = ColorSequence.new(C.SkyMiddle, C.Button) }, floating)
		local border = Stroke(floating, 0, C.White); border.Thickness = 1.5
		local light = New("UIGradient", { Rotation = 45, Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, C.CardEdge), ColorSequenceKeypoint.new(0.35, C.CardEdge), ColorSequenceKeypoint.new(0.5, C.White),
			ColorSequenceKeypoint.new(0.65, C.CardEdge), ColorSequenceKeypoint.new(1, C.CardEdge),
		}) }, border)
		local pop = New("UIScale", { Scale = 0 }, floating)
		local mark = New("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(38, 38), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit }, floating)
		local markLetter = Text(mark, "B", 24, BLACK, C.White, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
		task.spawn(function() local image = Lib:GetLogo(); if image and not unloaded then mark.Image = image; markLetter.Visible = false end end)

		local hovering, pressing = false, false
		local function Animate()
			Tween(pop, pressing and 0.08 or 0.25, { Scale = pressing and 0.9 or hovering and 1.12 or 1 }, pressing and Enum.EasingStyle.Quad or Enum.EasingStyle.Back)
			Tween(floating, 0.15, { BackgroundColor3 = (hovering or pressing) and C.White or Color3.fromRGB(205, 210, 230) })
			Tween(border, 0.15, { Thickness = hovering and 2 or 1.5 })
			Tween(mark, 0.25, { Rotation = hovering and not pressing and -6 or 0 }, Enum.EasingStyle.Back)
		end
		Animate() -- pops in
		floating.MouseEnter:Connect(function()
			if hovering then return end
			hovering = true; Animate()
			light.Rotation = 45; Tween(light, 0.7, { Rotation = 405 }, Enum.EasingStyle.Quint)
		end)
		floating.MouseLeave:Connect(function() hovering = false; Animate() end)
		floating.InputBegan:Connect(function(input)
			if not IsPress(input) then return end
			local from, origin, moved = input.Position, floating.Position, false
			pressing = true; Animate()
			StartDrag(input, function(now)
				local delta = now - from
				if moved or delta.Magnitude > 8 then
					if not moved then moved = true; pressing = false; Animate() end
					local view = screen.AbsoluteSize
					floating.Position = UDim2.new(0.5, math.clamp(origin.X.Offset + delta.X, -view.X / 2 + 30, view.X / 2 - 30), 0, math.clamp(origin.Y.Offset + delta.Y, 30, view.Y - 30))
				end
			end, function()
				pressing = false
				if input.UserInputType == Enum.UserInputType.Touch then hovering = false end -- a finger leaves no hover behind
				Animate()
				if not moved then Window:SetState(not visible) end
			end)
		end)
	end

	-- one keyboard listener for the menu key and every Keybind element
	local function Matches(key, input) return key ~= nil and (input.KeyCode == key or input.UserInputType == key) end
	Connect(UIS.InputBegan, function(input, typing)
		local capture = Window._capture
		if capture then
			if input.UserInputType == Enum.UserInputType.Keyboard then
				Window._capture = nil
				local blocked = input.KeyCode == Enum.KeyCode.Escape or table.find(capture.Settings.Blacklist or {}, input.KeyCode)
				capture:_captured(not blocked and input.KeyCode or nil)
			elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
				Window._capture = nil
				capture:_captured(not table.find(capture.Settings.Blacklist or {}, input.UserInputType) and input.UserInputType or nil)
			end
			return
		end
		if searchOpen and search:IsFocused() then
			if input.KeyCode == Enum.KeyCode.Down then MovePicked(1) elseif input.KeyCode == Enum.KeyCode.Up then MovePicked(-1) end
			return
		end
		if UIS:GetFocusedTextBox() then return end
		if visible and input.KeyCode == Enum.KeyCode.K and (UIS:IsKeyDown(Enum.KeyCode.LeftControl) or UIS:IsKeyDown(Enum.KeyCode.RightControl)) then
			task.defer(function() search:CaptureFocus() end)
			return
		end
		if typing then return end
		if input.KeyCode == menuKey then Minimize() return end
		for _, bind in ipairs(binds) do
			if Matches(bind.Bound, input) then Fire(bind.Settings.Callback, bind.Bound); Fire(bind.Settings.onBindHeld, true, bind.Bound) end
		end
	end)
	Connect(UIS.InputEnded, function(input)
		for _, bind in ipairs(binds) do if bind.Settings.onBindHeld and Matches(bind.Bound, input) then Fire(bind.Settings.onBindHeld, false, bind.Bound) end end
	end)

	Window:SetScale(1)
	Lib._window = Window
	return Window
end

------------------------------------------------------------------------
-- named configs (elements created with a flag)
------------------------------------------------------------------------
local Save = {
	Toggle = function(o) return { state = o.State } end,
	Slider = function(o) return { value = o.Value } end,
	Input = function(o) return { text = o.Text } end,
	Dropdown = function(o) return { value = o.Value } end,
	Keybind = function(o) return { bind = o.Bound and o.Bound.Name, mouse = o.Bound and o.Bound.EnumType == Enum.UserInputType or nil } end,
	Colorpicker = function(o) return { color = Hex(o.Color), alpha = o.Alpha } end,
}
local Load = {
	Toggle = function(o, d) if type(d.state) == "boolean" then o:UpdateState(d.state) end end,
	Slider = function(o, d) if tonumber(d.value) then o:UpdateValue(d.value); Fire(o.Settings.Callback, o.Value) end end,
	Input = function(o, d) if type(d.text) == "string" then o:UpdateText(d.text) end end,
	Dropdown = function(o, d) o:UpdateSelection(d.value) end,
	Keybind = function(o, d) if d.bind then o:Bind(d.mouse and Enum.UserInputType[d.bind] or Enum.KeyCode[d.bind]) else o:Unbind() end end,
	Colorpicker = function(o, d) local color = FromHex(d.color); if d.alpha then o:SetAlpha(d.alpha) end; if color then o:SetColor(color) end end,
}
function Lib:SetFolder(folder)
	Lib.Folder = folder
	if not (isfolder and makefolder) then return end
	local path = ""
	for part in (folder .. "/settings"):gmatch("[^/]+") do
		path = path == "" and part or path .. "/" .. part
		if not isfolder(path) then makefolder(path) end
	end
end
function Lib:SaveConfig(name)
	if not writefile then return false, "This executor can't save files." end
	if not name or name == "" then return false, "Pick a config first." end
	local data = { objects = {} }
	for flag, option in pairs(Lib.Options) do
		if Save[option.Class] and not option.IgnoreConfig then
			local entry = Save[option.Class](option); entry.type = option.Class; entry.flag = flag
			table.insert(data.objects, entry)
		end
	end
	local ok, err = pcall(function() Lib:SetFolder(Lib.Folder); writefile(Lib.Folder .. "/settings/" .. name .. ".json", Http:JSONEncode(data)) end)
	return ok, err
end
function Lib:LoadConfig(name)
	if not (isfile and readfile) then return false, "This executor can't read files." end
	if not name or name == "" then return false, "Pick a config first." end
	local path = Lib.Folder .. "/settings/" .. name .. ".json"
	if not isfile(path) then return false, "That config doesn't exist." end
	local ok, data = pcall(function() return Http:JSONDecode(readfile(path)) end)
	if not ok or type(data) ~= "table" or type(data.objects) ~= "table" then return false, "That config file is damaged." end
	for _, entry in ipairs(data.objects) do
		local option = Lib.Options[entry.flag]
		if option and option.Class == entry.type and Load[entry.type] then
			local loaded, err = pcall(Load[entry.type], option, entry)
			if not loaded then warn("[Bonient UI] config " .. tostring(entry.flag) .. ": " .. tostring(err)) end
		end
	end
	return true
end
function Lib:RefreshConfigList()
	local out, folder = {}, Lib.Folder .. "/settings"
	if not (listfiles and isfolder and isfolder(folder)) then return out end
	for _, file in ipairs(listfiles(folder)) do
		local name = file:match("([^/\\]+)%.json$")
		if name then table.insert(out, name) end
	end
	table.sort(out)
	return out
end
function Lib:LoadAutoLoadConfig()
	local path = Lib.Folder .. "/settings/autoload.txt"
	if not (isfile and readfile and isfile(path)) then return end
	local name = readfile(path)
	local ok, err = Lib:LoadConfig(name)
	if Lib._window then Lib._window:Notify({ Title = "Configs", Description = ok and ("Loaded " .. name) or tostring(err) }) end
end

return Lib
