--!strict
-- StarterPlayerScripts/Client/HudController.luau
-- 라이벌 스타일 미니멀 플랫 HUD, 동적 로드아웃 선택 UI, 크로스헤어/히트마커/킬피드

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Debris = game:GetService("Debris")

local GameConfig = require(ReplicatedStorage.Shared.Configs.GameConfig)
local WeaponConfig = require(ReplicatedStorage.Shared.Configs.WeaponConfig)
local SkinConfig = require(ReplicatedStorage.Shared.Configs.SkinConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local HudController = {}

local localPlayer = Players.LocalPlayer
local selectLoadoutRemote = Remotes.Get("SelectLoadout")
local shopActionRemote = Remotes.Get("ShopAction")

-- UI 참조
local screenGui: ScreenGui
local scoreboardFrame: Frame
local scoresContainer: Frame
local timerLabel: TextLabel
local mapLabel: TextLabel
local bannerLabel: TextLabel

local crosshairFrame: Frame
local scopeOverlay: Frame
local hitmarkerLabel: TextLabel
local damagePopupLabel: TextLabel

local healthFill: Frame
local healthText: TextLabel
local weaponNameLabel: TextLabel
local ammoLabel: TextLabel

local killFeedFolder: Frame
local loadoutFrame: Frame
local shopOpenBtn: TextButton
local shopModal: Frame
local shopCoinLabel: TextLabel
local shopSkinButtons: { [string]: TextButton } = {}
local damageFlashFrame: Frame
local mobileControlsFrame: Frame
local mobileAimBtn: TextButton
local weaponSlotBar: Frame
local weaponSlotButtons: { [string]: TextButton } = {}
local loadoutButtons: { [string]: { [string]: TextButton } } = {
	Primary = {},
	Secondary = {},
	Melee = {},
	Utility = {},
}

-- 모바일/터치 조작 콜백 (init.client.luau에서 WeaponClient와 연결)
export type MobileCallbacks = {
	OnFireChanged: (active: boolean) -> (),
	OnToggleAim: () -> boolean,
	OnReload: () -> (),
	OnSlide: () -> (),
	OnSelectSlot: (slot: WeaponConfig.WeaponSlot) -> (),
}
local mobileCallbacks: MobileCallbacks? = nil

local function addCorner(parent: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function makeLabel(props: {
	Name: string,
	Size: UDim2,
	Position: UDim2,
	AnchorPoint: Vector2?,
	Text: string,
	TextColor: Color3?,
	TextSize: number?,
	Font: Enum.Font?,
	BgTransparency: number?,
	BgColor: Color3?,
	Parent: Instance,
}): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Name = props.Name
	lbl.Size = props.Size
	lbl.Position = props.Position
	lbl.AnchorPoint = props.AnchorPoint or Vector2.new(0, 0)
	lbl.Text = props.Text
	lbl.TextColor3 = props.TextColor or Color3.fromRGB(255, 255, 255)
	lbl.TextSize = props.TextSize or 18
	lbl.Font = props.Font or Enum.Font.GothamBold
	lbl.BackgroundTransparency = if props.BgTransparency ~= nil then props.BgTransparency else 1
	lbl.BackgroundColor3 = props.BgColor or Color3.fromRGB(20, 22, 28)
	lbl.TextStrokeTransparency = 0.45
	lbl.Parent = props.Parent
	return lbl
end

local function buildLoadoutUI(parent: Instance)
	loadoutFrame = Instance.new("Frame")
	loadoutFrame.Name = "LoadoutModal"
	loadoutFrame.Size = UDim2.fromOffset(780, 360)
	loadoutFrame.Position = UDim2.fromScale(0.5, 0.54)
	loadoutFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	loadoutFrame.BackgroundColor3 = Color3.fromRGB(22, 25, 34)
	loadoutFrame.BackgroundTransparency = 0.08
	loadoutFrame.Visible = false
	loadoutFrame.ZIndex = 20
	loadoutFrame.Parent = parent
	addCorner(loadoutFrame, 12)

	-- 모바일 작은 화면에서도 잘리지 않도록 자동 축소
	if UserInputService.TouchEnabled then
		local scale = Instance.new("UIScale")
		scale.Scale = 0.62
		scale.Parent = loadoutFrame
	end

	makeLabel({
		Name = "Title",
		Size = UDim2.new(1, 0, 0, 44),
		Position = UDim2.fromOffset(0, 8),
		Text = "무기 & 유틸리티 로드아웃 선택",
		TextSize = 24,
		Parent = loadoutFrame,
	})

	local slots: { { Key: WeaponConfig.WeaponSlot, Label: string, X: number } } = {
		{ Key = "Primary", Label = "[1] 주무기", X = 18 },
		{ Key = "Secondary", Label = "[2] 보조무기", X = 206 },
		{ Key = "Melee", Label = "[3] 근접무기", X = 394 },
		{ Key = "Utility", Label = "[4] 유틸리티", X = 582 },
	}

	for _, slotInfo in ipairs(slots) do
		local col = Instance.new("Frame")
		col.Name = slotInfo.Key .. "Col"
		col.Size = UDim2.fromOffset(178, 286)
		col.Position = UDim2.fromOffset(slotInfo.X, 58)
		col.BackgroundColor3 = Color3.fromRGB(32, 36, 48)
		col.Parent = loadoutFrame
		addCorner(col, 8)

		makeLabel({
			Name = "Header",
			Size = UDim2.new(1, 0, 0, 32),
			Position = UDim2.fromOffset(0, 4),
			Text = slotInfo.Label,
			TextSize = 15,
			TextColor = Color3.fromRGB(255, 210, 90),
			Parent = col,
		})

		local weapons = WeaponConfig.GetBySlot(slotInfo.Key)
		for idx, w in ipairs(weapons) do
			local btn = Instance.new("TextButton")
			btn.Name = w.Id
			btn.Size = UDim2.new(1, -16, 0, 38)
			btn.Position = UDim2.fromOffset(8, 38 + (idx - 1) * 44)
			btn.BackgroundColor3 = Color3.fromRGB(48, 54, 70)
			btn.TextColor3 = Color3.fromRGB(255, 255, 255)
			btn.Font = Enum.Font.GothamBold
			btn.TextSize = 14
			btn.Text = w.DisplayName
			btn.Parent = col
			addCorner(btn, 6)

			btn.MouseButton1Click:Connect(function()
				selectLoadoutRemote:FireServer(slotInfo.Key, w.Id)
			end)

			loadoutButtons[slotInfo.Key][w.Id] = btn
		end
	end
end

local function buildShopUI(parent: Instance)
	-- 로비 우측 상단 상점 열기 버튼
	shopOpenBtn = Instance.new("TextButton")
	shopOpenBtn.Name = "ShopOpenButton"
	shopOpenBtn.Size = UDim2.fromOffset(132, 42)
	shopOpenBtn.Position = UDim2.new(1, -150, 0, 14)
	shopOpenBtn.BackgroundColor3 = Color3.fromRGB(235, 165, 45)
	shopOpenBtn.TextColor3 = Color3.fromRGB(20, 22, 30)
	shopOpenBtn.Font = Enum.Font.GothamBlack
	shopOpenBtn.TextSize = 16
	shopOpenBtn.Text = "🛒 스킨 상점"
	shopOpenBtn.ZIndex = 18
	shopOpenBtn.Parent = parent
	addCorner(shopOpenBtn, 8)

	shopModal = Instance.new("Frame")
	shopModal.Name = "ShopModal"
	shopModal.Size = UDim2.fromOffset(560, 340)
	shopModal.Position = UDim2.fromScale(0.5, 0.52)
	shopModal.AnchorPoint = Vector2.new(0.5, 0.5)
	shopModal.BackgroundColor3 = Color3.fromRGB(20, 24, 34)
	shopModal.BackgroundTransparency = 0.05
	shopModal.Visible = false
	shopModal.ZIndex = 25
	shopModal.Parent = parent
	addCorner(shopModal, 12)

	if UserInputService.TouchEnabled then
		local sc = Instance.new("UIScale")
		sc.Scale = 0.72
		sc.Parent = shopModal
	end

	makeLabel({
		Name = "ShopTitle",
		Size = UDim2.new(0.6, 0, 0, 44),
		Position = UDim2.fromOffset(18, 6),
		Text = "🎨 무기 스킨 상점",
		TextSize = 22,
		Parent = shopModal,
	}).TextXAlignment = Enum.TextXAlignment.Left

	shopCoinLabel = makeLabel({
		Name = "Coins",
		Size = UDim2.fromOffset(170, 36),
		Position = UDim2.new(1, -226, 0, 10),
		Text = "🪙 100 코인",
		TextSize = 17,
		TextColor = Color3.fromRGB(255, 220, 80),
		Parent = shopModal,
	})
	shopCoinLabel.TextXAlignment = Enum.TextXAlignment.Right

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.fromOffset(36, 36)
	closeBtn.Position = UDim2.new(1, -46, 0, 10)
	closeBtn.BackgroundColor3 = Color3.fromRGB(200, 65, 65)
	closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	closeBtn.Font = Enum.Font.GothamBlack
	closeBtn.TextSize = 18
	closeBtn.Text = "✕"
	closeBtn.ZIndex = 26
	closeBtn.Parent = shopModal
	addCorner(closeBtn, 8)
	closeBtn.MouseButton1Click:Connect(function()
		shopModal.Visible = false
	end)

	local grid = Instance.new("Frame")
	grid.Size = UDim2.new(1, -32, 1, -66)
	grid.Position = UDim2.fromOffset(16, 56)
	grid.BackgroundTransparency = 1
	grid.Parent = shopModal

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.fromOffset(166, 118)
	gridLayout.CellPadding = UDim2.fromOffset(14, 14)
	gridLayout.Parent = grid

	for _, skin in ipairs(SkinConfig.GetAll()) do
		local card = Instance.new("Frame")
		card.Name = "Skin_" .. skin.Id
		card.BackgroundColor3 = Color3.fromRGB(32, 37, 50)
		card.Parent = grid
		addCorner(card, 8)

		local preview = Instance.new("Frame")
		preview.Size = UDim2.new(1, -16, 0, 34)
		preview.Position = UDim2.fromOffset(8, 8)
		preview.BackgroundColor3 = skin.Color
		preview.BorderSizePixel = 0
		preview.Parent = card
		addCorner(preview, 6)

		local stripe = Instance.new("Frame")
		stripe.Size = UDim2.new(1, 0, 0, 8)
		stripe.Position = UDim2.new(0, 0, 1, -8)
		stripe.BackgroundColor3 = skin.AccentColor
		stripe.BorderSizePixel = 0
		stripe.Parent = preview

		makeLabel({
			Name = "Name",
			Size = UDim2.new(1, -12, 0, 24),
			Position = UDim2.fromOffset(6, 46),
			Text = skin.DisplayName,
			TextSize = 15,
			Parent = card,
		})

		local buyBtn = Instance.new("TextButton")
		buyBtn.Name = "ActionBtn"
		buyBtn.Size = UDim2.new(1, -16, 0, 32)
		buyBtn.Position = UDim2.fromOffset(8, 76)
		buyBtn.BackgroundColor3 = Color3.fromRGB(65, 145, 235)
		buyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		buyBtn.Font = Enum.Font.GothamBold
		buyBtn.TextSize = 14
		buyBtn.Text = if skin.Price == 0 then "장착" else string.format("🪙 %d", skin.Price)
		buyBtn.ZIndex = 26
		buyBtn.Parent = card
		addCorner(buyBtn, 6)

		buyBtn.MouseButton1Click:Connect(function()
			shopActionRemote:FireServer("SelectSkin", skin.Id)
		end)

		shopSkinButtons[skin.Id] = buyBtn
	end

	shopOpenBtn.MouseButton1Click:Connect(function()
		shopModal.Visible = not shopModal.Visible
		if shopModal.Visible then
			shopActionRemote:FireServer("RequestSync")
		end
	end)
end

local function highlightSelectedLoadout(loadout: any)
	if type(loadout) ~= "table" then
		return
	end
	for slotKey, btnMap in pairs(loadoutButtons) do
		local selectedId = loadout[slotKey]
		for weaponId, btn in pairs(btnMap) do
			if weaponId == selectedId then
				btn.BackgroundColor3 = Color3.fromRGB(235, 145, 45)
			else
				btn.BackgroundColor3 = Color3.fromRGB(48, 54, 70)
			end
		end
	end
end

local function buildUI()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "RivalsHUD"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.Parent = playerGui

	-- 0. 버전 표시 (최신 배포 확인용)
	makeLabel({
		Name = "VersionTag",
		Size = UDim2.fromOffset(140, 22),
		Position = UDim2.fromOffset(14, 10),
		Text = "v2.0 Full Rivals",
		TextSize = 13,
		TextColor3 = Color3.fromRGB(160, 175, 195),
		Parent = screenGui,
	}).TextXAlignment = Enum.TextXAlignment.Left

	-- 1. 상단 스코어보드 (2팀/3팀/N팀 동적 표시)
	scoreboardFrame = Instance.new("Frame")
	scoreboardFrame.Name = "Scoreboard"
	scoreboardFrame.Size = UDim2.fromOffset(420, 86)
	scoreboardFrame.Position = UDim2.new(0.5, 0, 0, 14)
	scoreboardFrame.AnchorPoint = Vector2.new(0.5, 0)
	scoreboardFrame.BackgroundColor3 = Color3.fromRGB(20, 23, 30)
	scoreboardFrame.BackgroundTransparency = 0.2
	scoreboardFrame.Visible = false
	scoreboardFrame.Parent = screenGui
	addCorner(scoreboardFrame, 10)

	timerLabel = makeLabel({
		Name = "Timer",
		Size = UDim2.new(0.5, 0, 0, 28),
		Position = UDim2.fromOffset(12, 4),
		Text = "1:30",
		TextSize = 20,
		Parent = scoreboardFrame,
	})
	timerLabel.TextXAlignment = Enum.TextXAlignment.Left

	mapLabel = makeLabel({
		Name = "MapName",
		Size = UDim2.new(0.5, -12, 0, 28),
		Position = UDim2.new(0.5, 0, 0, 4),
		Text = "클래식 아레나",
		TextSize = 13,
		TextColor = Color3.fromRGB(190, 200, 215),
		Parent = scoreboardFrame,
	})
	mapLabel.TextXAlignment = Enum.TextXAlignment.Right

	scoresContainer = Instance.new("Frame")
	scoresContainer.Name = "ScoresContainer"
	scoresContainer.Size = UDim2.new(1, -16, 0, 46)
	scoresContainer.Position = UDim2.fromOffset(8, 34)
	scoresContainer.BackgroundTransparency = 1
	scoresContainer.Parent = scoreboardFrame

	local scoreLayout = Instance.new("UIListLayout")
	scoreLayout.FillDirection = Enum.FillDirection.Horizontal
	scoreLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	scoreLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	scoreLayout.Padding = UDim.new(0, 8)
	scoreLayout.Parent = scoresContainer

	-- 2. 중앙 배너
	bannerLabel = makeLabel({
		Name = "Banner",
		Size = UDim2.fromOffset(600, 60),
		Position = UDim2.fromScale(0.5, 0.22),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Text = "",
		TextSize = 34,
		TextColor = Color3.fromRGB(255, 225, 95),
		Parent = screenGui,
	})

	-- 3. 중앙 크로스헤어 + 히트마커
	crosshairFrame = Instance.new("Frame")
	crosshairFrame.Name = "Crosshair"
	crosshairFrame.Size = UDim2.fromOffset(24, 24)
	crosshairFrame.Position = UDim2.fromScale(0.5, 0.5)
	crosshairFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	crosshairFrame.BackgroundTransparency = 1
	crosshairFrame.Visible = false
	crosshairFrame.Parent = screenGui

	local dot = Instance.new("Frame")
	dot.Size = UDim2.fromOffset(4, 4)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	dot.BorderSizePixel = 0
	dot.Parent = crosshairFrame
	addCorner(dot, 2)

	hitmarkerLabel = makeLabel({
		Name = "Hitmarker",
		Size = UDim2.fromOffset(36, 36),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Text = "✕",
		TextSize = 28,
		TextColor = Color3.fromRGB(255, 255, 255),
		Parent = screenGui,
	})
	hitmarkerLabel.TextTransparency = 1

	damagePopupLabel = makeLabel({
		Name = "DamagePopup",
		Size = UDim2.fromOffset(120, 32),
		Position = UDim2.new(0.5, 34, 0.5, -18),
		AnchorPoint = Vector2.new(0, 0.5),
		Text = "",
		TextSize = 22,
		TextColor = Color3.fromRGB(255, 230, 100),
		Parent = screenGui,
	})
	damagePopupLabel.TextTransparency = 1

	-- 4. 좌측 하단 체력바
	local hpBg = Instance.new("Frame")
	hpBg.Name = "HealthBar"
	hpBg.Size = UDim2.fromOffset(240, 28)
	hpBg.Position = UDim2.new(0, 28, 1, -56)
	hpBg.BackgroundColor3 = Color3.fromRGB(22, 25, 34)
	hpBg.BackgroundTransparency = 0.2
	hpBg.Parent = screenGui
	addCorner(hpBg, 6)

	healthFill = Instance.new("Frame")
	healthFill.Name = "Fill"
	healthFill.Size = UDim2.fromScale(1, 1)
	healthFill.BackgroundColor3 = Color3.fromRGB(70, 210, 115)
	healthFill.BorderSizePixel = 0
	healthFill.Parent = hpBg
	addCorner(healthFill, 6)

	healthText = makeLabel({
		Name = "HPText",
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromOffset(0, 0),
		Text = "HP 100 / 100",
		TextSize = 16,
		Parent = hpBg,
	})

	-- 5. 우측 하단 무기 & 탄약 HUD
	local ammoFrame = Instance.new("Frame")
	ammoFrame.Name = "AmmoFrame"
	ammoFrame.Size = UDim2.fromOffset(230, 74)
	ammoFrame.Position = UDim2.new(1, -258, 1, -100)
	ammoFrame.BackgroundColor3 = Color3.fromRGB(22, 25, 34)
	ammoFrame.BackgroundTransparency = 0.2
	ammoFrame.Parent = screenGui
	addCorner(ammoFrame, 8)

	weaponNameLabel = makeLabel({
		Name = "WeaponName",
		Size = UDim2.new(1, -16, 0, 24),
		Position = UDim2.fromOffset(8, 6),
		Text = "돌격소총",
		TextSize = 15,
		TextColor = Color3.fromRGB(255, 210, 90),
		Parent = ammoFrame,
	})

	ammoLabel = makeLabel({
		Name = "Ammo",
		Size = UDim2.new(1, -16, 0, 38),
		Position = UDim2.fromOffset(8, 30),
		Text = "30 / 30",
		TextSize = 28,
		Parent = ammoFrame,
	})

	-- 6. 우측 상단 킬 피드
	killFeedFolder = Instance.new("Frame")
	killFeedFolder.Name = "KillFeed"
	killFeedFolder.Size = UDim2.fromOffset(300, 180)
	killFeedFolder.Position = UDim2.new(1, -320, 0, 24)
	killFeedFolder.BackgroundTransparency = 1
	killFeedFolder.Parent = screenGui

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.Parent = killFeedFolder

	-- 7. 로드아웃 선택 모달 & 스킨 상점 & 피격 플래시
	buildLoadoutUI(screenGui)
	buildShopUI(screenGui)

	damageFlashFrame = Instance.new("Frame")
	damageFlashFrame.Name = "DamageFlash"
	damageFlashFrame.Size = UDim2.fromScale(1, 1)
	damageFlashFrame.BackgroundColor3 = Color3.fromRGB(220, 30, 30)
	damageFlashFrame.BackgroundTransparency = 1
	damageFlashFrame.BorderSizePixel = 0
	damageFlashFrame.ZIndex = 4
	damageFlashFrame.Parent = screenGui

	-- 8. 저격 스코프 오버레이
	scopeOverlay = Instance.new("Frame")
	scopeOverlay.Name = "ScopeOverlay"
	scopeOverlay.Size = UDim2.fromScale(1, 1)
	scopeOverlay.BackgroundTransparency = 1
	scopeOverlay.Visible = false
	scopeOverlay.ZIndex = 5
	scopeOverlay.Parent = screenGui

	-- 가로/세로 정밀 조준선
	local hLine = Instance.new("Frame")
	hLine.Size = UDim2.new(1, 0, 0, 2)
	hLine.Position = UDim2.fromScale(0, 0.5)
	hLine.AnchorPoint = Vector2.new(0, 0.5)
	hLine.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
	hLine.BorderSizePixel = 0
	hLine.Parent = scopeOverlay

	local vLine = Instance.new("Frame")
	vLine.Size = UDim2.new(0, 2, 1, 0)
	vLine.Position = UDim2.fromScale(0.5, 0)
	vLine.AnchorPoint = Vector2.new(0.5, 0)
	vLine.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
	vLine.BorderSizePixel = 0
	vLine.Parent = scopeOverlay

	-- 중앙 레드 도트
	local centerDot = Instance.new("Frame")
	centerDot.Size = UDim2.fromOffset(6, 6)
	centerDot.Position = UDim2.fromScale(0.5, 0.5)
	centerDot.AnchorPoint = Vector2.new(0.5, 0.5)
	centerDot.BackgroundColor3 = Color3.fromRGB(255, 60, 60)
	centerDot.BorderSizePixel = 0
	centerDot.Parent = scopeOverlay
	addCorner(centerDot, 3)

	-- 상하좌우 비네트(검정 테두리 프레임)
	local edges = {
		{ Pos = UDim2.fromScale(0, 0), Size = UDim2.fromScale(0.22, 1) },
		{ Pos = UDim2.fromScale(0.78, 0), Size = UDim2.fromScale(0.22, 1) },
		{ Pos = UDim2.fromScale(0.22, 0), Size = UDim2.fromScale(0.56, 0.14) },
		{ Pos = UDim2.fromScale(0.22, 0.86), Size = UDim2.fromScale(0.56, 0.14) },
	}
	for _, e in ipairs(edges) do
		local bar = Instance.new("Frame")
		bar.Position = e.Pos
		bar.Size = e.Size
		bar.BackgroundColor3 = Color3.fromRGB(8, 10, 14)
		bar.BackgroundTransparency = 0.08
		bar.BorderSizePixel = 0
		bar.Parent = scopeOverlay
	end

	-- 9. 하단 중앙 무기 슬롯 터치 바 (4슬롯: 주무기/보조/근접/유틸)
	weaponSlotBar = Instance.new("Frame")
	weaponSlotBar.Name = "WeaponSlotBar"
	weaponSlotBar.Size = UDim2.fromOffset(396, 48)
	weaponSlotBar.Position = UDim2.new(0.5, 0, 1, -60)
	weaponSlotBar.AnchorPoint = Vector2.new(0.5, 0)
	weaponSlotBar.BackgroundTransparency = 1
	weaponSlotBar.Visible = false
	weaponSlotBar.ZIndex = 12
	weaponSlotBar.Parent = screenGui

	local slotLayout = Instance.new("UIListLayout")
	slotLayout.FillDirection = Enum.FillDirection.Horizontal
	slotLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	slotLayout.Padding = UDim.new(0, 6)
	slotLayout.Parent = weaponSlotBar

	local slotDefs: { { Key: WeaponConfig.WeaponSlot, Label: string } } = {
		{ Key = "Primary", Label = "1 주무기" },
		{ Key = "Secondary", Label = "2 보조" },
		{ Key = "Melee", Label = "3 단검" },
		{ Key = "Utility", Label = "4 유틸" },
	}
	for _, s in ipairs(slotDefs) do
		local btn = Instance.new("TextButton")
		btn.Name = "Slot_" .. s.Key
		btn.Size = UDim2.fromOffset(92, 44)
		btn.BackgroundColor3 = Color3.fromRGB(30, 35, 48)
		btn.BackgroundTransparency = 0.15
		btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 14
		btn.Text = s.Label
		btn.ZIndex = 12
		btn.Parent = weaponSlotBar
		addCorner(btn, 8)

		btn.MouseButton1Click:Connect(function()
			if mobileCallbacks then
				mobileCallbacks.OnSelectSlot(s.Key)
			end
		end)
		weaponSlotButtons[s.Key] = btn
	end

	-- 10. 모바일 전용 FPS 터치 버튼 (발사 / 줌 / 장전 / 슬라이드)
	mobileControlsFrame = Instance.new("Frame")
	mobileControlsFrame.Name = "MobileControls"
	mobileControlsFrame.Size = UDim2.fromScale(1, 1)
	mobileControlsFrame.BackgroundTransparency = 1
	mobileControlsFrame.Visible = false
	mobileControlsFrame.ZIndex = 15
	mobileControlsFrame.Parent = screenGui

	local function makeTouchBtn(props: {
		Name: string,
		Size: UDim2,
		Position: UDim2,
		Text: string,
		Color: Color3,
		CornerRadius: number,
		TextSize: number?,
	}): TextButton
		local b = Instance.new("TextButton")
		b.Name = props.Name
		b.Size = props.Size
		b.Position = props.Position
		b.AnchorPoint = Vector2.new(0.5, 0.5)
		b.BackgroundColor3 = props.Color
		b.BackgroundTransparency = 0.22
		b.TextColor3 = Color3.fromRGB(255, 255, 255)
		b.Font = Enum.Font.GothamBlack
		b.TextSize = props.TextSize or 16
		b.Text = props.Text
		b.AutoButtonColor = true
		b.ZIndex = 15
		b.Parent = mobileControlsFrame
		addCorner(b, props.CornerRadius)
		return b
	end

	-- 우측 발사 버튼 (누르는 동안 연사)
	local fireBtn = makeTouchBtn({
		Name = "FireButton",
		Size = UDim2.fromOffset(88, 88),
		Position = UDim2.new(1, -135, 1, -155),
		Text = "발사",
		Color = Color3.fromRGB(225, 65, 65),
		CornerRadius = 44,
		TextSize = 20,
	})
	fireBtn.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			if mobileCallbacks then
				mobileCallbacks.OnFireChanged(true)
			end
		end
	end)
	fireBtn.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			if mobileCallbacks then
				mobileCallbacks.OnFireChanged(false)
			end
		end
	end)

	-- 발사 버튼 위: 줌 / 저격 스코프 토글 버튼
	mobileAimBtn = makeTouchBtn({
		Name = "AimButton",
		Size = UDim2.fromOffset(66, 66),
		Position = UDim2.new(1, -68, 1, -230),
		Text = "줌",
		Color = Color3.fromRGB(50, 125, 225),
		CornerRadius = 33,
		TextSize = 18,
	})
	mobileAimBtn.MouseButton1Click:Connect(function()
		if mobileCallbacks then
			mobileCallbacks.OnToggleAim()
		end
	end)

	-- 발사 버튼 왼쪽: 장전 버튼
	local reloadBtn = makeTouchBtn({
		Name = "ReloadButton",
		Size = UDim2.fromOffset(60, 60),
		Position = UDim2.new(1, -218, 1, -148),
		Text = "장전",
		Color = Color3.fromRGB(55, 65, 85),
		CornerRadius = 30,
		TextSize = 15,
	})
	reloadBtn.MouseButton1Click:Connect(function()
		if mobileCallbacks then
			mobileCallbacks.OnReload()
		end
	end)

	-- 슬라이딩 버튼
	local slideBtn = makeTouchBtn({
		Name = "SlideButton",
		Size = UDim2.fromOffset(64, 50),
		Position = UDim2.new(1, -218, 1, -214),
		Text = "슬라이드",
		Color = Color3.fromRGB(65, 165, 115),
		CornerRadius = 12,
		TextSize = 13,
	})
	slideBtn.MouseButton1Click:Connect(function()
		if mobileCallbacks then
			mobileCallbacks.OnSlide()
		end
	end)
end

local function bindHealthTracker(char: Model)
	local hum = char:WaitForChild("Humanoid", 5) :: Humanoid?
	if not hum then
		return
	end
	local function update()
		local hp = math.max(0, math.floor(hum.Health + 0.5))
		local maxHp = math.max(1, math.floor(hum.MaxHealth + 0.5))
		local ratio = math.clamp(hp / maxHp, 0, 1)
		healthFill.Size = UDim2.fromScale(ratio, 1)
		healthFill.BackgroundColor3 = if ratio > 0.35 then Color3.fromRGB(70, 210, 115) else Color3.fromRGB(235, 75, 75)
		healthText.Text = string.format("HP %d / %d", hp, maxHp)
	end
	hum.HealthChanged:Connect(update)
	update()
end

function HudController.SetMobileCallbacks(callbacks: MobileCallbacks)
	mobileCallbacks = callbacks
end

function HudController.UpdateMatchState(data: any)
	local inMatch = data.InMatch == true
	local isCombatPhase = inMatch and (data.State == "Fighting" or data.State == "Countdown")
	local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	local showMobileControls = isCombatPhase and (UserInputService.TouchEnabled or isTouch)
	scoreboardFrame.Visible = inMatch
	loadoutFrame.Visible = inMatch and data.State == "Loadout"
	shopOpenBtn.Visible = not inMatch
	if inMatch then
		shopModal.Visible = false
	end
	crosshairFrame.Visible = isCombatPhase
	weaponSlotBar.Visible = isCombatPhase
	mobileControlsFrame.Visible = showMobileControls

	if inMatch then
		-- 팀별 점수 동적 갱신 (1v1 = 2칸, 1v1v1 = 3칸)
		if type(data.TeamScores) == "table" then
			for _, child in ipairs(scoresContainer:GetChildren()) do
				if child:IsA("TextLabel") then
					child:Destroy()
				end
			end
			local count = math.max(1, #data.TeamScores)
			local chipWidth = math.floor((404 - (count - 1) * 8) / count)
			for _, entry in ipairs(data.TeamScores) do
				local teamColor = GameConfig.TeamColors[entry.Name] or Color3.fromRGB(220, 220, 220)
				local isMyTeam = entry.Name == data.Team
				local chip = makeLabel({
					Name = "Team_" .. tostring(entry.Name),
					Size = UDim2.fromOffset(chipWidth, 42),
					Position = UDim2.fromOffset(0, 0),
					Text = string.format("%s  %d", string.upper(tostring(entry.Name)), tonumber(entry.Score) or 0),
					TextSize = 20,
					TextColor = teamColor,
					BgTransparency = if isMyTeam then 0.1 else 0.45,
					BgColor = if isMyTeam then Color3.fromRGB(45, 52, 68) else Color3.fromRGB(28, 32, 42),
					Parent = scoresContainer,
				})
				addCorner(chip, 6)
			end
		end

		mapLabel.Text = string.format("R%d · %s", data.Round or 1, data.MapName or "")

		local sec = tonumber(data.Timer) or 0
		local m = math.floor(sec / 60)
		local s = math.floor(sec % 60)
		timerLabel.Text = string.format("%d:%02d", m, s)

		highlightSelectedLoadout(data.Loadout)
		if type(data.Loadout) == "table" then
			local slotPrefix = { Primary = "1 ", Secondary = "2 ", Melee = "3 ", Utility = "4 " }
			for slotKey, btn in pairs(weaponSlotButtons) do
				local wId = data.Loadout[slotKey]
				local def = if type(wId) == "string" then WeaponConfig.Get(wId) else nil
				if def then
					btn.Text = (slotPrefix[slotKey] or "") .. def.DisplayName
				end
			end
		end
	end

	if type(data.Message) == "string" and data.Message ~= "" then
		bannerLabel.Text = data.Message
	elseif data.State == "Fighting" then
		bannerLabel.Text = ""
	end
end

function HudController.ShowQueueStatus(msg: string)
	bannerLabel.Text = msg
	task.delay(1.5, function()
		if bannerLabel.Text == msg then
			bannerLabel.Text = ""
		end
	end)
end

function HudController.SetScopeState(showScope: boolean, isAiming: boolean)
	if scopeOverlay then
		scopeOverlay.Visible = showScope
	end
	if crosshairFrame and scoreboardFrame.Visible then
		crosshairFrame.Visible = not showScope and not isAiming
	end
	if mobileAimBtn then
		mobileAimBtn.BackgroundColor3 = if isAiming then Color3.fromRGB(235, 165, 40) else Color3.fromRGB(50, 125, 225)
		mobileAimBtn.Text = if isAiming then "줌 ON" else "줌"
	end
end

function HudController.ShowDamageFlash()
	if not damageFlashFrame then
		return
	end
	damageFlashFrame.BackgroundTransparency = 0.62
	TweenService:Create(damageFlashFrame, TweenInfo.new(0.32), { BackgroundTransparency = 1 }):Play()
end

function HudController.UpdateShopState(data: any)
	if type(data) ~= "table" then
		return
	end
	local coins = tonumber(data.Coins) or 0
	local streak = tonumber(data.Streak) or 0
	if shopCoinLabel then
		local streakTxt = if streak >= 2 then string.format("  🔥%d연승", streak) else ""
		shopCoinLabel.Text = string.format("🪙 %d 코인%s", coins, streakTxt)
	end
	local owned = if type(data.OwnedSkins) == "table" then data.OwnedSkins else {}
	local equipped = tostring(data.EquippedSkin or "Default")

	for _, skin in ipairs(SkinConfig.GetAll()) do
		local btn = shopSkinButtons[skin.Id]
		if btn then
			if skin.Id == equipped then
				btn.Text = "✓ 장착중"
				btn.BackgroundColor3 = Color3.fromRGB(65, 195, 115)
			elseif owned[skin.Id] then
				btn.Text = "장착"
				btn.BackgroundColor3 = Color3.fromRGB(70, 140, 235)
			elseif coins >= skin.Price then
				btn.Text = string.format("구매 (🪙 %d)", skin.Price)
				btn.BackgroundColor3 = Color3.fromRGB(235, 155, 45)
			else
				btn.Text = string.format("🪙 %d", skin.Price)
				btn.BackgroundColor3 = Color3.fromRGB(75, 80, 95)
			end
		end
	end
end

function HudController.UpdateAmmo(weaponDef: WeaponConfig.WeaponDef, currentAmmo: number, isReloading: boolean)
	weaponNameLabel.Text = string.format("%s  [1-4]", weaponDef.DisplayName)
	-- 현재 장착 중인 무기 슬롯 하이라이트
	for slotKey, btn in pairs(weaponSlotButtons) do
		if slotKey == weaponDef.Slot then
			btn.BackgroundColor3 = Color3.fromRGB(235, 145, 45)
		else
			btn.BackgroundColor3 = Color3.fromRGB(30, 35, 48)
		end
	end
	if mobileAimBtn then
		mobileAimBtn.Visible = weaponDef.ZoomFOV ~= nil
	end
	if weaponDef.AmmoCapacity <= 0 then
		ammoLabel.Text = "∞"
	elseif isReloading then
		ammoLabel.Text = "장전중..."
	else
		ammoLabel.Text = string.format("%d / %d", currentAmmo, weaponDef.AmmoCapacity)
	end
end

function HudController.ShowHitConfirm(data: any)
	local isHead = data.Headshot == true
	local dmg = tonumber(data.Damage) or 0
	local killed = data.Killed == true

	hitmarkerLabel.TextColor3 = if isHead or killed then Color3.fromRGB(255, 65, 65) else Color3.fromRGB(255, 255, 255)
	hitmarkerLabel.TextTransparency = 0
	TweenService:Create(hitmarkerLabel, TweenInfo.new(0.22), { TextTransparency = 1 }):Play()

	damagePopupLabel.Text = if isHead then string.format("-%d HEAD!", dmg) else string.format("-%d", dmg)
	damagePopupLabel.TextColor3 = if isHead then Color3.fromRGB(255, 85, 85) else Color3.fromRGB(255, 235, 110)
	damagePopupLabel.TextTransparency = 0
	damagePopupLabel.Position = UDim2.new(0.5, 34, 0.5, -18)
	TweenService:Create(
		damagePopupLabel,
		TweenInfo.new(0.45),
		{ TextTransparency = 1, Position = UDim2.new(0.5, 34, 0.5, -42) }
	):Play()
end

function HudController.AddKillFeed(data: any)
	local row = makeLabel({
		Name = "KillRow",
		Size = UDim2.fromOffset(290, 28),
		Position = UDim2.fromOffset(0, 0),
		Text = string.format("%s [%s%s] %s", data.Killer or "?", data.Weapon or "", if data.Headshot then " ★" else "", data.Victim or "?"),
		TextSize = 14,
		BgTransparency = 0.25,
		BgColor = Color3.fromRGB(20, 23, 30),
		Parent = killFeedFolder,
	})
	addCorner(row, 6)
	Debris:AddItem(row, 4)
end

function HudController.Init()
	buildUI()

	localPlayer.CharacterAdded:Connect(bindHealthTracker)
	if localPlayer.Character then
		bindHealthTracker(localPlayer.Character)
	end
end

return HudController
