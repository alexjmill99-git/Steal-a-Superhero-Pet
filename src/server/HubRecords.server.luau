local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local DataStoreService = game:GetService("DataStoreService")
local UserService = game:GetService("UserService")
local Boards = require(script.Parent.managers.HubLeaderboards)

local studio = RunService:IsStudio()
local stores = {}
local memory = {}
for _, metric in Boards.Metrics do
	if studio then
		memory[metric] = {}
	else
		stores[metric] = DataStoreService:GetOrderedDataStore("SuperheroPetHub" .. metric .. "_v1")
	end
end

local boards = Boards.new({
	canWrite = function()
		return studio
			or (
				DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.OrderedWrite) >= 2
				and DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.OrderedRead) >= 2
			)
	end,
	write = function(metric, userId, score, previous, closing)
		local key = tostring(userId)
		if studio then
			memory[metric][key] = score
			return true
		end
		local result = stores[metric]:UpdateAsync(key, function(current)
			if closing then
				if current ~= previous and current ~= nil then
					return nil
				end
			elseif not Players:GetPlayerByUserId(userId) then
				return nil
			end
			return score
		end)
		return result == score
	end,
	list = function(metric)
		if studio then
			local rows = {}
			for key, value in memory[metric] do
				if value > 0 then
					table.insert(rows, { key = key, value = value })
				end
			end
			return rows
		end
		-- OrderedList's budget getter reports zero. Two first-page reads each minute
		-- are below Roblox's base allowance of five, even on an empty server.
		return stores[metric]:GetSortedAsync(false, 100, 1):GetCurrentPage()
	end,
})

local world = workspace:WaitForChild("WorldReview")
local court = world:WaitForChild("Hub"):WaitForChild("VendorCourt")
local boardsUI = Boards.Mount(court)
-- Move the finished panels together, preserving the row references.
for _, board in { court.TotalpowerBoard, court.PenincomeBoard } do
	board:PivotTo(board:GetPivot() + Vector3.new(0, 0, -99.57))
end

local names = {}
local function resolveNames()
	local needed = {}
	for _, standings in boards.lists do
		for rank = 1, math.min(#standings, Boards.Limit) do
			local id = tonumber(standings[rank].key)
			if id then
				needed[id] = true
			end
		end
	end
	local missing = {}
	for id in needed do
		local player = Players:GetPlayerByUserId(id)
		if player then
			names[id] = player.Name
		elseif not names[id] and not studio then
			table.insert(missing, id)
		end
	end
	if #missing > 0 then
		local ok, infos = pcall(UserService.GetUserInfosByUserIdsAsync, UserService, missing)
		if ok then
			for _, info in infos do
				names[info.Id] = info.Username
			end
		end
	end
	for id in names do
		if not needed[id] then
			names[id] = nil
		end
	end
end

local function sample(player)
	if player:GetAttribute("BatProfileReady") and (studio or player.UserId > 0) then
		boards:Observe(player.UserId, player:GetAttribute("BatRate"), player:GetAttribute("BatPower"))
	end
end

-- Replicate only this player's current membership; the public boards show the full top ten.
local function publishRanks(player)
	for _, metric in Boards.Metrics do
		local standings = boards.lists[metric]
		if standings then
			local rank = 0
			for index = 1, math.min(#standings, Boards.Limit) do
				if tonumber(standings[index].key) == player.UserId then
					rank = index
					break
				end
			end
			player:SetAttribute("HubRank" .. metric, rank)
		end
	end
end
Players.PlayerAdded:Connect(publishRanks)

local departing = {}
local function leave(player)
	if departing[player] then
		while departing[player] do
			task.wait()
		end
		return
	end
	departing[player] = true
	sample(player)
	local row = boards.players[player.UserId]
	while row and row.busy do
		task.wait()
	end
	boards:Flush(player.UserId, os.clock(), true)
	boards:Forget(player.UserId)
	departing[player] = nil
end

Players.PlayerRemoving:Connect(leave)
game:BindToClose(function()
	for _, player in Players:GetPlayers() do
		leave(player)
	end
end)

boards:Render(boardsUI, names)

while true do
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		if not departing[player] then
			sample(player)
			boards:Flush(player.UserId, now, false)
		end
	end
	if now >= boards.nextRead then
		boards:Refresh(now)
		for _, player in Players:GetPlayers() do
			publishRanks(player)
		end
		resolveNames()
		boards:Render(boardsUI, names)
	end
	task.wait(5)
end
