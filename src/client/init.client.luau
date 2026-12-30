--!strict
-- StarterPlayerScripts/Client/init.client.luau
-- 클라이언트 부트스트랩 (WeaponClient <-> HudController <-> Server Remotes 연결)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local HudController = require(script.HudController)
local WeaponClient = require(script.WeaponClient)

HudController.Init()
WeaponClient.Init()

WeaponClient.SetAmmoCallback(function(weaponDef, currentAmmo, isReloading)
	HudController.UpdateAmmo(weaponDef, currentAmmo, isReloading)
end)

WeaponClient.SetScopeCallback(function(showScope, isAiming)
	HudController.SetScopeState(showScope, isAiming)
end)

HudController.SetMobileCallbacks({
	OnFireChanged = function(active)
		WeaponClient.SetFiring(active)
	end,
	OnToggleAim = function()
		return WeaponClient.ToggleAim()
	end,
	OnReload = function()
		WeaponClient.StartReload()
	end,
	OnSlide = function()
		WeaponClient.TriggerSlide()
	end,
	OnSelectSlot = function(slot)
		WeaponClient.EquipSlot(slot)
	end,
})

Remotes.Get("MatchState").OnClientEvent:Connect(function(stateData)
	HudController.UpdateMatchState(stateData)
	WeaponClient.OnMatchStateChanged(stateData)
end)

Remotes.Get("QueueStatus").OnClientEvent:Connect(function(msg)
	if type(msg) == "string" then
		HudController.ShowQueueStatus(msg)
	end
end)

Remotes.Get("HitConfirm").OnClientEvent:Connect(function(data)
	if type(data) == "table" then
		HudController.ShowHitConfirm(data)
		WeaponClient.PlayHitSound(data.Headshot == true, data.Killed == true)
	end
end)

Remotes.Get("DamageTaken").OnClientEvent:Connect(function()
	HudController.ShowDamageFlash()
end)

Remotes.Get("KillFeed").OnClientEvent:Connect(function(data)
	if type(data) == "table" then
		HudController.AddKillFeed(data)
	end
end)

Remotes.Get("ShopSync").OnClientEvent:Connect(function(shopData)
	if type(shopData) == "table" then
		HudController.UpdateShopState(shopData)
		if type(shopData.EquippedSkin) == "string" then
			WeaponClient.SetSkin(shopData.EquippedSkin)
		end
	end
end)

-- 접속 직후 초기 코인/스킨 상태 동기화 요청
Remotes.Get("ShopAction"):FireServer("RequestSync")

print("[Rivals1v1] 클라이언트 v2.0 Full Rivals 초기화 완료!")
