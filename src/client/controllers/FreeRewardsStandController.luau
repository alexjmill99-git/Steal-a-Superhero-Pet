--!nonstrict
-- Free Rewards stand in the hub: a pedestal with the Horizon Hero Pack floating and turning over
-- it, and a painted sign listing the same tasks as the Free rewards tab (1. Like the game,
-- 2. Join our group, Enable notifications). The prompt, the sign and the pack all open Rewards
-- on the Free rewards tab; claiming stays in the menu, so the server checks are unchanged.
--
-- The authored model (tag "FreeRewardsStand") carries the geometry: Pedestal, Ring (the glowing
-- cap), Pack (a transparent card carrier) and SignBoard. This controller paints the pack and the
-- sign through the shared renderers, spins the pack and runs two baked Niagara loops:
-- FB_World_VendorRing on the cap and FB_Loot_PackShimmer on the pack.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local React = require(ReplicatedStorage.Packages.React)
local ReactRoblox = require(ReplicatedStorage.Packages.ReactRoblox)
local DailyRewards = require(ReplicatedStorage.Shared.DailyRewards)
local K = require(script.Parent.Parent.ui.HudKit)
local Motion = require(script.Parent.Parent.ui.UiMotion)
local Portrait = require(script.Parent.Parent.ui.PetPortrait)
local Roles = require(script.Parent.PetRoleController)
local VfxPlayer = require(script.Parent.VfxPlayer)
local VfxTemplates = require(script.Parent.Parent.feedback.VfxTemplates)
local Settings = require(script.Parent.Parent.feedback.Settings)

local FreeRewardsStandController = {}
local player = Players.LocalPlayer
local e, c = React.createElement, K.colors

local TAG = "FreeRewardsStand"
local SPIN_PERIOD = 4.2 -- seconds per turn
local BOB = 0.35 -- studs
local ANIMATE_RANGE = 140 -- body distance; past it the pack rests and the loops stop
local VFX_RANGE = 70
local PACK_PPS = 60
local SIGN_PPS = 72
local SIGN_RANGE = 120
local PROMPT_RANGE = 12

local function open()
	Roles.Open("Rewards", "Free")
end

-- Sign art: our plate chrome, the same task wording and reward as the menu.
local function Sign(p)
	local snapshot, setSnapshot = React.useState(Roles.Snapshot())
	React.useEffect(function()
		local conn = Roles.Changed:Connect(function()
			setSnapshot(Roles.Snapshot())
		end)
		return function()
			conn:Disconnect()
		end
	end, {})
	local w, h = p.w, p.h
	local group = snapshot and snapshot.groupGiftClaimed == true
	local notify = snapshot and snapshot.notifyGiftClaimed == true
	local pad = 18
	local headH = h * 0.2
	local rowW = w - pad * 2
	local function row(y, rh, lines, pack, claimed)
		local children = {
			Face = K.plate(if claimed then c.Upgrades:Lerp(K.ink, 0.6) else c.Shell, 16, true),
		}
		-- Read from the avenue: few words, scaled to fill their boxes.
		local lineH = (rh - 12) / #lines
		local textW = rowW * 0.66
		for i, line in lines do
			local badge = math.min(lineH * 0.8, 56)
			local ly = 6 + (i - 1) * lineH
			children["Badge" .. i] = K.frame(12, ly + (lineH - badge) / 2, badge, badge, {
				Face = K.plate(line.color, math.floor(badge / 2), false),
				Glyph = K.label(line.badge, 0, 0, badge, badge, math.floor(badge * 0.62), { ZIndex = 6 }),
			}, { ZIndex = 4 })
			children["Line" .. i] = K.label(line.text, 20 + badge, ly + lineH * 0.1, textW - badge - 22, lineH * 0.8, 40, {
				TextXAlignment = Enum.TextXAlignment.Left,
				TextScaled = true,
			})
		end
		local art = rh - 14
		local px, py, pw, ph = Motion.packRect(textW, 7, art, art)
		children.Pack = K.frame(px, py, pw, ph, { Art = e(Motion.PackArt, { pack = pack, zIndex = 5 }) }, { ZIndex = 5 })
		children.Reward = K.label(if claimed then "✓" else "+1", px + pw + 4, rh * 0.22, rowW - px - pw - 10, rh * 0.56, 44, {
			TextScaled = true,
			TextColor3 = if claimed then c.Upgrades else c.Cash,
		})
		return K.frame(pad, y, rowW, rh, children, { ZIndex = 3 })
	end
	local rowsTop = headH + 14
	local footH = h * 0.15
	local space = h - rowsTop - footH - pad - 12
	local rowA = space * 0.58
	local rowB = space - rowA - 10
	local allDone = group and notify
	return K.frame(0, 0, w, h, {
		Face = K.plate(c.Deep, 26, true),
		Head = K.frame(pad, pad * 0.7, w - pad * 2, headH, {
			Face = K.plate(c.Rewards, 18, true),
			Icon = K.icon("Rewards", 14, 4, headH - 8, headH - 8, { ZIndex = 6 }),
			Title = K.label("Free Rewards!", headH + 8, headH * 0.1, w - pad * 2 - headH * 2, headH * 0.8, math.floor(headH * 0.7), { ZIndex = 6, TextScaled = true }),
		}, { ZIndex = 3 }),
		Group = row(rowsTop, rowA, {
			{ badge = "1", color = c.Rewards, text = "Like the game! 👍" },
			{ badge = "2", color = c.Worlds, text = "Join our group!" },
		}, DailyRewards.GroupPack, group),
		Notify = row(rowsTop + rowA + 10, rowB, {
			{ badge = "3", color = c.Cash, text = "Enable notifications!" },
		}, DailyRewards.NotifyPack, notify),
		Foot = K.frame(w * 0.18, h - footH - pad * 0.6, w * 0.64, footH, {
			Face = K.plate(if allDone then c.Deep:Lerp(K.ink, 0.3) else c.Upgrades, 16, true, not allDone),
			Text = K.label(if allDone then "All claimed! ✓" else "Claim here!", 8, footH * 0.12, w * 0.64 - 16, footH * 0.76,
				math.floor(footH * 0.6), { ZIndex = 6, TextScaled = true }),
		}, { ZIndex = 3 }),
	})
end

local function surface(part: BasePart, face: Enum.NormalId, pps: number, range: number): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Face" .. face.Name
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = pps
	gui.LightInfluence = 0
	gui.Brightness = 1.25
	gui.MaxDistance = range
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = part
	return gui
end

type Stand = { roots: { any }, connections: { RBXScriptConnection }, ring: any, shimmer: any, quality: number?, pack: BasePart?, home: CFrame?, prompt: ProximityPrompt? }
local stands: { [Instance]: Stand } = {}
local waiting: { [Instance]: RBXScriptConnection } = {}

local function stopLoop(handle)
	if handle then
		VfxTemplates.SetLooping(handle, false)
		handle:Stop()
	end
end

local function stopLoops(stand: Stand)
	stopLoop(stand.ring)
	stopLoop(stand.shimmer)
	stand.ring, stand.shimmer, stand.quality = nil, nil, nil
end

local function startLoops(stand: Stand, ring: BasePart, packFrame: CFrame)
	local quality = Settings.Quality()
	if stand.ring and stand.quality == quality then
		return
	end
	stopLoops(stand)
	stand.ring = VfxPlayer.Play("FB_World_VendorRing", CFrame.new(ring.Position + Vector3.yAxis * (ring.Size.Y / 2 + 0.1)), {
		manual = true,
		quality = quality,
		scale = math.max(ring.Size.X, ring.Size.Z) / 7,
	})
	if stand.ring then
		for _, emitter in stand.ring:Model():GetDescendants() do
			if emitter:IsA("ParticleEmitter") then
				emitter.Color = ColorSequence.new(ring.Color)
			end
		end
		VfxTemplates.SetLooping(stand.ring, true, quality)
	end
	stand.shimmer = VfxPlayer.Play("FB_Loot_PackShimmer", packFrame, { manual = true, quality = quality, scale = 1.6 })
	if stand.shimmer then
		VfxTemplates.SetLooping(stand.shimmer, true, quality)
	end
	stand.quality = quality
end

local function bind(model: Instance)
	if stands[model] or not model:IsA("Model") or not model:IsDescendantOf(workspace) then
		return
	end
	local pedestal = model:FindFirstChild("Pedestal")
	local ring = model:FindFirstChild("Ring")
	local pack = model:FindFirstChild("Pack")
	local sign = model:FindFirstChild("SignBoard")
	if not (pedestal and pedestal:IsA("BasePart") and ring and ring:IsA("BasePart") and pack and pack:IsA("BasePart")
		and sign and sign:IsA("BasePart")) then
		-- Streaming can deliver the model before its parts: bind once they arrive.
		if not waiting[model] then
			waiting[model] = model.ChildAdded:Connect(function()
				task.defer(bind, model)
			end)
		end
		return
	end
	if waiting[model] then
		waiting[model]:Disconnect()
		waiting[model] = nil
	end
	local stand: Stand = { roots = {}, connections = {}, ring = nil, shimmer = nil, quality = nil, pack = pack, home = pack.CFrame }
	stands[model] = stand

	local packKey = model:GetAttribute("PackKey") or DailyRewards.GroupPack
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = surface(pack, face, PACK_PPS, SIGN_RANGE)
		local root = ReactRoblox.createRoot(gui)
		local w, h = pack.Size.X * PACK_PPS, pack.Size.Y * PACK_PPS
		root:render(e(Portrait, { id = "Pack", pack = packKey, x = 0, y = 0, w = w, h = h }))
		table.insert(stand.roots, root)
	end
	if sign and sign:IsA("BasePart") then
		local gui = surface(sign, Enum.NormalId.Back, SIGN_PPS, SIGN_RANGE)
		local root = ReactRoblox.createRoot(gui)
		root:render(e(Sign, { w = sign.Size.X * SIGN_PPS, h = sign.Size.Y * SIGN_PPS }))
		table.insert(stand.roots, root)
		local click = Instance.new("ClickDetector")
		click.Name = "FreeRewardsClick"
		click.MaxActivationDistance = 40
		click.MouseClick:Connect(open)
		click.Parent = sign
	end
	local packClick = Instance.new("ClickDetector")
	packClick.Name = "FreeRewardsClick"
	packClick.MaxActivationDistance = 40
	packClick.MouseClick:Connect(open)
	packClick.Parent = pack

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "FreeRewardsPrompt"
	prompt.ObjectText = "Free Rewards"
	prompt.ActionText = "Open"
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = PROMPT_RANGE
	prompt.Triggered:Connect(function()
		if game:GetService("ProximityPromptService").Enabled then
			open()
		end
	end)
	prompt.Parent = pedestal
	stand.prompt = prompt

	local home = pack.CFrame
	local offset = (home.X + home.Z) * 0.05
	local resting = true
	table.insert(stand.connections, RunService.PreRender:Connect(function()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local distance = if root then (root.Position - home.Position).Magnitude else math.huge
		if distance > ANIMATE_RANGE then
			if not resting then
				pack.CFrame = home
				resting = true
			end
			stopLoops(stand)
			return
		end
		resting = false
		local t = os.clock() + offset
		local reduced = Settings.Reduced()
		local bob = if reduced then 0 else math.sin(t * 1.7) * BOB
		local frame = CFrame.new(home.Position + Vector3.yAxis * bob)
			* (home - home.Position)
			* CFrame.Angles(0, (t / SPIN_PERIOD) * 2 * math.pi, 0)
		pack.CFrame = frame
		if distance <= VFX_RANGE then
			startLoops(stand, ring, frame)
			if stand.shimmer then
				stand.shimmer:SetCFrame(frame)
			end
		else
			stopLoops(stand)
		end
	end))
end

local function unbind(model: Instance)
	if waiting[model] then
		waiting[model]:Disconnect()
		waiting[model] = nil
	end
	local stand = stands[model]
	if not stand then
		return
	end
	stands[model] = nil
	for _, root in stand.roots do
		root:unmount()
	end
	for _, connection in stand.connections do
		connection:Disconnect()
	end
	stopLoops(stand)
	if stand.prompt then
		stand.prompt:Destroy()
	end
	for _, part in model:GetDescendants() do
		if part.Name == "FreeRewardsClick" or (part:IsA("SurfaceGui") and part.Name:match("^Face")) then
			part:Destroy()
		end
	end
	if stand.pack and stand.home then
		stand.pack.CFrame = stand.home
	end
end

function FreeRewardsStandController.Init() end

function FreeRewardsStandController.Start()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(bind)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(unbind)
	for _, model in CollectionService:GetTagged(TAG) do
		task.spawn(bind, model)
	end
end

return FreeRewardsStandController
