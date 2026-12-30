--!strict
-- ServerScriptService/Server/init.server.luau
-- 서버 부트스트랩 (모든 서버 매니저 초기화)

local DataManager = require(script.DataManager)
local MapManager = require(script.MapManager)
local MatchManager = require(script.MatchManager)
local QueueManager = require(script.QueueManager)
local CombatServer = require(script.CombatServer)

DataManager.Init()
MapManager.Init()
MatchManager.Init()
QueueManager.Init()
CombatServer.Init()

print("[Rivals1v1] 서버 초기화 완료! 로비 1v1 듀얼 패드가 준비되었습니다.")
