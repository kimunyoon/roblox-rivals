--!strict
-- ServerScriptService/Server/CombatServer.luau
-- 서버 Raycast 검증, 유탄/수류탄 폭발 범위 데미지, 회복 킷/점프 부스터, 피격/히트마커/킬피드

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WeaponConfig = require(ReplicatedStorage.Shared.Configs.WeaponConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local MatchManager = require(script.Parent.MatchManager)
local DataManager = require(script.Parent.DataManager)

local CombatServer = {}

local fireWeaponRemote = Remotes.Get("FireWeapon")
local useUtilityRemote = Remotes.Get("UseUtility")
local weaponEffectRemote = Remotes.Get("WeaponEffect")
local explosionEffectRemote = Remotes.Get("ExplosionEffect")
local hitConfirmRemote = Remotes.Get("HitConfirm")
local damageTakenRemote = Remotes.Get("DamageTaken")
local killFeedRemote = Remotes.Get("KillFeed")

local lastFireTime: { [Player]: number } = {}
local lastUtilityTime: { [Player]: number } = {}

local function hasWeaponInLoadout(player: Player, weaponId: string): boolean
	local loadout = DataManager.GetLoadout(player)
	return loadout.Primary == weaponId
		or loadout.Secondary == weaponId
		or loadout.Melee == weaponId
		or loadout.Utility == weaponId
end

local function applySpread(direction: Vector3, spreadDeg: number): Vector3
	if spreadDeg <= 0 then
		return direction.Unit
	end
	local rad = math.rad(spreadDeg)
	local rx = (math.random() - 0.5) * 2 * rad
	local ry = (math.random() - 0.5) * 2 * rad
	local cf = CFrame.lookAt(Vector3.zero, direction) * CFrame.Angles(rx, ry, 0)
	return cf.LookVector.Unit
end

local function getTargetFromPart(part: BasePart): (Player?, Model?, Humanoid?)
	local model = part:FindFirstAncestorOfClass("Model")
	if not model then
		return nil, nil, nil
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum then
		return nil, nil, nil
	end
	local targetPlayer = Players:GetPlayerFromCharacter(model)
	return targetPlayer, model, hum
end

local function applyDamageToTarget(
	shooter: Player,
	match: MatchManager.MatchInstance?,
	victimPlayer: Player?,
	victimName: string,
	hum: Humanoid,
	damage: number,
	isHeadshot: boolean,
	hitPos: Vector3,
	weaponDisplayName: string
)
	local wasAlive = hum.Health > 0
	local roundedDmg = math.max(1, math.floor(damage + 0.5))
	hum:TakeDamage(roundedDmg)
	local killed = wasAlive and hum.Health <= 0

	hitConfirmRemote:FireClient(shooter, {
		Damage = roundedDmg,
		Headshot = isHeadshot,
		Killed = killed,
		HitPosition = hitPos,
	})

	if victimPlayer and victimPlayer.Parent then
		damageTakenRemote:FireClient(victimPlayer, roundedDmg)
	end

	if killed then
		DataManager.AddKill(shooter)
		if match then
			for _, p in ipairs(MatchManager.GetMatchPlayers(match)) do
				if p.Parent then
					killFeedRemote:FireClient(p, {
						Killer = shooter.Name,
						Victim = victimName,
						Weapon = weaponDisplayName,
						Headshot = isHeadshot,
					})
				end
			end
		end
	end
end

local function triggerExplosion(
	shooter: Player,
	match: MatchManager.MatchInstance?,
	center: Vector3,
	radius: number,
	maxDamage: number,
	weaponDisplayName: string
)
	-- 매치 참가자들에게 폭발 연출 브로드캐스트
	if match then
		for _, p in ipairs(MatchManager.GetMatchPlayers(match)) do
			if p.Parent then
				explosionEffectRemote:FireClient(p, {
					Position = center,
					Radius = radius,
				})
			end
		end
	end

	-- 1. 적 플레이어 범위 데미지
	if match then
		for _, targetPlayer in ipairs(MatchManager.GetMatchPlayers(match)) do
			if targetPlayer ~= shooter and MatchManager.AreEnemies(shooter, targetPlayer) and targetPlayer.Character then
				local hrp = targetPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				local hum = targetPlayer.Character:FindFirstChildOfClass("Humanoid")
				if hrp and hum and hum.Health > 0 then
					local dist = (hrp.Position - center).Magnitude
					if dist <= radius then
						local falloff = 1 - (dist / radius) * 0.65
						applyDamageToTarget(
							shooter,
							match,
							targetPlayer,
							targetPlayer.Name,
							hum,
							maxDamage * falloff,
							false,
							hrp.Position,
							weaponDisplayName
						)
					end
				end
			end
		end

		-- 2. AI 봇 범위 데미지
		if match.VsBot and match.Bot and match.Bot.Alive and match.Bot.RootPart then
			local dist = (match.Bot.RootPart.Position - center).Magnitude
			if dist <= radius then
				local falloff = 1 - (dist / radius) * 0.65
				applyDamageToTarget(
					shooter,
					match,
					nil,
					match.Bot.Model.Name,
					match.Bot.Humanoid,
					maxDamage * falloff,
					false,
					match.Bot.RootPart.Position,
					weaponDisplayName
				)
			end
		end
	end
end

local function handleFire(shooter: Player, weaponId: any, origin: any, aimDir: any)
	if type(weaponId) ~= "string" or typeof(origin) ~= "Vector3" or typeof(aimDir) ~= "Vector3" then
		return
	end
	if not MatchManager.CanFight(shooter) then
		return
	end
	if not hasWeaponInLoadout(shooter, weaponId) then
		return
	end

	local weapon = WeaponConfig.Get(weaponId)
	if not weapon or weapon.FireMode == "Utility" then
		return
	end

	local now = os.clock()
	local prev = lastFireTime[shooter] or 0
	if now - prev < weapon.FireRate * 0.85 then
		return
	end
	lastFireTime[shooter] = now

	local char = shooter.Character
	local head = if char then char:FindFirstChild("Head") :: BasePart? else nil
	if not char or not head then
		return
	end

	local safeOrigin = origin
	if (origin - head.Position).Magnitude > 10 then
		safeOrigin = head.Position
	end

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { char }

	local match = MatchManager.GetPlayerMatch(shooter)

	-- 폭발 무기 (유탄발사기)
	if weapon.FireMode == "Explosive" then
		local dir = applySpread(aimDir.Unit, weapon.Spread)
		local result = Workspace:Raycast(safeOrigin, dir * weapon.Range, rayParams)
		local impactPos = if result then result.Position else (safeOrigin + dir * weapon.Range)

		if match then
			for _, p in ipairs(MatchManager.GetMatchPlayers(match)) do
				if p ~= shooter and p.Parent then
					weaponEffectRemote:FireClient(p, {
						Shooter = shooter,
						WeaponId = weaponId,
						Origin = safeOrigin,
						EndPoints = { impactPos },
					})
				end
			end
		end

		triggerExplosion(shooter, match, impactPos, weapon.BlastRadius or 14, weapon.Damage, weapon.DisplayName)
		return
	end

	-- 일반 히트스캔 / 샷건 / 근접
	local pellets = weapon.Pellets or 1
	local endPoints: { Vector3 } = {}
	local totalDamageByTarget: {
		[Model]: {
			VictimPlayer: Player?,
			VictimName: string,
			Damage: number,
			Headshot: boolean,
			HitPos: Vector3,
			Hum: Humanoid,
		},
	} = {}

	for _ = 1, pellets do
		local dir = applySpread(aimDir.Unit, weapon.Spread)
		local result = Workspace:Raycast(safeOrigin, dir * weapon.Range, rayParams)
		local hitPos = if result then result.Position else (safeOrigin + dir * weapon.Range)
		table.insert(endPoints, hitPos)

		if result and result.Instance and result.Instance:IsA("BasePart") then
			local victimPlayer, victimModel, hum = getTargetFromPart(result.Instance)
			if victimModel and hum and hum.Health > 0 then
				local isEnemyPlayer = victimPlayer ~= nil and MatchManager.AreEnemies(shooter, victimPlayer)
				local isEnemyBot = victimPlayer == nil
					and victimModel:GetAttribute("IsBot") == true
					and match ~= nil
					and victimModel:GetAttribute("MatchId") == match.Id

				if isEnemyPlayer or isEnemyBot then
					local isHead = result.Instance.Name == "Head"
					local dmg = weapon.Damage * (if isHead then weapon.HeadshotMultiplier else 1)

					local entry = totalDamageByTarget[victimModel]
					if not entry then
						totalDamageByTarget[victimModel] = {
							VictimPlayer = victimPlayer,
							VictimName = if victimPlayer then victimPlayer.Name else victimModel.Name,
							Damage = dmg,
							Headshot = isHead,
							HitPos = result.Position,
							Hum = hum,
						}
					else
						entry.Damage += dmg
						entry.Headshot = entry.Headshot or isHead
						entry.HitPos = result.Position
					end
				end
			end
		end
	end

	for _, info in pairs(totalDamageByTarget) do
		applyDamageToTarget(
			shooter,
			match,
			info.VictimPlayer,
			info.VictimName,
			info.Hum,
			info.Damage,
			info.Headshot,
			info.HitPos,
			weapon.DisplayName
		)
	end

	if match then
		for _, p in ipairs(MatchManager.GetMatchPlayers(match)) do
			if p ~= shooter and p.Parent then
				weaponEffectRemote:FireClient(p, {
					Shooter = shooter,
					WeaponId = weaponId,
					Origin = safeOrigin,
					EndPoints = endPoints,
				})
			end
		end
	end
end

local function handleUseUtility(player: Player, weaponId: any, origin: any, aimDir: any)
	if type(weaponId) ~= "string" then
		return
	end
	if not MatchManager.CanFight(player) then
		return
	end
	if not hasWeaponInLoadout(player, weaponId) then
		return
	end

	local weapon = WeaponConfig.Get(weaponId)
	if not weapon or weapon.FireMode ~= "Utility" then
		return
	end

	local now = os.clock()
	local prev = lastUtilityTime[player] or 0
	if now - prev < weapon.FireRate * 0.85 then
		return
	end
	lastUtilityTime[player] = now

	local char = player.Character
	local hrp = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	if not char or not hrp or not hum or hum.Health <= 0 then
		return
	end

	local match = MatchManager.GetPlayerMatch(player)

	if weapon.UtilityType == "Medkit" then
		hum.Health = math.min(hum.MaxHealth, hum.Health + 50)
		local sparkles = Instance.new("Sparkles")
		sparkles.SparkleColor = Color3.fromRGB(70, 255, 130)
		sparkles.Parent = hrp
		Debris:AddItem(sparkles, 1.2)
	elseif weapon.UtilityType == "JumpBoost" then
		local dir = if typeof(aimDir) == "Vector3" then Vector3.new(aimDir.X, 0, aimDir.Z) else Vector3.zero
		if dir.Magnitude > 0.1 then
			dir = dir.Unit
		end
		hrp.AssemblyLinearVelocity = dir * 42 + Vector3.new(0, 72, 0)
	elseif weapon.UtilityType == "Grenade" then
		local throwDir = if typeof(aimDir) == "Vector3" then aimDir.Unit else hrp.CFrame.LookVector
		local startPos = if typeof(origin) == "Vector3" and (origin - hrp.Position).Magnitude < 12
			then origin
			else (hrp.Position + Vector3.new(0, 1.5, 0))

		local grenade = Instance.new("Part")
		grenade.Name = "LiveGrenade"
		grenade.Shape = Enum.PartType.Ball
		grenade.Size = Vector3.new(0.85, 0.85, 0.85)
		grenade.Color = Color3.fromRGB(75, 155, 85)
		grenade.Material = Enum.Material.Neon
		grenade.CFrame = CFrame.new(startPos + throwDir * 2.2)
		grenade.CanCollide = true
		grenade.Parent = Workspace
		grenade.AssemblyLinearVelocity = throwDir * 78 + Vector3.new(0, 20, 0)

		task.delay(1.15, function()
			if grenade and grenade.Parent then
				local pos = grenade.Position
				grenade:Destroy()
				triggerExplosion(player, match, pos, weapon.BlastRadius or 18, weapon.Damage, weapon.DisplayName)
			end
		end)
		Debris:AddItem(grenade, 3)
	end
end

function CombatServer.Init()
	fireWeaponRemote.OnServerEvent:Connect(handleFire)
	useUtilityRemote.OnServerEvent:Connect(handleUseUtility)
	Players.PlayerRemoving:Connect(function(player)
		lastFireTime[player] = nil
		lastUtilityTime[player] = nil
	end)
end

return CombatServer
