--!strict
-- StarterPlayerScripts/Client/ViewModelController.luau
-- 1인칭 무기 뷰모델 + ADS 조준, 마우스 스웨이, 걷기/스프린트 바빙, 슬라이딩 기울기,
-- 단검 베기 스윙, 저격 볼트액션/샷건 펌프, 장전 모션 지원

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local WeaponConfig = require(ReplicatedStorage.Shared.Configs.WeaponConfig)
local SkinConfig = require(ReplicatedStorage.Shared.Configs.SkinConfig)

local ViewModelController = {}

local localPlayer = Players.LocalPlayer

local currentModel: Model? = nil
local currentWeapon: WeaponConfig.WeaponDef? = nil
local currentSkinId: string = "Default"
local flashTime = 0
local muzzleFlashPart: BasePart? = nil
local muzzleLight: PointLight? = nil
local visible = false
local hiddenByScope = false

-- 애니메이션 상태값
local recoilKick = 0
local equipProgress = 0
local adsAlpha = 0
local targetAds = 0
local reloadAlpha = 0
local targetReload = 0
local slideAlpha = 0
local targetSlide = 0

-- 근접 베기 & 볼트액션/펌프 모션
local swingTime = 0
local swingDir = 1
local cycleTime = 0 -- 저격 볼트액션 / 샷건 펌프 모션 타이머

-- 이동 바빙 & 마우스 스웨이
local bobTime = 0
local swayOffset = Vector2.zero

local HIP_OFFSET = CFrame.new(0.85, -0.7, -1.65)
local ADS_OFFSET = CFrame.new(0, -0.44, -1.25)

local function buildFallbackModel(weapon: WeaponConfig.WeaponDef): Model
	local skin = SkinConfig.Get(currentSkinId)
	local model = Instance.new("Model")
	model.Name = "VM_" .. weapon.Id

	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = weapon.ModelSize
	body.Color = if currentSkinId == "Default" then weapon.Color else skin.Color
	body.Material = skin.Material
	body.Anchored = true
	body.CanCollide = false
	body.CastShadow = false
	body.Parent = model

	local muzzle = Instance.new("Part")
	muzzle.Name = "Muzzle"
	muzzle.Size = Vector3.new(0.15, 0.15, 0.15)
	muzzle.Transparency = 1
	muzzle.Anchored = true
	muzzle.CanCollide = false
	muzzle.CFrame = body.CFrame * CFrame.new(0, 0.05, -weapon.ModelSize.Z * 0.5)
	muzzle.Parent = model

	-- 총구 화염 (Muzzle Flash)
	local flash = Instance.new("Part")
	flash.Name = "MuzzleFlash"
	flash.Shape = Enum.PartType.Ball
	flash.Size = Vector3.new(0.45, 0.45, 0.45)
	flash.Color = Color3.fromRGB(255, 220, 95)
	flash.Material = Enum.Material.Neon
	flash.Transparency = 1
	flash.Anchored = true
	flash.CanCollide = false
	flash.CastShadow = false
	flash.CFrame = muzzle.CFrame * CFrame.new(0, 0, -0.2)
	flash.Parent = model

	local light = Instance.new("PointLight")
	light.Name = "FlashLight"
	light.Color = Color3.fromRGB(255, 200, 90)
	light.Range = 12
	light.Brightness = 0
	light.Parent = flash

	local accent = Instance.new("Part")
	accent.Name = "Accent"
	accent.Size = Vector3.new(weapon.ModelSize.X + 0.02, 0.08, weapon.ModelSize.Z * 0.6)
	accent.Color = skin.AccentColor
	accent.Material = Enum.Material.Neon
	accent.Anchored = true
	accent.CanCollide = false
	accent.CastShadow = false
	accent.CFrame = body.CFrame * CFrame.new(0, weapon.ModelSize.Y * 0.25, 0)
	accent.Parent = model

	-- 저격총이면 상단 스코프 파츠 자동 추가
	if weapon.UseScopeOverlay then
		local scope = Instance.new("Part")
		scope.Name = "Scope"
		scope.Shape = Enum.PartType.Cylinder
		scope.Size = Vector3.new(0.95, 0.22, 0.22)
		scope.Color = Color3.fromRGB(25, 28, 34)
		scope.Material = Enum.Material.Metal
		scope.Anchored = true
		scope.CanCollide = false
		scope.CastShadow = false
		scope.CFrame = body.CFrame * CFrame.new(0, weapon.ModelSize.Y * 0.65, 0.1) * CFrame.Angles(0, math.pi / 2, 0)
		scope.Parent = model
	end

	model.PrimaryPart = body
	return model
end

local function loadWeaponModel(weapon: WeaponConfig.WeaponDef): Model
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local weaponsFolder = if assets then assets:FindFirstChild("Weapons") else nil
	if weaponsFolder and weapon.ModelName then
		local template = weaponsFolder:FindFirstChild(weapon.ModelName)
		if template and template:IsA("Model") then
			local clone = template:Clone()
			for _, d in ipairs(clone:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored = true
					d.CanCollide = false
					d.CastShadow = false
				end
			end
			if not clone.PrimaryPart then
				local firstPart = clone:FindFirstChildWhichIsA("BasePart", true)
				if firstPart then
					clone.PrimaryPart = firstPart
				end
			end
			return clone
		end
	end
	return buildFallbackModel(weapon)
end

local function refreshVisibility()
	if currentModel then
		currentModel.Parent = if (visible and not hiddenByScope) then Workspace.CurrentCamera else nil
	end
end

function ViewModelController.Equip(weaponId: string)
	if currentModel then
		currentModel:Destroy()
		currentModel = nil
	end
	muzzleFlashPart = nil
	muzzleLight = nil

	local weapon = WeaponConfig.Get(weaponId)
	if not weapon then
		currentWeapon = nil
		return
	end

	currentWeapon = weapon
	currentModel = loadWeaponModel(weapon)
	if currentModel then
		muzzleFlashPart = currentModel:FindFirstChild("MuzzleFlash", true) :: BasePart?
		if muzzleFlashPart then
			muzzleLight = muzzleFlashPart:FindFirstChild("FlashLight") :: PointLight?
		end
	end
	equipProgress = 1
	recoilKick = 0
	swingTime = 0
	cycleTime = 0
	flashTime = 0
	refreshVisibility()
end

function ViewModelController.SetSkin(skinId: string)
	currentSkinId = skinId
	if currentWeapon then
		ViewModelController.Equip(currentWeapon.Id)
	end
end

function ViewModelController.SetVisible(isVisible: boolean)
	visible = isVisible
	refreshVisibility()
end

function ViewModelController.SetHiddenByScope(hidden: boolean)
	hiddenByScope = hidden
	refreshVisibility()
end

function ViewModelController.SetAiming(isAiming: boolean)
	targetAds = if isAiming then 1 else 0
end

function ViewModelController.SetSliding(isSliding: boolean)
	targetSlide = if isSliding then 1 else 0
end

function ViewModelController.SetReloading(isReloading: boolean)
	targetReload = if isReloading then 1 else 0
end

function ViewModelController.PlayFireMotion(weapon: WeaponConfig.WeaponDef)
	if weapon.FireMode == "Melee" or weapon.FireMode == "Utility" then
		swingTime = 0.28
		swingDir = -swingDir
	else
		recoilKick = math.min(0.65, recoilKick + weapon.RecoilKick * 0.14)
		flashTime = 0.055
		if weapon.Id == "Sniper" or weapon.FireMode == "Shotgun" or weapon.FireMode == "Explosive" then
			cycleTime = 0.42
		end
	end
end

function ViewModelController.GetMuzzlePosition(): Vector3
	local cam = Workspace.CurrentCamera
	if currentModel and not hiddenByScope then
		local muzzle = currentModel:FindFirstChild("Muzzle", true) :: BasePart?
		if muzzle then
			return muzzle.Position
		end
		if currentModel.PrimaryPart then
			return currentModel.PrimaryPart.Position
		end
	end
	return if cam then (cam.CFrame * CFrame.new(0, -0.15, -2)).Position else Vector3.zero
end

function ViewModelController.Init()
	RunService.RenderStepped:Connect(function(dt: number)
		local cam = Workspace.CurrentCamera
		if not cam or not currentModel or not visible then
			return
		end

		local alphaFast = math.min(1, dt * 14)
		local alphaMed = math.min(1, dt * 10)

		-- 총구 화염 업데이트
		if muzzleFlashPart then
			if flashTime > 0 then
				flashTime = math.max(0, flashTime - dt)
				muzzleFlashPart.Transparency = 0.15
				if muzzleLight then
					muzzleLight.Brightness = 3.2
				end
			else
				muzzleFlashPart.Transparency = 1
				if muzzleLight then
					muzzleLight.Brightness = 0
				end
			end
		end

		-- 레인보우 스킨 실시간 컬러 사이클
		local skin = SkinConfig.Get(currentSkinId)
		if skin.IsRainbow and currentModel.PrimaryPart then
			local hue = (os.clock() * 0.45) % 1
			local rainbowColor = Color3.fromHSV(hue, 0.85, 1)
			currentModel.PrimaryPart.Color = rainbowColor
			local accent = currentModel:FindFirstChild("Accent") :: BasePart?
			if accent then
				accent.Color = Color3.fromHSV((hue + 0.35) % 1, 0.9, 1)
			end
		end

		-- 보간 업데이트
		adsAlpha += (targetAds - adsAlpha) * alphaFast
		reloadAlpha += (targetReload - reloadAlpha) * alphaMed
		slideAlpha += (targetSlide - slideAlpha) * alphaMed
		equipProgress = math.max(0, equipProgress - dt * 4.5)
		recoilKick = math.max(0, recoilKick - dt * 4.2)

		-- 마우스 스웨이 (조준 중엔 최소화)
		local delta = UserInputService:GetMouseDelta()
		local swayScale = (1 - adsAlpha * 0.8) * 0.004
		local targetSway = Vector2.new(
			math.clamp(-delta.X * swayScale, -0.12, 0.12),
			math.clamp(delta.Y * swayScale, -0.1, 0.1)
		)
		swayOffset = swayOffset:Lerp(targetSway, alphaMed)

		-- 캐릭터 이동 속도 기반 바빙
		local speedRatio = 0
		local char = localPlayer.Character
		local hrp = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
		if hrp then
			local horizSpeed = Vector3.new(hrp.AssemblyLinearVelocity.X, 0, hrp.AssemblyLinearVelocity.Z).Magnitude
			speedRatio = math.clamp(horizSpeed / 22, 0, 1.3)
		end
		bobTime += dt * (4 + speedRatio * 7.5)
		local bobAmp = (0.008 + speedRatio * 0.032) * (1 - adsAlpha * 0.85)
		local bobX = math.sin(bobTime) * bobAmp
		local bobY = math.abs(math.cos(bobTime)) * bobAmp

		-- 기본 위치 <-> ADS 조준 위치 보간
		local baseCF = HIP_OFFSET:Lerp(ADS_OFFSET, adsAlpha)

		-- 장착 / 장전 / 슬라이딩 오프셋
		local equipCF = CFrame.new(0, -equipProgress * 0.6, equipProgress * 0.2) * CFrame.Angles(-equipProgress * 0.6, 0, 0)
		local reloadCF = CFrame.new(0, -reloadAlpha * 0.35, reloadAlpha * 0.15)
			* CFrame.Angles(-reloadAlpha * 0.55, reloadAlpha * 0.2, reloadAlpha * 0.45)
		local slideCF = CFrame.new(-slideAlpha * 0.15, -slideAlpha * 0.15, 0) * CFrame.Angles(0, 0, slideAlpha * 0.38)

		-- 반동 오프셋 (조준 중엔 덜 흔들림)
		local recoilMult = 1 - adsAlpha * 0.45
		local recoilCF = CFrame.new(0, recoilKick * 0.08 * recoilMult, recoilKick * recoilMult)
			* CFrame.Angles(recoilKick * 0.38 * recoilMult, 0, 0)

		-- 근접 베기 스윙 모션
		local swingCF = CFrame.identity
		if swingTime > 0 then
			swingTime = math.max(0, swingTime - dt)
			local t = 1 - (swingTime / 0.28)
			local slash = math.sin(t * math.pi)
			swingCF = CFrame.new(-swingDir * slash * 0.85, -slash * 0.25, -slash * 0.65)
				* CFrame.Angles(-slash * 0.8, swingDir * slash * 1.25, swingDir * slash * 0.7)
		end

		-- 저격 볼트액션 / 샷건 펌프 모션
		local cycleCF = CFrame.identity
		if cycleTime > 0 then
			cycleTime = math.max(0, cycleTime - dt)
			local t = 1 - (cycleTime / 0.42)
			local wave = math.sin(t * math.pi)
			cycleCF = CFrame.new(0.08 * wave, -0.05 * wave, 0.12 * wave)
				* CFrame.Angles(0.22 * wave, -0.12 * wave, -0.35 * wave)
		end

		local swayCF = CFrame.new(swayOffset.X + bobX, swayOffset.Y + bobY, 0)

		local finalCF = cam.CFrame
			* baseCF
			* swayCF
			* equipCF
			* reloadCF
			* slideCF
			* recoilCF
			* swingCF
			* cycleCF

		currentModel:PivotTo(finalCF)
	end)
end

return ViewModelController
