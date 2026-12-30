--!strict
-- ReplicatedStorage/Shared/Configs/SkinConfig.luau
-- 마스터가 스킨을 쉽게 추가할 수 있는 무기 스킨 레지스트리

export type SkinDef = {
	Id: string,
	DisplayName: string,
	Price: number,
	Color: Color3,
	AccentColor: Color3,
	Material: Enum.Material,
	IsRainbow: boolean?,
}

local Skins: { [string]: SkinDef } = {
	Default = {
		Id = "Default",
		DisplayName = "기본",
		Price = 0,
		Color = Color3.fromRGB(52, 58, 72),
		AccentColor = Color3.fromRGB(245, 165, 50),
		Material = Enum.Material.Metal,
	},
	Crimson = {
		Id = "Crimson",
		DisplayName = "크림슨 레드",
		Price = 100,
		Color = Color3.fromRGB(165, 28, 38),
		AccentColor = Color3.fromRGB(255, 95, 95),
		Material = Enum.Material.SmoothPlastic,
	},
	NeonCyan = {
		Id = "NeonCyan",
		DisplayName = "네온 사이버",
		Price = 200,
		Color = Color3.fromRGB(20, 42, 65),
		AccentColor = Color3.fromRGB(0, 245, 255),
		Material = Enum.Material.Neon,
	},
	Gold = {
		Id = "Gold",
		DisplayName = "골드 챔피언",
		Price = 400,
		Color = Color3.fromRGB(235, 185, 45),
		AccentColor = Color3.fromRGB(255, 240, 140),
		Material = Enum.Material.Metal,
	},
	Galaxy = {
		Id = "Galaxy",
		DisplayName = "갤럭시 퍼플",
		Price = 600,
		Color = Color3.fromRGB(75, 30, 135),
		AccentColor = Color3.fromRGB(210, 110, 255),
		Material = Enum.Material.Neon,
	},
	Rainbow = {
		Id = "Rainbow",
		DisplayName = "레인보우 프리즘",
		Price = 1000,
		Color = Color3.fromRGB(255, 100, 100),
		AccentColor = Color3.fromRGB(255, 255, 255),
		Material = Enum.Material.Neon,
		IsRainbow = true,
	},
}

local SkinConfig = {}
SkinConfig.Skins = Skins

function SkinConfig.Get(skinId: string): SkinDef
	return Skins[skinId] or Skins.Default
end

function SkinConfig.GetAll(): { SkinDef }
	local list: { SkinDef } = {}
	for _, s in pairs(Skins) do
		table.insert(list, s)
	end
	table.sort(list, function(a, b)
		if a.Price ~= b.Price then
			return a.Price < b.Price
		end
		return a.Id < b.Id
	end)
	return list
end

return SkinConfig
