# Roblox Rivals 스타일 1v1 FPS (MVP)

설계서에 따라 구현된 **1v1 아레나 FPS (팀전 확장 가능)** 프로젝트입니다.
아직 3D 맵이나 커스텀 총 모델을 만들지 않았더라도, 서버 시작 시 **기본 로비·듀얼 패드·아레나 맵 2종·1인칭 총기 뷰모델이 자동 생성**되어 즉시 테스트할 수 있습니다.

---

## 1. 프로젝트 구조

```text
roblox/
├── default.project.json                  # Rojo 프로젝트 설정
└── src/
    ├── shared/                           # ReplicatedStorage/Shared
    │   ├── Remotes.luau                  # RemoteEvent 자동 생성/조회
    │   └── Configs/
    │       ├── GameConfig.luau           # 매치 규칙(TeamSize, 승수, 이동/슬라이딩)
    │       ├── WeaponConfig.luau         # 무기 스탯 레지스트리 (마스터 확장 포인트)
    │       └── MapConfig.luau            # 맵 레지스트리 (마스터 확장 포인트)
    ├── server/                           # ServerScriptService/Server
    │   ├── init.server.luau              # 서버 부트스트랩
    │   ├── DataManager.luau              # 승수/킬수/코인 + DataStore + 로드아웃
    │   ├── MapBuilder.luau               # 로비/기본 맵 2종 자동 생성기
    │   ├── MapManager.luau               # 동시 다중 매치용 아레나 슬롯 할당
    │   ├── MatchManager.luau             # 팀 배열 기반 라운드/매치 엔진
    │   ├── QueueManager.luau             # 로비 1v1 듀얼 패드 매칭
    │   └── CombatServer.luau             # 서버 Raycast 검증/데미지/헤드샷/킬피드
    └── client/                           # StarterPlayerScripts/Client
        ├── init.client.luau              # 클라이언트 부트스트랩
        ├── ViewModelController.luau      # 1인칭 무기 뷰모델 + 반동/장전 모션
        ├── WeaponClient.luau             # 사격/장전/슬롯(1,2,3)/스프린트/슬라이딩
        └── HudController.luau            # 스코어보드/로드아웃 UI/히트마커/킬피드
```

---

## 2. Roblox Studio에서 실행하는 방법

### 방법 A. Rojo 사용 (가장 빠름 · 추천)
1. **Rojo CLI 설치** (Windows PowerShell):
   - [Rojo Releases](https://github.com/rojo-rbx/rojo/releases)에서 `rojo.exe` 다운로드 후 PATH 추가 (또는 `winget` / `cargo` / `aftman` 사용)
2. **방법 A-1 (실시간 동기화)**:
   - Roblox Studio에 **Rojo 플러그인** 설치
   - 이 폴더에서 `rojo serve` 실행 → Studio에서 Rojo `Connect` 클릭
3. **방법 A-2 (`.rbxl` 파일로 바로 빌드)**:
   - 이 폴더에서 `rojo build -o Rivals1v1.rbxl` 실행
   - 생성된 `Rivals1v1.rbxl`을 Roblox Studio에서 더블클릭으로 열기

### 방법 B. Rojo 없이 수동 복사
Roblox Studio에서 빈 Baseplate를 열고 아래 위치에 스크립트를 그대로 복사합니다:
- `src/shared` → `ReplicatedStorage/Shared` (Folder + ModuleScripts)
- `src/server` → `ServerScriptService/Server` (`init.server.luau`는 Script, 나머지는 ModuleScript)
- `src/client` → `StarterPlayer/StarterPlayerScripts/Client` (`init.client.luau`는 LocalScript, 나머지는 ModuleScript)

---

## 3. 1v1 테스트 방법

1. Roblox Studio 상단 **Test** 탭 → **Clients and Servers** → **2 Players** 선택 후 **Start** 클릭
2. 두 캐릭터가 로비에 스폰되면, 각각 빨간색(**RED**)과 파란색(**BLUE**) 듀얼 패드 위에 올라섭니다.
3. 3초 카운트다운 후 아레나로 이동 → 무기 로드아웃 선택 → 5판 3선승제 1v1 시작!

### 조작키
- **좌클릭**: 사격 / 근접 공격
- **1 / 2 / 3**: 주무기 / 보조무기 / 근접무기 전환
- **R**: 장전
- **Shift**: 스프린트
- **C / LeftControl**: 슬라이딩

---

## 4. 마스터 확장 가이드 (코드 수정 없음)

### 새 무기 추가
1. `src/shared/Configs/WeaponConfig.luau`의 `Weapons` 테이블에 항목 1개 복붙 후 스탯 수정
2. (선택) 커스텀 3D 총기 모델이 있다면 `ReplicatedStorage/Assets/Weapons/<ModelName>`에 배치
   - 인게임 로드아웃 UI와 전투 시스템에 **자동 등록**됩니다.

### 새 맵 추가
1. `ServerStorage/Maps/<MapId>` 모델 생성 (내부에 `Spawns/Red`, `Spawns/Blue` 폴더와 스폰 파트 배치)
2. `src/shared/Configs/MapConfig.luau`에 항목 1개 추가

### 2v2 / 3v3 팀전으로 확장
- `src/shared/Configs/GameConfig.luau`의 `DefaultTeamSize`를 `2` 또는 `3`으로 변경하면 매치 엔진과 패드 감지 인원이 자동으로 팀전으로 동작합니다.
