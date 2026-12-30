--!strict
-- ServerScriptService/Server/MapBuilder.luau
-- Studio에 커스텀 로비/맵이 아직 없을 때, 즉시 플레이 가능한 기본 로비와 1v1 아레나 맵을 자동 생성합니다.
-- 마스터가 ServerStorage/Maps/<MapId> 또는 Workspace/Lobby 를 직접 제작해 두면 그것을 우선 사용합니다.

local Lighting = game:GetService("Lighting")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Configs.GameConfig)
local MapConfig = require(ReplicatedStorage.Shared.Configs.MapConfig)

local MapBuilder = {}

-- 사이버 아레나 스타일 조명 & 대기 효과 자동 세팅
function MapBuilder.SetupLighting()
	Lighting.ClockTime = 16.8
	Lighting.Brightness = 2.3
	Lighting.Ambient = Color3.fromRGB(70, 78, 98)
	Lighting.OutdoorAmbient = Color3.fromRGB(95, 105, 130)
	Lighting.GlobalShadows = true

	if not Lighting:FindFirstChild("RivalsAtmosphere") then
		local atmo = Instance.new("Atmosphere")
		atmo.Name = "RivalsAtmosphere"
		atmo.Density = 0.22
		atmo.Offset = 0.25
		atmo.Color = Color3.fromRGB(165, 195, 240)
		atmo.Decay = Color3.fromRGB(95, 110, 145)
		atmo.Glare = 0.2
		atmo.Haze = 1.2
		atmo.Parent = Lighting
	end

	if not Lighting:FindFirstChild("RivalsBloom") then
		local bloom = Instance.new("BloomEffect")
		bloom.Name = "RivalsBloom"
		bloom.Intensity = 0.35
		bloom.Size = 18
		bloom.Threshold = 1.1
		bloom.Parent = Lighting
	end
end

local function makePart(props: {
	Name: string?,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3?,
	Material: Enum.Material?,
	Transparency: number?,
	CanCollide: boolean?,
	Parent: Instance,
}): Part
	local part = Instance.new("Part")
	part.Name = props.Name or "Part"
	part.Size = props.Size
	part.CFrame = props.CFrame
	part.Color = props.Color or Color3.fromRGB(163, 162, 165)
	part.Material = props.Material or Enum.Material.SmoothPlastic
	part.Transparency = props.Transparency or 0
	part.CanCollide = if props.CanCollide ~= nil then props.CanCollide else true
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = props.Parent
	return part
end

local function makeWedge(props: {
	Name: string?,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3?,
	Material: Enum.Material?,
	Parent: Instance,
}): WedgePart
	local wedge = Instance.new("WedgePart")
	wedge.Name = props.Name or "Ramp"
	wedge.Size = props.Size
	wedge.CFrame = props.CFrame
	wedge.Color = props.Color or Color3.fromRGB(130, 140, 155)
	wedge.Material = props.Material or Enum.Material.SmoothPlastic
	wedge.Anchored = true
	wedge.Parent = props.Parent
	return wedge
end

local function attachLabel(parent: BasePart, text: string, color: Color3?)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "PadLabel"
	billboard.Size = UDim2.fromOffset(180, 50)
	billboard.StudsOffset = Vector3.new(0, 4.5, 0)
	billboard.AlwaysOnTop = true
	billboard.Parent = parent

	local label = Instance.new("TextLabel")
	label.Name = "Title"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = color or Color3.fromRGB(255, 255, 255)
	label.TextStrokeTransparency = 0.2
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Parent = billboard
end

-- 기본 로비 및 1v1 듀얼 패드 생성
function MapBuilder.EnsureLobby(): Folder
	local existingLobby = Workspace:FindFirstChild("Lobby")
	if existingLobby and existingLobby:IsA("Folder") then
		return existingLobby
	end

	local lobby = Instance.new("Folder")
	lobby.Name = "Lobby"
	lobby.Parent = Workspace

	local origin = GameConfig.LobbyOrigin

	-- 로비 바닥
	makePart({
		Name = "LobbyFloor",
		Size = Vector3.new(120, 2, 120),
		CFrame = CFrame.new(origin - Vector3.new(0, 1, 0)),
		Color = Color3.fromRGB(34, 38, 48),
		Material = Enum.Material.Concrete,
		Parent = lobby,
	})

	-- 로비 네온 바닥 장식 라인
	for _, zOff in ipairs({ -30, 12 }) do
		makePart({
			Name = "LobbyNeonStrip_" .. tostring(zOff),
			Size = Vector3.new(108, 0.2, 0.8),
			CFrame = CFrame.new(origin + Vector3.new(0, 0.05, zOff)),
			Color = Color3.fromRGB(70, 185, 255),
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = lobby,
		})
	end

	-- 로비 실시간 랭킹 전광판 (SurfaceGui)
	local boardPart = makePart({
		Name = "LeaderboardBoard",
		Size = Vector3.new(26, 14, 1.5),
		CFrame = CFrame.new(origin + Vector3.new(0, 9, -36)),
		Color = Color3.fromRGB(20, 24, 34),
		Material = Enum.Material.SmoothPlastic,
		Parent = lobby,
	})
	makePart({
		Name = "LeaderboardFrameNeon",
		Size = Vector3.new(26.8, 0.5, 1.8),
		CFrame = CFrame.new(origin + Vector3.new(0, 16.2, -36)),
		Color = Color3.fromRGB(255, 195, 55),
		Material = Enum.Material.Neon,
		Parent = lobby,
	})
	local sGui = Instance.new("SurfaceGui")
	sGui.Name = "BoardGui"
	sGui.Face = Enum.NormalId.Back
	sGui.CanvasSize = Vector2.new(650, 350)
	sGui.Parent = boardPart

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(18, 21, 30)
	bg.Parent = sGui

	local header = Instance.new("TextLabel")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 52)
	header.BackgroundColor3 = Color3.fromRGB(28, 33, 46)
	header.Text = "🏆 RIVALS 랭킹 보드 (승수 · 연승 · 킬)"
	header.TextColor3 = Color3.fromRGB(255, 215, 75)
	header.Font = Enum.Font.GothamBlack
	header.TextSize = 26
	header.Parent = bg

	local rows = Instance.new("TextLabel")
	rows.Name = "Rows"
	rows.Size = UDim2.new(1, -36, 1, -68)
	rows.Position = UDim2.fromOffset(18, 60)
	rows.BackgroundTransparency = 1
	rows.TextColor3 = Color3.fromRGB(230, 236, 248)
	rows.Font = Enum.Font.GothamBold
	rows.TextSize = 22
	rows.TextXAlignment = Enum.TextXAlignment.Left
	rows.TextYAlignment = Enum.TextYAlignment.Top
	rows.Text = "플레이어 집계 중..."
	rows.Parent = bg

	-- 로비 스폰 포인트
	local spawnLoc = Instance.new("SpawnLocation")
	spawnLoc.Name = "LobbySpawn"
	spawnLoc.Size = Vector3.new(12, 1, 12)
	spawnLoc.CFrame = CFrame.new(origin + Vector3.new(0, 0.5, 30))
	spawnLoc.Anchored = true
	spawnLoc.Color = Color3.fromRGB(70, 130, 220)
	spawnLoc.Material = Enum.Material.Neon
	spawnLoc.Transparency = 0.35
	spawnLoc.Neutral = true
	spawnLoc.Parent = lobby

	-- 1v1 및 1v1v1 듀얼 패드 세트 생성 (GameConfig.DuelPadPresets 기반)
	local padsFolder = Instance.new("Folder")
	padsFolder.Name = "DuelPads"
	padsFolder.Parent = lobby

	local presets = GameConfig.DuelPadPresets
	local spacing = 24
	local startX = -((#presets - 1) * spacing) / 2

	for i, preset in ipairs(presets) do
		local padGroup = Instance.new("Model")
		padGroup.Name = "DuelPad_" .. tostring(i)
		padGroup:SetAttribute("ModeLabel", preset.Label)
		padGroup:SetAttribute("TeamSize", preset.TeamSize)
		padGroup:SetAttribute("VsBot", preset.VsBot == true)
		padGroup.Parent = padsFolder

		local center = origin + Vector3.new(startX + (i - 1) * spacing, 0.25, -10)

		-- 중앙 안내 기둥
		local centerSign = makePart({
			Name = "CenterSign",
			Size = Vector3.new(2, 1, 2),
			CFrame = CFrame.new(center + Vector3.new(0, 0.5, 0)),
			Color = if preset.VsBot then Color3.fromRGB(185, 105, 250) else Color3.fromRGB(255, 200, 60),
			Material = Enum.Material.Neon,
			Parent = padGroup,
		})
		local subtitle = if preset.VsBot then "혼자 올라서면 AI 봇과 1v1!" else "패드에 올라서세요"
		attachLabel(centerSign, preset.Label .. "\n" .. subtitle, Color3.fromRGB(255, 225, 100))

		local teamCount = #preset.Teams
		for tIdx, teamName in ipairs(preset.Teams) do
			local offset: Vector3
			if teamCount == 1 then
				offset = Vector3.new(0, 0, 5.5)
			elseif teamCount == 2 then
				offset = Vector3.new(if tIdx == 1 then -6.2 else 6.2, 0, 0)
			else
				-- 3팀 이상은 중심을 둘러싼 원형(삼각형) 배치
				local angle = ((tIdx - 1) / teamCount) * math.pi * 2 - math.pi / 2
				offset = Vector3.new(math.cos(angle) * 7.2, 0, math.sin(angle) * 7.2)
			end

			local teamColor = if preset.VsBot
				then (GameConfig.TeamColors.Bot or Color3.fromRGB(180, 95, 245))
				else (GameConfig.TeamColors[teamName] or Color3.fromRGB(200, 200, 200))
			local pad = makePart({
				Name = teamName .. "Pad",
				Size = Vector3.new(6.8, 0.5, 6.8),
				CFrame = CFrame.new(center + offset),
				Color = teamColor,
				Material = Enum.Material.Neon,
				Transparency = 0.2,
				Parent = padGroup,
			})
			pad:SetAttribute("TeamName", teamName)
			attachLabel(pad, if preset.VsBot then "SOLO START" else string.upper(teamName), teamColor)
		end
	end

	return lobby
end

-- 공통 맵 프레임워크 (바닥, 외벽, 스폰 폴더)
local function createBaseArenaModel(mapId: string, width: number, length: number, wallHeight: number): (Model, Folder, Folder, Folder)
	local model = Instance.new("Model")
	model.Name = mapId

	local geo = Instance.new("Folder")
	geo.Name = "Geometry"
	geo.Parent = model

	local spawns = Instance.new("Folder")
	spawns.Name = "Spawns"
	spawns.Parent = model

	local redSpawns = Instance.new("Folder")
	redSpawns.Name = "Red"
	redSpawns.Parent = spawns

	local blueSpawns = Instance.new("Folder")
	blueSpawns.Name = "Blue"
	blueSpawns.Parent = spawns

	local greenSpawns = Instance.new("Folder")
	greenSpawns.Name = "Green"
	greenSpawns.Parent = spawns

	local yellowSpawns = Instance.new("Folder")
	yellowSpawns.Name = "Yellow"
	yellowSpawns.Parent = spawns

	-- 바닥 (PrimaryPart)
	local floor = makePart({
		Name = "Floor",
		Size = Vector3.new(width, 2, length),
		CFrame = CFrame.new(0, -1, 0),
		Color = Color3.fromRGB(58, 63, 74),
		Material = Enum.Material.Concrete,
		Parent = geo,
	})
	model.PrimaryPart = floor

	-- 외벽 4면 + 네온 상단 트림
	local wallColor = Color3.fromRGB(34, 38, 48)
	local neonTrimColor = Color3.fromRGB(65, 195, 255)
	makePart({
		Name = "WallNorth",
		Size = Vector3.new(width + 4, wallHeight, 2),
		CFrame = CFrame.new(0, wallHeight / 2, -length / 2 - 1),
		Color = wallColor,
		Parent = geo,
	})
	makePart({
		Name = "NeonNorth",
		Size = Vector3.new(width, 0.6, 0.4),
		CFrame = CFrame.new(0, wallHeight - 1.5, -length / 2 + 0.1),
		Color = Color3.fromRGB(240, 75, 75),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = geo,
	})
	makePart({
		Name = "WallSouth",
		Size = Vector3.new(width + 4, wallHeight, 2),
		CFrame = CFrame.new(0, wallHeight / 2, length / 2 + 1),
		Color = wallColor,
		Parent = geo,
	})
	makePart({
		Name = "NeonSouth",
		Size = Vector3.new(width, 0.6, 0.4),
		CFrame = CFrame.new(0, wallHeight - 1.5, length / 2 - 0.1),
		Color = Color3.fromRGB(70, 155, 245),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = geo,
	})
	makePart({
		Name = "WallWest",
		Size = Vector3.new(2, wallHeight, length),
		CFrame = CFrame.new(-width / 2 - 1, wallHeight / 2, 0),
		Color = wallColor,
		Parent = geo,
	})
	makePart({
		Name = "NeonWest",
		Size = Vector3.new(0.4, 0.6, length),
		CFrame = CFrame.new(-width / 2 + 0.1, wallHeight - 1.5, 0),
		Color = neonTrimColor,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = geo,
	})
	makePart({
		Name = "WallEast",
		Size = Vector3.new(2, wallHeight, length),
		CFrame = CFrame.new(width / 2 + 1, wallHeight / 2, 0),
		Color = wallColor,
		Parent = geo,
	})
	makePart({
		Name = "NeonEast",
		Size = Vector3.new(0.4, 0.6, length),
		CFrame = CFrame.new(width / 2 - 0.1, wallHeight - 1.5, 0),
		Color = Color3.fromRGB(70, 210, 120),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = geo,
	})

	-- 관전 카메라 위치
	makePart({
		Name = "SpectateCamera",
		Size = Vector3.new(1, 1, 1),
		CFrame = CFrame.lookAt(Vector3.new(width * 0.4, wallHeight * 0.85, 0), Vector3.new(0, 4, 0)),
		Transparency = 1,
		CanCollide = false,
		Parent = model,
	})

	-- 스폰 포인트 (팀전 및 1v1v1/1v1v1v1 확장을 위해 4방향 팀당 3개씩 미리 배치)
	for idx = -1, 1 do
		makePart({
			Name = "RedSpawn_" .. tostring(idx + 2),
			Size = Vector3.new(4, 1, 4),
			CFrame = CFrame.new(idx * 10, 1, -length / 2 + 12) * CFrame.Angles(0, math.pi, 0),
			Color = Color3.fromRGB(220, 70, 70),
			Transparency = 0.6,
			CanCollide = false,
			Parent = redSpawns,
		})
		makePart({
			Name = "BlueSpawn_" .. tostring(idx + 2),
			Size = Vector3.new(4, 1, 4),
			CFrame = CFrame.new(idx * 10, 1, length / 2 - 12),
			Color = Color3.fromRGB(70, 150, 235),
			Transparency = 0.6,
			CanCollide = false,
			Parent = blueSpawns,
		})
		makePart({
			Name = "GreenSpawn_" .. tostring(idx + 2),
			Size = Vector3.new(4, 1, 4),
			CFrame = CFrame.new(width / 2 - 10, 1, idx * 10) * CFrame.Angles(0, math.pi / 2, 0),
			Color = Color3.fromRGB(70, 210, 120),
			Transparency = 0.6,
			CanCollide = false,
			Parent = greenSpawns,
		})
		makePart({
			Name = "YellowSpawn_" .. tostring(idx + 2),
			Size = Vector3.new(4, 1, 4),
			CFrame = CFrame.new(-width / 2 + 10, 1, idx * 10) * CFrame.Angles(0, -math.pi / 2, 0),
			Color = Color3.fromRGB(245, 205, 65),
			Transparency = 0.6,
			CanCollide = false,
			Parent = yellowSpawns,
		})
	end

	return model, geo, redSpawns, blueSpawns
end

-- 스타일 1: 라이벌 클래식 대칭형 아레나
local function buildArenaClassic(mapId: string): Model
	local model, geo = createBaseArenaModel(mapId, 96, 120, 26)

	-- 중앙 엄폐물 (교전 핵심 포인트)
	makePart({
		Name = "CenterBlock",
		Size = Vector3.new(16, 8, 10),
		CFrame = CFrame.new(0, 4, 0),
		Color = Color3.fromRGB(230, 145, 56),
		Material = Enum.Material.SmoothPlastic,
		Parent = geo,
	})

	-- 양측 2층 플랫폼 + 램프 (좌/우 대칭)
	for _, side in ipairs({ -1, 1 }) do
		local xPos = side * 32
		-- 2층 플랫폼
		makePart({
			Name = "HighGround_" .. tostring(side),
			Size = Vector3.new(18, 1.5, 36),
			CFrame = CFrame.new(xPos, 10, 0),
			Color = Color3.fromRGB(85, 95, 110),
			Parent = geo,
		})
		-- 2층 난간 엄폐물
		makePart({
			Name = "HighCover_" .. tostring(side),
			Size = Vector3.new(1.5, 4, 16),
			CFrame = CFrame.new(xPos - side * 8.2, 12.75, 0),
			Color = Color3.fromRGB(110, 120, 138),
			Parent = geo,
		})
		-- 남/북 램프
		makeWedge({
			Name = "RampNorth_" .. tostring(side),
			Size = Vector3.new(10, 10, 18),
			CFrame = CFrame.new(xPos, 5, -27),
			Color = Color3.fromRGB(120, 130, 145),
			Parent = geo,
		})
		makeWedge({
			Name = "RampSouth_" .. tostring(side),
			Size = Vector3.new(10, 10, 18),
			CFrame = CFrame.new(xPos, 5, 27) * CFrame.Angles(0, math.pi, 0),
			Color = Color3.fromRGB(120, 130, 145),
			Parent = geo,
		})
	end

	-- 스폰 앞 저높이 엄폐물 (스폰킬 방지)
	for _, zSide in ipairs({ -1, 1 }) do
		makePart({
			Name = "SpawnCover_" .. tostring(zSide),
			Size = Vector3.new(20, 6, 3),
			CFrame = CFrame.new(0, 3, zSide * 34),
			Color = Color3.fromRGB(95, 105, 120),
			Parent = geo,
		})
	end

	return model
end

-- 스타일 2: 컨테이너 박스 근접전 맵
local function buildContainersBox(mapId: string): Model
	local model, geo = createBaseArenaModel(mapId, 80, 96, 22)

	local containerColors = {
		Color3.fromRGB(190, 65, 65),
		Color3.fromRGB(60, 125, 190),
		Color3.fromRGB(215, 165, 55),
		Color3.fromRGB(70, 155, 95),
	}

	local placements = {
		{ pos = Vector3.new(0, 5, 0), size = Vector3.new(10, 10, 22), rot = 0, c = 1 },
		{ pos = Vector3.new(-22, 5, -18), size = Vector3.new(10, 10, 20), rot = 0.25, c = 2 },
		{ pos = Vector3.new(22, 5, 18), size = Vector3.new(10, 10, 20), rot = 0.25, c = 2 },
		{ pos = Vector3.new(22, 5, -18), size = Vector3.new(18, 10, 10), rot = -0.2, c = 3 },
		{ pos = Vector3.new(-22, 5, 18), size = Vector3.new(18, 10, 10), rot = -0.2, c = 3 },
		{ pos = Vector3.new(0, 3, -28), size = Vector3.new(14, 6, 4), rot = 0, c = 4 },
		{ pos = Vector3.new(0, 3, 28), size = Vector3.new(14, 6, 4), rot = 0, c = 4 },
	}

	for i, item in ipairs(placements) do
		makePart({
			Name = "Container_" .. tostring(i),
			Size = item.size,
			CFrame = CFrame.new(item.pos) * CFrame.Angles(0, item.rot, 0),
			Color = containerColors[item.c],
			Material = Enum.Material.Metal,
			Parent = geo,
		})
	end

	return model
end

-- ServerStorage/Maps 폴더에 누락된 기본 맵 자동 채우기
function MapBuilder.EnsureMaps(): Folder
	local mapsFolder = ServerStorage:FindFirstChild("Maps") :: Folder?
	if not mapsFolder then
		mapsFolder = Instance.new("Folder")
		mapsFolder.Name = "Maps"
		mapsFolder.Parent = ServerStorage
	end

	for _, mapDef in ipairs(MapConfig.GetAll()) do
		if not mapsFolder:FindFirstChild(mapDef.Id) then
			local built: Model? = nil
			if mapDef.BuiltinStyle == "Arena" then
				built = buildArenaClassic(mapDef.Id)
			elseif mapDef.BuiltinStyle == "Containers" then
				built = buildContainersBox(mapDef.Id)
			end
			if built then
				built.Parent = mapsFolder
			end
		end
	end

	return mapsFolder
end

return MapBuilder
