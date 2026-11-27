-- @ScriptType: Script
-- GameServer (Script) — положи в ServerScriptService
-- Строит карту, спавнит монеты, хранит данные игроков, яйца, питомцы,
-- перерождения, ежедневные награды, «Монетный дождь» и глобальный топ.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")
local Lighting = game:GetService("Lighting")

local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local S = Config.ZoneSize
local SPAWN_POS = Vector3.new(-S / 2 + 15, 0.5, 0)

---------------------------------------------------------------- DATASTORE
local store, orderedStore
do
	local ok, err = pcall(function()
		store = DataStoreService:GetDataStore("CoinIsland_Data_v1")
		orderedStore = DataStoreService:GetOrderedDataStore("CoinIsland_Top_v1")
	end)
	if not ok then
		warn("[Монетный Остров] Сохранения недоступны (опубликуй игру и включи API Services):", err)
		store, orderedStore = nil, nil
	end
end

---------------------------------------------------------------- REMOTES
local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
local function remote(name)
	local r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = remotes
	return r
end
local DataUpdate = remote("DataUpdate")
local BuyUpgrade = remote("BuyUpgrade")
local DoRebirth = remote("Rebirth")
local ClaimDaily = remote("ClaimDaily")
local HatchResult = remote("HatchResult")
local Notify = remote("Notify")
local Collected = remote("Collected")
local RequestData = remote("RequestData")
remotes.Parent = ReplicatedStorage

---------------------------------------------------------------- КАРТА
local function part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props.Shape then
		p.Shape = props.Shape
	end
	for k, v in pairs(props) do
		if k ~= "Parent" and k ~= "Shape" then
			p[k] = v
		end
	end
	p.Parent = props.Parent
	return p
end

-- вертикальный цилиндр (у цилиндра в Roblox ось — X)
local function vcyl(pos, height, diameter, props)
	props.Shape = Enum.PartType.Cylinder
	props.Size = Vector3.new(height, diameter, diameter)
	props.CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90))
	return part(props)
end

local function decorate(i, cx, parent)
	local rng = Random.new(i * 1337)
	local half = S / 2 - 8
	local placed = 0
	local tries = 0
	while placed < 16 and tries < 200 do
		tries += 1
		local x = cx + rng:NextNumber(-half, half)
		local z = rng:NextNumber(-half, half)
		local lx = x - cx
		local blocked = math.abs(z) < 12                                  -- центральная дорожка
			or (z < -S / 2 + 36 and math.abs(lx) < 16)                    -- место яйца
			or (i == 1 and lx < -30 and math.abs(z) < 25)                 -- спавн
			or (i == 1 and z > S / 2 - 20 and math.abs(lx + 20) < 20)     -- доска рекордов
			or math.abs(lx) > half - 4                                    -- края у ворот
		if not blocked then
			placed += 1
			local base = Vector3.new(x, 0, z)
			if i == 1 then -- деревья
				local h = rng:NextNumber(5, 8)
				vcyl(base + Vector3.new(0, h / 2, 0), h, 1.6, { Color = Color3.fromRGB(110, 75, 45), Material = Enum.Material.Wood, Parent = parent })
				local d = rng:NextNumber(6, 9)
				part({ Shape = Enum.PartType.Ball, Size = Vector3.new(d, d, d), CFrame = CFrame.new(base + Vector3.new(0, h + d / 3, 0)),
					Color = Color3.fromRGB(60, 160 + rng:NextInteger(0, 50), 60), Material = Enum.Material.Grass, Parent = parent })
			elseif i == 2 then -- кактусы
				local h = rng:NextNumber(5, 9)
				vcyl(base + Vector3.new(0, h / 2, 0), h, 1.8, { Color = Color3.fromRGB(70, 150, 70), Parent = parent })
				vcyl(base + Vector3.new(1.4, h * 0.65, 0), h * 0.35, 1.1, { Color = Color3.fromRGB(70, 150, 70), Parent = parent })
			elseif i == 3 then -- ледяные кристаллы
				local h = rng:NextNumber(6, 14)
				part({ Size = Vector3.new(2.5, h, 2.5), CFrame = CFrame.new(base + Vector3.new(0, h / 2 - 0.5, 0)) * CFrame.Angles(rng:NextNumber(-0.25, 0.25), rng:NextNumber(0, 3), rng:NextNumber(-0.25, 0.25)),
					Color = Color3.fromRGB(150, 220, 255), Material = Enum.Material.Glass, Transparency = 0.25, Parent = parent })
			elseif i == 4 then -- камни и лава
				if rng:NextNumber() < 0.5 then
					vcyl(base + Vector3.new(0, 0.05, 0), 0.2, rng:NextNumber(6, 10), { Color = Color3.fromRGB(255, 110, 0), Material = Enum.Material.Neon, CanCollide = false, Parent = parent })
				else
					local d = rng:NextNumber(3, 6)
					part({ Size = Vector3.new(d, d * 0.8, d), CFrame = CFrame.new(base + Vector3.new(0, d * 0.3, 0)) * CFrame.Angles(rng:NextNumber(0, 1), rng:NextNumber(0, 3), 0),
						Color = Color3.fromRGB(40, 30, 30), Material = Enum.Material.Basalt, Parent = parent })
				end
			else -- космос: неоновые кристаллы и парящие планеты
				local c = rng:NextNumber() < 0.5 and Color3.fromRGB(120, 80, 255) or Color3.fromRGB(60, 230, 255)
				local h = rng:NextNumber(4, 9)
				part({ Size = Vector3.new(1.5, h, 1.5), CFrame = CFrame.new(base + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0.2, rng:NextNumber(0, 3), 0.2),
					Color = c, Material = Enum.Material.Neon, Parent = parent })
				if placed % 4 == 0 then
					local d = rng:NextNumber(6, 14)
					part({ Shape = Enum.PartType.Ball, Size = Vector3.new(d, d, d), CFrame = CFrame.new(base + Vector3.new(0, rng:NextNumber(25, 40), 0)),
						Color = Color3.fromHSV(rng:NextNumber(), 0.6, 1), Material = Enum.Material.Neon, CanCollide = false, Parent = parent })
				end
			end
		end
	end
end

local function billboard(adornee, offsetY, w, h)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.new(0, w, 0, h)
	bb.StudsOffset = Vector3.new(0, offsetY, 0)
	bb.MaxDistance = 120
	bb.LightInfluence = 0
	bb.Parent = adornee
	local t = Instance.new("TextLabel")
	t.Name = "Text"
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.RichText = true
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0
	t.Parent = bb
	return bb, t
end

local hatch -- объявлено ниже
local unlockZone -- объявлено ниже

local function buildEgg(i, cx, parent)
	local egg = Config.Eggs[i]
	local base = Vector3.new(cx, 0, -S / 2 + 20)
	vcyl(base + Vector3.new(0, 1, 0), 2, 12, { Color = Color3.fromRGB(235, 235, 240), Material = Enum.Material.Marble, Parent = parent })
	local eggPart = part({ Name = "Egg" .. i, Size = Vector3.new(6, 8, 6), CFrame = CFrame.new(base + Vector3.new(0, 6, 0)),
		Color = egg.Color, Material = Enum.Material.SmoothPlastic, Parent = parent })
	eggPart:SetAttribute("EggIndex", i)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = eggPart

	local lines = { string.format("<b>🥚 %s</b>", egg.Name), string.format('<font color="#FFD84A">💰 %s</font>', Config.Format(egg.Price)) }
	for _, p in ipairs(egg.Pets) do
		table.insert(lines, string.format('<font color="#%s">%s %s%%  ×%s</font>', Config.Rarities[p.Rarity]:ToHex(), p.Name, tostring(p.Chance), Config.FormatMult(p.Mult)))
	end
	local _, t = billboard(eggPart, 9, 260, 190)
	t.Text = table.concat(lines, "\n")

	for _, n in ipairs({ 1, 3 }) do
		local pp = Instance.new("ProximityPrompt")
		pp.ActionText = "Открыть ×" .. n
		pp.ObjectText = Config.Format(egg.Price * n) .. " монет"
		pp.KeyboardKeyCode = n == 1 and Enum.KeyCode.E or Enum.KeyCode.R
		pp.MaxActivationDistance = 14
		pp.RequiresLineOfSight = false
		pp.HoldDuration = 0
		pp.Parent = eggPart
		pp.Triggered:Connect(function(plr)
			hatch(plr, i, n)
		end)
	end
end

local leaderboardRows = {}

local function buildLeaderboard(parent)
	local pos = Vector3.new(-20, 11, S / 2 - 4)
	local board = part({ Name = "TopBoard", Size = Vector3.new(26, 18, 1), CFrame = CFrame.new(pos), Color = Color3.fromRGB(30, 30, 45), Parent = parent })
	for _, dx in ipairs({ -11, 11 }) do
		part({ Size = Vector3.new(1, 3, 1), CFrame = CFrame.new(pos + Vector3.new(dx, -10, 0)), Color = Color3.fromRGB(60, 60, 70), Parent = parent })
	end
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 40
	sg.LightInfluence = 0
	sg.Parent = board
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = sg
	local function row(text, h, color, order)
		local l = Instance.new("TextLabel")
		l.Size = UDim2.new(1, 0, 0, h)
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.FredokaOne
		l.TextScaled = true
		l.TextColor3 = color
		l.Text = text
		l.LayoutOrder = order
		l.Parent = sg
		return l
	end
	row("🏆 ТОП ИГРОКОВ (всего монет)", 100, Color3.fromRGB(255, 215, 60), 0)
	for r = 1, 10 do
		leaderboardRows[r] = row(r .. ". —", 60, Color3.new(1, 1, 1), r)
	end
end

local function buildMap()
	for _, name in ipairs({ "Baseplate" }) do
		local b = workspace:FindFirstChild(name)
		if b then
			b:Destroy()
		end
	end
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("SpawnLocation") then
			d:Destroy()
		end
	end

	Lighting.ClockTime = 14
	Lighting.Brightness = 2
	Lighting.GlobalShadows = true

	local map = Instance.new("Folder")
	map.Name = "Map"
	local gates = Instance.new("Folder")
	gates.Name = "Gates"
	gates.Parent = map
	local zoneCount = #Config.Zones

	for i, zone in ipairs(Config.Zones) do
		local cx = Config.ZoneCenterX(i)
		part({ Name = "Floor" .. i, Size = Vector3.new(S, 4, S), CFrame = CFrame.new(cx, -2, 0), Color = zone.Color, Material = zone.Material, Parent = map })
		for _, z in ipairs({ -S / 2, S / 2 }) do
			part({ Name = "Fence", Size = Vector3.new(S, 3, 1.5), CFrame = CFrame.new(cx, 1.5, z), Color = zone.Color:Lerp(Color3.new(0, 0, 0), 0.4), Parent = map })
			part({ Name = "Wall", Size = Vector3.new(S, 80, 1), CFrame = CFrame.new(cx, 40, z), Transparency = 1, Parent = map })
		end
		decorate(i, cx, map)
		buildEgg(i, cx, map)

		-- табличка с названием зоны
		local signPost = part({ Size = Vector3.new(1, 1, 1), CFrame = CFrame.new(cx, 14, S / 2 - 8), Transparency = 1, CanCollide = false, Parent = map })
		local _, st = billboard(signPost, 0, 400, 60)
		st.Text = zone.Name
		st.TextColor3 = Color3.fromRGB(255, 240, 180)

		if i >= 2 then
			local gx = cx - S / 2
			local gate = part({ Name = "Gate" .. i, Size = Vector3.new(2, 30, S), CFrame = CFrame.new(gx, 15, 0),
				Color = Color3.fromRGB(255, 70, 70), Material = Enum.Material.Neon, Transparency = 0.55, Parent = gates })
			gate:SetAttribute("Zone", i)
			local bb, t = billboard(gate, -6, 320, 110)
			bb.Name = "Label"
			t.Text = string.format("🔒 <b>%s</b>\n💰 %s", zone.Name, Config.Format(zone.Price))
			local pp = Instance.new("ProximityPrompt")
			pp.ActionText = "Открыть зону"
			pp.ObjectText = zone.Name .. " — " .. Config.Format(zone.Price)
			pp.MaxActivationDistance = 18
			pp.RequiresLineOfSight = false
			pp.HoldDuration = 0.3
			pp.Parent = gate
			pp.Triggered:Connect(function(plr)
				unlockZone(plr, i)
			end)
		end
	end
	-- торцевые стены
	part({ Name = "EndWall", Size = Vector3.new(1, 80, S), CFrame = CFrame.new(-S / 2, 40, 0), Transparency = 1, Parent = map })
	part({ Name = "EndWall", Size = Vector3.new(1, 80, S), CFrame = CFrame.new(Config.ZoneCenterX(zoneCount) + S / 2, 40, 0), Transparency = 1, Parent = map })

	local spawn = Instance.new("SpawnLocation")
	spawn.Anchored = true
	spawn.Size = Vector3.new(10, 1, 10)
	spawn.CFrame = CFrame.lookAt(SPAWN_POS, SPAWN_POS + Vector3.new(1, 0, 0))
	spawn.Duration = 0
	spawn.Neutral = true
	spawn.Color = Color3.fromRGB(255, 215, 60)
	spawn.Material = Enum.Material.Neon
	spawn.Parent = map

	buildLeaderboard(map)
	map.Parent = workspace
end

---------------------------------------------------------------- ДАННЫЕ ИГРОКОВ
local sessions = {}   -- [player] = data
local canSave = {}    -- [player] = bool (false, если загрузка не удалась — чтобы не затереть сохранение)
local hatchCooldown = {}
local eventActive = false

local function defaultData()
	return {
		Coins = 0, TotalCoins = 0, Rebirths = 0, Zone = 1,
		Upgrades = { Speed = 0, Magnet = 0, Value = 0, Slots = 0 },
		Pets = {}, NextPetId = 1,
		LastDaily = 0, Streak = 0, EggsOpened = 0, LastSeen = 0,
	}
end

local function reconcile(data)
	local def = defaultData()
	for k, v in pairs(def) do
		if data[k] == nil then
			data[k] = v
		end
	end
	for k, v in pairs(def.Upgrades) do
		if data.Upgrades[k] == nil then
			data.Upgrades[k] = v
		end
	end
	local valid = {}
	for _, p in ipairs(data.Pets) do
		if Config.PetInfo(p) then
			table.insert(valid, p)
		end
	end
	data.Pets = valid
	data.Zone = math.clamp(data.Zone, 1, #Config.Zones)
	return data
end

local function getEquipped(data)
	local sorted = table.clone(data.Pets)
	table.sort(sorted, function(a, b)
		return Config.PetInfo(a).Mult > Config.PetInfo(b).Mult
	end)
	local slots = Config.BaseSlots + data.Upgrades.Slots
	local out = {}
	for i = 1, math.min(slots, #sorted) do
		out[i] = sorted[i]
	end
	return out
end

local function getMultiplier(data, withEvent)
	local petSum = 0
	for _, p in ipairs(getEquipped(data)) do
		petSum += Config.PetInfo(p).Mult
	end
	local m = (1 + petSum) * (1 + data.Rebirths * Config.RebirthBonus) * (1 + data.Upgrades.Value * Config.ValuePerLevel)
	if withEvent and eventActive then
		m *= Config.EventMultiplier
	end
	return m
end

local function updateLeaderstats(player)
	local data = sessions[player]
	local ls = player:FindFirstChild("leaderstats")
	if not data or not ls then
		return
	end
	ls["🔄 Перерождения"].Value = data.Rebirths
	ls["💰 Монеты"].Value = Config.Format(data.Coins)
end

local function pushData(player)
	local data = sessions[player]
	if not data then
		return
	end
	local equippedIds = {}
	for _, p in ipairs(getEquipped(data)) do
		table.insert(equippedIds, p.Id)
	end
	DataUpdate:FireClient(player, {
		Coins = data.Coins, Rebirths = data.Rebirths, Zone = data.Zone, Upgrades = data.Upgrades,
		Pets = data.Pets, Equipped = equippedIds, Multiplier = getMultiplier(data, false),
		LastDaily = data.LastDaily, Streak = data.Streak, EggsOpened = data.EggsOpened,
	})
	updateLeaderstats(player)
end

local function notify(player, text, color)
	Notify:FireClient(player, text, color)
end

local function applySpeed(player)
	local data = sessions[player]
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if data and hum then
		hum.WalkSpeed = Config.BaseSpeed + data.Upgrades.Speed * Config.SpeedPerLevel
	end
end

---------------------------------------------------------------- ПИТОМЦЫ В МИРЕ
local petRoot = Instance.new("Folder")
petRoot.Name = "PetModels"
petRoot.Parent = workspace

local function makePetModel(info)
	local model = Instance.new("Model")
	model.Name = info.Name
	local fancy = info.Rarity == "Легендарный" or info.Rarity == "Секретный"
	local body = part({ Name = "Body", Shape = Enum.PartType.Ball, Size = Vector3.new(2.2, 2.2, 2.2), Color = info.Color,
		Material = fancy and Enum.Material.Neon or Enum.Material.SmoothPlastic, CanCollide = false, CanQuery = false, CanTouch = false, Massless = true, Parent = model })
	for _, side in ipairs({ -1, 1 }) do
		part({ Name = "Eye", Shape = Enum.PartType.Ball, Size = Vector3.new(0.5, 0.5, 0.5), CFrame = CFrame.new(side * 0.45, 0.3, -0.95),
			Color = Color3.new(0.05, 0.05, 0.05), CanCollide = false, CanQuery = false, CanTouch = false, Parent = model })
		part({ Name = "Ear", Size = Vector3.new(0.5, 0.7, 0.3), CFrame = CFrame.new(side * 0.6, 1.15, 0) * CFrame.Angles(0, 0, -side * 0.3),
			Color = info.Color, CanCollide = false, CanQuery = false, CanTouch = false, Parent = model })
	end
	model.PrimaryPart = body
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.new(0, 120, 0, 24)
	bb.StudsOffset = Vector3.new(0, 2, 0)
	bb.MaxDistance = 50
	bb.Parent = body
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.Text = info.Name
	t.TextColor3 = Config.Rarities[info.Rarity]
	t.TextStrokeTransparency = 0
	t.Parent = bb
	if fancy then
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		pe.Color = ColorSequence.new(Config.Rarities[info.Rarity])
		pe.Rate = 8
		pe.Lifetime = NumberRange.new(0.6, 1)
		pe.Speed = NumberRange.new(1, 2)
		pe.Size = NumberSequence.new(0.4)
		pe.Parent = body
		local light = Instance.new("PointLight")
		light.Color = info.Color
		light.Range = 8
		light.Parent = body
	end
	return model
end

local function refreshPets(player)
	local data = sessions[player]
	local folder = petRoot:FindFirstChild(tostring(player.UserId))
	if folder then
		folder:Destroy()
	end
	if not data then
		return
	end
	folder = Instance.new("Folder")
	folder.Name = tostring(player.UserId)
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	for _, p in ipairs(getEquipped(data)) do
		local m = makePetModel(Config.PetInfo(p))
		if hrp then
			m:PivotTo(hrp.CFrame * CFrame.new(0, 0, 4))
		end
		m.Parent = folder
	end
	folder.Parent = petRoot
end

---------------------------------------------------------------- ДЕЙСТВИЯ ИГРОКА
local rng = Random.new()

local function rollPet(egg)
	local total = 0
	for _, p in ipairs(egg.Pets) do
		total += p.Chance
	end
	local r = rng:NextNumber() * total
	for i, p in ipairs(egg.Pets) do
		r -= p.Chance
		if r <= 0 then
			return i
		end
	end
	return 1
end

local function addPet(data, eggIndex, petIndex)
	table.insert(data.Pets, { Id = data.NextPetId, E = eggIndex, I = petIndex })
	data.NextPetId += 1
	-- если инвентарь переполнен — удаляем самого слабого
	local removed = nil
	while #data.Pets > Config.MaxPets do
		local weakest = 1
		for i, p in ipairs(data.Pets) do
			if Config.PetInfo(p).Mult < Config.PetInfo(data.Pets[weakest]).Mult then
				weakest = i
			end
		end
		removed = table.remove(data.Pets, weakest)
	end
	return removed
end

hatch = function(player, eggIndex, count)
	local data = sessions[player]
	if not data then
		return
	end
	local now = os.clock()
	if hatchCooldown[player] and now - hatchCooldown[player] < 0.8 then
		return
	end
	hatchCooldown[player] = now
	if data.Zone < eggIndex then
		notify(player, "🔒 Сначала открой эту зону!", Color3.fromRGB(255, 90, 90))
		return
	end
	local egg = Config.Eggs[eggIndex]
	local cost = egg.Price * count
	if data.Coins < cost then
		notify(player, "Не хватает монет! Нужно 💰 " .. Config.Format(cost), Color3.fromRGB(255, 90, 90))
		return
	end
	data.Coins -= cost
	local results = {}
	local trimmed = false
	for _ = 1, count do
		local idx = rollPet(egg)
		if addPet(data, eggIndex, idx) then
			trimmed = true
		end
		data.EggsOpened += 1
		local info = egg.Pets[idx]
		table.insert(results, { Name = info.Name, Rarity = info.Rarity, Mult = info.Mult, Color = info.Color })
		if info.Rarity == "Легендарный" or info.Rarity == "Секретный" then
			Notify:FireAllClients(string.format("✨ %s выбил питомца «%s» (%s)!", player.DisplayName, info.Name, info.Rarity), Config.Rarities[info.Rarity])
		end
	end
	HatchResult:FireClient(player, results)
	if trimmed then
		notify(player, "Инвентарь полон — самый слабый питомец отпущен на волю", Color3.fromRGB(255, 200, 120))
	end
	refreshPets(player)
	pushData(player)
end

unlockZone = function(player, zoneIndex)
	local data = sessions[player]
	if not data or data.Zone >= zoneIndex then
		return
	end
	if data.Zone < zoneIndex - 1 then
		notify(player, "Сначала открой предыдущую зону!", Color3.fromRGB(255, 90, 90))
		return
	end
	local zone = Config.Zones[zoneIndex]
	if data.Coins < zone.Price then
		notify(player, "Не хватает монет! Нужно 💰 " .. Config.Format(zone.Price), Color3.fromRGB(255, 90, 90))
		return
	end
	data.Coins -= zone.Price
	data.Zone = zoneIndex
	notify(player, "🎉 Открыта зона «" .. zone.Name .. "»!", Color3.fromRGB(120, 255, 120))
	pushData(player)
end

BuyUpgrade.OnServerEvent:Connect(function(player, id)
	local data = sessions[player]
	local up = typeof(id) == "string" and Config.GetUpgrade(id)
	if not data or not up then
		return
	end
	local lvl = data.Upgrades[id]
	if lvl >= up.Max then
		return
	end
	local cost = Config.UpgradeCost(up, lvl)
	if data.Coins < cost then
		notify(player, "Не хватает монет! Нужно 💰 " .. Config.Format(cost), Color3.fromRGB(255, 90, 90))
		return
	end
	data.Coins -= cost
	data.Upgrades[id] = lvl + 1
	applySpeed(player)
	if id == "Slots" then
		refreshPets(player)
	end
	pushData(player)
end)

DoRebirth.OnServerEvent:Connect(function(player)
	local data = sessions[player]
	if not data then
		return
	end
	local cost = Config.RebirthCost(data.Rebirths)
	if data.Coins < cost then
		notify(player, "Для перерождения нужно 💰 " .. Config.Format(cost), Color3.fromRGB(255, 90, 90))
		return
	end
	data.Coins = 0
	data.Zone = 1
	data.Upgrades.Speed = 0
	data.Upgrades.Magnet = 0
	data.Upgrades.Value = 0
	data.Rebirths += 1
	applySpeed(player)
	if player.Character then
		player.Character:PivotTo(CFrame.new(SPAWN_POS + Vector3.new(0, 4, 0)))
	end
	Notify:FireAllClients(string.format("🔄 %s переродился! (%d)", player.DisplayName, data.Rebirths), Color3.fromRGB(200, 150, 255))
	pushData(player)
end)

ClaimDaily.OnServerEvent:Connect(function(player)
	local data = sessions[player]
	if not data then
		return
	end
	local now = os.time()
	local since = now - data.LastDaily
	if since < 86400 then
		return
	end
	if since > 2 * 86400 then
		data.Streak = 1
	else
		data.Streak += 1
	end
	data.LastDaily = now
	local day = ((data.Streak - 1) % 7) + 1
	local reward = Config.DailyBase * day * (1 + data.Rebirths) * Config.Zones[data.Zone].CoinValue
	data.Coins += reward
	data.TotalCoins += reward
	notify(player, string.format("🎁 День %d: +%s монет!", day, Config.Format(reward)), Color3.fromRGB(255, 220, 80))
	if day == 7 then
		local egg = Config.Eggs[data.Zone]
		local idx = rollPet(egg)
		addPet(data, data.Zone, idx)
		local info = egg.Pets[idx]
		HatchResult:FireClient(player, { { Name = info.Name, Rarity = info.Rarity, Mult = info.Mult, Color = info.Color } })
		refreshPets(player)
	end
	pushData(player)
end)

RequestData.OnServerEvent:Connect(function(player)
	pushData(player)
end)

---------------------------------------------------------------- ЗАГРУЗКА / СОХРАНЕНИЕ
local function save(player)
	local data = sessions[player]
	if not data or not store or not canSave[player] then
		return
	end
	data.LastSeen = os.time()
	for attempt = 1, 3 do
		local ok, err = pcall(function()
			store:SetAsync("player_" .. player.UserId, data)
		end)
		if ok then
			return
		end
		warn("Ошибка сохранения", player.Name, err)
		task.wait(attempt)
	end
end

local function onPlayerAdded(player)
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	local rb = Instance.new("IntValue")
	rb.Name = "🔄 Перерождения"
	rb.Parent = ls
	local cs = Instance.new("StringValue")
	cs.Name = "💰 Монеты"
	cs.Parent = ls
	ls.Parent = player

	local data = nil
	local loaded = store == nil -- без DataStore просто играем без сохранения
	if store then
		for attempt = 1, 3 do
			local ok, result = pcall(function()
				return store:GetAsync("player_" .. player.UserId)
			end)
			if ok then
				data = result
				loaded = true
				break
			end
			task.wait(attempt)
		end
	end
	if not player.Parent then
		return
	end
	data = reconcile(data or defaultData())
	sessions[player] = data
	canSave[player] = loaded and store ~= nil
	if not loaded then
		notify(player, "⚠️ Не удалось загрузить сохранение — прогресс этой сессии не сохранится", Color3.fromRGB(255, 120, 80))
	end

	-- оффлайн-доход
	if data.LastSeen > 0 then
		local away = math.min(os.time() - data.LastSeen, Config.OfflineMaxHours * 3600)
		if away > 120 then
			local earned = math.floor(away / 60 * Config.OfflineCoinsPerMinute * Config.Zones[data.Zone].CoinValue * getMultiplier(data, false))
			data.Coins += earned
			data.TotalCoins += earned
			task.delay(3, function()
				if not player.Parent then
					return
				end
				notify(player, string.format("😴 Пока тебя не было, питомцы собрали 💰 %s!", Config.Format(earned)), Color3.fromRGB(150, 220, 255))
			end)
		end
	end

	player.CharacterAdded:Connect(function()
		task.wait(0.2)
		applySpeed(player)
		refreshPets(player)
	end)
	if player.Character then
		applySpeed(player)
		refreshPets(player)
	end
	pushData(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)

Players.PlayerRemoving:Connect(function(player)
	save(player)
	sessions[player] = nil
	canSave[player] = nil
	hatchCooldown[player] = nil
	local folder = petRoot:FindFirstChild(tostring(player.UserId))
	if folder then
		folder:Destroy()
	end
end)

game:BindToClose(function()
	local threads = {}
	for player in pairs(sessions) do
		table.insert(threads, task.spawn(save, player))
	end
	task.wait(3)
end)

---------------------------------------------------------------- МОНЕТЫ
local coinFolder = Instance.new("Folder")
coinFolder.Name = "Coins"
coinFolder.Parent = workspace
local coins = {}
local zoneCounts = {}
for i = 1, #Config.Zones do
	zoneCounts[i] = 0
end

local function spawnCoin(zoneIndex)
	local cx = Config.ZoneCenterX(zoneIndex)
	local half = S / 2 - 8
	local pos = Vector3.new(cx + rng:NextNumber(-half, half), 1.8, rng:NextNumber(-half, half))
	local isGem = rng:NextNumber() < Config.GemChance
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	p.Size = isGem and Vector3.new(0.7, 3.2, 3.2) or Vector3.new(0.5, 2.4, 2.4)
	p.Color = isGem and Color3.fromRGB(80, 225, 255) or Color3.fromRGB(255, 200, 40)
	p.Material = isGem and Enum.Material.Neon or Enum.Material.Metal
	p.Reflectance = isGem and 0 or 0.25
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.CFrame = CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0)
	p:SetAttribute("Seed", rng:NextNumber(0, 10))
	p.Parent = coinFolder
	local value = Config.Zones[zoneIndex].CoinValue * (isGem and Config.GemMultiplier or 1)
	table.insert(coins, { Part = p, Pos = pos, Zone = zoneIndex, Value = value })
	zoneCounts[zoneIndex] += 1
end

-- спавн монет
task.spawn(function()
	while true do
		local perTick = eventActive and 4 or 1
		for zi = 1, #Config.Zones do
			local max = Config.CoinsPerZone * (eventActive and 2 or 1)
			for _ = 1, perTick do
				if zoneCounts[zi] < max then
					spawnCoin(zi)
				end
			end
		end
		task.wait(0.4)
	end
end)

-- сбор монет (магнит)
task.spawn(function()
	while true do
		task.wait(0.1)
		local collectors = {}
		for player, data in pairs(sessions) do
			local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if hrp and hum and hum.Health > 0 then
				table.insert(collectors, {
					Player = player, Data = data, Pos = hrp.Position,
					Range = Config.MagnetBase + data.Upgrades.Magnet * Config.MagnetPerLevel,
					Gain = 0,
				})
			end
		end
		if #collectors > 0 then
			local i = 1
			while i <= #coins do
				local c = coins[i]
				local taken = false
				for _, col in ipairs(collectors) do
					if col.Data.Zone >= c.Zone and (col.Pos - c.Pos).Magnitude <= col.Range then
						col.Gain += c.Value
						taken = true
						break
					end
				end
				if taken then
					c.Part:Destroy()
					zoneCounts[c.Zone] -= 1
					coins[i] = coins[#coins]
					coins[#coins] = nil
				else
					i += 1
				end
			end
			for _, col in ipairs(collectors) do
				if col.Gain > 0 then
					local amount = math.floor(col.Gain * getMultiplier(col.Data, true))
					col.Data.Coins += amount
					col.Data.TotalCoins += amount
					Collected:FireClient(col.Player, amount, col.Data.Coins)
					updateLeaderstats(col.Player)
				end
			end
		end
	end
end)

---------------------------------------------------------------- «МОНЕТНЫЙ ДОЖДЬ»
task.spawn(function()
	while true do
		ReplicatedStorage:SetAttribute("NextEventAt", os.time() + Config.EventInterval)
		ReplicatedStorage:SetAttribute("EventEndsAt", 0)
		task.wait(Config.EventInterval)
		eventActive = true
		ReplicatedStorage:SetAttribute("EventEndsAt", os.time() + Config.EventDuration)
		Notify:FireAllClients("🌧️ МОНЕТНЫЙ ДОЖДЬ! Доход ×" .. Config.EventMultiplier .. " и вдвое больше монет!", Color3.fromRGB(255, 220, 60))
		task.wait(Config.EventDuration)
		eventActive = false
		Notify:FireAllClients("Монетный дождь закончился. Следующий — через " .. math.floor(Config.EventInterval / 60) .. " мин!", Color3.fromRGB(200, 200, 200))
	end
end)

---------------------------------------------------------------- АВТОСОХРАНЕНИЕ И ТОП
local nameCache = {}

local function updateLeaderboard()
	if not orderedStore then
		for r = 1, 10 do
			leaderboardRows[r].Text = r == 1 and "Опубликуй игру, чтобы включить топ" or ""
		end
		return
	end
	for player, data in pairs(sessions) do
		pcall(function()
			orderedStore:SetAsync(tostring(player.UserId), math.floor(math.min(data.TotalCoins, 9e15)))
		end)
	end
	local ok, pages = pcall(function()
		return orderedStore:GetSortedAsync(false, 10)
	end)
	if not ok then
		return
	end
	local entries = pages:GetCurrentPage()
	for r = 1, 10 do
		local e = entries[r]
		if e then
			local name = nameCache[e.key]
			if not name then
				local okName, n = pcall(function()
					return Players:GetNameFromUserIdAsync(tonumber(e.key))
				end)
				name = okName and n or "???"
				nameCache[e.key] = name
			end
			leaderboardRows[r].Text = string.format("%d. %s — 💰 %s", r, name, Config.Format(e.value))
			leaderboardRows[r].TextColor3 = r == 1 and Color3.fromRGB(255, 215, 60) or (r <= 3 and Color3.fromRGB(220, 220, 255) or Color3.new(1, 1, 1))
		else
			leaderboardRows[r].Text = r .. ". —"
		end
	end
end

buildMap()
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, p)
end

task.spawn(function()
	task.wait(5)
	while true do
		updateLeaderboard()
		task.wait(120)
	end
end)

task.spawn(function()
	while true do
		task.wait(60)
		for player in pairs(sessions) do
			task.spawn(save, player)
		end
	end
end)
