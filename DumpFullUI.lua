-- Chạy TRƯỚC Banana Cat Hub. Bấm nút đỏ "LƯU DUMP" khi xong. Kết quả: workspace/banana_full.json
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")

local TOUCH_WINDOW = 1.5 -- giây ghi thay đổi sau mỗi lần chạm / mỗi GUI mới (đủ cho tween)
local MAX_EVENTS, MAX_NODES = 60000, 30000

local PROPS = {
	GuiObject = { "Visible", "Position", "Size", "AnchorPoint", "AutomaticSize", "BackgroundColor3",
		"BackgroundTransparency", "BorderSizePixel", "ClipsDescendants", "LayoutOrder", "Rotation", "ZIndex",
		"AbsolutePosition", "AbsoluteSize", "Active" },
	TextLabel = { "Text", "Font", "FontFace", "TextSize", "TextColor3", "TextTransparency", "TextWrapped",
		"TextScaled", "TextTruncate", "TextXAlignment", "TextYAlignment", "RichText", "LineHeight",
		"TextStrokeColor3", "TextStrokeTransparency", "PlaceholderText", "PlaceholderColor3", "AutoButtonColor" },
	ImageLabel = { "Image", "ImageColor3", "ImageTransparency", "ImageRectOffset", "ImageRectSize", "ScaleType",
		"SliceCenter", "SliceScale", "AutoButtonColor" },
	ScrollingFrame = { "ScrollBarThickness", "ScrollBarImageColor3", "ScrollBarImageTransparency", "TopImage",
		"MidImage", "BottomImage", "VerticalScrollBarInset", "ScrollingDirection", "ElasticBehavior",
		"CanvasSize", "AutomaticCanvasSize" },
	CanvasGroup = { "GroupTransparency", "GroupColor3" },
	ScreenGui = { "DisplayOrder", "IgnoreGuiInset", "ZIndexBehavior", "Enabled" },
	UICorner = { "CornerRadius" },
	UIStroke = { "Color", "Thickness", "Transparency", "ApplyStrokeMode", "LineJoinMode", "Enabled" },
	UIGradient = { "Color", "Transparency", "Rotation", "Offset", "Enabled" },
	UIPadding = { "PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight" },
	UIListLayout = { "Padding", "FillDirection", "HorizontalAlignment", "VerticalAlignment", "SortOrder" },
	UIGridLayout = { "CellPadding", "CellSize", "FillDirection", "HorizontalAlignment", "SortOrder" },
	UIScale = { "Scale" },
	UISizeConstraint = { "MinSize", "MaxSize" },
	UIAspectRatioConstraint = { "AspectRatio" },
	UITextSizeConstraint = { "MinTextSize", "MaxTextSize" },
	Sound = { "SoundId", "Volume", "PlaybackSpeed" },
}
local ALSO = { TextButton = { "GuiObject", "TextLabel" }, TextBox = { "GuiObject", "TextLabel" },
	ImageButton = { "GuiObject", "ImageLabel" }, TextLabel = { "GuiObject", "TextLabel" },
	ImageLabel = { "GuiObject", "ImageLabel" }, Frame = { "GuiObject" },
	ScrollingFrame = { "GuiObject", "ScrollingFrame" }, CanvasGroup = { "GuiObject", "CanvasGroup" },
	ViewportFrame = { "GuiObject" }, VideoFrame = { "GuiObject" } }

local function round(n)
	if n ~= n or n == math.huge or n == -math.huge then
		return tostring(n)
	end
	return math.floor(n * 1000 + 0.5) / 1000
end

local function encode(v)
	local kind = typeof(v)
	if kind == "number" then
		return round(v)
	elseif kind == "boolean" or kind == "string" then
		return v
	elseif kind == "Color3" then
		return { math.floor(v.R * 255 + 0.5), math.floor(v.G * 255 + 0.5), math.floor(v.B * 255 + 0.5) }
	elseif kind == "UDim2" then
		return { round(v.X.Scale), round(v.X.Offset), round(v.Y.Scale), round(v.Y.Offset) }
	elseif kind == "UDim" then
		return { round(v.Scale), round(v.Offset) }
	elseif kind == "Vector2" then
		return { round(v.X), round(v.Y) }
	elseif kind == "EnumItem" then
		return v.Name
	elseif kind == "ColorSequence" or kind == "NumberSequence" then
		local out = {}
		for _, k in ipairs(v.Keypoints) do
			table.insert(out, { round(k.Time), encode(k.Value) })
		end
		return out
	end
	return tostring(v)
end

local nodes, events, touches, ids, connections = {}, {}, {}, {}, {}
local started, recordUntil, finished = os.clock(), 0, false

local function now()
	return round(os.clock() - started)
end

local function connect(signal, fn)
	table.insert(connections, signal:Connect(fn))
end

local roots = {}
local function addRoot(getter)
	local ok, root = pcall(getter)
	if ok and root and not table.find(roots, root) then
		table.insert(roots, root)
	end
end
addRoot(function()
	return gethui()
end)
addRoot(function()
	return game:GetService("CoreGui")
end)
addRoot(function()
	return game:GetService("Players").LocalPlayer.PlayerGui
end)

local existing = {} -- GUI có sẵn (game, executor) thì bỏ qua
for _, root in ipairs(roots) do
	for _, inst in ipairs(root:GetDescendants()) do
		if inst:IsA("ScreenGui") then
			existing[inst] = true
		end
	end
end

local own = Instance.new("ScreenGui")
own.Name = "DumpFullUI"
own.DisplayOrder = 100000
own.ResetOnSpawn = false
existing[own] = true

local function register(inst)
	if ids[inst] or #nodes >= MAX_NODES then
		return
	end
	local parent = inst.Parent
	local record = { class = inst.ClassName, name = inst.Name, parent = parent and ids[parent] or 0, born = now(), props = {} }
	table.insert(nodes, record)
	local id = #nodes
	ids[inst] = id
	local function capture(into)
		for _, group in ipairs(ALSO[inst.ClassName] or { inst.ClassName }) do
			for _, prop in ipairs(PROPS[group] or {}) do
				local ok, value = pcall(function()
					return inst[prop]
				end)
				if ok and value ~= nil then
					into[prop] = encode(value)
				end
			end
		end
	end
	capture(record.props)
	task.delay(1, function() -- trạng thái sau khi animation mở xong
		if not finished and inst.Parent then
			record.settled = {}
			capture(record.settled)
		end
	end)
	connect(inst.Changed, function(prop)
		if os.clock() > recordUntil or #events >= MAX_EVENTS then
			return
		end
		if prop == "CanvasPosition" or string.sub(prop, 1, 8) == "Absolute" then
			return
		end
		local ok, value = pcall(function()
			return inst[prop]
		end)
		if ok then
			table.insert(events, { t = now(), id = id, prop = prop, value = encode(value) })
		end
	end)
end

local tracked = {}
local function track(gui)
	if existing[gui] or tracked[gui] then
		return
	end
	tracked[gui] = true
	recordUntil = os.clock() + 4
	register(gui)
	for _, inst in ipairs(gui:GetDescendants()) do
		register(inst)
	end
	connect(gui.DescendantAdded, function(inst)
		register(inst)
		if ids[inst] then
			table.insert(events, { t = now(), id = ids[inst], prop = "added" })
		end
	end)
	connect(gui.DescendantRemoving, function(inst)
		if ids[inst] then
			table.insert(events, { t = now(), id = ids[inst], prop = "removed" })
		end
	end)
end

for _, root in ipairs(roots) do
	connect(root.DescendantAdded, function(inst)
		if inst:IsA("ScreenGui") then
			track(inst)
		end
	end)
end

local function buttonAt(x, y)
	local best, area = nil, math.huge
	for gui in pairs(tracked) do
		for _, inst in ipairs(gui:GetDescendants()) do
			if inst:IsA("GuiButton") or inst:IsA("TextBox") then
				local p, s = inst.AbsolutePosition, inst.AbsoluteSize
				local shown, node = true, inst
				while node and node ~= gui do
					if node:IsA("GuiObject") and not node.Visible then
						shown = false
					end
					node = node.Parent
				end
				if shown and x >= p.X and y >= p.Y and x <= p.X + s.X and y <= p.Y + s.Y and s.X * s.Y < area then
					best, area = inst, s.X * s.Y
				end
			end
		end
	end
	return best and ids[best]
end

local function onInput(phase)
	return function(input)
		local kind = input.UserInputType
		if kind ~= Enum.UserInputType.Touch and kind ~= Enum.UserInputType.MouseButton1 then
			return
		end
		recordUntil = os.clock() + TOUCH_WINDOW
		local p = input.Position
		table.insert(touches, { t = now(), phase = phase, x = round(p.X), y = round(p.Y), button = buttonAt(p.X, p.Y) })
	end
end
connect(UserInputService.InputBegan, onInput("down"))
connect(UserInputService.InputEnded, onInput("up"))

local function notify(text)
	print("[DumpFullUI] " .. text)
	pcall(function()
		game:GetService("StarterGui"):SetCore("SendNotification", { Title = "DumpFullUI", Text = text, Duration = 6 })
	end)
end

local stop = Instance.new("TextButton")
stop.AnchorPoint = Vector2.new(1, 0)
stop.Position = UDim2.new(1, -10, 0, 60)
stop.Size = UDim2.fromOffset(100, 36)
stop.BackgroundColor3 = Color3.fromRGB(200, 40, 40)
stop.TextColor3 = Color3.new(1, 1, 1)
stop.Font = Enum.Font.GothamBold
stop.TextSize = 14
stop.Text = "LƯU DUMP"
stop.Parent = own
own.Parent = roots[1]

stop.Activated:Connect(function()
	if finished then
		return
	end
	finished = true
	for _, connection in ipairs(connections) do
		connection:Disconnect()
	end
	stop.Text = "Đang lưu..."
	task.wait()
	local ok, err = pcall(function()
		writefile("banana_full.json", HttpService:JSONEncode({
			viewport = encode(workspace.CurrentCamera.ViewportSize),
			nodes = nodes,
			touches = touches,
			events = events,
		}))
	end)
	notify(ok and ("Đã lưu: %d node, %d sự kiện"):format(#nodes, #events) or ("Lỗi: " .. tostring(err)))
	own:Destroy()
end)

notify("Đang ghi. Giờ hãy chạy Banana Cat Hub.")
