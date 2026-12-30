--!strict
-- ReplicatedStorage/Shared/Configs/GameConfig.luau
-- 게임 전반 설정 (1v1 우선, 팀전 확장 가능)

local GameConfig = {
	-- 매치 기본 규칙 (추후 TeamSize = 2, 3 등으로 변경 시 팀전 자동 지원)
	DefaultTeamSize = 1,
	WinsToWin = 3, -- 5판 3선승제
	MaxRounds = 5,

	-- 타이밍 설정 (초)
	QueueCountdown = 3,      -- 패드 양쪽 탑승 후 시작 대기
	LoadoutDuration = 6,     -- 라운드 전 무기 선택 시간
	RoundCountdown = 3,      -- 라운드 시작 전 카운트다운 (이동 제한)
	RoundTimeLimit = 90,     -- 라운드 제한 시간
	RoundEndDelay = 3,       -- 라운드 종료 후 다음 라운드까지 대기
	MatchEndDelay = 5,       -- 매치 종료 후 로비 복귀 대기

	-- 아레나 슬롯 설정 (서버 내 동시 다중 1v1 매치 분리용)
	ArenaBaseOrigin = Vector3.new(0, 120, 0),
	ArenaSlotSpacing = 600,  -- 각 매치 아레나 간 거리
	MaxConcurrentArenas = 8,

	-- 로비 설정 (1v1 패드 2세트 + 1v1v1 패드 1세트 + 혼자 테스트용 SOLO vs BOT 패드 1세트)
	LobbyOrigin = Vector3.new(0, 5, 0),
	DuelPadPresets = {
		{ Label = "1v1 DUEL #1", Teams = { "Red", "Blue" }, TeamSize = 1, VsBot = false },
		{ Label = "1v1 DUEL #2", Teams = { "Red", "Blue" }, TeamSize = 1, VsBot = false },
		{ Label = "1v1v1 TRIO", Teams = { "Red", "Blue", "Green" }, TeamSize = 1, VsBot = false },
		{ Label = "SOLO vs BOT", Teams = { "Red" }, TeamSize = 1, VsBot = true },
	},

	-- 팀별 대표 색상
	TeamColors = {
		Red = Color3.fromRGB(235, 75, 75),
		Blue = Color3.fromRGB(75, 155, 245),
		Green = Color3.fromRGB(70, 210, 120),
		Yellow = Color3.fromRGB(245, 205, 65),
		Bot = Color3.fromRGB(180, 95, 245),
	},

	-- 플레이어 전투/이동 설정
	BaseHealth = 100,
	WalkSpeed = 18,
	SprintSpeed = 24,
	EnableFirstPersonLock = true, -- 라이벌 스타일 1인칭 시점
	EnableSlide = true,           -- C / LeftControl 슬라이딩
	SlideSpeed = 34,
	SlideDuration = 0.55,
	SlideCooldown = 1.2,

	-- 기본 로드아웃 (플레이어가 선택하지 않았을 때)
	DefaultLoadout = {
		Primary = "AssaultRifle",
		Secondary = "Handgun",
		Melee = "Knife",
		Utility = "FragGrenade",
	},

	-- 보상 (DataStore 저장용)
	RewardWinCoins = 50,
	RewardLossCoins = 15,
	RewardKillCoins = 10,
}

return GameConfig
