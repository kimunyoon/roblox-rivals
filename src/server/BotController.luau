--!strict
-- ServerScriptService/Server/BotController.luau
-- 혼자서도 1v1 전투/무기/줌/모바일 조작을 바로 테스트할 수 있는 연습용 AI 봇 NPC

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Configs.GameConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local weaponEffectRemote = Remotes.Get("WeaponEffect")
local damageTakenRemote = Remotes.Get("DamageTaken")

export type BotInstance = {
	Model: Model,
	Humanoid: Humanoid,
	RootPart: BasePart,
	Alive: boolean,
	Active: boolean,
	Destroyed: boolean,
}

local BotController = {}

local function createBodyPart(props: {
	Name: string,
	Size: Vector3,
	Color: Color3,
	CFrame: CFrame,
	Parent: Instance,
}): Part
	local p = Instance.new("Part")
	p.Name = props.Name
	p.Size = props.Size
	p.Color = props.Color
	p.Material = Enum.Material.SmoothPlastic
	p.CFrame = props.CFrame
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = props.Parent
	return p
end

local function weld(part0: BasePart, part1: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = part0
	w.Part1 = part1
	w.Parent = part0
end

function BotController.SpawnBot(matchId: string, spawnCFrame: CFrame, onDied: () -> ()): BotInstance
	local model = Instance.new("Model")
	model.Name = "Rivals Bot"
	model:SetAttribute("IsBot", true)
	model:SetAttribute("MatchId", matchId)
	model:SetAttribute("BotTeam", "Bot")

	local baseCF = spawnCFrame + Vector3.new(0, 3.2, 0)

	local hrp = createBodyPart({
		Name = "HumanoidRootPart",
		Size = Vector3.new(2, 2, 1),
		Color = Color3.fromRGB(130, 80, 210),
		CFrame = baseCF,
		Parent = model,
	})
	hrp.Transparency = 1

	local torso = createBodyPart({
		Name = "Torso",
		Size = Vector3.new(2, 2, 1),
		Color = Color3.fromRGB(165, 85, 235),
		CFrame = baseCF,
		Parent = model,
	})
	weld(hrp, torso)

	local head = createBodyPart({
		Name = "Head",
		Size = Vector3.new(1.3, 1.3, 1.3),
		Color = Color3.fromRGB(245, 215, 165),
		CFrame = baseCF * CFrame.new(0, 1.65, 0),
		Parent = model,
	})
	weld(hrp, head)

	-- 봇 얼굴(바이저)
	local visor = createBodyPart({
		Name = "Visor",
		Size = Vector3.new(1.1, 0.35, 0.2),
		Color = Color3.fromRGB(255, 75, 75),
		CFrame = baseCF * CFrame.new(0, 1.75, -0.62),
		Parent = model,
	})
	visor.Material = Enum.Material.Neon
	visor.CanCollide = false
	weld(head, visor)

	-- 팔 & 다리
	local leftArm = createBodyPart({
		Name = "Left Arm",
		Size = Vector3.new(0.8, 2, 0.8),
		Color = Color3.fromRGB(140, 75, 200),
		CFrame = baseCF * CFrame.new(-1.45, 0, 0),
		Parent = model,
	})
	weld(hrp, leftArm)

	local rightArm = createBodyPart({
		Name = "Right Arm",
		Size = Vector3.new(0.8, 2, 0.8),
		Color = Color3.fromRGB(140, 75, 200),
		CFrame = baseCF * CFrame.new(1.45, 0, -0.3) * CFrame.Angles(math.rad(65), 0, 0),
		Parent = model,
	})
	weld(hrp, rightArm)

	-- 봇이 들고 있는 총
	local gun = createBodyPart({
		Name = "BotGun",
		Size = Vector3.new(0.3, 0.4, 2.0),
		Color = Color3.fromRGB(45, 50, 60),
		CFrame = baseCF * CFrame.new(1.45, 0.2, -1.5),
		Parent = model,
	})
	gun.CanCollide = false
	weld(hrp, gun)

	local leftLeg = createBodyPart({
		Name = "Left Leg",
		Size = Vector3.new(0.9, 2, 0.9),
		Color = Color3.fromRGB(45, 50, 65),
		CFrame = baseCF * CFrame.new(-0.5, -2, 0),
		Parent = model,
	})
	weld(hrp, leftLeg)

	local rightLeg = createBodyPart({
		Name = "Right Leg",
		Size = Vector3.new(0.9, 2, 0.9),
		Color = Color3.fromRGB(45, 50, 65),
		CFrame = baseCF * CFrame.new(0.5, -2, 0),
		Parent = model,
	})
	weld(hrp, rightLeg)

	local hum = Instance.new("Humanoid")
	hum.MaxHealth = GameConfig.BaseHealth
	hum.Health = GameConfig.BaseHealth
	hum.WalkSpeed = 15
	hum.DisplayName = "Rivals Bot"
	hum.Parent = model

	model.PrimaryPart = hrp
	model.Parent = Workspace

	local bot: BotInstance = {
		Model = model,
		Humanoid = hum,
		RootPart = hrp,
		Alive = true,
		Active = false,
		Destroyed = false,
	}

	hum.Died:Once(function()
		bot.Alive = false
		onDied()
	end)

	return bot
end

function BotController.StartAI(bot: BotInstance, targetPlayer: Player)
	bot.Active = true
	task.spawn(function()
		local strafeDir = 1
		local nextStrafeSwitch = os.clock() + 1.5
		local nextShot = os.clock() + 0.8

		while bot.Active and bot.Alive and not bot.Destroyed and bot.Model.Parent do
			task.wait(0.15)
			if not targetPlayer.Parent then
				break
			end
			local targetChar = targetPlayer.Character
			local targetRoot = if targetChar then targetChar:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
			local targetHum = if targetChar then targetChar:FindFirstChildOfClass("Humanoid") else nil
			if not targetRoot or not targetHum or targetHum.Health <= 0 then
				continue
			end

			local myPos = bot.RootPart.Position
			local toTarget = targetRoot.Position - myPos
			local dist = toTarget.Magnitude
			local flatDir = Vector3.new(toTarget.X, 0, toTarget.Z)
			if flatDir.Magnitude > 0.1 then
				flatDir = flatDir.Unit
			else
				flatDir = Vector3.new(0, 0, -1)
			end

			local now = os.clock()
			if now >= nextStrafeSwitch then
				strafeDir = -strafeDir
				nextStrafeSwitch = now + math.random(10, 22) / 10
				if math.random() < 0.35 then
					bot.Humanoid.Jump = true
				end
			end

			-- 적정 교전 거리 유지 + 좌우 무빙
			local rightVec = Vector3.new(-flatDir.Z, 0, flatDir.X)
			local moveVec = rightVec * strafeDir * 12
			if dist > 45 then
				moveVec += flatDir * 16
			elseif dist < 18 then
				moveVec -= flatDir * 10
			end
			bot.Humanoid:MoveTo(myPos + moveVec)

			-- 주기적 사격 (연습하기 좋은 적당한 난이도)
			if now >= nextShot and dist <= 160 then
				nextShot = now + 0.75
				local head = bot.Model:FindFirstChild("Head") :: BasePart?
				local origin = if head then head.Position else myPos + Vector3.new(0, 1.5, 0)
				local aimDir = (targetRoot.Position - origin).Unit

				-- 약간의 탄퍼짐 적용
				local spread = math.rad(4.5)
				local cf = CFrame.lookAt(Vector3.zero, aimDir)
					* CFrame.Angles((math.random() - 0.5) * 2 * spread, (math.random() - 0.5) * 2 * spread, 0)
				local shotDir = cf.LookVector

				local rayParams = RaycastParams.new()
				rayParams.FilterType = Enum.RaycastFilterType.Exclude
				rayParams.FilterDescendantsInstances = { bot.Model }
				local hit = Workspace:Raycast(origin, shotDir * 180, rayParams)
				local endPos = if hit then hit.Position else (origin + shotDir * 180)

				-- 트레이서 표시
				weaponEffectRemote:FireClient(targetPlayer, {
					WeaponId = "AssaultRifle",
					Origin = origin,
					EndPoints = { endPos },
				})

				if hit and hit.Instance and hit.Instance:IsDescendantOf(targetChar) then
					targetHum:TakeDamage(9)
					damageTakenRemote:FireClient(targetPlayer, 9)
				end
			end
		end
	end)
end

function BotController.Destroy(bot: BotInstance?)
	if not bot then
		return
	end
	bot.Active = false
	bot.Alive = false
	bot.Destroyed = true
	if bot.Model and bot.Model.Parent then
		bot.Model:Destroy()
	end
end

return BotController
