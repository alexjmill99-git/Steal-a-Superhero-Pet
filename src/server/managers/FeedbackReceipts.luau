--!strict

-- Feedback receipts (build/phases/15a §2). One typed receipt per committed result, sent only to
-- the player who earned it. Callers emit after their result is applied; a receipt never grants.
-- Safe to require from any manager: Emit is a no-op until Init has created the remote, so
-- modules Init'd by other managers (EncounterRewards via PetCombatManager) can require it freely.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Contract = require(ReplicatedStorage.Shared.Net.FeedbackContract)

local Receipts = {}

local remote: RemoteEvent? = nil
local sequences: { [Player]: number } = {}
local warned: { [string]: boolean } = {}

function Receipts.Id(): string
	return HttpService:GenerateGUID(false)
end

-- Emit(player, kind, id, payload) → true when sent. Stamps kind/id/seq/at over the payload copy.
function Receipts.Emit(player: Player, kind: string, id: any, payload: { [string]: any }?): boolean
	local event = remote
	if not event then
		return false
	end
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= Players then
		return false
	end
	if not Contract.IsKind(kind) then
		if not warned[tostring(kind)] then
			warned[tostring(kind)] = true
			warn(("[FeedbackReceipts] unknown receipt kind %s"):format(tostring(kind)))
		end
		return false
	end
	local receipt: { [string]: any } = if payload then table.clone(payload) else {}
	local seq = (sequences[player] or 0) + 1
	sequences[player] = seq
	receipt.kind = kind
	receipt.id = if id ~= nil and tostring(id) ~= "" then tostring(id) else Receipts.Id()
	receipt.seq = seq
	receipt.at = Workspace:GetServerTimeNow()
	event:FireClient(player, receipt)
	return true
end

-- Studio("Emit", player, kind, payload) → sent, id. Presentation captures only; grants nothing.
function Receipts.Studio(
	command: string,
	player: Player,
	kind: string,
	payload: { [string]: any }?
): (boolean?, string?)
	if not RunService:IsStudio() then
		return nil
	end
	if command == "Emit" then
		local id = payload and payload.id
		local key = if id ~= nil then tostring(id) else "studio:" .. Receipts.Id()
		return Receipts.Emit(player, kind, key, payload), key
	end
	return nil
end

function Receipts.Init()
	if remote then
		return
	end
	local folder = ReplicatedStorage:FindFirstChild(Contract.Folder)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = Contract.Folder
		-- Studio plays the installed local Niagara sheets (rbxasset://textures/SuperheroPetFeedbackVFX)
		-- until uploaded ids exist; set before parenting so clients see it on first replication.
		if RunService:IsStudio() then
			folder:SetAttribute("FeedbackVfxLocalSheets", true)
		end
		folder.Parent = ReplicatedStorage
	end
	local existing = (folder :: Instance):FindFirstChild(Contract.Remote)
	if existing and existing:IsA("RemoteEvent") then
		remote = existing
	else
		local event = Instance.new("RemoteEvent")
		event.Name = Contract.Remote
		event.Parent = folder
		remote = event
	end
	Players.PlayerRemoving:Connect(function(player)
		sequences[player] = nil
	end)
	-- Studio command-bar code gets its own module copy; this bridge reaches the running one.
	if RunService:IsStudio() then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "FeedbackDebug"
		bridge.OnInvoke = function(command, ...)
			return Receipts.Studio(command, ...)
		end
		bridge.Parent = game:GetService("ServerStorage")
	end
end

function Receipts.Start() end

return Receipts
