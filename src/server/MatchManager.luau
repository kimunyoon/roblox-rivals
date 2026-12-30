--!strict
-- ServerScriptService/Server/MatchManager.luau
-- 동적 다중 팀 매치 엔진 (1v1, 1v1v1, 1v1v1v1, 2v2, 2v2v2 모두 지원)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Configs.GameConfig)
local MapConfig = require(ReplicatedStorage.Shared.Configs.MapConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local MapManager = require(script.Parent.MapManager)
local DataManager = require(script.Parent.DataManager)
local BotController = require(script.Parent.BotController)

export type MatchStateName = "Loadout" | "Countdown" | "Fighting" | "RoundEnd" | "MatchEnd"

export type TeamData = {
	Name: string,
	Players: { Player },
	Score: number,
}

export type MatchInstance = {
	Id: string,
	MapId: string,
	Arena: MapManager.ArenaAllocation,
	TeamOrder: { string },
	Teams: { [string]: TeamData },
	Round: number,
	State: MatchStateName,
	AliveMap: { [Player]: boolean },
	VsBot: boolean,
	Bot: BotController.BotInstance?,
	Finished: boolean,
}

local MatchManager = {}

local activeMatches: { [string]: MatchInstance } = {}
local playerToMatch: { [Player]: MatchInstance } = {}
local matchCounter = 0

local matchStateRemote = Remotes.Get("MatchState")
local selectLoadoutRemote = Remotes.Get("SelectLoadout")

local function getAllPlayers(match: MatchInstance): { Player }
	local list: { Player } = {}
	for _, teamName in ipairs(match.TeamOrder) do
		local team = match.Teams[teamName]
		if team then
			for _, p in ipairs(team.Players) do
				table.insert(list, p)
			end
		end
	end
	return list
end

local function getPlayerTeam(match: MatchInstance, player: Player): string?
	for _, teamName in ipairs(match.TeamOrder) do
		local team = match.Teams[teamName]
		if team then
			for _, p in ipairs(team.Players) do
				if p == player then
					return teamName
				end
			end
		end
	end
	return nil
end

local function buildTeamScoresPayload(match: MatchInstance): { { Name: string, Score: number } }
	local scores = {}
	for _, teamName in ipairs(match.TeamOrder) do
		local team = match.Teams[teamName]
		if team then
			table.insert(scores, { Name = team.Name, Score = team.Score })
		end
	end
	return scores
end

local function hasWinningTeam(match: MatchInstance): string?
	for _, teamName in ipairs(match.TeamOrder) do
		local team = match.Teams[teamName]
		if team and team.Score >= GameConfig.WinsToWin then
			return teamName
		end
	end
	return nil
end

local function broadcastMatchState(match: MatchInstance, timer: number, message: string?)
	local mapDef = MapConfig.Get(match.MapId)
	local teamScores = buildTeamScoresPayload(match)
	for _, player in ipairs(getAllPlayers(match)) do
		if player.Parent then
			local team = getPlayerTeam(match, player)
			local loadout = DataManager.GetLoadout(player)
			matchStateRemote:FireClient(player, {
				InMatch = not match.Finished,
				MatchId = match.Id,
				State = match.State,
				Round = match.Round,
				MapName = if mapDef then mapDef.DisplayName else match.MapId,
				Team = team,
				TeamScores = teamScores,
				WinsToWin = GameConfig.WinsToWin,
				Timer = timer,
				Message = message or "",
				Loadout = loadout,
			})
		end
	end
end

local function setMovementLocked(player: Player, locked: boolean)
	local char = player.Character
	if not char then
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = if locked then 0 else GameConfig.WalkSpeed
		hum.JumpPower = if locked then 0 else 50
	end
end

local function respawnPlayerAt(player: Player, targetCFrame: CFrame, lockMovement: boolean)
	if not player.Parent then
		return
	end
	player:LoadCharacter()
	local char = player.Character or player.CharacterAdded:Wait()
	local hrp = char:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	local hum = char:WaitForChild("Humanoid", 5) :: Humanoid?

	if hum then
		hum.MaxHealth = GameConfig.BaseHealth
		hum.Health = GameConfig.BaseHealth
		hum.WalkSpeed = if lockMovement then 0 else GameConfig.WalkSpeed
		hum.JumpPower = if lockMovement then 0 else 50
	end
	if hrp then
		hrp.CFrame = targetCFrame + Vector3.new(0, 3, 0)
	end
end

local function spawnTeamsForRound(match: MatchInstance)
	match.AliveMap = {}
	if match.Bot then
		BotController.Destroy(match.Bot)
		match.Bot = nil
	end

	for _, teamName in ipairs(match.TeamOrder) do
		local team = match.Teams[teamName]
		if team then
			local spawns = MapManager.GetTeamSpawns(match.Arena.Model, teamName)
			if match.VsBot and teamName == "Bot" then
				local botSpawns = MapManager.GetTeamSpawns(match.Arena.Model, "Blue")
				local sp = botSpawns[1]
				local cf = if sp then sp.CFrame else match.Arena.Model:GetPivot()
				match.Bot = BotController.SpawnBot(match.Id, cf, function() end)
			else
				for idx, player in ipairs(team.Players) do
					if player.Parent then
						match.AliveMap[player] = true
						local sp = spawns[((idx - 1) % math.max(1, #spawns)) + 1]
						local cf = if sp then sp.CFrame else match.Arena.Model:GetPivot()
						task.spawn(function()
							respawnPlayerAt(player, cf, true)
							local char = player.Character
							local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
							if hum then
								hum.Died:Once(function()
									match.AliveMap[player] = false
								end)
							end
						end)
					end
				end
			end
		end
	end
end

local function getAliveTeams(match: MatchInstance): { string }
	local aliveTeams: { string } = {}
	for _, teamName in ipairs(match.TeamOrder) do
		local team = match.Teams[teamName]
		if team then
			if match.VsBot and teamName == "Bot" then
				if match.Bot and match.Bot.Alive then
					table.insert(aliveTeams, teamName)
				end
			else
				local anyAlive = false
				for _, p in ipairs(team.Players) do
					if p.Parent and match.AliveMap[p] then
						anyAlive = true
						break
					end
				end
				if anyAlive then
					table.insert(aliveTeams, teamName)
				end
			end
		end
	end
	return aliveTeams
end

local function cleanupMatch(match: MatchInstance)
	match.Finished = true
	if match.Bot then
		BotController.Destroy(match.Bot)
		match.Bot = nil
	end
	for _, player in ipairs(getAllPlayers(match)) do
		playerToMatch[player] = nil
		if player.Parent then
			matchStateRemote:FireClient(player, {
				InMatch = false,
				State = "Lobby",
				Message = "",
			})
			task.spawn(function()
				respawnPlayerAt(player, MapManager.GetLobbySpawnCFrame(), false)
			end)
		end
	end
	MapManager.ReleaseArena(match.Arena)
	activeMatches[match.Id] = nil
end

local function runMatchLoop(match: MatchInstance)
	-- 1. 초반 로드아웃 선택 단계
	match.State = "Loadout"
	for t = GameConfig.LoadoutDuration, 1, -1 do
		if match.Finished then
			return
		end
		broadcastMatchState(match, t, "무기 로드아웃을 선택하세요!")
		task.wait(1)
	end

	-- 최대 라운드는 팀 수에 따라 여유 있게 설정 (2팀=5, 3팀=7 등)
	local maxRounds = GameConfig.WinsToWin * #match.TeamOrder - (#match.TeamOrder - 1)

	-- 2. 라운드 루프
	while not match.Finished and hasWinningTeam(match) == nil and match.Round < maxRounds do
		match.Round += 1

		-- 카운트다운 + 스폰
		match.State = "Countdown"
		spawnTeamsForRound(match)
		task.wait(0.3)

		for t = GameConfig.RoundCountdown, 1, -1 do
			if match.Finished then
				return
			end
			broadcastMatchState(match, t, string.format("라운드 %d 준비...", match.Round))
			task.wait(1)
		end

		-- 전투 시작
		match.State = "Fighting"
		for _, p in ipairs(getAllPlayers(match)) do
			setMovementLocked(p, false)
		end
		if match.VsBot and match.Bot then
			local soloPlayer = match.Teams.Red and match.Teams.Red.Players[1]
			if soloPlayer then
				BotController.StartAI(match.Bot, soloPlayer)
			end
		end
		broadcastMatchState(match, GameConfig.RoundTimeLimit, "FIGHT!")

		local roundWinner: string? = nil
		local remaining = GameConfig.RoundTimeLimit

		while remaining > 0 and not match.Finished do
			local aliveTeams = getAliveTeams(match)
			if #aliveTeams == 1 then
				roundWinner = aliveTeams[1]
				break
			elseif #aliveTeams == 0 then
				break
			end

			task.wait(0.25)
			remaining -= 0.25
			if math.floor(remaining + 0.25) ~= math.floor(remaining) then
				broadcastMatchState(match, math.max(0, math.ceil(remaining)), "")
			end
		end

		-- 라운드 종료 처리
		match.State = "RoundEnd"
		if match.Bot then
			match.Bot.Active = false
		end
		local endMsg = "무승부!"
		if roundWinner and match.Teams[roundWinner] then
			match.Teams[roundWinner].Score += 1
			endMsg = string.format("%s 팀 라운드 승리!", string.upper(roundWinner))
		end

		broadcastMatchState(match, GameConfig.RoundEndDelay, endMsg)
		task.wait(GameConfig.RoundEndDelay)
	end

	-- 3. 매치 최종 종료 (최고 점수 팀 판정)
	match.State = "MatchEnd"
	local winningTeam: string? = nil
	local bestScore = -1
	local tied = false
	for _, teamName in ipairs(match.TeamOrder) do
		local team = match.Teams[teamName]
		if team then
			if team.Score > bestScore then
				bestScore = team.Score
				winningTeam = teamName
				tied = false
			elseif team.Score == bestScore then
				tied = true
			end
		end
	end
	if tied then
		winningTeam = nil
	end

	local finalMsg = if winningTeam then (string.upper(winningTeam) .. " 팀 최종 승리!") else "무승부로 종료!"
	for _, p in ipairs(getAllPlayers(match)) do
		if p.Parent then
			local team = getPlayerTeam(match, p)
			DataManager.AddMatchResult(p, team ~= nil and team == winningTeam)
		end
	end

	broadcastMatchState(match, GameConfig.MatchEndDelay, finalMsg)
	task.wait(GameConfig.MatchEndDelay)
	cleanupMatch(match)
end

function MatchManager.IsPlayerInMatch(player: Player): boolean
	return playerToMatch[player] ~= nil
end

function MatchManager.GetPlayerMatch(player: Player): MatchInstance?
	return playerToMatch[player]
end

function MatchManager.CanFight(player: Player): boolean
	local match = playerToMatch[player]
	return match ~= nil and match.State == "Fighting" and match.AliveMap[player] == true
end

function MatchManager.AreEnemies(p1: Player, p2: Player): boolean
	local m1 = playerToMatch[p1]
	if not m1 or m1 ~= playerToMatch[p2] then
		return false
	end
	local t1 = getPlayerTeam(m1, p1)
	local t2 = getPlayerTeam(m1, p2)
	return t1 ~= nil and t2 ~= nil and t1 ~= t2
end

function MatchManager.GetMatchPlayers(match: MatchInstance): { Player }
	return getAllPlayers(match)
end

function MatchManager.StartMatch(teamPlayersMap: { [string]: { Player } }, teamOrder: { string }, mapId: string?, vsBot: boolean?): MatchInstance?
	local chosenMapId = mapId or MapConfig.GetRandom().Id
	local arena = MapManager.AllocateArena(chosenMapId)
	if not arena then
		return nil
	end

	matchCounter += 1
	local matchId = "Match_" .. tostring(matchCounter)

	local teams: { [string]: TeamData } = {}
	for _, teamName in ipairs(teamOrder) do
		teams[teamName] = {
			Name = teamName,
			Players = teamPlayersMap[teamName] or {},
			Score = 0,
		}
	end

	local match: MatchInstance = {
		Id = matchId,
		MapId = chosenMapId,
		Arena = arena,
		TeamOrder = teamOrder,
		Teams = teams,
		Round = 0,
		State = "Loadout",
		AliveMap = {},
		VsBot = vsBot == true,
		Bot = nil,
		Finished = false,
	}

	activeMatches[matchId] = match
	for _, p in ipairs(getAllPlayers(match)) do
		playerToMatch[p] = match
	end

	task.spawn(runMatchLoop, match)
	return match
end

function MatchManager.StartBotMatch(player: Player, mapId: string?): MatchInstance?
	return MatchManager.StartMatch({ Red = { player }, Bot = {} }, { "Red", "Bot" }, mapId, true)
end

function MatchManager.Init()
	selectLoadoutRemote.OnServerEvent:Connect(function(player: Player, slot: any, weaponId: any)
		if type(slot) ~= "string" or type(weaponId) ~= "string" then
			return
		end
		if slot ~= "Primary" and slot ~= "Secondary" and slot ~= "Melee" and slot ~= "Utility" then
			return
		end
		local ok = DataManager.SetLoadoutWeapon(player, slot, weaponId)
		if ok then
			local match = playerToMatch[player]
			if match then
				broadcastMatchState(match, 0, "")
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		local match = playerToMatch[player]
		if not match then
			return
		end
		match.AliveMap[player] = false
		playerToMatch[player] = nil

		-- 접속 유지 중인 팀이 1팀만 남았으면 그 팀 즉시 최종 승리
		local remainingTeams: { string } = {}
		for _, teamName in ipairs(match.TeamOrder) do
			local team = match.Teams[teamName]
			if team then
				for _, p in ipairs(team.Players) do
					if p ~= player and p.Parent then
						table.insert(remainingTeams, teamName)
						break
					end
				end
			end
		end
		if #remainingTeams == 1 then
			match.Teams[remainingTeams[1]].Score = GameConfig.WinsToWin
		end
	end)
end

return MatchManager
