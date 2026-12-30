--!strict
-- ServerScriptService/Server/QueueManager.luau
-- 로비 듀얼/트리오 패드 감지 (1v1, 1v1v1, 추후 2v2/1v1v1v1 자동 지원)

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Configs.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local MatchManager = require(script.Parent.MatchManager)

type TeamPadEntry = {
	TeamName: string,
	Pad: BasePart,
}

type MatchPadSlot = {
	Model: Model,
	ModeLabel: string,
	TeamSize: number,
	VsBot: boolean,
	TeamPads: { TeamPadEntry },
	CenterLabel: TextLabel?,
	Countdown: number,
}

local QueueManager = {}

local padSlots: { MatchPadSlot } = {}
local queueStatusRemote = Remotes.Get("QueueStatus")

local function isPlayerStandingOnPad(player: Player, pad: BasePart): boolean
	if MatchManager.IsPlayerInMatch(player) then
		return false
	end
	local char = player.Character
	if not char then
		return false
	end
	local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hrp or not hum or hum.Health <= 0 then
		return false
	end

	local rel = pad.CFrame:PointToObjectSpace(hrp.Position)
	local halfX = pad.Size.X * 0.55
	local halfZ = pad.Size.Z * 0.55
	return math.abs(rel.X) <= halfX and math.abs(rel.Z) <= halfZ and rel.Y >= -2 and rel.Y <= 8
end

local function getPlayersOnPad(pad: BasePart, maxCount: number): { Player }
	local found: { Player } = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if isPlayerStandingOnPad(player, pad) then
			table.insert(found, player)
			if #found >= maxCount then
				break
			end
		end
	end
	return found
end

local function updatePadLabel(slot: MatchPadSlot, text: string)
	if slot.CenterLabel then
		slot.CenterLabel.Text = text
	end
end

local TEAM_SORT_ORDER: { [string]: number } = {
	Red = 1,
	Blue = 2,
	Green = 3,
	Yellow = 4,
}

function QueueManager.Init()
	local lobby = Workspace:WaitForChild("Lobby", 10)
	if not lobby then
		warn("[QueueManager] Lobby 폴더를 찾을 수 없습니다.")
		return
	end
	local padsFolder = lobby:FindFirstChild("DuelPads")
	if not padsFolder then
		warn("[QueueManager] Lobby/DuelPads 폴더를 찾을 수 없습니다.")
		return
	end

	for _, padModel in ipairs(padsFolder:GetChildren()) do
		if padModel:IsA("Model") then
			local teamPads: { TeamPadEntry } = {}
			for _, child in ipairs(padModel:GetChildren()) do
				if child:IsA("BasePart") then
					local attrTeam = child:GetAttribute("TeamName")
					local teamName: string? = nil
					if type(attrTeam) == "string" then
						teamName = attrTeam
					elseif string.sub(child.Name, -3) == "Pad" then
						teamName = string.sub(child.Name, 1, -4)
					end
					if teamName and teamName ~= "" then
						table.insert(teamPads, {
							TeamName = teamName,
							Pad = child,
						})
					end
				end
			end

			table.sort(teamPads, function(a, b)
				return (TEAM_SORT_ORDER[a.TeamName] or 99) < (TEAM_SORT_ORDER[b.TeamName] or 99)
			end)

			local centerSign = padModel:FindFirstChild("CenterSign") :: BasePart?
			local centerLabel: TextLabel? = nil
			if centerSign then
				local gui = centerSign:FindFirstChild("PadLabel")
				if gui then
					centerLabel = gui:FindFirstChild("Title") :: TextLabel?
				end
			end

			local vsBot = padModel:GetAttribute("VsBot") == true
			if #teamPads >= 2 or (vsBot and #teamPads >= 1) then
				local modeLabel = padModel:GetAttribute("ModeLabel")
				local teamSize = padModel:GetAttribute("TeamSize")
				table.insert(padSlots, {
					Model = padModel,
					ModeLabel = if type(modeLabel) == "string" then modeLabel else padModel.Name,
					TeamSize = if type(teamSize) == "number" then teamSize else GameConfig.DefaultTeamSize,
					VsBot = vsBot,
					TeamPads = teamPads,
					CenterLabel = centerLabel,
					Countdown = if vsBot then 2 else GameConfig.QueueCountdown,
				})
			end
		end
	end

	-- 0.25초 간격으로 모든 패드 스캔
	task.spawn(function()
		while true do
			task.wait(0.25)
			for _, slot in ipairs(padSlots) do
				local teamPlayersMap: { [string]: { Player } } = {}
				local teamOrder: { string } = {}
				local allReady = true
				local countParts: { string } = {}

				for _, tp in ipairs(slot.TeamPads) do
					local playersOn = getPlayersOnPad(tp.Pad, slot.TeamSize)
					teamPlayersMap[tp.TeamName] = playersOn
					table.insert(teamOrder, tp.TeamName)
					table.insert(countParts, string.format("%d/%d", #playersOn, slot.TeamSize))
					if #playersOn < slot.TeamSize then
						allReady = false
					end
				end

				if allReady then
					slot.Countdown -= 0.25
					local sec = math.max(1, math.ceil(slot.Countdown))
					updatePadLabel(slot, string.format("%s\n시작까지 %d초!", slot.ModeLabel, sec))

					for _, teamName in ipairs(teamOrder) do
						for _, p in ipairs(teamPlayersMap[teamName]) do
							queueStatusRemote:FireClient(p, string.format("%s 시작까지 %d초...", slot.ModeLabel, sec))
						end
					end

					if slot.Countdown <= 0 then
						slot.Countdown = if slot.VsBot then 2 else GameConfig.QueueCountdown
						updatePadLabel(slot, slot.ModeLabel .. "\n패드에 올라서세요")
						if slot.VsBot then
							local solo = teamPlayersMap[teamOrder[1]][1]
							if solo then
								MatchManager.StartBotMatch(solo, nil)
							end
						else
							MatchManager.StartMatch(teamPlayersMap, teamOrder, nil, false)
						end
					end
				else
					slot.Countdown = if slot.VsBot then 2 else GameConfig.QueueCountdown
					local sub = if slot.VsBot then "혼자 올라서면 AI 봇과 1v1!" else string.format("(%s)", table.concat(countParts, " vs "))
					updatePadLabel(slot, string.format("%s\n%s", slot.ModeLabel, sub))
				end
			end
		end
	end)
end

return QueueManager
