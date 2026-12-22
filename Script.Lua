if not game:IsLoaded() then game.Loaded:Wait() end
task.wait(0.3)
do   -- KEY SYSTEM: the full script below only loads after a valid key (1 hour per key, counted by the device clock, works offline)
    local HttpService = game:GetService("HttpService")
    local Players = game:GetService("Players")
    local FILE, DURATION, SECRET = "FlurrysHub_key.json", 3600, "flurry~gate~7Hq2"
    local SERVER_URL = ""   -- paste your deployed Apps Script /exec URL here to make keys single-use across devices (see setup notes); left blank = old per-device-only check
    local KEYS = {   -- only the scrambled form of each key is stored here, not the key itself
        ["32eb85da2157e56d"] = true, ["ae0bcf63859e0c51"] = true, ["7d6ba8aa42763408"] = true,
        ["62cdcf868dc8e679"] = true, ["1c9d96a90ba8ac8b"] = true,
    }
    local LIFETIME = {["87f1ddca45444c26"] = true, ["f44d714f2fc5fff1"] = true}   -- 2 keys that never expire
    for kh in pairs(LIFETIME) do KEYS[kh] = true end
    local function hash(s)
        local a, b = 7, 11
        for i = 1, #s do
            local c = s:byte(i)
            a = (a * 131 + c) % 4294967291
            b = (b * 257 + c) % 4294967279
        end
        return string.format("%08x%08x", a, b)
    end
    local dev = "nodev"
    pcall(function() dev = game:GetService("RbxAnalyticsService"):GetClientId() end)   -- identifies this device
    if dev == "nodev" then pcall(function() dev = gethwid() end) end
    dev = hash(tostring(dev) .. "|dev")

    -- best-effort POST to the Apps Script endpoint; tries every request function an executor might expose
    local function postJSON(url, tbl)
        local body = HttpService:JSONEncode(tbl)
        local opts = {Url = url, Method = "POST", Headers = {["Content-Type"] = "application/json"}, Body = body}
        for _, fn in ipairs({request, http_request, syn and syn.request}) do
            if typeof(fn) == "function" then
                local ok, res = pcall(fn, opts)
                if ok and res and (res.Body or res.body) then return true, res.Body or res.body end
            end
        end
        local ok, res = pcall(function() return HttpService:RequestAsync(opts) end)
        if ok and res and res.Body then return true, res.Body end
        return false, nil
    end
    -- asks the server whether this key is free, and claims it for this device if so. true/false/nil (nil = could not reach the server)
    local function claimOnServer(kh)
        if SERVER_URL == "" then return nil end
        local ok, body = postJSON(SERVER_URL, {key = kh, dev = dev})
        if not ok or not body then return nil end
        local ok2, resp = pcall(function() return HttpService:JSONDecode(body) end)
        if not ok2 or type(resp) ~= "table" then return nil end
        return resp
    end

    local data   -- {key = hash of the active key, start = when it was first used, last = latest time seen, used = {hash = true}}
    local function sigOf(d)
        local u = {}
        for k in pairs(d.used or {}) do u[#u + 1] = k end
        table.sort(u)
        return hash(table.concat({dev, tostring(d.key), tostring(d.start), tostring(d.last), table.concat(u, ","), SECRET}, "|"))
    end
    local function save()
        if not writefile or not data then return end
        data.sig = sigOf(data)
        pcall(function() writefile(FILE, HttpService:JSONEncode({dev = dev, key = data.key, start = data.start, last = data.last, used = data.used, sig = data.sig})) end)
    end
    local function load()
        if not (isfile and readfile) then return end
        local ok, d = pcall(function() return isfile(FILE) and HttpService:JSONDecode(readfile(FILE)) end)
        if not ok or type(d) ~= "table" or d.dev ~= dev or type(d.used) ~= "table" then return end   -- other device / damaged
        if d.sig ~= sigOf(d) then return end   -- edited by hand
        data = d
    end
    load()
    data = data or {used = {}}

    local clockBack = false
    local function remaining()
        if not (data.key and data.start) then return 0 end
        local now = os.time()
        if LIFETIME[data.key] then return math.huge end   -- lifetime key: never expires, clock changes do not matter
        if data.last and now < data.last - 120 then clockBack = true return 0 end   -- the clock was turned back: no time
        if now > (data.last or 0) then data.last = now end
        return data.start + DURATION - now
    end
    local function fmt(t)
        if t == math.huge then return "Lifetime" end
        t = math.max(0, math.floor(t))
        return string.format("%d:%02d:%02d", t // 3600, (t % 3600) // 60, t % 60)
    end

    local function watch()   -- while the script runs: keep the clock saved and shut it down when the hour is over
        task.spawn(function()
            while true do
                task.wait(2)
                local r = remaining()
                if r <= 0 then
                    pcall(function() local env = (getgenv and getgenv()) or _G if env.FlurrysHubUnload then env.FlurrysHubUnload() end end)
                    local g = Instance.new("ScreenGui") g.Name = "FlurryKeyExpired" g.ResetOnSpawn = false
                    pcall(function() g.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
                    if not g.Parent then g.Parent = Players.LocalPlayer:WaitForChild("PlayerGui") end
                    local l = Instance.new("TextLabel", g)
                    l.Size, l.Position, l.AnchorPoint = UDim2.fromOffset(280, 44), UDim2.new(0.5, 0, 0, 20), Vector2.new(0.5, 0)
                    l.BackgroundColor3, l.TextColor3, l.Font, l.TextSize = Color3.fromRGB(27, 21, 48), Color3.fromRGB(255, 120, 120), Enum.Font.GothamBold, 14
                    l.Text = "Key expired - run the script again with a new key"
                    l.TextWrapped = true
                    Instance.new("UICorner", l).CornerRadius = UDim.new(0, 10)
                    task.delay(8, function() g:Destroy() end)
                    save()
                    return
                end
                if math.floor(os.clock()) % 10 < 2 then save() end
            end
        end)
    end

    pcall(function() local env = (getgenv and getgenv()) or _G env.FlurryKeyLeft = function() return remaining() end end)   -- the Misc tab shows this
    if remaining() > 0 then save() watch() else
        local why = clockBack and "Your device clock was turned back." or (data.key and "Your key has expired. Enter a new one." or "Enter your key to continue.")
        local gui = Instance.new("ScreenGui")
        gui.Name, gui.ResetOnSpawn, gui.DisplayOrder, gui.IgnoreGuiInset = "FlurryKey", false, 1000, true
        pcall(function() gui.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
        if not gui.Parent then gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui") end
        local BG, ACC, TXT = Color3.fromRGB(27, 21, 48), Color3.fromRGB(255, 82, 100), Color3.fromRGB(245, 240, 255)
        local panel = Instance.new("Frame", gui)
        panel.Size, panel.Position, panel.AnchorPoint = UDim2.fromOffset(310, 214), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5)
        panel.BackgroundColor3, panel.BorderSizePixel = BG, 0
        Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 16)
        local st = Instance.new("UIStroke", panel) st.Color, st.Thickness = ACC, 2
        local function label(text, y, h, size, color, font)
            local l = Instance.new("TextLabel", panel)
            l.BackgroundTransparency, l.Position, l.Size = 1, UDim2.fromOffset(12, y), UDim2.new(1, -24, 0, h)
            l.Text, l.TextSize, l.TextColor3, l.Font, l.TextWrapped = text, size, color or TXT, font or Enum.Font.GothamBold, true
            return l
        end
        label("Flurry's Hub", 10, 28, 22)
        local msg = label(why, 40, 36, 13, Color3.fromRGB(200, 190, 230), Enum.Font.GothamMedium)
        local box = Instance.new("TextBox", panel)
        box.Size, box.Position = UDim2.new(1, -24, 0, 40), UDim2.fromOffset(12, 82)
        box.BackgroundColor3, box.TextColor3, box.PlaceholderColor3 = Color3.fromRGB(42, 33, 72), TXT, Color3.fromRGB(150, 140, 185)
        box.PlaceholderText, box.Text, box.ClearTextOnFocus, box.TextSize, box.Font = "20 digit key", "", false, 18, Enum.Font.GothamBold
        Instance.new("UICorner", box).CornerRadius = UDim.new(0, 10)
        local btn = Instance.new("TextButton", panel)
        btn.Size, btn.Position = UDim2.new(1, -24, 0, 44), UDim2.fromOffset(12, 132)
        btn.BackgroundColor3, btn.TextColor3, btn.Text, btn.TextSize, btn.Font, btn.AutoButtonColor = ACC, Color3.fromRGB(255, 255, 255), "Check Key", 17, Enum.Font.GothamBold, true
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 12)
        label("Each key lasts 1 hour from the first time you use it.", 182, 24, 11, Color3.fromRGB(150, 140, 185), Enum.Font.Gotham)
        local ok, busy = false, false
        local function submit()
            if busy or ok then return end
            local typed = box.Text:gsub("%D", "")
            if #typed ~= 20 then msg.Text, msg.TextColor3 = "The key has 20 digits.", Color3.fromRGB(255, 130, 130) return end
            local kh = hash(typed)
            if not KEYS[kh] then msg.Text, msg.TextColor3 = "Wrong key.", Color3.fromRGB(255, 130, 130) return end
            if data.used[kh] and data.key ~= kh then msg.Text, msg.TextColor3 = "This key was already used on this device.", Color3.fromRGB(255, 130, 130) return end
            if data.key ~= kh then   -- first time this key is entered on this device
                if SERVER_URL ~= "" then
                    busy = true
                    msg.Text, msg.TextColor3 = "Checking key...", Color3.fromRGB(255, 215, 90)
                    local resp = claimOnServer(kh)
                    busy = false
                    if resp == nil then
                        msg.Text, msg.TextColor3 = "Could not reach the key server. Check your connection and try again.", Color3.fromRGB(255, 130, 130)
                        return   -- fails CLOSED: with a server configured, a key is never accepted without checking in with it
                    elseif not resp.ok then
                        msg.Text, msg.TextColor3 = (resp.reason == "used") and "This key is already in use on another device." or "That key could not be verified.", Color3.fromRGB(255, 130, 130)
                        return
                    end
                    data.key, data.start, data.last = kh, tonumber(resp.start) or os.time(), os.time()   -- the server's claim time, not this device's clock
                else
                    data.key, data.start, data.last = kh, os.time(), os.time()   -- no server configured: old per-device-only check
                end
                data.used[kh] = true
                clockBack = false
                save()
            end
            local r = remaining()
            if r <= 0 then msg.Text, msg.TextColor3 = clockBack and "Your device clock was turned back." or "This key has expired.", Color3.fromRGB(255, 130, 130) return end
            ok = true
            msg.Text, msg.TextColor3 = "Unlocked - " .. fmt(r) .. " left", Color3.fromRGB(110, 235, 150)
            save()
        end
        btn.Activated:Connect(submit)
        box.FocusLost:Connect(function(enter) if enter then submit() end end)
        repeat task.wait(0.1) until ok or not gui.Parent
        task.wait(1.2)
        gui:Destroy()
        if not ok then return end
        watch()
    end
end
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")
local VirtualUser = game:GetService("VirtualUser")
local PathfindingService = game:GetService("PathfindingService")
local Workspace = game:GetService("Workspace")
local LP = Players.LocalPlayer
do   -- running the script again replaces the old copy instead of stacking a second one on top of it
    local ok, env = pcall(function() return (getgenv and getgenv()) or _G end)
    if ok and type(env) == "table" and type(env.FlurrysHubUnload) == "function" then
        pcall(env.FlurrysHubUnload)
        env.FlurrysHubUnload = nil
    end
end
local FH = {hd = setmetatable({}, {__mode = "k"})}   -- helper functions live here (keeps top-level locals under the 200 limit)
FH.joinAt, FH.kickGuard = os.clock(), true
-- KICK LOG: writes what was on when a kick happened (to FlurryKickLog.txt) so the cause can be found
function FH.logKick(why)
    pcall(function()
        local on_ = {}
        for k, v in pairs(FH.S or {}) do if v == true then on_[#on_ + 1] = k end end
        table.sort(on_)
        local line = string.format("[%.0fs after join] %s | on: %s | speed=%s carry=%s/%s lag=%s float=%s\n", os.clock() - FH.joinAt, tostring(why),
            table.concat(on_, ","), tostring(FH.S and FH.S.speed), tostring(FH.S and FH.S.carrySpeed), tostring(FH.S and FH.S.carrySpeed2),
            tostring(FH.S and FH.S.lagAmount), tostring(FH.S and FH.S.floatHeight))
        pcall(print, "[Flurry kick log] " .. line)
        if writefile then
            local old = (isfile and isfile("FlurryKickLog.txt") and readfile("FlurryKickLog.txt")) or ""
            writefile("FlurryKickLog.txt", old .. line)
        end
    end)
end
pcall(function()
    game:GetService("GuiService").ErrorMessageChanged:Connect(function()   -- the disconnect / kick message the game shows
        local m = game:GetService("GuiService"):GetErrorMessage()
        if m and m ~= "" then FH.logKick("DISCONNECT: " .. m) end
    end)
end)
-- KICK GUARD: installed before anything else so nothing can kick you in the first seconds after joining
pcall(function()
    if not (hookmetamethod and getnamecallmethod) then return end
    local nc = newcclosure or function(f) return f end
    local old
    old = hookmetamethod(game, "__namecall", nc(function(self, ...)
        if FH.kickGuard and ((self == LP) or (self == game)) then
            local m = getnamecallmethod()
            if (m == "Kick" or m == "kick" or m == "Shutdown" or m == "shutdown") and not (checkcaller and checkcaller()) then
                FH.logKick("BLOCKED " .. m .. ": " .. tostring((...)) .. " | " .. tostring(debug.traceback()):sub(1, 300))
                return nil
            end
        end
        return old(self, ...)
    end))
end)
pcall(function()
    if hookfunction and newcclosure then
        local oldKick
        oldKick = hookfunction(LP.Kick, newcclosure(function(self, ...)
            if FH.kickGuard and not (checkcaller and checkcaller()) then FH.logKick("BLOCKED Kick: " .. tostring((...))) return nil end
            return oldKick(self, ...)
        end))
    end
end)
local KEYWORDS = {"steal", "grab", "collect", "pick", "take"}
local HOME_RADIUS = 70
local STEAL_RANGE = 14
local BASE_SLOW_RANGE, BASE_SLOW_SPEED = 33, 12
local parentGui
do
    local ok, res = pcall(function() return gethui and gethui() end)
    if ok and res then parentGui = res end
    if not parentGui then
        local ok2, cg = pcall(function()
            local c = game:GetService("CoreGui")
            local _ = c.Name   -- touching it errors if access is blocked
            return c
        end)
        if ok2 and cg then parentGui = cg end
    end
    if not parentGui then parentGui = LP:WaitForChild("PlayerGui") end
end
for _, g in ipairs({parentGui, LP:FindFirstChildOfClass("PlayerGui")}) do
    if g and g:FindFirstChild("FlurrysHub") then g.FlurrysHub:Destroy() end
end
local S = {
    speedOn = false, speed = 60, carryOn = true, stealForce = false, carryBypass = false, carrySpeed = 31, carrySpeed2 = 40, carryRamp = 18, carryDelay = 0,   -- speed right after a pickup, then the faster speed once you have moved carryRamp studs
    jumpOn = false, jump = 80,
    infJump = false,
    anchor = false, antiRagdoll = false,
    interactPotion = true,   -- use the Giant Potion when Auto Interact picks something up
    esp = false, brainrotEsp = false,
    fullbright = false, noFog = false,
    fovOn = false, fov = 90,
    antiAfk = false,
    autoSell = false,
    bypass = false,
    antiDie = true,   -- on from the start so you stop dying for no reason (turn it off in Main if you want)
    boost1 = false,
    autoPotion = false, potionCooldown = 30,
    capeOnSpeed = true,   -- equip the Laser Cape while Speed is on
    autoTinySelf = false, autoRagdollSelf = false,   -- only fire when you interact with another player's brainrot
    tinyAfterPotion = true,   -- press the 'Tiny' button of YOUR admin panel (game pass) after a Giant Potion
    lagOnPickup = true,   -- turn the Packet Lagger on automatically when a brainrot is picked up (off again after you deliver it)
    flyItems = true,   -- flyable items (carpet / jetpack / glider...) keep working: speed + Anti Ragdoll step aside while one is equipped
    noAnim = false, noAnimSelf = true,   -- No Animations: stops every animation on everything and everyone (also you when noAnimSelf)
    baseTimerEsp = false,   -- countdown ESP over every base's unlock timer
    brSecretOnly = false,   -- Brainrot ESP: only show Secret and up (off = every brainrot)
    baseSlow = false,   -- Slow Down Near Base: on/off setting (switches on by itself while you carry a brainrot, then goes back)
    slowSpeed = BASE_SLOW_SPEED, slowSide = 0, -- slowOut / slowSide: extra studs on the three open sides   -- Slow Down speed (studs/s) and distance (studs from your base) - editable in the Main tab
    slowFacing = 0,   -- sideways width of the zone, and a manual rotation (degrees) to correct which way it faces
    slowZone = true,   -- draw the slow down area (hitbox) around your base
    uiScale = 1, lastTab = "Main",   -- menu size (Misc tab) and the tab that was open last time
    camNoclip = false,   -- camera passes through walls / objects instead of getting pushed in
    float = false, floatHeight = 10,   -- invisible floor under you that lifts you floatHeight studs above where you switched it on
    lagOn = false, lagAmount = 0.3,   -- moderate lag: very heavy lag gets you disconnected
    lagPulse = false, lagOnTime = 0.3, lagOffTime = 0.2,   -- bursts with real breaks in between
    macroLoop = false, macroRelative = false,
    autoLoad = true,
    autoReturn = false,
    promptScale = 1.6,   -- size of the interaction buttons (1 = normal)
    nearRange = 12, grabHold = 1.2, grabNear = false, extraReach = true, reachDist = 14, grab2 = true, mobileGrab = game:GetService("UserInputService").TouchEnabled, nearInteract = true, stealTween = true, brTop3 = true, interactRange = 8, holdLoop = true,   -- nearRange was missing: it crashed the auto grab + main loop every frame
    reachOn = false, reachStuds = 15,   -- use interaction buttons through walls, from 1-30 studs
}
FH.S = S
local CONFIG_FILE = "FlurrysHub_config.json"
local function saveConfig()
    if not writefile then return false end
    local snap = {}
    for k, v in pairs(S) do snap[k] = v end
    local a = FH.autoLag   -- the temporary pickup lag values are never written to the config
    if a then snap.lagOn = a.lagOn end
    if FH.autoSlow then snap.baseSlow = FH.autoSlow.prev end   -- the temporary carry-on value is never written to the config
    if FH.walkOff then snap.speedOn = FH.walkOff.speedOn end   -- Walk Speed is only switched off temporarily while carrying
    return (pcall(function() writefile(CONFIG_FILE, HttpService:JSONEncode(snap)) end))
end
local function loadConfig(force)
    if not (isfile and readfile and isfile(CONFIG_FILE)) then return false end
    local ok, data = pcall(function() return HttpService:JSONDecode(readfile(CONFIG_FILE)) end)
    if not ok or type(data) ~= "table" then return false end
    if not force and data.autoLoad == false then return false end
    for k, v in pairs(data) do
        if S[k] ~= nil and type(S[k]) == type(v) then S[k] = v end
    end
    S.autoPotion, S.tinyAfterPotion, S.autoReturn = false, false, false
    S.brSecretOnly, S.baseTimerEsp, S.noAnim, S.fullbright, S.noFog, S.fovOn = false, false, false, false, false, false
    S.reachOn, S.stealForce, S.capeOnSpeed, S.flyItems, S.interactPotion, S.slowZone = false, false, true, false, true, true
    S.potionCooldown = 1.5   -- only stops it double-using in the same moment
    return true
end
S.tinyAfterPotion, S.potionCooldown = false, 1.5
S.reachOn, S.stealForce, S.capeOnSpeed, S.flyItems, S.interactPotion, S.slowZone = false, false, true, false, true, true
local loadedConfig = loadConfig(false)
-- Safety caps (old saved configs too): very high carry speed and very heavy lag are what get you kicked after a pickup
S.boost1 = true
S.reachDist = math.clamp(tonumber(S.reachDist) or 14, 5, 22)   -- the server checks how far away you steal from: past about 22 studs it kicks (old saved configs too)
S.nearRange = math.clamp(tonumber(S.nearRange) or 12, 1, 15)
S.lagOnPickup, S.lagOn, S.lagPulse = false, false, false   -- lag switching on by itself at a pickup is a top kick trigger: it stays off until you turn Packet Lagger on yourself
S.carrySpeed = math.min(tonumber(S.carrySpeed) or 31, 55)
S.carrySpeed2 = math.min(tonumber(S.carrySpeed2) or 40, 55)
S.lagAmount = math.clamp(tonumber(S.lagAmount) or 0.3, 0.05, 0.5)
S.lagOffTime = math.max(tonumber(S.lagOffTime) or 0.2, 0.2)
S.antiDie = true
S.nearInteract, S.autoTinySelf, S.autoRagdollSelf, S.lagOnPickup = false, false, false, false   -- Auto Grab / Auto Tiny / Auto Ragdoll / Auto Lag are removed: they never run
S.stealTween = false   -- Tween Steal Speed is gone: stealing uses your regular speed settings again
S.nearRange = math.clamp(tonumber(S.nearRange) or 12, 10, 15)   -- auto grab range is always 10-15 studs   -- nothing is forced on: every setting starts exactly as your saved config left it, or off if nothing was saved
S.antiRagdoll = true   -- starts on every time; the Main tab switch can still turn it off
S.anchor = false   -- the one exception: never start frozen, even if a saved config was captured while Anchor was on
local conns = {}
function FH.autoGrabChanged(v)
    if not v then
        if FH.ag and FH.ag.release then FH.ag.release() end
        pcall(function() FH.interactRelease(0) end)
        FH.apCharged, FH.apLoopOn, FH.approach = false, false, nil
    end
    if FH.applyReach then FH.applyReach() end
end
local function on(signal, fn) local c = signal:Connect(fn) table.insert(conns, c) return c end
local BG = Color3.fromRGB(14, 10, 24)   -- deep purple-black
local PANEL = Color3.fromRGB(23, 17, 38)
local ROW = Color3.fromRGB(32, 24, 52)
local ROW_HOVER = Color3.fromRGB(45, 34, 72)
local OFF = Color3.fromRGB(60, 48, 90)
local STROKE = Color3.fromRGB(56, 44, 88)
local A1, A2 = Color3.fromRGB(176, 124, 255), Color3.fromRGB(112, 72, 204)   -- lilac -> violet
local VIOLET = Color3.fromRGB(144, 98, 232)
local MUTED = Color3.fromRGB(164, 152, 196)
local WHITE = Color3.new(1, 1, 1)
local function make(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props) do o[k] = v end
    o.Parent = parent
    return o
end
local function tween(o, t, props)
    TweenService:Create(o, TweenInfo.new(t * 0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end
local function corner(o, r) return make("UICorner", {CornerRadius = UDim.new(0, r or 8)}, o) end
local function accentGradient(o, rot)
    return make("UIGradient", {
        Color = ColorSequence.new({ColorSequenceKeypoint.new(0, A1), ColorSequenceKeypoint.new(0.5, VIOLET), ColorSequenceKeypoint.new(1, A2)}),
        Rotation = rot or 0,
    }, o)
end
local ICON_FILE = "flurry_icon.png"
local ICON
pcall(function()
    if getcustomasset and isfile and isfile(ICON_FILE) then ICON = getcustomasset(ICON_FILE) end
end)
function FH.oreoIcon(parent, size, pos)
    local root = make("Frame", {
        Size = UDim2.fromOffset(size, size), Position = pos, BackgroundColor3 = Color3.fromRGB(34, 52, 112),
        BorderSizePixel = 0, ClipsDescendants = true,
    }, parent)
    local function box(x, y, w, h, color, radius, rot, z)
        local f = make("Frame", {
            Position = UDim2.fromScale(x, y), Size = UDim2.fromScale(w, h), BackgroundColor3 = color,
            BorderSizePixel = 0, Rotation = rot or 0, ZIndex = z or 1,
        }, root)
        make("UICorner", {CornerRadius = UDim.new(radius or 0, 0)}, f)
        return f
    end
    local CREAM, OREO, CLEAR = Color3.fromRGB(250, 246, 236), Color3.fromRGB(28, 22, 22), Color3.fromRGB(226, 232, 245)
    box(0.60, 0.04, 0.09, 0.50, Color3.fromRGB(255, 205, 60), 0.5, 28, 1)      -- spoon handle
    box(0.60, 0.00, 0.17, 0.16, Color3.fromRGB(255, 205, 60), 0.5, 28, 1)      -- spoon head
    box(0.26, 0.50, 0.48, 0.38, CLEAR, 0.18, 0, 2)                              -- cup
    box(0.30, 0.86, 0.40, 0.07, Color3.fromRGB(190, 70, 70), 0.5, 0, 2)        -- cup base
    box(0.20, 0.34, 0.60, 0.26, CREAM, 0.5, 0, 3)                               -- swirl bottom
    box(0.27, 0.20, 0.46, 0.24, CREAM, 0.5, 0, 3)                               -- swirl middle
    box(0.38, 0.08, 0.24, 0.20, CREAM, 0.5, 0, 3)                               -- swirl top
    box(0.43, 0.04, 0.12, 0.10, CREAM, 0.5, 0, 3)                               -- swirl tip
    box(0.24, 0.40, 0.13, 0.11, OREO, 0.25, -18, 4)
    box(0.44, 0.31, 0.15, 0.12, OREO, 0.25, 14, 4)
    box(0.60, 0.42, 0.12, 0.10, OREO, 0.25, 32, 4)
    box(0.34, 0.20, 0.10, 0.09, OREO, 0.25, 40, 4)
    box(0.52, 0.17, 0.09, 0.08, OREO, 0.25, -25, 4)
    box(0.40, 0.52, 0.10, 0.09, OREO, 0.25, 10, 4)
    local cookie = box(0.20, 0.26, 0.17, 0.17, OREO, 0.5, -20, 5)               -- big Oreo chunk with a cream stripe
    box(0.10, 0.44, 0.80, 0.12, CREAM, 0.5, 0, 6).Parent = cookie
    return root
end
local function makeIcon(parent, size, pos)
    local o
    if ICON then   -- your own flurry_icon.png still wins if you put one in the workspace folder
        o = make("ImageLabel", {
            Size = UDim2.fromOffset(size, size), Position = pos, BackgroundTransparency = 1,
            Image = ICON, ScaleType = Enum.ScaleType.Crop,
        }, parent)
    else
        o = FH.oreoIcon(parent, size, pos)
    end
    corner(o, size / 2)
    return o
end
local gui = make("ScreenGui", {
    Name = "FlurrysHub", ResetOnSpawn = false, IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, parentGui)
local vp = (Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize) or Vector2.new(800, 400)
FH.touch = UIS.TouchEnabled and not UIS.KeyboardEnabled   -- phone / tablet
local W, H = math.min(460, vp.X - 20), math.min(300, vp.Y - 20)
local main = make("Frame", {
    Size = UDim2.fromOffset(W, H), Position = UDim2.new(0.5, -W / 2, 0.5, -H / 2),
    BackgroundColor3 = BG, BorderSizePixel = 0, ClipsDescendants = true,   -- so the sidebar/content's square corners don't poke out past the window's rounded ones
}, gui)
corner(main, 16)
local stroke = make("UIStroke", {Thickness = 1, Color = STROKE}, main)
local strokeGrad = accentGradient(stroke, 0)
strokeGrad.Enabled = false
local scale = make("UIScale", {Scale = 1}, main)
local glowRing = make("Frame", {Size = UDim2.new(1, 8, 1, 8), Position = UDim2.fromOffset(-4, -4), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 0}, main)
corner(glowRing, 16)
local glowStroke = make("UIStroke", {Thickness = 7, Color = WHITE, Transparency = 0.82, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, glowRing)
local glowGrad = accentGradient(glowStroke, 0)
glowRing.Visible = false
local tint = make("Frame", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 0.93, BorderSizePixel = 0, ZIndex = 0}, main)
corner(tint, 12)
local tintGrad = accentGradient(tint, 90)
tint.Visible = false
local top = make("Frame", {Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = PANEL, BorderSizePixel = 0}, main)
corner(top, 12)
make("Frame", {Size = UDim2.new(1, 0, 0, 12), Position = UDim2.new(0, 0, 1, -12), BackgroundColor3 = PANEL, BorderSizePixel = 0}, top)
local titleGrad
local titleLbl = make("TextLabel", {
    Size = UDim2.new(1, -130, 1, 0), Position = UDim2.fromOffset(44, 0), BackgroundTransparency = 1,
    Text = "FLURRY'S HUB", TextColor3 = WHITE, Font = Enum.Font.GothamBlack, TextSize = 15,
    TextXAlignment = Enum.TextXAlignment.Left,
}, top)
titleGrad = accentGradient(titleLbl, 0)
titleGrad.Enabled = false
makeIcon(top, 26, UDim2.fromOffset(10, 5))
local topLine = make("Frame", {Size = UDim2.new(1, 0, 0, 2), Position = UDim2.fromOffset(0, 36), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 3}, main)
local topLineGrad = accentGradient(topLine, 0)
topLine.Visible = false
local function topBtn(text, xOff, hover)
    local b = make("TextButton", {
        Size = UDim2.fromOffset(26, 24), Position = UDim2.new(1, xOff, 0, 6), BackgroundColor3 = ROW,
        Text = text, TextColor3 = WHITE, Font = Enum.Font.GothamBold, TextSize = 14, BorderSizePixel = 0, AutoButtonColor = false,
    }, top)
    corner(b, 6)
    b.MouseEnter:Connect(function() tween(b, 0.12, {BackgroundColor3 = hover or A1}) end)
    b.MouseLeave:Connect(function() tween(b, 0.12, {BackgroundColor3 = ROW}) end)
    return b
end
make("Frame", {Size = UDim2.fromOffset(130, 20), Position = UDim2.fromOffset(0, 36), BackgroundColor3 = PANEL, BorderSizePixel = 0}, main)
make("Frame", {Size = UDim2.new(0, 20, 1, -36), Position = UDim2.fromOffset(110, 36), BackgroundColor3 = PANEL, BorderSizePixel = 0}, main)
local side = make("ScrollingFrame", {   -- scrolls if the window is short, so every tab (Misc too) can always be reached
    Size = UDim2.new(0, 130, 1, -36), Position = UDim2.fromOffset(0, 36), BackgroundColor3 = PANEL, BorderSizePixel = 0,
    ScrollBarThickness = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
}, main)
corner(side, 16)
make("UIListLayout", {Padding = UDim.new(0, 4), HorizontalAlignment = Enum.HorizontalAlignment.Center}, side)
make("UIPadding", {PaddingTop = UDim.new(0, 8)}, side)
make("Frame", {Size = UDim2.new(0, 1, 1, -38), Position = UDim2.fromOffset(130, 38), BackgroundColor3 = STROKE, BorderSizePixel = 0}, main)
local content = make("Frame", {
    Size = UDim2.new(1, -130, 1, -36), Position = UDim2.fromOffset(130, 36), BackgroundTransparency = 1,
}, main)
local pages, tabBtns, tabBars, currentTab = {}, {}, {}, nil
local function selectTab(name)
    currentTab = name
    S.lastTab = name   -- remembered for next time
    for n, pg in pairs(pages) do pg.Visible = (n == name) end
    for n, b in pairs(tabBtns) do
        local sel = (n == name)
        tween(b, 0.15, {BackgroundTransparency = sel and 0 or 1, TextColor3 = sel and WHITE or MUTED})
        if tabBars[n] then tween(tabBars[n], 0.15, {BackgroundTransparency = sel and 0 or 1}) end
    end
end
local function addTab(name, icon)
    local btn = make("TextButton", {
        Size = UDim2.new(1, -12, 0, FH.touch and 40 or 46), BackgroundColor3 = ROW, BackgroundTransparency = 1, Text = name,
        TextColor3 = MUTED, Font = Enum.Font.GothamBold, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Left,
        BorderSizePixel = 0, AutoButtonColor = false,
    }, side)
    corner(btn, 8)
    make("UIPadding", {PaddingLeft = UDim.new(0, 16)}, btn)
    local bar = make("Frame", {
        Size = UDim2.fromOffset(3, 16), Position = UDim2.new(0, -9, 0.5, -8), BackgroundColor3 = WHITE,
        BackgroundTransparency = 1, BorderSizePixel = 0,
    }, btn)
    corner(bar, 2)
    accentGradient(bar, 90)
    tabBars[name] = bar
    btn.MouseEnter:Connect(function() if currentTab ~= name then tween(btn, 0.12, {BackgroundTransparency = 0.6}) end end)
    btn.MouseLeave:Connect(function() if currentTab ~= name then tween(btn, 0.12, {BackgroundTransparency = 1}) end end)
    local page = make("ScrollingFrame", {
        Size = UDim2.new(1, -6, 1, -8), Position = UDim2.fromOffset(3, 4), BackgroundTransparency = 1, BorderSizePixel = 0,
        ScrollBarThickness = 3, ScrollBarImageColor3 = A1, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        Visible = false,
    }, content)
    make("UIListLayout", {Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder}, page)
    make("UIPadding", {PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 8)}, page)
    pages[name], tabBtns[name] = page, btn
    table.insert(FH.tabOrder, name)
    btn.MouseButton1Click:Connect(function() selectTab(name) end)
    return page
end
local toastHolder = make("Frame", {
    Size = UDim2.fromOffset(220, 300), Position = FH.touch and UDim2.new(1, -230, 0, 50) or UDim2.new(1, -230, 1, -310), BackgroundTransparency = 1,   -- on a phone the toasts go to the top so they never cover the jump / steal buttons
}, gui)
make("UIListLayout", {VerticalAlignment = FH.touch and Enum.VerticalAlignment.Top or Enum.VerticalAlignment.Bottom, Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Right}, toastHolder)
local function notify(text)
    local lower = string.lower(text)
    local accent = A1
    if text:find("✓", 1, true) or lower:find("saved", 1, true) or lower:find("loaded", 1, true) then
        accent = Color3.fromRGB(90, 230, 140)
    elseif lower:find("error", 1, true) or lower:find("fail", 1, true) or lower:find("couldn't", 1, true)
        or lower:find("can't", 1, true) or lower:find("not confirmed", 1, true) then
        accent = Color3.fromRGB(255, 100, 100)
    end
    local shown = {}
    for _, c in ipairs(toastHolder:GetChildren()) do if c:IsA("TextLabel") then shown[#shown + 1] = c end end
    if #shown >= 5 then pcall(function() shown[1]:Destroy() end) end
    local t = make("TextLabel", {
        Size = UDim2.fromOffset(0, 30), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = PANEL, BackgroundTransparency = 1,
        Text = "  " .. text .. "  ", TextColor3 = WHITE, TextTransparency = 1, Font = Enum.Font.GothamMedium, TextSize = 12, BorderSizePixel = 0,
    }, toastHolder)
    corner(t, 8)
    local st = make("UIStroke", {Thickness = 1.2, Color = accent, Transparency = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, t)
    tween(t, 0.2, {BackgroundTransparency = 0.1, TextTransparency = 0}) tween(st, 0.2, {Transparency = 0})
    task.delay(1.8, function()
        pcall(function()
            tween(t, 0.25, {BackgroundTransparency = 1, TextTransparency = 1}) tween(st, 0.25, {Transparency = 1})
            task.wait(0.15) t:Destroy()
        end)
    end)
end
local function draggable(handle, target, onTap)
    local dragging, moved, dragStart, startPos = false, false, nil, nil
    handle.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging, moved, dragStart, startPos = true, false, i.Position, target.Position
        end
    end)
    on(UIS.InputChanged, function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            local d = i.Position - dragStart
            if d.Magnitude > 6 then moved = true end
            if moved then
                target.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
            end
        end
    end)
    on(UIS.InputEnded, function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then
            dragging = false
            if not moved and onTap then onTap() end
        end
    end)
end
draggable(top, main)
local bubble = make("TextButton", {
    Size = UDim2.fromOffset(48, 48), Position = UDim2.new(0, 18, 0.75, -24), BackgroundColor3 = PANEL, Text = "",
    TextSize = 24, Visible = true, AutoButtonColor = false, BorderSizePixel = 0,
}, gui)
corner(bubble, 24)
makeIcon(bubble, 44, UDim2.fromOffset(2, 2))
local bubbleGrad = accentGradient(make("UIStroke", {Thickness = 2.5, Color = WHITE, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, bubble), 45)
local bubbleScale = make("UIScale", {Scale = 1}, bubble)
local isOpen = true
local function setOpen(open)
    isOpen = open
    main.Visible = open
    bubble.Visible = true   -- always shown: it is the minimize / open button
    scale.Scale = math.clamp(S.uiScale or 1, 0.6, 1.4)
    bubbleScale.Scale = 1
end
bubble.MouseButton1Click:Connect(function() setOpen(not isOpen) end)   -- tap: open the menu / minimize it
task.spawn(function()
    local GuiService = game:GetService("GuiService")
    while gui.Parent do
        pcall(function()
            local pg = LP:FindFirstChildOfClass("PlayerGui")
            for _, d in ipairs(pg and pg:GetDescendants() or {}) do
                if d:IsA("GuiButton") and d.Visible and not d:IsDescendantOf(gui) and d.AbsoluteSize.X > 10 then
                    local label = d.Name:lower()
                    if d:IsA("TextButton") then label = label .. " " .. d.Text:lower() end
                    if label:find("shop", 1, true) then
                        local sg = d:FindFirstAncestorWhichIsA("ScreenGui")
                        local inset = (sg and not sg.IgnoreGuiInset) and GuiService:GetGuiInset().Y or 0
                        local x = d.AbsolutePosition.X + d.AbsoluteSize.X / 2 - 24
                        local y = d.AbsolutePosition.Y + inset - 52   -- sits right on top of the Shop button
                        bubble.Position = UDim2.fromOffset(math.max(4, x), math.max(4, y))
                        return
                    end
                end
            end
        end)
        task.wait(FH.touch and 4 or 1)   -- phones: scan the game's UI less often (saves battery / frames)
    end
end)
setOpen(false)   -- start minimized (tap the bubble to open the menu)
on(UIS.InputBegan, function(i, processed)
    if not processed and i.KeyCode == Enum.KeyCode.RightShift then gui.Enabled = not gui.Enabled end
end)
local borderAcc = 0
on(RunService.RenderStepped, function(dt)
    borderAcc = borderAcc + dt
    if borderAcc < 1 / 30 then return end   -- ~30 updates a second instead of every frame
    local step = borderAcc
    borderAcc = 0
    strokeGrad.Rotation = (strokeGrad.Rotation + step * 60) % 360
    topLineGrad.Offset = Vector2.new(math.sin(os.clock() * 1.6) * 0.45, 0)
    glowGrad.Rotation = (glowGrad.Rotation - step * 90) % 360
    glowStroke.Transparency = 0.8 + math.sin(os.clock() * 2.2) * 0.1   -- breathing glow
    tintGrad.Rotation = 90 + math.sin(os.clock() * 0.7) * 35            -- slow colour drift
    if titleGrad then titleGrad.Offset = Vector2.new(math.sin(os.clock() * 1.2) * 0.35, 0) end
    bubbleGrad.Rotation = (bubbleGrad.Rotation + step * 80) % 360
    local us = math.clamp(tonumber(S.uiScale) or 1, 0.6, 1.4)   -- Misc > UI Size
    if scale.Scale ~= us then scale.Scale = us end
end)
local renderers = {}   -- refreshed after a config is loaded
local order = 0
local function nextOrder() order = order + 1 return order end
FH.curSec, FH.collapsed, FH.tabOrder, FH.query = {}, {}, {}, ""
function FH.tagRow(page, row, text)
    row:SetAttribute("q", string.lower(text or ""))
    row:SetAttribute("sec", FH.curSec[page] or "")
    return row
end
function FH.filterPage(page)
    local q = string.lower(FH.query or "")
    local col = FH.collapsed[page] or {}
    local kids = page:GetChildren()
    local secHit, any = {}, false
    for _, c in ipairs(kids) do
        local qq = c:GetAttribute("q")
        if qq then
            local hit = (q == "") or (string.find(qq, q, 1, true) ~= nil)
            if hit then secHit[c:GetAttribute("sec")] = true any = true end
            c.Visible = hit and (q ~= "" or not col[c:GetAttribute("sec")])   -- a search opens collapsed sections
        end
    end
    for _, c in ipairs(kids) do
        local sn = c:GetAttribute("isSec")
        if sn then c.Visible = (q == "") or (secHit[sn] == true) end
    end
    return any
end
local function section(page, text)
    FH.curSec[page] = text
    FH.collapsed[page] = FH.collapsed[page] or {}
    local lbl = make("TextButton", {
        Size = UDim2.new(1, -4, 0, 22), BackgroundTransparency = 1, Text = "▼  " .. text:upper(), TextColor3 = A1,
        Font = Enum.Font.GothamBlack, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = nextOrder(),
        AutoButtonColor = false,
    }, page)
    lbl:SetAttribute("isSec", text)
    local line = make("Frame", {Size = UDim2.new(1, 0, 0, 1), Position = UDim2.new(0, 0, 1, -1), BackgroundColor3 = WHITE, BorderSizePixel = 0}, lbl)
    make("UIGradient", {
        Color = ColorSequence.new(A1, A2),
        Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1)}),
    }, line)
    lbl.MouseButton1Click:Connect(function()   -- tap a section title to fold / unfold it
        local col = FH.collapsed[page]
        col[text] = not col[text]
        lbl.Text = (col[text] and "▶  " or "▼  ") .. text:upper()
        FH.filterPage(page)
    end)
end
local function label(page, text)
    return FH.tagRow(page, make("TextLabel", {
        Size = UDim2.new(1, -4, 0, 20), BackgroundTransparency = 1, Text = text, TextColor3 = MUTED, Font = Enum.Font.Gotham,
        TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true, LayoutOrder = nextOrder(),
    }, page), text)
end
local function toggle(page, text, key, cb)
    local row = make("TextButton", {
        Size = UDim2.new(1, -4, 0, 38), BackgroundColor3 = ROW, Text = "", AutoButtonColor = false, BorderSizePixel = 0, LayoutOrder = nextOrder(),
    }, page)
    FH.tagRow(page, row, text)
    corner(row, 10)
    local rowStroke = make("UIStroke", {Thickness = 1, Color = STROKE, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, row)
    row.MouseEnter:Connect(function() tween(row, 0.12, {BackgroundColor3 = ROW_HOVER}) end)
    row.MouseLeave:Connect(function() tween(row, 0.12, {BackgroundColor3 = ROW}) end)
    make("TextLabel", {
        Size = UDim2.new(1, -60, 1, 0), Position = UDim2.fromOffset(10, 0), BackgroundTransparency = 1, Text = text,
        TextColor3 = WHITE, Font = Enum.Font.GothamMedium, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left,
    }, row)
    local pill = make("Frame", {Size = UDim2.fromOffset(38, 20), Position = UDim2.new(1, -48, 0.5, -10), BackgroundColor3 = OFF, BorderSizePixel = 0}, row)
    corner(pill, 10)
    local dot = make("Frame", {Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(2, 2), BackgroundColor3 = WHITE, BorderSizePixel = 0}, pill)
    corner(dot, 8)
    local pillGrad = accentGradient(pill, 0)
    pillGrad.Enabled = false
    local function render()
        pillGrad.Enabled = S[key] and true or false
        tween(pill, 0.15, {BackgroundColor3 = S[key] and WHITE or OFF})
        tween(rowStroke, 0.15, {Color = S[key] and A1 or STROKE})
        tween(dot, 0.15, {Position = S[key] and UDim2.fromOffset(20, 2) or UDim2.fromOffset(2, 2)})
    end
    render()
    table.insert(renderers, render)
    row.MouseButton1Click:Connect(function()
        S[key] = not S[key]
        render()
        if cb then cb(S[key]) end
    end)
end
local function slider(page, text, key, min, max)
    local row = make("Frame", {Size = UDim2.new(1, -4, 0, 38), BackgroundColor3 = ROW, BorderSizePixel = 0, LayoutOrder = nextOrder()}, page)
    FH.tagRow(page, row, text)
    corner(row, 10)
    make("UIStroke", {Thickness = 1, Color = STROKE}, row)
    make("TextLabel", {
        Size = UDim2.new(1, -134, 1, 0), Position = UDim2.fromOffset(10, 0), BackgroundTransparency = 1,
        Text = text, TextColor3 = WHITE, Font = Enum.Font.GothamMedium, TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
    }, row)
    local box = make("TextBox", {
        Size = UDim2.fromOffset(54, 24), Position = UDim2.new(1, -90, 0.5, -12), BackgroundColor3 = OFF, Text = tostring(S[key]),
        TextColor3 = A2, PlaceholderText = tostring(min), ClearTextOnFocus = false, Font = Enum.Font.GothamBold, TextSize = 12,
        BorderSizePixel = 0,
    }, row)
    corner(box, 6)
    local boxStroke = make("UIStroke", {Thickness = 1, Color = STROKE, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, box)
    box.Focused:Connect(function() tween(boxStroke, 0.12, {Color = A1}) end)
    box.FocusLost:Connect(function() tween(boxStroke, 0.12, {Color = STROKE}) end)
    local function render() box.Text = tostring(S[key]) end
    table.insert(renderers, render)
    box.FocusLost:Connect(function()
        local n = tonumber(box.Text)
        if n then S[key] = math.clamp(n, min, max) end
        render()
    end)
    local function stepFor(v)
        local span = max - min
        if span <= 2 then return 0.05 elseif span <= 10 then return 0.5 elseif span <= 60 then return 1 elseif span <= 400 then return 5 end
        return 10 ^ (math.floor(math.log10(math.max(math.abs(v), 0.001))) - 1)
    end
    local function stepper(txt, x, dir)
        local b = make("TextButton", {
            Size = UDim2.fromOffset(24, 24), Position = UDim2.new(1, x, 0.5, -12), BackgroundColor3 = OFF, Text = txt, TextColor3 = WHITE,
            Font = Enum.Font.GothamBold, TextSize = 16, BorderSizePixel = 0, AutoButtonColor = false,
        }, row)
        corner(b, 6)
        local token = 0
        local function bump()
            local cur = tonumber(S[key]) or min
            local st = stepFor(cur)
            S[key] = math.clamp(math.floor((cur + dir * st) / st + 0.5) * st, min, max)
            render()
        end
        b.MouseButton1Down:Connect(function()
            token = token + 1
            local my = token
            tween(b, 0.1, {BackgroundColor3 = A1})
            bump()
            task.delay(0.4, function()
                while token == my and b.Parent do bump() task.wait(0.07) end
            end)
        end)
        local function stop() token = token + 1 tween(b, 0.12, {BackgroundColor3 = OFF}) end
        b.MouseButton1Up:Connect(stop)
        b.MouseLeave:Connect(stop)
    end
    stepper("–", -118, -1)
    stepper("+", -32, 1)
end
local function button(page, text, cb)
    local b = make("TextButton", {
        Size = UDim2.new(1, -4, 0, 36), BackgroundColor3 = ROW, Text = text, TextColor3 = WHITE, Font = Enum.Font.GothamMedium,
        TextSize = 13, BorderSizePixel = 0, AutoButtonColor = false, LayoutOrder = nextOrder(),
    }, page)
    FH.tagRow(page, b, text)
    corner(b, 8)
    accentGradient(make("UIStroke", {Thickness = 1, Color = WHITE, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, b), 0)
    b.MouseEnter:Connect(function() tween(b, 0.12, {BackgroundColor3 = ROW_HOVER}) end)
    b.MouseLeave:Connect(function() tween(b, 0.12, {BackgroundColor3 = ROW}) end)
    b.MouseButton1Click:Connect(function() cb(b) end)
    return b
end
local pMain = addTab("Main", "⚡")
FH.pSteal = addTab("Steal", "🎯")   -- between Main and Visuals (a field, not a local: the script is close to Lua's 200-local limit)
local pVis = addTab("Visuals", "👁")
local pMacro = addTab("Macro", "🎬")
local pMisc = addTab("Misc", "🛠")
selectTab(pages[S.lastTab] and S.lastTab or "Main")
local function getChar()
    local c = LP.Character
    return c, c and c:FindFirstChildOfClass("Humanoid"), c and c:FindFirstChild("HumanoidRootPart")
end
local StarterGui = game:GetService("StarterGui")
local manualDeath = false
local function doManualReset()
    local char, hum = getChar()
    if not (char and hum) or hum.Health <= 0 then return end        -- already dead: an extra click must never hit the next life
    if FH.resetChar == char then return end                          -- this life is already being reset
    if os.clock() - (FH.spawnAt or 0) < 4 then return end            -- a click that was queued for the old life
    if os.clock() - (FH.resetClickAt or -9) < 1 then return end      -- double tap / the same click arriving twice
    FH.resetClickAt = os.clock()
    FH.lastResetAt = os.clock()
    manualDeath = true
    FH.resetChar = char
    pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Dead, true) end)
    pcall(function() hum.Health = 0 end)                             -- one clean kill
    task.delay(0.6, function()                                       -- only if Anti Die somehow kept you alive: second method
        if manualDeath and FH.resetChar == char and LP.Character == char and hum.Parent and hum.Health > 0 then
            pcall(function() hum:ChangeState(Enum.HumanoidStateType.Dead) end)
            pcall(function() char:BreakJoints() end)
        end
    end)
end
local resetEvent = Instance.new("BindableEvent")
on(resetEvent.Event, doManualReset)
function FH.hookGameReset()
    local pg = LP:FindFirstChildOfClass("PlayerGui")
    if not pg then return end
    local function hook(b)
        if not b:IsA("GuiButton") or b:GetAttribute("hubHooked") or b:IsDescendantOf(gui) then return end
        local label = b.Name:lower() .. " " .. (b:IsA("TextButton") and b.Text:lower() or "")
        if not (label:find("reset", 1, true) and not label:find("preset", 1, true)) then return end
        b:SetAttribute("hubHooked", true)
        on(b.Activated, function()
            local char, hum = getChar()
            if not (char and hum) or hum.Health <= 0 then return end
            if os.clock() - (FH.spawnAt or 0) < 4 then return end   -- a click meant for the old life never touches the new one
            FH.lastResetAt = os.clock()
            manualDeath = true   -- Anti Die steps aside so the game's reset can actually kill this life
            FH.resetChar = char
            pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Dead, true) end)
            task.delay(4, function() if FH.resetChar == char and LP.Character == char then manualDeath = false FH.resetChar = nil end end)
        end)
    end
    for _, d in ipairs(pg:GetDescendants()) do hook(d) end
    on(pg.DescendantAdded, hook)
end
task.defer(function() pcall(FH.hookGameReset) end)
task.spawn(function()
    for _ = 1, 20 do   -- CoreGui may not be ready right at load, so retry for a few seconds
        if pcall(function() StarterGui:SetCore("ResetButtonCallback", resetEvent) end) then break end
        task.wait(0.5)
    end
end)
FH.adSafe, FH.adTime = nil, 0
function FH.antiDieTick()
    if os.clock() - math.max(FH.joinAt or 0, FH.charAt or 0) < 6 then return end   -- quiet period right after joining or respawning
    if not S.antiDie or manualDeath then return end
    local char, hum, root = getChar()
    if not (char and hum and root) then return end
    pcall(function()
        hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
        hum.BreakJointsOnDeath = false
        hum.RequiresNeck = false
        if hum.Health > 0 and hum.Health < hum.MaxHealth then hum.Health = hum.MaxHealth end
        if hum:GetState() == Enum.HumanoidStateType.Dead then hum:ChangeState(Enum.HumanoidStateType.GettingUp) end
    end)
    local now = os.clock()
    local v = root.AssemblyLinearVelocity
    if (hum.PlatformStand or hum:GetState() == Enum.HumanoidStateType.Ragdoll or hum:GetState() == Enum.HumanoidStateType.FallingDown) and v.Magnitude > 110 then
        root.AssemblyLinearVelocity = v.Unit * 110
    end
    local size = char:GetExtentsSize().Y
    if FH.adSize and math.abs(size - FH.adSize) > 2 then FH.adResize = now + 1.2 end
    FH.adSize = size
    if hum.FloorMaterial ~= Enum.Material.Air and root.Position.Y > -200 then
        if now - FH.adTime > 0.25 then FH.adSafe, FH.adTime = root.CFrame, now end
    end
    local fh = Workspace.FallenPartsDestroyHeight
    local floorY = (fh > -1e6) and (fh + 120) or -250
    local fell = FH.adSafe and (root.Position.Y < floorY or root.Position.Y < FH.adSafe.Position.Y - 140)
    if fell or (FH.adSafe and now < (FH.adResize or 0) and root.Position.Y < FH.adSafe.Position.Y - 6) then
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
        root.CFrame = FH.adSafe + Vector3.new(0, 4, 0)
    end
end
on(RunService.Heartbeat, function() pcall(FH.antiDieTick) end)
on(RunService.Stepped, function() pcall(FH.antiDieTick) end)
do
    local holder = make("Frame", {
        Size = UDim2.fromOffset(170, 30), Position = UDim2.new(1, -180, 0, 10),
        BackgroundTransparency = 1,
    }, gui)
    make("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6),
        HorizontalAlignment = Enum.HorizontalAlignment.Right}, holder)
    local function topBtn(text, order, fn)
        local b = make("TextButton", {
            Size = UDim2.fromOffset(82, 30), BackgroundColor3 = PANEL, Text = text, TextColor3 = WHITE,
            Font = Enum.Font.GothamMedium, TextSize = 12, AutoButtonColor = false, BorderSizePixel = 0, LayoutOrder = order,
        }, holder)
        corner(b, 8)
        make("UIStroke", {Thickness = 1.2, Color = A1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, b)
        b.MouseEnter:Connect(function() tween(b, 0.12, {BackgroundColor3 = ROW_HOVER}) end)
        b.MouseLeave:Connect(function() tween(b, 0.12, {BackgroundColor3 = PANEL}) end)
        b.MouseButton1Click:Connect(fn)
    end
    topBtn("Reset", 1, function() resetEvent:Fire() end)
    topBtn("Leave", 2, function() LP:Kick("You left the game.") end)
end
local prompts, lastFire = {}, setmetatable({}, {__mode = "k"})
do   -- own scope so these don't use up top-level local slots (Lua allows 200)
local ProximityPromptService = game:GetService("ProximityPromptService")
local PROMPT_SKIP = {"coin", "shop", "fuse", "fusion", "machine"}   -- edit to match your game's names
local bigPrompts = setmetatable({}, {__mode = "k"})
local bigShown = {}
local skipCache = setmetatable({}, {__mode = "k"})
local function skipPrompt(p)
    if skipCache[p] ~= nil then return skipCache[p] end
    local t = (p.ActionText .. " " .. p.ObjectText .. " " .. p.Name):lower()
    local inst, depth = p.Parent, 0
    while inst and inst ~= Workspace and depth < 6 do
        t = t .. " " .. inst.Name:lower()
        inst = inst.Parent
        depth = depth + 1
    end
    local res = false
    for _, w in ipairs(PROMPT_SKIP) do
        if t:find(w, 1, true) then res = true break end
    end
    skipCache[p] = res
    return res
end
FH.skipPrompt = skipPrompt   -- the hub's Auto Interact leaves these prompts alone (coin shop / fuse machine)
function FH.stylePrompt(p) end   -- the script no longer draws its own button over the game's: the game's own interact button is left alone
local function adorneeOf(p)
    local par = p.Parent
    if par and (par:IsA("BasePart") or par:IsA("Attachment")) then return par end
    if par and par:IsA("Model") then return par.PrimaryPart or par:FindFirstChildWhichIsA("BasePart", true) end
end
local function hideBig(p)
    local e = bigShown[p]
    if not e then return end
    bigShown[p] = nil
    for _, c in ipairs(e.conns) do c:Disconnect() end
    e.gui:Destroy()
end
ProximityPromptService.PromptShown:Connect(function(p)
    if bigPrompts[p] ~= true or bigShown[p] then return end
    local adornee = adorneeOf(p)
    if not adornee then p.Style = Enum.ProximityPromptStyle.Default return end
    local sc = math.clamp(S.promptScale or 1.6, 1, 3)
    local bb = make("BillboardGui", {
        Name = "FlurryPrompt", Adornee = adornee, AlwaysOnTop = true, ResetOnSpawn = false,
        Size = UDim2.fromOffset(150 * sc, 56 * sc), StudsOffset = Vector3.new(0, 0, 0),
    }, parentGui)
    local b = make("TextButton", {
        Size = UDim2.fromScale(1, 1), BackgroundColor3 = PANEL, BackgroundTransparency = 0.1, AutoButtonColor = false,
        Text = (p.ActionText ~= "" and p.ActionText or "Interact") .. (p.ObjectText ~= "" and ("\n" .. p.ObjectText) or ""),
        TextColor3 = WHITE, Font = Enum.Font.GothamBold, TextScaled = true, BorderSizePixel = 0,
    }, bb)
    make("UITextSizeConstraint", {MaxTextSize = 22 * sc, MinTextSize = 8}, b)
    corner(b, 12)
    make("UIStroke", {Thickness = 2, Color = A1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, b)
    local fill = make("Frame", {
        Size = UDim2.new(0, 0, 0, 6), Position = UDim2.new(0, 0, 1, -6), BackgroundColor3 = A1, BorderSizePixel = 0,
    }, b)
    local e = {gui = bb, conns = {}}
    bigShown[p] = e
    table.insert(e.conns, b.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then
            pcall(function() p:InputHoldBegin() end)
        end
    end))
    table.insert(e.conns, b.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then
            pcall(function() p:InputHoldEnd() end)
        end
    end))
    table.insert(e.conns, p.PromptButtonHoldBegan:Connect(function()
        fill.Size = UDim2.new(0, 0, 0, 6)
        TweenService:Create(fill, TweenInfo.new(math.max(p.HoldDuration, 0.05), Enum.EasingStyle.Linear), {Size = UDim2.new(1, 0, 0, 6)}):Play()
    end))
    table.insert(e.conns, p.PromptButtonHoldEnded:Connect(function() fill.Size = UDim2.new(0, 0, 0, 6) end))
end)
ProximityPromptService.PromptHidden:Connect(hideBig)
end
FH.manualHeld = setmetatable({}, {__mode = "k"})   -- prompts you are holding yourself right now (real input, not our automation)
FH.selfMark = setmetatable({}, {__mode = "k"})   -- consumed flag: "the next hold-begin on this prompt is ours, not the player's"
FH.boards = {}
local function track(d)
    if d:IsA("BillboardGui") or d:IsA("SurfaceGui") then FH.boards[d] = true end
    if d:IsA("ProximityPrompt") then
        prompts[d] = true
        FH.stylePrompt(d)
        d.PromptButtonHoldBegan:Connect(function()
            if FH.selfMark[d] then FH.selfMark[d] = nil else FH.manualHeld[d] = true end
        end)
        d.PromptButtonHoldEnded:Connect(function() FH.manualHeld[d] = nil end)
    end
end
task.spawn(function()
    task.wait(0.2)   -- let the game and the UI finish loading first
    local list = Workspace:GetDescendants()
    for i = 1, #list do
        track(list[i])
        if i % 600 == 0 then task.wait() end   -- spread the scan out so mobile never freezes / runs out of memory
    end
end)
on(Workspace.DescendantAdded, track)
on(Workspace.DescendantRemoving, function(d) prompts[d] = nil FH.boards[d] = nil end)
local function promptPos(p)
    local par = p.Parent
    if not par then return end
    if par:IsA("BasePart") then return par.Position
    elseif par:IsA("Attachment") then return par.WorldPosition
    elseif par:IsA("Model") then return par:GetPivot().Position end
end
local function isGrabType(p)
    local t = (p.ActionText .. " " .. p.ObjectText):lower()
    for _, k in ipairs(KEYWORDS) do if t:find(k, 1, true) then return true end end
    return false
end
local function isSellType(p)
    local t = (p.ActionText .. " " .. p.ObjectText .. " " .. p.Name .. " " .. (p.Parent and p.Parent.Name or "")):lower()
    return t:find("sell", 1, true) ~= nil
end
local function fire(p)
    local now = os.clock()
    if lastFire[p] and now - lastFire[p] < 0.03 then return false end   -- 2x faster re-fire
    lastFire[p] = now
    if FH.hd[p] == nil then FH.hd[p] = p.HoldDuration end   -- remember the real hold time for hold-mode
    if FH.manualHeld[p] then return false end   -- you're already holding this one yourself - don't also fire it
    if fireproximityprompt then
        pcall(function()
            FH.selfMark[p] = true
            p.HoldDuration = 0
            p.RequiresLineOfSight = false
            fireproximityprompt(p)
        end)
        return true
    end
    pcall(function()
        FH.selfMark[p] = true
        p.HoldDuration = 0
        p:InputHoldBegin()
        task.defer(function() pcall(function() p:InputHoldEnd() end) end)
    end)
    return true
end
local RARITY_ORDER = {"common", "rare", "epic", "legendary", "mythic", "brainrotgod", "secret", "og"}
local RARITY_RANK = {}
for i, n in ipairs(RARITY_ORDER) do RARITY_RANK[n] = i end
local MAX_SELL_RANK = RARITY_RANK.brainrotgod
local LONG_RARITIES = {"brainrotgod", "legendary", "mythic", "secret"}   -- safe to match inside longer text
function FH.rarityOfString(str)
    if type(str) ~= "string" or str == "" then return nil end
    local n = str:lower():gsub("[^%a]", "")
    if RARITY_RANK[n] then return RARITY_RANK[n] end
    local best
    for _, k in ipairs(LONG_RARITIES) do
        if n:find(k, 1, true) and (not best or RARITY_RANK[k] > best) then best = RARITY_RANK[k] end
    end
    return best
end
function FH.readRarity(p)
    local best
    local function see(str)
        local r = FH.rarityOfString(str)
        if r and (not best or r > best) then best = r end
    end
    local function seeAttrs(inst)
        for _, v in pairs(inst:GetAttributes()) do if type(v) == "string" then see(v) end end
    end
    see(p.ObjectText) see(p.ActionText) seeAttrs(p)
    local model
    local par = p.Parent
    for _ = 1, 4 do
        if not par or par == Workspace then break end
        see(par.Name) seeAttrs(par)
        if not model and par:IsA("Model") then model = par end
        par = par.Parent
    end
    if model then
        local n = 0
        for _, d in ipairs(model:GetDescendants()) do
            n = n + 1
            if n > 250 then break end
            if d:IsA("TextLabel") or d:IsA("TextButton") then see(d.Text)
            elseif d:IsA("StringValue") then see(d.Value) end
        end
    end
    return best
end
local rarityCache, rarityWarned = setmetatable({}, {__mode = "k"}), 0
local running, runToken, startRun = false, 0, nil   -- run-back-to-base state
local CARRY_FAILSAFE = 90   -- not a setting: only stops 'carrying' from getting stuck forever if you never reach base
local carrying, carryEnd = false, 0   -- true from a confirmed pickup until you reach base
FH.apTried = setmetatable({}, {__mode = "k"})
FH.hiddenSteal = setmetatable({}, {__mode = "k"})   -- every Steal button except the best brainrot's: switched fully off (hidden)
function FH.pickupStarted()
    carrying, carryEnd = true, os.clock() + 90
    local fresh = os.clock() - (FH.pickupAt or -99) > 3   -- duplicate pickup signals within 3s don't restart the ramp
    FH.pickupAt = os.clock()
    if fresh or not FH.pickupPos then
        local _, _, r = getChar()
        FH.pickupPos = r and r.Position   -- speed ramps up once you move away from here
    end
    FH.pickupFresh = true   -- main loop re-arms Steal Speed
    if fresh and FH.autoSelfNow then FH.autoSelfNow() end   -- Auto Tiny / Auto Ragdoll: the chat commands
    FH.lagFresh = true      -- lagger pulse restarts from zero
end
local verifying, approachUntil = false, 0   -- pickup double-check / walking to a brainrot
local carryUntil = 0   -- while now < carryUntil we count as "stealing / carrying"
local holding = nil   -- {p = prompt, t0 = start time, conn = Triggered connection, done = bool}
local holdCooldown = {}
local retries = {}
function FH.startWatch(h)
    h.watch, h.gained = {}, false
    local function mark(inst)
        if inst:IsA("Tool") or inst:IsA("Model") or inst:IsA("Accessory") then
            local ln = inst.Name:lower()   -- potion / Flash / Laser Cape swaps are not a pickup
            if not (ln:find("potion", 1, true) or ln:find("flash", 1, true) or ln:find("laser", 1, true)) then h.gained = true end
        end
    end
    if LP.Character then table.insert(h.watch, LP.Character.ChildAdded:Connect(mark)) end
    local bp = LP:FindFirstChildOfClass("Backpack")
    if bp then table.insert(h.watch, bp.ChildAdded:Connect(mark)) end
end
function FH.stopWatch(h)
    for _, c in ipairs(h.watch or {}) do c:Disconnect() end
    h.watch = nil
end
function FH.onPickedUp(p)
    retries[p] = nil
    notify("Picked up ✓")
end
local function endHold(reason)
    if not holding then return end
    local h = holding
    holding = nil
    if h.conn then h.conn:Disconnect() end
    pcall(function() h.p:InputHoldEnd() end)
    holdCooldown[h.p] = os.clock()
    if reason ~= "done" then FH.stopWatch(h) return end
    FH.pickupStarted()
    if S.autoReturn and not running then task.defer(function() startRun() end) end
    verifying = true
    task.spawn(function()
        local ok = false
        local deadline = os.clock() + 1.5
        while os.clock() < deadline do
            if h.gained or not h.p.Parent or not h.p.Enabled then ok = true break end
            task.wait(0.05)
        end
        FH.stopWatch(h)
        verifying = false
        if ok then
            FH.onPickedUp(h.p)
        else
            retries[h.p] = (retries[h.p] or 0) + 1
            if running then runToken = runToken + 1 running = false end
            holdCooldown[h.p] = -1e9   -- unlimited tries: retry right away
            if retries[h.p] % 5 == 1 then notify("Pickup not confirmed - retrying (try " .. retries[h.p] .. ")") end
        end
    end)
end
function FH.beginHold(p)
    if holding or verifying or FH.manualHeld[p] then return end
    local cd = holdCooldown[p]
    if cd and os.clock() - cd < 1 then return end
    pcall(function() p.RequiresLineOfSight = false end)
    local ok = pcall(function() FH.selfMark[p] = true p:InputHoldBegin() end)
    if not ok then fire(p) return end   -- fallback if the executor blocks hold input
    holding = {p = p, t0 = os.clock(), done = false}
    FH.startWatch(holding)
    holding.conn = p.Triggered:Connect(function()
        if holding and holding.p == p then holding.done = true end
    end)
end
function FH.updateHold(root)
    if not holding then return end
    local h = holding
    local p = h.p
    local pos = p.Parent and promptPos(p)
    local limit = math.max(p.HoldDuration * 2 + 1.5, 3)
    if h.done then
        endHold("done")
    elseif not p.Parent or not p.Enabled or not pos or (pos - root.Position).Magnitude > p.MaxActivationDistance + 3 then
        endHold("lost")
    elseif os.clock() - h.t0 > limit then
        endHold("timeout")
    end
end
local lastPotion, potionUntil = -1e9, 0
function FH.findPotion()
    for _, container in ipairs({LP:FindFirstChildOfClass("Backpack"), LP.Character}) do
        if container then
            for _, t in ipairs(container:GetChildren()) do
                if t:IsA("Tool") then
                    local n = t.Name:lower()
                    if n:find("giant", 1, true) and n:find("potion", 1, true) then return t end
                end
            end
        end
    end
end
function FH.tryPotion()
    if os.clock() < (FH.sizeShield or 0) then return end   -- never stack potions while the body is still resizing
    if FH.ih or holding or LP:GetAttribute("Stealing") == true then return end   -- equipping a tool cancels any hold in progress - never do it mid-interact
    if next(FH.manualHeld or {}) ~= nil then return end   -- you are holding a button yourself: leave the tools alone
    if os.clock() - (FH.manualPotionAt or -1e9) < 45 then return end   -- you used a Giant Potion yourself: no automatic one
    local now = os.clock()
    if now - lastPotion < S.potionCooldown then return end
    local tool = FH.findPotion()
    if not tool then lastPotion = now - S.potionCooldown + 3 return end   -- no potion: look again in 3s
    local _, hum = getChar()
    if not hum then return end
    lastPotion, potionUntil = now, now + 0.9
    if FH.onPotionUsed then FH.onPotionUsed() end   -- turns both gear auto-equips off
    task.spawn(function()
        FH.scriptEquip = true   -- so the watcher below knows this one is not you
        pcall(function() hum:EquipTool(tool) end)
        task.wait(0.25)
        pcall(function() tool:Activate() end)
        task.wait(0.3)
        pcall(function() hum:UnequipTools() end)
        task.wait(0.2)
        FH.scriptEquip = false
    end)
    notify("Giant Potion used")
end
function FH.watchPotion(char)
    local function isPotion(t)
        local n = t.Name:lower()
        return t:IsA("Tool") and n:find("giant", 1, true) and n:find("potion", 1, true)
    end
    local function hook(t)
        if not isPotion(t) then return end
        if not FH.scriptEquip then FH.manualPotionAt = os.clock() end   -- you took it out
        on(t.Activated, function() if not FH.scriptEquip then FH.manualPotionAt = os.clock() end end)   -- you used it
    end
    for _, t in ipairs(char:GetChildren()) do hook(t) end
    on(char.ChildAdded, hook)
end
if LP.Character then FH.watchPotion(LP.Character) end
on(LP.CharacterAdded, FH.watchPotion)
do
    local lastTiny, warned = -1e9, false
    FH.tinyLast, FH.TINY_COOLDOWN = -1e9, 60   -- set TINY_COOLDOWN to the panel's real cooldown (seconds); the status bar counts it down
    local function press(b)
        local ok = false
        if firesignal then
            ok = pcall(firesignal, b.MouseButton1Click) or ok
            pcall(firesignal, b.Activated)
        elseif getconnections then
            for _, sig in ipairs({b.MouseButton1Click, b.Activated}) do
                for _, c in ipairs(getconnections(sig)) do pcall(function() c:Fire() end) ok = true end
            end
        end
        return ok
    end
    function FH.runTiny(force)   -- force = pressed by the side button (works even if the auto setting is off)
        if (not force and (not S.tinyAfterPotion or S.autoTinySelf)) or os.clock() - lastTiny < (force and 0.5 or 2) then return end
        lastTiny = os.clock()
        local pg = LP:FindFirstChildOfClass("PlayerGui")
        if not pg then return end
        local tinyBtn
        for _, d in ipairs(pg:GetDescendants()) do
            if (d:IsA("TextButton") or d:IsA("ImageButton")) and not d:IsDescendantOf(gui) then   -- never our own Tiny button
                local t = (d:IsA("TextButton") and d.Text or "") .. " " .. d.Name
                for _, c in ipairs(d:GetChildren()) do
                    if c:IsA("TextLabel") then t = t .. " " .. c.Text end
                end
                if t:lower():find("tiny", 1, true) then tinyBtn = d break end
            end
        end
        if tinyBtn then
            local panel = tinyBtn:FindFirstAncestorOfClass("ScreenGui") or pg
            local me, myName, myDisplay = nil, LP.Name:lower(), LP.DisplayName:lower()
            for _, d in ipairs(panel:GetDescendants()) do
                if (d:IsA("TextButton") or d:IsA("ImageButton")) and d ~= tinyBtn and not d:IsDescendantOf(gui) then
                    local t = ((d:IsA("TextButton") and d.Text or "") .. " " .. d.Name):lower()
                    if t:find(myName, 1, true) or t:find(myDisplay, 1, true) then me = d break end
                end
            end
            if me then press(me) task.wait(0.2) end
            if press(tinyBtn) then
                FH.tinyLast = os.clock()
                notify("Tiny used on you")
                return
            end
        end
        if not warned then
            warned = true
            notify("Admin panel Tiny button not found")
        end
    end
    local hookedTiny = setmetatable({}, {__mode = "k"})
    local function hookTinyButtons()
        local pg = LP:FindFirstChildOfClass("PlayerGui")
        if not pg then return end
        for _, d in ipairs(pg:GetDescendants()) do
            if (d:IsA("TextButton") or d:IsA("ImageButton")) and not hookedTiny[d] and not d:IsDescendantOf(gui) then
                local t = ((d:IsA("TextButton") and d.Text or "") .. " " .. d.Name):lower()
                if t:find("tiny", 1, true) then
                    hookedTiny[d] = true
                    d.MouseButton1Click:Connect(function() FH.tinyLast = os.clock() end)
                    d.Activated:Connect(function() FH.tinyLast = os.clock() end)
                end
            end
        end
    end
    local lastScale
    local function watchScale()
        local _, hum = getChar()
        local sc = hum and hum:FindFirstChild("BodyHeightScale")
        if not sc then lastScale = nil return end
        local v = sc.Value
        if lastScale and v < lastScale - 0.15 and v < 0.8 then FH.tinyLast = os.clock() end   -- shrank = Tiny was used
        if lastScale and math.abs(v - lastScale) > 0.2 then FH.sizeShield = os.clock() + 3 end   -- size changed (Big Potion on or worn off): hands-off for 3 s
        lastScale = v
        if os.clock() < (FH.sizeShield or 0) then   -- body is resizing: stop a fast fall / launch right away so the game does not see a jump
            local _, _, r = getChar()
            if r then
                local vel = r.AssemblyLinearVelocity
                if vel.Y < -25 or vel.Y > 40 then r.AssemblyLinearVelocity = Vector3.new(vel.X, 0, vel.Z) end
            end
        end
    end
    task.spawn(function()
        local t = 0
        while gui.Parent do
            pcall(watchScale)
            t = t + 0.25
            if t >= 2 then t = 0 pcall(hookTinyButtons) end
            task.wait(0.25)
        end
    end)
    local hooked = setmetatable({}, {__mode = "k"})
    local function hookTool(t)
        if not t:IsA("Tool") or hooked[t] then return end
        hooked[t] = true
        t.Activated:Connect(function()
            local n = t.Name:lower()
            if n:find("giant", 1, true) and n:find("potion", 1, true) then task.delay(0.8, FH.runTiny) end
        end)
    end
    local function hookChar(c)
        for _, t in ipairs(c:GetChildren()) do hookTool(t) end
        c.ChildAdded:Connect(hookTool)
    end
    if LP.Character then hookChar(LP.Character) end
    on(LP.CharacterAdded, hookChar)
end
do
    local ON_C, OFF_C = Color3.fromRGB(34, 150, 100), PANEL
    local dock = make("Frame", {
        Name = "QuickDock", Size = UDim2.fromOffset(170, 0), AutomaticSize = Enum.AutomaticSize.Y,
        Position = UDim2.new(1, -180, 0, 46), BackgroundColor3 = BG, BackgroundTransparency = 0.15, BorderSizePixel = 0,
    }, gui)
    corner(dock, 12)
    make("UIStroke", {Thickness = 1.2, Color = STROKE, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, dock)
    make("UIListLayout", {Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder}, dock)
    make("UIPadding", {PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8)}, dock)
    local grip = make("TextButton", {
        Size = UDim2.new(1, 0, 0, 14), BackgroundTransparency = 1, Text = "• • •", TextColor3 = MUTED, Font = Enum.Font.GothamBold,
        TextSize = 10, AutoButtonColor = false, BorderSizePixel = 0, LayoutOrder = 0,
    }, dock)
    draggable(grip, dock)
    local n = 0
    local function sideBtn(text, key)
        n = n + 1
        local b = make("TextButton", {
            Name = "Side_" .. key, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = n,
            BackgroundColor3 = OFF_C, Text = text, TextColor3 = WHITE, Font = Enum.Font.GothamBold, TextSize = 13,
            AutoButtonColor = false, BorderSizePixel = 0,
        }, dock)
        corner(b, 8)
        local st = make("UIStroke", {Thickness = 1.5, Color = STROKE, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, b)
        local function refresh()
            local on = S[key] and true or false
            tween(b, 0.12, {BackgroundColor3 = on and ON_C or OFF_C})
            tween(st, 0.12, {Color = on and A1 or STROKE})
            b.Text = text .. (on and " - ON" or " - OFF")
        end
        refresh()
        table.insert(renderers, refresh)
        b.MouseButton1Click:Connect(function()
            S[key] = not S[key]
            if key == "baseSlow" then
                if FH.autoSlow then FH.autoSlow.prev = S.baseSlow end
            elseif key == "nearInteract" then FH.autoGrabChanged(S.nearInteract)
            elseif key ~= "float" and key ~= "lagOn" and not S[key] then local _, h = getChar() if h then h.WalkSpeed = (S.speedOn and S.speed) or 16 end end
            for _, r in ipairs(renderers) do r() end
        end)
    end
    local function quickBtn(text, fn)
        n = n + 1
        local b = make("TextButton", {
            Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = PANEL, Text = text, TextColor3 = WHITE,
            Font = Enum.Font.GothamMedium, TextSize = 13, AutoButtonColor = false, BorderSizePixel = 0, LayoutOrder = n,
        }, dock)
        corner(b, 8)
        make("UIStroke", {Thickness = 1.2, Color = A1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, b)
        b.MouseEnter:Connect(function() tween(b, 0.12, {BackgroundColor3 = ROW_HOVER}) end)
        b.MouseLeave:Connect(function() tween(b, 0.12, {BackgroundColor3 = PANEL}) end)
        b.MouseButton1Click:Connect(fn)
    end
    sideBtn("Packet Lagger", "lagOn")
    sideBtn("Speed", "speedOn")
    sideBtn("Steal Speed", "carryOn")
    sideBtn("Base Slow", "baseSlow")
    sideBtn("Float", "float")
    quickBtn("Jail Nearest", function() FH.doChatCommand("jail", "Jail") end)
    quickBtn("Inverse Nearest", function() FH.doChatCommand("inverse", "Inverse") end)
    quickBtn("Ragdoll Nearest", function() FH.doChatCommand("ragdoll", "Ragdoll") end)
    quickBtn("Rocket Nearest", function() FH.doChatCommand("rocket", "Rocket") end)
    quickBtn("Balloon Nearest", function() FH.doChatCommand("balloon", "Balloon") end)
end
function FH.rawTargetSpeed()
    if carrying and S.stealForce then return math.min(S.carrySpeed2, 55) end
    if carrying and S.carryOn then
        local _, _, r = getChar()
        local base = S.carrySpeed or 31   -- the speed you start at
        if not r then return base end
        if FH.rampFor ~= FH.pickupPos or not FH.rampPos then FH.rampFor, FH.rampPos, FH.rampStuds = FH.pickupPos, r.Position, 0 end
        local d = r.Position - FH.rampPos
        local step = math.sqrt(d.X * d.X + d.Z * d.Z)
        if step < 10 then FH.rampStuds = FH.rampStuds + step end   -- bigger jumps are teleports, not walking
        FH.rampPos = r.Position
        local span = math.max(1, S.carryRamp or 18)   -- studs it takes to get from the start speed to the end speed
        local frac = math.clamp((FH.rampStuds - (S.carryDelay or 0)) / span, 0, 1)   -- nothing changes until the delay is walked
        return math.min(base + (S.carrySpeed2 - base) * frac, 55)   -- carry speed tops out at 55
    end
    FH.rampPos = nil
    return S.speedOn and math.min(tonumber(S.speed) or 16, 70) or nil   -- walk speed tops out at 70
end
FH.charAt = os.clock()
on(LP.CharacterAdded, function() FH.charAt = os.clock() end)   -- a fresh spawn is watched most closely: ease speed in right after it, even for Walk Speed
-- speed changes are eased in (at most 30 speed per second) instead of jumping, e.g. at the moment of a pickup.
-- for a few seconds right after you (re)spawn, Walk Speed eases in too - jumping straight to a high speed the instant you spawn is one of the easiest things for a server to notice
function FH.targetSpeed()
    local target = FH.rawTargetSpeed()
    if not target then FH.easeSpd, FH.easeAt = nil, nil return nil end
    local justSpawned = os.clock() - math.max(FH.joinAt or 0, FH.charAt or 0) < 4
    if not carrying and not justSpawned then FH.easeSpd, FH.easeAt = target, nil return target end   -- Walk Speed, once past the spawn window: your selected speed right away, no easing
    local now = os.clock()
    local dt = math.min(now - (FH.easeAt or now), 0.1)
    FH.easeAt = now
    local cur = FH.easeSpd or math.min(target, 16)
    cur = target > cur and math.min(target, cur + 30 * dt) or target
    FH.easeSpd = cur
    return cur
end
local function interact(p, isSteal)
    if not isSteal then fire(p) return end
    carryUntil = math.max(carryUntil, os.clock() + 1.5)
    if S.autoPotion then
        FH.tryPotion()
        if os.clock() < potionUntil then return end   -- give the potion a moment to kick in
    end
    FH.beginHold(p)
end
local OWNER_KEYS = {"OwnerId", "UserId", "Owner", "OwnerName", "Player"}
local homes, ownerCache = {}, setmetatable({}, {__mode = "k"})
local home = nil   -- your base: captured automatically at your exact spawn point every time you respawn
local refreshPlayers
function FH.registerPlayer(pl)
    if pl == LP then return end
    local function setHome(char)
        local root = char:WaitForChild("HumanoidRootPart", 5)
        task.wait(0.6)
        if root and root.Parent then homes[pl] = root.Position end
    end
    if pl.Character then task.spawn(setHome, pl.Character) end
    pl.CharacterAdded:Connect(function(c) task.spawn(setHome, c) end)
end
for _, pl in ipairs(Players:GetPlayers()) do FH.registerPlayer(pl) end
on(Players.PlayerAdded, function(pl) FH.registerPlayer(pl) if refreshPlayers then refreshPlayers() end notify(pl.DisplayName .. " joined") end)
on(Players.PlayerRemoving, function(pl)
    homes[pl] = nil
    task.defer(function() if refreshPlayers then refreshPlayers() end end)
end)
on(LP.CharacterAdded, function(c)
    carrying = false
    manualDeath = false
    FH.spawnAt = os.clock()
    if os.clock() - (FH.lastResetAt or -99) < 15 then   -- you just reset: the new life is shielded for 3 s so a late / doubled reset can't kill it again
        task.spawn(function()
            local hum = c:WaitForChild("Humanoid", 5)
            if not hum then return end
            pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false) end)
            local conn = hum.HealthChanged:Connect(function(h)
                if h < hum.MaxHealth and c.Parent then pcall(function() hum.Health = hum.MaxHealth end) end
            end)
            task.wait(3)
            conn:Disconnect()
            pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Dead, true) end)
        end)
    end
    FH.clearSafe = true   -- never pull the new life back to a spot from the old one
    home = nil
    FH.captureHome(c)
end)
function FH.captureHome(c)   -- base = the spot where you are standing once you have fully spawned and can move
    task.spawn(function()
        local hum = c:WaitForChild("Humanoid", 10)
        local root = c:WaitForChild("HumanoidRootPart", 10)
        local since, last
        while hum and root and c == LP.Character and c.Parent do
            local ready = hum.Health > 0 and not root.Anchored and hum.WalkSpeed > 0 and hum.FloorMaterial ~= Enum.Material.Air
            if ready and (not last or (root.Position - last).Magnitude < 8 or not since) then
                since = since or os.clock()
                if os.clock() - since > 0.3 and (hum.MoveDirection.Magnitude > 0.05 or os.clock() - since > 1.5) then
                    home = root.Position
                    return
                end
            else
                since = nil   -- still loading, or the game just teleported you
            end
            last = root.Position
            task.wait(0.05)
        end
    end)
end
if LP.Character then FH.captureHome(LP.Character) end
function FH.toPlayer(v)
    if typeof(v) == "Instance" and v:IsA("Player") then return v end
    if type(v) == "number" then return Players:GetPlayerByUserId(v) end
    if type(v) == "string" then
        for _, pl in ipairs(Players:GetPlayers()) do
            if v == pl.Name or v == pl.DisplayName or v == tostring(pl.UserId) then return pl end
        end
    end
end
local function ownerPlayer(p, pos)
    local c = ownerCache[p]
    if c and os.clock() - c.t < 1.5 then return c.v end   -- owner cache refreshes 2x as often
    local result
    local inst = p
    while inst and inst ~= Workspace and not result do
        for _, k in ipairs(OWNER_KEYS) do
            local a = inst:GetAttribute(k)
            if a == nil then
                local child = inst:FindFirstChild(k)
                if child and child:IsA("ValueBase") then a = child.Value end
            end
            if a ~= nil then result = FH.toPlayer(a) if result then break end end
        end
        if not result then
            for _, pl in ipairs(Players:GetPlayers()) do
                if inst.Name:find(pl.Name, 1, true) or inst.Name:find(pl.DisplayName, 1, true) then result = pl break end
            end
        end
        inst = inst.Parent
    end
    if not result then
        local best, bestD = nil, HOME_RADIUS
        for pl, hp in pairs(homes) do
            local d = (pos - hp).Magnitude
            if d < bestD then best, bestD = pl, d end
        end
        if home and (pos - home).Magnitude < bestD then best = LP end
        result = best
    end
    ownerCache[p] = {t = os.clock(), v = result}
    return result
end
local function isOthers(p, pos)
    local owner = ownerPlayer(p, pos)
    if owner == LP then return false end
    return true
end
function FH.lineClear(from, to)
    local ignore = {}
    for _, pl in ipairs(Players:GetPlayers()) do if pl.Character then table.insert(ignore, pl.Character) end end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = ignore
    params.RespectCanCollide = true
    local dir = to - from
    local flat = Vector3.new(dir.X, 0, dir.Z)
    if flat.Magnitude < 1 then return true end
    local side = flat.Unit:Cross(Vector3.new(0, 1, 0)) * 1.5
    for _, off in ipairs({Vector3.zero, side, -side}) do
        if Workspace:Raycast(from + off + Vector3.new(0, 1, 0), flat, params) then return false end
    end
    return true
end
local function stopRun()
    runToken = runToken + 1
    running = false
    local _, hum, root = getChar()
    if hum and root then hum:MoveTo(root.Position) end
end
startRun = function()
    local _, hum, root = getChar()
    if not (hum and root) then
        if steal.w or next(steal.t) then stealEnd() end
        return
    end
    if not home then notify("No base saved yet") return end
    if S.anchor then
        S.anchor = false
        root.Anchored = false
        for _, r in ipairs(renderers) do r() end
    end
    runToken = runToken + 1
    local token = runToken
    running = true
    notify("Running back")
    task.spawn(function()
        local startT, lastPos, lastT = os.clock(), root.Position, os.clock()
        while running and runToken == token and os.clock() - startT < 60 do
            local _, h, r = getChar()
            if not (h and r) then break end
            local target = home
            local dx, dz = r.Position.X - target.X, r.Position.Z - target.Z
            if math.sqrt(dx * dx + dz * dz) < 6 then notify("Back at base") break end
            if FH.lineClear(r.Position, target) then
                h:MoveTo(target)            -- nothing in the way: walk straight home
                task.wait(0.1)
            else
                local path = PathfindingService:CreatePath({AgentRadius = 2, AgentHeight = 5, AgentCanJump = true})
                local ok = pcall(function() path:ComputeAsync(r.Position, target) end)
                if ok and path.Status == Enum.PathStatus.Success then
                    local wps = path:GetWaypoints()
                    for i = 2, #wps do
                        if not (running and runToken == token) then break end
                        local _, h2, r2 = getChar()
                        if not (h2 and r2) then break end
                        if FH.lineClear(r2.Position, target) then break end   -- wall is behind us now: go direct
                        local wp = wps[i]
                        if wp.Action == Enum.PathWaypointAction.Jump then h2.Jump = true end
                        h2:MoveTo(wp.Position)
                        local t0 = os.clock()
                        while running and runToken == token and os.clock() - t0 < 1.5 do
                            local _, _, r3 = getChar()
                            if not r3 or (r3.Position - wp.Position).Magnitude < 4 then break end
                            task.wait(0.05)
                        end
                    end
                else
                    notify("No path found")
                    break
                end
            end
            if os.clock() - lastT > 1.5 then   -- stuck check
                if (r.Position - lastPos).Magnitude < 1 then h.Jump = true end
                lastPos, lastT = r.Position, os.clock()
            end
        end
        if runToken == token then running = false end
    end)
end
local espObjects, brESP = {}, {}
local function clearESP(pl)
    if espObjects[pl] then
        for _, i in pairs(espObjects[pl]) do pcall(function() i:Destroy() end) end
        espObjects[pl] = nil
    end
end
local function addESP(pl)
    if pl == LP then return end
    clearESP(pl)
    local char = pl.Character
    local head = char and char:FindFirstChild("Head")
    if not head then return end
    local hl = make("Highlight", {FillColor = A1, FillTransparency = 0.6, OutlineColor = WHITE, DepthMode = Enum.HighlightDepthMode.AlwaysOnTop}, char)
    local bb = make("BillboardGui", {Size = UDim2.fromOffset(130, 30), StudsOffset = Vector3.new(0, 2.5, 0), AlwaysOnTop = true, Adornee = head}, head)
    local tl = make("TextLabel", {
        Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, TextColor3 = WHITE, TextStrokeTransparency = 0,
        Font = Enum.Font.GothamBold, TextSize = 12, Text = pl.DisplayName,
    }, bb)
    espObjects[pl] = {hl, bb, tl}
end
local function refreshESP()
    for _, pl in ipairs(Players:GetPlayers()) do if S.esp then addESP(pl) else clearESP(pl) end end
end
function FH.hookESP(pl) pl.CharacterAdded:Connect(function() task.wait(0.5) if S.esp then addESP(pl) end end) end
for _, pl in ipairs(Players:GetPlayers()) do FH.hookESP(pl) end
on(Players.PlayerAdded, function(pl) FH.hookESP(pl) if S.esp then task.wait(1) addESP(pl) end end)
on(Players.PlayerRemoving, clearESP)
FH.brInfo = setmetatable({}, {__mode = "k"})
local function countGrabIn(scope)
    local n = 0
    for _, d in ipairs(scope:GetDescendants()) do
        if d:IsA("ProximityPrompt") and isGrabType(d) then
            n = n + 1
            if n > 1 then return n end
        end
    end
    return n
end
function FH.brainrotInfo(p)
    local now = os.clock()
    local c = FH.brInfo[p]
    if c and now - c.t < (c.rank and 6 or 5) then return c.rank, c.income end
    local rank, income
    local function see(str)
        local r = FH.rarityOfString(str)
        if r and (not rank or r > rank) then rank = r end
    end
    local function seeAttrs(inst)
        for _, v in pairs(inst:GetAttributes()) do if type(v) == "string" then see(v) end end
    end
    see(p.ObjectText) see(p.ActionText) seeAttrs(p)
    local scope = p.Parent
    for _ = 1, 6 do
        if not scope or scope == Workspace then break end
        if countGrabIn(scope) > 1 then break end
        see(scope.Name) seeAttrs(scope)
        local n = 0
        for _, d in ipairs(scope:GetDescendants()) do
            n = n + 1
            if n > 150 then break end
            if not (d.Parent and d.Parent.Name == "FlurryBR") then   -- ignore the ESP's own labels
                if d:IsA("TextLabel") or d:IsA("TextButton") then
                    local t = (d.Text or ""):gsub("<[^>]+>", "")
                    see(t)
                    if not income then
                        for line in t:gmatch("[^\n]+") do
                            if FH.looksLikeIncome(line) then
                                income = line:gsub("^%s+", ""):gsub("%s+$", "")
                                break
                            end
                        end
                    end
                elseif d:IsA("StringValue") then see(d.Value) end
            end
        end
        if rank then break end
        scope = scope.Parent
    end
    FH.brInfo[p] = {t = now, rank = rank, income = income}
    return rank, income
end
FH.RARITY_NAMES = {"Common", "Rare", "Epic", "Legendary", "Mythic", "Brainrot God", "Secret", "OG"}
FH.RARITY_COLORS = {
    Color3.fromRGB(200, 200, 200), Color3.fromRGB(90, 165, 255), Color3.fromRGB(185, 100, 255), Color3.fromRGB(255, 175, 50),
    Color3.fromRGB(255, 90, 90), Color3.fromRGB(255, 220, 70), Color3.fromRGB(255, 70, 205), Color3.fromRGB(255, 255, 255),
}
FH.GENERIC_PROMPT_TEXT = {steal = true, grab = true, take = true, pick = true, pickup = true, collect = true, buy = true, interact = true}
function FH.brainrotName(p)
    local t = p.ObjectText or ""
    local k = t:lower():gsub("[^%a]", "")
    if t ~= "" and not FH.GENERIC_PROMPT_TEXT[k] and not FH.rarityOfString(t) then return t end
    local m = p:FindFirstAncestorOfClass("Model")
    if m and not Players:GetPlayerFromCharacter(m) then return m.Name end
    return (p.Parent and p.Parent.Name) or "Brainrot"
end
function FH.espAdornee(p)
    local function partOf(i)
        if not i then return nil end
        if i:IsA("BasePart") then return i end
        if i:IsA("Attachment") then return (i.Parent and i.Parent:IsA("BasePart")) and i.Parent or nil end
        if i:IsA("Model") then return i.PrimaryPart or i:FindFirstChildWhichIsA("BasePart", true) end
        return nil
    end
    local inst = p.Parent
    for _ = 1, 5 do
        if not inst or inst == Workspace then break end
        local a = partOf(inst)
        if a then return a end
        inst = inst.Parent
    end
end
function FH.looksLikeIncome(str)
    if not str or not str:find("%d") then return false end
    local low = str:lower()
    if low:find("/%s*s%f[%A]") or low:find("/%s*sec") or low:find("per%s*sec") or low:find("per%s*s%f[%A]")
        or low:find("%+%s*%$") or low:find("%$[%d,%.]+%s*[kmbtq]?%s*/") then
        return true
    end
    return false
end
function FH.incomeValue(str)
    local clean = (str or ""):gsub(",", "")
    local n, unit = clean:match("%$%s*([%d%.]+)%s*([KkMmBbTtQq]?)")
    if not n then n, unit = clean:match("([%d%.]+)%s*([KkMmBbTtQq]?)%s*/") end   -- no "$" sign (e.g. a coin-icon game): take the number right before "/s"
    local mult = {k = 1e3, m = 1e6, b = 1e9, t = 1e12, q = 1e15}
    return (tonumber(n) or 0) * (mult[(unit or ""):lower()] or 1)
end
function FH.myPlot()
    local plots = Workspace:FindFirstChild("Plots")
    for _, plot in ipairs(plots and plots:GetChildren() or {}) do
        local sign = plot:IsA("Model") and plot:FindFirstChild("PlotSign")
        local yours = sign and sign:FindFirstChild("YourBase")
        if yours and yours.Enabled then return plot end
    end
end
function FH.slowRect()
    local at = home or Vector3.new()
    local groundY = at.Y - 3
    if os.clock() - (FH.slowDirAt or 0) > 2 then
        FH.slowDirAt = os.clock()
        local plot = FH.myPlot()
        local ok, cf = false, nil
        if plot then ok, cf = pcall(function() return (plot:GetBoundingBox()) end) end
        if ok and cf then
            local toBase = Vector3.new(cf.Position.X - at.X, 0, cf.Position.Z - at.Z)
            if toBase.Magnitude > 1 then
                local best, bestDot = cf.LookVector, -2
                for _, v in ipairs({cf.LookVector, -cf.LookVector, cf.RightVector, -cf.RightVector}) do
                    local flat = Vector3.new(v.X, 0, v.Z).Unit
                    local d = flat:Dot(toBase.Unit)
                    if d > bestDot then best, bestDot = flat, d end   -- snapped to the base's own axes
                end
                FH.slowToBase = best
            end
        end
    end
    local toBase = FH.slowToBase or Vector3.new(0, 0, 1)
    local facing = CFrame.lookAt(Vector3.new(at.X, groundY, at.Z), Vector3.new(at.X, groundY, at.Z) - toBase)
    local half = 20
    local side, back = math.clamp(S.slowSide or 0, 0, 150), -10   -- back edge is pulled in 10 studs for good
    return facing, -(half + side), half + side, -(half + back), half, groundY
end
function FH.baseFacing()
    FH.facingHalf = 0
    local plots = Workspace:FindFirstChild("Plots")
    if plots then
        for _, plot in ipairs(plots:GetChildren()) do
            if plot:IsA("Model") then
                local sign = plot:FindFirstChild("PlotSign")
                local yours = sign and sign:FindFirstChild("YourBase")
                if yours and yours.Enabled then
                    local ok, cf, size = pcall(function() return plot:GetBoundingBox() end)
                    if ok and cf then
                        local turned = math.abs(math.sin(math.rad(S.slowFacing or 0))) > 0.7
                        FH.facingHalf = (turned and size.X or size.Z) / 2   -- the box starts at the edge of the base, not its middle
                        return cf * CFrame.Angles(0, math.rad(S.slowFacing or 0), 0)
                    end
                end
            end
        end
    end
    local base = home or Vector3.new()
    local flat = Vector3.new(base.X, 0, base.Z)
    local cf = flat.Magnitude > 1 and CFrame.lookAt(base, base + flat.Unit) or CFrame.new(base)
    return cf * CFrame.Angles(0, math.rad(S.slowFacing or 0), 0)
end
function FH.inMyBase(inst, pos)
    local node = inst
    while node and node ~= Workspace do
        local sign = node:FindFirstChild("PlotSign")
        local yours = sign and sign:FindFirstChild("YourBase")
        if yours then return yours.Enabled end
        node = node.Parent
    end
    local owner = ownerPlayer(inst, pos)
    if owner then return owner == LP end
    return home ~= nil and (pos - home).Magnitude <= HOME_RADIUS
end
function FH.inOtherBase(inst, pos)
    local plots = Workspace:FindFirstChild("Plots")
    if not plots then return false end   -- no plots = nothing on the main map to show
    if home and math.sqrt((pos.X - home.X) ^ 2 + (pos.Z - home.Z) ^ 2) < 40 and math.abs(pos.Y - home.Y) < 60 then return false end   -- right next to where you spawn: yours
    local hit, hitArea
    for _, plot in ipairs(plots:GetChildren()) do
        if plot:IsA("Model") then
            local cf, size = plot:GetBoundingBox()
            local r = cf:PointToObjectSpace(pos)
            if math.abs(r.X) <= size.X / 2 + 4 and math.abs(r.Z) <= size.Z / 2 + 4 and math.abs(r.Y) <= size.Y / 2 + 8   -- same height as the base: not an off-map copy
                and (not home or math.abs(cf.Position.Y - home.Y) < 150) then   -- and on the main map level
                local area = size.X * size.Z
                if not hit or area < hitArea then hit, hitArea = plot, area end   -- the tightest plot around it
            end
        end
    end
    if not hit then return false end
    local sign = hit:FindFirstChild("PlotSign")
    local yours = sign and sign:FindFirstChild("YourBase")
    if yours then return not yours.Enabled end
    return not FH.inMyBase(hit, pos)
end
FH.GRAB_WORDS = {"steal", "grab"}
function FH.hasGrabWord(p)
    local t = ((p.ActionText or "") .. " " .. (p.ObjectText or "")):lower()
    if t:find("sell", 1, true) or t:find("buy", 1, true) or t:find("purchase", 1, true) or t:find("$", 1, true) then return false end
    for _, w in ipairs(FH.GRAB_WORDS) do
        if t:find(w, 1, true) then return true end
    end
    return false
end
FH.GRAB_SKIP = {"christmas", "xmas", "fuse", "fusion", "shop", "advent", "calendar", "robux", "wheel", "spin", "trade", "plaza"}
FH.skipChain = setmetatable({}, {__mode = "k"})
function FH.grabSkipped(p)
    local chain = FH.skipChain[p]
    if not chain then
        chain = p.Name:lower()
        local inst, depth = p.Parent, 0
        while inst and inst ~= Workspace and depth < 2 do
            chain = chain .. " " .. inst.Name:lower()
            inst, depth = inst.Parent, depth + 1
        end
        FH.skipChain[p] = chain
    end
    local t = chain .. " " .. ((p.ActionText or "") .. " " .. (p.ObjectText or "")):lower()
    for _, w in ipairs(FH.GRAB_SKIP) do
        if t:find(w, 1, true) then return true end
    end
    return false
end
function FH.isBrainrotPrompt(p, pos)
    if ((p.ActionText or ""):lower()):find("steal", 1, true) then return true end
    local ok, rank, income = pcall(FH.brainrotInfo, p)
    if ok and (rank or income) then return true end
    if pos and FH.brRaw then
        for _, e in ipairs(FH.brRaw) do
            if (e.pos - pos).Magnitude < 8 then return true end
        end
    end
    return false
end
function FH.isOthers(p, pos)
    if not pos then return false end
    if FH.inMyBase(p, pos) then return false end
    return FH.inOtherBase(p, pos) and true or false
end
function FH.brainrotCenter(best)
    local model
    local node = best.part
    for _ = 1, 6 do
        if not node or node == Workspace then break end
        local m = (node.Name == best.name and node) or node:FindFirstChild(best.name)
        if m and m:IsA("Model") and (m:GetPivot().Position - best.pos).Magnitude < 25 then model = m break end
        node = node.Parent
    end
    if not model then
        local m = Workspace:FindFirstChild(best.name)
        if m and m:IsA("Model") and (m:GetPivot().Position - best.pos).Magnitude < 25 then model = m end
    end
    if model then
        local cf = model:GetBoundingBox()
        return cf.Position
    end
    return best.pos - Vector3.new(0, 3.5, 0)   -- the sign floats above the brainrot: come down to its middle
end
function FH.findBest()
    if FH.bestAt and os.clock() - FH.bestAt < 1 then return FH.best end
    FH.bestAt = os.clock()
    local best, raw = nil, {}
    local function consider(part, pos, value, rank, name, income)
        if value > 0 and not (name or ""):lower():find("tris di dolcini", 1, true) then
            raw[#raw + 1] = {part = part, pos = pos, value = value, rank = rank, name = name, income = income}
        end
    end
    local function read(bb)
        if bb.Name == "FlurryBR" then return end
        local a = bb.Adornee or bb.Parent
        local pos
        if a and a:IsA("Attachment") then pos, a = a.WorldPosition, a.Parent
        elseif a and a:IsA("Model") then pos, a = a:GetPivot().Position, a.PrimaryPart or a:FindFirstChildWhichIsA("BasePart", true)
        elseif a and a:IsA("BasePart") then pos = a.Position end
        if not (pos and a) then return end
        local income, name, rank = nil, nil, 0
        for _, d in ipairs(bb:GetDescendants()) do
            if d:IsA("TextLabel") then
                local t = d.Text:gsub("<[^>]+>", "")
                if FH.looksLikeIncome(t) then income = t
                else
                    local r = FH.rarityOfString(t)
                    if r then rank = math.max(rank, r)
                    elseif d.Name == "DisplayName" then name = t end
                end
            end
        end
        if income then consider(a, pos, FH.incomeValue(income), rank, name or "Brainrot", income) end
    end
    for bb in pairs(FH.boards) do if bb.Parent then read(bb) end end
    if not FH.pgListAt or os.clock() - FH.pgListAt > 3 then
        FH.pgListAt, FH.pgList = os.clock(), {}
        local pg = LP:FindFirstChildOfClass("PlayerGui")
        for _, d in ipairs(pg and pg:GetDescendants() or {}) do
            if d:IsA("BillboardGui") or d:IsA("SurfaceGui") then FH.pgList[#FH.pgList + 1] = d end
        end
    end
    for _, d in ipairs(FH.pgList) do
        if d.Parent and d.Adornee then read(d) end
    end
    if #raw == 0 then
        local budget = 20
        for p in pairs(prompts) do
            if p.Parent and isGrabType(p) and not isSellType(p) then
                local pos, part = promptPos(p), FH.espAdornee(p)
                if pos and part then
                    local c = FH.brInfo[p]
                    if (not c or os.clock() - c.t > 6) and budget > 0 then
                        budget = budget - 1
                        FH.brainrotInfo(p)
                        c = FH.brInfo[p]
                    end
                    if c then consider(part, pos, FH.incomeValue(c.income), c.rank or 0, FH.brainrotName(p), c.income) end
                end
            end
        end
    end
    table.sort(raw, function(a, b) if a.value ~= b.value then return a.value > b.value end return a.rank > b.rank end)
    FH.brRaw = raw   -- every brainrot sign currently loaded (auto grab uses it to recognise brainrots)
    local top = {}
    for _, e in ipairs(raw) do   -- the three best that are in other players' bases
        if FH.inOtherBase(e.part, e.pos) then top[#top + 1] = e if #top >= 3 then break end end
    end
    FH.top = top
    best = top[math.clamp(FH.pickIdx or 1, 1, math.max(#top, 1))]
    FH.best = best
    if best then
        best.center = FH.brainrotCenter(best)
        FH.lineTarget = best
    end   -- the line keeps pointing here until a new best is found
    return best
end
local ESP_COLORS = {Color3.fromRGB(255, 214, 90), Color3.fromRGB(205, 190, 255), Color3.fromRGB(235, 165, 115)}   -- #1 gold, #2 lilac, #3 bronze
local function brespText(v, root)
    local e, i = v.entry, v.idx
    local d = root and math.floor((e.pos - root.Position).Magnitude) or nil
    local head = (i == 1 and "★ BEST  " or ("#" .. i .. "  ")) .. (e.name or "Brainrot")
    local sub = (e.income or "")
    if d then
        sub = sub .. "  ·  " .. d .. " studs"
        if S.nearInteract and d <= FH.stealAt() then sub = sub .. '  <font color="rgb(90,230,140)">IN GRAB RANGE</font>' end
    end
    return head .. "\n" .. sub
end
local function refreshBrainrotESP()
    local list = {}
    if S.brainrotEsp then
        pcall(FH.findBest)
        local top = FH.top or {}
        for i = 1, math.min(S.brTop3 and 3 or 1, #top) do   -- the best few brainrots in OTHER bases, in $/s order
            local e = top[i]
            if e.part and e.part.Parent then list[#list + 1] = e end
        end
    end
    FH.target = S.brainrotEsp and FH.best or nil
    local keep = {}
    for i, e in ipairs(list) do keep[e.part] = i end
    for k, v in pairs(brESP) do
        if not keep[k] or not k.Parent then   -- gone (stolen / moved / no longer top) -> remove right away
            for _, it in ipairs(v.items) do pcall(function() it:Destroy() end) end
            brESP[k] = nil
        end
    end
    for i, e in ipairs(list) do
        local v = brESP[e.part]
        if not v then
            local bb = make("BillboardGui", {
                Name = "FlurryBR", Size = UDim2.fromOffset(220, 48), StudsOffset = Vector3.new(0, 5, 0),
                AlwaysOnTop = true, ResetOnSpawn = false, Adornee = e.part, MaxDistance = 1000,
            }, parentGui)
            local tl = make("TextLabel", {
                Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, TextStrokeTransparency = 0, TextColor3 = WHITE,
                Font = Enum.Font.GothamBold, TextSize = 13, TextWrapped = true, RichText = true,
            }, bb)
            v = {items = {bb}, label = tl}
            brESP[e.part] = v
        end
        v.entry, v.idx = e, i
        v.label.TextColor3 = ESP_COLORS[i] or WHITE
        v.label.TextSize = (i == 1) and 15 or 12   -- the best one is bigger
    end
    local _, _, root = getChar()
    for _, v in pairs(brESP) do v.label.Text = brespText(v, root) end
end
task.spawn(function()
    while gui.Parent do
        task.wait(0.2)
        if S.brainrotEsp and next(brESP) then
            pcall(function()
                local _, _, root = getChar()
                for _, v in pairs(brESP) do if v.entry then v.label.Text = brespText(v, root) end end
            end)
        end
    end
end)
do
    local shown, cache = {}, {}   -- [plot] = BillboardGui / {t = time, part = button, holder = model}
    local function isYellow(part)
        local c = part.Color
        return c.R > 0.7 and c.G > 0.55 and c.B < 0.4
    end
    local function findButton(plot)
        local best, holder
        local function take(part, model)
            if part and (not best or part.Position.Y < best.Position.Y) then best, holder = part, model end
        end
        local list = plot:GetDescendants()
        for _, d in ipairs(list) do
            if d:IsA("Model") and d.Name == "PlotBlock" then
                local yellow
                for _, c in ipairs(d:GetDescendants()) do
                    if c:IsA("BasePart") and isYellow(c) then yellow = c break end
                end
                take(yellow or d:FindFirstChild("Hitbox") or d:FindFirstChild("Main") or d:FindFirstChildWhichIsA("BasePart"), d)
            end
        end
        if not best then   -- other layouts: any yellow part that belongs to something called "lock"
            for _, d in ipairs(list) do
                if d:IsA("BasePart") and isYellow(d)
                    and (d.Name:lower():find("lock", 1, true) or d.Parent.Name:lower():find("lock", 1, true)) then
                    take(d, d.Parent)
                end
            end
        end
        return best, holder
    end
    local function timerText(holder)
        for _, d in ipairs(holder:GetDescendants()) do
            if d:IsA("TextLabel") and d.Visible then
                local gui2 = d:FindFirstAncestorWhichIsA("LayerCollector")
                local t = d.Text:gsub("<[^>]+>", "")
                if (not gui2 or gui2.Enabled) and (t:find("%d+%s*[smh]%f[%A]") or t:find("%d+:%d%d")) then return t end
            end
        end
    end
    local function clear()
        for k, bb in pairs(shown) do pcall(function() bb:Destroy() end) shown[k] = nil end
    end
    local function update()
        local plots = Workspace:FindFirstChild("Plots")
        if not plots then clear() return end
        for _, plot in ipairs(plots:GetChildren()) do
            local c = cache[plot]
            if not c or os.clock() - c.t > 5 or (c.part and not c.part.Parent) then
                local part, holder = findButton(plot)
                c = {t = os.clock(), part = part, holder = holder}
                cache[plot] = c
            end
            local bb = shown[plot]
            if c.part then
                if not bb or not bb.Parent then
                    bb = make("BillboardGui", {
                        Name = "FlurryTimer", Size = UDim2.fromOffset(120, 28), StudsOffsetWorldSpace = Vector3.new(0, 4, 0),
                        AlwaysOnTop = true, ResetOnSpawn = false,
                    }, parentGui)
                    make("TextLabel", {
                        Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, TextStrokeTransparency = 0,
                        Font = Enum.Font.GothamBlack, TextSize = 16,
                    }, bb)
                    shown[plot] = bb
                end
                bb.Adornee = c.part
                local t = timerText(c.holder)
                local tl = bb:FindFirstChildOfClass("TextLabel")
                tl.Text = t or "UNLOCKED"
                tl.TextColor3 = t and Color3.fromRGB(255, 225, 80) or Color3.fromRGB(90, 230, 140)
            elseif bb then
                bb:Destroy() shown[plot] = nil
            end
        end
        for plot, bb in pairs(shown) do
            if not plot.Parent then bb:Destroy() shown[plot], cache[plot] = nil, nil end
        end
    end
    function FH.timerRefresh() cache = {} end
    FH.timerCleanup = clear
    task.spawn(function()
        while gui.Parent do
            pcall(update)
            task.wait(0.25)
        end
        clear()
    end)
end
do
    local hooked = setmetatable({}, {__mode = "k"})
    local live = setmetatable({}, {__mode = "k"})
    local stack, sweeping, lastStop = {}, false, 0
    local function skip(a)
        if S.noAnimSelf then return false end
        local c = LP.Character
        return c ~= nil and a:IsDescendantOf(c)
    end
    local function hook(a)
        if hooked[a] then return end
        hooked[a] = true
        live[a] = true
        a.AnimationPlayed:Connect(function(track)
            if S.noAnim and not skip(a) then pcall(function() track:Stop(0) end) end
        end)
    end
    on(Workspace.DescendantAdded, function(d) if d:IsA("Animator") then pcall(hook, d) end end)
    local function work(budget)
        local deadline, n = os.clock() + budget, 0
        while #stack > 0 do
            local inst = table.remove(stack)
            if inst:IsA("Animator") then pcall(hook, inst) end
            for _, c in ipairs(inst:GetChildren()) do stack[#stack + 1] = c end
            n = n + 1
            if n % 64 == 0 and os.clock() > deadline then return end
        end
        sweeping = false
    end
    function FH.noAnimRefresh()
        if S.noAnim then stack, sweeping = {Workspace}, true end
    end
    on(RunService.Heartbeat, function()
        if not S.noAnim then return end
        if sweeping then work(0.004) end
        local now = os.clock()
        if now - lastStop > 0.3 then
            lastStop = now
            for a in pairs(live) do
                if a.Parent and not skip(a) then
                    local ok, tracks = pcall(a.GetPlayingAnimationTracks, a)
                    if ok then for _, t in ipairs(tracks) do pcall(function() t:Stop(0) end) end end
                end
            end
        end
    end)
end
local BAD_STATES = {
    [Enum.HumanoidStateType.Ragdoll] = true,
    [Enum.HumanoidStateType.FallingDown] = true,
    [Enum.HumanoidStateType.PlatformStanding] = true,
    [Enum.HumanoidStateType.Physics] = true,
}
FH.FLY_WORDS = {"fly", "flight", "carpet", "jetpack", "glider", "hover", "broom", "cloud", "rocket", "heli", "propeller", "balloon", "wing", "parachute", "drone"}
FH.MOVER_CLASSES = {BodyVelocity = true, BodyForce = true, BodyThrust = true, BodyGyro = true, BodyPosition = true, LinearVelocity = true,
    VectorForce = true, AlignPosition = true, AlignOrientation = true, BodyAngularVelocity = true, AngularVelocity = true}
function FH.isFlyName(n)
    n = n:lower():gsub("[^%a]", "")
    for _, w in ipairs(FH.FLY_WORDS) do if n:find(w, 1, true) then return true end end
    return false
end
FH.flyToolCache = setmetatable({}, {__mode = "k"})
function FH.flyItem(force)
    local now = os.clock()
    if not force and FH.flyCheckAt and now - FH.flyCheckAt < 0.1 then return now < (FH.flyUntil or 0) end
    FH.flyCheckAt = now
    local char, flying = LP.Character, false
    if char then
        for _, t in ipairs(char:GetChildren()) do
            if t:IsA("Tool") then
                local c = FH.flyToolCache[t]
                if c == nil then
                    c = FH.isFlyName(t.Name)
                    if not c then
                        for _, d in ipairs(t:GetDescendants()) do if FH.MOVER_CLASSES[d.ClassName] then c = true break end end
                    end
                    FH.flyToolCache[t] = c
                end
                if c then flying = true break end
            end
        end
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum and hum:GetState() == Enum.HumanoidStateType.Flying then flying = true end
    end
    if flying then FH.flyUntil = now + 0.6 end   -- short latch so it never flickers
    return now < (FH.flyUntil or 0)
end
function FH.flyNow(force) return S.flyItems and FH.flyItem(force) end
local RAGDOLL_WORDS = {"ragdoll", "stun", "knock", "faint", "stagger"}
local function ragdollName(n)
    n = n:lower()
    for _, w in ipairs(RAGDOLL_WORDS) do if n:find(w, 1, true) then return true end end
    return false
end
local hitBox, ragSeen = nil, 0
local function markRagdoll() ragSeen = os.clock() end
local function hideHitbox() if hitBox then hitBox.Visible = false end end
function FH.updateHitbox(char)
    if os.clock() - ragSeen >= 0.35 then hideHitbox() return end
    local root = char:FindFirstChild("HumanoidRootPart")
    if not root then return end
    if not hitBox or hitBox.Parent ~= root then
        if hitBox then pcall(function() hitBox:Destroy() end) end
        hitBox = Instance.new("BoxHandleAdornment")
        hitBox.Name = "FlurryHitbox"
        hitBox.Adornee = root
        hitBox.AlwaysOnTop = true
        hitBox.ZIndex = 5
        hitBox.Color3 = A1
        hitBox.Transparency = 0.4
        hitBox.Parent = root
    end
    local ok, cf, size = pcall(function() return char:GetBoundingBox() end)
    if ok then
        hitBox.CFrame = root.CFrame:ToObjectSpace(cf)
        hitBox.Size = size
    else
        hitBox.CFrame, hitBox.Size = CFrame.new(), root.Size
    end
    hitBox.Visible = true
end
local arLast, ctrlT = 0, 0
local function antiRagdoll(char, hum)
    if FH.flyNow() or os.clock() < (FH.selfRagUntil or 0) then
        if not FH.flyWas then
            FH.flyWas = true
            pcall(function()
                hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
                hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
                hum:SetStateEnabled(Enum.HumanoidStateType.Physics, true)
            end)
        end
        hideHitbox()
        return
    end
    FH.flyWas = false
    local serverNow = Workspace:GetServerTimeNow()
    local ragEnd = LP:GetAttribute("RagdollEndTime")
    if type(ragEnd) == "number" and ragEnd > serverNow then
        markRagdoll()
        LP:SetAttribute("RagdollEndTime", serverNow)
    end
    pcall(function()
        hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
        hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
        hum:SetStateEnabled(Enum.HumanoidStateType.Physics, false)
    end)
    if BAD_STATES[hum:GetState()] or hum.PlatformStand then
        markRagdoll()
        hum.PlatformStand = false
        hum:ChangeState(hum.FloorMaterial ~= Enum.Material.Air and Enum.HumanoidStateType.Running or Enum.HumanoidStateType.Freefall)
        local cam = Workspace.CurrentCamera
        if cam and cam.CameraSubject ~= hum then cam.CameraSubject = hum end
    end
    local root = char:FindFirstChild("HumanoidRootPart")
    if root and root.Anchored and not S.anchor then root.Anchored = false end
    if not hum.AutoRotate then hum.AutoRotate = true end
    if hum.WalkSpeed < 1 and not S.anchor then hum.WalkSpeed = 16 end
    if hum.UseJumpPower then
        if hum.JumpPower < 1 then hum.JumpPower = 50 end
    elseif hum.JumpHeight < 0.5 then
        hum.JumpHeight = 7.2
    end
    FH.updateHitbox(char)
    if root and os.clock() - ragSeen < 0.6 then
        local v = root.AssemblyLinearVelocity
        if Vector3.new(v.X, 0, v.Z).Magnitude > 45 or v.Y > 45 then
            root.AssemblyLinearVelocity = Vector3.new(0, math.min(v.Y, 0), 0)
        end
        root.AssemblyAngularVelocity = Vector3.zero
        if root.CFrame.UpVector.Y < 0.6 then   -- knocked flat / spinning: stand you straight back up, same facing
            local look = root.CFrame.LookVector
            local h = Vector3.new(look.X, 0, look.Z)
            if h.Magnitude < 0.1 then local u = root.CFrame.UpVector h = Vector3.new(u.X, 0, u.Z) end
            if h.Magnitude > 0.1 then
                local p = root.Position + Vector3.new(0, 1.2, 0)
                root.CFrame = CFrame.lookAt(p, p + h)
            end
        end
        if hum.Sit then hum.Sit = false end
        local t = os.clock()
        if t - ctrlT > 0.25 then
            ctrlT = t
            pcall(function()
                local ps = LP:FindFirstChild("PlayerScripts")
                local pm = ps and ps:FindFirstChild("PlayerModule")
                if pm then require(pm):GetControls():Enable() end
            end)
        end
    end
    local now = os.clock()
    if now - arLast < 0.05 then return end
    arLast = now
    for _, holder in ipairs({char, hum}) do
        for name, v in pairs(holder:GetAttributes()) do
            if v == true and ragdollName(name) then markRagdoll() holder:SetAttribute(name, false) end
        end
    end
    if FH.arChar ~= char or now - (FH.arListAt or 0) > 0.5 then   -- the part list is rebuilt twice a second, not scanned 20x a second
        FH.arChar, FH.arListAt, FH.arList = char, now, {}
        for _, d in ipairs(char:GetDescendants()) do
            if d:IsA("Motor6D") or d:IsA("BallSocketConstraint") or (d:IsA("BoolValue") and ragdollName(d.Name)) then
                FH.arList[#FH.arList + 1] = d
            end
        end
    end
    for _, d in ipairs(FH.arList) do
        if not d.Parent then
        elseif d:IsA("Motor6D") then
            if not d.Enabled then d.Enabled = true markRagdoll() end
        elseif d:IsA("BallSocketConstraint") then
            if d.Enabled then d.Enabled = false markRagdoll() end
        elseif d:IsA("BoolValue") and d.Value and ragdollName(d.Name) then
            markRagdoll()
            d.Value = false
        end
    end
end
do
    local active = false
    function FH.ragCam(char, hum)
        local cam = Workspace.CurrentCamera
        if not cam then return end
        local rag = BAD_STATES[hum:GetState()] or hum.PlatformStand or (os.clock() - ragSeen < 0.35)
        if rag then
            local body = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
                or char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
            if body and cam.CameraSubject ~= body then
                cam.CameraSubject = body
                active = true
            end
        elseif active then
            active = false
            cam.CameraSubject = hum
        end
    end
end
on(RunService.Stepped, function()
    if not S.antiRagdoll or os.clock() < (FH.selfRagUntil or 0) or FH.flyNow() then return end
    local _, hum, root = getChar()
    if not (hum and root) or hum.Health <= 0 then return end
    if BAD_STATES[hum:GetState()] or hum.PlatformStand then
        markRagdoll()
        hum.PlatformStand = false
        hum:ChangeState(hum.FloorMaterial ~= Enum.Material.Air and Enum.HumanoidStateType.Running or Enum.HumanoidStateType.Freefall)
    end
    if root.Anchored and not S.anchor then root.Anchored = false end
end)
on(RunService.Stepped, function()
    local sp, hum, root = FH.bypassSpeed, FH.bypassHum, FH.bypassRoot
    if not sp or not hum or not root or not root.Parent or hum.Health <= 0 or S.anchor then return end
    if os.clock() < (FH.flashUntil or 0) or (FH.flyNow() and not carrying) then return end
    local md = hum.MoveDirection
    if md.Magnitude > 0.05 then
        local v = root.AssemblyLinearVelocity
        root.AssemblyLinearVelocity = Vector3.new(md.X * sp, v.Y, md.Z * sp)
    end
end)
local hookedChars = setmetatable({}, {__mode = "k"})
function FH.hookCharacter(char)
    if hookedChars[char] then return end
    hookedChars[char] = true
    local hum = char:WaitForChild("Humanoid", 5)
    if not hum then return end
    hum.StateChanged:Connect(function(_, new)
        if S.antiRagdoll and os.clock() >= (FH.selfRagUntil or 0) and BAD_STATES[new] and not FH.flyNow(true) then
            markRagdoll()
            pcall(function()
                hum.PlatformStand = false
                hum:ChangeState(Enum.HumanoidStateType.GettingUp)
            end)
        end
    end)
    hum.HealthChanged:Connect(function(h)
        if S.antiDie and not manualDeath and h < hum.MaxHealth then
            pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false) end)   -- block the death state the instant health drops, not next frame
            if h >= 0 then pcall(function() hum.Health = hum.MaxHealth end) end   -- catches an instant kill straight to 0, not just a graze above 0
        end
    end)
    local function guard(d, isNew)
        if isNew and S.antiRagdoll and os.clock() >= (FH.selfRagUntil or 0) and d.Parent and d.Parent:IsA("BasePart") and not d:FindFirstAncestorOfClass("Tool")
            and not FH.flyNow(true) and not FH.isFlyName(d.Name)
            and (d:IsA("BodyVelocity") or d:IsA("BodyForce") or d:IsA("BodyThrust") or d:IsA("LinearVelocity")
                or d:IsA("VectorForce") or d:IsA("BodyAngularVelocity") or d:IsA("AngularVelocity")) then
            markRagdoll()
            task.defer(function() pcall(function() d:Destroy() end) end)
            return
        end
        if d:IsA("Motor6D") then
            d:GetPropertyChangedSignal("Enabled"):Connect(function()
                if S.antiRagdoll and os.clock() >= (FH.selfRagUntil or 0) and not d.Enabled then markRagdoll() d.Enabled = true end
            end)
        elseif d:IsA("BallSocketConstraint") then
            if S.antiRagdoll and os.clock() >= (FH.selfRagUntil or 0) then if d.Enabled then markRagdoll() end d.Enabled = false end
        elseif d:IsA("BoolValue") and ragdollName(d.Name) then
            d:GetPropertyChangedSignal("Value"):Connect(function()
                if S.antiRagdoll and os.clock() >= (FH.selfRagUntil or 0) and d.Value then markRagdoll() d.Value = false end
            end)
        end
    end
    for _, d in ipairs(char:GetDescendants()) do guard(d) end
    char.DescendantAdded:Connect(function(d) guard(d, true) end)
    for _, holder in ipairs({char, hum}) do
        holder.AttributeChanged:Connect(function(name)
            if S.antiRagdoll and os.clock() >= (FH.selfRagUntil or 0) and ragdollName(name) and holder:GetAttribute(name) == true then
                markRagdoll()
                holder:SetAttribute(name, false)
            end
        end)
    end
end
if LP.Character then task.spawn(FH.hookCharacter, LP.Character) end
on(LP.CharacterAdded, function(c) task.spawn(FH.hookCharacter, c) end)
on(UIS.JumpRequest, function()
    local _, hum, root = getChar()
    if not (hum and root) then return end
    if FH.flyNow() then return end
    local power = S.jumpOn and math.min(S.jump, 80) or 50   -- jump power never above 80
    local v = root.AssemblyLinearVelocity
    if S.infJump then
        if S.bypass then
            root.AssemblyLinearVelocity = Vector3.new(v.X, power, v.Z)
        else
            hum:ChangeState(Enum.HumanoidStateType.Jumping)
        end
    elseif S.bypass and S.jumpOn and hum.FloorMaterial ~= Enum.Material.Air then
        root.AssemblyLinearVelocity = Vector3.new(v.X, power, v.Z)
    end
end)
on(LP.Idled, function()
    if S.antiAfk then
        VirtualUser:CaptureController()
        VirtualUser:ClickButton2(Vector2.new())
    end
end)
local origLight = {
    Brightness = Lighting.Brightness, ClockTime = Lighting.ClockTime, GlobalShadows = Lighting.GlobalShadows,
    Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient, FogEnd = Lighting.FogEnd, FogStart = Lighting.FogStart,
}
local function restoreLight(keys)
    for _, k in ipairs(keys) do pcall(function() Lighting[k] = origLight[k] end) end
end
local spectating
function FH.fpsBoost()
    notify("Boosting FPS...")
    task.spawn(function()
        pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Level01 end)
        Lighting.GlobalShadows = false
        for i, d in ipairs(Workspace:GetDescendants()) do
            if d:IsA("BasePart") then d.Material = Enum.Material.SmoothPlastic d.CastShadow = false
            elseif d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Smoke") or d:IsA("Fire") then d.Enabled = false end
            if i % 500 == 0 then task.wait() end
        end
        notify("FPS boost applied")
    end)
end
local origLag
pcall(function() origLag = settings().Network.IncomingReplicationLag end)
local lagStart, lastLagValue = os.clock(), nil
local lagWasCarrying = false
function FH.lagWanted()
    if FH.lagFresh then FH.lagFresh = false lagWasCarrying = false end   -- new pickup: restart the pulse
    if not S.lagOn then lagWasCarrying = false return false end
    if os.clock() - (FH.spawnAt or -1e9) < 3 then lagWasCarrying = false return false end   -- no lag while you are respawning
    if os.clock() < (FH.flashUntil or 0) + 1.5 then lagWasCarrying = false return false end
    local char, hum = getChar()
    if not hum or hum.Health <= 0 then lagWasCarrying = false return false end
    if not lagWasCarrying then
        lagWasCarrying = true
        lagStart = os.clock()   -- pulse starts fresh at the moment of pickup
    end
    if S.lagPulse then
        local onT = math.max(tonumber(S.lagOnTime) or 0.12, 0.01)
        local offT = math.max(tonumber(S.lagOffTime) or 0.2, 0.01)
        return ((os.clock() - lagStart) % (onT + offT)) < onT
    end
    return true
end
local lagWarned, lagOkNotified = false, false
function FH.setIncomingLag(v)
    pcall(function() settings().Network.IncomingReplicationLag = v end)
    local ok, cur = pcall(function() return settings().Network.IncomingReplicationLag end)
    if ok and type(cur) == "number" and math.abs(cur - v) < 0.001 then return true end
    if sethiddenproperty then   -- some executors only allow it as a hidden property
        pcall(function() sethiddenproperty(settings().Network, "IncomingReplicationLag", v) end)
        local ok2, cur2 = pcall(function() return settings().Network.IncomingReplicationLag end)
        if ok2 and type(cur2) == "number" and math.abs(cur2 - v) < 0.001 then return true end
        if gethiddenproperty then
            local ok3, cur3 = pcall(function() return (gethiddenproperty(settings().Network, "IncomingReplicationLag")) end)
            if ok3 and type(cur3) == "number" and math.abs(cur3 - v) < 0.001 then return true end
        end
    end
    local okC, curC = pcall(function() return settings().Network.IncomingReplicationLag end)
    if okC and type(curC) == "number" and v > 0 and curC > 0.001 and curC < v then
        FH.lagCap = curC
        return true
    end
    return false
end
local lagVerify = 0
local applyLag
function applyLag()
    local rest = origLag or 0
    local value = FH.lagWanted() and math.clamp(S.lagAmount, 0.0001, 1000) or rest
    local now = os.clock()
    if now - lagVerify > 0.5 then
        lagVerify = now
        local ok, cur = pcall(function() return settings().Network.IncomingReplicationLag end)
        if ok and type(cur) == "number" and lastLagValue and math.abs(cur - lastLagValue) > 0.001 then
            lastLagValue = nil
        end
    end
    if value == lastLagValue then return end   -- only touch the setting when it changes
    lastLagValue = value
    local ok = FH.setIncomingLag(value)
    if ok and value ~= rest and not lagOkNotified then
        lagOkNotified = true
        notify("Packet lagger active")
    end
    if ok and FH.lagCap and value ~= rest then
        notify(string.format("Roblox caps the lag at %.2fs - higher numbers can't go past that", FH.lagCap))
        FH.lagCap = nil
    end
    if not ok and value ~= rest and not lagWarned then
        lagWarned = true
        notify("Lag blocked: your executor can't change network settings")
    end
end
on(LP.CharacterRemoving, function() lastLagValue = nil lagWasCarrying = false FH.setIncomingLag(origLag or 0) end)
local macro = {frames = {}, recording = false, playing = false, token = 0, t0 = 0, last = 0, jumpFlag = false}
local macroRecBtn, macroPlayBtn, macroInfo
local MACRO_STEP, MACRO_MAX = 0.05, 12000   -- sample every 0.05s, cap the recording length
function FH.macroUI()
    if macroRecBtn then macroRecBtn.Text = macro.recording and "⏹ Stop Recording" or "🔴 Start Recording" end
    if macroPlayBtn then macroPlayBtn.Text = macro.playing and "⏹ Stop Playback" or "▶ Play Recording" end
    if macroInfo then
        local n = #macro.frames
        macroInfo.Text = string.format("Saved: %d frames  ·  %.1f sec", n, n > 0 and macro.frames[n].t or 0)
    end
end
function FH.macroStopRec()
    if not macro.recording then return end
    macro.recording = false
    FH.macroUI()
    notify(#macro.frames > 1 and "Recording saved" or "Recording too short")
end
function FH.macroStopPlay()
    if not macro.playing then return end
    macro.token = macro.token + 1
    macro.playing = false
    local _, hum, root = getChar()
    if hum and root then hum:MoveTo(root.Position) end
    FH.macroUI()
end
function FH.macroStartRec()
    FH.macroStopPlay()
    macro.frames, macro.recording = {}, true
    macro.t0, macro.last, macro.jumpFlag = os.clock(), -1, false
    FH.macroUI()
    notify("Recording... move around, then press Stop")
end
function FH.macroPlay()
    if #macro.frames < 2 then notify("Record something first") return end
    FH.macroStopRec()
    if macro.playing then return end
    local _, hum0, root0 = getChar()
    if not (hum0 and root0) then return end
    if S.anchor then
        S.anchor = false
        root0.Anchored = false
        for _, r in ipairs(renderers) do r() end
    end
    if running then stopRun() end
    macro.token = macro.token + 1
    local token = macro.token
    macro.playing = true
    FH.macroUI()
    notify("Playing recording")
    task.spawn(function()
        local frames = macro.frames
        local last = frames[#frames].t
        while macro.playing and macro.token == token do
            local _, h, r = getChar()
            if not (h and r) then break end
            local off = Vector3.zero
            if S.macroRelative then
                off = r.Position - frames[1].pos
            else
                r.AssemblyLinearVelocity = Vector3.zero
                r.CFrame = CFrame.new(frames[1].pos)
            end
            local t0, i = os.clock(), 1
            while macro.playing and macro.token == token do
                local _, h2, r2 = getChar()
                if not (h2 and r2) then break end
                local t = os.clock() - t0
                if t >= last then break end
                while i < #frames and frames[i + 1].t <= t do
                    i = i + 1
                    if frames[i].jump then h2.Jump = true end
                end
                local cur, nxt = frames[i], frames[math.min(i + 1, #frames)]
                local want = cur.pos + off
                if (r2.Position - want).Magnitude > 12 then
                    r2.CFrame = CFrame.new(want) * (r2.CFrame - r2.CFrame.Position)
                end
                h2:MoveTo(nxt.pos + off)
                task.wait(0.03)
            end
            if not S.macroLoop then break end
            task.wait(0.1)
        end
        if macro.token == token then
            macro.playing = false
            local _, h3, r3 = getChar()
            if h3 and r3 then h3:MoveTo(r3.Position) end
            FH.macroUI()
            notify("Playback finished")
        end
    end)
end
on(UIS.JumpRequest, function() if macro.recording then macro.jumpFlag = true end end)
on(LP.CharacterAdded, function() FH.macroStopPlay() end)
on(RunService.Heartbeat, function()
    if not macro.recording then return end
    local _, hum, root = getChar()
    if not (hum and root) then return end
    local now = os.clock() - macro.t0
    if now - macro.last < MACRO_STEP then return end
    macro.last = now
    local jumped = macro.jumpFlag or hum.Jump
    macro.jumpFlag = false
    table.insert(macro.frames, {t = now, pos = root.Position, jump = jumped})
    if #macro.frames >= MACRO_MAX then FH.macroStopRec() end
end)
section(pMacro, "Recorder")
label(pMacro, "Press record, move around, press stop. Play repeats it hands-free.")
macroRecBtn = button(pMacro, "🔴 Start Recording", function()
    if macro.recording then FH.macroStopRec() else FH.macroStartRec() end
end)
macroPlayBtn = button(pMacro, "▶ Play Recording", function()
    if macro.playing then FH.macroStopPlay() else FH.macroPlay() end
end)
toggle(pMacro, "Play From My Current Spot", "macroRelative")
toggle(pMacro, "Loop Playback", "macroLoop")
macroInfo = label(pMacro, "")
button(pMacro, "Clear Recording", function()
    FH.macroStopPlay()
    macro.recording, macro.frames = false, {}
    FH.macroUI()
    notify("Recording cleared")
end)
FH.macroUI()
section(pMain, "Movement")
toggle(pMain, "Bypass Mode", "bypass")
toggle(pMain, "Speed", "speedOn", function(v) if not v then local _, h = getChar() if h then h.WalkSpeed = 16 end end end)
slider(pMain, "Walk Speed", "speed", 16, 150)
section(pMain, "Camera / Float")
toggle(pMain, "Camera Noclip", "camNoclip", function(v) if not v then FH.camRestore() end end)
toggle(pMain, "Float", "float")
slider(pMain, "Float Height", "floatHeight", 1, 40)
section(FH.pSteal, "Steal")
toggle(FH.pSteal, "Auto Grab", "grab2", function() if FH.g3 then FH.g3.stop() end end)
toggle(FH.pSteal, "Extra Steal Reach", "extraReach")
slider(FH.pSteal, "Steal Reach", "reachDist", 5, 22)
toggle(FH.pSteal, "Carry Speed", "carryOn", function(v) if not v then local _, h = getChar() if h then h.WalkSpeed = 16 end end end)
slider(FH.pSteal, "Speed From", "carrySpeed", 16, 150)
slider(FH.pSteal, "Speed Until", "carrySpeed2", 16, 150)
slider(FH.pSteal, "Studs Before Speeding Up", "carryDelay", 0, 100)
slider(FH.pSteal, "Studs To Reach It", "carryRamp", 1, 150)
section(FH.pSteal, "Base Slow")   -- tap the title to minimize / open this group
toggle(FH.pSteal, "Slow Down Near Base", "baseSlow")
slider(FH.pSteal, "Slow Down Speed", "slowSpeed", 1, 150)
toggle(FH.pSteal, "Show Slow Down Area", "slowZone")
slider(FH.pSteal, "Slow Down Width", "slowSide", 0, 150)
section(FH.pSteal, "Packet Lagger")   -- tap the title to minimize / open this group
toggle(FH.pSteal, "Packet Lagger", "lagOn", function() FH.lagFresh = true end)
slider(FH.pSteal, "Power", "lagAmount", 0, 1)
toggle(FH.pSteal, "Loop", "lagPulse", function(v)
    FH.lagFresh = true
    if v and not S.lagOn then S.lagOn = true for _, r in ipairs(renderers) do r() end end   -- the loop needs the lagger running
end)
slider(FH.pSteal, "On Time", "lagOnTime", 0.01, 5)
slider(FH.pSteal, "Off Time", "lagOffTime", 0.01, 5)
section(pMain, "Jump")
toggle(pMain, "Jump Power", "jumpOn", function(v) if not v then local _, h = getChar() if h then h.JumpPower = 50 end end end)
slider(pMain, "Jump Power", "jump", 50, 300)
toggle(pMain, "Infinite Jump", "infJump")
section(pMain, "Safety")
toggle(pMain, "Anti Die", "antiDie", function(v)
    if not v then
        local _, h = getChar()
        if h then pcall(function() h:SetStateEnabled(Enum.HumanoidStateType.Dead, true) end) end
    end
end)
toggle(pMain, "Anti Ragdoll", "antiRagdoll", function(v)
    if not v then
        local _, h = getChar()
        if h then pcall(function()
            h:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
            h:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
            h:SetStateEnabled(Enum.HumanoidStateType.Physics, true)
        end) end
    end
end)
toggle(pMain, "Anchor", "anchor", function(v)
    local _, _, r = getChar()
    if r then r.Anchored = v end
end)
do
function FH.flashRecover()
    for _, delay in ipairs({0.2, 0.6, 1.2, 2.0, 3.0}) do
        task.wait(delay)
        pcall(function()
            local char, hum = getChar()
            local root = char and char:FindFirstChild("HumanoidRootPart")
            if not (char and hum and root and hum.Health > 0) then return end
            if not S.anchor then
                if root.Anchored then root.Anchored = false end
                if hum.WalkSpeed < 1 then hum.WalkSpeed = 16 end
            end
            if hum.PlatformStand then hum.PlatformStand = false end
            if hum.Sit then hum.Sit = false end
            if not hum.AutoRotate then hum.AutoRotate = true end
            local st = hum:GetState()
            if st == Enum.HumanoidStateType.Physics or st == Enum.HumanoidStateType.PlatformStanding
                or st == Enum.HumanoidStateType.FallingDown or st == Enum.HumanoidStateType.Ragdoll then
                hum:ChangeState(Enum.HumanoidStateType.GettingUp)
            end
            local ps = LP:FindFirstChild("PlayerScripts")
            local pm = ps and ps:FindFirstChild("PlayerModule")
            if pm then require(pm):GetControls():Enable() end
        end)
    end
end
function FH.onFlashUsed()
    FH.flashUntil = os.clock() + 2.5
    task.spawn(FH.flashRecover)
end
local hooked = setmetatable({}, {__mode = "k"})
local function hookTool(t)
    if not t:IsA("Tool") or hooked[t] then return end
    hooked[t] = true
    t.Activated:Connect(function()
        local n = (t.Name:lower():gsub("[%s_%-]", ""))
        if n:find("flash", 1, true) and not n:find("flashlight", 1, true) then FH.onFlashUsed() end
    end)
end
local function hookChar(c)
    for _, t in ipairs(c:GetChildren()) do hookTool(t) end
    c.ChildAdded:Connect(hookTool)
end
if LP.Character then hookChar(LP.Character) end
on(LP.CharacterAdded, hookChar)
end
FH.setupLine = function()
    local old = parentGui:FindFirstChild("FlurryLine")
    if old then old:Destroy() end
    FH.lineGui = make("ScreenGui", {Name = "FlurryLine", ResetOnSpawn = false, IgnoreGuiInset = true}, parentGui)
    local line = make("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = A1, BorderSizePixel = 0, Visible = false}, FH.lineGui)
    on(RunService.RenderStepped, function()
        local t, cam = FH.lineTarget, Workspace.CurrentCamera
        local char = LP.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if not (t and cam and root) then line.Visible = false return end
        local size = cam.ViewportSize
        local A, B = cam.CFrame:PointToObjectSpace(root.Position), cam.CFrame:PointToObjectSpace(t.center or t.pos)
        local NEAR = -0.5   -- camera looks down -Z
        if A.Z > NEAR and B.Z > NEAR then line.Visible = false return end   -- both behind the camera: nothing to draw
        if A.Z > NEAR then A = A + (B - A) * ((NEAR - A.Z) / (B.Z - A.Z))
        elseif B.Z > NEAR then B = A + (B - A) * ((NEAR - A.Z) / (B.Z - A.Z)) end
        local a3 = cam:WorldToViewportPoint(cam.CFrame:PointToWorldSpace(A))
        local b3 = cam:WorldToViewportPoint(cam.CFrame:PointToWorldSpace(B))
        local a, b = Vector2.new(a3.X, a3.Y), Vector2.new(b3.X, b3.Y)
        do
            local m = 60
            local t0, t1, dx, dy = 0, 1, b.X - a.X, b.Y - a.Y
            local function clip(pn, qn)
                if pn == 0 then return qn >= 0 end
                local r = qn / pn
                if pn < 0 then if r > t1 then return false elseif r > t0 then t0 = r end
                else if r < t0 then return false elseif r < t1 then t1 = r end end
                return true
            end
            if not (clip(-dx, a.X + m) and clip(dx, size.X + m - a.X) and clip(-dy, a.Y + m) and clip(dy, size.Y + m - a.Y)) then
                line.Visible = false return
            end
            a, b = Vector2.new(a.X + dx * t0, a.Y + dy * t0), Vector2.new(a.X + dx * t1, a.Y + dy * t1)
        end
        local d = b - a
        line.Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2)
        line.Size = UDim2.fromOffset(d.Magnitude, 3)
        line.Rotation = math.deg(math.atan2(d.Y, d.X))
        line.Visible = true
    end)
end
FH.setupLine()
section(pVis, "ESP")
toggle(pVis, "Player ESP", "esp", refreshESP)
toggle(pVis, "Brainrot ESP", "brainrotEsp", function() refreshBrainrotESP() end)
toggle(pVis, "Brainrot ESP: Top 3", "brTop3", function() refreshBrainrotESP() end)
label(pVis, "The base-unlock list in the corner always shows, on or off.")
function FH.nearestPlayer()
    local _, _, root = getChar()
    if not root then return nil end
    local best, bestD
    for _, pl in ipairs(Players:GetPlayers()) do
        if pl ~= LP and pl.Character then
            local r = pl.Character:FindFirstChild("HumanoidRootPart")
            if r then
                local d = (r.Position - root.Position).Magnitude
                if not bestD or d < bestD then best, bestD = pl, d end
            end
        end
    end
    return best, bestD
end
function FH.clickGui(btn)
    if not btn then return false end
    return (pcall(function()
        if getconnections then
            for _, c in ipairs(getconnections(btn.MouseButton1Click)) do pcall(function() c:Fire() end) end
        elseif firesignal then
            firesignal(btn.MouseButton1Click)
        else
            btn.MouseButton1Click:Fire()   -- works on some executors even though this signal isn't normally fireable from a script
        end
    end))
end
function FH.findAdminButton(patterns, exclude)
    local roots = {}
    pcall(function() table.insert(roots, LP.PlayerGui) end)
    if parentGui and parentGui ~= LP.PlayerGui then table.insert(roots, parentGui) end
    for _, root in ipairs(roots) do
        local ok, list = pcall(function() return root:GetDescendants() end)
        if ok then
            for _, d in ipairs(list) do
                if (d:IsA("TextButton") or d:IsA("ImageButton")) and d.Visible then
                    local t = (d.Text or ""):lower()
                    local skip = false
                    if exclude then
                        for _, ex in ipairs(exclude) do if t:find(ex, 1, true) then skip = true break end end
                    end
                    if not skip then
                        for _, pat in ipairs(patterns) do
                            if t:find(pat, 1, true) then return d end
                        end
                    end
                end
            end
        end
    end
end
function FH.findAPOpener()
    local pg = LP:FindFirstChildOfClass("PlayerGui")
    if not pg then return end
    local backup
    for _, d in ipairs(pg:GetDescendants()) do
        if d:IsA("GuiButton") and not d:IsDescendantOf(gui) then
            local words = {d.Name, d.Parent and d.Parent.Name or ""}
            if d:IsA("TextButton") then table.insert(words, d.Text) end
            for _, c in ipairs(d:GetChildren()) do
                if c:IsA("TextLabel") then table.insert(words, c.Text) end
            end
            for _, w in ipairs(words) do
                local t = w:lower():gsub("<[^>]+>", "")
                if t == "ap" or t:find("admin", 1, true) then
                    local shown, node = true, d
                    while node and node ~= pg do
                        if (node:IsA("GuiObject") and not node.Visible) or (node:IsA("ScreenGui") and not node.Enabled) then shown = false end
                        node = node.Parent
                    end
                    if shown then return d end
                    backup = backup or d
                end
            end
        end
    end
    return backup
end
function FH.pressButton(b)
    if getconnections then
        for _, name in ipairs({"MouseButton1Click", "Activated", "MouseButton1Down", "MouseButton1Up"}) do
            local ok, list = pcall(function() return getconnections(b[name]) end)
            if ok and list and #list > 0 then
                for _, c in ipairs(list) do pcall(function() c:Fire() end) end
                return true
            end
        end
    end
    if firesignal then
        return (pcall(firesignal, b.MouseButton1Click)) and (pcall(firesignal, b.Activated))
    end
    return false
end
function FH.sendChat(msg)
    local sent = false
    pcall(function()
        local tcs = game:GetService("TextChatService")
        local channel = tcs.TextChannels:FindFirstChild("RBXGeneral") or tcs.TextChannels:FindFirstChildOfClass("TextChannel")
        if channel then channel:SendAsync(msg) sent = true end
    end)
    if not sent then
        pcall(function()
            local events = game:GetService("ReplicatedStorage"):FindFirstChild("DefaultChatSystemChatEvents")
            local say = events and events:FindFirstChild("SayMessageRequest")
            if say then say:FireServer(msg, "All") sent = true end
        end)
    end
    return sent
end
function FH.doChatCommand(cmdWord, cmdLabel)
    local target = FH.nearestPlayer()
    if not target then notify("Admin Panel: no other player nearby") return end
    if FH.sendChat(";" .. cmdWord .. " " .. target.Name) then
        notify(cmdLabel .. " -> " .. target.Name)
    else
        notify("Admin Panel: couldn't send the chat command")
    end
end
section(pMisc, "Key")
do
    local keyLbl = label(pMisc, "Time left: ...")
    keyLbl.TextColor3, keyLbl.Font, keyLbl.TextSize = WHITE, Enum.Font.GothamBold, 14
    task.spawn(function()
        while gui.Parent do
            pcall(function()
                local env = (getgenv and getgenv()) or _G
                local left = env.FlurryKeyLeft and env.FlurryKeyLeft()
                if not left then keyLbl.Text = "Time left: no key" return end
                if left == math.huge then
                    keyLbl.Text, keyLbl.TextColor3 = "Time left: Lifetime", Color3.fromRGB(110, 235, 150)
                    return
                end
                left = math.max(0, math.floor(left))
                keyLbl.Text = string.format("Time left: %d:%02d:%02d", left // 3600, (left % 3600) // 60, left % 60)
                keyLbl.TextColor3 = left < 300 and Color3.fromRGB(255, 120, 120) or WHITE   -- red in the last 5 minutes
            end)
            task.wait(1)
        end
    end)
end
section(pMisc, "Config")
toggle(pMisc, "Auto Load Saved Config", "autoLoad")
button(pMisc, "Save Config", function()
    notify(saveConfig() and "Config saved" or "Executor can't save files")
end)
button(pMisc, "Load Config", function()
    if loadConfig(true) then
        S.anchor = false
        S.lagOn = false   -- lagger only runs while carrying a brainrot
        lastLagValue = nil
        for _, r in ipairs(renderers) do r() end
        refreshESP()
        FH.timerRefresh() FH.noAnimRefresh()
        applyLag()
        notify("Config loaded")
    else
        notify("No saved config found")
    end
end)
button(pMisc, "Delete Saved Config", function()
    if delfile and isfile and isfile(CONFIG_FILE) then pcall(delfile, CONFIG_FILE) notify("Config deleted")
    else notify("No saved config to delete") end
end)
local function unload()
    if FH.g3 then pcall(FH.g3.stop) end
    FH.kickGuard = false
    FH.reachAlive = false
    if FH.reachRestore then pcall(FH.reachRestore) end
    if FH.stopSpeedEnforcer then FH.stopSpeedEnforcer() end
    if FH.ag and FH.ag.release then FH.ag.release() end
    FH.interactRelease(0)
    for _, c in ipairs(conns) do c:Disconnect() end
    for _, o in pairs(espObjects) do for _, i in pairs(o) do pcall(function() i:Destroy() end) end end
    for _, v in pairs(brESP) do for _, i in ipairs(v.items) do pcall(function() i:Destroy() end) end end
    if FH.lineGui then FH.lineGui:Destroy() end
    if FH.timerCleanup then pcall(FH.timerCleanup) end
    macro.recording = false
    FH.macroStopPlay()
    stopRun()
    endHold()
    S.lagOn = false
    lastLagValue = nil
    applyLag()
    restoreLight({"Brightness", "ClockTime", "GlobalShadows", "Ambient", "OutdoorAmbient", "FogEnd", "FogStart"})
    local _, hum, root = getChar()
    if root then root.Anchored = false end
    if hum then
        hum.WalkSpeed = 16 hum.JumpPower = 50 Workspace.CurrentCamera.CameraSubject = hum
        pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Dead, true) end)
    end
    Workspace.CurrentCamera.FieldOfView = 70
    pcall(function() StarterGui:SetCore("ResetButtonCallback", true) end)
    if hitBox then pcall(function() hitBox:Destroy() end) end
    if FH.restoreReach then pcall(FH.restoreReach) end
    if FH.zoneCleanup then pcall(FH.zoneCleanup) end
    if FH.floatCleanup then pcall(FH.floatCleanup) end
    if FH.camRestore then FH.camRestore() end
    gui:Destroy()
end
section(pMisc, "Script")
button(pMisc, "Unload Script", unload)
local promptCache = setmetatable({}, {__mode = "k"})
function FH.promptInfo(p)
    local now = os.clock()
    local c = promptCache[p]
    if c and now - c.t < 0.5 then return c end   -- prompt type cache refreshes 2x as often
    local sell = isSellType(p)
    c = {t = now, sell = sell, grab = (not sell) and isGrabType(p)}
    promptCache[p] = c
    return c
end
local MAX_STEAL_TARGETS, PREARM_RANGE = 1, 25
local steal = {t = {}, w = nil}
local stealTried = setmetatable({}, {__mode = "k"})
local origHold = setmetatable({}, {__mode = "k"})
local armed = setmetatable({}, {__mode = "k"})
local stealList, stealListT, stealErrT = {}, 0, 0
local function stealEnd()
    for p, t in pairs(steal.t) do
        if t.hold then pcall(function() p:InputHoldEnd() end) end
    end
    if steal.w then FH.stopWatch(steal.w) end
    steal.t, steal.w = {}, nil
end
function FH.stealSuccess()
    stealEnd()
    FH.pickupStarted()
    notify("Stolen ✓")
    if S.autoReturn and not running then task.defer(function() startRun() end) end
end
game:GetService("ProximityPromptService").PromptTriggered:Connect(function(p, plr)
    if plr ~= LP or holding or verifying or FH.ih then return end
    if FH.skipPrompt and FH.skipPrompt(p) then return end   -- coin shop / fuse machine
    local ok, c = pcall(FH.promptInfo, p)
    if not (ok and c and c.grab) then return end
    local h = {}
    FH.startWatch(h)
    task.spawn(function()
        local deadline = os.clock() + 1.5
        while os.clock() < deadline do
            if h.gained or not p.Parent or not p.Enabled then break end
            task.wait(0.05)
        end
        FH.stopWatch(h)
        if h.gained or not p.Parent or not p.Enabled then FH.pickupStarted() end
    end)
end)
function FH.armPrompt(p)
    if armed[p] then return end
    armed[p] = true
    if origHold[p] == nil then origHold[p] = p.HoldDuration end
    pcall(function()
        p.MaxActivationDistance = math.max(p.MaxActivationDistance, STEAL_RANGE)
        p.RequiresLineOfSight = false
        p.HoldDuration = 0
    end)
end
function FH.refreshStealList()
    local list = {}
    for p in pairs(prompts) do
        if p.Parent and p.Enabled then
            local pos = promptPos(p)
            if pos and FH.promptInfo(p).grab and isOthers(p, pos) then list[#list + 1] = p end
        end
    end
    stealList = list
end
function FH.runAutoSteal(hum, root, cands, anyGrab)
    local now = os.clock()
    if anyGrab and #cands == 0 and next(steal.t) == nil then
        for k in pairs(stealTried) do stealTried[k] = nil end   -- all tried: start another round
    end
    for p, t in pairs(steal.t) do
        local pos = p.Parent and p.Enabled and promptPos(p)
        if not pos then
            if (t.fired > 0 or t.hold) and steal.w then FH.stealSuccess() return end
            if t.hold then pcall(function() p:InputHoldEnd() end) end
            steal.t[p] = nil
        elseif (pos - root.Position).Magnitude > STEAL_RANGE + 3 then
            if t.hold then pcall(function() p:InputHoldEnd() end) end
            steal.t[p] = nil
        elseif now - t.arrived > 2.5 then
            stealTried[p] = now
            if t.hold then pcall(function() p:InputHoldEnd() end) end
            steal.t[p] = nil
        end
    end
    if steal.w and steal.w.gained then FH.stealSuccess() return end
    table.sort(cands, function(x, y) return x.d < y.d end)
    local count = 0
    for _ in pairs(steal.t) do count = count + 1 end
    for _, c in ipairs(cands) do
        if count >= MAX_STEAL_TARGETS then break end
        if not steal.t[c.p] then
            steal.t[c.p] = {arrived = now, fired = 0, last = 0, hold = nil}
            count = count + 1
        end
    end
    if count == 0 then
        if steal.w then FH.stopWatch(steal.w) steal.w = nil end
        return
    end
    if not steal.w then steal.w = {} FH.startWatch(steal.w) end
    carryUntil = math.max(carryUntil, now + 1.5)
    if S.autoPotion then
        FH.tryPotion()
        if now < potionUntil then return end
    end
    for p, t in pairs(steal.t) do
        FH.armPrompt(p)
        local oh = origHold[p] or 0
        pcall(function()
            p.HoldDuration = t.hold and oh or 0
            p.RequiresLineOfSight = false
        end)
        if t.hold then
            if now - t.hold > math.max(oh, 0.1) + 0.3 then
                pcall(function() p:InputHoldEnd() end)
                t.hold, t.fired = nil, 0
            end
        elseif fireproximityprompt and t.fired < 30 then
            if now - t.last >= 0.05 then
                t.last = now
                t.fired = t.fired + 1
                pcall(fireproximityprompt, p)
            end
        else
            t.hold = now
            pcall(function() p.HoldDuration = oh p:InputHoldBegin() end)
        end
    end
end
function FH.stealStep(hum, root)
    local now = os.clock()
    if carrying or S.anchor or hum.Health <= 0 then
        if steal.w or next(steal.t) then stealEnd() end
        return
    end
    if now - stealListT > 0.25 then stealListT = now FH.refreshStealList() end
    local rp = root.Position
    local cands, anyGrab = {}, false
    for i = 1, #stealList do
        local p = stealList[i]
        if p.Parent and p.Enabled then
            local pos = promptPos(p)
            if pos then
                local d = (pos - rp).Magnitude
                if d <= PREARM_RANGE then FH.armPrompt(p) end
                if d <= STEAL_RANGE then
                    anyGrab = true
                    local tr = stealTried[p]
                    if not (tr and now - tr < 2.5) then cands[#cands + 1] = {p = p, d = d} end
                end
            end
        end
    end
    FH.runAutoSteal(hum, root, cands, anyGrab)
end
FH.setupAutoSelf = function()   -- own function so it adds no top-level locals
    local TINY_WAIT, RAG_WAIT = FH.TINY_COOLDOWN or 60, 30   -- seconds; match your panel's real cooldowns
    local RAG_TIME = 4   -- seconds Anti Ragdoll steps aside so your own ragdoll can happen
    local lastTiny, lastRag = -1e9, -1e9
    local function resumeHold(p, pos, afterSeconds)
        task.delay(afterSeconds, function()
            if p and p.Parent and p.Enabled and not FH.ih and not carrying then
                FH.interactHoldBegin(p, pos)
            end
        end)
    end
    local function onInteract(p, plr)
        if plr ~= LP or not (S.autoTinySelf or S.autoRagdollSelf) then return end
        if FH.skipPrompt(p) then return end
        local info, pos = FH.promptInfo(p), promptPos(p)
        if not (info.grab and pos) then return end
        local owner = ownerPlayer(p, pos)
        if owner == LP or FH.inMyBase(p, pos) then return end   -- never for your own brainrots
        local now = os.clock()
        if S.autoTinySelf and now - lastTiny >= TINY_WAIT then
            lastTiny = now
            task.spawn(function()
                FH.sendChat(";tiny " .. LP.Name)   -- says  ;tiny <your username>  in chat
            end)
            resumeHold(p, pos, 0.6)
        end
        if S.autoRagdollSelf and now - lastRag >= RAG_WAIT then
            lastRag = now
            FH.selfRagUntil = now + RAG_TIME
            if not FH.sendChat(";ragdoll " .. LP.Name) then notify("Couldn't send the ragdoll command") end
            resumeHold(p, pos, RAG_TIME + 0.3)
        end
    end
    FH.autoSelfNow = function()
        local now = os.clock()
        if S.autoTinySelf and now - lastTiny >= TINY_WAIT then
            lastTiny = now
            task.spawn(function() FH.sendChat(";tiny " .. LP.Name) end)
        end
        if S.autoRagdollSelf and now - lastRag >= RAG_WAIT then
            lastRag = now
            FH.selfRagUntil = now + RAG_TIME
            task.spawn(function() FH.sendChat(";ragdoll " .. LP.Name) end)   -- says  ;ragdoll <your username>
        end
    end
    local PPS = game:GetService("ProximityPromptService")
    on(PPS.PromptButtonHoldBegan, onInteract)   -- hold prompts: as the hold starts
    on(PPS.PromptTriggered, onInteract)         -- instant prompts
end
FH.setupAutoSelf()
function FH.weldedBrainrot(root)
    local char = root.Parent
    for _, m in ipairs(char:GetChildren()) do
        if m:IsA("Model") and m:FindFirstChildOfClass("AnimationController") then return true end
    end
    for _, j in ipairs(root:GetJoints()) do
        if j:IsA("JointInstance") or j:IsA("WeldConstraint") then
            local other = j.Part0 == root and j.Part1 or j.Part0
            local m = other and not other:IsDescendantOf(char) and other:FindFirstAncestorOfClass("Model")
            if m and m:FindFirstChildOfClass("AnimationController") then return true end
        end
    end
    return false
end
on(game:GetService("ProximityPromptService").PromptTriggered, function(p, plr)
    if plr ~= LP or FH.skipPrompt(p) then return end
    local pos = promptPos(p)
    local _, _, myRoot = getChar()
    if pos and myRoot and (pos - myRoot.Position).Magnitude <= 22 and (FH.hasGrabWord(p) or (FH.promptInfo(p).grab and FH.canSteal(p, pos))) and not FH.inMyBase(p, pos) then
        FH.pickupStarted()
    end
end)
FH.ihCool = setmetatable({}, {__mode = "k"})
FH.tries = setmetatable({}, {__mode = "k"})
function FH.interactRelease(cool)
    local h = FH.ih
    if not h then return end
    FH.ih = nil
    if h.conn then h.conn:Disconnect() end
    FH.stopWatch(h)
    pcall(function() h.p:InputHoldEnd() end)
    if h.early and not h.ok then carrying = false end   -- not holding anything
    if not h.ok then FH.fired[h.p] = nil end   -- didn't pick it up: it may try again while you are still next to it
    if h.ok then
        FH.tries[h.p] = nil
    elseif h.loop then   -- looping: next cycle uses the other method (real hold <-> fireproximityprompt), restarted straight away
        FH.tries[h.p] = (FH.tries[h.p] or 0) + 1
        cool = cool or 0
    else   -- two tries, then wait before the next two
        FH.tries[h.p] = (FH.tries[h.p] or 0) + 1   -- next attempt uses the other press method
        cool = cool or 0.4
    end
    FH.ihCool[h.p] = os.clock() + (cool or 0)
end
function FH.grabNow(p)
    fire(p)
    if getconnections then
        pcall(function()
            for _, sig in ipairs({p.PromptButtonHoldBegan, p.Triggered}) do
                for _, c in ipairs(getconnections(sig)) do
                    if c.Function then task.spawn(pcall, c.Function) end
                end
            end
        end)
    end
end
FH.pbCache = setmetatable({}, {__mode = "k"})
function FH.promptButton(p)
    local c = FH.pbCache[p]
    if c and c.Parent then return c end
    local pg = LP:FindFirstChildOfClass("PlayerGui")
    local a = p.Parent
    if not pg or not a then return nil end
    for _, g in ipairs(pg:GetDescendants()) do
        if g:IsA("BillboardGui") then
            local ad = g.Adornee
            if ad and (ad == a or a:IsDescendantOf(ad) or ad:IsDescendantOf(a)) then
                for _, b in ipairs(g:GetDescendants()) do
                    if b:IsA("GuiButton") then FH.pbCache[p] = b return b end
                end
            end
        end
    end
    return nil
end
function FH.buttonPoint(btn)   -- where the round interact button sits on the screen (viewport pixels)
    local cam = workspace.CurrentCamera
    if not cam then return nil end
    local vp = cam.ViewportSize
    local abs = btn.AbsolutePosition + btn.AbsoluteSize / 2
    local bb = btn:FindFirstAncestorOfClass("BillboardGui")
    local ad = bb and bb.Adornee
    local pos
    if ad then
        if ad:IsA("BasePart") then pos = ad.Position elseif ad:IsA("Attachment") then pos = ad.WorldPosition
        elseif ad:IsA("Model") then pos = ad:GetPivot().Position end
    end
    local proj
    if pos then
        local v, on = cam:WorldToViewportPoint(pos + (bb and bb.StudsOffsetWorldSpace or Vector3.zero))
        if on and v.Z > 0 then proj = Vector2.new(v.X, v.Y) end
    end
    if abs.X > 0 and abs.Y > 0 and abs.X < vp.X and abs.Y < vp.Y and (not proj or (abs - proj).Magnitude < 150) then return abs end
    return proj
end
function FH.uiPress(p, down)   -- press / release the game's own round interact button like a real finger would
    local btn = FH.promptButton(p)
    if not btn then return false end
    pcall(function()
        local VIM = game:GetService("VirtualInputManager")
        if down then
            local pt = FH.buttonPoint(btn)
            if pt then FH.vimPt = pt VIM:SendTouchEvent(7, 0, pt.X, pt.Y) end
        elseif FH.vimPt then
            VIM:SendTouchEvent(7, 2, FH.vimPt.X, FH.vimPt.Y)
            FH.vimPt = nil
        end
    end)
    if not getconnections then return true end
    local fake = {UserInputType = Enum.UserInputType.Touch, UserInputState = down and Enum.UserInputState.Begin or Enum.UserInputState.End,
        KeyCode = Enum.KeyCode.Unknown, Position = Vector3.new(btn.AbsolutePosition.X, btn.AbsolutePosition.Y, 0), Delta = Vector3.zero}
    local sigs = down and {btn.InputBegan} or {btn.InputEnded}
    local any = false
    for _, sig in ipairs(sigs) do
        pcall(function()
            for _, c in ipairs(getconnections(sig)) do
                if c.Function then any = true task.spawn(pcall, c.Function, fake) end
            end
        end)
    end
    return any
end
function FH.interactHoldBegin(p, pos, loopMode)   -- returns true only if an attempt was really started (loopMode: real hold only, cancelled by interactStep before it completes while you are far away)
    if FH.ih or S.anchor or LP:GetAttribute("Stealing") == true or (carrying and os.clock() - (FH.pickupAt or 0) < 6) then return false end   -- Auto Steal merely scanning/verifying a DIFFERENT prompt no longer blocks this
    if os.clock() < (FH.ihCool[p] or 0) or steal.t[p] or FH.manualHeld[p] then return false end   -- never fight a hold you started yourself by hand
    local oh = origHold[p] or FH.hd[p] or p.HoldDuration
    local h = {p = p, t0 = os.clock(), oh = oh, mine = FH.inMyBase(p, pos), loop = loopMode, steal = (not loopMode) or FH.hasGrabWord(p)}
    FH.startWatch(h)
    h.conn = p.Triggered:Connect(function() h.trig = h.trig or os.clock() end)
    local ok = pcall(function()
        FH.selfMark[p] = true
        p.RequiresLineOfSight = false
        p.HoldDuration = oh
        p.Exclusivity = Enum.ProximityPromptExclusivity.AlwaysShow   -- a hidden prompt ignores presses
        task.delay(0.06, function()   -- give it a moment to show, then press
            if FH.ih ~= h then return end
            if loopMode then
                pcall(function() p:InputHoldBegin() end)   -- a real press-and-hold on the interaction button
            elseif (FH.tries[p] or 0) % 2 == 1 and fireproximityprompt then
                fire(p)   -- instant fire: no hold, no distance, no line of sight, no camera needed
            else
                pcall(function() p:InputHoldBegin() end)
            end
        end)
    end)
    if ok then
        FH.ih = h
    else   -- executor blocks hold input: fall back to a normal fire
        h.conn:Disconnect() FH.stopWatch(h)
        if loopMode then return false end   -- a plain fire would pick it up from far away
        fire(p)
    end
    return true
end
function FH.interactStep(hum, root)
    local h = FH.ih
    if not h then return end
    local p, now = h.p, os.clock()
    if not (S.autoInteract or S.nearInteract) or S.anchor or hum.Health <= 0 then FH.interactRelease(0.4) return end
    local pos = p.Parent and p.Enabled and promptPos(p)
    if h.gained or (h.trig and not h.loop) or not pos or LP:GetAttribute("Stealing") == true then
        local mine = h.mine
        h.ok = true
        FH.interactRelease(1.5)
        if h.steal then if mine then notify("Picked up ✓") else FH.stealSuccess() end end   -- only a steal button counts as a pickup
        return
    end
    if h.loop then
        local d = (pos - root.Position).Magnitude
        local R = FH.stealAt()
        FH.apCharged = d <= R
        if d > R + 1 and not FH.manualHeld[p] then FH.interactRelease(0) return end   -- you walked away: let go and wait for the next one
        if h.trig and now - h.trig > 0.3 then FH.interactRelease(0) return end
        if not h.trig and not FH.manualHeld[p] and now - h.t0 >= math.max(S.grabHold or 1.2, h.oh + 0.1) then FH.interactRelease(0) return end   -- one hold = 1.2 s, then the next cycle starts
    end
    if (pos - root.Position).Magnitude > p.MaxActivationDistance + 3
        or (h.trig and now - h.trig > 1.5)               -- triggered but nothing was picked up: let go and retry
        or now - h.t0 > math.max(h.oh * 3 + 3, 5) then   -- held far too long
        FH.interactRelease(0.4)
    end
end
function FH.canSteal(p, pos)
    local t = (p.ActionText .. " " .. p.ObjectText):lower()
    if t:find("buy", 1, true) or t:find("purchase", 1, true) or t:find("$", 1, true) then return false end
    return t:find("steal", 1, true) ~= nil or FH.inOtherBase(p, pos)
end
function FH.interact(p, pos, grab)
    if grab and not FH.isOthers(p, pos) then return end   -- auto grab never touches your own / loose brainrots
    local nr = FH.stealAt()
    if S.nearInteract and nr > p.MaxActivationDistance then
        pcall(function() p.MaxActivationDistance = nr end)   -- so the prompt really accepts the bigger range
    end
    if grab then
        FH.interactHoldBegin(p, pos)
    else
        fire(p)
    end
end
FH.pgDone = 0
function FH.progressDone() end
do   -- a confirmed pickup (Auto Steal / hold steal) flashes the bar to 100%
    local ss, op = FH.stealSuccess, FH.onPickedUp
    FH.stealSuccess = function(...) FH.progressDone() return ss(...) end
    FH.onPickedUp = function(...) FH.progressDone() return op(...) end
end
FH.APPROACH_FAR = 190   -- the best brainrot's Steal button is reachable from 0 to 190 studs
function FH.stealAt() return math.clamp(tonumber(S.nearRange) or 12, 10, 15) end   -- the auto grab starts from 20 studs away (fixed, no setting)
FH.fired = setmetatable({}, {__mode = "k"})
function FH.approachStepOld(hum, root)
    local now = os.clock()
    FH.apLoopOn = false
    if not S.nearInteract or hum.Health <= 0 or S.anchor then
        FH.approach, FH.apCharged = nil, false
        if FH.ih and FH.ih.loop then FH.interactRelease(0) end
        return
    end
    local busy = carrying or LP:GetAttribute("Stealing") == true   -- holding a brainrot: no more steal buttons, everything else still works
    local R = FH.stealAt()   -- 10-15 studs
    local rp = root.Position
    local h = FH.ih
    if h and h.loop then
        local pos = h.p.Parent and promptPos(h.p)
        if not pos or (pos - rp).Magnitude > R + 1 then
            FH.interactRelease(0)
            FH.approach, FH.apCharged = nil, false
        else
            FH.apLoopOn, FH.apCharged = true, true
            return
        end
    end
    if now - (FH.apScanAt or 0) > 0.1 then
        FH.apScanAt = now
        for p in pairs(FH.apTried) do   -- the potion is allowed again once you have left that brainrot
            local pos = p.Parent and promptPos(p)
            if not pos or (pos - rp).Magnitude > R + 25 then FH.apTried[p] = nil end
        end
        local target, bestD = nil, R
        for p in pairs(prompts) do
            if p.Parent and p.Enabled then
                local pos = promptPos(p)
                if pos then
                    local d = (pos - rp).Magnitude
                    if d <= bestD then
                        local isSteal = FH.hasGrabWord(p)
                        if not (busy and isSteal) and not FH.grabSkipped(p) then
                            bestD, target = d, {p = p, pos = pos, d = d, steal = isSteal}
                        end
                    end
                end
            end
        end
        local changed = (FH.approach and FH.approach.p) ~= (target and target.p)
        FH.approach = target
        if changed and S.reachOn and FH.applyReach then FH.applyReach() end
    end
    local a = FH.approach
    if not a then FH.apCharged = false return end
    if not (a.p.Parent and a.p.Enabled) then FH.approach = nil return end
    a.pos = promptPos(a.p) or a.pos
    a.d = (a.pos - rp).Magnitude
    a.frac = math.clamp(1 - a.d / R, 0, 1)
    if a.d > R then FH.approach, FH.apCharged = nil, false return end
    pcall(function()
        if FH.targetReach then a.p.MaxActivationDistance = FH.targetReach(a.p, a.d) end   -- so the prompt really accepts you from 10-15 studs
        a.p.RequiresLineOfSight = false
    end)
    if a.steal and not busy and S.interactPotion and not FH.apTried[a.p] then
        FH.apTried[a.p] = true
        FH.tryPotion()
    end
    if os.clock() < potionUntil then return end
    if S.holdLoop == false or FH.manualHeld[a.p] then FH.apCharged = false return end
    FH.apLoopOn, FH.apCharged = true, true
    if FH.ih then return end
    if FH.holdTime(a.p) <= 0.05 then   -- instant prompt: fires once per cycle
        FH.interactHoldBegin(a.p, a.pos)
    else                                -- real hold: S.grabHold seconds (1.2), released, then the nearest one again
        FH.interactHoldBegin(a.p, a.pos, true)
    end
end
function FH.approachStep() end   -- the old stepper is parked (FH.approachStepOld); Auto Grab v3 below runs on its own loop
do
    local ag = {set = setmetatable({}, {__mode = "k"}), shown = setmetatable({}, {__mode = "k"}), state = "starting", wasBusy = false}
    FH.ag = ag
    local PPS = game:GetService("ProximityPromptService")
    function ag.track(d) if d:IsA("ProximityPrompt") then ag.set[d] = true end end
    on(Workspace.DescendantAdded, ag.track)
    on(Workspace.DescendantRemoving, function(d) ag.set[d] = nil ag.shown[d] = nil end)
    task.spawn(function()
        local i = 0
        for _, d in ipairs(Workspace:GetDescendants()) do
            ag.track(d)
            i = i + 1
            if i % 1500 == 0 then task.wait() end
        end
    end)
    on(PPS.PromptShown, function(p) ag.shown[p] = true ag.set[p] = true end)
    on(PPS.PromptHidden, function(p) ag.shown[p] = nil end)
    on(PPS.PromptShown, function(p)
        if ag.shown[p] and not ag.cur and ag.step then ag.scanAt = 0 pcall(ag.step) end
    end)
    on(PPS.PromptTriggered, function(p, plr) if plr == LP then ag.lastTrig = {p = p, t = os.clock()} end end)
    function ag.where(p)
        local par = p.Parent
        if par then
            if par:IsA("BasePart") then return par.Position end
            if par:IsA("Attachment") then return par.WorldPosition end
        end
        local ok, pos = pcall(promptPos, p)
        if ok and pos then return pos end
        if par and par:IsA("Model") then
            local ok2, cf = pcall(function() return par:GetPivot() end)
            if ok2 and cf then return cf.Position end
        end
        return nil
    end
    function ag.label(p)
        return (p.ObjectText ~= "" and p.ObjectText) or (p.ActionText ~= "" and p.ActionText) or p.Name
    end
    function ag.isSteal(p) return ((p.ActionText or ""):lower()):find("steal", 1, true) ~= nil end
    function ag.signSays(p)   -- true = your base, false = someone else's, nil = no sign found
        local node = p
        while node and node ~= Workspace do
            local sign = node:FindFirstChild("PlotSign")
            local yours = sign and sign:FindFirstChild("YourBase")
            if yours then return yours.Enabled and true or false end
            node = node.Parent
        end
        return nil
    end
    function ag.isMine(p, pos)   -- CERTAINLY yours
        local sg = ag.signSays(p)
        if sg ~= nil then return sg end
        local ok, owner = pcall(ownerPlayer, p, pos or Vector3.zero)
        return ok and owner == LP
    end
    function ag.isOthers(p, pos)   -- shown to be another player's
        local sg = ag.signSays(p)
        if sg ~= nil then return not sg end
        local ok, owner = pcall(ownerPlayer, p, pos or Vector3.zero)
        if ok and owner == LP then return false end
        if ag.isSteal(p) then return true end
        if pos and FH.inMyBase(p, pos) then return false end
        if pos and FH.inOtherBase(p, pos) then return true end
        return ok and owner ~= nil and owner ~= LP
    end
    function ag.why(p, pos, busy)
        if not p.Enabled then return "button disabled" end
        if not FH.hasGrabWord(p) then return "no steal text" end
        if busy then return "you are carrying one" end
        if ag.shown[p] and ag.isSteal(p) then   -- the Steal bubble on your screen: valid unless it is certainly yours
            return ag.isMine(p, pos) and "yours" or nil
        end
        if FH.grabSkipped(p) then return "blocked word" end
        if not ag.isOthers(p, pos) then return "not another player's" end
        if not FH.isBrainrotPrompt(p, pos) then return "not a brainrot" end
        return nil
    end
    function ag.release()
        local c = ag.cur
        if not c then return end
        ag.cur = nil
        local p = c.p
        if FH.touch or S.mobileGrab then pcall(FH.uiPress, p, false) end   -- let go of the game's own button
        pcall(function() p:InputHoldEnd() end)
        pcall(function() p.HoldDuration = FH.holdTime(p) end)   -- the button's real hold time always comes back
        FH.apCharged = false
    end
    function ag.begin(p)
        local hold = (FH.holdTime(p) or 0) + 0.08   -- the button's own hold time (no extra 1.2 s wait)
        ag.cur = {p = p, t0 = os.clock(), hold = hold}
        pcall(function()
            p.RequiresLineOfSight = false
            p.Exclusivity = Enum.ProximityPromptExclusivity.AlwaysShow   -- a hidden prompt ignores presses
            local need = FH.stealAt() + 5
            if p.MaxActivationDistance < need then p.MaxActivationDistance = need end
            p.HoldDuration = FH.holdTime(p)   -- an earlier instant fire may have left it at 0
            FH.selfMark[p] = true
        end)
        pcall(function() p:InputHoldBegin() end)   -- the same call the on-screen button makes: its hold ring fills up
        pcall(FH.grabNow, p)   -- and tell the game right away, the same frame
        if FH.touch or S.mobileGrab then pcall(FH.uiPress, p, true) end   -- phones: press the game's own interact button too
    end
    function ag.onPickup()
        ag.force = 0
        ag.release()
        ag.lastP, ag.nextAt, ag.pickedAt = nil, os.clock() + 0.3, os.clock()
        FH.approach = nil
        for p in pairs(FH.apTried) do FH.apTried[p] = nil end
        ag.state = "picked up - reset"
    end
    do
        local origPickup = FH.pickupStarted
        FH.pickupStarted = function(...)
            local r = origPickup(...)
            pcall(ag.onPickup)
            return r
        end
    end
    function FH.resetGrab()   -- wipes everything Auto Grab remembers, so the next brainrot starts from a clean slate
        pcall(ag.release)
        pcall(function() if FH.interactRelease then FH.interactRelease() end end)
        ag.cur, ag.lastP, ag.nextAt, ag.scanAt, ag.force, ag.wasBusy, ag.pickedAt = nil, nil, 0, 0, 0, false, nil
        FH.approach, FH.ih, FH.apCharged = nil, nil, false
        for p in pairs(FH.apTried) do FH.apTried[p] = nil end
        for p in pairs(FH.manualHeld) do FH.manualHeld[p] = nil end
        for p in pairs(FH.ihCool) do FH.ihCool[p] = nil end
        for p in pairs(lastFire) do lastFire[p] = nil end
        FH.pbCache = setmetatable({}, {__mode = "k"})
        ag.state = "reset"
    end
    on(LP.CharacterAdded, function()   -- new life: nothing carries over
        FH.resetGrab()
        ag.nextAt = os.clock() + 0.5
    end)
    function ag.step()
        local now = os.clock()
        local forcing = now < (ag.force or 0)   -- the dock's STEAL button: grab the nearest one now, even with Auto Grab off
        local _, hum, root = getChar()
        if not ((S.nearInteract or forcing) and hum and root and hum.Health > 0 and not S.anchor) then
            ag.release()
            FH.approach = nil
            ag.state = (S.nearInteract or forcing) and "waiting (no character)" or "OFF"
            return
        end
        local R, rp = FH.stealAt(), root.Position
        local busy = carrying or LP:GetAttribute("Stealing") == true
        if ag.wasBusy and not busy then   -- delivered / dropped / died: ready for the next brainrot
            ag.lastP, ag.nextAt, ag.force, forcing = nil, now + 0.3, 0, false
            for p in pairs(FH.apTried) do FH.apTried[p] = nil end
        end
        ag.wasBusy = busy
        if busy then   -- holding a brainrot: nothing to grab until it is delivered
            ag.release()
            FH.approach = nil
            ag.force = 0
            ag.state = "carrying a brainrot"
            return
        end
        local c = ag.cur
        if c then
            local p = c.p
            local pos = p.Parent and p.Enabled and ag.where(p)
            if not pos then                                           -- gone / switched off
                ag.release() ag.nextAt = 0
            elseif (pos - rp).Magnitude > R + 8 and not ag.shown[p] then   -- you walked away
                ag.release() ag.state = "walked away - waiting for the next one"
                return
            elseif now - (c.chk or 0) > 0.4 and (function() c.chk = now return ag.isMine(p, pos) end)() then   -- re-check the owner
                ag.release() ag.nextAt = now + 0.5 ag.state = "that one is yours - skipped"
                return
            elseif now - c.t0 >= c.hold then                          -- a hold round finished but you are not carrying it yet:
                pcall(function() p:InputHoldEnd() p:InputHoldBegin() end)   -- press again in the same frame, never let go
                if FH.touch or S.mobileGrab then pcall(FH.uiPress, p, false) pcall(FH.uiPress, p, true) end
                pcall(FH.grabNow, p)
                c.t0 = now
                c.rounds = (c.rounds or 0) + 1
                ag.state = string.format("%s holding... round %d", ag.label(p), c.rounds + 1)
                FH.apCharged = true
                return
            else
                if now - (c.fireAt or 0) > 0.1 then c.fireAt = now pcall(fire, p) end
                local trig = ag.lastTrig and ag.lastTrig.p == p and ag.lastTrig.t >= c.t0
                ag.state = string.format("%s %.1f/%.1fs%s (2 attempts)", ag.label(p), now - c.t0, c.hold, trig and " ✓" or "")
                FH.apCharged = true
                return
            end
        end
        if now < (ag.nextAt or 0) or (FH.touch and now - (ag.scanAt or 0) < 0.05) then return end
        ag.scanAt = now
        local best, bestPos, bestD = nil, nil, math.huge
        local nearP, nearD, nearWhy
        local nTracked = 0
        local function consider(p, shown)
            if not p.Parent or not p.Enabled then return end
            local pos = ag.where(p)
            if not pos and not shown then return end
            local d = pos and (pos - rp).Magnitude or 0
            nTracked = nTracked + 1
            if not shown and d > R then
                if d <= R + 10 and FH.hasGrabWord(p) then
                    pcall(function() if p.MaxActivationDistance < R + 3 then p.MaxActivationDistance = R + 3 end end)
                end
                return
            end
            local w = ag.why(p, pos, false)
            if not nearD or d < nearD then nearP, nearD, nearWhy = p, d, w or "OK" end
            if not w and d < bestD then best, bestPos, bestD = p, pos, d end
        end
        for p in pairs(ag.set) do consider(p, ag.shown[p]) end
        if not best then
            FH.approach, ag.lastP = nil, nil
            for p in pairs(FH.apTried) do FH.apTried[p] = nil end   -- potion is allowed again at the next brainrot
            if nearP then
                ag.state = string.format("skipping %s (%d studs): %s", ag.label(nearP), math.floor(nearD), nearWhy)
            else
                ag.state = string.format("no button within %d studs (%d tracked)", R, nTracked)
            end
            return
        end
        FH.approach = {p = best, pos = bestPos, d = bestD, frac = math.clamp(1 - bestD / R, 0, 1), steal = true}
        ag.lastP = best
        if S.interactPotion and not FH.apTried[best] then   -- Giant Potion: once per brainrot, before the hold
            FH.apTried[best] = true
            FH.tryPotion()
        end
        if os.clock() < potionUntil then ag.state = "using Giant Potion first" return end
        if FH.manualHeld[best] then ag.state = "you are holding it yourself" return end
        if FH.ih then ag.state = "another hold is running" return end
        ag.begin(best)
    end
    on(RunService.Heartbeat, function()
        local ok, err = pcall(ag.step)
        if not ok then
            pcall(ag.release)
            ag.state = "error: " .. tostring(err):sub(1, 40)
            if os.clock() - (ag.errAt or 0) > 5 then
                ag.errAt = os.clock()
                notify("Auto Grab error: " .. tostring(err):sub(1, 70))
            end
        end
    end)
end
function FH.holdTime(p) return origHold[p] or FH.hd[p] or p.HoldDuration end
function FH.progressStep() end
local espTimer, lagTimer, scanTimer, speedTouched = 0, 0, 0, false
local lastSafe   -- last solid ground position, used to rescue you from the void
on(RunService.Heartbeat, function(dt)
    local char, hum, root = getChar()
    if S.fullbright then
        Lighting.Brightness, Lighting.ClockTime, Lighting.GlobalShadows = 2, 14, false
        Lighting.Ambient, Lighting.OutdoorAmbient = Color3.fromRGB(200, 200, 200), Color3.fromRGB(200, 200, 200)
    end
    if S.noFog then Lighting.FogEnd, Lighting.FogStart = 1e9, 1e9 end
    if S.fovOn then Workspace.CurrentCamera.FieldOfView = S.fov end
    if S.esp and root then
        for pl, o in pairs(espObjects) do
            local r = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart")
            if r and o[3] then o[3].Text = string.format("%s [%dm]", pl.DisplayName, (root.Position - r.Position).Magnitude) end
        end
    end
    espTimer = espTimer + dt
    if espTimer > 0.6 then espTimer = 0 if S.brainrotEsp then pcall(refreshBrainrotESP) end end
    lagTimer = lagTimer + dt
    if lagTimer > (S.lagPulse and 0 or 0.05) then lagTimer = 0 if S.lagOn or (lastLagValue and lastLagValue ~= (origLag or 0)) then applyLag() end end   -- also puts the connection back to normal after you switch the lagger off   -- the on / off loop is checked every frame
    if not (hum and root) then return end
    FH.updateHold(root)
    if os.clock() - (FH.spawnAt or -1e9) < 3 then   -- a new life: no speed tricks, boosts or auto grabbing until it has settled
        FH.bypassSpeed, FH.stealTarget, FH.forceSpeed = nil, nil, nil
        return
    end
    local stealing = LP:GetAttribute("Stealing") == true or FH.weldedBrainrot(root)   -- game flag, or a brainrot attached to you
    if stealing then
        for k in pairs(FH.apTried) do FH.apTried[k] = nil end   -- really holding a brainrot (game flag / welded): the next one gets its own single attempt
        if not carrying then FH.pickupStarted() end
        carryEnd = os.clock() + 90
    elseif FH.wasStealing then
        carrying = false
    elseif carrying and LP:GetAttribute("Stealing") == false and os.clock() - (FH.pickupAt or 0) > 1.5 then
        carrying = false   -- the game says you are not holding one
    end
    FH.wasStealing = stealing
    if carrying and not stealing and home then
        local dx, dz = root.Position.X - home.X, root.Position.Z - home.Z
        if (math.sqrt(dx * dx + dz * dz) < 12 and os.clock() - (FH.pickupAt or 0) > 2) or os.clock() > carryEnd or hum.Health <= 0 then
            carrying = false
            notify("Delivered - speed back to normal")
        end
    end
    local lagNow = S.lagOnPickup   -- 24/7 while the Packet Lagger switch is on, with or without a brainrot
    if lagNow and not FH.autoLag then
        FH.autoLag = {lagOn = S.lagOn, lagAmount = S.lagAmount}
        S.lagOn = true   -- strength is NOT changed: it stays at whatever you set
        lagStart = os.clock()
        lastLagValue = nil
        for _, r in ipairs(renderers) do r() end
    elseif not lagNow and FH.autoLag then
        S.lagOn = FH.autoLag.lagOn
        FH.autoLag = nil
        lastLagValue = nil
        applyLag()   -- put the connection back to normal right away
        for _, r in ipairs(renderers) do r() end
    end
    if carrying and S.carryOn and not FH.walkOff then
        FH.walkOff = {speedOn = S.speedOn}
        S.speedOn = false
        for _, r in ipairs(renderers) do r() end
    elseif (not carrying or not S.carryOn) and FH.walkOff then
        S.speedOn = FH.walkOff.speedOn
        FH.walkOff = nil
        for _, r in ipairs(renderers) do r() end
    end
    if carrying and not FH.autoSlow then
        FH.autoSlow = {prev = S.baseSlow}
        S.baseSlow = true
        for _, r in ipairs(renderers) do r() end
    elseif not carrying and FH.autoSlow then
        S.baseSlow = FH.autoSlow.prev
        FH.autoSlow = nil
        for _, r in ipairs(renderers) do r() end
    end
    local ts = FH.targetSpeed()
    local nearHome, slowSpeed = false, math.clamp(S.slowSpeed or BASE_SLOW_SPEED, 1, 150)
    if S.baseSlow and home and not S.anchor then
        local facing, x0, x1, zFar, zNear = FH.slowRect()
        local rel = facing:PointToObjectSpace(root.Position)
        if rel.X >= x0 and rel.X <= x1 and rel.Z >= zFar and rel.Z <= zNear and rel.Y >= -6 and rel.Y <= 14 then
            nearHome = true
        end
    end
    if nearHome then ts = slowSpeed end
    if os.clock() < (FH.sizeShield or 0) and not carrying then ts, nearHome = nil, false end   -- while the Big Potion is switching on / off: no speed changes
    if FH.flyNow() and not carrying then ts, nearHome = nil, false end   -- flyable item equipped: no speed override (Carry Speed always wins)
    if carrying and S.carryOn then
        if ts and not nearHome and not S.carryBypass and hum.MoveDirection.Magnitude > 0.5 then
            local v = root.AssemblyLinearVelocity
            local flat = math.sqrt(v.X * v.X + v.Z * v.Z)
            FH.carrySlow = (flat < ts * 0.7) and ((FH.carrySlow or 0) + 1) or 0
            if FH.carrySlow > 15 then FH.carryFallback = true end   -- switches to bypass 2x sooner when the game fights your speed
        end
    else
        FH.carryFallback, FH.carrySlow = false, 0
    end
    local carryBy = true   -- velocity based while carrying, so the game cannot reset it
    local holdingSpeed = carrying and (S.carryOn or S.stealForce)
    local useBypass = holdingSpeed and carryBy or (not holdingSpeed and S.bypass)   -- normal Speed is plain WalkSpeed
    local tool = LP.Character and LP.Character:FindFirstChildOfClass("Tool")
    if tool and tool.Name:lower():find("laser", 1, true) and not S.speedOn and not carrying then
        ts, nearHome, useBypass, speedTouched = nil, false, false, false
    end
    FH.stealTarget = useBypass and ts or nil
    local tweenMove = S.stealTween and carrying and (S.carryOn or S.stealForce) and ts and not nearHome and not S.anchor
        and os.clock() >= (FH.flashUntil or 0)
    if not tweenMove then FH.twSpeed = 0 end
    if nearHome then
        FH.stealTarget = nil
        FH.forceSpeed, FH.forceHum = slowSpeed, hum
        FH.bypassSpeed, FH.bypassHum, FH.bypassRoot = slowSpeed, hum, root
        hum.WalkSpeed, speedTouched = slowSpeed, true
        local md, v = hum.MoveDirection, root.AssemblyLinearVelocity
        if md.Magnitude > 0.05 and os.clock() >= (FH.flashUntil or 0) then
            root.AssemblyLinearVelocity = Vector3.new(md.X * slowSpeed, v.Y, md.Z * slowSpeed)
        end
        if S.jumpOn then hum.UseJumpPower = true hum.JumpPower = math.min(S.jump, 80) end
    elseif tweenMove then
        FH.stealTarget, FH.forceSpeed, FH.bypassSpeed = nil, nil, nil
        FH.bypassHum, FH.bypassRoot = hum, root
        if speedTouched then hum.WalkSpeed = 16 speedTouched = false end
        local md = hum.MoveDirection
        local want = (md.Magnitude > 0.05) and math.max(0, ts - hum.WalkSpeed) or 0
        FH.twSpeed = (FH.twSpeed or 0) + (want - (FH.twSpeed or 0)) * math.min(1, dt * 14)   -- eases in / out instead of snapping
        if FH.twSpeed > 0.3 and md.Magnitude > 0.05 then
            local dir = Vector3.new(md.X, 0, md.Z).Unit
            local dist = FH.twSpeed * dt
            local rp = RaycastParams.new()
            rp.FilterType = Enum.RaycastFilterType.Exclude
            rp.FilterDescendantsInstances = {char}
            pcall(function() rp.RespectCanCollide = true end)
            local hit = Workspace:Raycast(root.Position, dir * (dist + 1.8), rp)
            if hit then dist = math.max(0, (hit.Position - root.Position).Magnitude - 1.8) end   -- never glide into a wall
            if dist > 0.001 then root.CFrame = root.CFrame + dir * dist end
        end
        if S.jumpOn then hum.UseJumpPower = true hum.JumpPower = math.min(S.jump, 80) end
    elseif useBypass then
        FH.forceSpeed = nil
        FH.bypassSpeed, FH.bypassHum, FH.bypassRoot = nil, hum, root   -- (re)set below; the Stepped hook below re-applies it before every physics step
        if carrying and ts then
            hum.WalkSpeed, speedTouched = ts, true   -- steal speed: WalkSpeed AND velocity, so whichever the game leaves alone still works
        elseif speedTouched then hum.WalkSpeed = 16 speedTouched = false end   -- WalkSpeed back to normal while bypass is in charge
        local md = hum.MoveDirection
        if md.Magnitude > 0.05 and not S.anchor and os.clock() >= (FH.flashUntil or 0) then
            if nearHome then
                if hum.WalkSpeed > slowSpeed then
                    FH.bypassSpeed = slowSpeed
                    local v = root.AssemblyLinearVelocity
                    root.AssemblyLinearVelocity = Vector3.new(md.X * slowSpeed, v.Y, md.Z * slowSpeed)
                end
            elseif ts and (carrying or S.stealForce or ts > hum.WalkSpeed) then   -- carry speed is applied exactly
                FH.bypassSpeed = ts
                local v = root.AssemblyLinearVelocity
                root.AssemblyLinearVelocity = Vector3.new(md.X * ts, v.Y, md.Z * ts)
            end
        end
    else
        FH.bypassSpeed = nil
        FH.forceSpeed, FH.forceHum = ts, hum
        if ts then
            hum.WalkSpeed = ts
            speedTouched = true
            local md = hum.MoveDirection
            if S.float and md.Magnitude > 0.05 and not S.anchor then   -- floating: speed is also applied as velocity so it really works up there
                local v = root.AssemblyLinearVelocity
                root.AssemblyLinearVelocity = Vector3.new(md.X * ts, v.Y, md.Z * ts)
            end
        elseif speedTouched then
            hum.WalkSpeed = 16
            speedTouched = false
        end
        if S.jumpOn then hum.UseJumpPower = true hum.JumpPower = math.min(S.jump, 80) end
    end
    if useBypass and not S.bypass and S.jumpOn then hum.UseJumpPower = true hum.JumpPower = math.min(S.jump, 80) end
    if S.anchor and not root.Anchored then root.Anchored = true end
    if os.clock() < (FH.flashUntil or 0) then hideHitbox()   -- hands-off during Flash
    elseif S.antiRagdoll then antiRagdoll(char, hum) else hideHitbox() end
    if os.clock() >= (FH.flashUntil or 0) and not FH.flyNow() then pcall(FH.ragCam, char, hum) end
    if manualDeath and char ~= FH.resetChar then manualDeath = false end   -- you are in a new life: Anti Die is back on
    if FH.clearSafe then FH.clearSafe = false lastSafe = nil end
    if S.antiDie and not manualDeath then
        pcall(function()
            hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
            hum.BreakJointsOnDeath = false   -- a kill that breaks your joints can't ragdoll you apart either
            hum.RequiresNeck = false
        end)
        if hum.Health >= 0 and hum.Health < hum.MaxHealth * 0.99 then hum.Health = hum.MaxHealth end
        local fh = Workspace.FallenPartsDestroyHeight
        local limit = (fh > -1e6) and (fh + 200) or -300
        if root.Position.Y > limit + 50 and hum.FloorMaterial ~= Enum.Material.Air then
            lastSafe = root.CFrame
        elseif root.Position.Y < limit and lastSafe then
            root.AssemblyLinearVelocity = Vector3.zero
            root.CFrame = lastSafe + Vector3.new(0, 3, 0)
            notify("Anti Die: pulled you out of the void")
        end
    end
    if not S.autoSteal then
        if steal.w or next(steal.t) then stealEnd() end
    else
        local ok, err = pcall(FH.stealStep, hum, root)
        if not ok and os.clock() - stealErrT > 10 then
            stealErrT = os.clock()
            notify("Auto Steal error: " .. tostring(err):sub(1, 60))
        end
    end
    if FH.ih then FH.interactStep(hum, root) end   -- keeps the prompt held every frame
    if hum and root then FH.approachStep(hum, root) end
    FH.progressStep()
    if S.autoInteract or S.autoSell or S.nearInteract then
        do   -- smart scan: a short list of nearby prompts is rebuilt 5x a second, and only that list is checked every frame
            local nowC = os.clock()
            if nowC - (FH.nearAt or 0) > 0.1 then
                FH.nearAt = nowC
                local list, n = {}, 0
                local rp = root.Position
                local far = math.max(S.interactRange or 8, S.nearRange or 0) + 60   -- 60 studs of slack for how far you can run in 0.2s
                for p in pairs(prompts) do
                    if p.Parent then
                        local pp = promptPos(p)
                        if pp and (pp - rp).Magnitude <= math.max(p.MaxActivationDistance, far) then n = n + 1 list[n] = p end
                    end
                end
                FH.nearList = list
            end
            local now = nowC
            local bestP, bestPos, bestD, wantPotion
            if not FH.ih then   -- only look for a new target when you aren't already holding one - one brainrot at a time
            for _, p in ipairs(FH.nearList or {}) do
                if p.Enabled and p.Parent then
                    local pos = promptPos(p)
                    local maxD = p.MaxActivationDistance
                    local dist = pos and (pos - root.Position).Magnitude
                    local irange = math.clamp(S.interactRange or 8, 1, 35)
                    if dist and dist <= math.max(maxD, S.autoInteract and irange or 0, S.nearInteract and FH.stealAt() or 0) then
                        local c = FH.promptInfo(p)
                        if c.sell then
                        else
                            if FH.skipPrompt and FH.skipPrompt(p) then
                            elseif c.grab and FH.inMyBase(p, pos) then
                            elseif S.autoInteract and dist <= (c.grab and maxD or irange) then   -- pick-up prompts keep their normal distance
                                FH.interact(p, pos, c.grab)   -- grab prompts are HELD until picked up (anyone's brainrots)
                            end
                        end
                    end
                end
            end
            if bestP then FH.interact(bestP, bestPos, true) end   -- the closest one
            end
            if wantPotion and not carrying and not FH.ih then FH.tryPotion() end
        end
    end
end)
do
    local lastPos
    on(RunService.Heartbeat, function(dt)
        local _, hum, root = getChar()
        local want = FH.stealTarget
        if not (want and hum and root) or S.anchor or root.Anchored or hum.Health <= 0
            or os.clock() < (FH.flashUntil or 0) then lastPos = nil return end
        local md = hum.MoveDirection
        if lastPos and md.Magnitude > 0.05 then
            local step = want * math.min(dt, 0.05)
            local d = root.Position - lastPos
            local missing = step - Vector3.new(d.X, 0, d.Z).Magnitude
            if missing > step * 0.2 then
                local params = RaycastParams.new()
                params.FilterType = Enum.RaycastFilterType.Exclude
                params.FilterDescendantsInstances = {LP.Character}
                params.RespectCanCollide = true
                local dir = md.Unit
                if not Workspace:Raycast(root.Position, dir * (missing + 2), params) then
                    root.CFrame = root.CFrame + dir * missing
                end
            end
        end
        lastPos = root.Position
    end)
end
do
    local function reapply()
        local ts, h = FH.forceSpeed, FH.forceHum
        if ts and h and h.Parent and h.WalkSpeed ~= ts then h.WalkSpeed = ts end
    end
    on(RunService.Stepped, reapply)
    pcall(function() RunService:BindToRenderStep("FlurryStealSpeed", Enum.RenderPriority.Last.Value, reapply) end)
    local watched
    on(RunService.Heartbeat, function()
        local h = FH.forceHum
        if h and h ~= watched then
            watched = h
            on(h:GetPropertyChangedSignal("WalkSpeed"), reapply)
        end
    end)
    function FH.stopSpeedEnforcer()
        FH.forceSpeed = nil
        pcall(function() RunService:UnbindFromRenderStep("FlurryStealSpeed") end)
    end
end
do
    local orig = setmetatable({}, {__mode = "k"})
    local SKIP = {"christmas", "xmas", "advent", "calendar", "fuse", "fusion", "shop"}
    local function excluded(p)
        local t = p.ActionText .. " " .. p.ObjectText .. " " .. p.Name
        local node = p.Parent
        for _ = 1, 6 do
            if not node or node == Workspace then break end
            t = t .. " " .. node.Name
            node = node.Parent
        end
        t = t:lower()
        for _, w in ipairs(SKIP) do if t:find(w, 1, true) then return true end end
        if isGrabType(p) or isSellType(p) then   -- your own brainrots stay normal
            local pos = promptPos(p)
            if pos and FH.inMyBase(p, pos) then return true end
        end
        return false
    end
    local function restore(p)
        local o = orig[p]
        if not o then return end
        orig[p] = nil
        pcall(function() p.MaxActivationDistance, p.RequiresLineOfSight = o.dist, o.los end)
    end
    function FH.restoreReach()
        for p in pairs(orig) do restore(p) end
    end
    function FH.noteOrig(p)   -- the prompt's own, untouched range
        if not orig[p] then orig[p] = {dist = p.MaxActivationDistance, los = p.RequiresLineOfSight} end
        return orig[p].dist
    end
    function FH.targetReach(p, d)
        local base = FH.noteOrig(p)
        if S.farButton then return FH.APPROACH_FAR end
        if S.holdLoop ~= false and d and d <= FH.stealAt() then return math.max(base, FH.stealAt() + 5) end
        return base
    end
    local function applyReach()
        if not S.reachOn then FH.restoreReach() return end
        local studs = math.clamp(S.nearRange or 15, 1, 30)
        local target = S.nearInteract and FH.approach and FH.approach.p or nil
        for p in pairs(prompts) do
            if p.Parent then
                local stealBtn = false
                if target and p ~= target then   -- any other Steal button (even on a map area the skip list covers) is switched off
                    local pos = promptPos(p)
                    if pos and not FH.inMyBase(p, pos) then
                        local t = (p.ActionText .. " " .. p.ObjectText):lower()
                        stealBtn = t:find("steal", 1, true) ~= nil or (isGrabType(p) and not isSellType(p) and FH.canSteal(p, pos))
                    end
                end
                if stealBtn then
                    if not orig[p] then orig[p] = {dist = p.MaxActivationDistance, los = p.RequiresLineOfSight} end
                    p.MaxActivationDistance = 0
                    if p.Enabled then FH.hiddenSteal[p] = true p.Enabled = false end   -- hidden completely, not just out of range
                elseif target and p == target then
                    if FH.hiddenSteal[p] then FH.hiddenSteal[p] = nil p.Enabled = true end   -- the best brainrot: its game Steal button shows from up to 190 studs, through walls
                    local _, _, myRoot = getChar()
                    local tpos = promptPos(p)
                    p.MaxActivationDistance = FH.targetReach(p, myRoot and tpos and (tpos - myRoot.Position).Magnitude)
                    p.RequiresLineOfSight = false
                elseif excluded(p) then
                    restore(p)
                else
                    if not orig[p] then orig[p] = {dist = p.MaxActivationDistance, los = p.RequiresLineOfSight} end
                    local want = studs
                    local pos = promptPos(p)
                    if pos and isGrabType(p) and FH.canSteal(p, pos) then
                        want = S.farButton and FH.APPROACH_FAR or orig[p].dist   -- steal buttons: normal look, or 190 studs when "Show Steal Button From Far Away" is on
                        if target and p ~= target then want = 0 end   -- not the best brainrot: off
                    end
                    p.MaxActivationDistance = want
                    p.RequiresLineOfSight = false
                end
            end
        end
    end
    FH.applyReach = function() pcall(applyReach) end
    task.spawn(function()
        while gui.Parent do
            task.wait(0.1)
            pcall(function()
                local target = S.nearInteract and FH.approach and FH.approach.p or nil
                for p in pairs(FH.hiddenSteal) do
                    if not p.Parent then
                        FH.hiddenSteal[p] = nil
                    elseif not target or p == target then
                        FH.hiddenSteal[p] = nil
                        p.Enabled = true
                    else
                        if p.Enabled then p.Enabled = false end
                        if p.MaxActivationDistance ~= 0 then p.MaxActivationDistance = 0 end
                    end
                end
            end)
        end
    end)
    task.spawn(function()
        while gui.Parent do
            pcall(applyReach)
            task.wait(0.5)
        end
    end)
end
do
    local last = 0
    task.spawn(function()
        while gui.Parent do
            task.wait(0.2)
            pcall(function()
                if not (S.capeOnSpeed and S.speedOn) then return end
                if FH.flyNow(true) then return end   -- never swap a flyable item out of your hands
                local now = os.clock()
                if now - last < 0.6 or now < potionUntil + 0.5 or now < (FH.flashUntil or 0) + 0.3 then return end
                local char, hum = getChar()
                if not (char and hum and hum.Health > 0) then return end
                local function isCape(t) local n = t.Name:lower():gsub("[%s_%-]", "") return t:IsA("Tool") and n:find("laser", 1, true) ~= nil end
                for _, t in ipairs(char:GetChildren()) do if isCape(t) then return end end   -- already equipped
                local bp = LP:FindFirstChildOfClass("Backpack")
                if not bp then return end
                for _, t in ipairs(bp:GetChildren()) do
                    if isCape(t) then
                        last = now
                        hum:EquipTool(t)
                        return
                    end
                end
            end)
        end
    end)
end
do
    local zone, lastW, lastD, lastCF, lastRed
    local function ensureZone()
        if zone and zone.Parent then return zone end
        zone = Instance.new("Part")
        zone.Name = "FlurrySlowZone"
        zone.Anchored, zone.CanCollide, zone.CanTouch, zone.CanQuery, zone.CastShadow = true, false, false, false, false
        zone.Material = Enum.Material.Neon
        zone.Transparency = 1   -- clear box: only the edge lines show
        zone.Color = Color3.fromRGB(190, 140, 255)
        zone.TopSurface, zone.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
        zone.Parent = Workspace
        lastW, lastD, lastCF, lastRed = nil, nil, nil, nil
        return zone
    end
    function FH.zoneCleanup()
        if zone then pcall(function() zone:Destroy() end) zone = nil end
        lastW, lastD, lastCF, lastRed = nil, nil, nil, nil
    end
    on(RunService.Heartbeat, function()
        if not (S.slowZone and home) then
            if zone then zone.Parent = nil end
            return
        end
        local z = ensureZone()
        if z.Parent ~= Workspace then z.Parent = Workspace end
        local facing, x0, x1, zFar, zNear = FH.slowRect()
        local depth, width = zNear - zFar, x1 - x0
        local height = 14   -- bottom floor only
        if width ~= lastW or depth ~= lastD or not z:FindFirstChild("Edge") then
            lastW, lastD = width, depth
            z.Size = Vector3.new(width, height, depth)
            for _, e in ipairs(z:GetChildren()) do if e.Name == "Edge" then e:Destroy() end end
            local function edge(size, pos)
                local e = Instance.new("BoxHandleAdornment")
                e.Name, e.Adornee, e.Size, e.CFrame = "Edge", z, size, CFrame.new(pos)
                e.AlwaysOnTop, e.ZIndex, e.Transparency, e.Color3 = true, 4, 0, z.Color
                e.Parent = z
            end
            local T, hh, hw, hd = 0.35, height / 2, width / 2, depth / 2
            for _, a in ipairs({-1, 1}) do
                for _, b in ipairs({-1, 1}) do
                    edge(Vector3.new(width, T, T), Vector3.new(0, a * hh, b * hd))
                    edge(Vector3.new(T, T, depth), Vector3.new(a * hw, b * hh, 0))
                    edge(Vector3.new(T, height, T), Vector3.new(a * hw, 0, b * hd))
                end
            end
            lastRed = nil
        end
        local key = tostring(facing) .. x0 .. zFar .. zNear
        if key ~= lastCF then
            lastCF = key
            z.CFrame = facing * CFrame.new((x0 + x1) / 2, height / 2 - 1, (zFar + zNear) / 2)
        end
        local _, _, root = getChar()
        local inside = false
        if root then
            local rel = facing:PointToObjectSpace(root.Position)
            inside = rel.X >= x0 and rel.X <= x1 and rel.Z >= zFar and rel.Z <= zNear and rel.Y >= -6 and rel.Y <= 14
        end
        local red = (inside and S.baseSlow) and true or false
        if red ~= lastRed then
            lastRed = red
            z.Color = red and Color3.fromRGB(255, 90, 200) or Color3.fromRGB(190, 140, 255)
            for _, e in ipairs(z:GetChildren()) do if e.Name == "Edge" then e.Color3 = z.Color end end
        end
    end)
end
do
    local platform, level, baseY
    local origOcc
    function FH.camRestore()
        pcall(function()
            LP.DevCameraOcclusionMode = origOcc or Enum.DevCameraOcclusionMode.Zoom
            origOcc = nil
        end)
    end
    function FH.floatCleanup()
        if platform then pcall(function() platform:Destroy() end) end
        platform, level, baseY = nil, nil, nil
    end
    on(RunService.Heartbeat, function(dt)
        if S.camNoclip then
            pcall(function()
                if origOcc == nil then origOcc = LP.DevCameraOcclusionMode end
                if LP.DevCameraOcclusionMode ~= Enum.DevCameraOcclusionMode.Invisicam then
                    LP.DevCameraOcclusionMode = Enum.DevCameraOcclusionMode.Invisicam
                end
            end)
        end
        if not S.float then
            if not platform then return end
            local _, hum0, root0 = getChar()
            if not (hum0 and root0 and hum0.Health > 0) or not level or not baseY then FH.floatCleanup() return end
            level = level - 9 * dt   -- smooth landing at the same gentle pace, instead of dropping you fast
            if level <= baseY + 0.2 then FH.floatCleanup() return end
            platform.CFrame = CFrame.new(root0.Position.X, level - platform.Size.Y / 2, root0.Position.Z)
            return
        end
        local _, hum, root = getChar()
        if not (hum and root and hum.Health > 0) then
            if platform then FH.floatCleanup() end
            return
        end
        local feet = root.Position.Y - hum.HipHeight - root.Size.Y / 2
        local charH = (root.Position.Y - feet) + 2.5   -- feet to top of your head
        if not platform or not platform.Parent then
            platform = Instance.new("Part")
            platform.Name = "FlurryFloat"
            platform.Size = Vector3.new(80, 6, 80)   -- big and thick so you can't slip off the edge or through it
            platform.Anchored, platform.CanCollide, platform.CanTouch, platform.CanQuery, platform.CastShadow = true, true, false, false, false
            platform.Transparency = 1
            platform.TopSurface, platform.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
            platform.Parent = Workspace
            baseY, level = feet, feet - 0.05   -- starts right under your feet, then rises
            FH.floatAt = os.clock()
        end
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = {LP.Character, platform}
        pcall(function() params.RespectCanCollide = true end)
        local ceiling = math.huge
        local rp = root.Position
        for _, o in ipairs({Vector3.new(0, 0, 0), Vector3.new(1.5, 0, 0), Vector3.new(-1.5, 0, 0), Vector3.new(0, 0, 1.5), Vector3.new(0, 0, -1.5)}) do
            local hit = Workspace:Raycast(rp + o, Vector3.new(0, 500, 0), params)
            if hit and hit.Position.Y < ceiling then ceiling = hit.Position.Y end
        end
        local maxLevel = ceiling - charH - 0.3
        local target = baseY + math.clamp(S.floatHeight or 10, 1, 40)   -- never above 40 studs: very high floats get you kicked
        target = math.max(baseY, math.min(target, maxLevel))   -- blocked above? stop rising there
        local step = 9 * dt   -- rises / sinks at a gentle 9 studs per second (16+ looks like a teleport to the server), continuously - no stepping/snapping
        if level < target then level = math.min(target, level + step)
        elseif level > target then level = math.max(target, level - step) end
        platform.CFrame = CFrame.new(root.Position.X, level - platform.Size.Y / 2, root.Position.Z)
        local sink = level - feet
        if sink > 0.05 then
            if not Workspace:Raycast(rp, Vector3.new(0, sink + charH + 0.5, 0), params) then
                local v = root.AssemblyLinearVelocity
                local lift = math.clamp(sink * 4, 0, 8)   -- softer the closer you are to the surface, capped so it never feels like a snap
                root.AssemblyLinearVelocity = Vector3.new(v.X, math.max(v.Y, lift), v.Z)
            end
        end
    end)
end
do
    local vp0 = (Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize) or Vector2.new(800, 600)
    local W = math.min(520, vp0.X - 20)
    local bar = make("Frame", {
        Name = "StatusBar", Size = UDim2.fromOffset(120, 22), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 44),
        BackgroundColor3 = PANEL, BackgroundTransparency = 0.15, BorderSizePixel = 0,
    }, gui)
    corner(bar, 8)
    make("UIStroke", {Thickness = 1.2, Color = A1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, bar)
    local lbl = make("TextLabel", {
        Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, RichText = true, TextColor3 = WHITE,
        Font = Enum.Font.GothamMedium, TextSize = 11, Text = "", TextWrapped = false, TextScaled = true,
    }, bar)
    make("UITextSizeConstraint", {MaxTextSize = 11}, lbl)
    local GREEN, RED = "rgb(90,230,140)", "rgb(255,100,100)"
    local function col(c, t) return '<font color="' .. c .. '">' .. t .. '</font>' end
    task.spawn(function()
        while gui.Parent do
            pcall(function()
                local ping = math.floor((LP:GetNetworkPing() or 0) * 1000 + 0.5)
                local okL, cur = pcall(function() return settings().Network.IncomingReplicationLag end)
                local stuck = okL and type(cur) == "number" and cur > 0.001 and not S.lagOn
                local cd = math.max(0, (FH.tinyLast or -1e9) + (FH.TINY_COOLDOWN or 60) - os.clock())
                local _, _, root = getChar()
                local okBest, best = pcall(FH.findBest)
                if not okBest then best = nil end
                lbl.Text = table.concat({
                    "Ping " .. ping .. "ms",
                    (best and root) and (best.name .. "  " .. (best.income or "") .. "  " .. math.floor((best.pos - root.Position).Magnitude) .. " studs") or "No brainrot loaded",
                }, "   |   ")
                local plain = lbl.Text:gsub("<[^>]+>", "")
                local w = game:GetService("TextService"):GetTextSize(plain, 11, Enum.Font.GothamMedium, Vector2.new(1000, 22)).X + 22
                w = math.clamp(math.floor(w), 80, W)
                if math.abs(bar.Size.X.Offset - w) > 2 then tween(bar, 0.2, {Size = UDim2.fromOffset(w, 22)}) end
            end)
            task.wait(0.25)
        end
    end)
end
do
    local tracked, base, applying = {}, setmetatable({}, {__mode = "k"}), false
    FH.reachAlive = true
    local function isSteal(p)
        local ok, res = pcall(function() return FH.hasGrabWord(p) and not FH.grabSkipped(p) end)
        return ok and res
    end
    local function want(p)
        local b = base[p] or p.MaxActivationDistance
        return math.max(b, math.min(tonumber(S.reachDist) or 14, 22))
    end
    local function apply(p)
        if not p.Parent then return end
        applying = true
        pcall(function()
            if S.extraReach then
                if want(p) ~= p.MaxActivationDistance then p.MaxActivationDistance = want(p) end
            elseif base[p] and p.MaxActivationDistance ~= base[p] then
                p.MaxActivationDistance = base[p]
            end
        end)
        applying = false
    end
    local function track(p)
        if not p:IsA("ProximityPrompt") or tracked[p] or not isSteal(p) then return end
        tracked[p] = true
        base[p] = p.MaxActivationDistance
        apply(p)
        on(p:GetPropertyChangedSignal("MaxActivationDistance"), function()   -- the game changed it: put the reach back
            if applying or not FH.reachAlive then return end
            base[p] = p.MaxActivationDistance
            apply(p)
        end)
    end
    function FH.reachRestore()
        for p in pairs(tracked) do
            if base[p] then pcall(function() p.MaxActivationDistance = base[p] end) end
        end
    end
    on(Workspace.DescendantAdded, function(d) if d:IsA("ProximityPrompt") then task.defer(track, d) end end)
    on(Workspace.DescendantRemoving, function(d) tracked[d] = nil end)
    task.spawn(function()
        local i = 0
        for _, d in ipairs(Workspace:GetDescendants()) do
            track(d)
            i = i + 1
            if i % 1500 == 0 then task.wait() end
        end
    end)
    task.spawn(function()   -- the toggle / slider changed: update every Steal button
        local lastOn, lastD
        while FH.reachAlive do
            if lastOn ~= S.extraReach or lastD ~= S.reachDist then
                lastOn, lastD = S.extraReach, S.reachDist
                for p in pairs(tracked) do apply(p) end
            end
            task.wait(0.1)
        end
    end)
end
--// AUTO GRAB (the method of the Auto Gift script): reacts the moment the game shows the Steal / Unwrap button,
-- holds it until that hold is done, then picks the nearest shown button and holds again
do
    local PPS = game:GetService("ProximityPromptService")
    local weak = {__mode = "k"}
    local g = {shown = setmetatable({}, weak), tries = setmetatable({}, weak), skip = setmetatable({}, weak)}
    FH.g3 = g
    local WORDS = {"steal", "unwrap"}
    local function matches(p)
        local t = ((p.ActionText or "") .. " " .. (p.ObjectText or "")):lower()
        for _, w in ipairs(WORDS) do if t:find(w, 1, true) then return true end end
    end
    local function posOf(p)
        local o = p.Parent
        while o and o ~= Workspace do
            if o:IsA("Attachment") then return o.WorldPosition end
            if o:IsA("BasePart") then return o.Position end
            if o:IsA("Model") then local ok, cf = pcall(function() return o:GetPivot() end) if ok then return cf.Position end end
            o = o.Parent
        end
    end
    function g.stop()
        local c = g.cur
        if not c then return end
        g.cur = nil
        for _, cn in ipairs(c.conns or {}) do cn:Disconnect() end
        pcall(function() if FH.touch or S.mobileGrab then FH.uiPress(c.p, false) end end)
        pcall(function() c.p:InputHoldEnd() end)
    end
    local function begin(p)
        local hold = math.max(1.4, (FH.holdTime and FH.holdTime(p) or p.HoldDuration) + 0.15)   -- retry every 1.4 s while interacting
        local c = {p = p, t0 = os.clock(), hold = hold, conns = {}}
        g.cur = c
        local function began() if not c.began then c.began = os.clock() end end   -- the game really started the hold: the bar may move
        c.conns[1] = p.PromptButtonHoldBegan:Connect(began)
        c.conns[2] = p.Triggered:Connect(began)
        pcall(function()
            p.RequiresLineOfSight = false
            p.Exclusivity = Enum.ProximityPromptExclusivity.AlwaysShow
            if FH.selfMark then FH.selfMark[p] = true end
            if FH.holdTime then p.HoldDuration = FH.holdTime(p) end   -- the real hold time (an earlier fire leaves it at 0)
            p:InputHoldBegin()   -- hold it down
        end)
        if FH.touch or S.mobileGrab then pcall(FH.uiPress, p, true) end   -- phones: the game's own round button too
    end
    -- value of a brainrot button ($ per second, then rarity) so BEST can pick the most valuable one in reach
    function g.valueOf(p)
        local ok, rank, income = pcall(FH.brainrotInfo, p)
        if not ok then return 0, 0 end
        local v = 0
        if income then
            local ok2, n = pcall(FH.incomeValue, income)
            if ok2 and tonumber(n) then v = tonumber(n) end
        end
        return v, tonumber(rank) or 0
    end
    function g.step()
        if os.clock() - math.max(FH.joinAt or 0, FH.charAt or 0) < 6 then return end   -- quiet period right after joining or respawning
        local _, hum, root = getChar()
        if not (S.grab2 and hum and root and hum.Health > 0 and not S.anchor) then g.stop() g.wasBusy = false return end
        local now = os.clock()
        if carrying or LP:GetAttribute("Stealing") == true then   -- holding one: nothing to grab
            if g.cur or not g.wasBusy then g.doneAt = now end      -- the hold worked: the bar flashes 100%
            g.stop()
            g.wasBusy = true
            return
        end
        if g.wasBusy then   -- NOT stealing any more (delivered / dropped / died): it starts over by itself
            g.wasBusy = false
            g.tries, g.skip = setmetatable({}, weak), setmetatable({}, weak)
        end
        local c = g.cur
        if c then
            local p = c.p
            if not (p.Parent and p.Enabled and g.shown[p]) then
                g.stop()
            elseif not c.began and now - c.t0 > 0.35 then   -- the bar is not moving: the hold did not register, so try again right now
                pcall(fire, p)
                g.tries[p] = (g.tries[p] or 0) + 1
                if g.tries[p] >= 6 then g.skip[p], g.tries[p] = now + 2, 0 end   -- a stubborn one rests for 2 s so others get a turn
                g.stop()
            elseif now - c.t0 >= c.hold then   -- 1.4 s are up: one direct fire, let go, and try again (the next pick happens right away)
                pcall(fire, p)
                g.stop()
            else
                return
            end
        end
        -- every button the game is showing that Auto Grab may use
        local cands = {}
        for p in pairs(g.shown) do
            if p.Parent and p.Enabled and (g.skip[p] or 0) <= now and matches(p) and not (FH.skipPrompt and FH.skipPrompt(p)) then
                local pos = posOf(p)
                local d = pos and (pos - root.Position).Magnitude or 0
                local reach = (p.MaxActivationDistance or 10) + ((S.extraReach and S.reachDist) or 0) + 4
                if d <= reach then   -- only buttons really in reach: grabbing from far away is what gets you kicked
                    cands[#cands + 1] = {p = p, d = d}
                end
            end
        end
        if #cands == 0 then return end
        local pick = cands[1]
        if #cands > 1 then
            if S.grabNear then   -- NEAREST mode
                for _, e in ipairs(cands) do if e.d < pick.d then pick = e end end
            else                 -- BEST mode (default): the most valuable brainrot in reach, nearest wins a tie
                for _, e in ipairs(cands) do e.v, e.r = g.valueOf(e.p) end
                pick = nil
                for _, e in ipairs(cands) do
                    if not pick or e.v > pick.v or (e.v == pick.v and (e.r > pick.r or (e.r == pick.r and e.d < pick.d))) then pick = e end
                end
            end
        end
        if pick then begin(pick.p) end
    end
    on(PPS.PromptShown, function(p) g.shown[p] = true pcall(g.step) end)   -- right as the button appears
    on(PPS.PromptHidden, function(p)
        g.shown[p], g.tries[p] = nil, nil
        if g.cur and g.cur.p == p then g.stop() end
    end)
    on(RunService.Heartbeat, function() pcall(g.step) end)
    on(LP.CharacterAdded, function() g.stop() g.tries = setmetatable({}, weak) g.skip = setmetatable({}, weak) end)
end

--// BEST / NEAREST switch and the steal progress bar, stuck to the open/close bubble (they move with it)
do
    local pill = make("TextButton", {
        Name = "FlurryGrabMode", Size = UDim2.fromOffset(84, 24), Position = UDim2.new(1, 6, 0, 0),
        BackgroundColor3 = PANEL, Text = "", AutoButtonColor = false, BorderSizePixel = 0, ZIndex = 5,
    }, bubble)
    corner(pill, 12)
    local pStroke = make("UIStroke", {Thickness = 1.8, Color = A1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, pill)
    local pLbl = make("TextLabel", {
        Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 12,
        TextColor3 = WHITE, Text = "", ZIndex = 6,
    }, pill)
    local function renderPill()
        if S.grabNear then
            pLbl.Text, pStroke.Color = "NEAREST", Color3.fromRGB(255, 190, 70)
        else
            pLbl.Text, pStroke.Color = "BEST", Color3.fromRGB(80, 230, 130)
        end
    end
    renderPill()
    pill.MouseButton1Click:Connect(function()
        S.grabNear = not S.grabNear
        renderPill()
        if FH.g3 then FH.g3.stop() end   -- pick again with the new mode
        notify(S.grabNear and "Auto Grab: steals the NEAREST" or "Auto Grab: steals the BEST")
    end)

    local bar = make("Frame", {
        Name = "FlurryGrabBar", Size = UDim2.fromOffset(230, 22), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -84),
        BackgroundColor3 = PANEL, BorderSizePixel = 0, Visible = false, ZIndex = 5, ClipsDescendants = true,
    }, gui)   -- bottom middle of the screen, just above the tools (hotbar) bar
    corner(bar, 11)
    make("UIStroke", {Thickness = 1.6, Color = A1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, bar)
    local fill = make("Frame", {Size = UDim2.fromScale(0, 1), BackgroundColor3 = A1, BorderSizePixel = 0, ZIndex = 6}, bar)
    corner(fill, 11)
    local txt = make("TextLabel", {
        Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 12,
        TextColor3 = WHITE, TextStrokeTransparency = 0.5, Text = "", ZIndex = 7,
    }, bar)
    task.spawn(function()
        while gui.Parent do
            task.wait(0.05)
            pcall(function()
                local g = FH.g3
                local now = os.clock()
                local c = g and g.cur
                if c then   -- holding a Steal button: how far along the hold is
                    local f = math.clamp((now - (c.began or c.t0)) / math.max(c.hold, 0.6), 0, 0.97)   -- climbs smoothly 0% -> up to 97% while holding
                    bar.Visible = true
                    fill.BackgroundColor3 = c.began and A1 or Color3.fromRGB(255, 190, 70)
                    fill.Size = UDim2.fromScale(f, 1)
                    g.lastF = f
                    txt.Text = c.began and ("Stealing " .. math.floor(f * 100 + 0.5) .. "%") or "Not moving - trying again"
                elseif g and g.doneAt and now - g.doneAt < 1 then   -- it worked: the bar slides on to 100% instead of jumping
                    bar.Visible = true
                    fill.BackgroundColor3 = Color3.fromRGB(60, 200, 110)
                    local f = (g.lastF or 0) + (1 - (g.lastF or 0)) * math.clamp((now - g.doneAt) / 0.35, 0, 1)
                    fill.Size = UDim2.fromScale(f, 1)
                    txt.Text = "Stolen " .. math.floor(f * 100 + 0.5) .. "%" .. (f >= 1 and " ✓" or "")
                else
                    bar.Visible = false
                end
            end)
        end
    end)
end

if S.esp then refreshESP() end
FH.timerRefresh()   -- the base-unlock list now always runs, with or without the saved S.baseTimerEsp 3D setting
on(RunService.Heartbeat, function() if S.lagOn and S.lagPulse then pcall(applyLag) end end)
on(RunService.Stepped, function() if S.lagOn and S.lagPulse then pcall(applyLag) end end)
applyLag()
task.delay(15, FH.fpsBoost)   -- FPS Boost starts on its own, but only after the quiet period after joining
pcall(function() local env = (getgenv and getgenv()) or _G env.FlurrysHubUnload = unload end)
notify(loadedConfig and "Flurry's Hub loaded (saved config applied)" or "Flurry's Hub loaded")
