-- Local Studio audition of the three rigs and their embedded, editable sequences.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Sequences = game:GetService("KeyframeSequenceProvider")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")

local gallery = workspace:WaitForChild("Echowing")
local solo = #gallery:GetChildren() == 1
local styles = if solo then {"Night Signal"} else {"Moon Mochi", "Night Signal", "Vesperglass"}
local states = {"Idle", "Flight", "Cast"}
local colors = {
    Color3.fromRGB(212, 232, 255), Color3.fromRGB(255, 218, 143), Color3.fromRGB(150, 251, 225),
}
local camera = workspace.CurrentCamera
local gui = Instance.new("ScreenGui")
gui.Name = "BatAudition"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
pcall(function() StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false) end)

local function label(parent, text, size, bold)
    local box = Instance.new("TextLabel")
    box.BackgroundTransparency = 1
    box.Text = text
    box.Font = if bold then Enum.Font.GothamBold else Enum.Font.GothamMedium
    box.TextSize = size
    box.TextColor3 = Color3.fromRGB(247, 249, 255)
    box.TextStrokeTransparency = .47
    box.Parent = parent
    return box
end

local titles, tracks, buttons = {}, {}, {}
local active = "Idle"
local switchCount = 0
local azimuth = math.rad(if solo then 12 else 0)
if solo then
    local hint = label(gui,"Drag to rotate",14,false)
    hint.Position = UDim2.new(.5,-75,1,-86)
    hint.Size = UDim2.fromOffset(150,24)
    local drag, lastX
    UserInputService.InputBegan:Connect(function(input,processed)
        if not processed and (input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch) then
            drag, lastX = input, input.Position.X
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if drag and (input==drag or (drag.UserInputType==Enum.UserInputType.MouseButton1 and input.UserInputType==Enum.UserInputType.MouseMovement)) then
            azimuth -= (input.Position.X-lastX)*.009
            lastX = input.Position.X
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if input==drag then drag=nil end
    end)
end

local function crescent(origin, color)
    local carrier = Instance.new("Part")
    carrier.Name = "Sonic Crescent"
    carrier.Anchored = true
    carrier.CanCollide, carrier.CanQuery, carrier.CanTouch = false, false, false
    carrier.Size = Vector3.one * .05
    carrier.Transparency = 1
    carrier.CFrame = origin.WorldCFrame
    carrier.Parent = workspace
    for band = 1, 2 do
        local previous
        for i = 0, 12 do
            local angle = math.rad(-72 + 12*i)
            local point = Instance.new("Attachment")
            point.Position = Vector3.new(math.sin(angle)*(1.25+.18*band), .035*band,
                -math.cos(angle)*(.64+.18*band))
            point.Parent = carrier
            if previous then
                local beam = Instance.new("Beam")
                beam.Attachment0, beam.Attachment1 = previous, point
                beam.Width0 = .096 * (1 - math.abs(i-7)/8) / band
                beam.Width1 = .096 * (1 - math.abs(i-6)/8) / band
                beam.Color = ColorSequence.new(color)
                beam.FaceCamera = true
                beam.LightEmission = .8
                beam.Transparency = NumberSequence.new(.08)
                beam.Parent = carrier
            end
            previous = point
        end
    end
    local sweep = TweenService:Create(carrier,TweenInfo.new(.36,Enum.EasingStyle.Quad,Enum.EasingDirection.Out),
        {CFrame = carrier.CFrame * CFrame.new(0,0,-2.4)})
    sweep.Completed:Once(function() carrier:Destroy() end)
    sweep:Play()
end

for index, name in styles do
    local model = gallery:WaitForChild(name)
    local animator = model.AnimationController.Animator
    tracks[index] = {}
    for _, state in states do
        local clip = model.Animations[state]
        local animation = Instance.new("Animation")
        animation.Name = state
        animation.AnimationId = Sequences:RegisterKeyframeSequence(clip)
        local track = animator:LoadAnimation(animation)
        track.Looped = state ~= "Cast"
        tracks[index][state] = track
    end
    tracks[index].Cast:GetMarkerReachedSignal("Release"):Connect(function()
        crescent(model.Head.CastOrigin, if solo then colors[2] else colors[index])
    end)
    local title = label(gui,name,18,true)
    title.Size = UDim2.fromOffset(160,30)
    title.AnchorPoint = Vector2.new(.5,0)
    titles[index] = title
end

local bar = Instance.new("Frame")
bar.AnchorPoint = Vector2.new(.5,1)
bar.Position = UDim2.new(.5,0,1,-16)
bar.Size = UDim2.fromOffset(286,43)
bar.BackgroundColor3 = Color3.fromRGB(26,34,50)
bar.BorderSizePixel = 0
bar.Parent = gui
Instance.new("UICorner",bar).CornerRadius = UDim.new(0,9)

local function play(state)
    switchCount += 1
    local token = switchCount
    active = state
    gui:SetAttribute("Playback",state)
    for _, set in tracks do
        for _, track in set do
            if track.IsPlaying then track:Stop(.08) end
        end
        set[state]:Play(.09)
    end
    for key,button in buttons do
        button.BackgroundTransparency = if key==state then 0 else 1
        button.TextColor3 = if key==state then Color3.fromRGB(20,37,48) else Color3.fromRGB(231,238,246)
    end
    if state=="Cast" then
        task.delay(1.09,function()
            if switchCount==token then play("Idle") end
        end)
    end
end

for i,state in states do
    local button = Instance.new("TextButton")
    button.Name = state
    button.Text = tostring(i).."  "..state
    button.TextSize = 14
    button.Font = Enum.Font.GothamBold
    button.Size = UDim2.fromOffset(90,35)
    button.Position = UDim2.fromOffset(5+(i-1)*93,4)
    button.BackgroundColor3 = Color3.fromRGB(187,230,230)
    button.BorderSizePixel = 0
    Instance.new("UICorner",button).CornerRadius = UDim.new(0,6)
    button.Parent = bar
    button.Activated:Connect(function() play(state) end)
    buttons[state] = button
end

local keymap = {[Enum.KeyCode.One]="Idle",[Enum.KeyCode.Two]="Flight",[Enum.KeyCode.Three]="Cast"}
UserInputService.InputBegan:Connect(function(input,processed)
    if not processed and keymap[input.KeyCode] then play(keymap[input.KeyCode]) end
end)

RunService:BindToRenderStep("BatAuditionCamera",Enum.RenderPriority.Camera.Value+1,function()
    camera.CameraType = Enum.CameraType.Scriptable
    camera.FieldOfView = 31
    local size = camera.ViewportSize
    local halfWidth = if solo then 2.55 else 7.45
    local distance = math.max(if solo then 7.8 else 5.9,halfWidth/(math.tan(math.rad(15.5))*size.X/size.Y))
    local target = Vector3.new(0,if solo then 1.56 else 1.40,0)
    camera.CFrame = CFrame.lookAt(target + Vector3.new(math.sin(azimuth),.17,-math.cos(azimuth)).Unit*distance,target)
    for i,name in styles do
        local root = gallery[name].PrimaryPart
        local projected = camera:WorldToViewportPoint(root.Position+Vector3.new(1.75*math.sin(azimuth),-.23,-1.75*math.cos(azimuth)))
        titles[i].TextSize = math.clamp(math.floor(size.X/75),12,21)
        titles[i].Position = if solo then UDim2.new(.5,0,0,24) else UDim2.fromOffset(projected.X,projected.Y)
    end
end)

play(active)
