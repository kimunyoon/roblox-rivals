--!strict
-- ServerScriptService/Server/MapManager.luau
-- 다중 동시 1v1 매치를 위한 아레나 슬롯 할당/해제 및 스폰 조회 모듈

local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Configs.GameConfig)
local MapBuilder = require(script.Parent.MapBuilder)

export type ArenaAllocation = {
	SlotIndex: number,
	MapId: string,
	Model: Model,
}

local MapManager = {}

local activeArenasFolder: Folder
local mapsFolder: Folder
local usedSlots: { [number]: boolean } = {}

function MapManager.Init()
	MapBuilder.SetupLighting()
	MapBuilder.EnsureLobby()
	mapsFolder = MapBuilder.EnsureMaps()

	local existing = Workspace:FindFirstChild("ActiveArenas")
	if existing and existing:IsA("Folder") then
		activeArenasFolder = existing
	else
		activeArenasFolder = Instance.new("Folder")
		activeArenasFolder.Name = "ActiveArenas"
		activeArenasFolder.Parent = Workspace
	end
end

local function acquireSlot(): number?
	for i = 1, GameConfig.MaxConcurrentArenas do
		if not usedSlots[i] then
			usedSlots[i] = true
			return i
		end
	end
	return nil
end

function MapManager.AllocateArena(mapId: string): ArenaAllocation?
	local template = mapsFolder:FindFirstChild(mapId)
	if not template or not template:IsA("Model") then
		warn("[MapManager] 맵 템플릿을 찾을 수 없습니다:", mapId)
		return nil
	end

	local slotIndex = acquireSlot()
	if not slotIndex then
		warn("[MapManager] 사용 가능한 아레나 슬롯이 가득 찼습니다.")
		return nil
	end

	local clone = template:Clone()
	clone.Name = string.format("%s_Slot%d", mapId, slotIndex)

	local targetOrigin = GameConfig.ArenaBaseOrigin + Vector3.new((slotIndex - 1) * GameConfig.ArenaSlotSpacing, 0, 0)
	clone:PivotTo(CFrame.new(targetOrigin))
	clone.Parent = activeArenasFolder

	return {
		SlotIndex = slotIndex,
		MapId = mapId,
		Model = clone,
	}
end

function MapManager.ReleaseArena(allocation: ArenaAllocation)
	if allocation.Model and allocation.Model.Parent then
		allocation.Model:Destroy()
	end
	usedSlots[allocation.SlotIndex] = nil
end

function MapManager.GetTeamSpawns(arenaModel: Model, teamName: string): { BasePart }
	local result: { BasePart } = {}
	local spawns = arenaModel:FindFirstChild("Spawns")
	if not spawns then
		return result
	end
	local teamFolder = spawns:FindFirstChild(teamName)
	if teamFolder then
		for _, child in ipairs(teamFolder:GetChildren()) do
			if child:IsA("BasePart") then
				table.insert(result, child)
			end
		end
	end
	-- 커스텀 맵에 해당 팀 폴더가 없으면 다른 스폰으로 폴백
	if #result == 0 then
		for _, sub in ipairs(spawns:GetDescendants()) do
			if sub:IsA("BasePart") then
				table.insert(result, sub)
			end
		end
	end
	return result
end

function MapManager.GetLobbySpawnCFrame(): CFrame
	local lobby = Workspace:FindFirstChild("Lobby")
	if lobby then
		local spawnLoc = lobby:FindFirstChild("LobbySpawn")
		if spawnLoc and spawnLoc:IsA("BasePart") then
			return spawnLoc.CFrame + Vector3.new(0, 4, 0)
		end
	end
	return CFrame.new(GameConfig.LobbyOrigin + Vector3.new(0, 5, 0))
end

return MapManager
