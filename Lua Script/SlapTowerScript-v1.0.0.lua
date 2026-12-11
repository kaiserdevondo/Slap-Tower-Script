local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local lp = Players.LocalPlayer

-- [ LOCALIZING FOR PERFORMANCE ]
local Vector3_zero = Vector3.zero
local Vector3_new = Vector3.new
local task_wait = task.wait
local task_spawn = task.spawn
local ipairs = ipairs
local Instance_new = Instance.new

-- [ CONFIG PATHS ]
local folderName = "KaiserSlapTowerConfig"
local fileName = "SlapConfig.json"
local filePath = folderName .. "/" .. fileName

-- [ TÊN TAB ]
local INTRO_TAB_NAME = "Home"        -- tab giới thiệu (mới)
local HOME_TAB_NAME = "Thuộc tính"   -- tab chức năng (trước đây tên "Home")

-- [ LINK ]
local GITHUB_URL = "https://github.com/kaiserdevondo"
local RELEASE_URL = "https://github.com/kaiserdevondo/Slap-Tower-Script/releases"

-- [ GHI CHÚ PHIÊN BẢN - DÁN MARKDOWN CỦA BẠN VÀO GIỮA [==[ ]==] BÊN DƯỚI ]
-- Hỗ trợ: # / ## / ### tiêu đề, **đậm**, __đậm__, *nghiêng*, ~~gạch ngang~~, `code`,
-- [chữ](link), danh sách "- " / "* " / "+ " / "1. ", trích dẫn "> ", đường kẻ "---"
local RELEASE_NOTES_MD = [==[
## v1.0.0
- Thêm tab **Home** giới thiệu
- Đổi tên tab cũ thành **Thuộc tính**
- Ghi chú phiên bản hỗ trợ *markdown*
]==]

-- [ PRE-LOAD FOLDER CHECK ]
if isfolder and makefolder and not isfolder(folderName) then
    makefolder(folderName)
end

-- [ DEFAULT STATE ]
local DefaultState = {
    Flying = false,
    FlySpeed = 0,
    WalkSpeed = 16,
    InfJump = false,
    InfJumpPower = 50,
    InfJumpType2 = false,
    Noclip = false,
    AntiSlap = false,
    AirWalk = false,
    SlapReach = 0,
    RealBodyESP = false,
    MaxSlapActive = false
}

local State = {}
for k, v in pairs(DefaultState) do State[k] = v end

-- [ RAYFIELD INIT ]
local Rayfield = loadstring(game:HttpGet('https://sirius.menu/rayfield'))()

local Window = Rayfield:CreateWindow({
    Name = "SlapTower Script - kaiserdevondo",
    LoadingTitle = "Script đang khởi chạy...",
    LoadingSubtitle = "Dùng troll troller đi đừng lm xấu :D",
    ConfigurationSaving = {
        Enabled = true,
        FolderName = folderName,
        FileName = "KaiserSlapData"
    }
})

local keys = {W = false, S = false, A = false, D = false, Space = false, LShift = false}
local connections = {}

-- [ CORE HELPERS ]
local function getChar() return lp.Character end
local function getHum()
    local char = getChar()
    return char and char:FindFirstChildOfClass("Humanoid")
end
local function getRoot()
    local char = getChar()
    return char and char:FindFirstChild("HumanoidRootPart")
end

local function notify(title, content, duration)
    pcall(function()
        Rayfield:Notify({ Title = title, Content = content, Duration = duration or 3 })
    end)
end

-- [ GUI HELPERS ] (tìm khung GUI của Rayfield để chỉnh sửa trực tiếp)
local function getGuiContainers()
    local containers = {}
    if gethui then
        local ok, ui = pcall(gethui)
        if ok and ui then containers[#containers + 1] = ui end
    end
    local coreGui = game:GetService("CoreGui")
    containers[#containers + 1] = coreGui
    local robloxGui = coreGui:FindFirstChild("RobloxGui")
    if robloxGui then containers[#containers + 1] = robloxGui end
    return containers
end

local function findInTabPage(tabName, finder)
    for _, c in ipairs(getGuiContainers()) do
        for _, g in ipairs(c:GetChildren()) do
            if g:IsA("ScreenGui") then
                local main = g:FindFirstChild("Main")
                local elements = main and main:FindFirstChild("Elements")
                local page = elements and elements:FindFirstChild(tabName)
                if page then
                    local r = finder(page)
                    if r then return r end
                end
            end
        end
    end
    return nil
end

-- [ MỞ LINK / COPY LINK ]
local function copyText(text)
    local fn = setclipboard or toclipboard or (Clipboard and Clipboard.set)
    if fn then return pcall(fn, text) end
    return false
end

-- GuiService:OpenBrowserWindow chỉ mở được link roblox.com nên thử hàm của executor trước,
-- sau đó LUÔN copy link vào clipboard làm phương án chắc chắn.
local function openUrl(url)
    local opened = false
    local candidates = {
        function() return openurl(url) end,
        function() return open_url(url) end,
        function() return OpenURL(url) end,
        function() return openbrowser(url) end,
        function() return syn.open_url(url) end,
        function() return Krnl.OpenURL(url) end,
    }
    for _, fn in ipairs(candidates) do
        if pcall(fn) then opened = true break end
    end
    if not opened and url:find("roblox%.com") then
        opened = pcall(function() game:GetService("GuiService"):OpenBrowserWindow(url) end)
    end
    local copied = copyText(url)
    if opened then
        notify("Link", "Đã mở trình duyệt" .. (copied and " (đã copy link phòng khi cần)." or "."), 4)
    elseif copied then
        notify("Link", "Roblox / executor không cho mở trình duyệt ngoài. ĐÃ COPY LINK vào clipboard, hãy dán vào trình duyệt: " .. url, 8)
    else
        notify("Link", "Không mở / copy được tự động. Link: " .. url, 10)
    end
end

-- [ MARKDOWN -> ROBLOX RICH TEXT ]
local function mdToRich(md)
    md = tostring(md or ""):gsub("\r", "")
    local out = {}
    for line in (md .. "\n"):gmatch("(.-)\n") do
        -- escape ký tự đặc biệt của rich text
        line = line:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")

        local prefix, suffix = "", ""
        local hashes, htext = line:match("^%s*(#+)%s+(.*)$")
        local quote = line:match("^%s*&gt;%s?(.*)$")
        local bullet = line:match("^%s*[%-%*%+]%s+(.*)$")
        local numN, numT = line:match("^%s*(%d+)[%.%)]%s+(.*)$")

        if line:match("^%s*%-%-%-+%s*$") or line:match("^%s*___+%s*$") then
            line = '<font color="rgb(120,120,120)">──────────────────────</font>'
        elseif hashes then
            local sizes = {22, 19, 17, 16}
            local size = sizes[math.min(#hashes, 4)]
            prefix, suffix = '<font size="' .. size .. '"><b>', "</b></font>"
            line = htext
        elseif quote then
            prefix, suffix = '<font color="rgb(170,170,170)"><i>┃ ', "</i></font>"
            line = quote
        elseif bullet then
            line = "  •  " .. bullet
        elseif numN then
            line = "  " .. numN .. ".  " .. numT
        end

        -- inline
        line = line:gsub("`([^`]+)`", '<font color="rgb(255,200,100)">%1</font>')
        line = line:gsub("%*%*(.-)%*%*", "<b>%1</b>")
        line = line:gsub("__(.-)__", "<b>%1</b>")
        line = line:gsub("%*(.-)%*", "<i>%1</i>")
        line = line:gsub("~~(.-)~~", "<s>%1</s>")
        line = line:gsub("%[(.-)%]%((.-)%)", function(text, url)
            return '<u><font color="rgb(80,170,255)">' .. text .. '</font></u> <font color="rgb(150,150,150)">(' .. url .. ')</font>'
        end)

        out[#out + 1] = prefix .. line .. suffix
    end
    return table.concat(out, "\n")
end

-- [ RESET CHARACTER LOGIC ]
local function resetCharacter()
    local char = getChar()
    if char then
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum then
            hum.Health = 0
        end
    end
end

-- [ ESP LOGIC ]
local function createESP(player)
    local highlightFake = Instance_new("Highlight")
    highlightFake.Name = "KaiserFakeESP"
    highlightFake.FillColor = Color3.fromRGB(0, 170, 255)
    highlightFake.OutlineColor = Color3.fromRGB(255, 255, 255)
    highlightFake.FillTransparency = 0.5
    highlightFake.OutlineTransparency = 0

    local highlightReal = Instance_new("Highlight")
    highlightReal.Name = "KaiserRealESP"
    highlightReal.FillColor = Color3.fromRGB(255, 0, 0)
    highlightReal.OutlineColor = Color3.fromRGB(255, 255, 255)
    highlightReal.FillTransparency = 0.2
    highlightReal.OutlineTransparency = 0

    local function applyESP()
        if player.Character and State.RealBodyESP then
            highlightFake.Parent = player.Character
            local root = player.Character:FindFirstChild("HumanoidRootPart")
            if root then
                highlightReal.Parent = player.Character
            else
                highlightReal.Parent = nil
            end
        else
            highlightFake.Parent = nil
            highlightReal.Parent = nil
        end
    end

    player.CharacterAdded:Connect(function()
        task_wait(0.5)
        applyESP()
    end)
    RunService.RenderStepped:Connect(applyESP)
end

for _, p in ipairs(Players:GetPlayers()) do
    if p ~= lp then createESP(p) end
end
Players.PlayerAdded:Connect(createESP)

-- [ INPUT HANDLING ]
connections.InputBegan = UIS.InputBegan:Connect(function(i, g)
    if not g and keys[i.KeyCode.Name] ~= nil then
        keys[i.KeyCode.Name] = true
    end
    if not g and i.KeyCode == Enum.KeyCode.Space and State.InfJump and not State.InfJumpType2 then
        local hum = getHum()
        if hum then
            hum.UseJumpPower = true
            hum.JumpPower = State.InfJumpPower
            hum:ChangeState(Enum.HumanoidStateType.Jumping)
        end
    end
end)
connections.InputEnded = UIS.InputEnded:Connect(function(i, g) if keys[i.KeyCode.Name] ~= nil then keys[i.KeyCode.Name] = false end end)

-- [ TABS ] (thứ tự tạo = thứ tự hiển thị)
local IntroTab = Window:CreateTab(INTRO_TAB_NAME, "home")
local HomeTab = Window:CreateTab(HOME_TAB_NAME, "sliders-horizontal")
local CombatTab = Window:CreateTab("Combat", "swords")
local SettingTab = Window:CreateTab("Settings", "settings")

-- ======================= HOME TAB (Giới thiệu) =======================
IntroTab:CreateSection("Giới thiệu")

IntroTab:CreateParagraph({
    Title = "---------------------------------- Slap Tower Script ----------------------------------",
    Content = "© Copyright kaiserdevondo. \n GitHub: https://github.com/kaiserdevondo \n  \n ================================================================ \n  \n Script được thiết kế cho game INSANE Troll Slap Tower 😈. \n Có thể sử dụng ở game khác. Đổi lại sẽ có một số chức năng không sử dụng được. \n Cảm ơn bạn đã sử dụng Script của mình! \n v1.0.0 "
})

-- Chọn nền tảng + truy cập / copy link
IntroTab:CreateSection("Liên kết")

local PLATFORMS = {
    {name = "GitHub", url = GITHUB_URL, icon = "github"},
}
local platSel = PLATFORMS[1]
local platNames = {}
for i, p in ipairs(PLATFORMS) do platNames[i] = p.name end

local function platText(p) return p.name .. "  •  " .. p.url end
local platLabel

IntroTab:CreateDropdown({
    Name = "Nền tảng",
    Options = platNames,
    CurrentOption = {platSel.name},
    MultipleOptions = false,
    Flag = "PlatformSel",
    Callback = function(opt)
        local v = type(opt) == "table" and opt[1] or opt
        for _, p in ipairs(PLATFORMS) do
            if p.name == v then
                platSel = p
                if platLabel then pcall(function() platLabel:Set(platText(p), p.icon) end) end
            end
        end
    end,
})

-- Nhãn có logo nền tảng (nếu bản Rayfield không có icon thì chỉ hiện chữ)
do
    local ok, lbl = pcall(function() return IntroTab:CreateLabel(platText(platSel), platSel.icon) end)
    if not ok or not lbl then lbl = IntroTab:CreateLabel(platText(platSel)) end
    platLabel = lbl
end

IntroTab:CreateButton({
    Name = "Truy cập link (mở trình duyệt)",
    Callback = function() openUrl(platSel.url) end,
})

IntroTab:CreateButton({
    Name = "Copy link",
    Callback = function()
        if copyText(platSel.url) then
            notify("Link", "Đã copy: " .. platSel.url, 3)
        else
            notify("Link", "Executor không hỗ trợ clipboard. Link: " .. platSel.url, 6)
        end
    end,
})

-- Nhật ký phiên bản (ghi chú hỗ trợ markdown)
IntroTab:CreateSection("Nhật ký phiên bản")

local NOTE_TITLE = "Ghi chú phiên bản"
local NotesParagraph = IntroTab:CreateParagraph({Title = NOTE_TITLE, Content = " "})

-- Bật RichText cho ô ghi chú rồi đổ nội dung markdown (đã đổi sang rich text) vào
task_spawn(function()
    local rich = mdToRich(RELEASE_NOTES_MD)
    for _ = 1, 20 do
        local frame = findInTabPage(INTRO_TAB_NAME, function(page) return page:FindFirstChild(NOTE_TITLE) end)
        local content = frame and frame:FindFirstChild("Content")
        if content and content:IsA("TextLabel") then
            content.RichText = true
            task_wait(0.1)
            local ok = pcall(function()
                NotesParagraph:Set({Title = NOTE_TITLE, Content = rich})
            end)
            if not ok then content.Text = rich end
            return
        end
        task_wait(0.5)
    end
end)

IntroTab:CreateButton({
    Name = "Chi tiết phiên bản",
    Callback = function() openUrl(RELEASE_URL) end,
})

-- ======================= THUỘC TÍNH TAB (trước đây là Home) =======================
HomeTab:CreateSection("--- Bay ---")

local FlyToggle = HomeTab:CreateToggle({
    Name = "Bay (Fly Mode)",
    CurrentValue = false,
    Flag = "Flying",
    Callback = function(Value)
        State.Flying = Value
        local root = getRoot()
        local hum = getHum()
        if not root or not hum then return end
        if State.Flying then
            State.IsFallingAfterFly = false
            local bv = Instance_new("BodyVelocity")
            bv.Name = "KaiserFlyBV"
            bv.MaxForce = Vector3_new(math.huge, math.huge, math.huge)
            bv.Velocity = Vector3_zero
            bv.Parent = root
            local bg = Instance_new("BodyGyro")
            bg.Name = "KaiserFlyBG"
            bg.MaxTorque = Vector3_new(math.huge, math.huge, math.huge)
            bg.P = 15000
            bg.D = 500
            bg.Parent = root
            task_spawn(function()
                local cam = workspace.CurrentCamera
                while State.Flying and root and root.Parent do
                    local moveDir = Vector3_zero
                    local camCF = cam.CFrame
                    if keys.W then moveDir = moveDir + camCF.LookVector end
                    if keys.S then moveDir = moveDir - camCF.LookVector end
                    if keys.A then moveDir = moveDir - camCF.RightVector end
                    if keys.D then moveDir = moveDir + camCF.RightVector end
                    if keys.Space then moveDir = moveDir + Vector3_new(0, 1, 0) end
                    if keys.LShift then moveDir = moveDir - Vector3_new(0, 1, 0) end
                    bg.CFrame = camCF
                    if moveDir.Magnitude > 0 then
                        bv.Velocity = moveDir.Unit * State.FlySpeed
                    else
                        bv.Velocity = Vector3_zero
                    end
                    hum:ChangeState(Enum.HumanoidStateType.FallingDown)
                    hum.PlatformStand = true
                    RunService.Heartbeat:Wait()
                end
                if bv then bv:Destroy() end
                if bg then bg:Destroy() end
                if hum then
                    hum.PlatformStand = false
                    hum:ChangeState(Enum.HumanoidStateType.GettingUp)
                    State.IsFallingAfterFly = true
                end
            end)
        end
    end,
})

local FlySpeedSlider = HomeTab:CreateSlider({
    Name = "Tốc độ Bay",
    Range = {10, 500},
    Increment = 10,
    CurrentValue = 100,
    Flag = "FlySpeed",
    Callback = function(v) State.FlySpeed = v end,
})

HomeTab:CreateSection("---Tốc Độ Nhân Vật---")

local WalkSpeedSlider = HomeTab:CreateSlider({
    Name = "Tốc độ Chạy (WalkSpeed)",
    Range = {16, 500},
    Increment = 1,
    CurrentValue = 16,
    Flag = "WalkSpeed",
    Callback = function(v)
        State.WalkSpeed = v
        local hum = getHum()
        if hum then hum.WalkSpeed = v end
    end,
})

HomeTab:CreateSection("---Nhảy Cao---")

local InfJumpToggle = HomeTab:CreateToggle({
    Name = "Nhảy Vô Tận (Inf Jump)",
    CurrentValue = true,
    Flag = "InfJump",
    Callback = function(Value)
        State.InfJump = Value
        if not Value then
            local hum = getHum()
            if hum then hum.JumpPower = 50 end
        end
    end,
})

local JumpPowerSlider = HomeTab:CreateSlider({
    Name = "Độ cao Nhảy (Jump Power)",
    Range = {50, 500},
    Increment = 1,
    CurrentValue = 50,
    Flag = "InfJumpPower",
    Callback = function(v)
        State.InfJumpPower = v
        if State.InfJump then
            local hum = getHum()
            if hum then
                hum.UseJumpPower = true
                hum.JumpPower = v
            end
        end
    end,
})

HomeTab:CreateSection("---Khác---")

local NoclipToggle = HomeTab:CreateToggle({
    Name = "Xuyên Tường (Noclip)",
    CurrentValue = false,
    Flag = "Noclip",
    Callback = function(Value)
        State.Noclip = Value
        if connections.NoclipLoop then connections.NoclipLoop:Disconnect() end
        if Value then
            connections.NoclipLoop = RunService.Stepped:Connect(function()
                local char = getChar()
                if char then
                    for _, v in ipairs(char:GetChildren()) do
                        if v:IsA("BasePart") then v.CanCollide = false end
                    end
                end
            end)
        else
            task_spawn(function()
                task_wait(0.1)
                local char = getChar()
                if char then
                    for _, v in ipairs(char:GetChildren()) do
                        if v:IsA("BasePart") and v.Name ~= "HumanoidRootPart" then v.CanCollide = true end
                    end
                end
            end)
        end
    end,
})

local AirWalkToggle = HomeTab:CreateToggle({
    Name = "Đi Trên Không (Air Walk)",
    CurrentValue = false,
    Flag = "AirWalk",
    Callback = function(Value)
        State.AirWalk = Value
        if connections.AirWalk then connections.AirWalk:Disconnect() end
        if Value then
            local root = getRoot()
            if not root then return end
            local thickness = 5
            local platformY = root.Position.Y - 3
            local part = Instance_new("Part")
            part.Name = "GenzAirPlatform"
            part.Size = Vector3_new(10, thickness, 10)
            part.Transparency = 1
            part.CanCollide = true
            part.Anchored = true
            part.Parent = workspace
            connections.AirWalk = RunService.PostSimulation:Connect(function()
                local r = getRoot()
                if not State.AirWalk or not r then
                    part:Destroy()
                    if connections.AirWalk then connections.AirWalk:Disconnect() end
                    return
                end
                part.CFrame = CFrame.new(r.Position.X, platformY - (thickness/2), r.Position.Z)
            end)
        end
    end,
})

HomeTab:CreateButton({
    Name = "Reset Nhân Vật",
    Callback = function()
        resetCharacter()
    end,
})

-- [ COMBAT TAB CONTENT ]
CombatTab:CreateSection("--- Bảo Vệ & Do Thám ---")

local ESPToggle = CombatTab:CreateToggle({
    Name = "ESP Người chơi",
    CurrentValue = true,
    Flag = "RealBodyESP",
    Callback = function(Value)
        State.RealBodyESP = Value
    end,
})

local AntiSlapToggle = CombatTab:CreateToggle({
    Name = "Chống Tát (Anti-Slap)",
    CurrentValue = true,
    Flag = "AntiSlap",
    Callback = function(Value)
        State.AntiSlap = Value
        if Value then
            local root = getRoot()
            if root then State.OriginalPos = root.CFrame end
        end
    end,
})

CombatTab:CreateSection("---Mở rộng vùng tát---")

local ReachSlider = CombatTab:CreateSlider({
    Name = "Tầm Tát (Reach)",
    Range = {0, 500},
    Increment = 1,
    CurrentValue = 15,
    Flag = "SlapReach",
    Callback = function(v)
        if not State.MaxSlapActive then
            State.SlapReach = v
        end
    end,
})

CombatTab:CreateToggle({
    Name = "Max Tám Tát (Slap All)",
    CurrentValue = false,
    Flag = "MaxSlapActive",
    Callback = function(Value)
        State.MaxSlapActive = Value
        if Value then
            State.SlapReach = 1e36
            Rayfield:Notify({
                Title = "Slap All",
                Content = "Đã kích hoạt Slap All",
                Duration = 3
            })
        else
            State.SlapReach = Rayfield.Flags.SlapReach.CurrentValue
            Rayfield:Notify({
                Title = "Slap All",
                Content = "Đã đưa về mức bình thường.",
                Duration = 3
            })
        end
    end,
})

-- [ SETTING TAB CONTENT ]
SettingTab:CreateSection("---InfJump---")

local InfJumpType2Toggle = SettingTab:CreateToggle({
    Name = "Đổi kiểu InfJump giữ",
    CurrentValue = false,
    Flag = "InfJumpType2",
    Callback = function(Value) State.InfJumpType2 = Value end,
})

SettingTab:CreateSection("--- Quản Lý Script ---")

SettingTab:CreateButton({
    Name = "Lưu Cài Đặt (Save Config)",
    Callback = function()
        local success, err = pcall(function()
            if Rayfield and Rayfield.SaveConfiguration then
                Rayfield:SaveConfiguration()
            elseif Window and Window.SaveConfiguration then
                Window:SaveConfiguration()
            else
                local flags = {}
                for k, v in pairs(Rayfield.Flags) do
                    flags[k] = v.CurrentValue
                end
                writefile(folderName .. "/KaiserSlapData.json", HttpService:JSONEncode(flags))
            end
        end)

        if success then
            Rayfield:Notify({ Title = "Success", Content = "Đã lưu cài đặt!", Duration = 3 })
        else
            Rayfield:Notify({ Title = "Error", Content = "Lỗi lưu: " .. tostring(err), Duration = 5 })
        end
    end,
})

SettingTab:CreateButton({
    Name = "Đặt Lại Cài Đặt (Reset Settings)",
    Callback = function()
        pcall(function()
            FlyToggle:Set(DefaultState.Flying)
            InfJumpToggle:Set(DefaultState.InfJump)
            JumpPowerSlider:Set(DefaultState.InfJumpPower)
            FlySpeedSlider:Set(DefaultState.FlySpeed)
            WalkSpeedSlider:Set(DefaultState.WalkSpeed)
            NoclipToggle:Set(DefaultState.Noclip)
            AirWalkToggle:Set(DefaultState.AirWalk)
            ESPToggle:Set(DefaultState.RealBodyESP)
            AntiSlapToggle:Set(DefaultState.AntiSlap)
            ReachSlider:Set(DefaultState.SlapReach)
            InfJumpType2Toggle:Set(DefaultState.InfJumpType2)
        end)
        Rayfield:Notify({ Title = "Reset", Content = "Đã về mặc định!", Duration = 3 })
    end,
})

SettingTab:CreateButton({
    Name = "Tiêu Hủy Script (Destroy Script)",
    Callback = function()
        -- [ RESET STATE ]
        State.Flying = false
        State.InfJump = false
        State.Noclip = false
        State.AntiSlap = false
        State.AirWalk = false
        State.SlapReach = 0
        State.WalkSpeed = 16
        State.RealBodyESP = false
        State.MaxSlapActive = false

        -- [ RESET CHARACTER ]
        resetCharacter()

        -- [ CLEAN ASSETS ]
        local platform = workspace:FindFirstChild("GenzAirPlatform")
        if platform then platform:Destroy() end

        -- [ DISCONNECT ALL ]
        for _, conn in pairs(connections) do
            if conn then conn:Disconnect() end
        end

        -- [ DESTROY UI ]
        Rayfield:Destroy()
    end,
})

SettingTab:CreateSection("Comming Soon...")

-- [ GLOBAL LOOP ]
connections.SpeedLoop = RunService.RenderStepped:Connect(function()
    local hum = getHum()
    if hum and hum.WalkSpeed ~= State.WalkSpeed then
        hum.WalkSpeed = State.WalkSpeed
    end
end)

connections.Heartbeat = RunService.Heartbeat:Connect(function()
    local char = getChar()
    local hum = getHum()
    local root = getRoot()
    if hum then
        if State.InfJump then
            hum.UseJumpPower = true
            hum.JumpPower = State.InfJumpPower or 50
        end
        if State.IsFallingAfterFly and hum.FloorMaterial ~= Enum.Material.Air then
            State.IsFallingAfterFly = false
        end
        if State.InfJump and State.InfJumpType2 and keys.Space then
            hum:ChangeState(Enum.HumanoidStateType.Jumping)
        end
    end
    if char then
        local tool = char:FindFirstChildOfClass("Tool")
        if tool then
            local handle = tool:FindFirstChild("Handle")
            if handle and handle:IsA("BasePart") and State.SlapReach > 0 then
                handle.Size = Vector3_new(State.SlapReach, State.SlapReach, State.SlapReach)
                handle.Massless = true
            end
        end
    end
    if State.AntiSlap and root and hum then
        local velocity = root.AssemblyLinearVelocity
        local speed = velocity.Magnitude
        local isInputMoving = keys.W or keys.S or keys.A or keys.D
        local isFalling = hum.FloorMaterial == Enum.Material.Air
        local shouldPauseAntiSlap = (speed > 16.5 and isInputMoving) or State.Flying or (State.InfJump and isFalling) or (State.IsFallingAfterFly)
        if shouldPauseAntiSlap then
            State.OriginalPos = root.CFrame
        else
            if speed > 55 then
                root.AssemblyLinearVelocity = Vector3_zero
                root.AssemblyAngularVelocity = Vector3_zero
                if State.OriginalPos then
                    root.CFrame = State.OriginalPos
                end
            else
                State.OriginalPos = root.CFrame
            end
        end
    end
end)

task_spawn(function()
    local r = getRoot()
    if r then State.OriginalPos = r.CFrame end
end)

-- [ LOAD CONFIG ]
task_spawn(function()
    pcall(function()
        if Rayfield and Rayfield.LoadConfiguration then
            Rayfield:LoadConfiguration()
        elseif Window and Window.LoadConfiguration then
            Window:LoadConfiguration()
        end
    end)
end)

Rayfield:Notify({ Title = "SlapTower Script running...", Content = "© Copyright kaiserdevondo. Ổn định tốt ở game INSANE Troll Slap Tower 😈.", Duration = 4 })
