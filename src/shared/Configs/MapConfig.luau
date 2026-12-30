--!strict
-- ReplicatedStorage/Shared/Configs/MapConfig.luau
-- ============================================================================
-- [마스터 맵 추가 가이드]
-- 새 맵을 추가할 때:
-- 1. ServerStorage/Maps/<MapId> 모델 생성
--    내부 필수 구성:
--      - Spawns/Red  (폴더 안에 Spawn 파트 1개 이상)
--      - Spawns/Blue (폴더 안에 Spawn 파트 1개 이상)
--      - SpectateCamera (선택: 관전 카메라 위치 파트)
-- 2. 아래 Maps 테이블에 항목 1개 추가
-- * 모델이 ServerStorage/Maps에 없으면 내장 AutoBuilder가 기본 지형을 자동 생성합니다.
-- ============================================================================

export type MapDef = {
	Id: string,
	DisplayName: string,
	Description: string,
	BuiltinStyle: "Arena" | "Containers" | "Custom",
}

local Maps: { [string]: MapDef } = {
	Arena_Classic = {
		Id = "Arena_Classic",
		DisplayName = "클래식 아레나",
		Description = "중앙 엄폐물과 양측 2층 램프가 있는 대칭형 1v1 아레나",
		BuiltinStyle = "Arena",
	},
	Containers_Box = {
		Id = "Containers_Box",
		DisplayName = "컨테이너 박스",
		Description = "컨테이너 엄폐물 위주의 초근접 빠른 교전 맵",
		BuiltinStyle = "Containers",
	},
}

local MapConfig = {}
MapConfig.Maps = Maps

function MapConfig.Get(mapId: string): MapDef?
	return Maps[mapId]
end

function MapConfig.GetAll(): { MapDef }
	local list = {}
	for _, def in pairs(Maps) do
		table.insert(list, def)
	end
	table.sort(list, function(a, b)
		return a.Id < b.Id
	end)
	return list
end

function MapConfig.GetRandom(): MapDef
	local list = MapConfig.GetAll()
	return list[math.random(1, #list)]
end

return MapConfig
