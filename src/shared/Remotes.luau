--!strict
-- ReplicatedStorage/Shared/Remotes.luau
-- 서버/클라이언트 간 RemoteEvent 중앙 관리 모듈

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local REMOTE_NAMES = {
	-- 전투 & 유틸리티
	"FireWeapon",      -- Client -> Server: 발사 요청
	"UseUtility",      -- Client -> Server: 4번 유틸리티 사용 (수류탄/회복킷/점프부스터)
	"ReloadWeapon",    -- Client -> Server: 장전 요청
	"EquipWeapon",     -- Client -> Server: 무기 슬롯 전환
	"WeaponEffect",    -- Server -> Clients: 총구/탄도 이펙트 브로드캐스트
	"ExplosionEffect", -- Server -> Clients: 유탄/수류탄 폭발 연출
	"HitConfirm",      -- Server -> Shooter: 히트마커/헤드샷/데미지 숫자 피드백
	"DamageTaken",     -- Server -> Victim: 피격 화면 빨간 비네트 피드백
	"KillFeed",        -- Server -> Clients: 킬 피드 알림

	-- 매칭 / 라운드 / 상점
	"MatchState",      -- Server -> Client: 매치 상태, 점수, 타이머, 상대 정보 동기화
	"SelectLoadout",   -- Client -> Server: 로드아웃(주/보조/근접/유틸) 선택
	"QueueStatus",     -- Server -> Client: 로비 듀얼 패드 대기 상태 알림
	"ShopAction",      -- Client -> Server: 스킨 구매/장착 요청
	"ShopSync",        -- Server -> Client: 코인/보유스킨/장착스킨/연승 동기화
}

local FOLDER_NAME = "RivalsRemotes"

local Remotes = {}

local function getOrCreateFolder(): Folder
	if RunService:IsServer() then
		local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME) :: Folder?
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = FOLDER_NAME
			folder.Parent = ReplicatedStorage
		end
		for _, name in ipairs(REMOTE_NAMES) do
			if not folder:FindFirstChild(name) then
				local event = Instance.new("RemoteEvent")
				event.Name = name
				event.Parent = folder
			end
		end
		return folder
	else
		return ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
	end
end

local folder = getOrCreateFolder()

function Remotes.Get(name: string): RemoteEvent
	local remote = folder:WaitForChild(name)
	return remote :: RemoteEvent
end

return Remotes
