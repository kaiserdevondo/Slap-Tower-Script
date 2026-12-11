local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

-- ================= CẤU HÌNH REPO =================
local REPO_OWNER = "kaiserdevondo"
local REPO_NAME = "Slap-Tower-Script"
local REPO_TITLE = "SLAP TOWER SCRIPT"
local SCRIPT_FOLDER = "Lua Script" -- thư mục chứa các phiên bản trong repo
local SCRIPT_FOLDER_URL = SCRIPT_FOLDER:gsub(" ", "%%20")
local API_URL = ("https://api.github.com/repos/%s/%s/contents/%s"):format(REPO_OWNER, REPO_NAME, SCRIPT_FOLDER_URL)
local HTML_URL = ("https://github.com/%s/%s/tree/main/%s"):format(REPO_OWNER, REPO_NAME, SCRIPT_FOLDER_URL)
local RAW_BASE = ("https://raw.githubusercontent.com/%s/%s/main/"):format(REPO_OWNER, REPO_NAME) -- gốc repo (logo)
local SCRIPT_RAW_BASE = RAW_BASE .. SCRIPT_FOLDER_URL .. "/" -- thư mục phiên bản
local JSDELIVR_LIST_URL = ("https://data.jsdelivr.com/v1/packages/gh/%s/%s@main?structure=flat"):format(REPO_OWNER, REPO_NAME)

-- Logo: ảnh PNG gốc (logo của repo) được nhúng thẳng vào script dưới dạng base64,
-- giải mã ra byte PNG, không phụ thuộc mạng / không vẽ lại.
local LOGO_CACHE_FILE = "SlapTowerScript_logo.png"
-- Tùy chọn: nếu executor không hỗ trợ writefile/getcustomasset, upload logo.png lên Roblox
-- (Creator Hub > Decal/Image) rồi điền "rbxassetid://ID" vào đây để dùng làm phương án dự phòng.
local LOGO_ROBLOX_ASSET = ""

-- ================= BẢNG MÀU (lấy từ logo: hồng san hô + tím mận) =================
local ACCENT_PRIMARY = Color3.fromRGB(232, 70, 120)
local ACCENT_LIGHT = Color3.fromRGB(255, 163, 140)
local ACCENT_SECOND = Color3.fromRGB(246, 125, 118)
local ACCENT_PRIMARY_HOVER = Color3.fromRGB(247, 100, 144)
local BG_TOP = Color3.fromRGB(46, 22, 36)
local BG_BOTTOM = Color3.fromRGB(20, 10, 17)
local BG_PANEL = Color3.fromRGB(36, 17, 28)
local BG_CONTROL = Color3.fromRGB(58, 28, 45)
local BG_CONTROL_HOVER = Color3.fromRGB(82, 40, 63)
local BG_TRACK = Color3.fromRGB(64, 32, 50)
local BG_LIST = Color3.fromRGB(28, 13, 22)
local TEXT_MAIN = Color3.fromRGB(255, 247, 250)
local TEXT_SUB = Color3.fromRGB(205, 172, 188)
local COLOR_OK = Color3.fromRGB(74, 222, 128)
local COLOR_ERR = Color3.fromRGB(255, 107, 107)

local DURATION = 3
local timeLeft = DURATION
local isHovered = false
local isAdvancedOpen = false
local isDropdownOpen = false
local isPromptingHtml = false
local isRunningScript = false
local isScanning = true
local isClosed = false

-- Xóa thông báo cũ nếu execute lại
local oldGui = PlayerGui:FindFirstChild("SlapTowerToastGui")
if oldGui then
	oldGui:Destroy()
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "SlapTowerToastGui"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = PlayerGui

-- ================= TIỆN ÍCH UI =================
local function new(class, props)
	local obj = Instance.new(class)
	for k, v in pairs(props) do
		if k ~= "Parent" then
			obj[k] = v
		end
	end
	if props.Parent then
		obj.Parent = props.Parent
	end
	return obj
end

local function tween(obj, time, props, style, dir)
	local tw = TweenService:Create(
		obj,
		TweenInfo.new(time, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out),
		props
	)
	tw:Play()
	return tw
end

local function corner(parent, radius)
	return new("UICorner", { CornerRadius = UDim.new(0, radius), Parent = parent })
end

-- Nút có hiệu ứng hover + nhấn
local function styleButton(btn, baseColor, hoverColor)
	btn.AutoButtonColor = false
	local scale = new("UIScale", { Scale = 1, Parent = btn })
	btn.MouseEnter:Connect(function()
		tween(btn, 0.15, { BackgroundColor3 = hoverColor })
	end)
	btn.MouseLeave:Connect(function()
		tween(btn, 0.15, { BackgroundColor3 = baseColor })
		tween(scale, 0.12, { Scale = 1 })
	end)
	btn.MouseButton1Down:Connect(function()
		tween(scale, 0.08, { Scale = 0.95 })
	end)
	btn.MouseButton1Up:Connect(function()
		tween(scale, 0.15, { Scale = 1 }, Enum.EasingStyle.Back)
	end)
end

-- ================= PHÂN TÍCH PHIÊN BẢN =================
-- Nhận mọi tệp .lua trong thư mục "Lua Script" có số phiên bản trong tên
-- (vd: SlapTowerScript-v1.0.0.lua, Slap Tower Script v1.2.lua). Bỏ qua tệp có chữ "loader".
local function urlEncode(name)
	return (name:gsub("[^%w%-%._~]", function(c)
		return ("%%%02X"):format(c:byte())
	end))
end

local function parseVersionFile(fileName)
	local cleanName = tostring(fileName or ""):match("([^/%?]+)") or ""
	cleanName = cleanName:gsub("%%20", " ")
	local lower = cleanName:lower()
	if not lower:match("%.lua$") or lower:find("loader", 1, true) then
		return nil
	end

	local major, minor, patch = cleanName:match("[vV]%s*(%d+)%.(%d+)%.(%d+)")
	if not major then
		major, minor = cleanName:match("[vV]%s*(%d+)%.(%d+)")
		patch = "0"
	end
	if not major then
		major, minor, patch = cleanName:match("(%d+)%.(%d+)%.(%d+)")
	end

	if major and minor and patch then
		local ma, mi, pa = tonumber(major), tonumber(minor), tonumber(patch)
		return {
			fileName = cleanName,
			label = ("v%d.%d.%d"):format(ma, mi, pa),
			score = ma * 1000000 + mi * 1000 + pa,
			downloadUrl = SCRIPT_RAW_BASE .. urlEncode(cleanName),
		}
	end
	return nil
end

local function sortVersionsDesc(list)
	table.sort(list, function(a, b)
		return a.score > b.score
	end)
	return list
end

local function fetchVersionsViaApi()
	-- 1) GitHub API (liệt kê thư mục "Lua Script")
	local ok, res = pcall(function()
		return game:HttpGet(API_URL .. "?ref=main", true)
	end)
	if ok and type(res) == "string" and res ~= "" then
		local decodeOk, decoded = pcall(function()
			return HttpService:JSONDecode(res)
		end)
		if decodeOk and type(decoded) == "table" then
			local versions = {}
			for _, item in ipairs(decoded) do
				if type(item) == "table" and item.type ~= "dir" and item.name then
					local parsed = parseVersionFile(item.name)
					if parsed then
						if type(item.download_url) == "string" and item.download_url ~= "" then
							parsed.downloadUrl = item.download_url
						end
						table.insert(versions, parsed)
					end
				end
			end
			if #versions > 0 then
				return sortVersionsDesc(versions), nil
			end
		end
	end

	-- 2) Dự phòng: jsDelivr (khi GitHub API bị giới hạn lượt gọi)
	local okCdn, resCdn = pcall(function()
		return game:HttpGet(JSDELIVR_LIST_URL, true)
	end)
	if okCdn and type(resCdn) == "string" and resCdn ~= "" then
		local decodeOk, decoded = pcall(function()
			return HttpService:JSONDecode(resCdn)
		end)
		if decodeOk and type(decoded) == "table" and type(decoded.files) == "table" then
			local versions = {}
			local folderPrefix = "/" .. SCRIPT_FOLDER .. "/"
			for _, file in ipairs(decoded.files) do
				if type(file) == "table" and type(file.name) == "string" and file.name:sub(1, #folderPrefix) == folderPrefix then
					local rest = file.name:sub(#folderPrefix + 1)
					if not rest:find("/", 1, true) then
						local parsed = parseVersionFile(rest)
						if parsed then
							table.insert(versions, parsed)
						end
					end
				end
			end
			if #versions > 0 then
				return sortVersionsDesc(versions), nil
			end
		end
	end

	return nil, "Không thể lấy danh sách phiên bản từ GitHub API."
end

local function fetchVersionsViaHtml()
	local ok, html = pcall(function()
		return game:HttpGet(HTML_URL, true)
	end)
	if not ok or type(html) ~= "string" or html == "" then
		return nil, "Không thể tải trang HTML từ GitHub."
	end

	local versions = {}
	local seen = {}
	for matchName in html:gmatch("([%w%-%._%%]+%.[Ll][Uu][Aa])") do
		if not seen[matchName] then
			seen[matchName] = true
			local parsed = parseVersionFile(matchName)
			if parsed then
				table.insert(versions, parsed)
			end
		end
	end

	if #versions == 0 then
		return nil, "Không tìm thấy phiên bản trong mã HTML."
	end
	return sortVersionsDesc(versions), nil
end

-- ================= KÍCH THƯỚC =================
local CARD_WIDTH = 330
local BASE_HEIGHT = 74
local PANEL_Y = 66
local PROMPT_PANEL_H = 62
local LIST_H = 100

local SHOWN_POS = UDim2.new(1, -20, 1, -20)
local HIDDEN_POS = UDim2.new(1, -20, 1, 160)

-- ================= THẺ THÔNG BÁO =================
local card = new("Frame", {
	Name = "NotificationCard",
	AnchorPoint = Vector2.new(1, 1),
	Position = HIDDEN_POS,
	Size = UDim2.new(0, CARD_WIDTH, 0, BASE_HEIGHT),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BorderSizePixel = 0,
	ClipsDescendants = true,
	Parent = screenGui,
})
corner(card, 16)

new("UIGradient", {
	Color = ColorSequence.new(BG_TOP, BG_BOTTOM),
	Rotation = 90,
	Parent = card,
})

local cardScale = new("UIScale", { Scale = 0.9, Parent = card })

-- Viền sáng chạy vòng quanh (gradient xoay)
local cardStroke = new("UIStroke", {
	Thickness = 1.5,
	Transparency = 0.25,
	Color = Color3.new(1, 1, 1),
	ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	Parent = card,
})
local strokeGradient = new("UIGradient", {
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, ACCENT_PRIMARY),
		ColorSequenceKeypoint.new(0.35, ACCENT_LIGHT),
		ColorSequenceKeypoint.new(0.65, ACCENT_SECOND),
		ColorSequenceKeypoint.new(1, ACCENT_PRIMARY),
	}),
	Parent = cardStroke,
})

-- Vệt sáng mảnh phía trên thẻ
local topShine = new("Frame", {
	Position = UDim2.new(0, 16, 0, 0),
	Size = UDim2.new(1, -32, 0, 1),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BackgroundTransparency = 0.6,
	BorderSizePixel = 0,
	Parent = card,
})
new("UIGradient", {
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(1, 1),
	}),
	Parent = topShine,
})

-- Hiệu ứng xuất hiện
tween(card, 0.5, { Position = SHOWN_POS }, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
tween(cardScale, 0.55, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

-- ================= THANH THỜI GIAN =================
local timerBg = new("Frame", {
	Name = "TimerTrack",
	Position = UDim2.new(0, 16, 1, -7),
	Size = UDim2.new(1, -32, 0, 3),
	BackgroundColor3 = BG_TRACK,
	BorderSizePixel = 0,
	ZIndex = 5,
	Parent = card,
})
corner(timerBg, 2)

local timerFill = new("Frame", {
	Name = "TimerFill",
	Size = UDim2.new(1, 0, 1, 0),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BorderSizePixel = 0,
	ZIndex = 6,
	Parent = timerBg,
})
corner(timerFill, 2)
new("UIGradient", {
	Color = ColorSequence.new(ACCENT_LIGHT, ACCENT_SECOND),
	Parent = timerFill,
})

-- ================= LOGO REPO (ảnh gốc, không chỉnh sửa) =================
local LOGO_SIZE = 42

local logoHolder = new("Frame", {
	Name = "LogoHolder",
	Position = UDim2.new(0, 14, 0, 14),
	Size = UDim2.new(0, LOGO_SIZE, 0, LOGO_SIZE),
	BackgroundTransparency = 1,
	Parent = card,
})

-- Khung chờ shimmer trong lúc tải logo
local logoPlaceholder = new("Frame", {
	Size = UDim2.new(1, 0, 1, 0),
	BackgroundColor3 = BG_CONTROL,
	BorderSizePixel = 0,
	Parent = logoHolder,
})
corner(logoPlaceholder, 11)
local shimmer = new("UIGradient", {
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(120, 120, 120)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(120, 120, 120)),
	}),
	Parent = logoPlaceholder,
})

-- Ảnh logo thật: không UICorner, không tint, không overlay -> giữ nguyên 100%
local logoImage = new("ImageLabel", {
	Name = "RepoLogo",
	Size = UDim2.new(1, 0, 1, 0),
	BackgroundTransparency = 1,
	Image = "",
	ImageTransparency = 1,
	ScaleType = Enum.ScaleType.Fit,
	Parent = logoHolder,
})
local logoImageScale = new("UIScale", { Scale = 0.8, Parent = logoImage })

local LOGO_B64 = [==[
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
]==]

local B64_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function decodeBase64(data)
	data = (data:gsub("[^%w%+/=]", ""))
	local lookup = {}
	for i = 1, #B64_CHARS do
		lookup[B64_CHARS:byte(i)] = i - 1
	end
	local out = {}
	for i = 1, #data, 4 do
		local a, b, c, d = data:byte(i, i + 3)
		local n = (lookup[a] or 0) * 262144 + (lookup[b] or 0) * 4096 + (lookup[c] or 0) * 64 + (lookup[d] or 0)
		local b1 = math.floor(n / 65536)
		local b2 = math.floor(n / 256) % 256
		local b3 = n % 256
		if d == 61 then
			if c == 61 then
				out[#out + 1] = string.char(b1)
			else
				out[#out + 1] = string.char(b1, b2)
			end
		else
			out[#out + 1] = string.char(b1, b2, b3)
		end
	end
	return table.concat(out)
end

local function loadLogo()
	local getAsset = getcustomasset or getsynasset
	if not (writefile and getAsset) then
		warn("[Slap Tower Script] Executor không hỗ trợ writefile/getcustomasset, không thể hiển thị logo.")
		return LOGO_ROBLOX_ASSET ~= "" and LOGO_ROBLOX_ASSET or nil
	end

	local okDecode, png = pcall(decodeBase64, LOGO_B64)
	if not okDecode or type(png) ~= "string" or png:sub(2, 4) ~= "PNG" then
		warn("[Slap Tower Script] Giải mã logo thất bại.")
		return LOGO_ROBLOX_ASSET ~= "" and LOGO_ROBLOX_ASSET or nil
	end

	local okWrite, errWrite = pcall(writefile, LOGO_CACHE_FILE, png)
	if not okWrite then
		warn("[Slap Tower Script] writefile thất bại khi lưu logo:", errWrite)
		return LOGO_ROBLOX_ASSET ~= "" and LOGO_ROBLOX_ASSET or nil
	end

	local okAsset, asset = pcall(getAsset, LOGO_CACHE_FILE)
	if okAsset and asset then
		return asset
	end
	warn("[Slap Tower Script] getcustomasset thất bại:", asset)
	return LOGO_ROBLOX_ASSET ~= "" and LOGO_ROBLOX_ASSET or nil
end

task.spawn(function()
	local asset = loadLogo()
	if isClosed then
		return
	end
	if asset then
		logoImage.Image = asset
		tween(logoImage, 0.35, { ImageTransparency = 0 })
		tween(logoImageScale, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)
		tween(logoPlaceholder, 0.25, { BackgroundTransparency = 1 })
		task.delay(0.3, function()
			logoPlaceholder.Visible = false
		end)
	else
		-- không tải được logo: ẩn ô chờ, không thay bằng hình vẽ lại
		logoPlaceholder.Visible = false
	end
end)

-- ================= TIÊU ĐỀ + TRẠNG THÁI =================
local titleLabel = new("TextLabel", {
	Name = "RepoTitle",
	Position = UDim2.new(0, 66, 0, 13),
	Size = UDim2.new(1, -66 - 14 - 78 - 6, 0, 20),
	BackgroundTransparency = 1,
	Text = REPO_TITLE,
	TextColor3 = TEXT_MAIN,
	TextSize = 12,
	Font = Enum.Font.GothamBlack,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Parent = card,
})

local statusHolder = new("Frame", {
	Position = UDim2.new(0, 66, 0, 38),
	Size = UDim2.new(0, 14, 0, 14),
	BackgroundTransparency = 1,
	Parent = card,
})
local statusRing = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.5, 0),
	Size = UDim2.new(0, 6, 0, 6),
	BackgroundColor3 = ACCENT_LIGHT,
	BackgroundTransparency = 0.4,
	BorderSizePixel = 0,
	Parent = statusHolder,
})
corner(statusRing, 20)
local statusDot = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.5, 0),
	Size = UDim2.new(0, 6, 0, 6),
	BackgroundColor3 = ACCENT_LIGHT,
	BorderSizePixel = 0,
	Parent = statusHolder,
})
corner(statusDot, 20)

local statusLabel = new("TextLabel", {
	Name = "StatusText",
	Position = UDim2.new(0, 84, 0, 36),
	Size = UDim2.new(1, -84 - 14, 0, 18),
	BackgroundTransparency = 1,
	Text = "Đang kiểm tra phiên bản trên GitHub...",
	TextColor3 = TEXT_SUB,
	TextSize = 11,
	Font = Enum.Font.GothamMedium,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Parent = card,
})

local statusKind = "loading"
local function setStatus(text, kind)
	statusLabel.Text = text
	statusKind = kind or "info"
	local color = ACCENT_LIGHT
	if statusKind == "ok" then
		color = COLOR_OK
	elseif statusKind == "error" then
		color = COLOR_ERR
	end
	tween(statusDot, 0.25, { BackgroundColor3 = color })
	statusRing.BackgroundColor3 = color
end

-- Vòng sóng nhấp nháy khi đang xử lý
task.spawn(function()
	while not isClosed do
		if statusKind == "loading" then
			statusRing.Size = UDim2.new(0, 6, 0, 6)
			statusRing.BackgroundTransparency = 0.35
			tween(statusRing, 0.9, {
				Size = UDim2.new(0, 16, 0, 16),
				BackgroundTransparency = 1,
			})
		end
		task.wait(1)
	end
end)

-- Nút Nâng cao
local advBtn = new("TextButton", {
	Name = "AdvancedToggle",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -14, 0, 14),
	Size = UDim2.new(0, 78, 0, 22),
	BackgroundColor3 = BG_CONTROL,
	BorderSizePixel = 0,
	Text = "Nâng cao v",
	TextColor3 = Color3.fromRGB(228, 230, 245),
	TextSize = 10,
	Font = Enum.Font.GothamBold,
	Parent = card,
})
corner(advBtn, 11)
new("UIStroke", {
	Color = ACCENT_LIGHT,
	Transparency = 0.7,
	Thickness = 1,
	ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	Parent = advBtn,
})
styleButton(advBtn, BG_CONTROL, BG_CONTROL_HOVER)

-- ================= HỘP XÁC NHẬN QUÉT HTML =================
local htmlPromptPanel = new("Frame", {
	Name = "HtmlPromptPanel",
	Position = UDim2.new(0, 14, 0, PANEL_Y),
	Size = UDim2.new(1, -28, 0, PROMPT_PANEL_H),
	BackgroundColor3 = BG_PANEL,
	BorderSizePixel = 0,
	Visible = false,
	Parent = card,
})
corner(htmlPromptPanel, 10)
new("UIStroke", {
	Color = COLOR_ERR,
	Transparency = 0.65,
	Thickness = 1,
	ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	Parent = htmlPromptPanel,
})

new("TextLabel", {
	Position = UDim2.new(0, 10, 0, 6),
	Size = UDim2.new(1, -20, 0, 20),
	BackgroundTransparency = 1,
	Text = "Không thể truy cập API. Quét HTML trang repo?",
	TextColor3 = Color3.fromRGB(226, 220, 255),
	TextSize = 11,
	Font = Enum.Font.GothamBold,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Parent = htmlPromptPanel,
})

local htmlYesBtn = new("TextButton", {
	Position = UDim2.new(0, 10, 0, 32),
	Size = UDim2.new(0.5, -14, 0, 22),
	BackgroundColor3 = ACCENT_PRIMARY,
	BorderSizePixel = 0,
	Text = "Quét HTML",
	TextColor3 = Color3.new(1, 1, 1),
	TextSize = 10,
	Font = Enum.Font.GothamBold,
	Parent = htmlPromptPanel,
})
corner(htmlYesBtn, 7)
styleButton(htmlYesBtn, ACCENT_PRIMARY, ACCENT_PRIMARY_HOVER)

local htmlNoBtn = new("TextButton", {
	Position = UDim2.new(0.5, 4, 0, 32),
	Size = UDim2.new(0.5, -14, 0, 22),
	BackgroundColor3 = BG_CONTROL,
	BorderSizePixel = 0,
	Text = "Hủy",
	TextColor3 = Color3.fromRGB(220, 222, 235),
	TextSize = 10,
	Font = Enum.Font.GothamBold,
	Parent = htmlPromptPanel,
})
corner(htmlNoBtn, 7)
styleButton(htmlNoBtn, BG_CONTROL, BG_CONTROL_HOVER)

-- ================= KHU VỰC NÂNG CAO =================
local advPanel = new("Frame", {
	Name = "AdvancedPanel",
	Position = UDim2.new(0, 14, 0, PANEL_Y),
	Size = UDim2.new(1, -28, 0, 108),
	BackgroundColor3 = BG_PANEL,
	BorderSizePixel = 0,
	ClipsDescendants = true,
	Visible = false,
	Parent = card,
})
corner(advPanel, 10)

local dropdownBtn = new("TextButton", {
	Name = "VersionSelect",
	Position = UDim2.new(0, 8, 0, 8),
	Size = UDim2.new(1, -16, 0, 28),
	BackgroundColor3 = BG_CONTROL,
	BorderSizePixel = 0,
	Text = "Chọn phiên bản",
	TextColor3 = Color3.fromRGB(240, 242, 255),
	TextSize = 11,
	Font = Enum.Font.GothamMedium,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = advPanel,
})
corner(dropdownBtn, 8)
new("UIPadding", { PaddingLeft = UDim.new(0, 12), Parent = dropdownBtn })
styleButton(dropdownBtn, BG_CONTROL, BG_CONTROL_HOVER)

local dropdownArrow = new("TextLabel", {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -8, 0.5, 0),
	Size = UDim2.new(0, 16, 0, 16),
	BackgroundTransparency = 1,
	Text = "v",
	TextColor3 = ACCENT_LIGHT,
	TextSize = 11,
	Font = Enum.Font.GothamBold,
	Parent = dropdownBtn,
})

local listFrame = new("ScrollingFrame", {
	Name = "VersionList",
	Position = UDim2.new(0, 8, 0, 42),
	Size = UDim2.new(1, -16, 0, 0),
	BackgroundColor3 = BG_LIST,
	BorderSizePixel = 0,
	ScrollBarThickness = 3,
	ScrollBarImageColor3 = ACCENT_LIGHT,
	CanvasSize = UDim2.new(0, 0, 0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ClipsDescendants = true,
	Parent = advPanel,
})
corner(listFrame, 8)
new("UIListLayout", {
	SortOrder = Enum.SortOrder.LayoutOrder,
	Padding = UDim.new(0, 3),
	Parent = listFrame,
})
new("UIPadding", {
	PaddingTop = UDim.new(0, 4),
	PaddingBottom = UDim.new(0, 4),
	PaddingLeft = UDim.new(0, 4),
	PaddingRight = UDim.new(0, 6),
	Parent = listFrame,
})

-- UIGradient tô màu cả chữ nên gradient đặt ở khung nền riêng,
-- nút chữ nằm bên trong với nền trong suốt để chữ luôn hiện rõ.
local okHolder = new("Frame", {
	Name = "OkHolder",
	Position = UDim2.new(0, 8, 0, 42),
	Size = UDim2.new(0.5, -12, 0, 26),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BorderSizePixel = 0,
	Parent = advPanel,
})
corner(okHolder, 8)
new("UIGradient", {
	Color = ColorSequence.new(ACCENT_PRIMARY, ACCENT_SECOND),
	Rotation = 20,
	Parent = okHolder,
})

local okBtn = new("TextButton", {
	Name = "OkButton",
	Size = UDim2.new(1, 0, 1, 0),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	AutoButtonColor = false,
	Text = "Chạy",
	TextColor3 = Color3.new(1, 1, 1),
	TextSize = 11,
	Font = Enum.Font.GothamBold,
	Parent = okHolder,
})
do
	local scale = new("UIScale", { Scale = 1, Parent = okHolder })
	okBtn.MouseEnter:Connect(function()
		tween(scale, 0.15, { Scale = 1.03 })
	end)
	okBtn.MouseLeave:Connect(function()
		tween(scale, 0.15, { Scale = 1 })
	end)
	okBtn.MouseButton1Down:Connect(function()
		tween(scale, 0.08, { Scale = 0.95 })
	end)
	okBtn.MouseButton1Up:Connect(function()
		tween(scale, 0.15, { Scale = 1.03 }, Enum.EasingStyle.Back)
	end)
end

local cancelBtn = new("TextButton", {
	Name = "CancelButton",
	Position = UDim2.new(0.5, 4, 0, 42),
	Size = UDim2.new(0.5, -12, 0, 26),
	BackgroundColor3 = BG_CONTROL,
	BorderSizePixel = 0,
	Text = "Hủy",
	TextColor3 = Color3.fromRGB(220, 222, 235),
	TextSize = 11,
	Font = Enum.Font.GothamBold,
	Parent = advPanel,
})
corner(cancelBtn, 8)
styleButton(cancelBtn, BG_CONTROL, BG_CONTROL_HOVER)

-- Nút Tắt script: đóng thông báo, không chạy phiên bản nào
local OFF_COLOR = Color3.fromRGB(62, 28, 40)
local OFF_COLOR_HOVER = Color3.fromRGB(104, 38, 56)
local offBtn = new("TextButton", {
	Name = "OffButton",
	Position = UDim2.new(0, 8, 0, 74),
	Size = UDim2.new(1, -16, 0, 26),
	BackgroundColor3 = OFF_COLOR,
	BorderSizePixel = 0,
	Text = "Tắt script",
	TextColor3 = Color3.fromRGB(255, 190, 200),
	TextSize = 11,
	Font = Enum.Font.GothamBold,
	Parent = advPanel,
})
corner(offBtn, 8)
new("UIStroke", {
	Color = COLOR_ERR,
	Transparency = 0.7,
	Thickness = 1,
	ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	Parent = offBtn,
})
styleButton(offBtn, OFF_COLOR, OFF_COLOR_HOVER)

-- ================= LOGIC ĐIỀU KHIỂN =================
local availableVersions = {}
local selectedVersion = nil
local timerConn = nil

local function advPanelHeight()
	return 8 + 28 + 6 + (isDropdownOpen and (LIST_H + 8) or 0) + 26 + 6 + 26 + 8
end

local function updateCardHeight()
	local targetHeight = BASE_HEIGHT
	if htmlPromptPanel.Visible then
		targetHeight = PANEL_Y + PROMPT_PANEL_H + 14
	elseif isAdvancedOpen then
		targetHeight = PANEL_Y + advPanelHeight() + 14
	end
	tween(card, 0.3, { Size = UDim2.new(0, CARD_WIDTH, 0, targetHeight) }, Enum.EasingStyle.Quart)
end

local function applyAdvLayout()
	tween(advPanel, 0.3, { Size = UDim2.new(1, -28, 0, advPanelHeight()) }, Enum.EasingStyle.Quart)
	tween(listFrame, 0.3, { Size = UDim2.new(1, -16, 0, isDropdownOpen and LIST_H or 0) }, Enum.EasingStyle.Quart)
	local btnY = 42 + (isDropdownOpen and (LIST_H + 8) or 0)
	tween(okHolder, 0.3, { Position = UDim2.new(0, 8, 0, btnY) }, Enum.EasingStyle.Quart)
	tween(cancelBtn, 0.3, { Position = UDim2.new(0.5, 4, 0, btnY) }, Enum.EasingStyle.Quart)
	tween(offBtn, 0.3, { Position = UDim2.new(0, 8, 0, btnY + 32) }, Enum.EasingStyle.Quart)
	tween(dropdownArrow, 0.25, { Rotation = isDropdownOpen and 180 or 0 })
	updateCardHeight()
end

local function resetTimer()
	timeLeft = DURATION
	timerFill.Size = UDim2.new(1, 0, 1, 0)
end

local function closeNotificationWithTween()
	if isClosed then
		return
	end
	isClosed = true
	if timerConn then
		timerConn:Disconnect()
	end
	tween(cardScale, 0.3, { Scale = 0.92 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	local closeTween = tween(card, 0.3, { Position = HIDDEN_POS }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	closeTween.Completed:Connect(function()
		if screenGui then
			screenGui:Destroy()
		end
	end)
end

local function executeSelectedScript(ver)
	if not ver or isRunningScript then
		return
	end
	isRunningScript = true
	setStatus("Đang tải " .. ver.label .. "...", "loading")

	local ok, source = pcall(function()
		return game:HttpGet(ver.downloadUrl, true)
	end)

	if not ok or type(source) ~= "string" or source == "" then
		isRunningScript = false
		setStatus("Lỗi tải tệp " .. ver.label .. ".", "error")
		return
	end

	local fn, err = loadstring(source)
	if not fn then
		isRunningScript = false
		setStatus("Lỗi biên dịch " .. ver.label .. ".", "error")
		warn("[Slap Tower Script] Lỗi loadstring:", err)
		return
	end

	setStatus("Đang thực thi " .. ver.label .. "...", "ok")
	task.spawn(function()
		local runOk, runErr = pcall(fn)
		if not runOk then
			warn("[Slap Tower Script] Lỗi thực thi:", runErr)
		end
	end)

	task.delay(0.7, closeNotificationWithTween)
end

local function populateDropdown()
	for _, child in ipairs(listFrame:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end

	for idx, ver in ipairs(availableVersions) do
		local isSelected = selectedVersion and selectedVersion.label == ver.label
		local baseColor = isSelected and ACCENT_PRIMARY or BG_CONTROL
		local hoverColor = isSelected and ACCENT_PRIMARY_HOVER or BG_CONTROL_HOVER

		local item = new("TextButton", {
			LayoutOrder = idx,
			Size = UDim2.new(1, 0, 0, 26),
			BackgroundColor3 = baseColor,
			BorderSizePixel = 0,
			Text = ver.label,
			TextColor3 = TEXT_MAIN,
			TextSize = 11,
			Font = isSelected and Enum.Font.GothamBold or Enum.Font.GothamMedium,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = listFrame,
		})
		corner(item, 6)
		new("UIPadding", { PaddingLeft = UDim.new(0, 10), Parent = item })
		styleButton(item, baseColor, hoverColor)

		if idx == 1 then
			local badge = new("TextLabel", {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -6, 0.5, 0),
				Size = UDim2.new(0, 56, 0, 14),
				BackgroundColor3 = ACCENT_SECOND,
				BorderSizePixel = 0,
				Text = "MỚI NHẤT",
				TextColor3 = Color3.new(1, 1, 1),
				TextSize = 8,
				Font = Enum.Font.GothamBlack,
				Parent = item,
			})
			corner(badge, 7)
		end

		item.MouseButton1Click:Connect(function()
			selectedVersion = ver
			dropdownBtn.Text = ver.label
			isDropdownOpen = false
			applyAdvLayout()
			resetTimer()
			populateDropdown()
		end)
	end
end

local function toggleAdvanced(open)
	if htmlPromptPanel.Visible then
		return
	end
	isAdvancedOpen = open
	advBtn.Text = open and "Nâng cao ^" or "Nâng cao v"
	if open then
		advPanel.Visible = true
		advPanel.Size = UDim2.new(1, -28, 0, advPanelHeight())
	else
		isDropdownOpen = false
		applyAdvLayout()
		task.delay(0.28, function()
			if not isAdvancedOpen then
				advPanel.Visible = false
			end
		end)
	end
	resetTimer()
	updateCardHeight()
end

-- Di chuột vào thông báo -> tạm dừng bộ đếm
card.MouseEnter:Connect(function()
	isHovered = true
	resetTimer()
end)
card.MouseLeave:Connect(function()
	isHovered = false
	resetTimer()
end)

advBtn.MouseButton1Click:Connect(function()
	toggleAdvanced(not isAdvancedOpen)
end)

dropdownBtn.MouseButton1Click:Connect(function()
	if #availableVersions == 0 then
		return
	end
	isDropdownOpen = not isDropdownOpen
	applyAdvLayout()
	resetTimer()
end)

okBtn.MouseButton1Click:Connect(function()
	if selectedVersion then
		executeSelectedScript(selectedVersion)
	else
		setStatus("Chưa có phiên bản khả dụng.", "error")
	end
end)

cancelBtn.MouseButton1Click:Connect(function()
	toggleAdvanced(false)
end)

offBtn.MouseButton1Click:Connect(function()
	if isRunningScript then
		return
	end
	setStatus("Đã tắt script.", "info")
	closeNotificationWithTween()
end)

-- Bộ đếm 3s + hiệu ứng nền chạy mỗi khung hình
timerConn = RunService.RenderStepped:Connect(function(dt)
	if isClosed then
		return
	end

	-- viền gradient xoay
	strokeGradient.Rotation = (strokeGradient.Rotation + dt * 90) % 360

	-- shimmer khung logo khi đang tải
	if logoPlaceholder.Visible then
		shimmer.Offset = Vector2.new(((os.clock() * 1.1) % 2) - 1, 0)
	end

	if isHovered or isAdvancedOpen or isPromptingHtml or isRunningScript or isScanning then
		timerFill.Size = UDim2.new(1, 0, 1, 0)
		return
	end

	timeLeft = math.max(0, timeLeft - dt)
	timerFill.Size = UDim2.new(timeLeft / DURATION, 0, 1, 0)

	if timeLeft <= 0 then
		if selectedVersion then
			executeSelectedScript(selectedVersion)
		else
			closeNotificationWithTween()
		end
	end
end)

-- ================= KHỞI CHẠY QUÉT PHIÊN BẢN =================
local function onVersionsLoaded(list, methodLabel)
	availableVersions = list
	selectedVersion = list[1]
	isScanning = false
	dropdownBtn.Text = selectedVersion.label
	setStatus(("Phiên bản mới nhất: %s (%s)"):format(selectedVersion.label, methodLabel), "ok")
	populateDropdown()
	resetTimer()
end

task.spawn(function()
	local versions, errMsg = fetchVersionsViaApi()
	if isClosed then
		return
	end

	if versions then
		onVersionsLoaded(versions, "API")
		return
	end

	-- Lỗi API: hỏi người dùng trước khi quét HTML
	isScanning = false
	isPromptingHtml = true
	setStatus(errMsg or "Lỗi kết nối API.", "error")
	htmlPromptPanel.Visible = true
	resetTimer()
	updateCardHeight()

	htmlYesBtn.MouseButton1Click:Connect(function()
		if isClosed then
			return
		end
		htmlPromptPanel.Visible = false
		isPromptingHtml = false
		isScanning = true
		setStatus("Đang quét HTML trang repo...", "loading")
		resetTimer()
		updateCardHeight()

		task.spawn(function()
			local htmlVersions, htmlErr = fetchVersionsViaHtml()
			if isClosed then
				return
			end
			if htmlVersions then
				onVersionsLoaded(htmlVersions, "HTML")
			else
				isScanning = false
				setStatus(htmlErr or "Quét HTML thất bại.", "error")
				resetTimer()
			end
		end)
	end)

	htmlNoBtn.MouseButton1Click:Connect(function()
		if isClosed then
			return
		end
		htmlPromptPanel.Visible = false
		isPromptingHtml = false
		setStatus("Đã hủy quét HTML.", "info")
		resetTimer()
		updateCardHeight()
	end)
end)
