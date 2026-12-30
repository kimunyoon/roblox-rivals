--!strict
-- ServerScriptService/Server/DataManager.luau
-- 전적(승수/연승/킬/코인), 로드아웃(4슬롯), 스킨 상점, 연승 불꽃 배지, 로비 랭킹보드 동기화

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Configs.GameConfig)
local WeaponConfig = require(ReplicatedStorage.Shared.Configs.WeaponConfig)
local SkinConfig = require(ReplicatedStorage.Shared.Configs.SkinConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

export type Loadout = {
	Primary: string,
	Secondary: string,
	Melee: string,
	Utility: string,
}

export type PlayerProfile = {
	Wins: number,
	Streak: number,
	Kills: number,
	Coins: number,
	OwnedSkins: { [string]: boolean },
	EquippedSkin: string,
	Loadout: Loadout,
}

local DataManager = {}

local DATASTORE_NAME = "Rivals1v1_PlayerData_v2"
local dataStore: DataStore? = nil
local profiles: { [Player]: PlayerProfile } = {}

local shopActionRemote = Remotes.Get("ShopAction")
local shopSyncRemote = Remotes.Get("ShopSync")

do
	local ok, store = pcall(function()
		return DataStoreService:GetDataStore(DATASTORE_NAME)
	end)
	if ok then
		dataStore = store
	else
		warn("[DataManager] DataStore 비활성화 상태(로컬 테스트 모드):", store)
	end
end

local function createDefaultProfile(): PlayerProfile
	return {
		Wins = 0,
		Streak = 0,
		Kills = 0,
		Coins = 100, -- 첫 스킨 체험을 위해 시작 코인 100 지급
		OwnedSkins = { Default = true },
		EquippedSkin = "Default",
		Loadout = {
			Primary = GameConfig.DefaultLoadout.Primary,
			Secondary = GameConfig.DefaultLoadout.Secondary,
			Melee = GameConfig.DefaultLoadout.Melee,
			Utility = GameConfig.DefaultLoadout.Utility,
		},
	}
end

local function syncLeaderstats(player: Player, profile: PlayerProfile)
	local stats = player:FindFirstChild("leaderstats") :: Folder?
	if not stats then
		stats = Instance.new("Folder")
		stats.Name = "leaderstats"
		stats.Parent = player
	end

	local function setStat(name: string, value: number)
		local valObj = stats:FindFirstChild(name) :: IntValue?
		if not valObj then
			valObj = Instance.new("IntValue")
			valObj.Name = name
			valObj.Parent = stats
		end
		valObj.Value = value
	end

	setStat("Wins", profile.Wins)
	setStat("Streak", profile.Streak)
	setStat("Kills", profile.Kills)
	setStat("Coins", profile.Coins)
end

local function syncShopToClient(player: Player)
	local profile = profiles[player]
	if not profile or not player.Parent then
		return
	end
	shopSyncRemote:FireClient(player, {
		Coins = profile.Coins,
		Streak = profile.Streak,
		Wins = profile.Wins,
		OwnedSkins = profile.OwnedSkins,
		EquippedSkin = profile.EquippedSkin,
	})
end

function DataManager.UpdateLobbyLeaderboard()
	local lobby = Workspace:FindFirstChild("Lobby")
	if not lobby then
		return
	end
	local board = lobby:FindFirstChild("LeaderboardBoard")
	if not board then
		return
	end
	local sGui = board:FindFirstChild("BoardGui")
	if not sGui then
		return
	end
	local rowsLabel = sGui:FindFirstChild("Rows", true) :: TextLabel?
	if not rowsLabel then
		return
	end

	local entries: { { Name: string, Wins: number, Streak: number, Kills: number } } = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local prof = profiles[p]
		if prof then
			table.insert(entries, {
				Name = p.Name,
				Wins = prof.Wins,
				Streak = prof.Streak,
				Kills = prof.Kills,
			})
		end
	end

	table.sort(entries, function(a, b)
		if a.Wins ~= b.Wins then
			return a.Wins > b.Wins
		end
		return a.Kills > b.Kills
	end)

	local lines: { string } = {}
	for i = 1, math.min(8, #entries) do
		local e = entries[i]
		local streakTxt = if e.Streak >= 2 then string.format("  🔥%d연승", e.Streak) else ""
		table.insert(lines, string.format("#%d  %s  —  %d승 / %d킬%s", i, e.Name, e.Wins, e.Kills, streakTxt))
	end
	if #lines == 0 then
		rowsLabel.Text = "아직 기록이 없습니다. 패드에 올라 첫 승을 기록하세요!"
	else
		rowsLabel.Text = table.concat(lines, "\n")
	end
end

function DataManager.ApplyStreakVisual(player: Player)
	local profile = profiles[player]
	local char = player.Character
	if not profile or not char then
		return
	end
	local head = char:FindFirstChild("Head") :: BasePart?
	if not head then
		return
	end

	local oldGui = head:FindFirstChild("StreakBadge")
	if oldGui then
		oldGui:Destroy()
	end
	local oldFire = head:FindFirstChild("StreakFire")
	if oldFire then
		oldFire:Destroy()
	end

	if profile.Streak >= 2 then
		local badge = Instance.new("BillboardGui")
		badge.Name = "StreakBadge"
		badge.Size = UDim2.fromOffset(150, 32)
		badge.StudsOffset = Vector3.new(0, 2.5, 0)
		badge.AlwaysOnTop = true
		badge.Parent = head

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.Text = string.format("🔥 %d WIN STREAK", profile.Streak)
		lbl.TextColor3 = Color3.fromRGB(255, 195, 55)
		lbl.TextStrokeTransparency = 0.2
		lbl.Font = Enum.Font.GothamBlack
		lbl.TextScaled = true
		lbl.Parent = badge

		local fire = Instance.new("Fire")
		fire.Name = "StreakFire"
		fire.Heat = 4
		fire.Size = 2.5
		fire.Color = Color3.fromRGB(255, 145, 35)
		fire.SecondaryColor = Color3.fromRGB(255, 225, 90)
		fire.Parent = head
	end
end

function DataManager.LoadPlayer(player: Player): PlayerProfile
	local profile = createDefaultProfile()

	if dataStore then
		local ok, saved = pcall(function()
			return (dataStore :: DataStore):GetAsync("Player_" .. tostring(player.UserId))
		end)
		if ok and type(saved) == "table" then
			profile.Wins = tonumber(saved.Wins) or 0
			profile.Streak = tonumber(saved.Streak) or 0
			profile.Kills = tonumber(saved.Kills) or 0
			profile.Coins = tonumber(saved.Coins) or 100
			if type(saved.OwnedSkins) == "table" then
				for k, v in pairs(saved.OwnedSkins) do
					if v == true then
						profile.OwnedSkins[k] = true
					end
				end
			end
			if type(saved.EquippedSkin) == "string" and profile.OwnedSkins[saved.EquippedSkin] then
				profile.EquippedSkin = saved.EquippedSkin
			end
			if type(saved.Loadout) == "table" then
				if WeaponConfig.Get(saved.Loadout.Primary) then
					profile.Loadout.Primary = saved.Loadout.Primary
				end
				if WeaponConfig.Get(saved.Loadout.Secondary) then
					profile.Loadout.Secondary = saved.Loadout.Secondary
				end
				if WeaponConfig.Get(saved.Loadout.Melee) then
					profile.Loadout.Melee = saved.Loadout.Melee
				end
				if WeaponConfig.Get(saved.Loadout.Utility) then
					profile.Loadout.Utility = saved.Loadout.Utility
				end
			end
		end
	end

	profiles[player] = profile
	syncLeaderstats(player, profile)
	syncShopToClient(player)
	DataManager.UpdateLobbyLeaderboard()

	player.CharacterAdded:Connect(function()
		task.wait(0.2)
		DataManager.ApplyStreakVisual(player)
	end)
	if player.Character then
		DataManager.ApplyStreakVisual(player)
	end

	return profile
end

function DataManager.SavePlayer(player: Player)
	local profile = profiles[player]
	if not profile or not dataStore then
		return
	end
	local ok, err = pcall(function()
		(dataStore :: DataStore):SetAsync("Player_" .. tostring(player.UserId), profile)
	end)
	if not ok then
		warn("[DataManager] 저장 실패:", player.Name, err)
	end
end

function DataManager.UnloadPlayer(player: Player)
	DataManager.SavePlayer(player)
	profiles[player] = nil
	task.defer(DataManager.UpdateLobbyLeaderboard)
end

function DataManager.GetProfile(player: Player): PlayerProfile
	local profile = profiles[player]
	if not profile then
		profile = DataManager.LoadPlayer(player)
	end
	return profile
end

function DataManager.GetLoadout(player: Player): Loadout
	return DataManager.GetProfile(player).Loadout
end

function DataManager.SetLoadoutWeapon(player: Player, slot: WeaponConfig.WeaponSlot, weaponId: string): boolean
	local def = WeaponConfig.Get(weaponId)
	if not def or def.Slot ~= slot then
		return false
	end
	local profile = DataManager.GetProfile(player)
	if slot == "Primary" then
		profile.Loadout.Primary = weaponId
	elseif slot == "Secondary" then
		profile.Loadout.Secondary = weaponId
	elseif slot == "Melee" then
		profile.Loadout.Melee = weaponId
	elseif slot == "Utility" then
		profile.Loadout.Utility = weaponId
	end
	return true
end

function DataManager.AddKill(player: Player)
	local profile = DataManager.GetProfile(player)
	profile.Kills += 1
	profile.Coins += GameConfig.RewardKillCoins
	syncLeaderstats(player, profile)
	syncShopToClient(player)
	DataManager.UpdateLobbyLeaderboard()
end

function DataManager.AddMatchResult(player: Player, won: boolean)
	local profile = DataManager.GetProfile(player)
	if won then
		profile.Wins += 1
		profile.Streak += 1
		-- 연승 보너스 코인 (+10씩 추가)
		local streakBonus = math.min(50, (profile.Streak - 1) * 10)
		profile.Coins += GameConfig.RewardWinCoins + streakBonus
	else
		profile.Streak = 0
		profile.Coins += GameConfig.RewardLossCoins
	end
	syncLeaderstats(player, profile)
	syncShopToClient(player)
	DataManager.ApplyStreakVisual(player)
	DataManager.UpdateLobbyLeaderboard()
end

function DataManager.Init()
	Players.PlayerAdded:Connect(function(player)
		DataManager.LoadPlayer(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		DataManager.UnloadPlayer(player)
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		DataManager.LoadPlayer(player)
	end

	-- 스킨 상점 구매 / 장착 요청 처리
	shopActionRemote.OnServerEvent:Connect(function(player: Player, action: any, skinId: any)
		if action == "RequestSync" then
			syncShopToClient(player)
			return
		end
		if action ~= "SelectSkin" or type(skinId) ~= "string" then
			return
		end
		local skinDef = SkinConfig.Skins[skinId]
		if not skinDef then
			return
		end
		local profile = DataManager.GetProfile(player)
		if profile.OwnedSkins[skinId] then
			profile.EquippedSkin = skinId
		elseif profile.Coins >= skinDef.Price then
			profile.Coins -= skinDef.Price
			profile.OwnedSkins[skinId] = true
			profile.EquippedSkin = skinId
			syncLeaderstats(player, profile)
		end
		syncShopToClient(player)
	end)

	game:BindToClose(function()
		for _, player in ipairs(Players:GetPlayers()) do
			DataManager.SavePlayer(player)
		end
	end)
end

return DataManager
