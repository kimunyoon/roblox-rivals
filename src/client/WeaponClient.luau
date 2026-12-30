--!strict
-- StarterPlayerScripts/Client/WeaponClient.luau
-- 클라이언트 사격, 우클릭 조준(ADS & 저격 스코프 줌), 장전, 무기 슬롯(1/2/3), 스프린트, 슬라이딩

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Configs.GameConfig)
local WeaponConfig = require(ReplicatedStorage.Shared.Configs.WeaponConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ViewModelController = require(script.Parent.ViewModelController)

local WeaponClient = {}

local localPlayer = Players.LocalPlayer
local fireWeaponRemote = Remotes.Get("FireWeapon")
local useUtilityRemote = Remotes.Get("UseUtility")
local weaponEffectRemote = Remotes.Get("WeaponEffect")
local explosionEffectRemote = Remotes.Get("ExplosionEffect")

local DEFAULT_FOV = 70

-- 상태 변수
local inMatch = false
local canFight = false
local currentSlot: WeaponConfig.WeaponSlot = "Primary"
local loadout: { Primary: string, Secondary: string, Melee: string, Utility: string } = {
	Primary = GameConfig.DefaultLoadout.Primary,
	Secondary = GameConfig.DefaultLoadout.Secondary,
	Melee = GameConfig.DefaultLoadout.Melee,
	Utility = GameConfig.DefaultLoadout.Utility,
}

local ammoByWeapon: { [string]: number } = {}
local isReloading = false
local isFiring = false
local isAiming = false
local lastShotTime = 0
local isSprinting = false
local isSliding = false
local lastSlideTime = 0

-- HUD 업데이트 콜백
local onAmmoChanged: ((weaponDef: WeaponConfig.WeaponDef, currentAmmo: number, isReloading: boolean) -> ())? = nil
local onScopeChanged: ((showScope: boolean, isAiming: boolean) -> ())? = nil

local function getActiveWeapon(): WeaponConfig.WeaponDef?
	local id = loadout[currentSlot]
	return WeaponConfig.Get(id)
end

local function notifyHud()
	if not onAmmoChanged then
		return
	end
	local weapon = getActiveWeapon()
	if weapon then
		local cur = ammoByWeapon[weapon.Id] or weapon.AmmoCapacity
		onAmmoChanged(weapon, cur, isReloading)
	end
end

local function updateAimVisuals()
	local weapon = getActiveWeapon()
	local canAim = canFight and not isReloading and weapon ~= nil and weapon.ZoomFOV ~= nil
	local activeAim = isAiming and canAim
	local useScope = activeAim and weapon ~= nil and weapon.UseScopeOverlay == true

	ViewModelController.SetAiming(activeAim)
	ViewModelController.SetHiddenByScope(useScope)

	-- 줌 중 마우스 감도 자동 조절
	if useScope then
		UserInputService.MouseDeltaSensitivity = 0.35
	elseif activeAim then
		UserInputService.MouseDeltaSensitivity = 0.65
	else
		UserInputService.MouseDeltaSensitivity = 1.0
	end

	if onScopeChanged then
		onScopeChanged(useScope, activeAim)
	end
end

local function updateWalkSpeed()
	local char = localPlayer.Character
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	if not hum or not canFight or isSliding then
		return
	end
	local weapon = getActiveWeapon()
	local mult = if weapon then weapon.WalkSpeedMultiplier else 1
	local aimMult = if isAiming then 0.72 else 1.0
	local base = if (isSprinting and not isAiming) then GameConfig.SprintSpeed else GameConfig.WalkSpeed
	hum.WalkSpeed = base * mult * aimMult
end

local function spawnTracer(startPos: Vector3, endPos: Vector3, color: Color3?)
	local dist = (endPos - startPos).Magnitude
	if dist < 0.5 then
		return
	end
	local beam = Instance.new("Part")
	beam.Name = "BulletTracer"
	beam.Anchored = true
	beam.CanCollide = false
	beam.CastShadow = false
	beam.Material = Enum.Material.Neon
	beam.Color = color or Color3.fromRGB(255, 230, 120)
	beam.Size = Vector3.new(0.08, 0.08, dist)
	beam.CFrame = CFrame.lookAt(startPos, endPos) * CFrame.new(0, 0, -dist / 2)
	beam.Parent = Workspace
	Debris:AddItem(beam, 0.06)
end

local function spawnImpactSparks(pos: Vector3)
	local p = Instance.new("Part")
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.Position = pos
	p.Anchored = true
	p.CanCollide = false
	p.Transparency = 1
	p.Parent = Workspace

	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(Color3.fromRGB(255, 225, 110), Color3.fromRGB(255, 110, 40))
	emitter.Size = NumberSequence.new(0.28, 0)
	emitter.Lifetime = NumberRange.new(0.12, 0.25)
	emitter.Speed = NumberRange.new(10, 22)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rate = 0
	emitter.Parent = p
	emitter:Emit(8)
	Debris:AddItem(p, 0.4)
end

local function spawnExplosionVisual(pos: Vector3, radius: number)
	local sphere = Instance.new("Part")
	sphere.Name = "ExplosionVFX"
	sphere.Shape = Enum.PartType.Ball
	sphere.Anchored = true
	sphere.CanCollide = false
	sphere.CastShadow = false
	sphere.Material = Enum.Material.Neon
	sphere.Color = Color3.fromRGB(255, 145, 40)
	sphere.Position = pos
	sphere.Size = Vector3.new(2, 2, 2)
	sphere.Transparency = 0.1
	sphere.Parent = Workspace

	local targetSize = Vector3.new(radius * 1.6, radius * 1.6, radius * 1.6)
	TweenService:Create(sphere, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = targetSize,
		Transparency = 1,
		Color = Color3.fromRGB(255, 65, 30),
	}):Play()
	Debris:AddItem(sphere, 0.38)

	-- 폭발 사운드 + 근처 카메라 흔들림
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://168143115"
	s.PlaybackSpeed = 0.45
	s.Volume = 0.85
	s.Parent = sphere
	s:Play()

	local cam = Workspace.CurrentCamera
	if cam and (cam.CFrame.Position - pos).Magnitude < radius * 3 then
		cam.CFrame = cam.CFrame * CFrame.Angles(math.rad(2.2), math.rad((math.random() - 0.5) * 3), 0)
	end
end

local function playSound(soundId: string?, volume: number?, pitch: number?)
	if not soundId or soundId == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = soundId
	sound.Volume = volume or 0.45
	sound.PlaybackSpeed = pitch or 1.0
	sound.Parent = Workspace.CurrentCamera
	sound:Play()
	Debris:AddItem(sound, 2)
end

function WeaponClient.PlayHitSound(isHeadshot: boolean, killed: boolean)
	if killed then
		playSound("rbxassetid://168143115", 0.5, 2.2)
	elseif isHeadshot then
		playSound("rbxassetid://168143115", 0.45, 2.6)
	else
		playSound("rbxassetid://168143115", 0.3, 1.8)
	end
end

function WeaponClient.SetSkin(skinId: string)
	ViewModelController.SetSkin(skinId)
end

function WeaponClient.EquipSlot(slot: WeaponConfig.WeaponSlot)
	if isReloading then
		isReloading = false
		ViewModelController.SetReloading(false)
	end
	currentSlot = slot
	local weapon = getActiveWeapon()
	if weapon then
		if ammoByWeapon[weapon.Id] == nil then
			ammoByWeapon[weapon.Id] = weapon.AmmoCapacity
		end
		ViewModelController.Equip(weapon.Id)
		updateAimVisuals()
		updateWalkSpeed()
		notifyHud()
	end
end

function WeaponClient.StartReload()
	if not canFight or isReloading then
		return
	end
	local weapon = getActiveWeapon()
	if not weapon or weapon.AmmoCapacity <= 0 then
		return
	end
	local cur = ammoByWeapon[weapon.Id] or 0
	if cur >= weapon.AmmoCapacity then
		return
	end

	isReloading = true
	ViewModelController.SetReloading(true)
	updateAimVisuals()
	playSound(weapon.Sounds.Reload, 0.35)
	notifyHud()

	local targetWeaponId = weapon.Id
	task.delay(weapon.ReloadTime, function()
		if not isReloading then
			return
		end
		local active = getActiveWeapon()
		if active and active.Id == targetWeaponId then
			ammoByWeapon[targetWeaponId] = weapon.AmmoCapacity
		end
		isReloading = false
		ViewModelController.SetReloading(false)
		updateAimVisuals()
		notifyHud()
	end)
end

local function tryShoot()
	if not canFight or isReloading then
		return
	end
	local weapon = getActiveWeapon()
	if not weapon then
		return
	end

	local now = os.clock()
	if now - lastShotTime < weapon.FireRate then
		return
	end

	if weapon.AmmoCapacity > 0 then
		local cur = ammoByWeapon[weapon.Id] or 0
		if cur <= 0 then
			if weapon.FireMode ~= "Utility" then
				WeaponClient.StartReload()
			end
			return
		end
		ammoByWeapon[weapon.Id] = cur - 1
	end

	lastShotTime = now
	notifyHud()

	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end

	local origin = cam.CFrame.Position
	local dir = cam.CFrame.LookVector

	-- 4번 유틸리티 사용 (수류탄 / 회복 킷 / 점프 부스터)
	if weapon.FireMode == "Utility" then
		ViewModelController.PlayFireMotion(weapon)
		playSound("rbxassetid://168143115", 0.35, 1.5)
		useUtilityRemote:FireServer(weapon.Id, origin, dir)
		return
	end

	-- 즉각적인 클라이언트 피드백 (무기별 발사/스윙/볼트액션 모션, 사운드, 트레이서)
	ViewModelController.PlayFireMotion(weapon)
	playSound(weapon.Sounds.Fire, 0.4, if weapon.Id == "Sniper" then 0.7 elseif weapon.Id == "SMG" then 1.35 else 1.0)

	-- 카메라 반동 (조준 시 살짝 감소)
	local recoilScale = if isAiming then 0.35 else 0.45
	cam.CFrame = cam.CFrame * CFrame.Angles(math.rad(weapon.RecoilKick * recoilScale), 0, 0)

	-- 저격 발사 후 볼트액션 동안 잠시 스코프 해제 느낌
	if weapon.UseScopeOverlay and isAiming then
		ViewModelController.SetHiddenByScope(false)
		if onScopeChanged then
			onScopeChanged(false, false)
		end
		task.delay(0.45, function()
			updateAimVisuals()
		end)
	end

	if weapon.FireMode ~= "Melee" then
		local muzzlePos = ViewModelController.GetMuzzlePosition()
		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		rayParams.FilterDescendantsInstances = if localPlayer.Character then { localPlayer.Character } else {}
		local hit = Workspace:Raycast(origin, dir * weapon.Range, rayParams)
		local endPos = if hit then hit.Position else (origin + dir * weapon.Range)
		spawnTracer(muzzlePos, endPos, if weapon.FireMode == "Explosive" then Color3.fromRGB(255, 130, 50) else Color3.fromRGB(255, 225, 110))
		if hit then
			spawnImpactSparks(hit.Position)
		end
	end

	-- 서버 검증 요청
	fireWeaponRemote:FireServer(weapon.Id, origin, dir)

	-- 탄창이 비면 자동 장전
	if weapon.AmmoCapacity > 0 and (ammoByWeapon[weapon.Id] or 0) <= 0 then
		WeaponClient.StartReload()
	end
end

local function trySlide()
	if not GameConfig.EnableSlide or not canFight or isSliding then
		return
	end
	local now = os.clock()
	if now - lastSlideTime < GameConfig.SlideCooldown then
		return
	end
	local char = localPlayer.Character
	local hrp = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	if not hrp or not hum or hum.MoveDirection.Magnitude < 0.1 then
		return
	end

	isSliding = true
	lastSlideTime = now
	hum.WalkSpeed = GameConfig.SlideSpeed
	ViewModelController.SetSliding(true)

	local slideDir = hum.MoveDirection.Unit
	local bv = Instance.new("LinearVelocity")
	local att = Instance.new("Attachment")
	att.Parent = hrp
	bv.Attachment0 = att
	bv.MaxForce = 35000
	bv.VectorVelocity = slideDir * GameConfig.SlideSpeed
	bv.Parent = hrp

	task.delay(GameConfig.SlideDuration, function()
		bv:Destroy()
		att:Destroy()
		isSliding = false
		ViewModelController.SetSliding(false)
		updateWalkSpeed()
	end)
end

function WeaponClient.SetFiring(active: boolean)
	isFiring = active
	if active then
		tryShoot()
	end
end

function WeaponClient.SetAiming(active: boolean)
	isAiming = active
	updateAimVisuals()
	updateWalkSpeed()
end

function WeaponClient.ToggleAim(): boolean
	WeaponClient.SetAiming(not isAiming)
	return isAiming
end

function WeaponClient.TriggerSlide()
	trySlide()
end

function WeaponClient.GetCurrentSlot(): WeaponConfig.WeaponSlot
	return currentSlot
end

function WeaponClient.OnMatchStateChanged(stateData: any)
	inMatch = stateData.InMatch == true
	canFight = stateData.State == "Fighting"

	if type(stateData.Loadout) == "table" then
		loadout = {
			Primary = stateData.Loadout.Primary or GameConfig.DefaultLoadout.Primary,
			Secondary = stateData.Loadout.Secondary or GameConfig.DefaultLoadout.Secondary,
			Melee = stateData.Loadout.Melee or GameConfig.DefaultLoadout.Melee,
			Utility = stateData.Loadout.Utility or GameConfig.DefaultLoadout.Utility,
		}
	end

	if stateData.State == "Countdown" then
		ammoByWeapon = {}
		isReloading = false
		isAiming = false
		ViewModelController.SetReloading(false)
		WeaponClient.EquipSlot("Primary")
	end

	if GameConfig.EnableFirstPersonLock then
		if inMatch and (stateData.State == "Countdown" or stateData.State == "Fighting") then
			localPlayer.CameraMode = Enum.CameraMode.LockFirstPerson
			UserInputService.MouseIconEnabled = false
			ViewModelController.SetVisible(true)
		else
			localPlayer.CameraMode = Enum.CameraMode.Classic
			UserInputService.MouseIconEnabled = true
			ViewModelController.SetVisible(false)
		end
	end

	if not canFight then
		isFiring = false
		isAiming = false
	end
	updateAimVisuals()
	updateWalkSpeed()
	notifyHud()
end

function WeaponClient.SetAmmoCallback(cb: (weaponDef: WeaponConfig.WeaponDef, currentAmmo: number, isReloading: boolean) -> ())
	onAmmoChanged = cb
end

function WeaponClient.SetScopeCallback(cb: (showScope: boolean, isAiming: boolean) -> ())
	onScopeChanged = cb
end

function WeaponClient.Init()
	ViewModelController.Init()

	-- 입력 바인딩
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			isFiring = true
			tryShoot()
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			isAiming = true
			updateAimVisuals()
			updateWalkSpeed()
		elseif input.KeyCode == Enum.KeyCode.One then
			WeaponClient.EquipSlot("Primary")
		elseif input.KeyCode == Enum.KeyCode.Two then
			WeaponClient.EquipSlot("Secondary")
		elseif input.KeyCode == Enum.KeyCode.Three then
			WeaponClient.EquipSlot("Melee")
		elseif input.KeyCode == Enum.KeyCode.Four then
			WeaponClient.EquipSlot("Utility")
		elseif input.KeyCode == Enum.KeyCode.R then
			WeaponClient.StartReload()
		elseif input.KeyCode == Enum.KeyCode.LeftShift then
			isSprinting = true
			updateWalkSpeed()
		elseif input.KeyCode == Enum.KeyCode.C or input.KeyCode == Enum.KeyCode.LeftControl then
			trySlide()
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			isFiring = false
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			isAiming = false
			updateAimVisuals()
			updateWalkSpeed()
		elseif input.KeyCode == Enum.KeyCode.LeftShift then
			isSprinting = false
			updateWalkSpeed()
		end
	end)

	-- 자동 연사 + 부드러운 FOV 줌 보간 루프
	RunService.RenderStepped:Connect(function(dt: number)
		local cam = Workspace.CurrentCamera
		if cam then
			local weapon = getActiveWeapon()
			local targetFov = DEFAULT_FOV
			if canFight and isAiming and not isReloading and weapon and weapon.ZoomFOV then
				targetFov = weapon.ZoomFOV
			elseif canFight and isSliding then
				targetFov = DEFAULT_FOV + 10 -- 슬라이딩 시 속도감 FOV 확장
			elseif canFight and isSprinting and not isAiming then
				targetFov = DEFAULT_FOV + 5  -- 스프린트 시 살짝 확장
			end
			cam.FieldOfView += (targetFov - cam.FieldOfView) * math.min(1, dt * 12)
		end

		if isFiring and canFight then
			local weapon = getActiveWeapon()
			if weapon and weapon.FireMode == "Auto" then
				tryShoot()
			end
		end
	end)

	-- 상대방 발사 탄도 이펙트 수신
	weaponEffectRemote.OnClientEvent:Connect(function(data: any)
		if type(data) ~= "table" or type(data.EndPoints) ~= "table" then
			return
		end
		for _, endPos in ipairs(data.EndPoints) do
			if typeof(data.Origin) == "Vector3" and typeof(endPos) == "Vector3" then
				spawnTracer(data.Origin, endPos, Color3.fromRGB(255, 110, 90))
				spawnImpactSparks(endPos)
			end
		end
	end)

	-- 폭발 연출 수신
	explosionEffectRemote.OnClientEvent:Connect(function(data: any)
		if type(data) == "table" and typeof(data.Position) == "Vector3" then
			spawnExplosionVisual(data.Position, tonumber(data.Radius) or 15)
		end
	end)
end

return WeaponClient
