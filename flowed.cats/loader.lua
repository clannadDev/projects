--!nonstrict
--[[ flowed.cats v1.1.7B ]]

--[[
	Boot order : splash loader -> assets -> MODULES (compiled from the sources below) -> game detection
	             -> module tab (supported game) OR ESP / Aimbot / Utils (not supported) -> menu appears
	             only after the loader is gone.
	Isolation  : a broken module (syntax error, runtime error, build mismatch) never stops the menu.
	             The error is printed to the console as  [flowed.cats][<module>] ...  and only that module /
	             function stops working.

	MODULE contract (entry.Source is a chunk that returns a function):
		return function(ctx)
			-- ctx.Panel1..ctx.Panel4 : four columns from left to right; ctx.Panel/ctx.Right are compatibility aliases
			-- ctx.AddTab(name, opts) : create an additional top-level tab and receive { Left, Right, ... }
			-- ctx.Flags  ctx.Track(conn)  ctx.Connect(signal, fn)  ctx.Safe(fn)  ctx.Log(msg)
			return { setEnabled = function(on) end, destroy = function() end }
		end

	Test hook: set getgenv().FlowedPlaceId = <PlaceId> before running to mount another place's module.
]]
--
print("local edited")
local CONFIG = {
    Name = "flowed.cats",
    Version = "v1.1.1",
    Developer = "onexlib",
    Folder = "flowed.cats",
    LegacyFolder = "Wastflow.lol",
    MenuKey = "KeyCode:RightShift",
    Links = {
        Github = "https://github.com/teamshawez",
        Discord = "https://discord.gg/BnpMq3bHV9",
    },
}

-- name -> url. Downloaded once per launch into <Folder>/assets, shown via getcustomasset.
local ICON_ID = "rbxassetid://100727521446843" -- menu / loader / watermark icon

local ASSETS = {
    Icon = "https://xaster1337.github.io/master/Wastflow.lol/icon.png",
}

local CHANGELOG = {
    { "Module errors isolated", "06.12.2026" },
    { "RoChess position fix", "07.12.2026" },
    { "Kat Infection module", "07.12.2026" },
}

--/modules
local MODULES = {

    [79393329652220] = {
        Name = "Defusal",
        TabName = "ESP",
        Version = "1.0.0",
        Source = [==[
            return function(ctx)
            	local Players = ctx.Players or game:GetService("Players")
            	local RunService = ctx.RunService or game:GetService("RunService")
            	local UIS = ctx.UserInputService or game:GetService("UserInputService")
            	local RS = game:GetService("ReplicatedStorage")
            	local WeaponsRoot = RS:FindFirstChild("Weapons")
            	local Workspace = game:GetService("Workspace")
            	local LocalPlayer = ctx.LocalPlayer or Players.LocalPlayer
            	local Panel = assert(ctx.Panel1 or ctx.Panel, "flowed.cats Panel is required")
            	local PanelR = ctx.Panel2 or ctx.Right or Panel
            	local ThrowPanel = ctx.Panel3 or ctx.RightCenter or PanelR
            	local AimTab = assert(ctx.AddTab and ctx.AddTab("Aim"), "Defusal: Aim tab is required")
            	local MiscTab = assert(ctx.AddTab and ctx.AddTab("Misc"), "Defusal: Misc tab is required")
            	local SkinTab = assert(ctx.AddTab and ctx.AddTab("Skin Changer"), "Defusal: Skin Changer tab is required")
            	local AimL, AimR = AimTab.Left, AimTab.Right
            	local MiscL = MiscTab.Left
            	local SkinL, SkinR = SkinTab.Left, SkinTab.Right
            	local F = assert(ctx.Flags, "flowed.cats Flags are required")
            	local connect = ctx.Connect or function(sig, fn) return sig:Connect(fn) end
            	local safe = ctx.Safe or function(fn) return fn end
            	local Log = ctx.Log or print

            	-- =================================================================================
            	-- CONFIG (build-specific names, verified on PlaceId 79393329652220)
            	-- =================================================================================
            	local CONFIG = {
            		Folder = "Players", -- Workspace.Players.<PlayerName> = character
            		A = { Team = "Team", Alive = "Alive", Health = "Health", Armor = "Armor", Helmet = "Helmet" }, -- Player attributes
            		C = { Gun = "WhatGun" }, -- Character attributes
            		Sides = { T = "T", CT = "CT" }, -- Player attribute Team (the third value is "Spectator")
            		Hitboxes = "Hitboxes", Head = "H", Torso = "T",
            		CarrierGun = "C4",
            		Mode = "Mode", -- Workspace.Mode (StringValue)
            		RayIgnore = { "Debris" },
            		MapIgnore = { "Ignore", "Clips", "Killers", "Markers", "Regen", "CTSpawns", "TSpawns" },
            		AimStep = "flowedDefusalAim",
            	}
            	local A, C, S = CONFIG.A, CONFIG.C, CONFIG.Sides
            	local COL_T, COL_CT = Color3.fromRGB(255, 170, 60), Color3.fromRGB(90, 160, 255)

            	local problems = {}
            	local CharFolder = Workspace:FindFirstChild(CONFIG.Folder)
            	if not CharFolder then problems[#problems + 1] = "missing Workspace." .. CONFIG.Folder end
            	if #problems > 0 then error("Defusal module: build mismatch -> " .. table.concat(problems, "; "), 0) end
            	local ModeValue = Workspace:FindFirstChild(CONFIG.Mode)
            	if LocalPlayer:GetAttribute(A.Team) == nil then Log("warning: player attribute '" .. A.Team .. "' is not set yet") end

            	-- =================================================================================
            	-- helpers
            	-- =================================================================================
            	local running, destroyed = false, false
            	local function new(class, props, parent)
            		local o = Instance.new(class)
            		for k, v in pairs(props or {}) do o[k] = v end
            		if parent then o.Parent = parent end
            		return o
            	end
            	local function sideOf(p) local v = p:GetAttribute(A.Team) return type(v) == "string" and v or nil end
            	local function isAlive(p) return p:GetAttribute(A.Alive) == true end
            	local function isPlaying(p) local s = sideOf(p) return s == S.T or s == S.CT end
            	-- nil = not in the round, "neutral" = I am spectating (everyone shown by side colour)
            	local function relation(p)
            		if not isPlaying(p) then return nil end
            		if not isPlaying(LocalPlayer) then return "neutral" end
            		return sideOf(p) == sideOf(LocalPlayer) and "ally" or "enemy"
            	end
            	local function gunOf(char) local g = char:GetAttribute(C.Gun) return type(g) == "string" and g or nil end
            	local function hitPart(char, which)
            		local hb = char:FindFirstChild(CONFIG.Hitboxes)
            		local p = hb and hb:FindFirstChild(which == 1 and CONFIG.Torso or CONFIG.Head)
            		if p and p:IsA("BasePart") then return p end
            		if which == 1 then return char:FindFirstChild("UpperTorso") or char:FindFirstChild("HumanoidRootPart") end
            		return char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
            	end
            	local function enumItem(kind, name) local ok, v = pcall(function() return Enum[kind][name] end) return ok and v or nil end
            	local function bindDown(s)
            		if type(s) ~= "string" or s == "" then return true end -- no key bound = always on
            		local kind, name = s:match("^(%w+):(%w+)$")
            		if kind == "KeyCode" then local kc = enumItem("KeyCode", name) return kc ~= nil and UIS:IsKeyDown(kc) end
            		if kind == "UserInputType" then local ut = enumItem("UserInputType", name) return ut ~= nil and UIS:IsMouseButtonPressed(ut) end
            		return false
            	end

            	-- =================================================================================
            	-- UI
            	-- =================================================================================
            	if F.dfl_aim_key == nil then F.dfl_aim_key = "UserInputType:MouseButton2" end
            	local EspSec = Panel:CollapsingHeader("Player ESP", true)
            	EspSec:Toggle("Enable ESP", "dfl_esp", nil, false)
            	EspSec:Toggle("Enemies", "dfl_esp_enemies", nil, true)
            	EspSec:Toggle("Teammates", "dfl_esp_allies", nil, false)
            	EspSec:Toggle("Highlight", "dfl_esp_hl", nil, true)
            	EspSec:Toggle("Name", "dfl_esp_name", nil, true)
            	EspSec:Toggle("Health / armor", "dfl_esp_hp", nil, true)
            	EspSec:Toggle("Weapon", "dfl_esp_gun", nil, true)
            	EspSec:Toggle("Distance", "dfl_esp_dist", nil, true)
            	EspSec:Toggle("C4 carrier tag", "dfl_esp_c4", nil, true)
            	local CustomSec = PanelR:CollapsingHeader("Customization", true)
            	CustomSec:Slider("Max distance", "dfl_esp_max", 50, 3000, 0, 800)
            	CustomSec:Color("Enemy color", "dfl_col_enemy", Color3.fromRGB(255, 85, 85))
            	CustomSec:Color("Teammate color", "dfl_col_ally", Color3.fromRGB(95, 195, 255))
            	CustomSec:Label("While you spectate, every player is shown in the side colour (T orange, CT blue).")

            	local AimSec = AimL:CollapsingHeader("Aim assist (camera)", true)
            	AimSec:Toggle("Enable aim assist", "dfl_aim", nil, false)
            	AimSec:Toggle("Wall check", "dfl_aim_wall", nil, true)
            	AimSec:Dropdown("Aim part", "dfl_aim_part", { "Head", "Torso" }, { default = 0 })
            	AimSec:Slider("Smoothness", "dfl_aim_smooth", 0.02, 1, 2, 0.25)
            	local TargetSec = AimR:CollapsingHeader("Targeting", true)
            	TargetSec:Keybind("Aim key (hold)", "dfl_aim_key")
            	TargetSec:Label("not binded = always on")
            	TargetSec:Toggle("Show FOV circle", "dfl_fov_show", nil, true)
            	TargetSec:Slider("FOV radius (px)", "dfl_fov", 20, 1000, 0, 150)
            	TargetSec:Color("FOV color", "dfl_fov_col", Color3.fromRGB(125, 142, 64))

            	MiscL:Label("Round info")
            	MiscL:Separator()
            	local infoSide = MiscL:Info("Your side :", "-")
            	local infoMode = MiscL:Info("Mode :", "-")
            	local infoAlive = MiscL:Info("Alive T / CT :", "-")
            	local infoC4 = MiscL:Info("C4 carrier :", "-")

            	-- =================================================================================
            	-- Skin Changer (client-side viewmodel cosmetics)
            	-- =================================================================================
            	local SkinRoot = RS:FindFirstChild("Skins")
            	if type(F.dfl_skin_map) ~= "table" then F.dfl_skin_map = {} end
            	local SkinCatalog, SkinWeapons = {}, {}
            	local function addSkinWeapon(folder)
            		if not folder:IsA("Folder") then return end
            		local skins = {}
            		for _, item in ipairs(folder:GetChildren()) do
            			if item:IsA("Folder") then skins[#skins + 1] = item.Name end
            		end
            		table.sort(skins, function(a, b) return a:lower() < b:lower() end)
            		if #skins > 0 then
            			SkinCatalog[folder.Name] = skins
            			SkinWeapons[#SkinWeapons + 1] = folder.Name
            		end
            	end
            	if SkinRoot then
            		for _, folder in ipairs(SkinRoot:GetChildren()) do addSkinWeapon(folder) end
            	end
            	if SkinCatalog.Deagle then
            		SkinCatalog["Magnum Pistol"] = SkinCatalog.Deagle
            		SkinCatalog.Deagle = nil
            		for i, weapon in ipairs(SkinWeapons) do
            			if weapon == "Deagle" then SkinWeapons[i] = "Magnum Pistol" break end
            		end
            	end
            	table.sort(SkinWeapons, function(a, b) return a:lower() < b:lower() end)

            	local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
            	local function contains(haystack, needle) return needle == "" or haystack:lower():find(needle:lower(), 1, true) ~= nil end
            	local function filteredWeapons(q)
            		local out = { "-" }
            		for _, weapon in ipairs(SkinWeapons) do
            			local hit = contains(weapon, q)
            			if not hit then
            				for _, skin in ipairs(SkinCatalog[weapon]) do
            					if contains(skin, q) then hit = true break end
            				end
            			end
            			if hit then out[#out + 1] = weapon end
            		end
            		return out
            	end
            	local function filteredSkins(weapon, q)
            		local out = { "-" }
            		for _, skin in ipairs(SkinCatalog[weapon] or {}) do
            			if contains(skin, q) or contains(weapon, q) then out[#out + 1] = skin end
            		end
            		return out
            	end
            	local function skinFolderFor(weapon)
            		local internal = weapon == "Magnum Pistol" and "Deagle" or weapon
            		return SkinRoot and SkinRoot:FindFirstChild(internal)
            	end

            	SkinL:Label("Client-side only: skins are visible on your viewmodel.")
            	local skinSearch = SkinL:TextBox("Search weapon / skin...")
            	local skinDD
            	local weaponDD = SkinL:Dropdown("Weapon", "dfl_skin_weapon", { "-" }, {
            		byName = true,
            		default = "-",
            		onSelect = function()
            			if skinDD then
            				skinDD:SetOptions(filteredSkins(F.dfl_skin_weapon, trim(skinSearch.Text):lower()))
            				skinDD:Set(F.dfl_skin_map[F.dfl_skin_weapon] or "-")
            			end
            		end,
            	})
            	skinDD = SkinL:Dropdown("Skin", "dfl_skin_name", { "-" }, {
            		byName = true,
            		default = "-",
            		onSelect = function(value)
            			if F.dfl_skin_weapon and value and value ~= "-" then F.dfl_skin_map[F.dfl_skin_weapon] = value end
            		end,
            	})
            	local skinStatus = SkinR:Info("Status :", "Ready")

            	local function refreshSkinLists()
            		local q = trim(skinSearch.Text):lower()
            		local weapons = filteredWeapons(q)
            		weaponDD:SetOptions(weapons)
            		local selectedWeapon = F.dfl_skin_weapon
            		local validWeapon = false
            		for _, weapon in ipairs(weapons) do if weapon == selectedWeapon then validWeapon = true break end end
            		if not validWeapon then weaponDD:Set(weapons[2] or "-") end
            		skinDD:SetOptions(filteredSkins(F.dfl_skin_weapon, q))
            	end
            	ctx.Connect(skinSearch:GetPropertyChangedSignal("Text"), refreshSkinLists)
            	refreshSkinLists()

            	local function findViewmodel(weapon)
            		local arms = Workspace.CurrentCamera and Workspace.CurrentCamera:FindFirstChild("Arms")
            		if not arms then return nil end
            		local exact = arms:FindFirstChild("so_" .. weapon) or arms:FindFirstChild(weapon)
            		if exact then return exact end
            		local wanted = skinFolderFor(weapon)
            		local partName
            		if wanted then
            			for _, skinFolder in ipairs(wanted:GetChildren()) do
            				if skinFolder:IsA("Folder") then
            					for _, value in ipairs(skinFolder:GetChildren()) do
            						if value:IsA("StringValue") then partName = value.Name break end
            					end
            				end
            				if partName then break end
            			end
            		end
            		if not partName then return nil end
            		if arms:FindFirstChild(partName, true) then return arms end
            		if weapon:lower():find("knife", 1, true) or weapon == "Karambit" or weapon == "M9 Bayonet" then
            			if arms:FindFirstChild("CT_Knife", true) or arms:FindFirstChild("Knife", true) then return arms end
            		end
            		for _, child in ipairs(arms:GetChildren()) do
            			if (child:IsA("Model") or child:IsA("Folder")) and child:FindFirstChild(partName, true) then return child end
            		end
            		return nil
            	end
            	local function applySkin(showStatus, mappedWeapon, mappedSkin, statusSetter)
            		local weapon, skin = mappedWeapon or F.dfl_skin_weapon, mappedSkin or F.dfl_skin_name
            		local setStatus = statusSetter or skinStatus
            		if weapon and skin and weapon ~= "-" and skin ~= "-" then
            			F.dfl_skin_map[weapon] = skin
            		end
            		local root = skinFolderFor(weapon)
            		local source = root and root:FindFirstChild(skin)
            		local model = findViewmodel(weapon)
            		if not source then if showStatus then setStatus("Skin not found", Color3.fromRGB(255, 120, 120)) end return false end
            		if not model then if showStatus then setStatus("Weapon not equipped", Color3.fromRGB(255, 120, 120)) end return false end
            		local changed = 0
            		local fallbackSkinPart
            		if weapon:lower():find("knife", 1, true) or weapon == "Karambit" or weapon == "M9 Bayonet" then
            			fallbackSkinPart = model:FindFirstChild("CT_Knife", true) or model:FindFirstChild("Knife", true)
            		end
            		for _, value in ipairs(source:GetChildren()) do
            			if value:IsA("StringValue") then
            				local part = model:FindFirstChild(value.Name, true)
            					if not part and fallbackSkinPart then part, fallbackSkinPart = fallbackSkinPart, nil end
            					if part and part:IsA("MeshPart") then
            						local ok = pcall(function() part.TextureID = value.Value end)
            						if ok then
            							local pbr = source:FindFirstChild("NewPBR")
            							if pbr then
            								local oldPbr = part:FindFirstChild("NewPBR")
            								if oldPbr then oldPbr:Destroy() end
            								pbr:Clone().Parent = part
            							end
            							changed += 1
            						end
            					end
            			end
            		end
            		if showStatus then setStatus(("Applied %d parts"):format(changed), changed > 0 and Color3.fromRGB(120, 230, 140) or Color3.fromRGB(255, 120, 120)) end
            		return changed > 0
            	end
            	SkinL:Button("Apply selected skin", function() applySkin(true) end)
            	local modelAppliers = {}
            	local skinApplyClock = 0
            	ctx.Connect(RunService.Heartbeat, function(dt)
            		skinApplyClock += dt
            		if skinApplyClock < 0.15 then return end
            		skinApplyClock = 0
            		for _, mapName in ipairs({ "dfl_skin_map", "dfl_knife_map" }) do
            			for weapon, skin in pairs(F[mapName] or {}) do
            				if type(weapon) == "string" and type(skin) == "string" and skin ~= "-" then
            					applySkin(false, weapon, skin)
            				end
            			end
            		end
            		for _, applyModel in pairs(modelAppliers) do applyModel() end
            	end)
            	SkinR:Label("Search filters both weapon and skin names.")

            	local function makeCosmeticPicker(left, right, title, key, allowed)
            		local options = {}
            		for _, weapon in ipairs(SkinWeapons) do
            			if allowed(weapon) then options[#options + 1] = weapon end
            		end
            		local mapKey = "dfl_" .. key .. "_map"
            		if type(F[mapKey]) ~= "table" then F[mapKey] = {} end
            		left:Label("Client-side cosmetic changer")
            		local search = left:TextBox("Search " .. title:lower() .. "...")
            		local skinDD
            		local weaponDD = left:Dropdown(title, "dfl_" .. key .. "_weapon", { "-" }, {
            			byName = true, default = "-",
            			onSelect = function()
            				if skinDD then
            					skinDD:SetOptions(filteredSkins(F["dfl_" .. key .. "_weapon"], trim(search.Text):lower()))
            					skinDD:Set(F[mapKey][F["dfl_" .. key .. "_weapon"]] or "-")
            				end
            			end,
            		})
            		skinDD = left:Dropdown("Skin", "dfl_" .. key .. "_skin", { "-" }, {
            			byName = true, default = "-",
            			onSelect = function(value)
            				local weapon = F["dfl_" .. key .. "_weapon"]
            				if weapon and value and value ~= "-" then F[mapKey][weapon] = value end
            			end,
            		})
            		local status = right:Info("Status :", "Ready")
            		local function refresh()
            			local q = trim(search.Text):lower()
            			local list = { "-" }
            			for _, weapon in ipairs(options) do
            				if contains(weapon, q) then list[#list + 1] = weapon end
            			end
            			weaponDD:SetOptions(list)
            			if not F["dfl_" .. key .. "_weapon"] or not contains(F["dfl_" .. key .. "_weapon"], q) then weaponDD:Set(list[2] or "-") end
            			skinDD:SetOptions(filteredSkins(F["dfl_" .. key .. "_weapon"], q))
            		end
            		ctx.Connect(search:GetPropertyChangedSignal("Text"), refresh)
            		left:Button("Apply selected " .. title:lower(), function()
            			local weapon = F["dfl_" .. key .. "_weapon"]
            			local skin = F["dfl_" .. key .. "_skin"]
            			applySkin(true, weapon, skin, status)
            		end)
            		right:Label("Selections are remembered while the module is running.")
            		refresh()
            	end
            	local function makeModelPicker(left, right, title, names)
            		local choices = { "-" }
            		for _, name in ipairs(names) do choices[#choices + 1] = name end
            		local modelKey = "dfl_" .. title:lower() .. "_model"
            		local selected = F[modelKey] or "-"
            		left:Label("Visual model only; gameplay item is unchanged.")
            		local picker = left:Dropdown(title .. " model", modelKey, choices, { byName = true, default = selected, onSelect = function(value) selected = value F[modelKey] = value end })
            		local status = right:Info("Status :", "Ready")
            		local function applyModel(name, showStatus)
            			if name == "-" or not name then return false end
            			local source = WeaponsRoot and WeaponsRoot:FindFirstChild(name)
            			local viewmodel = source and source:FindFirstChild("Viewmodel")
            			local arms = Workspace.CurrentCamera and Workspace.CurrentCamera:FindFirstChild("Arms")
            			if not viewmodel or not arms then if showStatus then status("Model is unavailable", Color3.fromRGB(255, 150, 120)) end return false end
            			local changed = 0
            			local fallbackKnife = title == "Knife" and (arms:FindFirstChild("CT_Knife", true) or arms:FindFirstChild("Knife", true)) or nil
            			local fallbackUsed = false
            			for _, src in ipairs(viewmodel:GetDescendants()) do
            				if src:IsA("MeshPart") then
            					local dst = arms:FindFirstChild(src.Name, true)
            					if not dst and fallbackKnife and not fallbackUsed then
            						dst = fallbackKnife
            						fallbackUsed = true
            					end
            					if dst and dst:IsA("MeshPart") then
            						local ok = pcall(function()
            							dst.MeshId = src.MeshId
            							dst.TextureID = src.TextureID
            						end)
            						if ok then changed += 1 end
            					end
            				end
            			end
            			if showStatus then status(("Applied %d visual parts"):format(changed), changed > 0 and Color3.fromRGB(120, 230, 140) or Color3.fromRGB(255, 150, 120)) end
            			return changed > 0
            		end
            		modelAppliers[modelKey] = function() applyModel(F[modelKey] or "-", false) end
            		left:Button("Apply " .. title:lower() .. " model", function() applyModel(F[modelKey] or selected, true) end)
            		right:Label("Weapon behavior and inventory are not changed.")
            	end
            SkinL:Label("Knife skins are listed above; choose the knife model below.")
            makeModelPicker(SkinL, SkinR, "Knife", { "Knife", "Butterfly Knife", "M9 Bayonet", "Karambit", "Falchion Knife", "Skeleton Knife", "Gut Knife", "Huntsman Knife" })

            	-- =================================================================================
            	-- Throwables ESP (grenades + drones)
            	-- =================================================================================
            	local ThrowSec = ThrowPanel:CollapsingHeader("Throwables", true)
            	ThrowSec:Toggle("Enable ESP", "dfl_throw_enable", nil, false)
            	ThrowSec:Toggle("All grenades", "dfl_throw_grenades", nil, true)
            	ThrowSec:Toggle("Drones", "dfl_throw_drones", nil, true)
            	ThrowSec:Toggle("Show names", "dfl_throw_names", nil, true)
            	ThrowSec:Slider("Max distance", "dfl_throw_max", 50, 3000, 0, 800)
            	ThrowSec:Color("Flashbang color", "dfl_throw_col_flash", Color3.fromRGB(255, 235, 160))
            	ThrowSec:Color("Smoke color", "dfl_throw_col_smoke", Color3.fromRGB(170, 190, 205))
            	ThrowSec:Color("HE color", "dfl_throw_col_he", Color3.fromRGB(255, 100, 80))
            	ThrowSec:Color("Incendiary color", "dfl_throw_col_inc", Color3.fromRGB(255, 150, 45))
            	ThrowSec:Color("Drone color", "dfl_throw_col_drone", Color3.fromRGB(255, 210, 80))

            	local ThrowESP = {}
            	local THROW_SKIP = { Camera = true, Players = true, Map = true, Terrain = true, Debris = true, Destroyable = true }
            	local GRENADE_WORDS = { "grenade", "flashbang", "smoke", "incendiary", "molotov", "he " }
            	local DRONE_WORDS = { "drone", "breacher" }
            	local function lowerName(x) return tostring(x or ""):lower() end
            	local function hasWord(name, words)
            		name = lowerName(name)
            		for _, word in ipairs(words) do if name:find(word, 1, true) then return true end end
            		return false
            	end
            	local function worldRoot(inst)
            		local root = inst
            		while root.Parent and root.Parent ~= Workspace do root = root.Parent end
            		return root
            	end
            	local function throwableKind(inst)
            		local node = inst
            		while node and node ~= Workspace do
            			if hasWord(node.Name, DRONE_WORDS) then return "Drone" end
            			local n = lowerName(node.Name)
            			if n:find("flashbang", 1, true) then return "Flashbang" end
            			if n:find("smoke", 1, true) then return "Smoke" end
            			if n:find("incendiary", 1, true) or n:find("molotov", 1, true) then return "Incendiary" end
            			if n:find("he grenade", 1, true) or n:find("he_", 1, true) then return "HE" end
            			if hasWord(node.Name, GRENADE_WORDS) then return "Grenade" end
            			node = node.Parent
            		end
            		return nil
            	end
            	local function throwableColor(kind)
            		if kind == "Flashbang" then return F.dfl_throw_col_flash or Color3.fromRGB(255, 235, 160) end
            		if kind == "Smoke" then return F.dfl_throw_col_smoke or Color3.fromRGB(170, 190, 205) end
            		if kind == "HE" then return F.dfl_throw_col_he or Color3.fromRGB(255, 100, 80) end
            		if kind == "Incendiary" then return F.dfl_throw_col_inc or Color3.fromRGB(255, 150, 45) end
            		if kind == "Drone" then return F.dfl_throw_col_drone or Color3.fromRGB(255, 210, 80) end
            		return Color3.fromRGB(255, 150, 100)
            	end
            	local function clearThrow(root)
            		local item = ThrowESP[root]
            		if item then
            			pcall(function() item.hl:Destroy() end)
            			pcall(function() item.bb:Destroy() end)
            			ThrowESP[root] = nil
            		end
            	end
            	local function clearThrows()
            		for root in pairs(ThrowESP) do clearThrow(root) end
            	end
            	local function updateThrows()
            		local cam = Workspace.CurrentCamera
            		local origin = cam and cam.CFrame.Position
            		local maxD = F.dfl_throw_max or 800
            		local seen = {}
            		if not (F.dfl_throw_enable == true and origin) then clearThrows() return end
            		for _, inst in ipairs(Workspace:GetDescendants()) do
            			if inst:IsA("BasePart") then
            				local root = worldRoot(inst)
            				local kind = throwableKind(inst)
            				if root and not THROW_SKIP[root.Name] and kind and not seen[root] then
            					seen[root] = true
            						local allowed = (kind ~= "Drone" and F.dfl_throw_grenades == true) or (kind == "Drone" and F.dfl_throw_drones == true)
            					local part = root:IsA("BasePart") and root or root:FindFirstChildWhichIsA("BasePart", true)
            					local dist = part and origin and (part.Position - origin).Magnitude or math.huge
            					if allowed and part and dist <= maxD then
            						local item = ThrowESP[root]
            						if not item or not item.hl.Parent or not item.bb.Parent then
            							clearThrow(root)
            							local adorn = root:IsA("Model") and root or part
            							local hl = new("Highlight", { Name = "WF_THROW_HL", Adornee = adorn, FillTransparency = 0.55, OutlineTransparency = 0, DepthMode = Enum.HighlightDepthMode.AlwaysOnTop, Enabled = true }, cam or Workspace)
            							local bb = new("BillboardGui", { Name = "WF_THROW_BB", Adornee = part, AlwaysOnTop = true, Size = UDim2.fromOffset(150, 30), StudsOffset = Vector3.new(0, 1.5, 0), Enabled = true }, cam or Workspace)
            							local tl = new("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Enum.Font.Arial, TextSize = 14, TextStrokeTransparency = 0.25, Text = kind, TextColor3 = throwableColor(kind) }, bb)
            							item = { hl = hl, bb = bb, tl = tl }
            							ThrowESP[root] = item
            						end
            						item.tl.Text = F.dfl_throw_names == true and (kind .. "  [" .. tostring(math.floor(dist + 0.5)) .. "m]") or ""
            						item.tl.TextColor3 = throwableColor(kind)
            						item.hl.Enabled, item.bb.Enabled = true, true
            						item.bb.Enabled = F.dfl_throw_names == true
            					else
            						clearThrow(root)
            					end
            				end
            			end
            		end
            		for root in pairs(ThrowESP) do if not seen[root] then clearThrow(root) end end
            	end

            	-- =================================================================================
            	-- ESP (Highlight + BillboardGui parented to the camera)
            	-- =================================================================================
            	local ESP = {}
            	local function espClear(p)
            		local it = ESP[p]
            		if it then pcall(function() it.hl:Destroy() it.bb:Destroy() end) ESP[p] = nil end
            	end
            	local function espClearAll() for p in pairs(ESP) do espClear(p) end end
            	local function espEnsure(p, char, adornee)
            		local it = ESP[p]
            		if it and it.char == char and it.adornee == adornee and it.hl.Parent and it.bb.Parent then return it end
            		espClear(p)
            		local parent = Workspace.CurrentCamera or Workspace
            		local hl = new("Highlight", { Name = "WF_DFL_HL", Adornee = char, FillTransparency = 0.6, OutlineTransparency = 0, DepthMode = Enum.HighlightDepthMode.AlwaysOnTop, Enabled = false }, parent)
            		local bb = new("BillboardGui", { Name = "WF_DFL_BB", Adornee = adornee, AlwaysOnTop = true, Size = UDim2.fromOffset(200, 58), StudsOffset = Vector3.new(0, 2.2, 0), Enabled = false }, parent)
            		local tl = new("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Enum.Font.Arial, TextSize = 13, TextStrokeTransparency = 0.35, TextWrapped = true, Text = "" }, bb)
            		it = { char = char, adornee = adornee, hl = hl, bb = bb, tl = tl }
            		ESP[p] = it
            		return it
            	end
            	local function colorFor(rel, sd)
            		if rel == "enemy" then return F.dfl_col_enemy or Color3.fromRGB(255, 85, 85) end
            		if rel == "ally" then return F.dfl_col_ally or Color3.fromRGB(95, 195, 255) end
            		return sd == S.T and COL_T or COL_CT
            	end

            	local function espStep()
            		local cam = Workspace.CurrentCamera
            		local origin = cam and cam.CFrame.Position
            		local maxD = F.dfl_esp_max or 800
            		local counts, carrier = { T = 0, CT = 0 }, nil
            		for _, p in ipairs(Players:GetPlayers()) do
            			local char = p.Character
            			local alive = isAlive(p) and char ~= nil and char.Parent ~= nil
            			local sd = sideOf(p)
            			if alive and counts[sd] ~= nil then counts[sd] += 1 end
            			if p ~= LocalPlayer then
            				local rel = alive and relation(p) or nil
            				local root = rel and char:FindFirstChild("HumanoidRootPart") or nil
            				if root and gunOf(char) == CONFIG.CarrierGun then carrier = p end
            				local dist = (root and origin) and (root.Position - origin).Magnitude or math.huge
            				local show = F.dfl_esp == true and root ~= nil and dist <= maxD
            					and ((rel == "enemy" and F.dfl_esp_enemies) or (rel == "ally" and F.dfl_esp_allies) or rel == "neutral")
            				if show then
            					local it = espEnsure(p, char, hitPart(char, 0) or root)
            					local col = colorFor(rel, sd)
            					it.hl.Enabled = F.dfl_esp_hl == true
            					it.hl.FillColor, it.hl.OutlineColor = col, col
            					it.bb.MaxDistance = maxD
            					local lines = {}
            					if F.dfl_esp_name then lines[#lines + 1] = (p.DisplayName ~= "" and p.DisplayName) or p.Name end
            					if F.dfl_esp_hp then
            						local hp = tonumber(p:GetAttribute(A.Health)) or 0
            						local ar = tonumber(p:GetAttribute(A.Armor)) or 0
            						local s = ("HP %d"):format(math.max(0, math.floor(hp + 0.5)))
            						if ar > 0 then s ..= ("  AR %d%s"):format(math.floor(ar + 0.5), p:GetAttribute(A.Helmet) and "+H" or "") end
            						lines[#lines + 1] = s
            					end
            					local sub = {}
            					if F.dfl_esp_gun then local g = gunOf(char) if g then sub[#sub + 1] = g end end
            					if F.dfl_esp_dist and dist < math.huge then sub[#sub + 1] = ("%dm"):format(math.floor(dist + 0.5)) end
            					if #sub > 0 then lines[#lines + 1] = table.concat(sub, " - ") end
            					if F.dfl_esp_c4 and p == carrier then lines[#lines + 1] = "[C4]" end
            					it.tl.Text = table.concat(lines, "\n")
            					it.tl.TextColor3 = col
            					it.bb.Enabled = #lines > 0
            				else
            					local it = ESP[p]
            					if it then it.hl.Enabled, it.bb.Enabled = false, false end
            				end
            			end
            		end
            		infoSide(sideOf(LocalPlayer) or "-")
            		infoMode(ModeValue and tostring(ModeValue.Value) or "-")
            		infoAlive(("%d / %d"):format(counts.T, counts.CT))
            		infoC4(carrier and ((carrier.DisplayName ~= "" and carrier.DisplayName) or carrier.Name) or "-")
            	end

            	-- =================================================================================
            	-- aim assist (camera lerp, enemies only, after the game has written the camera)
            	-- =================================================================================
            	local rayParams = RaycastParams.new()
            	rayParams.FilterType = Enum.RaycastFilterType.Exclude
            	local ignoreAt = -math.huge
            	local function refreshIgnore(cam)
            		ignoreAt = os.clock()
            		local list = { CharFolder }
            		if cam then list[#list + 1] = cam end
            		for _, n in ipairs(CONFIG.RayIgnore) do local x = Workspace:FindFirstChild(n) if x then list[#list + 1] = x end end
            		local map = Workspace:FindFirstChild("Map")
            		if map then for _, n in ipairs(CONFIG.MapIgnore) do local x = map:FindFirstChild(n) if x then list[#list + 1] = x end end end
            		rayParams.FilterDescendantsInstances = list
            	end
            	local function visible(cam, part)
            		if os.clock() - ignoreAt > 1 then refreshIgnore(cam) end
            		local from = cam.CFrame.Position
            		return Workspace:Raycast(from, part.Position - from, rayParams) == nil
            	end
            	local function bestTarget(cam)
            		local vp = cam.ViewportSize
            		local center = Vector2.new(vp.X / 2, vp.Y / 2)
            		local best, bestD
            		for _, p in ipairs(Players:GetPlayers()) do
            			if p ~= LocalPlayer and isAlive(p) and relation(p) == "enemy" then
            				local char = p.Character
            				local part = char and hitPart(char, F.dfl_aim_part or 0)
            				if part then
            					local sp, on = cam:WorldToViewportPoint(part.Position)
            					if on then
            						local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
            						if d <= (F.dfl_fov or 150) and (not bestD or d < bestD) and (not F.dfl_aim_wall or visible(cam, part)) then
            							best, bestD = part, d
            						end
            					end
            				end
            			end
            		end
            		return best
            	end

            	local hasDrawing = Drawing ~= nil and type(Drawing.new) == "function"
            	local fov
            	local function aimStep()
            		local cam = Workspace.CurrentCamera
            		if not (running and cam) then return end
            		local on = F.dfl_aim == true
            		if fov then
            			fov.Visible = on and F.dfl_fov_show == true
            			if fov.Visible then
            				fov.Position = Vector2.new(cam.ViewportSize.X / 2, cam.ViewportSize.Y / 2)
            				fov.Radius = F.dfl_fov or 150
            				fov.Color = F.dfl_fov_col or Color3.new(1, 1, 1)
            			end
            		end
            		if not (on and isAlive(LocalPlayer) and isPlaying(LocalPlayer)) then return end
            		if UIS:GetFocusedTextBox() or not bindDown(F.dfl_aim_key) then return end
            		local target = bestTarget(cam)
            		if not target then return end
            		local alpha = math.clamp(F.dfl_aim_smooth or 0.25, 0.01, 1)
            		cam.CFrame = cam.CFrame:Lerp(CFrame.lookAt(cam.CFrame.Position, target.Position), alpha)
            	end

            	-- =================================================================================
            	-- lifecycle
            	-- =================================================================================
            	local acc = 0
            	local throwAcc = 0
            	connect(RunService.Heartbeat, function(dt)
            		if not running then return end
            		acc += dt
            		throwAcc += dt
            		if acc >= 0.1 then acc = 0 espStep() end
            		if throwAcc >= 0.5 then throwAcc = 0 updateThrows() end
            	end)
            	connect(Players.PlayerRemoving, function(p) espClear(p) end)

            	local function start()
            		if running then return end
            		running = true
            		if hasDrawing and not fov then
            			fov = Drawing.new("Circle")
            			fov.Visible, fov.Thickness, fov.NumSides, fov.Filled = false, 1, 64, false
            		end
            		pcall(function() RunService:UnbindFromRenderStep(CONFIG.AimStep) end)
            		RunService:BindToRenderStep(CONFIG.AimStep, Enum.RenderPriority.Last.Value, safe(aimStep))
            		Log("started")
            	end
            	local function stop()
            		running = false
            		pcall(function() RunService:UnbindFromRenderStep(CONFIG.AimStep) end)
            		espClearAll()
            		clearThrows()
            		if fov then pcall(function() fov:Remove() end) fov = nil end
            	end

            	return {
            		setEnabled = function(on)
            			if destroyed then return end
            			if on then start() else stop() end
            		end,
            		destroy = function()
            			if destroyed then return end
            			stop()
            			destroyed = true
            		end,
            	}
            end
        ]==],
    },


    [130878180532794] = {
        Name = "RoChess",
        TabName = "Assistant",
        Version = "1.1.1",
        Source = [==[
            return function(ctx)
            	local Players = ctx.Players or game:GetService("Players")
            	local RunService = ctx.RunService or game:GetService("RunService")
            	local UIS = ctx.UserInputService or game:GetService("UserInputService")
            	local GuiService = game:GetService("GuiService")
            	local TweenService = game:GetService("TweenService")
            	local RS = game:GetService("ReplicatedStorage")
            	local LocalPlayer = ctx.LocalPlayer or Players.LocalPlayer
            	local Panel = assert(ctx.Panel, "flowed.cats Panel is required")
            	local PanelR = ctx.Right or Panel
            	local VisualsTab = assert(ctx.AddTab and ctx.AddTab("Visuals"), "RoChess: Visuals tab is required")
            	local FarmbotTab = assert(ctx.AddTab and ctx.AddTab("Farmbot"), "RoChess: Farmbot tab is required")
            	local MiscTab = assert(ctx.AddTab and ctx.AddTab("Misc"), "RoChess: Misc tab is required")
            	local VisualsPanel, VisualsPanelR = VisualsTab.Left, VisualsTab.Right
            	local MiscPanel = MiscTab.Left
            	local F = assert(ctx.Flags, "flowed.cats Flags are required")
            	local Track = ctx.Track or function(c) return c end
            	local Log = ctx.Log or print
            
            	-- =================================================================================
            	-- CONFIG (build-specific)
            	-- =================================================================================
            	local CONFIG = {
            		Modules = { -- ReplicatedStorage paths
            			App = { "ChessClient", "App" },
            			QuickChat = { "ChessClient", "QuickChat" },
            			Bot = { "Chess", "Bot" },
            			Engine = { "Chess", "Engine" },
            			Vortex = { "Chess", "VortexBot" },
            		},
            		Gui = {
            			Name = "ChessUI", -- PlayerGui child
            			QuickChat = { "Root", "Side", "Panel", "Body", "Game", "QuickChat" },
            			Bar = "PlayerBar", -- frames named PlayerBar: Info.NameRow.Name (TextLabel), Avatar.Image (ImageLabel)
            		},
            		KindKey = { online = "online", bot = "bot", watch = "watch", puzzle = "puzzle", rush = "puzzle" },
            		Phrases = { "Good luck!", "Have fun!", "Nice move!", "Oops!", "Thanks!", "Good game!", "Well played!", "Rematch?", "Thumbs up", "Wow", "Phew", "Fire" }, -- Phrase1..12
            		MateScore = 29000,
            	}
            	local MODES = { "Best move", "Attack", "Defense", "Long game", "Human-like" }
            	local ARROWS = { "Native arrow", "Line", "Line + tip", "Dashed", "None" }
            	local ENDFX = { "None", "Fill", "Outline", "Corners", "Dot", "Ring", "Pulse" }
            	local ALIASES = { "Player", "Anonymous", "Guest", "Hidden" }
            
            	-- =================================================================================
            	-- startup resolve + validation
            	-- =================================================================================
            	local M, problems = {}, {}
            	for name, path in pairs(CONFIG.Modules) do
            		local inst = RS
            		for _, n in ipairs(path) do inst = inst and inst:FindFirstChild(n) end
            		if not inst then
            			problems[#problems + 1] = "missing ReplicatedStorage." .. table.concat(path, ".")
            		else
            			local ok, m = pcall(require, inst)
            			if ok and type(m) == "table" then M[name] = m else problems[#problems + 1] = name .. ": require failed (" .. tostring(m) .. ")" end
            		end
            	end
            	local App, QC, Bot, Engine, Vortex = M.App, M.QuickChat, M.Bot, M.Engine, M.Vortex
            	local function need(cond, what) if not cond then problems[#problems + 1] = what end end
            	need(App and type(App.session) == "table", "App.session")
            	need(App and type(App.board) == "table" and type(App.board.setArrow) == "function", "App.board:setArrow")
            	need(App and App.board and type(App.board.sqPos) == "function" and type(App.board.squareAt) == "function", "App.board:sqPos/squareAt")
            	need(Bot and type(Bot.analyse) == "function" and type(Bot.buildEngine) == "function", "Bot.analyse/buildEngine")
            	need(Bot and type(Bot.Search) == "table" and type(Bot.Search.new) == "function" and type(Bot.Search.rootScores) == "function", "Bot.Search.new/rootScores")
            	need(Engine and type(Engine.moveSquares64) == "function" and type(Engine.algToIndex64) == "function" and type(Engine.START_FEN) == "string", "Engine.moveSquares64/algToIndex64/START_FEN")
            	need(Vortex and type(Vortex.think) == "function", "VortexBot.think")
            	need(QC and type(QC.state) == "function", "QuickChat.state")
            	if #problems > 0 then error("RoChess module: build mismatch -> " .. table.concat(problems, "; "), 0) end
            
            	-- =================================================================================
            	-- small helpers
            	-- =================================================================================
            	local running = false
            	local token = 0
            	local runConns, destroyed = {}, false
            	local function run(c) runConns[#runConns + 1] = c pcall(Track, c) return c end
            	local function pval(p) return ({ 1, 3, 3, 5, 9, 0 })[math.abs(p)] or 0 end
            	local function sgn(x) return x > 0 and 1 or (x < 0 and -1 or 0) end
            	local function cheb(a, b) return math.max(math.abs((a - 1) % 8 - (b - 1) % 8), math.abs((a - 1) // 8 - (b - 1) // 8)) end
            	-- engine objects come back as userdata from type() in this executor, typeof() reports table
            	local function isObj(x) local t = typeof(x) return t == "table" or t == "userdata" end
            	local function enumItem(kind, name) local ok, v = pcall(function() return Enum[kind][name] end) return ok and v or nil end
            	local function bindDown(s)
            		if type(s) ~= "string" or s == "" then return false end
            		local kind, name = s:match("^(%w+):(%w+)$")
            		if kind == "KeyCode" then local kc = enumItem("KeyCode", name) return kc ~= nil and UIS:IsKeyDown(kc) end
            		if kind == "UserInputType" then local ut = enumItem("UserInputType", name) return ut ~= nil and UIS:IsMouseButtonPressed(ut) end
            		return false
            	end
            	local function new(class, props, parent)
            		local o = Instance.new(class)
            		if o:IsA("GuiObject") then o.BorderSizePixel = 0 end
            		for k, v in pairs(props or {}) do o[k] = v end
            		if parent then o.Parent = parent end
            		return o
            	end
            
            	-- =================================================================================
            	-- engine helpers (all on private engine instances)
            	-- =================================================================================
            
            	local ENGINE_METHODS = { "legalMoves", "pieceAt", "makeMove", "undoMove", "moveFromUci", "moveToUci", "moveToSan", "inCheck", "status", "isAttacked", "makeNull", "undoNull", "legalMovesFrom64" }
            	local engineChecked = false
            	local function buildEngine(fen, ucis)
            		local function fail(reason)
            			Log("[RoChess] ENGINE ERROR: " .. tostring(reason))
            			return nil
            		end
            		if type(fen) ~= "string" then return fail("FEN is not a string") end
            		if type(ucis) ~= "table" then return fail("UCIS is not a table") end
            		local ok, eng = pcall(Bot.buildEngine, fen, ucis)
            		if not ok then return fail("Bot.buildEngine crashed: " .. tostring(eng)) end
            		if not isObj(eng) then return fail("Bot.buildEngine returned " .. typeof(eng) .. " (fen: " .. fen .. ")") end
            		if not engineChecked then -- the method set is a build property: check once, not on every call
            			for _, name in ipairs(ENGINE_METHODS) do
            				if typeof(eng[name]) ~= "function" then return fail("missing engine method: " .. name) end
            			end
            			engineChecked = true
            		end
            		return eng
            	end
            
            	local function moveInfo(eng, m)
            		local f, t = Engine.moveSquares64(m)
            		local mover = eng.side
            		local pc, vic = eng:pieceAt(f), eng:pieceAt(t)
            		local capv = pval(vic)
            		if vic == 0 and math.abs(pc) == 1 and (f - 1) % 8 ~= (t - 1) % 8 then capv = 1 end -- en passant
            		local info = { m = m, from = f, to = t, uci = eng:moveToUci(m), san = eng:moveToSan(m), capv = capv, exposure = 0, check = false, mate = false, draw = false, enemyLeft = 0, kd = 8 }
            		eng:makeMove(m)
            		pcall(function()
            			info.check = eng:inCheck()
            			local st = eng:status()
            			info.mate = st == "checkmate"
            			info.draw = st ~= "ongoing" and st ~= "checkmate"
            			local opp, left, ksq = eng.side, 0, nil
            			for sq = 1, 64 do
            				local p = eng:pieceAt(sq)
            				if p ~= 0 and sgn(p) == opp then if math.abs(p) == 6 then ksq = sq else left += 1 end end
            			end
            			info.enemyLeft = left
            			if ksq then info.kd = cheb(t, ksq) end
            			if not info.mate and not info.draw then
            				local worst = 0
            				for _, r in ipairs(eng:legalMoves()) do
            					local rf, rt = Engine.moveSquares64(r)
            					local v = eng:pieceAt(rt)
            					if v ~= 0 then
            						local net = pval(v) - (eng:isAttacked(rt, mover) and pval(eng:pieceAt(rf)) or 0)
            						if net > worst then worst = net end
            					end
            				end
            				info.exposure = worst * 100
            			end
            		end)
            		eng:undoMove()
            		return info
            	end
            	-- captures the side `moverSide` could make (null move when it is not that side's turn) that win >= minGain pawns
            	local function captureList(eng, moverSide, minGain)
            		local out, nulled = {}, false
            		if eng.side ~= moverSide then
            			if eng:inCheck() then return out end
            			eng:makeNull() nulled = true
            		end
            		pcall(function()
            			for _, m in ipairs(eng:legalMoves()) do
            				local f, t = Engine.moveSquares64(m)
            				local vic, pc = eng:pieceAt(t), eng:pieceAt(f)
            				local ep = vic == 0 and math.abs(pc) == 1 and (f - 1) % 8 ~= (t - 1) % 8
            				if vic ~= 0 or ep then
            					local v = ep and 1 or pval(vic)
            					eng:makeMove(m)
            					local defended = eng:isAttacked(t, -moverSide)
            					eng:undoMove()
            					local net = v - (defended and pval(pc) or 0)
            					if net >= minGain then out[#out + 1] = { from = f, to = t, net = net } end
            				end
            			end
            		end)
            		if nulled then pcall(function() eng:undoNull() end) end
            		return out
            	end
            
            	-- =================================================================================
            	-- state
            	-- =================================================================================
            	local cur = { sig = nil, snap = nil, cands = nil, status = "Idle", evalText = "-", moveText = "-", version = 0, revealAt = nil, waitEnd = nil, threats = nil, free = nil, renderKey = nil }
            	local setStatus = function() end
            
            	local function snapshot()
            		local s = App.session
            		if type(s) ~= "table" or type(s.ucis) ~= "table" then return nil end
            		local key = CONFIG.KindKey[s.kind]
            		if not key then return nil end
            		local n = #s.ucis
            		local view = tonumber(s.viewPly) or n
            		if view > n or view < 0 then view = n end
            		local ok, mine = pcall(s.isMyTurn, s)
            		mine = ok and mine == true
            		local snap = { s = s, key = key, n = n, view = view, over = s.over == true, myColor = tonumber(s.myColor) or 1, myTurn = mine }
            		snap.fen = s.startFen or Engine.START_FEN
            		snap.ucis = {}
            		for i = 1, view do snap.ucis[i] = s.ucis[i] end
            		snap.variant = (type(s.extras) == "table" and next(s.extras) ~= nil) or (type(s.summons) == "table" and next(s.summons) ~= nil)
            		local live = view == n or key == "watch"
            		snap.analyze = F["rc_on_" .. key] == true and not snap.over and not snap.variant and live and (key == "watch" or mine)
            		snap.sig = table.concat({ key, view, n, snap.fen, tostring(mine), tostring(snap.over), tostring(snap.analyze), tostring(F.rc_mode), tostring(F.rc_lines), tostring(F.rc_think), tostring(F.rc_depth), tostring(F.rc_altdepth), tostring(F.rc_window), tostring(F.rc_rating), tostring(F.rc_keep) }, "|")
            		return snap
            	end
            
            	-- =================================================================================
            	-- overlay layers + drawing (all geometry in board fractions => resize/UIScale safe)
            	-- =================================================================================
            	local Layers = { board = nil }
            	local nativeIds = {}
            	local function destroyLayers()
            		for _, k in ipairs({ "sq", "ar", "mv" }) do if Layers[k] then pcall(function() Layers[k]:Destroy() end) Layers[k] = nil end end
            		Layers.board = nil
            	end
            	local function ensureLayers()
            		local b = App.board
            		if not (type(b) == "table" and typeof(b.frame) == "Instance" and b.frame.Parent) then return false end
            		if Layers.board ~= b or not (Layers.sq and Layers.sq.Parent) or not (Layers.ar and Layers.ar.Parent) or not (Layers.mv and Layers.mv.Parent) then
            			destroyLayers()
            			Layers.board = b
            			local function mk(name, z)
            				local f = new("Frame", { Name = name, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = z, Active = false }, b.frame)
            				pcall(function() f.Interactable = false end)
            				return f
            			end
            			Layers.sq, Layers.mv, Layers.ar = mk("WF_Squares", 3), mk("WF_Moves", 4), mk("WF_Arrows", 6)
            		end
            		return true
            	end
            	local function clearNative()
            		local b = App.board
            		for id in pairs(nativeIds) do pcall(function() b:setArrow(id, nil) end) end
            		table.clear(nativeIds)
            	end
            	local function sqCenter(sq)
            		local p = App.board:sqPos(sq)
            		return Vector2.new(p.X.Scale + 1 / 16, p.Y.Scale + 1 / 16)
            	end
            	local function squareFx(parent, sq, style, color, alpha)
            		if style == "None" then return end
            		local h = new("Frame", { BackgroundTransparency = 1, Position = App.board:sqPos(sq), Size = UDim2.fromScale(0.125, 0.125), ZIndex = parent.ZIndex }, parent)
            		local function circle(size, ring)
            			local d = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(size, size), ZIndex = h.ZIndex }, h)
            			new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, d)
            			if ring then
            				d.BackgroundTransparency = 1
            				new("UIStroke", { Color = color, Thickness = 3, Transparency = alpha }, d)
            			else
            				d.BackgroundColor3 = color d.BackgroundTransparency = alpha
            			end
            		end
            		if style == "Fill" or style == "Pulse" then
            			h.BackgroundColor3 = color h.BackgroundTransparency = alpha
            			if style == "Pulse" then
            				TweenService:Create(h, TweenInfo.new(0.75, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { BackgroundTransparency = math.clamp(alpha + 0.4, 0, 0.95) }):Play()
            			end
            		elseif style == "Outline" then
            			new("UIStroke", { Color = color, Thickness = 3, Transparency = alpha }, h)
            		elseif style == "Corners" then
            			for _, c in ipairs({ { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } }) do
            				for _, horiz in ipairs({ true, false }) do
            					new("Frame", { BackgroundColor3 = color, BackgroundTransparency = alpha, AnchorPoint = Vector2.new(c[1], c[2]), Position = UDim2.fromScale(c[1], c[2]), Size = horiz and UDim2.fromScale(0.34, 0.075) or UDim2.fromScale(0.075, 0.34), ZIndex = h.ZIndex }, h)
            				end
            			end
            		elseif style == "Dot" then circle(0.3, false)
            		elseif style == "Ring" then circle(0.7, true) end
            	end
            	local function lineArrow(parent, a, b, color, thick, alpha, style)
            		local d = b - a
            		if d.Magnitude < 1e-4 then return end
            		local u = d.Unit
            		local p0 = a + u * 0.03
            		local p1 = b - u * (style == "Line + tip" and 0.05 or 0.025)
            		local len = (p1 - p0).Magnitude
            		if len <= 0.001 then return end
            		local ang = math.deg(math.atan2(u.Y, u.X))
            		local function bar(from, l)
            			local c = from + u * (l / 2)
            			new("Frame", { BackgroundColor3 = color, BackgroundTransparency = alpha, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(c.X, c.Y), Size = UDim2.fromScale(l, thick), Rotation = ang, ZIndex = parent.ZIndex }, parent)
            		end
            		if style == "Dashed" then
            			local pos, dash, gap = 0, 0.04, 0.026
            			while pos < len do
            				bar(p0 + u * pos, math.min(dash, len - pos))
            				pos += dash + gap
            			end
            		else
            			bar(p0, len)
            		end
            		if style == "Line + tip" then
            			local c = b - u * 0.035
            			new("Frame", { BackgroundColor3 = color, BackgroundTransparency = alpha, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(c.X, c.Y), Size = UDim2.fromScale(0.055, 0.055), Rotation = ang + 45, ZIndex = parent.ZIndex }, parent)
            		end
            	end
            	local function drawArrow(id, from, to, color, alpha)
            		local style = ARROWS[(F.rc_arrow_style or 0) + 1] or ARROWS[1]
            		if style == "None" then return end
            		if style == "Native arrow" then
            			nativeIds[id] = true
            			pcall(function() App.board:setArrow(id, from, to, color, alpha) end)
            		else
            			lineArrow(Layers.ar, sqCenter(from), sqCenter(to), color, F.rc_arrow_thick, alpha, style)
            		end
            	end
            
            	local function render()
            		if not ensureLayers() then return end
            		Layers.sq:ClearAllChildren() Layers.ar:ClearAllChildren() clearNative()
            		if not running then return end
            		local revealed = not cur.revealAt or os.clock() >= cur.revealAt
            		if F.rc_threats and cur.threats then
            			for i, t in ipairs(cur.threats) do if i <= 6 then drawArrow("wf_t" .. i, t.from, t.to, F.rc_threat_color, F.rc_threat_alpha or 0.25) end end
            		end
            		if F.rc_free and cur.free then
            			for i, t in ipairs(cur.free) do if i <= 4 then drawArrow("wf_f" .. i, t.from, t.to, F.rc_free_color, F.rc_free_alpha or 0.35) end end
            		end
            		if cur.cands and revealed then
            			for i, c in ipairs(cur.cands) do
            				if i > math.max(1, F.rc_lines or 1) then break end
            				local alpha = math.clamp((F.rc_arrow_alpha or 0.2) + (i - 1) * 0.28, 0, 0.9)
            				drawArrow("wf_b" .. i, c.from, c.to, F.rc_arrow_color, alpha)
            				if i == 1 then
            					squareFx(Layers.sq, c.to, ENDFX[(F.rc_end_style or 1) + 1] or "Fill", F.rc_end_color, F.rc_end_alpha or 0.55)
            					if F.rc_from_hl then squareFx(Layers.sq, c.from, "Fill", F.rc_from_color, 0.7) end
            				end
            			end
            		end
            	end
            	local function styleKey()
            		local b = App.board
            	return table.concat({ tostring(b and b.flipped), tostring(F.rc_arrow_style), tostring(F.rc_arrow_thick), tostring(F.rc_arrow_color), tostring(F.rc_arrow_alpha), tostring(F.rc_end_style), tostring(F.rc_end_color), tostring(F.rc_end_alpha), tostring(F.rc_from_hl), tostring(F.rc_from_color), tostring(F.rc_lines), tostring(F.rc_threats), tostring(F.rc_threat_color), tostring(F.rc_threat_alpha), tostring(F.rc_free), tostring(F.rc_free_color), tostring(F.rc_free_alpha), tostring(F.rc_mv_alpha), tostring(F.rc_cap_alpha), cur.version, tostring(not cur.revealAt or os.clock() >= cur.revealAt) }, "|")
            	end
            
            	-- =================================================================================
            	-- HUD + wait notification
            	-- =================================================================================
            	local gui = new("ScreenGui", { Name = "WastflowRoChess", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 998, IgnoreGuiInset = true })
            	if not pcall(function() gui.Parent = (gethui and gethui()) or game:GetService("CoreGui") end) or not gui.Parent then gui.Parent = LocalPlayer:WaitForChild("PlayerGui") end
            	local BG, LINE, ACC = Color3.fromRGB(25, 25, 25), Color3.fromRGB(45, 45, 45), Color3.fromRGB(125, 142, 64)
            	local hud = new("Frame", { Name = "HUD", Position = UDim2.fromOffset(12, 96), Size = UDim2.fromOffset(250, 84), BackgroundColor3 = BG, Active = true, Visible = false }, gui)
            	new("UICorner", { CornerRadius = UDim.new(0, 5) }, hud) new("UIStroke", { Color = LINE }, hud)
            	new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingTop = UDim.new(0, 5), PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 5) }, hud)
            	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, hud)
            	local function hudLine(order, color)
            		return new("TextLabel", { Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, Font = Enum.Font.Code, TextSize = 13, TextColor3 = color or Color3.new(1, 1, 1), TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, LayoutOrder = order, Text = "" }, hud)
            	end
            	local hTitle, hMove, hEval, hMode = hudLine(1, ACC), hudLine(2), hudLine(3), hudLine(4, Color3.fromRGB(160, 160, 160))
            	do
            		local dragging, ds, sp = false, nil, nil
            		run(hud.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging, ds, sp = true, i.Position, hud.Position end end))
            		run(UIS.InputChanged:Connect(function(i) if dragging and i.UserInputType == Enum.UserInputType.MouseMovement then local d = i.Position - ds hud.Position = UDim2.new(sp.X.Scale, sp.X.Offset + d.X, sp.Y.Scale, sp.Y.Offset + d.Y) end end))
            		run(UIS.InputEnded:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end end))
            	end
            	local notice = new("Frame", { Name = "Notice", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 14), Size = UDim2.fromOffset(280, 30), BackgroundColor3 = BG, Visible = false }, gui)
            	new("UICorner", { CornerRadius = UDim.new(0, 5) }, notice) new("UIStroke", { Color = ACC, Transparency = 0.2 }, notice)
            	local noticeLbl = new("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Enum.Font.Arial, TextSize = 14, TextColor3 = Color3.new(1, 1, 1), Text = "" }, notice)
            	local noticeBar = new("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(0, 0, 0, 2), BackgroundColor3 = ACC }, notice)
            	local function showNotice(text, frac) notice.Visible = true noticeLbl.Text = text noticeBar.Size = UDim2.new(math.clamp(frac or 0, 0, 1), 0, 0, 2) end
            	local function hideNotice() notice.Visible = false end
            
            	-- =================================================================================
            	-- analysis
            	-- =================================================================================
            	local function setResult(tok, cands, status, evalText)
            		if tok ~= token then return end
            		cur.cands = cands
            		cur.status = status or "Ready"
            		cur.evalText = evalText or "-"
            		cur.moveText = cands and cands[1] and (cands[1].from and (cands[1].uci .. "  (" .. tostring(cands[1].san) .. ")")) or "-"
            		cur.version += 1
            	end
            	local function fmtEval(whiteCp, mate)
            		if mate and mate ~= 0 then return ("M%d"):format(mate) end
            		return ("%+.2f"):format((whiteCp or 0) / 100)
            	end
            	local function rankCandidates(mode, list, bestScore)
            		local pool, floorScore = {}, bestScore - (F.rc_window or 80)
            		if mode == "Long game" then floorScore = math.min(bestScore, 600) - (F.rc_window or 80) end
            		for _, c in ipairs(list) do if c.score >= floorScore then pool[#pool + 1] = c end end
            		if #pool == 0 then pool[1] = list[1] end
            		local keep = F.rc_keep or 0
            		local winning = bestScore >= 150
            		for _, c in ipairs(pool) do
            			local k = math.clamp(c.score, -1500, 1500)
            			if c.draw then k -= 2500 end
            			if mode == "Attack" then
            				k += (c.check and 45 or 0) + c.capv * 55 + math.max(0, 4 - c.kd) * 12 - c.exposure * 0.25 + (c.mate and 5000 or 0)
            			elseif mode == "Defense" then
            				k += -c.exposure * 1.2 + (c.mate and 5000 or 0)
            			elseif mode == "Long game" and winning then
            				if c.mate then k += (c.enemyLeft <= keep) and 5000 or -900 end
            				k += c.capv * 70 + ((c.capv > 0 and c.exposure == 0) and 40 or 0) - c.exposure * 0.8 - (c.check and 15 or 0)
            			else
            				k += c.mate and 5000 or 0
            			end
            			c.key = k
            		end
            		table.sort(pool, function(a, b) return a.key > b.key end)
            		return pool
            	end
            	local function runAnalysis(snap, tok)
            		local function dead() return tok ~= token or not running end
            		local fen, ucis = snap.fen, snap.ucis
            		local eng = buildEngine(fen, ucis)
            		if not eng then return setResult(tok, nil, "Position error") end
            		local legal = eng:legalMoves()
            		if #legal == 0 then return setResult(tok, nil, "No legal moves") end
            		local side = eng.side
            		local mode = MODES[(F.rc_mode or 0) + 1] or MODES[1]
            		local function candFromUci(uci, score, mate)
            			if type(uci) ~= "string" or #uci < 4 then return nil end
            			local ok, m = pcall(eng.moveFromUci, eng, uci)
            			if not ok or not m then return nil end
            			local ok2, info = pcall(moveInfo, eng, m)
            			if not ok2 then return nil end
            			info.score, info.mate = score or 0, mate
            			return info
            		end
            		if mode == "Human-like" then
            			local ok, r = pcall(Vortex.think, fen, table.clone(ucis), { rating = F.rc_rating or 1400 }, {})
            			if dead() then return end
            			local uci = ok and (type(r) == "string" and r or (type(r) == "table" and r.uci)) or nil
            			local c = candFromUci(uci, type(r) == "table" and tonumber(r.score) or 0)
            			return setResult(tok, c and { c } or nil, c and ("Human-like ~" .. tostring(F.rc_rating)) or "Engine returned no move", "-")
            		end
            		local a = Bot.analyse(fen, ucis, F.rc_think or 0.8, F.rc_depth or 10, { cancelled = dead })
            		if dead() then return end
            		if type(a) ~= "table" or not a.best then return setResult(tok, nil, "No best move") end
            		local bestScore = (tonumber(a.score) or 0) * side -- analyse() reports White's point of view
            		local mateIn = tonumber(a.mate) and a.mate ~= 0 and math.abs(a.mate) or nil
            		local top = candFromUci(a.best, bestScore, mateIn)
            		if not top then return setResult(tok, nil, "Bad move from engine") end
            		local evalText = fmtEval(tonumber(a.score), tonumber(a.mate))
            		local statusTxt = ("Ready d%s"):format(tostring(a.depth))
            		local needAlt = mode ~= "Best move" or (F.rc_lines or 1) > 1
            		if not needAlt or #legal == 1 then return setResult(tok, { top }, statusTxt, evalText) end
            		setResult(tok, { top }, "Refining...", evalText) -- show the engine move while alternatives are scored
            		local se = Bot.Search.new(eng)
            		se.slice = 0.004
            		se.cancelled = dead
            		se.deadline = os.clock() + math.max(2.5, (F.rc_think or 0.8) * 4)
            		local rs
            		for d = 2, F.rc_altdepth or 3 do
            			se.stop = false
            			local r = se:rootScores(d)
            			if dead() then return end
            			if r then rs = r else break end
            		end
            		if not rs then return setResult(tok, { top }, statusTxt .. " (alt timeout)", evalText) end
            		table.sort(rs, function(x, y) return x.score > y.score end)
            		local list = {}
            		for i = 1, math.min(#rs, 14) do
            			local m = rs[i].move
            			local ok, info = pcall(moveInfo, eng, m)
            			if ok then info.score = rs[i].score list[#list + 1] = info end
            		end
            		if #list == 0 then return setResult(tok, { top }, statusTxt, evalText) end
            		local ranked = rankCandidates(mode, list, list[1].score)
            		if mode == "Best move" then
            			local out = { top }
            			for _, c in ipairs(ranked) do if c.uci ~= top.uci then out[#out + 1] = c end end
            			return setResult(tok, out, statusTxt, evalText)
            		end
            		local lead = ranked[1]
            		return setResult(tok, ranked, ("%s d%d"):format(mode, F.rc_altdepth or 3), fmtEval(lead.score * side, lead.mate and CONFIG.MateScore and 1 or nil))
            	end
            	local function humanWait(legalCount, ply, lastCapture)
            		local lo, hi = F.rc_wait_min or 1.5, F.rc_wait_max or 7
            		if hi < lo then hi = lo end
            		if legalCount <= 1 then return lo * 0.5 end
            		local t = lo + (hi - lo) * (0.25 + 0.55 * math.clamp(legalCount / 40, 0, 1))
            		if ply < 10 then t *= 0.55 end
            		if lastCapture then t *= 0.7 end
            		t *= 0.8 + 0.45 * math.random()
            		return math.clamp(t, lo * 0.5, hi)
            	end
            
            	local function onSessionChange(snap, sig)
            		token += 1
            		cur.sig, cur.snap, cur.cands, cur.threats, cur.free = sig, snap, nil, nil, nil
            		cur.revealAt, cur.waitEnd, cur.evalText, cur.moveText = nil, nil, "-", "-"
            		cur.version += 1
            		hideNotice()
            		if not snap then cur.status = "No game" return end
            		if snap.over then cur.status = "Game over" return end
            		if snap.variant then cur.status = "Variant not supported" return end
            		local eng = buildEngine(snap.fen, snap.ucis)
            		if eng and snap.key ~= "watch" and (F.rc_threats or F.rc_free) then
            			if F.rc_threats then cur.threats = captureList(eng, -snap.myColor, F.rc_threat_min or 2) end
            			local eng2 = F.rc_free and buildEngine(snap.fen, snap.ucis)
            			if eng2 then cur.free = captureList(eng2, snap.myColor, F.rc_threat_min or 2) end
            		end
            		if not snap.analyze then
            			cur.status = (F["rc_on_" .. snap.key] == true) and (snap.key == "watch" and "Watching" or "Opponent's turn") or "Assistant off for this mode"
            			return
            		end
            		cur.status = "Thinking..."
            		if F.rc_wait and snap.key ~= "watch" and eng then
            			local last = snap.ucis[#snap.ucis]
            			local cap = false
            			if last then
            				local prev = buildEngine(snap.fen, (function() local t = {} for i = 1, #snap.ucis - 1 do t[i] = snap.ucis[i] end return t end)())
            				if prev then cap = prev:pieceAt(Engine.algToIndex64(last:sub(3, 4))) ~= 0 end
            			end
            			local w = humanWait(#eng:legalMoves(), snap.n, cap)
            			cur.waitStart = os.clock()
            			cur.waitEnd = cur.waitStart + w
            			if F.rc_wait_reveal then cur.revealAt = cur.waitEnd end
            		end
            		local tok = token
            		task.spawn(function()
            			local ok, err = pcall(runAnalysis, snap, tok)
            			if not ok and tok == token then cur.status = "Error" Log("RoChess analysis error: " .. tostring(err)) end
            		end)
            	end
            
            	-- =================================================================================
            	-- Alt-hover legal moves
            	-- =================================================================================
            	local hover = { sq = nil, key = nil, eng = nil, engKey = nil }
            	local function clearHover() hover.sq = nil if Layers.mv then Layers.mv:ClearAllChildren() end end
            	local function hoverEngine(snap)
            		local s = App.session
            		if type(s) ~= "table" or type(s.ucis) ~= "table" then return nil end
            		local n = #s.ucis
            		local view = tonumber(s.viewPly) or n
            		if view > n or view < 0 then view = n end
            		local key = tostring(s.startFen) .. "|" .. view .. "|" .. n .. "|" .. tostring(s.kind)
            		if hover.engKey ~= key then
            			local ucis = {}
            			for i = 1, view do ucis[i] = s.ucis[i] end
            			hover.eng, hover.engKey = buildEngine(s.startFen or Engine.START_FEN, ucis), key
            		end
            		return hover.eng
            	end
            	local function hoverTick()
            		if not running or not F.rc_moves or not bindDown(F.rc_move_key) or UIS:GetFocusedTextBox() then
            			if hover.sq ~= nil then clearHover() end
            			return
            		end
            		local b = App.board
            		if not ensureLayers() then return end
            		local mouse = UIS:GetMouseLocation()
            		local inset = GuiService:GetGuiInset()
            		local boardMouse = Vector2.new(mouse.X - inset.X, mouse.Y - inset.Y)
            		local ok, sq = pcall(b.squareAt, b, boardMouse)
            		if not ok then sq = nil end
            		local eng = hoverEngine()
            		local key = tostring(sq) .. "|" .. tostring(hover.engKey) .. "|" .. tostring(b.flipped)
            		if key == hover.key then return end
            		hover.key = key
            		Layers.mv:ClearAllChildren()
            		hover.sq = sq
            		if not (sq and eng) then return end
            		local p = eng:pieceAt(sq)
            		if p == 0 then return end
            		squareFx(Layers.mv, sq, "Fill", F.rc_mv_color, 0.75)
            		local nulled = false
            		if sgn(p) ~= eng.side then
            			if eng:inCheck() then return end
            			eng:makeNull() nulled = true
            		end
            		local seen = {}
            		pcall(function()
            			for _, m in ipairs(eng:legalMovesFrom64(sq)) do
            				local _, t = Engine.moveSquares64(m)
            				if not seen[t] then
            					seen[t] = true
            					local cap = eng:pieceAt(t) ~= 0 or (math.abs(p) == 1 and (sq - 1) % 8 ~= (t - 1) % 8)
            						squareFx(Layers.mv, t, cap and "Ring" or "Dot", cap and F.rc_cap_color or F.rc_mv_color, cap and (F.rc_cap_alpha or 0.1) or (F.rc_mv_alpha or 0.25))
            				end
            			end
            		end)
            		if nulled then pcall(function() eng:undoNull() end) end
            	end
            
            	-- =================================================================================
            	-- Capture Privacy (name + avatar of the PlayerBar frames)
            	-- =================================================================================
            	local Priv = { bars = {}, applying = false, added = nil, sig = nil }
            	local function privAlias(mine) return mine and (ALIASES[(F.rc_priv_alias or 0) + 1] or "Player") or "Opponent" end
            	local function isMine(d)
            		local id = tostring(d.realImg):match("id=(%d+)")
            		if id then return tonumber(id) == LocalPlayer.UserId end
            		local t = tostring(d.realText):lower()
            		return t == LocalPlayer.DisplayName:lower() or t == LocalPlayer.Name:lower()
            	end
            	local function privApply(d)
            		if not (d.nm and d.nm.Parent) then return end
            		local mine = isMine(d)
            		local mask = running and ((mine and F.rc_priv_self) or (not mine and F.rc_priv_opp))
            		Priv.applying = true
            		if mask then
            			d.maskedText = privAlias(mine)
            			d.nm.Text = d.maskedText
            			if d.img then d.maskedImg = true d.img.Image = "" end
            		else
            			d.maskedText, d.maskedImg = nil, false
            			d.nm.Text = d.realText
            			if d.img then d.img.Image = d.realImg end
            		end
            		Priv.applying = false
            	end
            	local function privHook(bar)
            		if Priv.bars[bar] then return end
            		local info = bar:FindFirstChild("Info")
            		local row = info and info:FindFirstChild("NameRow")
            		local nm = row and row:FindFirstChild("Name")
            		if not (nm and nm:IsA("TextLabel")) then return end
            		local av = bar:FindFirstChild("Avatar")
            		local img = av and av:FindFirstChild("Image")
            		if img and not img:IsA("ImageLabel") then img = nil end
            		local d = { bar = bar, nm = nm, img = img, realText = nm.Text, realImg = img and img.Image or "", conns = {} }
            		Priv.bars[bar] = d
            		d.conns[#d.conns + 1] = nm:GetPropertyChangedSignal("Text"):Connect(function()
            			if Priv.applying or (d.maskedText ~= nil and nm.Text == d.maskedText) then return end
            			d.realText = nm.Text
            			privApply(d)
            		end)
            		if img then
            			d.conns[#d.conns + 1] = img:GetPropertyChangedSignal("Image"):Connect(function()
            				if Priv.applying or (d.maskedImg and img.Image == "") then return end
            				d.realImg = img.Image
            				privApply(d)
            			end)
            		end
            		d.conns[#d.conns + 1] = bar.AncestryChanged:Connect(function()
            			if not bar:IsDescendantOf(game) then for _, c in ipairs(d.conns) do pcall(function() c:Disconnect() end) end Priv.bars[bar] = nil end
            		end)
            		privApply(d)
            	end
            	local function privStart()
            		local ui = LocalPlayer:FindFirstChild("PlayerGui") and LocalPlayer.PlayerGui:FindFirstChild(CONFIG.Gui.Name)
            		if not ui then return end
            		for _, x in ipairs(ui:GetDescendants()) do if x.Name == CONFIG.Gui.Bar and x:IsA("Frame") then privHook(x) end end
            		if not Priv.added then
            			Priv.added = ui.DescendantAdded:Connect(function(x) if x.Name == CONFIG.Gui.Bar and x:IsA("Frame") then task.defer(privHook, x) end end)
            			run(Priv.added)
            		end
            	end
            	local function privStop()
            		if Priv.added then pcall(function() Priv.added:Disconnect() end) Priv.added = nil end
            		for bar, d in pairs(Priv.bars) do
            			for _, c in ipairs(d.conns) do pcall(function() c:Disconnect() end) end
            			Priv.applying = true
            			if d.nm and d.nm.Parent then d.nm.Text = d.realText end
            			if d.img and d.img.Parent then d.img.Image = d.realImg end
            			Priv.applying = false
            		end
            		table.clear(Priv.bars)
            	end
            	local function privSync() for _, d in pairs(Priv.bars) do privApply(d) end end
            
            	-- =================================================================================
            	-- Auto reaction (QuickChat; online games only - the game rejects chat elsewhere)
            	-- =================================================================================
            	local rx = { s = nil, n = 0, last = 0, count = 0, over = false }
            	local function pressPhrase(i)
            		local ui = LocalPlayer:FindFirstChild("PlayerGui") and LocalPlayer.PlayerGui:FindFirstChild(CONFIG.Gui.Name)
            		local node = ui
            		for _, n in ipairs(CONFIG.Gui.QuickChat) do node = node and node:FindFirstChild(n) end
            		if not node then return false end
            		local holder = node:FindFirstChild(i <= 8 and "Phrases" or "Reactions")
            		local ph = holder and holder:FindFirstChild("Phrase" .. i)
            		local btn = ph and (ph:FindFirstChild("Face") or ph)
            		if not (btn and btn:IsA("GuiButton")) then return false end
            		local okS, st = pcall(QC.state)
            		if okS and type(st) == "table" and st.available == false then return false end
            		local fired = 0
            		if getconnections then
            			for _, sig in ipairs({ "Activated", "MouseButton1Click" }) do
            				local ok, conns = pcall(getconnections, btn[sig])
            				if ok then for _, c in ipairs(conns) do fired += 1 pcall(function() c:Fire() end) end end
            				if fired > 0 then break end
            			end
            		end
            		return fired > 0
            	end
            	local function react(pool, s)
            		if not F.rc_react or rx.count >= 6 or os.clock() - rx.last < (F.rc_react_cd or 12) then return end
            		local pick = pool[math.random(#pool)]
            		task.delay(1.2 + math.random() * 2.4, function()
            			if running and App.session == s and not s.over or pool == rx.endPool then
            				if pressPhrase(pick) then rx.last, rx.count = os.clock(), rx.count + 1 end
            			end
            		end)
            	end
            	local function reactionTick(snap)
            		if not (running and F.rc_react and snap and snap.s.kind == "online") then rx.s = snap and snap.s or nil return end
            		local s = snap.s
            		if rx.s ~= s then
            			rx.s, rx.n, rx.count, rx.over = s, snap.n, 0, false
            			if F.rc_react_start and snap.n <= 1 and not snap.over then react({ 1, 2 }, s) end
            			return
            		end
            		if snap.over and not rx.over then
            			rx.over = true
            			if F.rc_react_end then rx.endPool = { 6, 7, 5 } react(rx.endPool, s) end
            			return
            		end
            		if snap.n > rx.n and F.rc_react_caps and (math.random() * 100) < (F.rc_react_chance or 35) then
            			local last = s.ucis[snap.n]
            			local ucis = {}
            			for i = 1, snap.n - 1 do ucis[i] = s.ucis[i] end
            			local prev = last and buildEngine(snap.fen, ucis)
            			if prev and prev:pieceAt(Engine.algToIndex64(last:sub(3, 4))) ~= 0 then
            				local byMe = prev.side == snap.myColor
            				react(byMe and { 10, 12, 9 } or { 4, 11 }, s)
            			end
            		end
            		rx.n = snap.n
            	end
            
            	-- =================================================================================
            	-- main loop
            	-- =================================================================================
            	local function updateHud()
            		hud.Visible = running and F.rc_hud == true
            		if not hud.Visible then return end
            		hTitle.Text = "RoChess assist: " .. cur.status
            		hMove.Text = "Move: " .. cur.moveText
            		hEval.Text = "Eval: " .. cur.evalText
            		hMode.Text = "Mode: " .. (MODES[(F.rc_mode or 0) + 1] or "?")
            	end
            	local lastPrivKey
            	local function poll()
            		if not running then return end
            		local snap = snapshot()
            		local sig = snap and snap.sig or "none"
            		if sig ~= cur.sig then onSessionChange(snap, sig) end
            		-- wait notification / reveal
            		if cur.waitEnd and F.rc_wait then
            			local remain = cur.waitEnd - os.clock()
            			if remain > 0 and F.rc_wait_notice then
            				local total = math.max(cur.waitEnd - (cur.waitStart or (cur.waitEnd - remain)), 0.001)
            				showNotice(("Wait %.1fs before moving"):format(remain), 1 - remain / total)
            			else
            				hideNotice()
            				cur.waitEnd = nil
            			end
            		end
            		local rk = styleKey()
            		if rk ~= cur.renderKey then cur.renderKey = rk render() end
            		local pk = tostring(F.rc_priv_self) .. tostring(F.rc_priv_opp) .. tostring(F.rc_priv_alias)
            		if pk ~= lastPrivKey then lastPrivKey = pk privSync() end
            		reactionTick(snap)
            		updateHud()
            		setStatus(cur.status)
            	end
            
            	local function stopRuntime()
            		running = false
            		token += 1
            		for _, c in ipairs(runConns) do pcall(function() c:Disconnect() end) end
            		table.clear(runConns)
            		privStop()
            		hideNotice() hud.Visible = false
            		if Layers.board then pcall(clearNative) end
            		destroyLayers()
            		cur.sig, cur.cands, cur.renderKey, cur.revealAt, cur.waitEnd = nil, nil, nil, nil, nil
            		hover.key, hover.sq, hover.engKey = nil, nil, nil
            	end
            	local function startRuntime()
            		if running then return end
            		running = true
            		lastPrivKey = nil
            		privStart()
            		local acc = 0
            		run(RunService.Heartbeat:Connect(function(dt)
            			acc += dt
            			if acc >= 0.1 then acc = 0 local ok, err = pcall(poll) if not ok then Log("RoChess poll error: " .. tostring(err)) end end
            			pcall(hoverTick)
            		end))
            		Log("RoChess module started")
            	end
            
            	-- =================================================================================
            	-- UI (Wastflow Panel)
            	-- =================================================================================
            	if F.rc_move_key == nil then F.rc_move_key = "KeyCode:LeftAlt" end
            	setStatus = Panel:Info("Status :", "Off")
            	Panel:Label("Assistant")
            	Panel:Separator()
            	local assist = Panel
            	assist:Toggle("Watching live", "rc_on_watch", nil, true)
            	assist:Toggle("Bots", "rc_on_bot", nil, true)
            	assist:Toggle("Puzzles / Sprint", "rc_on_puzzle", nil, true)
            	assist:Toggle("Online games", "rc_on_online", nil, true)
            	assist:Dropdown("Help mode", "rc_mode", MODES, { default = 0 })
            	assist:Slider("Think time (s)", "rc_think", 0.2, 3, 1, 0.8)
            	assist:Slider("Max depth", "rc_depth", 3, 14, 0, 10)
            	assist:Slider("Alt. search depth", "rc_altdepth", 2, 4, 0, 3)
            	assist:Slider("Risk window (cp)", "rc_window", 0, 300, 0, 80)
            	assist:Slider("Human-like rating", "rc_rating", 400, 2400, 0, 1400)
            	assist:Slider("Lines shown", "rc_lines", 1, 3, 0, 1)
            	assist:Slider("Long game: mate when enemy pieces <=", "rc_keep", 0, 8, 0, 0)
            	assist:Toggle("Show HUD", "rc_hud", nil, true)
            
            	VisualsPanel:Label("Arrow & highlight")
            	VisualsPanel:Separator()
            	local look = VisualsPanel
            	look:Dropdown("Arrow style", "rc_arrow_style", ARROWS, { default = 1 })
            	look:Slider("Line thickness", "rc_arrow_thick", 0.01, 0.06, 3, 0.028)
            	look:Slider("Arrow transparency", "rc_arrow_alpha", 0, 0.9, 2, 0.2)
            	look:Color("Arrow color", "rc_arrow_color", Color3.fromRGB(120, 230, 130))
            	look:Separator()
            	look:Dropdown("End square", "rc_end_style", ENDFX, { default = 1 })
            	look:Color("End color", "rc_end_color", Color3.fromRGB(120, 230, 130))
            	look:Slider("End transparency", "rc_end_alpha", 0, 0.9, 2, 0.55)
            	look:Toggle("Mark start square", "rc_from_hl", nil, true)
            	look:Color("Start color", "rc_from_color", Color3.fromRGB(255, 210, 80))
            
            	VisualsPanel:Separator()
            	VisualsPanelR:Label("Threats")
            	VisualsPanelR:Separator()
            	local thr = VisualsPanelR
            	thr:Toggle("Enemy threats (arrows)", "rc_threats", nil, true)
            	thr:Color("Threat color", "rc_threat_color", Color3.fromRGB(255, 80, 80))
            	thr:Slider("Threat transparency", "rc_threat_alpha", 0, 0.9, 2, 0.25)
            	thr:Toggle("My free captures", "rc_free", nil, false)
            	thr:Color("Capture color", "rc_free_color", Color3.fromRGB(80, 170, 255))
            	thr:Slider("Capture transparency", "rc_free_alpha", 0, 0.9, 2, 0.35)
            	thr:Slider("Min material gain", "rc_threat_min", 1, 5, 0, 2)
            
            	VisualsPanelR:Separator()
            	VisualsPanelR:Label("Move preview")
            	local mv = VisualsPanelR
            	mv:Toggle("Hold key + hover a piece", "rc_moves", nil, true)
            	mv:Keybind("Preview key", "rc_move_key")
            	mv:Color("Move color", "rc_mv_color", Color3.fromRGB(90, 160, 255))
            	mv:Slider("Move transparency", "rc_mv_alpha", 0, 0.9, 2, 0.25)
            	mv:Color("Capture color", "rc_cap_color", Color3.fromRGB(255, 90, 90))
            	mv:Slider("Capture transparency", "rc_cap_alpha", 0, 0.9, 2, 0.1)
            
            	PanelR:Label("Realistic wait")
            	PanelR:Separator()
            	local hum = PanelR
            	hum:Toggle("Enable wait", "rc_wait", nil, true)
            	hum:Toggle("Wait notification", "rc_wait_notice", nil, true)
            	hum:Toggle("Reveal move after wait", "rc_wait_reveal", nil, true)
            	hum:Slider("Min wait (s)", "rc_wait_min", 0.5, 10, 1, 1.5)
            	hum:Slider("Max wait (s)", "rc_wait_max", 1, 20, 1, 7)
            
            	MiscPanel:Label("Capture Privacy")
            	MiscPanel:Separator()
            	local priv = MiscPanel
            	priv:Toggle("Hide my name + avatar", "rc_priv_self", nil, false)
            	priv:Toggle("Hide opponent name + avatar", "rc_priv_opp", nil, false)
            	priv:Dropdown("My alias", "rc_priv_alias", ALIASES, { default = 0 })
            
            	PanelR:Separator()
            	PanelR:Label("Auto reaction")
            	local rea = PanelR
            	rea:Toggle("Enable (online games)", "rc_react", nil, false)
            	rea:Toggle("Greet at start", "rc_react_start", nil, true)
            	rea:Toggle("Say GG at end", "rc_react_end", nil, true)
            	rea:Toggle("React to captures", "rc_react_caps", nil, true)
            	rea:Slider("Capture reaction chance %", "rc_react_chance", 0, 100, 0, 35)
            	rea:Slider("Cooldown (s)", "rc_react_cd", 5, 60, 0, 12)
            
            	return {
            		setEnabled = function(on)
            			if destroyed then return end
            			if on then startRuntime() else stopRuntime() setStatus("Off") end
            		end,
            		destroy = function()
            			if destroyed then return end
            			destroyed = true
            			stopRuntime()
            			pcall(function() gui:Destroy() end)
            		end,
            	}
            end
        ]==],
    },

    [4480809144] = {
        Name = "Granny",
        Version = "1.1.0",
        Source = [==[
            return function(ctx)
            	local Players = ctx.Players or game:GetService("Players")
            	local Workspace = game:GetService("Workspace")
            	local RunService = ctx.RunService or game:GetService("RunService")
            	local UIS = ctx.UserInputService or game:GetService("UserInputService")
            	local Lighting = game:GetService("Lighting")
            	local LocalPlayer = ctx.LocalPlayer or Players.LocalPlayer
            	local Panel = assert(ctx.Panel, "flowed.cats Panel is required")
            	local PanelR = ctx.Right or Panel
            	local Log = ctx.Log or print
            	local connect = ctx.Connect or function(sig, fn) return ctx.Track and ctx.Track(sig:Connect(fn)) or sig:Connect(fn) end
            
            	-- =================================================================================
            	-- CONFIG (build-specific names)
            	-- =================================================================================
            	local CONFIG = {
            		Enemy = { "granny", "slendrina", "spider" }, EnemyExact = { crow = true },
            		Lock = { "unlock", "escape", "maindoor" },
            		Ammo = { "ammo", "bullet", "dart" },
            		Teleports = { -- button -> instance names tried in order, offset
            			{ "TP to main escape door", { "MainDoor", "UnlockFDR" }, Vector3.new(0, 2, -4) },
            			{ "TP to car escape", { "CarEscape", "UnlockEPC" } },
            			{ "TP to sewer hatch", { "UnlockSWK" } },
            			{ "TP to safe", { "UnlockSFK" } },
            			{ "TP to weapon cabinet", { "UnlockWPK" } },
            		},
            		ItemRemote = "InteractRemote", ItemAvailable = "InteractAvailable", ItemName = "Toolname",
            		GrabRange = 25,
            	}
            	local ACCENT = Color3.fromRGB(125, 142, 64)
            	local WATCH = {}
            	for _, t in ipairs(CONFIG.Teleports) do for _, n in ipairs(t[2]) do WATCH[n] = true end end
            
            	local S = { Running = false, Enemies = true, Items = true, Ammo = false, Locks = false, Fullbright = false, Speed = false, WalkSpeed = 24, Noclip = false, InfJump = false, ThirdPerson = false, AntiTrap = false, ReturnGrab = true, SelectedItem = "-" }
            	local Conns, Esp = {}, {}
            	local Cand, Interact, Named = {}, {}, {}
            	local scanToken, refreshToken = 0, 0
            	local Original = { Brightness = Lighting.Brightness, ClockTime = Lighting.ClockTime, FogEnd = Lighting.FogEnd, GlobalShadows = Lighting.GlobalShadows, Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient }
            	local savedCam, savedWalk
            
            	local function char() return LocalPlayer.Character end
            	local function root() local c = char() return c and c:FindFirstChild("HumanoidRootPart") end
            	local function hum() local c = char() return c and c:FindFirstChildOfClass("Humanoid") end
            	local function position(x)
            		if not x then return end
            		if x:IsA("BasePart") then return x.Position end
            		if x:IsA("Model") then
            			local p = x.PrimaryPart or x:FindFirstChild("HumanoidRootPart") or x:FindFirstChild("Head") or x:FindFirstChildWhichIsA("BasePart", true)
            			return p and p.Position
            		end
            		if x:IsA("Tool") then local p = x:FindFirstChildWhichIsA("BasePart", true) return p and p.Position end
            	end
            	local function ignored(x)
            		local p = x
            		while p and p ~= Workspace do
            			local n = p.Name
            			if n:find("^CutsceneEnd") or n == "GRYIntro" or n == "TeddyIntro" or n:find("Prop$") then return true end
            			p = p.Parent
            		end
            		return false
            	end
            	local function hasAny(n, list) for _, s in ipairs(list) do if n:find(s, 1, true) then return true end end return false end
            	local function modelOf(x) if x:IsA("Model") or x:IsA("Tool") then return x end return x:FindFirstAncestorOfClass("Model") end
            
            	-- =================================================================================
            	-- candidate cache (event driven)
            	-- =================================================================================
            	local function consider(x)
            		local name = x.Name
            		if name == CONFIG.ItemName then
            			local m = x.Parent
            			if m and not Cand[m] and not ignored(m) then Cand[m] = "item" end
            			return
            		end
            		if name == CONFIG.ItemRemote then
            			if x:IsA("RemoteEvent") and x.Parent then Interact[x.Parent] = x end
            			return
            		end
            		if WATCH[name] and (not Named[name] or not Named[name].Parent) then Named[name] = x end
            		local n = name:lower()
            		local cat
            		if hasAny(n, CONFIG.Enemy) or CONFIG.EnemyExact[n] then cat = "enemy"
            		elseif hasAny(n, CONFIG.Lock) then cat = "lock"
            		elseif hasAny(n, CONFIG.Ammo) then cat = "ammo"
            		elseif x:IsA("Tool") then cat = "item" end
            		if not cat or ignored(x) then return end
            		local m = modelOf(x)
            		if m and Cand[m] == nil then Cand[m] = cat end
            	end
            	local function forget(x)
            		Cand[x], Interact[x] = nil, nil
            		if Named[x.Name] == x then Named[x.Name] = nil end
            		local e = Esp[x]
            		if e then pcall(function() e.h:Destroy() e.b:Destroy() end) Esp[x] = nil end
            	end
            
            	local function unmark(m) local e = Esp[m] if e then pcall(function() e.h:Destroy() e.b:Destroy() end) Esp[m] = nil end end
            	local function clearMarks() for m in pairs(Esp) do unmark(m) end end
            	local function mark(m, cat)
            		if Esp[m] or not m.Parent then return end
            		local h = Instance.new("Highlight")
            		h.Adornee = m h.FillColor = ACCENT h.OutlineColor = ACCENT h.FillTransparency = 0.55
            		h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            		h.Enabled = cat == "enemy" or cat == "lock"
            		h.Parent = m
            		local b = Instance.new("BillboardGui")
            		b.Adornee = m:FindFirstChild("Head") or m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart", true)
            		b.Size = UDim2.fromOffset(180, 22) b.StudsOffset = Vector3.new(0, 3, 0) b.AlwaysOnTop = true
            		b.Parent = m
            		local l = Instance.new("TextLabel")
            		l.Size = UDim2.fromScale(1, 1) l.BackgroundTransparency = 1 l.Text = m.Name l.TextColor3 = ACCENT
            		l.TextStrokeTransparency = 0.4 l.Font = Enum.Font.Arial l.TextSize = 13 l.Parent = b
            		Esp[m] = { h = h, b = b }
            	end
            	local function wanted(cat)
            		return (cat == "enemy" and S.Enemies) or (cat == "lock" and S.Locks) or (cat == "ammo" and S.Ammo) or (cat == "item" and S.Items)
            	end
            	local function refresh()
            		for m, cat in pairs(Cand) do
            			if not m.Parent then Cand[m] = nil unmark(m)
            			elseif wanted(cat) and position(m) then mark(m, cat)
            			else unmark(m) end
            		end
            	end
            
            	local function bright(on)
            		if on then
            			Lighting.Brightness = 2.5 Lighting.ClockTime = 14 Lighting.FogEnd = 100000 Lighting.GlobalShadows = false
            			Lighting.Ambient = Color3.new(1, 1, 1) Lighting.OutdoorAmbient = Color3.new(1, 1, 1)
            		else
            			for k, v in pairs(Original) do pcall(function() Lighting[k] = v end) end
            		end
            	end
            
            	-- =================================================================================
            	-- actions
            	-- =================================================================================
            	local function tpNamed(names, offset)
            		local r = root()
            		if not r then return end
            		for _, n in ipairs(names) do
            			local x = Named[n]
            			local p = x and x.Parent and position(x)
            			if p then r.CFrame = CFrame.new(p + (offset or Vector3.new(0, 3, 0))) return end
            		end
            		Log("[Granny] teleport target not found: " .. table.concat(names, "/"))
            	end
            	local function openNearby()
            		local r = root()
            		if not r then return end
            		for model, remote in pairs(Interact) do
            			if model.Parent and remote.Parent and not model:FindFirstChild(CONFIG.ItemName) then
            				local avail = model:FindFirstChild(CONFIG.ItemAvailable)
            				local q = position(model)
            				if avail and avail.Value and q and (r.Position - q).Magnitude <= CONFIG.GrabRange then
            					pcall(function() remote:FireServer(LocalPlayer) end)
            				end
            			end
            		end
            	end
            	local itemPicker, itemByName = nil, {}
            	local function refreshItems()
            		itemByName = {}
            		local names = {}
            		for model, remote in pairs(Interact) do
            			if model.Parent and remote.Parent then
            				-- InteractAvailable / Toolname live on the item model (parent of the remote), not on the remote
            				local avail, tool = model:FindFirstChild(CONFIG.ItemAvailable), model:FindFirstChild(CONFIG.ItemName)
            				if avail and avail.Value and tool and position(model) then
            					local base = tostring(tool.Value)
            					if base ~= "" then
            						local name, k = base, 1
            						while itemByName[name] do k += 1 name = base .. " #" .. k end
            						itemByName[name] = model
            						names[#names + 1] = name
            					end
            				end
            			end
            		end
            		table.sort(names)
            		if #names == 0 then names = { "-" } end
            		if itemPicker then
            			itemPicker:SetOptions(names)
            			if not itemByName[S.SelectedItem] then itemPicker:Set(names[1]) S.SelectedItem = names[1] end
            		end
            	end
            	local function selectedItem() local m = itemByName[S.SelectedItem] return m and m.Parent and m or nil end
            	local function tpSelectedItem()
            		local r, item = root(), selectedItem()
            		local p = item and position(item)
            		if r and p then r.CFrame = CFrame.new(p + Vector3.new(0, 2, 0)) end
            	end
            	local function grabSelectedItem()
            		local r, item = root(), selectedItem()
            		if not r or not item then return end
            		local remote = item:FindFirstChild(CONFIG.ItemRemote)
            		local p = position(item)
            		if not remote or not p then return end
            		local saved = r.CFrame
            		r.CFrame = CFrame.new(p + Vector3.new(0, 2, 0))
            		pcall(function() remote:FireServer(LocalPlayer) end)
            		if S.ReturnGrab then task.delay(0.15, function() if r.Parent then r.CFrame = saved end end) end
            	end
            
            	-- =================================================================================
            	-- UI
            	-- =================================================================================
            	local visuals = Panel:CollapsingHeader("ESP & Visuals", true)
            	visuals:Toggle("Enemies ESP", "granny_enemies", function(v) S.Enemies = v end, S.Enemies)
            	visuals:Toggle("Items ESP", "granny_items", function(v) S.Items = v end, S.Items)
            	visuals:Toggle("Ammo ESP", "granny_ammo", function(v) S.Ammo = v end, S.Ammo)
            	visuals:Toggle("Locks & escapes ESP", "granny_locks", function(v) S.Locks = v end, S.Locks)
            	visuals:Toggle("Fullbright & clear vision", "granny_fullbright", function(v) S.Fullbright = v if S.Running then bright(v) end end, S.Fullbright)
            	local player = Panel:CollapsingHeader("Player", true)
            	player:Toggle("Custom WalkSpeed", "granny_speed", function(v)
            		S.Speed = v
            		if not v and savedWalk then local h = hum() if h then h.WalkSpeed = savedWalk end savedWalk = nil end
            	end, S.Speed)
            	player:Slider("WalkSpeed", "granny_walkspeed", 10, 60, 0, S.WalkSpeed, function(v) S.WalkSpeed = v end)
            	player:Toggle("Noclip", "granny_noclip", function(v) S.Noclip = v end, S.Noclip)
            	player:Toggle("Infinite jump", "granny_infinite_jump", function(v) S.InfJump = v end, S.InfJump)
            	player:Toggle("Third-person camera", "granny_thirdperson", function(v)
            		S.ThirdPerson = v
            		if not v and savedCam then pcall(function() LocalPlayer.CameraMode = savedCam[1] LocalPlayer.CameraMaxZoomDistance = savedCam[2] end) savedCam = nil end
            	end, S.ThirdPerson)
            	player:Toggle("Anti-trap / anti-jumpscare", "granny_antitrap", function(v) S.AntiTrap = v end, S.AntiTrap)
            
            	local actions = PanelR:CollapsingHeader("Actions", true)
            	actions:Button("Open nearby doors & drawers", openNearby)
            	actions:Button("Refresh ESP now", function() refresh() end)
            	local items = PanelR:CollapsingHeader("Items", true)
            	itemPicker = items:Dropdown("Item", "granny_selected_item", { "-" }, { byName = true, onSelect = function(v) S.SelectedItem = v end })
            	items:Toggle("Return after grab", "granny_return_grab", function(v) S.ReturnGrab = v end, S.ReturnGrab)
            	items:Button("Refresh items", refreshItems)
            	items:Button("TP to selected item", tpSelectedItem)
            	items:Button("Grab selected item", grabSelectedItem)
            	local teleports = PanelR:CollapsingHeader("Teleports", true)
            	for _, t in ipairs(CONFIG.Teleports) do
            		teleports:Button(t[1], function() tpNamed(t[2], t[3]) end)
            	end
            
            	-- =================================================================================
            	-- runtime
            	-- =================================================================================
            	local function stopRuntime()
            		scanToken += 1 refreshToken += 1
            		for _, c in ipairs(Conns) do pcall(function() c:Disconnect() end) end
            		table.clear(Conns)
            	end
            	local function startRuntime()
            		stopRuntime()
            		local function add(sig, fn) Conns[#Conns + 1] = connect(sig, fn) end
            		add(Workspace.DescendantAdded, consider)
            		add(Workspace.DescendantRemoving, forget)
            		add(UIS.JumpRequest, function()
            			if S.Running and S.InfJump then local h = hum() if h then h:ChangeState(Enum.HumanoidStateType.Jumping) end end
            		end)
            		add(RunService.Stepped, function()
            			if S.Running and S.Noclip then
            				local c = char()
            				if c then for _, p in ipairs(c:GetDescendants()) do if p:IsA("BasePart") then p.CanCollide = false end end end
            			end
            		end)
            		add(RunService.Heartbeat, function()
            			if not S.Running then return end
            			local h = hum()
            			if S.Speed and h then
            				if savedWalk == nil then savedWalk = h.WalkSpeed end
            				h.WalkSpeed = S.WalkSpeed
            			end
            			if S.ThirdPerson then
            				if not savedCam then savedCam = { LocalPlayer.CameraMode, LocalPlayer.CameraMaxZoomDistance } end
            				LocalPlayer.CameraMode = Enum.CameraMode.Classic
            				LocalPlayer.CameraMaxZoomDistance = 40
            			end
            			if S.AntiTrap and h and h.WalkSpeed == 0 and not S.Speed then h.WalkSpeed = 10 end
            			if S.Fullbright and Lighting.Brightness ~= 2.5 then bright(true) end
            		end)
            		-- one walk over the workspace, spread over frames (no freeze)
            		local st = scanToken
            		task.spawn(function()
            			local list = Workspace:GetDescendants()
            			for i, x in ipairs(list) do
            				if st ~= scanToken or not S.Running then return end
            				consider(x)
            				if i % 400 == 0 then task.wait() end
            			end
            			if st == scanToken and S.Running then refresh() refreshItems() end
            		end)
            		local rt = refreshToken
            		task.spawn(function()
            			while rt == refreshToken and S.Running do
            				refresh()
            				task.wait(0.5)
            			end
            		end)
            	end
            
            	local function restoreAll()
            		clearMarks()
            		if S.Fullbright then bright(false) end
            		local h = hum()
            		if savedWalk and h then h.WalkSpeed = savedWalk end
            		savedWalk = nil
            		if savedCam then pcall(function() LocalPlayer.CameraMode = savedCam[1] LocalPlayer.CameraMaxZoomDistance = savedCam[2] end) savedCam = nil end
            	end
            
            	return {
            		setEnabled = function(on)
            			if on then
            				S.Running = true
            				if S.Fullbright then bright(true) end
            				startRuntime()
            			else
            				S.Running = false
            				stopRuntime()
            				restoreAll()
            			end
            			Log("[Granny] module " .. (on and "enabled" or "disabled"))
            		end,
            		destroy = function()
            			S.Running = false
            			stopRuntime()
            			restoreAll()
            			table.clear(Cand) table.clear(Interact) table.clear(Named)
            		end,
            	}
            end
        ]==],
    },

    [14044547200] = {
        Name = "Untitled Tag Game",
        TabName = "ESP",
        Version = "v1.0.0",
        Source = [==[
            return function(ctx)
            	local Players = ctx.Players or game:GetService("Players")
            	local RunService = ctx.RunService or game:GetService("RunService")
            	local UIS = ctx.UserInputService or game:GetService("UserInputService")
            	local RS = game:GetService("ReplicatedStorage")
            	local RF = game:GetService("ReplicatedFirst")
            	local Workspace = game:GetService("Workspace")
            	local HttpService = game:GetService("HttpService")
            	local LocalPlayer = ctx.LocalPlayer or Players.LocalPlayer
            	local Panel = assert(ctx.Panel, "flowed.cats Panel is required")
            	local PanelR = ctx.Right or Panel
            	local PlayerTab = assert(ctx.AddTab and ctx.AddTab("Player"), "UTG: Player tab is required")
            	local VisualsTab = assert(ctx.AddTab and ctx.AddTab("Visuals"), "UTG: Visuals tab is required")
            	local MiscTab = assert(ctx.AddTab and ctx.AddTab("Misc"), "UTG: Misc tab is required")
            	local PlayerPanel, PlayerPanelR = PlayerTab.Left, PlayerTab.Right
            	local VisualsPanel, VisualsPanelR = VisualsTab.Left, VisualsTab.Right
            	local MiscPanel, MiscPanelR = MiscTab.Left, MiscTab.Right
            	local F = assert(ctx.Flags, "flowed.cats Flags are required")
            	local Track = ctx.Track or function(c) return c end
            	local Log = ctx.Log or print
            	local safe = ctx.Safe or function(fn) return fn end
            	local connect = ctx.Connect or function(sig, fn) return Track(sig:Connect(fn)) end
            	local Register = ctx.Register or function(key, default) if F[key] == nil then F[key] = default end end
            	local Bind = ctx.Bind
            	local genv = (getgenv and getgenv()) or _G
            
            	local CONFIG = {
            		Cosmetics = { "content", "Cosmetics" },
            		Roles = { "content", "Roles" },
            		Utils = { "Utils" },
            		ApplyTrail = { "Utils", "ApplyTrail" },
            		Folders = { outfit = "Outfits", trail = "Trails" },
            		SkipFolderEntries = { OutfitTemplate = true },
            		ListLimit = 120,
            		Identity = 2,
            		Attr = { Outfit = "EquippedOutfit", OutfitVariant = "EquippedOutfitVariant", Trail = "EquippedTrail", TrailVariant = "EquippedTrailVariant" },
            		-- set by the game after it has built the outfit folder (ApplyOutfit.write_state)
            		OutfitBuiltAttrs = { "LastEquippedOutfit", "LastEquippedOutfitVariant" },
            		OutfitTransparencyAttr = "OutfitTransparency",
            		Limbs = { Head = true, Torso = true, ["Left Arm"] = true, ["Right Arm"] = true, ["Left Leg"] = true, ["Right Leg"] = true },
            		EmoteAttr = "Emoting", EmoteStartAttr = "EmoteStart", TrailLastAttr = "LastEquippedTrail",
            		RagdollAttr = "Ragdoll",
            		Wheel = {
            			Bindable = "InvokeEmoteWheel",
            			Remote = "StartEmote",
            			Open = "EmoteInput",
            			Inventory = "Inventory",
            			MoreAttrs = { "moreemotes", "moreemotesLegacy" },
            			Slots = 10,
            		},
            		Role = "PlayerRole", RoleColorAttr = "RoleColor",
            		Values = { "Values" }, GamemodeValue = "Gamemode", TimeValue = "Time",
            		Hitbox = { Parts = { "HumanoidRootPart", "Head", "Torso" }, Interval = 0.25 },
            		AspectBindName = "FlowedUTG_AspectRatio",
            		AspectPriorityOffset = 1, -- bound right after the camera script
            	}
            	local A = CONFIG.Attr
            
            	local problems = {}
            	local function resolve(root, path)
            		local inst = root
            		for _, n in ipairs(path) do inst = inst and inst:FindFirstChild(n) end
            		return inst
            	end
            	local function load(root, path, label)
            		local inst = resolve(root, path)
            		if not inst then problems[#problems + 1] = "missing " .. label return nil end
            		local ok, m = pcall(require, inst)
            		if not ok then problems[#problems + 1] = label .. ": require failed (" .. tostring(m) .. ")" return nil end
            		return m
            	end
            	local Cosmetics = load(RF, CONFIG.Cosmetics, "ReplicatedFirst." .. table.concat(CONFIG.Cosmetics, "."))
            	local Roles = load(RF, CONFIG.Roles, "ReplicatedFirst." .. table.concat(CONFIG.Roles, "."))
            	local Utils = load(RF, CONFIG.Utils, "ReplicatedFirst.Utils")
            	local ApplyTrail = load(RF, CONFIG.ApplyTrail, "ReplicatedFirst." .. table.concat(CONFIG.ApplyTrail, "."))
            	local Folders = {}
            	for kind, name in pairs(CONFIG.Folders) do
            		Folders[kind] = RS:FindFirstChild(name)
            		if not Folders[kind] then problems[#problems + 1] = "missing ReplicatedStorage." .. name end
            	end
            	local function need(cond, what) if not cond then problems[#problems + 1] = what end end
            	need(type(Cosmetics) == "table" and type(Cosmetics.Outfits) == "table" and type(Cosmetics.Trails) == "table" and type(Cosmetics.Emotes) == "table", "Cosmetics.Outfits/Trails/Emotes")
            	need(type(Roles) == "table", "content.Roles table")
            	need(type(Utils) == "table" and type(Utils.GetRoleData) == "function", "Utils.GetRoleData")
            	need(type(ApplyTrail) == "function", "Utils.ApplyTrail function")
            	if #problems > 0 then error("UTG module: build mismatch -> " .. table.concat(problems, "; "), 0) end
            
            	local EventsRoot = RS:FindFirstChild("Events")
            	local function findEvent(name) return EventsRoot and EventsRoot:FindFirstChild(name, true) end
            	local W = CONFIG.Wheel
            	local evWheel, evStart, evOpen = findEvent(W.Bindable), findEvent(W.Remote), findEvent(W.Open)
            	local invValue = LocalPlayer:FindFirstChild(W.Inventory)
            	local wheelErr
            	if not (hookmetamethod and getnamecallmethod and newcclosure and checkcaller) then wheelErr = "executor has no hookmetamethod/getnamecallmethod/newcclosure/checkcaller"
            	elseif not (evWheel and evWheel:IsA("BindableFunction")) then wheelErr = "Events." .. W.Bindable .. " (BindableFunction) not found"
            	elseif not (evStart and evStart:IsA("RemoteFunction")) then wheelErr = "Events." .. W.Remote .. " (RemoteFunction) not found"
            	elseif not (invValue and invValue:IsA("StringValue")) then wheelErr = "Player." .. W.Inventory .. " (StringValue) not found" end
            	local gshared = (getrenv and getrenv().shared) or shared
            	local moveErr
            	if not (type(gshared) == "table" and type(gshared.multipliers) == "table") then moveErr = "shared.multipliers not found" end
            	local ValuesFolder = resolve(RS, CONFIG.Values)
            	local gmValue = ValuesFolder and ValuesFolder:FindFirstChild(CONFIG.GamemodeValue)
            	local timeValue = ValuesFolder and ValuesFolder:FindFirstChild(CONFIG.TimeValue)
            
            	local function buildCatalog(kind, folder)
            		local cat = { list = {}, byKey = {} }
            		local used = {}
            		local function markUsed(m)
            			local n = typeof(m) == "Instance" and m.Name or (type(m) == "string" and m or nil)
            			if n then used[n] = true end
            		end
            		local function add(key, display, variants)
            			local e = { key = key, display = display, variants = {}, varSet = {} }
            			for _, v in ipairs(variants or {}) do e.variants[#e.variants + 1] = v e.varSet[v] = true end
            			e.search = (key .. " " .. display):lower()
            			cat.list[#cat.list + 1] = e
            			cat.byKey[key] = e
            		end
            		for key, v in pairs(Cosmetics[kind]) do
            			if type(key) == "string" and type(v) == "table" then
            				local vars = {}
            				markUsed(v.Model)
            				if type(v.Variants) == "table" then
            					for vk, vv in pairs(v.Variants) do
            						if type(vk) == "string" then vars[#vars + 1] = vk end
            						if type(vv) == "table" then markUsed(vv.Model) end
            					end
            					table.sort(vars)
            				end
            				add(key, type(v.DisplayName) == "string" and v.DisplayName or key, vars)
            			end
            		end
            		if folder then
            			for _, ch in ipairs(folder:GetChildren()) do
            				if (ch:IsA("Model") or ch:IsA("BasePart")) and not CONFIG.SkipFolderEntries[ch.Name] and not cat.byKey[ch.Name] and not used[ch.Name] then
            					add(ch.Name, ch.Name, nil)
            				end
            			end
            		end
            		table.sort(cat.list, function(a, b) return a.key:lower() < b.key:lower() end)
            		return cat
            	end
            	local Cat = {
            		outfit = buildCatalog("Outfits", Folders.outfit),
            		trail = buildCatalog("Trails", Folders.trail),
            		emote = buildCatalog("Emotes", nil),
            	}
            	local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
            	local function filter(cat, q)
            		local out, total = { "-" }, 0
            		for _, e in ipairs(cat.list) do
            			if q == "" or e.search:find(q, 1, true) then
            				total += 1
            				if #out <= CONFIG.ListLimit then out[#out + 1] = e.key end
            			end
            		end
            		return out, total
            	end
            
            	local S = { Enabled = false }
            	local function charOf() return LocalPlayer.Character end
            	local function new(class, props, parent)
            		local o = Instance.new(class)
            		for k, v in pairs(props or {}) do o[k] = v end
            		if parent then o.Parent = parent end
            		return o
            	end
            	local function roleName(p, fallback)
            		local rv = p:FindFirstChild(CONFIG.Role)
            		return rv and tostring(rv.Value) or fallback
            	end
            	local setId = setthreadidentity or setidentity or set_thread_identity
            	local getId = getthreadidentity or getidentity or get_thread_identity
            	local function atIdentity(fn, ...)
            		if not (setId and getId) then return pcall(fn, ...) end
            		local prev = getId()
            		pcall(setId, CONFIG.Identity)
            		local r = table.pack(pcall(fn, ...))
            		pcall(setId, prev)
            		return table.unpack(r, 1, r.n)
            	end
            	local function roleData()
            		local ok, d = atIdentity(Utils.GetRoleData, nil, LocalPlayer)
            		if ok and type(d) == "table" then return d end
            		local pr = LocalPlayer:FindFirstChild("PlayerRole")
            		local base = pr and Roles[pr.Value]
            		return type(base) == "table" and base or nil
            	end
            
            	local ov = {}
            	local function pushAttr(attr)
            		local o = ov[attr]
            		if not o then return end
            		if LocalPlayer:GetAttribute(attr) ~= o.value then LocalPlayer:SetAttribute(attr, o.value) end
            		local c = charOf()
            		if c and c:GetAttribute(attr) ~= nil and c:GetAttribute(attr) ~= o.value then c:SetAttribute(attr, o.value) end
            	end
            	local function override(attr, value)
            		local o = ov[attr]
            		if not o then
            			local c = charOf()
            			o = { p = LocalPlayer:GetAttribute(attr), c = c and c:GetAttribute(attr), char = c }
            			ov[attr] = o
            		end
            		o.value = value
            		pushAttr(attr)
            	end
            	local function release(attr)
            		local o = ov[attr]
            		if not o then return end
            		ov[attr] = nil
            		LocalPlayer:SetAttribute(attr, o.p)
            		local c = charOf()
            		if c and c == o.char and c:GetAttribute(attr) ~= o.c then c:SetAttribute(attr, o.c) end
            	end
            	local function onWrite(attr, inst)
            		local o = ov[attr]
            		if not o or not S.Enabled then return end
            		local v = inst:GetAttribute(attr)
            		if v == o.value then return end
            		if inst == LocalPlayer then o.p = v else o.c = v o.char = inst end
            		task.defer(pushAttr, attr)
            	end
            
            	-- Rig sync: the game only hides/retextures the base limbs of an outfit on the server
            	-- (ApplyOutfit.refresh_state); the client-owned path leaves the default body visible
            	-- under the skin. This copies Transparency / Material (and limb Decal/Texture
            	-- transparency) from the outfit model onto the local body and restores them afterwards.
            	local Rig = { orig = {}, char = nil, flag = true }
            	local function outfitModel(name, variant)
            		local e = Cosmetics.Outfits[name]
            		local m = type(e) == "table" and e.Model or nil
            		local vv = type(e) == "table" and variant and type(e.Variants) == "table" and e.Variants[variant] or nil
            		if type(vv) == "table" and vv.Model then m = vv.Model end
            		if typeof(m) == "string" then m = Folders.outfit:FindFirstChild(m) end
            		if not m then m = Folders.outfit:FindFirstChild(name) end
            		return typeof(m) == "Instance" and m or nil
            	end
            	local function rigRemember(inst, isLimb)
            		local o = Rig.orig[inst]
            		if not o then
            			o = { T = inst.Transparency }
            			if isLimb then o.Mat = inst.Material o.OT = inst:GetAttribute(CONFIG.OutfitTransparencyAttr) end
            			Rig.orig[inst] = o
            		end
            		return o
            	end
            	local function rigRestoreInst(inst)
            		local o = Rig.orig[inst]
            		if not o then return end
            		Rig.orig[inst] = nil
            		if not inst.Parent then return end
            		if inst.Transparency ~= o.T then inst.Transparency = o.T end
            		if o.Mat then
            			if inst.Material ~= o.Mat then inst.Material = o.Mat end
            			inst:SetAttribute(CONFIG.OutfitTransparencyAttr, o.OT)
            		end
            	end
            	local function rigRestorePart(part)
            		for _, ch in ipairs(part:GetChildren()) do rigRestoreInst(ch) end
            		rigRestoreInst(part)
            	end
            	local function rigRestore()
            		for inst in pairs(table.clone(Rig.orig)) do rigRestoreInst(inst) end
            		table.clear(Rig.orig)
            	end
            	local function rigApply()
            		local c = charOf()
            		if Rig.char ~= c then table.clear(Rig.orig) Rig.char = c end
            		local oo = ov[A.Outfit]
            		local model
            		if S.Enabled and F.vc_rig ~= false and c and oo and oo.value then
            			local vo = ov[A.OutfitVariant]
            			model = outfitModel(oo.value, vo and vo.value)
            		end
            		if not model then return rigRestore() end
            		for _, part in ipairs(c:GetChildren()) do
            			if part:IsA("BasePart") and CONFIG.Limbs[part.Name] then
            				local src = model:FindFirstChild(part.Name)
            				if src and src:IsA("BasePart") then
            					local rec = rigRemember(part, true)
            					rec.wT, rec.wMat = src.Transparency, src.Material
            					if part.Transparency ~= src.Transparency then part.Transparency = src.Transparency end
            					if part.Material ~= src.Material then part.Material = src.Material end
            					local ot = src.Transparency ~= 0 and src.Transparency or nil
            					if part:GetAttribute(CONFIG.OutfitTransparencyAttr) ~= ot then part:SetAttribute(CONFIG.OutfitTransparencyAttr, ot) end
            					for _, ch in ipairs(part:GetChildren()) do
            						if ch:IsA("Decal") or ch:IsA("Texture") then
            							local dr = rigRemember(ch, false)
            							dr.wT = src.Transparency
            							if ch.Transparency ~= src.Transparency then ch.Transparency = src.Transparency end
            						end
            					end
            				else
            					rigRestorePart(part)
            				end
            			end
            		end
            	end
            	-- cheap drift check: re-apply only values the game/server reset back to the original
            	local function rigVerify()
            		local flag = F.vc_rig ~= false
            		if flag ~= Rig.flag then Rig.flag = flag return rigApply() end
            		for inst, o in pairs(Rig.orig) do
            			if inst.Parent then
            				if o.wT ~= nil and inst.Transparency == o.T and o.wT ~= o.T then inst.Transparency = o.wT end
            				if o.wMat and inst.Material == o.Mat and o.wMat ~= o.Mat then inst.Material = o.wMat end
            			end
            		end
            	end
            
            	local trailFails = 0
            	local function applyTrailNow()
            		local c = charOf()
            		if not (c and c.Parent and c:FindFirstChild("Torso")) or c:GetAttribute(CONFIG.EmoteAttr) then return end
            		local data = roleData()
            		if not data then return end
            		local name = c:GetAttribute(A.Trail) or LocalPlayer:GetAttribute(A.Trail)
            		local variant = c:GetAttribute(A.TrailVariant) or LocalPlayer:GetAttribute(A.TrailVariant)
            		local ok, err = atIdentity(ApplyTrail, c, name, data, variant)
            		if not ok then
            			trailFails += 1
            			Log("ApplyTrail failed: " .. tostring(err))
            		end
            	end
            
            	local infoSet = {}
            	local function wantOf(id)
            		local name = F["vc_" .. id]
            		local e = type(name) == "string" and Cat[id].byKey[name] or nil
            		if not e then return nil end
            		local variant = F["vc_" .. id .. "_variant"]
            		if type(variant) ~= "string" or not e.varSet[variant] then variant = nil end
            		return name, variant
            	end
            	local function refreshInfo()
            		local function text(attrName, varAttr)
            			local o, ov2 = ov[attrName], ov[varAttr]
            			if not o or o.value == nil then return "-" end
            			return ov2 and ov2.value and (o.value .. " (" .. ov2.value .. ")") or o.value
            		end
            		if infoSet.outfit then infoSet.outfit(text(A.Outfit, A.OutfitVariant)) end
            		if infoSet.trail then infoSet.trail(text(A.Trail, A.TrailVariant)) end
            	end
            	local function applyKind(id)
            		if not S.Enabled then return refreshInfo() end
            		local name, variant = wantOf(id)
            		local nameAttr, varAttr = id == "outfit" and A.Outfit or A.Trail, id == "outfit" and A.OutfitVariant or A.TrailVariant
            		local hadTrail = ov[A.Trail] ~= nil
            		if name then override(nameAttr, name) override(varAttr, variant) else release(nameAttr) release(varAttr) end
            		-- on apply the rig is synced when the game reports the outfit built (see watchChar)
            		if id == "outfit" and not name then task.defer(rigApply) end
            		if id == "trail" and (name or hadTrail) then trailFails = 0 applyTrailNow() end
            		refreshInfo()
            	end
            
            	local E = { name = nil, char = nil, t0 = 0 }
            	local function emoteStop()
            		local c = E.char
            		if E.name and c and c.Parent and c:GetAttribute(CONFIG.EmoteAttr) == E.name then
            			c:SetAttribute(CONFIG.EmoteAttr, nil)
            			c:SetAttribute(CONFIG.EmoteStartAttr, nil)
            		end
            		E.name, E.char = nil, nil
            		if infoSet.emote then infoSet.emote("-") end
            	end
            	local function emotePlay(name)
            		if not S.Enabled then Log("enable the module first") return end
            		local c = charOf()
            		if not (c and c.Parent and Cat.emote.byKey[name]) then return end
            		local cur = c:GetAttribute(CONFIG.EmoteAttr)
            		if cur and cur ~= E.name then Log("a game emote is playing, stop it first") return end
            		c:SetAttribute(CONFIG.EmoteStartAttr, workspace:GetServerTimeNow())
            		c:SetAttribute(CONFIG.EmoteAttr, name)
            		E.name, E.char, E.t0 = name, c, os.clock()
            		if infoSet.emote then infoSet.emote(name) end
            	end
            	local function emoteTick()
            		local name, c = E.name, E.char
            		if not name then return end
            		if not (c and c.Parent and c == charOf()) or c:GetAttribute(CONFIG.EmoteAttr) ~= name then
            			E.name, E.char = nil, nil
            			if infoSet.emote then infoSet.emote("-") end
            			return
            		end
            		local age = os.clock() - E.t0
            		if age < 0.6 then return end
            		if F.vc_emote_cancel then
            			local h = c:FindFirstChildOfClass("Humanoid")
            			if h and (h.MoveDirection.Magnitude > 0.1 or h:GetState() == Enum.HumanoidStateType.Jumping) then return emoteStop() end
            		end
            		local pv = c:FindFirstChild("EmotePuppet")
            		local rig = pv and pv.Value
            		local hum = rig and rig:FindFirstChildOfClass("Humanoid")
            		local an = hum and hum:FindFirstChildOfClass("Animator")
            		if age > 1.5 and not (an and #an:GetPlayingAnimationTracks() > 0) then emoteStop() end
            	end
            	local function selectedEmote()
            		local n = F.vc_emote
            		return type(n) == "string" and Cat.emote.byKey[n] and n or nil
            	end
            	local function toggleEmote()
            		if E.name then return emoteStop() end
            		local n = selectedEmote()
            		if n then emotePlay(n) else Log("pick an emote first") end
            	end
            
            	local SLOTS = W.Slots
            	local loadout = {}
            	local slotInfo = {}
            	local function slotKey(i) return "utg_slot" .. i end
            	for i = 1, SLOTS do Register(slotKey(i), "-") end
            	local function refreshSlots()
            		table.clear(loadout)
            		for i = 1, SLOTS do
            			local v = F[slotKey(i)]
            			if type(v) == "string" and Cat.emote.byKey[v] then loadout[i] = v end
            			if slotInfo[i] then slotInfo[i](loadout[i] and Cat.emote.byKey[loadout[i]].display or "-") end
            		end
            	end
            	local function assignSlot(i, key)
            		F[slotKey(i)] = key or "-"
            		refreshSlots()
            	end
            	if Bind then
            		for i = 1, SLOTS do
            			Bind(slotKey(i), function(v) F[slotKey(i)] = type(v) == "string" and v or "-" refreshSlots() end)
            		end
            	end
            
            	local function patchWheel()
            		if not next(loadout) then return end
            		local raw = invValue.Value
            		local ok, d = pcall(function() return HttpService:JSONDecode(raw) end)
            		if not ok or type(d) ~= "table" then d = {} end
            		if type(d.Equipped) ~= "table" then d.Equipped = {} end
            		local em = {}
            		if type(d.Equipped.Emotes) == "table" then for k, v in pairs(d.Equipped.Emotes) do em[tostring(k)] = v end end
            		for slot, key in pairs(loadout) do em[tostring(slot)] = key end
            		d.Equipped.Emotes = em
            		local patched = HttpService:JSONEncode(d)
            		local saved = {}
            		for _, a in ipairs(W.MoreAttrs) do saved[a] = LocalPlayer:GetAttribute(a) end
            		invValue.Value = patched
            		for _, a in ipairs(W.MoreAttrs) do LocalPlayer:SetAttribute(a, true) end
            		task.defer(function()
            			if invValue.Value == patched then invValue.Value = raw end
            			for a, v in pairs(saved) do LocalPlayer:SetAttribute(a, v) end
            		end)
            	end
            	local function onNamecall(self, method, ...)
            		if not (S.Enabled and F.utg_wheel) then return false end
            		if method == "Invoke" and self == evWheel then
            			pcall(patchWheel)
            			return false
            		elseif method == "InvokeServer" and self == evStart then
            			local b = ...
            			if typeof(b) == "buffer" then
            				local key = loadout[buffer.readu8(b, 0)]
            				if key then emotePlay(key) return true, nil end
            			elseif b == nil and E.name then
            				emoteStop()
            				return true, nil
            			end
            		end
            		return false
            	end
            	local function setHook(fn)
            		local box = genv.__flowedUTGHook
            		if not box then
            			if not fn then return end
            			box = { fn = nil }
            			local old
            			old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
            				local f = box.fn
            				if f and not checkcaller() then
            					local m = getnamecallmethod()
            					if m == "Invoke" or m == "InvokeServer" then
            						local ok, handled, ret = pcall(f, self, m, ...)
            						if ok and handled then return ret end
            						if setnamecallmethod then setnamecallmethod(m) end
            					end
            				end
            				return old(self, ...)
            			end))
            			genv.__flowedUTGHook = box
            		end
            		box.fn = fn
            	end
            
            	local BG, LINE, ACC = Color3.fromRGB(25, 25, 25), Color3.fromRGB(45, 45, 45), Color3.fromRGB(125, 142, 64)
            	local gui = new("ScreenGui", { Name = "FlowedUTG", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 997, IgnoreGuiInset = true })
            	if not pcall(function() gui.Parent = (gethui and gethui()) or game:GetService("CoreGui") end) or not gui.Parent then gui.Parent = LocalPlayer:WaitForChild("PlayerGui") end
            	local hud = new("Frame", { Name = "HUD", Position = UDim2.fromOffset(12, 96), Size = UDim2.fromOffset(250, 90), BackgroundColor3 = BG, BorderSizePixel = 0, Active = true, Visible = false }, gui)
            	new("UICorner", { CornerRadius = UDim.new(0, 5) }, hud) new("UIStroke", { Color = LINE }, hud)
            	new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingTop = UDim.new(0, 5), PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 5) }, hud)
            	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, hud)
            	local function hudLine(order, color)
            		return new("TextLabel", { Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, Font = Enum.Font.Code, TextSize = 13, TextColor3 = color or Color3.new(1, 1, 1), TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, LayoutOrder = order, Text = "" }, hud)
            	end
            	local hMode, hRole, hTime, hNear = hudLine(1, ACC), hudLine(2), hudLine(3), hudLine(4)
            	local hudConns = {}
            	do
            		local dragging, ds, sp = false, nil, nil
            		hudConns[#hudConns + 1] = hud.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging, ds, sp = true, i.Position, hud.Position end end)
            		hudConns[#hudConns + 1] = UIS.InputChanged:Connect(function(i) if dragging and i.UserInputType == Enum.UserInputType.MouseMovement then local d = i.Position - ds hud.Position = UDim2.new(sp.X.Scale, sp.X.Offset + d.X, sp.Y.Scale, sp.Y.Offset + d.Y) end end)
            		hudConns[#hudConns + 1] = UIS.InputEnded:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end end)
            		for _, c in ipairs(hudConns) do pcall(Track, c) end
            	end
            	local function fmtTime(t) t = math.max(0, math.floor(tonumber(t) or 0)) return ("%d:%02d"):format(t // 60, t % 60) end
            
            	local ESP = { items = {} }
            	local function espParent() return Workspace.CurrentCamera or Workspace end
            	local function espClear(p)
            		local it = ESP.items[p]
            		if it then pcall(function() it.hl:Destroy() it.bb:Destroy() end) ESP.items[p] = nil end
            	end
            	local function espClearAll() for p in pairs(ESP.items) do espClear(p) end end
            	local function espEnsure(p, char)
            		local it = ESP.items[p]
            		if it and it.char == char and it.hl.Parent and it.bb.Parent then return it end
            		espClear(p)
            		local parent = espParent()
            		local hl = new("Highlight", { Name = "WF_UTG_HL", Adornee = char, FillTransparency = 0.6, OutlineTransparency = 0, DepthMode = Enum.HighlightDepthMode.AlwaysOnTop, Enabled = false }, parent)
            		local bb = new("BillboardGui", { Name = "WF_UTG_BB", Adornee = char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart"), AlwaysOnTop = true, Size = UDim2.fromOffset(180, 34), StudsOffset = Vector3.new(0, 3.2, 0), Enabled = false }, parent)
            		local tl = new("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Enum.Font.Arial, TextSize = 13, TextStrokeTransparency = 0.35, TextWrapped = true, Text = "" }, bb)
            		it = { char = char, hl = hl, bb = bb, tl = tl }
            		ESP.items[p] = it
            		return it
            	end
            	local function espColor(p)
            		if F.utg_esp_color_mode == 0 then
            			local c = p:GetAttribute(CONFIG.RoleColorAttr)
            			if typeof(c) == "Color3" then return c end
            			return Color3.new(1, 1, 1)
            		end
            		return F.utg_esp_color
            	end
            
            	-- ESP / HUD loop. Does nothing (and touches no round/role data) while both are off.
            	-- Each feature only reads what it shows: roles for ESP only if the role label or
            	-- "skip same role" is on, nearest / mode / timer only for the HUD.
            	local fxLive = false
            	local function fxStop()
            		espClearAll()
            		hud.Visible = false
            		fxLive = false
            	end
            	local function fxStep()
            		local espOn, hudOn = F.utg_esp == true, F.utg_hud == true
            		if not (espOn or hudOn) then
            			if fxLive then fxStop() end
            			return
            		end
            		fxLive = true
            		if not espOn and next(ESP.items) then espClearAll() end
            		if hud.Visible ~= hudOn then hud.Visible = hudOn end
            
            		local myChar = charOf()
            		local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
            		local wantRole = espOn and F.utg_esp_role == true
            		local skipSame = espOn and F.utg_esp_same == true
            		local myRole = skipSame and roleName(LocalPlayer, "") or ""
            		local maxDist = F.utg_esp_max
            		local nearest, nearDist
            		for _, p in ipairs(Players:GetPlayers()) do
            			if p ~= LocalPlayer then
            				local char = p.Character
            				local root = char and char:FindFirstChild("HumanoidRootPart")
            				local hum = char and char:FindFirstChildOfClass("Humanoid")
            				local alive = root and hum and hum.Health > 0
            				local dist = (alive and myRoot) and (root.Position - myRoot.Position).Magnitude or math.huge
            				if hudOn and alive and dist < (nearDist or math.huge) then nearest, nearDist = p, dist end
            				local role
            				local show = false
            				if espOn and alive and dist <= maxDist then
            					if wantRole or skipSame then role = roleName(p, "?") end
            					show = not (skipSame and role == myRole)
            				end
            				if show then
            					local it = espEnsure(p, char)
            					local col = espColor(p)
            					it.hl.Enabled = F.utg_esp_hl == true
            					it.hl.FillColor, it.hl.OutlineColor = col, col
            					it.bb.MaxDistance = maxDist
            					local lines = {}
            					if F.utg_esp_name then lines[#lines + 1] = (p.DisplayName ~= "" and p.DisplayName) or p.Name end
            					local sub = {}
            					if wantRole then sub[#sub + 1] = role end
            					if F.utg_esp_dist and dist < math.huge then sub[#sub + 1] = ("%dm"):format(math.floor(dist + 0.5)) end
            					if #sub > 0 then lines[#lines + 1] = table.concat(sub, "  -  ") end
            					it.tl.Text = table.concat(lines, "\n")
            					it.tl.TextColor3 = col
            					it.bb.Enabled = #lines > 0
            				elseif espOn then
            					local it = ESP.items[p]
            					if it then it.hl.Enabled, it.bb.Enabled = false, false end
            				end
            			end
            		end
            		if hudOn then
            			hMode.Text = "Mode: " .. (gmValue and tostring(gmValue.Value) or "-")
            			hRole.Text = "Role: " .. roleName(LocalPlayer, "-")
            			hTime.Text = "Timer: " .. (timeValue and fmtTime(timeValue.Value) or "-")
            			hNear.Text = nearest and ("Nearest: %s  %dm  (%s)"):format(nearest.Name, math.floor(nearDist + 0.5), roleName(nearest, "?")) or "Nearest: -"
            		end
            	end
            
            	local Mv = { tbl = nil, orig = {} }
            	local ABSENT = {}
            	local MOVE_DEFS = {
            		{ "utg_fly", "EnableFlying", true },
            		{ "utg_paraglide", "EnableParagliding", true },
            		{ "utg_wallrun", "EnableWallrunning", true },
            		{ "utg_infslide", "InfiniteSlides", true },
            		{ "utg_speed_on", "RunSpeedMultiplier", "utg_speed" },
            		{ "utg_speed_on", "WalkSpeedMultiplier", "utg_speed" },
            		{ "utg_jump_on", "JumpPowerMultiplier", "utg_jump" },
            		{ "utg_grav_on", "GravityMultiplier", "utg_grav" },
            		{ "utg_range_on", "RangeMultiplier", "utg_range" },
            	}
            	local function moveRestore()
            		local t = Mv.tbl
            		if t then for k, v in pairs(Mv.orig) do if v == ABSENT then t[k] = nil else t[k] = v end end end
            		Mv.tbl, Mv.orig = nil, {}
            	end
            	local function moveStep()
            		if moveErr then return end
            		if next(Mv.orig) == nil then
            			local any = false
            			for _, d in ipairs(MOVE_DEFS) do if F[d[1]] == true then any = true break end end
            			if not any then return end
            		end
            		local t = gshared.multipliers
            		if type(t) ~= "table" then return end
            		if t ~= Mv.tbl then Mv.tbl, Mv.orig = t, {} end
            		for _, d in ipairs(MOVE_DEFS) do
            			local flag, key, val = d[1], d[2], d[3]
            			if type(val) == "string" then val = F[val] end
            			if F[flag] == true then
            				if Mv.orig[key] == nil then
            					if t[key] == nil then Mv.orig[key] = ABSENT else Mv.orig[key] = t[key] end
            				end
            				t[key] = val
            			elseif Mv.orig[key] ~= nil then
            				local o = Mv.orig[key]
            				if o == ABSENT then t[key] = nil else t[key] = o end
            				Mv.orig[key] = nil
            			end
            		end
            	end
            
            	-- Hitbox extender: resizes one part of other players locally. Polled sweep (no per-limb
            	-- signals); original Size / Transparency / CanCollide are restored on any change.
            	local HB = { tracked = {} }
            	local function hbRestore(part)
            		local o = HB.tracked[part]
            		if not o then return end
            		HB.tracked[part] = nil
            		if part.Parent then
            			part.Size, part.Transparency, part.CanCollide = o.size, o.transp, o.collide
            		end
            	end
            	local function hbRestoreAll()
            		for part in pairs(table.clone(HB.tracked)) do hbRestore(part) end
            	end
            	local function hbStep()
            		if not (S.Enabled and F.utg_hb == true) then
            			if next(HB.tracked) then hbRestoreAll() end
            			return
            		end
            		local partName = F.utg_hb_part
            		if type(partName) ~= "string" or partName == "" then partName = CONFIG.Hitbox.Parts[1] end
            		local size = Vector3.one * (tonumber(F.utg_hb_size) or 10)
            		local transp = tonumber(F.utg_hb_transp) or 1
            		local skipRole = F.utg_hb_team == true and roleName(LocalPlayer, "") or nil
            		local ffCheck = F.utg_hb_ff == true
            		local want = {}
            		for _, p in ipairs(Players:GetPlayers()) do
            			if p ~= LocalPlayer then
            				local char = p.Character
            				local hum = char and char:FindFirstChildOfClass("Humanoid")
            				local part = hum and hum.Health > 0 and char:FindFirstChild(partName) or nil
            				if part and part:IsA("BasePart")
            					and not (ffCheck and char:FindFirstChildOfClass("ForceField"))
            					and not (skipRole and roleName(p, "?") == skipRole) then
            					want[part] = true
            					local o = HB.tracked[part]
            					if not o then
            						o = { size = part.Size, transp = part.Transparency, collide = part.CanCollide }
            						HB.tracked[part] = o
            					end
            					if part.Size ~= size then part.Size = size end
            					if part.Transparency ~= transp then part.Transparency = transp end
            					if part.CanCollide then part.CanCollide = false end
            				end
            			end
            		end
            		for part in pairs(HB.tracked) do
            			if not want[part] then hbRestore(part) end
            		end
            	end
            
            	-- CFrame speed (frame-rate independent: speed/10 studs per 1/60 s along MoveDirection)
            	local CS = { char = nil, hum = nil, root = nil }
            	local function csStep(dt)
            		if F.utg_cfs ~= true then return end
            		local c = LocalPlayer.Character
            		if c ~= CS.char or not (CS.hum and CS.root) then
            			CS.char = c
            			CS.hum = c and c:FindFirstChildOfClass("Humanoid")
            			CS.root = c and c:FindFirstChild("HumanoidRootPart")
            		end
            		local hum, root = CS.hum, CS.root
            		if not (hum and root and root.Parent and hum.Health > 0) then return end
            		if c:GetAttribute(CONFIG.RagdollAttr) then return end
            		local dir = hum.MoveDirection
            		if dir.Magnitude > 0 then
            			root.CFrame += dir * ((tonumber(F.utg_cfs_speed) or 1) / 10) * math.min(dt * 60, 3)
            		end
            	end
            
            	-- Aspect ratio: vertical camera stretch applied right after the camera script
            	local function arStep()
            		if F.utg_ar ~= true then return end
            		local cam = Workspace.CurrentCamera
            		if not cam then return end
            		local y = math.clamp(tonumber(F.utg_ar_val) or 1, 0.1, 1)
            		cam.CFrame = cam.CFrame * CFrame.new(0, 0, 0, 1, 0, 0, 0, y, 0, 0, 0, 1)
            	end
            	local function arBind(on)
            		pcall(RunService.UnbindFromRenderStep, RunService, CONFIG.AspectBindName)
            		if on then
            			RunService:BindToRenderStep(CONFIG.AspectBindName, Enum.RenderPriority.Camera.Value + CONFIG.AspectPriorityOffset, arStep)
            		end
            	end
            
            	local charConns, ownConns = {}, {}
            	local function own(c) ownConns[#ownConns + 1] = c return c end
            	local function watchChar(c)
            		for _, cn in ipairs(charConns) do pcall(function() cn:Disconnect() end) end
            		table.clear(charConns)
            		if not c then return end
            		for _, attr in pairs(A) do
            			charConns[#charConns + 1] = c:GetAttributeChangedSignal(attr):Connect(safe(function() onWrite(attr, c) end))
            		end
            		for _, attr in ipairs(CONFIG.OutfitBuiltAttrs) do
            			charConns[#charConns + 1] = c:GetAttributeChangedSignal(attr):Connect(safe(function() task.defer(rigApply) end))
            		end
            	end
            	for _, attr in pairs(A) do
            		own(connect(LocalPlayer:GetAttributeChangedSignal(attr), function() onWrite(attr, LocalPlayer) end))
            	end
            	watchChar(charOf())
            	own(connect(LocalPlayer.CharacterAdded, function(c)
            		watchChar(c)
            		E.name, E.char = nil, nil
            		if not S.Enabled then return end
            		c:WaitForChild("Torso", 10)
            		task.wait(0.6)
            		if not S.Enabled or charOf() ~= c then return end
            		for attr, o in pairs(ov) do o.c, o.char = c:GetAttribute(attr), c pushAttr(attr) end
            		trailFails = 0
            		if ov[A.Trail] then applyTrailNow() end
            		rigApply()
            	end))
            	own(connect(Players.PlayerRemoving, function(p) espClear(p) end))
            	own(connect(LocalPlayer.Idled, function()
            		if not (S.Enabled and F.utg_afk) then return end
            		local ok, vu = pcall(function() return game:GetService("VirtualUser") end)
            		if ok and vu then pcall(function() vu:CaptureController() vu:ClickButton2(Vector2.new()) end) end
            	end))
            	local accTrail, accEmote, accFx, accHb = 0, 0, 0, 0
            	own(connect(RunService.Heartbeat, function(dt)
            		if not S.Enabled then return end
            		accEmote += dt accTrail += dt accFx += dt accHb += dt
            		if accEmote >= 0.1 then accEmote = 0 emoteTick() end
            		if accFx >= 0.1 then accFx = 0 fxStep() end
            		if accHb >= CONFIG.Hitbox.Interval then accHb = 0 hbStep() end
            		moveStep()
            		if accTrail >= 0.5 then
            			accTrail = 0
            			rigVerify()
            			local o, c = ov[A.Trail], charOf()
            			if o and trailFails < 3 and c and c:FindFirstChild("Torso") and not c:GetAttribute(CONFIG.EmoteAttr) and c:GetAttribute(CONFIG.TrailLastAttr) ~= o.value then
            				applyTrailNow()
            			end
            		end
            	end))
            	own(connect(RunService.RenderStepped, function(dt)
            		if S.Enabled then csStep(dt) end
            	end))
            	local function keyMatches(input, s)
            		if type(s) ~= "string" or s == "" then return false end
            		local kind, name = s:match("^(%w+):(%w+)$")
            		if kind == "KeyCode" then return input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode.Name == name end
            		if kind == "UserInputType" then return input.UserInputType.Name == name end
            		return false
            	end
            	own(connect(UIS.InputBegan, function(input, processed)
            		if processed or UIS:GetFocusedTextBox() then return end
            		if keyMatches(input, F.vc_emote_key) then toggleEmote() end
            	end))
            
            	local pickers = {}
            	local function picker(sec, id, label, withVariants)
            		local obj = { id = id }
            		local cat = Cat[id]
            		local search = sec:TextBox("Search " .. label:lower() .. "...")
            		local count = sec:Label("")
            		local function onPick()
            			if obj.vdd then obj.syncVariants() end
            			if id == "emote" then return end
            			applyKind(id)
            		end
            		obj.dd = sec:Dropdown(label, "vc_" .. id, { "-" }, { byName = true, default = "-", onSelect = onPick })
            		if withVariants then
            			obj.vdd = sec:Dropdown("Variant", "vc_" .. id .. "_variant", { "-" }, { byName = true, default = "-", onSelect = function() applyKind(id) end })
            		end
            		function obj.fill()
            			local options, total = filter(cat, trim(search.Text):lower())
            			count.Text = ("Showing %d of %d"):format(#options - 1, total)
            			obj.dd:SetOptions(options)
            		end
            		function obj.syncVariants()
            			if not obj.vdd then return end
            			local e = cat.byKey[F["vc_" .. id]]
            			local opts = { "-" }
            			if e then for _, v in ipairs(e.variants) do opts[#opts + 1] = v end end
            			obj.vdd:SetOptions(opts)
            			if not (e and e.varSet[F["vc_" .. id .. "_variant"]]) then obj.vdd:Set("-") end
            		end
            		function obj.choose(key)
            			obj.dd:Set(key)
            			onPick()
            		end
            		local token = 0
            		own(connect(search:GetPropertyChangedSignal("Text"), function()
            			token += 1
            			local my = token
            			task.delay(0.15, safe(function() if my == token then obj.fill() end end))
            		end))
            		function obj.random()
            			local e = cat.list[math.random(#cat.list)]
            			if e then obj.choose(e.key) end
            		end
            		pickers[id] = obj
            		return obj
            	end
            
            	Panel:Label("Client-side only: other players do not see it. Turn the module on, then pick.")
            	local outfitSec = VisualsPanel:CollapsingHeader("Outfit", true)
            	local outfit = picker(outfitSec, "outfit", "Outfit", true)
            	outfitSec:Toggle("Match body (rig)", "vc_rig", nil, true)
            	outfitSec:Button("Random outfit", function() outfit.random() end)
            	outfitSec:Button("Reset outfit", function() outfit.choose("-") end)
            
            	local trailSec = VisualsPanel:CollapsingHeader("Trail", true)
            	local trail = picker(trailSec, "trail", "Trail", true)
            	trailSec:Button("Random trail", function() trail.random() end)
            	trailSec:Button("Reset trail", function() trail.choose("-") end)
            
            	Panel:Label("Player ESP")
            	local espSec = Panel
            	espSec:Toggle("Enable ESP", "utg_esp", nil, false)
            	espSec:Toggle("Highlight", "utg_esp_hl", nil, true)
            	espSec:Toggle("Name", "utg_esp_name", nil, true)
            	espSec:Toggle("Role", "utg_esp_role", nil, true)
            	espSec:Toggle("Distance", "utg_esp_dist", nil, true)
            	espSec:Toggle("Skip players with my role", "utg_esp_same", nil, false)
            	espSec:Slider("Max distance", "utg_esp_max", 50, 2000, 0, 600)
            	espSec:Dropdown("Color", "utg_esp_color_mode", { "Role color", "Fixed" }, { default = 0 })
            	espSec:Color("Fixed color", "utg_esp_color", Color3.fromRGB(125, 142, 64))
            
            	MiscPanel:Label("Misc")
            	local miscSec = MiscPanel
            	miscSec:Toggle("Info HUD (mode / role / timer / nearest)", "utg_hud", nil, true)
            	miscSec:Toggle("Anti-AFK", "utg_afk", nil, true)
            
            	local arSec = MiscPanel:CollapsingHeader("Aspect ratio", true)
            	arSec:Label("Vertical camera stretch. Lower value = wider picture.")
            	arSec:Toggle("Enable", "utg_ar", nil, false)
            	arSec:Slider("Stretch", "utg_ar_val", 0.3, 1, 2, 0.75)
            
            	local hbSec = PlayerPanel:CollapsingHeader("Hitbox Extender", true)
            	hbSec:Label("Local resize of other players' parts. Server-side hit registration is not verified.")
            	hbSec:Toggle("Enable", "utg_hb", nil, false)
            	hbSec:Dropdown("Target part", "utg_hb_part", table.clone(CONFIG.Hitbox.Parts), { byName = true, default = CONFIG.Hitbox.Parts[1] })
            	hbSec:Slider("Size", "utg_hb_size", 2, 50, 1, 10)
            	hbSec:Slider("Transparency", "utg_hb_transp", 0, 1, 1, 1)
            	hbSec:Toggle("Skip players with my role", "utg_hb_team", nil, true)
            	hbSec:Toggle("Skip players with ForceField", "utg_hb_ff", nil, true)
            
            	local emoteSec = VisualsPanelR:CollapsingHeader("Emote", true)
            	local emote = picker(emoteSec, "emote", "Emote", false)
            	emoteSec:Button("Play / stop emote", toggleEmote)
            	emoteSec:Keybind("Emote key", "vc_emote_key")
            	emoteSec:Toggle("Stop on move / jump", "vc_emote_cancel", nil, true)
            	emoteSec:Button("Random emote", function() emote.random() end)
            
            	local wheelSec = VisualsPanelR:CollapsingHeader("Emote wheel (G)", true)
            	if wheelErr then
            		wheelSec:Label("Wheel loadout unavailable: " .. wheelErr)
            	else
            		wheelSec:Label("Pick an emote above, choose a slot, press Assign. Then open the game's wheel as usual.")
            	end
            	wheelSec:Toggle("Custom wheel loadout", "utg_wheel", nil, true)
            	local slotNames = {}
            	for i = 1, SLOTS do slotNames[i] = "Slot " .. i end
            	wheelSec:Dropdown("Slot", "utg_slot_sel", slotNames, { default = 0 })
            	wheelSec:Button("Assign picked emote to slot", function()
            		local n = selectedEmote()
            		if n then assignSlot((F.utg_slot_sel or 0) + 1, n) else Log("pick an emote first") end
            	end)
            	wheelSec:Button("Clear slot", function() assignSlot((F.utg_slot_sel or 0) + 1, nil) end)
            	wheelSec:Button("Fill empty slots randomly", function()
            		for i = 1, SLOTS do
            			if not loadout[i] then local e = Cat.emote.list[math.random(#Cat.emote.list)] if e then F[slotKey(i)] = e.key end end
            		end
            		refreshSlots()
            	end)
            	wheelSec:Button("Clear all slots", function() for i = 1, SLOTS do F[slotKey(i)] = "-" end refreshSlots() end)
            	wheelSec:Button("Open wheel", function() if evOpen then evOpen:Fire() end end)
            	for i = 1, SLOTS do slotInfo[i] = wheelSec:Info("Slot " .. i .. " :", "-") end
            
            	MiscPanelR:Label("Active")
            	local infoSec = MiscPanelR
            	infoSet.outfit = infoSec:Info("Outfit :", "-")
            	infoSet.trail = infoSec:Info("Trail :", "-")
            	infoSet.emote = infoSec:Info("Emote :", "-")
            
            	PlayerPanelR:Label("Movement (client tuning)")
            	local moveSec = PlayerPanelR
            	moveSec:Label(moveErr and ("Unavailable: " .. moveErr) or "Writes the game's own movement flags. Server-side checks are not verified.")
            	moveSec:Toggle("Flying (double-tap jump)", "utg_fly", nil, false)
            	moveSec:Toggle("Paraglide", "utg_paraglide", nil, false)
            	moveSec:Toggle("Wallrun", "utg_wallrun", nil, false)
            	moveSec:Toggle("Infinite slides", "utg_infslide", nil, false)
            	moveSec:Toggle("Speed multiplier", "utg_speed_on", nil, false)
            	moveSec:Slider("Speed x", "utg_speed", 0.5, 3, 2, 1.25)
            	moveSec:Toggle("Jump multiplier", "utg_jump_on", nil, false)
            	moveSec:Slider("Jump x", "utg_jump", 0.5, 3, 2, 1.5)
            	moveSec:Toggle("Gravity multiplier", "utg_grav_on", nil, false)
            	moveSec:Slider("Gravity x", "utg_grav", 0.1, 1.5, 2, 0.6)
            	moveSec:Toggle("Tag range multiplier", "utg_range_on", nil, false)
            	moveSec:Slider("Tag range x", "utg_range", 1, 2.5, 2, 1.5)
            	moveSec:Toggle("CFrame speed", "utg_cfs", nil, false)
            	moveSec:Slider("CFrame speed x", "utg_cfs_speed", 0.1, 10, 1, 1)
            
            	VisualsPanelR:Button("Reset all (outfit / trail / emote)", function()
            		emoteStop()
            		outfit.choose("-")
            		trail.choose("-")
            	end)
            
            	for _, p in pairs(pickers) do p.fill() p.syncVariants() end
            	refreshSlots()
            
            	local function setEnabled(on)
            		on = on == true
            		if on == S.Enabled then return end
            		if on then
            			S.Enabled = true
            			applyKind("outfit")
            			applyKind("trail")
            			arBind(true)
            			if not wheelErr then
            				local ok, err = pcall(setHook, onNamecall)
            				if not ok then wheelErr = "hook failed: " .. tostring(err) Log("wheel hook failed: " .. tostring(err)) end
            			end
            		else
            			if genv.__flowedUTGHook then genv.__flowedUTGHook.fn = nil end
            			arBind(false)
            			hbRestoreAll()
            			rigRestore()
            			emoteStop()
            			fxStop()
            			moveRestore()
            			local hadTrail = ov[A.Trail] ~= nil
            			for attr in pairs(table.clone(ov)) do release(attr) end
            			S.Enabled = false
            			trailFails = 0
            			if hadTrail then applyTrailNow() end
            			refreshInfo()
            		end
            		Log(on and "enabled" or "disabled")
            	end
            
            	return {
            		setEnabled = setEnabled,
            		destroy = function()
            			setEnabled(false)
            			for _, c in ipairs(ownConns) do pcall(function() c:Disconnect() end) end
            			table.clear(ownConns)
            			watchChar(nil)
            			pcall(function() gui:Destroy() end)
            		end,
            	}
            end
        ]==],
    },

    [116800853527473] = {
        Name = "Kat Infection",
        TabName = "Combat",
        Version = "1.0.0",
        Source = [==[
            return function(ctx)
            	local Players = ctx.Players or game:GetService("Players")
            	local RunService = ctx.RunService or game:GetService("RunService")
            	local UIS = ctx.UserInputService or game:GetService("UserInputService")
            	local RS = game:GetService("ReplicatedStorage")
            	local Workspace = game:GetService("Workspace")
            	local Lighting = game:GetService("Lighting")
            	local LocalPlayer = ctx.LocalPlayer or Players.LocalPlayer
            	local Panel = assert(ctx.Panel, "flowed.cats Panel is required")
            	local PanelR = ctx.Right or Panel
            	local VisualsTab = assert(ctx.AddTab and ctx.AddTab("Visuals"), "Kat Infection: Visuals tab is required")
            	local MovementTab = assert(ctx.AddTab and ctx.AddTab("Movement"), "Kat Infection: Movement tab is required")
            	local WorldTab = assert(ctx.AddTab and ctx.AddTab("World"), "Kat Infection: World tab is required")
            	local VisualsL, VisualsR = VisualsTab.Left, VisualsTab.Right
            	local MoveL, MoveR = MovementTab.Left, MovementTab.Right
            	local WorldL, WorldR = WorldTab.Left, WorldTab.Right
            	local F = assert(ctx.Flags, "flowed.cats Flags are required")
            	local Track = ctx.Track or function(c) return c end
            	local connect = ctx.Connect or function(sig, fn) return Track(sig:Connect(fn)) end
            	local safe = ctx.Safe or function(fn) return fn end
            	local Log = ctx.Log or print

            	-- =================================================================================
            	-- startup validation
            	-- =================================================================================
            	local Remotes = RS:FindFirstChild("Remotes")
            	local PlayerRemotes = Remotes and Remotes:FindFirstChild("Player")
            	local Modules = RS:FindFirstChild("Modules")
            	local GlobalsMod = Modules and Modules:FindFirstChild("Globals")
            	local ValueMod = Modules and Modules:FindFirstChild("ValueModule")
            	local Map = Workspace:FindFirstChild("Map")
            	local LiveFolder = Map and Map:FindFirstChild("Live")
            	local ZonesFolder = Map and Map:FindFirstChild("Zones")
            	local InterFolder = Map and Map:FindFirstChild("Interactable")
            	local ObjectsFolder = Map and Map:FindFirstChild("Objects")

            	local problems = {}
            	if not PlayerRemotes then problems[#problems + 1] = "missing ReplicatedStorage.Remotes.Player" end
            	if not GlobalsMod then problems[#problems + 1] = "missing ReplicatedStorage.Modules.Globals" end
            	if not LiveFolder then problems[#problems + 1] = "missing Workspace.Map.Live" end
            	if not InterFolder then problems[#problems + 1] = "missing Workspace.Map.Interactable" end
            	if #problems > 0 then error("Kat Infection module: build mismatch -> " .. table.concat(problems, "; "), 0) end

            	local Globals = require(GlobalsMod)
            	local ValueModule = ValueMod and require(ValueMod) or nil
            	local FishMinigame = PlayerRemotes:FindFirstChild("Fishing") and PlayerRemotes.Fishing:FindFirstChild("Minigame")
            	local GrabUI = PlayerRemotes:FindFirstChild("GrabUI")
            	local EscapeIncrement = PlayerRemotes:FindFirstChild("EscapeIncrement")
            	local FinisherRemote = PlayerRemotes:FindFirstChild("Finisher")
            	local RagdollRemote = PlayerRemotes:FindFirstChild("Ragdoll")

            	-- =================================================================================
            	-- animation sets for Auto Parry
            	-- =================================================================================
            	local function normAnimId(id)
            		if type(id) ~= "string" then return "" end
            		return id:match("%d+") or id
            	end
            	local ATTACK_ANIMS = {
            		["90875559819622"] = true, -- Fists Hit1
            		["92418632922062"] = true, -- Fists Hit2
            		["99719065949298"] = true, -- Dropkick
            	}
            	local IGNORE_ANIMS = {
            		["113593210050204"] = true, -- Infected
            		["137110526828056"] = true, -- Sprint
            		["130437184507086"] = true, -- SprintOther
            		["116780078187730"] = true, -- Crouch
            		["73343502738507"]  = true, -- Slide
            		["106433099770991"] = true, -- SlideStart
            		["119799278827019"] = true, -- Parry / Parry_Machete
            		["90733631389121"]  = true, -- Parry_Saw76
            		["119577936904666"] = true, -- Stunned
            		["83298053860705"]  = true, -- BuildSandCastle
            		["81501982033890"]  = true, -- Fists Idle
            		["180435571"] = true, ["180435792"] = true, ["180426354"] = true,
            		["125750702"] = true, ["180436334"] = true, ["182393478"] = true,
            		["180436148"] = true, ["178130996"] = true,
            	}
            	pcall(function()
            		local emFolder = Modules.SIModule.Emote.Emotes
            		for _, m in ipairs(emFolder:GetChildren()) do
            			local ok, d = pcall(require, m)
            			if ok and type(d) == "table" and type(d.AnimationId) == "string" then
            				IGNORE_ANIMS[normAnimId(d.AnimationId)] = true
            			end
            		end
            	end)

            	local WEAPON_ORDER = {
            		"Saw-76", "Axe", "Chainsaw", "Pipe", "Combat Knife", "Sledgehammer",
            		"Machete", "Shovel", "Knife", "Wooden Bat", "Water Trident", "Grab", "Fists",
            	}

            	-- =================================================================================
            	-- state + helpers
            	-- =================================================================================
            	local running = false
            	local destroyed = false
            	local ownConns = {}
            	local function own(c) ownConns[#ownConns + 1] = c return c end

            	local function getChar() return LocalPlayer.Character end
            	local function getRoot(c) c = c or getChar() return c and c:FindFirstChild("HumanoidRootPart") end
            	local function getHum(c) c = c or getChar() return c and c:FindFirstChildOfClass("Humanoid") end
            	local function getValues(c) c = c or getChar() return c and c:FindFirstChild("Values") end
            	local function isInfectedChar(c)
            		local v = getValues(c)
            		local b = v and v:FindFirstChild("isInfected")
            		if b then return b.Value == true end
            		local p = Players:GetPlayerFromCharacter(c)
            		return p and p.Team and p.Team.Name == "Infected" or false
            	end
            	local function inSafezoneChar(c)
            		local v = getValues(c)
            		local b = v and v:FindFirstChild("inSafezone")
            		return b and b.Value == true or false
            	end
            	local function hasForcefield(c)
            		local v = getValues(c)
            		return v and v:FindFirstChild("Forcefield") ~= nil or false
            	end
            	local function infectPct(c)
            		local v = getValues(c)
            		local n = v and v:FindFirstChild("infect")
            		return n and tonumber(n.Value) or 0
            	end

            	local function getBestTarget(maxDist)
            		local myChar = getChar()
            		local myRoot = getRoot(myChar)
            		if not (myChar and myRoot) then return nil end
            		local myInf = isInfectedChar(myChar)
            		local mySz = inSafezoneChar(myChar)
            		local cam = Workspace.CurrentCamera
            		local vpCenter = cam and (cam.ViewportSize * 0.5) or Vector2.new()
            		local mode = F.ki_target_mode or 0

            		local bestChar, bestRoot, bestScore = nil, nil, math.huge
            		for _, p in ipairs(Players:GetPlayers()) do
            			if p ~= LocalPlayer then
            				local c = p.Character
            				local r = getRoot(c)
            				local h = getHum(c)
            				if c and c.Parent and r and h and h.Health > 0 and isInfectedChar(c) ~= myInf then
            					if (not F.ki_safezone_check or inSafezoneChar(c) == mySz) and (not F.ki_ignore_ff or not hasForcefield(c)) then
            						local dist = (r.Position - myRoot.Position).Magnitude
            						if dist <= maxDist then
            							local score = dist
            							if mode == 1 then
            								score = myInf and (100 - infectPct(c)) or h.Health
            								score = score * 1000 + dist
            							elseif mode == 2 and cam then
            								local sp, vis = cam:WorldToViewportPoint(r.Position)
            								score = vis and (Vector2.new(sp.X, sp.Y) - vpCenter).Magnitude or (1e6 + dist)
            							end
            							if score < bestScore then
            								bestChar, bestRoot, bestScore = c, r, score
            							end
            						end
            					end
            				end
            			end
            		end
            		return bestChar, bestRoot, bestScore
            	end

            	local function tpTo(cf)
            		local c = getChar()
            		local r = getRoot(c)
            		if not (c and r) then return end
            		local mb = c:FindFirstChild("MapBoundsController")
            		local was = mb and mb.Disabled
            		if mb and mb:IsA("LocalScript") then mb.Disabled = true end
            		r.AssemblyLinearVelocity = Vector3.zero
            		r.CFrame = cf
            		if mb and mb:IsA("LocalScript") and not F.ki_nobounds then
            			task.delay(0.35, function()
            				if mb.Parent and not F.ki_nobounds then mb.Disabled = was end
            			end)
            		end
            	end

            	-- =================================================================================
            	-- getclientcframe hook (Silent Hitbox Redirect + No Ping Stun)
            	-- =================================================================================
            	local origClientCF = {} -- RemoteFunction -> original callback
            	local activeHookFn = {} -- RemoteFunction -> our wrapper
            	local function makeClientCFHook(rf, char)
            		return function(part, ping)
            			if running and F.ki_hitbox and char == getChar() then
            				local _, tRoot = getBestTarget(F.ki_hitbox_range or 30)
            				if tRoot then
            					if not F.ki_no_ping_stun and ping and ping * 2 <= 10 and ValueModule then
            						pcall(ValueModule.create, char, "Stun", ping * 2)
            					end
            					return { tRoot.CFrame, Vector3.zero }
            				end
            			end
            			if running and F.ki_no_ping_stun and char == getChar() then
            				if typeof(part) == "Instance" and part:IsA("BasePart") then
            					return { part.CFrame, part.CFrame.LookVector }
            				end
            			end
            			local orig = origClientCF[rf]
            			if type(orig) == "function" then
            				return orig(part, ping)
            			end
            			if ping and ping * 2 <= 10 and ValueModule and char and char.Parent then
            				pcall(ValueModule.create, char, "Stun", ping * 2)
            			end
            			if typeof(part) == "Instance" and part:IsA("BasePart") then
            				return { part.CFrame, part.CFrame.LookVector }
            			end
            			return nil
            		end
            	end
            	local function ensureClientCFHook(char)
            		if not char then return end
            		local rem = char:FindFirstChild("Remotes")
            		local rf = rem and rem:FindFirstChild("getclientcframe")
            		if not (rf and rf:IsA("RemoteFunction")) then return end
            		local our = activeHookFn[rf]
            		local cur = getcallbackvalue and getcallbackvalue(rf, "OnClientInvoke") or nil
            		if our and cur == our then return end
            		if cur and cur ~= our then
            			origClientCF[rf] = cur
            		end
            		our = makeClientCFHook(rf, char)
            		activeHookFn[rf] = our
            		rf.OnClientInvoke = our
            	end
            	local function restoreClientCFHooks()
            		for rf, our in pairs(activeHookFn) do
            			if rf.Parent then
            				local cur = getcallbackvalue and getcallbackvalue(rf, "OnClientInvoke") or nil
            				if cur == our then
            					local orig = origClientCF[rf]
            					if type(orig) == "function" then
            						rf.OnClientInvoke = orig
            					else
            						rf.OnClientInvoke = function(part, ping)
            							local c = rf.Parent and rf.Parent.Parent
            							if ping and ping * 2 <= 10 and ValueModule and c then
            								pcall(ValueModule.create, c, "Stun", ping * 2)
            							end
            							return { part.CFrame, part.CFrame.LookVector }
            						end
            					end
            				end
            			end
            		end
            		table.clear(activeHookFn)
            		table.clear(origClientCF)
            	end

            	-- =================================================================================
            	-- Fishing Minigame hook
            	-- =================================================================================
            	local origFishCb, ourFishCb = nil, nil
            	local function ensureFishHook()
            		if not (FishMinigame and FishMinigame:IsA("RemoteFunction")) then return end
            		local cur = getcallbackvalue and getcallbackvalue(FishMinigame, "OnClientInvoke") or nil
            		if ourFishCb and cur == ourFishCb then return end
            		if cur and cur ~= ourFishCb then origFishCb = cur end
            		ourFishCb = function(...)
            			if running and F.ki_autofish then
            				task.wait(0.6)
            				local c = getChar()
            				local rod = c and c:FindFirstChild("Fishing Rod")
            				local re = rod and rod:FindFirstChild("Remotes") and rod.Remotes:FindFirstChild("ThrowEndClient")
            				if re then pcall(function() re:Fire(true) end) end
            				return true
            			end
            			if type(origFishCb) == "function" then
            				return origFishCb(...)
            			end
            			return false
            		end
            		FishMinigame.OnClientInvoke = ourFishCb
            	end
            	local function restoreFishHook()
            		if FishMinigame and FishMinigame.Parent and ourFishCb then
            			local cur = getcallbackvalue and getcallbackvalue(FishMinigame, "OnClientInvoke") or nil
            			if cur == ourFishCb and type(origFishCb) == "function" then
            				FishMinigame.OnClientInvoke = origFishCb
            			end
            		end
            		ourFishCb = nil
            	end

            	-- =================================================================================
            	-- Globals & Lighting & Script restoration
            	-- =================================================================================
            	local GlobalOrig = {}
            	local GLOBAL_KEYS = { "WalkSpeed", "SprintSpeed", "SlideCooldown", "SlideForce" }
            	pcall(function()
            		local cur = Globals.list(false, LocalPlayer)
            		for _, k in ipairs(GLOBAL_KEYS) do
            			if cur[k] ~= nil then GlobalOrig[k] = cur[k] end
            		end
            	end)
            	local function setGlobal(k, v)
            		if GlobalOrig[k] == nil then
            			local ok, cur = pcall(Globals.get, k, false, LocalPlayer)
            			if ok and cur ~= nil then GlobalOrig[k] = cur end
            		end
            		pcall(Globals.set, k, v, false, LocalPlayer)
            	end
            	local function restoreGlobal(k)
            		if GlobalOrig[k] ~= nil then
            			pcall(Globals.set, k, GlobalOrig[k], false, LocalPlayer)
            		end
            	end
            	local function syncGlobals()
            		if not running then return end
            		if F.ki_ws_on then setGlobal("WalkSpeed", F.ki_ws or 18) else restoreGlobal("WalkSpeed") end
            		if F.ki_ss_on then setGlobal("SprintSpeed", F.ki_ss or 32) else restoreGlobal("SprintSpeed") end
            		if F.ki_noslidecd then setGlobal("SlideCooldown", 0) else restoreGlobal("SlideCooldown") end
            		if F.ki_sf_on then setGlobal("SlideForce", F.ki_sf or 110) else restoreGlobal("SlideForce") end
            	end

            	local LightOrig = {
            		Brightness = Lighting.Brightness,
            		GlobalShadows = Lighting.GlobalShadows,
            		FogEnd = Lighting.FogEnd,
            		Ambient = Lighting.Ambient,
            		OutdoorAmbient = Lighting.OutdoorAmbient,
            	}
            	local function applyFullbright(on)
            		local ps = LocalPlayer:FindFirstChild("PlayerScripts")
            		local nt = ps and ps:FindFirstChild("Scripts") and ps.Scripts:FindFirstChild("NaturalTime")
            		local custom = nt and nt:FindFirstChild("Custom")
            		if on then
            			if custom then custom.Value = 12 end
            			Lighting.Brightness = 2
            			Lighting.GlobalShadows = false
            			Lighting.FogEnd = 100000
            			Lighting.Ambient = Color3.new(1, 1, 1)
            			Lighting.OutdoorAmbient = Color3.new(1, 1, 1)
            		else
            			if custom then custom.Value = -1 end
            			for k, v in pairs(LightOrig) do pcall(function() Lighting[k] = v end) end
            		end
            	end

            	local function setBoundsDisabled(off)
            		local c = getChar()
            		local mb = c and c:FindFirstChild("MapBoundsController")
            		if mb and mb:IsA("LocalScript") then mb.Disabled = off end
            		local ps = LocalPlayer:FindFirstChild("PlayerScripts")
            		local pmb = ps and ps:FindFirstChild("MapBoundsController")
            		if pmb and pmb:IsA("LocalScript") then pmb.Disabled = off end
            	end
            	local function setShakeDisabled(off)
            		local ps = LocalPlayer:FindFirstChild("PlayerScripts")
            		local cr = ps and ps:FindFirstChild("ClientReciver")
            		if cr and cr:IsA("LocalScript") then cr.Disabled = off end
            	end
            	local function restoreForcefields()
            		local ff = ObjectsFolder and ObjectsFolder:FindFirstChild("Forcefields")
            		if not ff then return end
            		for _, p in ipairs(ff:GetChildren()) do
            			if p:IsA("BasePart") then p.CanTouch = true end
            		end
            	end

            	local savedCam
            	local function restoreCamera()
            		if savedCam then
            			pcall(function()
            				LocalPlayer.CameraMode = savedCam[1]
            				LocalPlayer.CameraMaxZoomDistance = savedCam[2]
            			end)
            			savedCam = nil
            		end
            	end

            	-- =================================================================================
            	-- ESP (Players + World)
            	-- =================================================================================
            	local PlayerESP, WorldESP = {}, {}
            	local function espParent() return Workspace.CurrentCamera or Workspace end
            	local function clearEspItem(tbl, key)
            		local it = tbl[key]
            		if it then
            			pcall(function()
            				if it.hl then it.hl:Destroy() end
            				if it.bb then it.bb:Destroy() end
            			end)
            			tbl[key] = nil
            		end
            	end
            	local function clearAllEsp()
            		for k in pairs(PlayerESP) do clearEspItem(PlayerESP, k) end
            		for k in pairs(WorldESP) do clearEspItem(WorldESP, k) end
            	end
            	local function ensurePlayerEsp(p, char)
            		local it = PlayerESP[p]
            		if it and it.char == char and it.hl.Parent and it.bb.Parent then return it end
            		clearEspItem(PlayerESP, p)
            		local par = espParent()
            		local hl = Instance.new("Highlight")
            		hl.Name = "WF_KI_HL"
            		hl.Adornee = char
            		hl.FillTransparency = 0.6
            		hl.OutlineTransparency = 0
            		hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            		hl.Enabled = false
            		hl.Parent = par
            		local bb = Instance.new("BillboardGui")
            		bb.Name = "WF_KI_BB"
            		bb.Adornee = char:FindFirstChild("Head") or getRoot(char)
            		bb.AlwaysOnTop = true
            		bb.Size = UDim2.fromOffset(200, 38)
            		bb.StudsOffset = Vector3.new(0, 3.2, 0)
            		bb.Enabled = false
            		bb.Parent = par
            		local tl = Instance.new("TextLabel")
            		tl.Size = UDim2.fromScale(1, 1)
            		tl.BackgroundTransparency = 1
            		tl.Font = Enum.Font.Arial
            		tl.TextSize = 13
            		tl.TextStrokeTransparency = 0.35
            		tl.TextWrapped = true
            		tl.Text = ""
            		tl.Parent = bb
            		it = { char = char, hl = hl, bb = bb, tl = tl }
            		PlayerESP[p] = it
            		return it
            	end
            	local function ensureWorldEsp(inst, labelText)
            		local it = WorldESP[inst]
            		if it and it.hl.Parent and it.bb.Parent then
            			it.tl.Text = labelText
            			return it
            		end
            		clearEspItem(WorldESP, inst)
            		local ad = inst:IsA("BasePart") and inst or inst:FindFirstChildWhichIsA("BasePart", true)
            		if not ad then return nil end
            		local par = espParent()
            		local hl = Instance.new("Highlight")
            		hl.Name = "WF_KI_WHL"
            		hl.Adornee = inst
            		hl.FillTransparency = 0.6
            		hl.OutlineTransparency = 0
            		hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            		hl.Parent = par
            		local bb = Instance.new("BillboardGui")
            		bb.Name = "WF_KI_WBB"
            		bb.Adornee = ad
            		bb.AlwaysOnTop = true
            		bb.Size = UDim2.fromOffset(180, 24)
            		bb.StudsOffset = Vector3.new(0, 2.6, 0)
            		bb.Parent = par
            		local tl = Instance.new("TextLabel")
            		tl.Size = UDim2.fromScale(1, 1)
            		tl.BackgroundTransparency = 1
            		tl.Font = Enum.Font.Arial
            		tl.TextSize = 13
            		tl.TextStrokeTransparency = 0.35
            		tl.Text = labelText
            		tl.Parent = bb
            		it = { hl = hl, bb = bb, tl = tl }
            		WorldESP[inst] = it
            		return it
            	end

            	-- =================================================================================
            	-- actions
            	-- =================================================================================
            	local function pickBestWeapon()
            		local c = getChar()
            		if not c then return nil end
            		local eq = c:FindFirstChildOfClass("Tool")
            		if eq then return eq end
            		local bp = LocalPlayer:FindFirstChild("Backpack")
            		if not bp then return nil end
            		for _, name in ipairs(WEAPON_ORDER) do
            			local t = bp:FindFirstChild(name)
            			if t and t:IsA("Tool") then return t end
            		end
            		return bp:FindFirstChildOfClass("Tool")
            	end
            	local function equipTool(t)
            		local h = getHum()
            		if h and t and t.Parent == LocalPlayer:FindFirstChild("Backpack") then
            			pcall(function() h:EquipTool(t) end)
            		end
            	end
            	local function fireParry()
            		local c = getChar()
            		local r = c and c:FindFirstChild("Remotes") and c.Remotes:FindFirstChild("parry")
            		if r then pcall(function() r:FireServer() end) end
            	end
            	local function fireDropkick()
            		local c = getChar()
            		local r = c and c:FindFirstChild("Remotes") and c.Remotes:FindFirstChild("dropkick")
            		if r then pcall(function() r:FireServer() end) end
            	end
            	local function fireFinisher()
            		if FinisherRemote then pcall(function() FinisherRemote:FireServer() end) end
            	end
            	local function triggerPrompt(pr)
            		if not (pr and pr:IsA("ProximityPrompt")) then return end
            		local oldHold = pr.HoldDuration
            		pr.HoldDuration = 0
            		if fireproximityprompt then
            			pcall(fireproximityprompt, pr)
            		else
            			pcall(function() pr:InputHoldBegin() task.wait(0.05) pr:InputHoldEnd() end)
            		end
            		task.delay(0.1, function()
            			if pr.Parent and not F.ki_instaprompt then pr.HoldDuration = oldHold end
            		end)
            	end

            	local function posOf(x)
            		if not x then return nil end
            		if x:IsA("BasePart") then return x.Position end
            		if x:IsA("Model") then return x:GetPivot().Position end
            		local p = x:FindFirstChildWhichIsA("BasePart", true)
            		return p and p.Position or nil
            	end

            	local function tpInteractable(inst, offset)
            		local p = posOf(inst)
            		if p then tpTo(CFrame.new(p + (offset or Vector3.new(0, 3, 0))))
            		else Log("target not found") end
            	end

            	local function fixBlackout()
            		local bo = InterFolder:FindFirstChild("Blackout")
            		local r = getRoot()
            		if not (bo and r) then return end
            		local saved = r.CFrame
            		local count = 0
            		local pbs = bo:FindFirstChild("PowerBoxes")
            		if pbs then
            			for _, box in ipairs(pbs:GetChildren()) do
            				local pr = box:FindFirstChildWhichIsA("ProximityPrompt", true)
            				if pr and pr.Enabled then
            					local p = posOf(box)
            					if p then
            						tpTo(CFrame.new(p + Vector3.new(0, 2, 0)))
            						task.wait(0.18)
            						triggerPrompt(pr)
            						count += 1
            						task.wait(0.12)
            					end
            				end
            			end
            		end
            		local gen = bo:FindFirstChild("Generator")
            		local gpr = gen and gen:FindFirstChildWhichIsA("ProximityPrompt", true)
            		if gpr and gpr.Enabled then
            			local p = posOf(gen)
            			if p then
            				tpTo(CFrame.new(p + Vector3.new(0, 2, 0)))
            				task.wait(0.18)
            				triggerPrompt(gpr)
            				count += 1
            				task.wait(0.12)
            			end
            		end
            		tpTo(saved)
            		Log(count > 0 and ("Triggered " .. count .. " blackout prompt(s)") or "No active blackout prompts")
            	end

            	local function grabFlashlight()
            		local items = InterFolder:FindFirstChild("Items")
            		local fl = items and items:FindFirstChild("Flashlight")
            		local pr = fl and fl:FindFirstChildWhichIsA("ProximityPrompt", true)
            		local r = getRoot()
            		if not (fl and pr and r) then Log("Flashlight not found") return end
            		local saved = r.CFrame
            		tpTo(CFrame.new(fl.Position + Vector3.new(0, 3, 0)))
            		task.wait(0.18)
            		triggerPrompt(pr)
            		task.wait(0.12)
            		tpTo(saved)
            	end

            	local function tpNearestRole(wantInfected)
            		local myRoot = getRoot()
            		if not myRoot then return end
            		local best, bestD = nil, math.huge
            		for _, p in ipairs(Players:GetPlayers()) do
            			if p ~= LocalPlayer and p.Character then
            				local r = getRoot(p.Character)
            				local h = getHum(p.Character)
            				if r and h and h.Health > 0 and isInfectedChar(p.Character) == wantInfected then
            					local d = (r.Position - myRoot.Position).Magnitude
            					if d < bestD then best, bestD = r, d end
            				end
            			end
            		end
            		if best then tpTo(best.CFrame * CFrame.new(0, 0, 3)) else Log("No matching player found") end
            	end

            	-- =================================================================================
            	-- UI
            	-- =================================================================================
            	local infoRole = Panel:Info("Role :", "-")
            	local infoZone = Panel:Info("Status :", "-")

            	local hitSec = Panel:CollapsingHeader("Hitbox & Reach", true)
            	hitSec:Toggle("Silent hitbox redirect", "ki_hitbox", nil, false)
            	hitSec:Toggle("No ping stun on hit", "ki_no_ping_stun", nil, true)
            	hitSec:Slider("Redirect range (studs)", "ki_hitbox_range", 6, 150, 0, 30)
            	hitSec:Dropdown("Target priority", "ki_target_mode", { "Nearest", "Lowest infect / HP", "Closest to crosshair" }, { default = 0 })
            	hitSec:Toggle("Respect safezone", "ki_safezone_check", nil, true)
            	hitSec:Toggle("Ignore forcefielded", "ki_ignore_ff", nil, true)

            	local auraSec = Panel:CollapsingHeader("Kill Aura & Auto", true)
            	auraSec:Toggle("Kill aura (auto swing)", "ki_killaura", nil, false)
            	auraSec:Slider("Aura range (studs)", "ki_aura_range", 5, 100, 0, 16)
            	auraSec:Slider("Swing interval (s)", "ki_aura_delay", 0.1, 1.5, 2, 0.35)
            	auraSec:Toggle("Auto-equip weapon / Fists", "ki_auto_equip", nil, false)
            	auraSec:Toggle("Auto finisher (R)", "ki_auto_finisher", nil, false)
            	auraSec:Toggle("Auto dropkick", "ki_auto_dropkick", nil, false)

            	local parrySec = PanelR:CollapsingHeader("Auto Parry", true)
            	parrySec:Toggle("Auto parry", "ki_autoparry", nil, false)
            	parrySec:Slider("Parry range (studs)", "ki_parry_range", 5, 25, 0, 14)
            	parrySec:Slider("Parry cooldown (s)", "ki_parry_cd", 0.2, 3, 2, 0.6)

            	local survSec = PanelR:CollapsingHeader("Survival & Anti-Debuff", true)
            	survSec:Toggle("Auto escape grab", "ki_auto_escape", nil, true)
            	survSec:Toggle("Anti-stun / anti-slow", "ki_antistun", nil, false)
            	survSec:Toggle("Anti-ragdoll", "ki_antiragdoll", nil, false)
            	survSec:Toggle("No puddle / item slowdown", "ki_nopuddle", nil, false)
            	survSec:Toggle("Walk through forcefields", "ki_noforcefield", function(v)
            		if not v then restoreForcefields() end
            	end, false)
            	survSec:Toggle("Disable map bounds", "ki_nobounds", function(v)
            		if running then setBoundsDisabled(v) end
            	end, false)

            	-- Visuals tab
            	local espSec = VisualsL:CollapsingHeader("Player ESP", true)
            	espSec:Toggle("Enable player ESP", "ki_esp", nil, false)
            	espSec:Toggle("Show Humans", "ki_esp_humans", nil, true)
            	espSec:Toggle("Show Infected", "ki_esp_infected", nil, true)
            	espSec:Toggle("Hide safezone players", "ki_esp_no_safezone", nil, false)
            	espSec:Toggle("Highlight", "ki_esp_hl", nil, true)
            	espSec:Toggle("Name", "ki_esp_name", nil, true)
            	espSec:Toggle("Role & infect %", "ki_esp_info", nil, true)
            	espSec:Toggle("Distance", "ki_esp_dist", nil, true)
            	espSec:Slider("Max distance", "ki_esp_max", 50, 2000, 0, 600)
            	espSec:Color("Human color", "ki_col_human", Color3.fromRGB(95, 195, 255))
            	espSec:Color("Infected color", "ki_col_inf", Color3.fromRGB(255, 85, 125))

            	local wespSec = VisualsR:CollapsingHeader("World ESP", true)
            	wespSec:Toggle("Items (Flashlight)", "ki_esp_items", nil, false)
            	wespSec:Toggle("Power boxes & Generator", "ki_esp_blackout", nil, false)
            	wespSec:Toggle("Vending machines", "ki_esp_vending", nil, false)
            	wespSec:Toggle("Backrooms Bacteria NPC", "ki_esp_bacteria", nil, false)
            	wespSec:Color("World ESP color", "ki_col_world", Color3.fromRGB(125, 142, 64))

            	local visSec = VisualsR:CollapsingHeader("Screen & Lighting", true)
            	visSec:Toggle("No flash / vignette / overlays", "ki_nooverlay", nil, false)
            	visSec:Toggle("No camera shake", "ki_noshake", function(v)
            		if running then setShakeDisabled(v) end
            	end, false)
            	visSec:Toggle("Fullbright & force day", "ki_fullbright", function(v)
            		if running then applyFullbright(v) end
            	end, false)

            	-- Movement tab
            	MoveL:Label("Modifies ReplicatedStorage.Modules.Globals per-player values.")
            	MoveL:Toggle("Custom WalkSpeed", "ki_ws_on", function() syncGlobals() end, false)
            	MoveL:Slider("WalkSpeed", "ki_ws", 8, 60, 0, 18, function() syncGlobals() end)
            	MoveL:Toggle("Custom SprintSpeed", "ki_ss_on", function() syncGlobals() end, false)
            	MoveL:Slider("SprintSpeed", "ki_ss", 16, 90, 0, 32, function() syncGlobals() end)
            	MoveL:Toggle("No slide cooldown", "ki_noslidecd", function() syncGlobals() end, false)
            	MoveL:Toggle("Custom SlideForce", "ki_sf_on", function() syncGlobals() end, false)
            	MoveL:Slider("SlideForce", "ki_sf", 50, 200, 0, 110, function() syncGlobals() end)
            	MoveL:Button("Reset Globals to defaults", function()
            		for _, k in ipairs(GLOBAL_KEYS) do restoreGlobal(k) end
            	end)

            	MoveR:Label("Physics & Utility")
            	MoveR:Toggle("Noclip", "ki_noclip", nil, false)
            	MoveR:Toggle("Infinite jump", "ki_infjump", nil, false)
            	MoveR:Toggle("Unlock 3rd-person zoom", "ki_zoom", function(v)
            		if not v then restoreCamera() end
            	end, false)
            	MoveR:Toggle("Anti-AFK", "ki_antiafk", function(v)
            		local c = getChar()
            		local afk = c and c:FindFirstChild("Scripts") and c.Scripts:FindFirstChild("client") and c.Scripts.client:FindFirstChild("AfkRejoin")
            		if afk and afk:IsA("LocalScript") then afk.Disabled = v end
            	end, true)

            	-- World tab
            	local autoSec = WorldL:CollapsingHeader("Automation & Interact", true)
            	autoSec:Toggle("Auto-win fishing minigame", "ki_autofish", nil, false)
            	autoSec:Toggle("Instant ProximityPrompts", "ki_instaprompt", nil, false)
            	autoSec:Button("Fix active PowerBoxes & Generator", fixBlackout)
            	autoSec:Button("Pick up map Flashlight", grabFlashlight)

            	local actSec = WorldL:CollapsingHeader("Quick Actions", true)
            	actSec:Button("Parry now", fireParry)
            	actSec:Button("Dropkick now", fireDropkick)
            	actSec:Button("Finisher now", fireFinisher)

            	local tpSec = WorldR:CollapsingHeader("Map Teleports", true)
            	tpSec:Button("TP to Safezone", function() tpInteractable(ZonesFolder and ZonesFolder:FindFirstChild("Safezone"), Vector3.new(0, 4, 0)) end)
            	tpSec:Button("TP to Shop", function() tpInteractable(InterFolder:FindFirstChild("Shop") and InterFolder.Shop:FindFirstChild("ShopTrigger"), Vector3.new(0, 3, 4)) end)
            	tpSec:Button("TP to Event Machine", function() tpInteractable(InterFolder:FindFirstChild("Machines") and InterFolder.Machines:FindFirstChild("EventMachineTrigger"), Vector3.new(0, 3, 4)) end)
            	tpSec:Button("TP to Generator", function() tpInteractable(InterFolder:FindFirstChild("Blackout") and InterFolder.Blackout:FindFirstChild("Generator"), Vector3.new(0, 3, 4)) end)
            	tpSec:Button("TP to Fishing Shore", function() tpTo(CFrame.new(139, 656, -659)) end)
            	tpSec:Button("TP to Outside", function() tpInteractable(ZonesFolder and ZonesFolder:FindFirstChild("Outside"), Vector3.new(0, 5, 0)) end)
            	tpSec:Button("TP to Backrooms", function()
            		local br = InterFolder:FindFirstChild("Backrooms")
            		local cf = br and br:FindFirstChild("TeleportCF")
            		if cf and cf:IsA("BasePart") then tpTo(cf.CFrame + Vector3.new(0, 3, 0))
            		else tpInteractable(br and br:FindFirstChild("TeleportTrigger"), Vector3.new(0, 3, 0)) end
            	end)
            	tpSec:Button("TP to Custom Neko Room", function() tpInteractable(InterFolder:FindFirstChild("CustomNeko") and InterFolder.CustomNeko:FindFirstChild("Rig"), Vector3.new(0, 3, 5)) end)

            	local ptpSec = WorldR:CollapsingHeader("Player Teleports", true)
            	ptpSec:Button("TP to nearest Infected", function() tpNearestRole(true) end)
            	ptpSec:Button("TP to nearest Human", function() tpNearestRole(false) end)

            	-- =================================================================================
            	-- runtime loops
            	-- =================================================================================
            	local grabActive = false
            	local lastSwing, lastFinisher, lastDropkick, lastParry, lastEscape, lastHookCheck = 0, 0, 0, 0, 0, 0
            	local accEsp, accPrompts = 0, 0
            	local PROMPT_ORIG = setmetatable({}, { __mode = "k" })

            	local function isEnemyAttacking(c)
            		local h = getHum(c)
            		local anim = h and h:FindFirstChildOfClass("Animator")
            		if not anim then return false end
            		for _, tr in ipairs(anim:GetPlayingAnimationTracks()) do
            			local id = tr.Animation and normAnimId(tr.Animation.AnimationId) or ""
            			if ATTACK_ANIMS[id] then return true end
            			if id ~= "" and not IGNORE_ANIMS[id] then
            				local p = tr.Priority
            				if p == Enum.AnimationPriority.Action or p == Enum.AnimationPriority.Action2 or p == Enum.AnimationPriority.Action3 or p == Enum.AnimationPriority.Action4 then
            					return true
            				end
            			end
            		end
            		return false
            	end

            	local function espStep()
            		local myRoot = getRoot()
            		local showP = F.ki_esp == true
            		for _, p in ipairs(Players:GetPlayers()) do
            			if p ~= LocalPlayer then
            				local c = p.Character
            				local r = getRoot(c)
            				local h = getHum(c)
            				local alive = c and c.Parent and r and h and h.Health > 0
            				local inf = alive and isInfectedChar(c) or false
            				local sz = alive and inSafezoneChar(c) or false
            				local dist = (alive and myRoot) and (r.Position - myRoot.Position).Magnitude or math.huge
            				local show = showP and alive and dist <= (F.ki_esp_max or 600)
            					and ((inf and F.ki_esp_infected) or (not inf and F.ki_esp_humans))
            					and not (F.ki_esp_no_safezone and sz)
            				if show then
            					local it = ensurePlayerEsp(p, c)
            					local col = inf and (F.ki_col_inf or Color3.fromRGB(255, 85, 125)) or (F.ki_col_human or Color3.fromRGB(95, 195, 255))
            					it.hl.Enabled = F.ki_esp_hl == true
            					it.hl.FillColor, it.hl.OutlineColor = col, col
            					it.bb.MaxDistance = F.ki_esp_max or 600
            					local lines = {}
            					if F.ki_esp_name then lines[#lines + 1] = p.DisplayName ~= "" and p.DisplayName or p.Name end
            					local sub = {}
            					if F.ki_esp_info then
            						local tag = inf and "Infected" or string.format("Human %.0f%%", infectPct(c))
            						if sz then tag = tag .. " [SZ]" end
            						sub[#sub + 1] = tag
            					end
            					if F.ki_esp_dist and dist < math.huge then sub[#sub + 1] = ("%dm"):format(math.floor(dist + 0.5)) end
            					if #sub > 0 then lines[#lines + 1] = table.concat(sub, " - ") end
            					it.tl.Text = table.concat(lines, "\n")
            					it.tl.TextColor3 = col
            					it.bb.Enabled = #lines > 0
            				else
            					local it = PlayerESP[p]
            					if it then it.hl.Enabled, it.bb.Enabled = false, false end
            				end
            			end
            		end

            		local wCol = F.ki_col_world or Color3.fromRGB(125, 142, 64)
            		local wantedWorld = {}
            		if F.ki_esp_items then
            			local items = InterFolder:FindFirstChild("Items")
            			if items then
            				for _, ch in ipairs(items:GetChildren()) do
            					if ch:IsA("BasePart") or ch:IsA("Model") then
            						wantedWorld[ch] = ch.Name
            					end
            				end
            			end
            		end
            		if F.ki_esp_blackout then
            			local bo = InterFolder:FindFirstChild("Blackout")
            			if bo then
            				local pbs = bo:FindFirstChild("PowerBoxes")
            				if pbs then
            					for _, pb in ipairs(pbs:GetChildren()) do
            						local pr = pb:FindFirstChildWhichIsA("ProximityPrompt", true)
            						wantedWorld[pb] = (pr and pr.Enabled) and "PowerBox [FIX]" or "PowerBox"
            					end
            				end
            				local gen = bo:FindFirstChild("Generator")
            				if gen then
            					local pr = gen:FindFirstChildWhichIsA("ProximityPrompt", true)
            					wantedWorld[gen] = (pr and pr.Enabled) and "Generator [ON]" or "Generator"
            				end
            			end
            		end
            		if F.ki_esp_vending then
            			local vms = InterFolder:FindFirstChild("VendingMachines")
            			if vms then
            				for _, vm in ipairs(vms:GetChildren()) do
            					wantedWorld[vm] = "Vending Machine"
            				end
            			end
            		end
            		if F.ki_esp_bacteria then
            			local br = InterFolder:FindFirstChild("Backrooms")
            			local rig = br and br:FindFirstChild("BacteriaRig")
            			if rig then wantedWorld[rig] = "Bacteria" end
            		end
            		for inst in pairs(WorldESP) do
            			if not inst.Parent or not wantedWorld[inst] then clearEspItem(WorldESP, inst) end
            		end
            		for inst, lblText in pairs(wantedWorld) do
            			local it = ensureWorldEsp(inst, lblText)
            			if it then
            				it.hl.FillColor, it.hl.OutlineColor = wCol, wCol
            				it.tl.TextColor3 = wCol
            			end
            		end
            	end

            	local function onCharacter(c)
            		if not c then return end
            		task.spawn(function()
            			local rem = c:WaitForChild("Remotes", 10)
            			if rem then rem:WaitForChild("getclientcframe", 10) end
            			if not running or c ~= getChar() then return end
            			ensureClientCFHook(c)
            			task.wait(1.3)
            			if running and c == getChar() then
            				ensureClientCFHook(c)
            				setBoundsDisabled(F.ki_nobounds == true)
            				if F.ki_antiafk then
            					local afk = c:FindFirstChild("Scripts") and c.Scripts:FindFirstChild("client") and c.Scripts.client:FindFirstChild("AfkRejoin")
            					if afk and afk:IsA("LocalScript") then afk.Disabled = true end
            				end
            			end
            		end)
            	end

            	if GrabUI and GrabUI:IsA("RemoteEvent") then
            		own(connect(GrabUI.OnClientEvent, function(vis)
            			grabActive = vis == true
            		end))
            	end
            	own(connect(LocalPlayer.CharacterAdded, onCharacter))
            	own(connect(Players.PlayerRemoving, function(p) clearEspItem(PlayerESP, p) end))
            	own(connect(LocalPlayer.Idled, function()
            		if not (running and F.ki_antiafk) then return end
            		local ok, vu = pcall(function() return game:GetService("VirtualUser") end)
            		if ok and vu then pcall(function() vu:CaptureController() vu:ClickButton2(Vector2.new()) end) end
            	end))
            	own(connect(UIS.JumpRequest, function()
            		if running and F.ki_infjump then
            			local h = getHum()
            			if h then h:ChangeState(Enum.HumanoidStateType.Jumping) end
            		end
            	end))
            	own(connect(RunService.Stepped, function()
            		if not (running and F.ki_noclip) then return end
            		local c = getChar()
            		if c then
            			for _, p in ipairs(c:GetDescendants()) do
            				if p:IsA("BasePart") then p.CanCollide = false end
            			end
            		end
            	end))

            	local FORCE_STEP_NAME = "FlowedKIForcefields"
            	local function bindRender()
            		pcall(function() RunService:UnbindFromRenderStep(FORCE_STEP_NAME) end)
            		RunService:BindToRenderStep(FORCE_STEP_NAME, Enum.RenderPriority.Last.Value, safe(function()
            			if not running then return end
            			if F.ki_noforcefield and ObjectsFolder then
            				local ff = ObjectsFolder:FindFirstChild("Forcefields")
            				if ff then
            					for _, p in ipairs(ff:GetChildren()) do
            						if p:IsA("BasePart") then
            							p.CanCollide = false
            							p.CanTouch = false
            						end
            					end
            				end
            			end
            			if F.ki_nooverlay then
            				local pg = LocalPlayer:FindFirstChild("PlayerGui")
            				local ui = pg and pg:FindFirstChild("UI")
            				local main = ui and ui:FindFirstChild("Main")
            				if main then
            					local iv = main:FindFirstChild("infectVignette")
            					if iv then iv.ImageTransparency = 1 end
            					local bv = main:FindFirstChild("backroomsVignette")
            					if bv then bv.Visible = false end
            				end
            				local iui = pg and pg:FindFirstChild("ItemUI")
            				local eo = iui and iui:FindFirstChild("eggOverlay")
            				if eo then eo.ImageTransparency = 1 end
            				for _, n in ipairs({ "infectflash", "parry_hit", "parry_hitold", "blackoutIntro_clr", "jumpscare_redFlash", "death_clr", "infectpulse_blur" }) do
            					local fx = Lighting:FindFirstChild(n)
            					if fx and fx:IsA("PostEffect") then fx.Enabled = false end
            				end
            				local data = LocalPlayer:FindFirstChild("data")
            				local other = data and data:FindFirstChild("other")
            				local fm = other and other:FindFirstChild("fov_multiplier")
            				if fm and fm.Value ~= 1 then fm.Value = 1 end
            			end
            		end))
            	end

            	own(connect(RunService.Heartbeat, function(dt)
            		if not running then return end
            		local now = os.clock()
            		local c = getChar()
            		local r = getRoot(c)
            		local h = getHum(c)
            		local v = getValues(c)

            		if now - lastHookCheck >= 0.5 then
            			lastHookCheck = now
            			if c then ensureClientCFHook(c) end
            			ensureFishHook()
            			local inf = isInfectedChar(c)
            			infoRole(inf and "Infected" or string.format("Human (%.0f%%)", infectPct(c)))
            			local sz = inSafezoneChar(c)
            			local cb = v and v:FindFirstChild("inCombat") and v.inCombat.Value
            			infoZone(sz and "Safezone" or (cb and "In Combat" or "Open"))
            		end

            		-- survival / anti-debuff
            		if c and v then
            			if F.ki_antistun then
            				for _, name in ipairs({ "Stun", "Slow" }) do
            					local x = v:FindFirstChild(name)
            					if x then x:Destroy() end
            				end
            				local s2 = v:FindFirstChild("Stun2")
            				if s2 and r and not r:FindFirstChildOfClass("BodyVelocity") then
            					s2:Destroy()
            				end
            			end
            			if F.ki_antiragdoll then
            				local rg = v:FindFirstChild("Ragdoll")
            				if rg then
            					rg:Destroy()
            					if RagdollRemote then pcall(function() RagdollRemote:FireServer(false) end) end
            					if h then
            						h.AutoRotate = true
            						h:ChangeState(Enum.HumanoidStateType.GettingUp)
            					end
            				end
            			end
            			if F.ki_nopuddle then
            				local sm = v:FindFirstChild("speedMultipliers")
            				if sm then
            					for _, m in ipairs(sm:GetChildren()) do
            						if m:IsA("NumberValue") and m.Value < 1 then m.Value = 1 end
            					end
            				end
            			end
            		end

            		-- auto escape grab
            		if F.ki_auto_escape and EscapeIncrement then
            			local pg = LocalPlayer:FindFirstChild("PlayerGui")
            			local gf = pg and pg:FindFirstChild("UI") and pg.UI:FindFirstChild("Main") and pg.UI.Main:FindFirstChild("Grab") and pg.UI.Main.Grab:FindFirstChild("GrabFrame")
            			if grabActive or (gf and gf.Visible) then
            				if now - lastEscape >= 0.08 then
            					lastEscape = now
            					pcall(function() EscapeIncrement:FireServer() end)
            				end
            			end
            		end

            		-- camera zoom
            		if F.ki_zoom then
            			if not savedCam then savedCam = { LocalPlayer.CameraMode, LocalPlayer.CameraMaxZoomDistance } end
            			LocalPlayer.CameraMode = Enum.CameraMode.Classic
            			if LocalPlayer.CameraMaxZoomDistance < 40 then LocalPlayer.CameraMaxZoomDistance = 40 end
            		end
            		if F.ki_fullbright and Lighting.Brightness ~= 2 then
            			applyFullbright(true)
            		end

            		-- combat: auto parry
            		if F.ki_autoparry and c and r and h and h.Health > 0 and now - lastParry >= (F.ki_parry_cd or 0.6) then
            			local myInf = isInfectedChar(c)
            			local mySz = inSafezoneChar(c)
            			local prange = F.ki_parry_range or 14
            			for _, p in ipairs(Players:GetPlayers()) do
            				if p ~= LocalPlayer and p.Character then
            					local ec = p.Character
            					local er = getRoot(ec)
            					local eh = getHum(ec)
            					if er and eh and eh.Health > 0 and isInfectedChar(ec) ~= myInf and inSafezoneChar(ec) == mySz then
            						if (er.Position - r.Position).Magnitude <= prange and isEnemyAttacking(ec) then
            							lastParry = now
            							fireParry()
            							break
            						end
            					end
            				end
            			end
            		end

            		-- combat: kill aura / finisher / dropkick
            		if c and r and h and h.Health > 0 then
            			local busy = v and (v:FindFirstChild("Stun") or v:FindFirstChild("Ragdoll") or v:FindFirstChild("Emoting"))
            			if not busy then
            				if F.ki_killaura and now - lastSwing >= (F.ki_aura_delay or 0.35) then
            					local target = getBestTarget(F.ki_aura_range or 16)
            					if target then
            						local tool = c:FindFirstChildOfClass("Tool")
            						if not tool and F.ki_auto_equip then
            							tool = pickBestWeapon()
            							if tool then equipTool(tool) end
            						end
            						if tool and tool.Parent == c then
            							lastSwing = now
            							pcall(function() tool:Activate() end)
            						end
            					end
            				end
            				if F.ki_auto_finisher and now - lastFinisher >= 0.4 then
            					local target = getBestTarget(14)
            					if target then
            						lastFinisher = now
            						fireFinisher()
            					end
            				end
            				if F.ki_auto_dropkick and h.FloorMaterial == Enum.Material.Air and now - lastDropkick >= 0.5 then
            					local target = getBestTarget(14)
            					if target then
            						lastDropkick = now
            						fireDropkick()
            					end
            				end
            			end
            		end

            		-- ESP & instant prompts
            		accEsp += dt
            		if accEsp >= 0.12 then
            			accEsp = 0
            			espStep()
            		end
            		accPrompts += dt
            		if accPrompts >= 0.5 then
            			accPrompts = 0
            			if F.ki_instaprompt then
            				for _, pr in ipairs(InterFolder:GetDescendants()) do
            					if pr:IsA("ProximityPrompt") then
            						if PROMPT_ORIG[pr] == nil then PROMPT_ORIG[pr] = pr.HoldDuration end
            						pr.HoldDuration = 0
            					end
            				end
            			elseif next(PROMPT_ORIG) ~= nil then
            				for pr, dur in pairs(PROMPT_ORIG) do
            					if pr.Parent then pr.HoldDuration = dur end
            				end
            				table.clear(PROMPT_ORIG)
            			end
            		end
            	end))

            	-- =================================================================================
            	-- lifecycle
            	-- =================================================================================
            	local function setEnabled(on)
            		if destroyed then return end
            		on = on == true
            		if on == running then return end
            		running = on
            		if on then
            			bindRender()
            			syncGlobals()
            			ensureClientCFHook(getChar())
            			ensureFishHook()
            			setBoundsDisabled(F.ki_nobounds == true)
            			setShakeDisabled(F.ki_noshake == true)
            			if F.ki_fullbright then applyFullbright(true) end
            			local c = getChar()
            			if F.ki_antiafk and c then
            				local afk = c:FindFirstChild("Scripts") and c.Scripts:FindFirstChild("client") and c.Scripts.client:FindFirstChild("AfkRejoin")
            				if afk and afk:IsA("LocalScript") then afk.Disabled = true end
            			end
            		else
            			pcall(function() RunService:UnbindFromRenderStep(FORCE_STEP_NAME) end)
            			clearAllEsp()
            			restoreClientCFHooks()
            			restoreFishHook()
            			restoreForcefields()
            			restoreCamera()
            			setBoundsDisabled(false)
            			setShakeDisabled(false)
            			applyFullbright(false)
            			for _, k in ipairs(GLOBAL_KEYS) do restoreGlobal(k) end
            			for pr, dur in pairs(PROMPT_ORIG) do
            				if pr.Parent then pr.HoldDuration = dur end
            			end
            			table.clear(PROMPT_ORIG)
            		end
            		Log(on and "enabled" or "disabled")
            	end

            	return {
            		setEnabled = setEnabled,
            		destroy = function()
            			if destroyed then return end
            			setEnabled(false)
            			destroyed = true
            			for _, c in ipairs(ownConns) do pcall(function() c:Disconnect() end) end
            			table.clear(ownConns)
            		end,
            	}
            end
        ]==],
    },



    [192800] = {
        Name = "Work at pizza place",
        TabName = "Main",
        Version = "v1.1.0",
        Source = [==[
            return function(ctx)
            	local Players = ctx.Players or game:GetService("Players")
            	local RunService = ctx.RunService or game:GetService("RunService")
            	local UserInputService = game:GetService("UserInputService")
            	local TeleportService = game:GetService("TeleportService")
            	local HttpService = game:GetService("HttpService")
            	local RS = game:GetService("ReplicatedStorage")
            	local Workspace = game:GetService("Workspace")
            	local Teams = game:GetService("Teams")
            	local LocalPlayer = ctx.LocalPlayer or Players.LocalPlayer
            	local Mouse = LocalPlayer:GetMouse()
            	local F = assert(ctx.Flags, "flowed.cats Flags are required")
            	local PanelL = assert(ctx.Panel1 or ctx.Panel, "flowed.cats Panel is required")
            	local PanelR = ctx.Panel2 or ctx.Right or PanelL
            	local TpTab = assert(ctx.AddTab and ctx.AddTab("Teleports"), "Pizza Place: Teleports tab is required")
            	local MiscTab = assert(ctx.AddTab and ctx.AddTab("Misc"), "Pizza Place: Misc tab is required")
            	local TpL, TpR = TpTab.Left, TpTab.Right
            	local MiscL = MiscTab.Left
            	local Log = ctx.Log or print
            	local connect = ctx.Connect or function(sig, fn) return sig:Connect(fn) end
            
            	-- =================================================================================
            	-- CONFIG (build-specific names, observed live on PlaceId 192800)
            	-- =================================================================================
            	local CONFIG = {
            		Version = "v1.1.0",
            		LibraryModule = "Library", -- ReplicatedStorage.Library:Load(<name>)
            		Utility = "Utility", -- Utility:SendData(message, channel, timeout, ...)
            		Network = "Network", -- Network:FireServer / Network:InvokeServer
            		PlayerChannel = "PlayerChannel",
            		ChangeJob = "ChangeJob",
            		Jobs = { "Cashier", "Cook", "Pizza Boxer", "Delivery", "Supplier" },
            		TeamManager = "Manager",
            		TeamCashier = "Cashier",
            		TeamBreak = "On Break",
            		SpawnFolder = { "_SpawnLocations", "Default" },
            		ManagerSeat = { "ManagerChair", "Seat" },
            		GameService = "GameService",
            		OrderEvent = "RecivedCustomerOrder",
            		OrderMessage = "OrderComplete",
            		Registers = {
            			-- { label, modelName, cashierStandPos, customerWaitSpot }
            			{ "Register 1", "Register1", Vector3.new(56, 3.5, 86), Vector3.new(56.2, 4.5, 96.6) },
            			{ "Register 2", "Register2", Vector3.new(42, 3.5, 86), Vector3.new(41.6, 4.5, 96.6) },
            			{ "Register 3", "Register3", Vector3.new(73.5, 3.5, 86), Vector3.new(84.0, 4.3, 83.0) },
            		},
            		StatMoney = "Moneyz",
            		StatOrders = "OrdersCompleted",
            		SpawnLift = Vector3.new(0, 3.5, 0),
            
            		-- kitchen / boxing / delivery objects (all verified on the live build)
            		DoughFolder = "AllDough", -- Dough parts; raw ball has Size.Y == 1, flat base ~0.2, cooked ~0.4
            		DrinkFolder = "AllMountainDew",
            		BoxFolder = "AllBox", -- BoxClosed / BoxOpen
            		BoxingRoom = "BoxingRoom", -- finished "Pizza" and "Dew" parts arrive here
            		BoxingTable = "BoxingTable",
            		BoxBelt = { "BoxingRoomBelts", "BoxBelt" },
            		DewBelt = { "BoxingRoomBelts", "DewBelt" },
            		DoughLock = "DoughLock", -- conveyor start: cooked pizza and drinks go here
            		TrashLock = { "Trash", "DoughCFrameLock" },
            		Ovens = "Ovens",
            		OrdersFolder = "Orders",
            		OrderIcons = {
            			["rbxassetid://3540529917"] = "PepperoniPizza",
            			["rbxassetid://3540529228"] = "CheesePizza",
            			["rbxassetid://3540530535"] = "SausagePizza",
            			["rbxassetid://11874352009"] = "MountainDew",
            		},
            		BonusOrderColor = Color3.fromRGB(248, 165, 82),
            		NormalOrderColor = Color3.fromRGB(168, 168, 168),
            		SpotsFolder = "Spots", -- moved to ReplicatedStorage by the game's WorkTool script
            		TableSpot = "TableSpot",
            		DewSpot = "DewSpot",
            		Slicer = "Pizza Slicer",
            		Houses = "Houses",
            		DraggingStarted = "DraggingStarted", -- GameService remote event
            		GetOrders = "GetOrders", -- GameService remote function
            		Recipes = { -- GetOrders .Order string -> topping ("" = cheese only), drink = true for bottles
            			CheesePizza = { topping = "" },
            			PepperoniPizza = { topping = "Pepperoni" },
            			SausagePizza = { topping = "Sausage" },
            			MountainDew = { drink = true },
            		},
            		JobSwitchGap = 1.5, -- min seconds between ChangeJob requests (server flips jobs under spam)
            		ServerHopNoCustomerSeconds = 60,
            		HopConfigFile = "flowed_cats_pizza_hop.json",
            	}
            
            	-- =================================================================================
            	-- startup resolve + validation (a missing piece raises a clear error, never a guess)
            	-- =================================================================================
            	local problems = {}
            	local function need(cond, what) if not cond then problems[#problems + 1] = what end end
            	local function resolve(root, path)
            		local inst = root
            		for _, n in ipairs(path) do inst = inst and inst:FindFirstChild(n) end
            		return inst
            	end
            	local function spotPart(name)
            		local s = RS:FindFirstChild(CONFIG.SpotsFolder)
            		s = s and s:FindFirstChild(name)
            		if s then return s end
            		s = Workspace:FindFirstChild(CONFIG.SpotsFolder)
            		return s and s:FindFirstChild(name)
            	end
            
                local Utility, Network
                local setId = setthreadidentity or setidentity or set_thread_identity
                local getId = getthreadidentity or getidentity or get_thread_identity
                local function atId(n, fn, ...)
                    if not (setId and getId) then return pcall(fn, ...) end
                    local prev = getId()
                    pcall(setId, n)
                    local r = table.pack(pcall(fn, ...))
                    pcall(setId, prev)
                    return table.unpack(r, 1, r.n)
                end
                local function loadLib(Library, name)
                    local ok, v = atId(2, function() return Library:Load(name) end)
                    if ok and v ~= nil then return v end
                    return nil, tostring(v)
                end
                local libInst = RS:FindFirstChild(CONFIG.LibraryModule)
                if not (libInst and libInst:IsA("ModuleScript")) then
                    problems[#problems + 1] = "missing ReplicatedStorage." .. CONFIG.LibraryModule
                else
                    local okReq, Library = pcall(require, libInst)
                    if not okReq then
                        problems[#problems + 1] = "Library require failed (" .. tostring(Library) .. ")"
                    else
                        local eU, eN
                        Utility, eU = loadLib(Library, CONFIG.Utility)
                        Network, eN = loadLib(Library, CONFIG.Network)
                        need(Utility ~= nil, "Utility load: " .. tostring(eU))
                        need(Network ~= nil, "Network load: " .. tostring(eN))
                        need(Utility ~= nil and Utility.SendData ~= nil, "Utility.SendData")
                        need(Network ~= nil and Network.FireServer ~= nil, "Network.FireServer")
                        need(Network ~= nil and Network.InvokeServer ~= nil, "Network.InvokeServer")
                    end
                end

            	local gameService = Workspace:FindFirstChild(CONFIG.GameService)
            	local orderEvent = gameService and gameService:FindFirstChild(CONFIG.OrderEvent)
            	need(orderEvent and orderEvent:IsA("RemoteEvent"), "Workspace." .. CONFIG.GameService .. "." .. CONFIG.OrderEvent)
            	local draggingStarted = gameService and gameService:FindFirstChild(CONFIG.DraggingStarted)
            	need(draggingStarted and draggingStarted:IsA("RemoteEvent"), "GameService." .. CONFIG.DraggingStarted)
            	local getOrders = gameService and gameService:FindFirstChild(CONFIG.GetOrders)
            	need(getOrders and getOrders:IsA("RemoteFunction"), "GameService." .. CONFIG.GetOrders)
            	for _, r in ipairs(CONFIG.Registers) do
            		need(Workspace:FindFirstChild(r[2]), "Workspace." .. r[2])
            	end
            	need(resolve(Workspace, CONFIG.ManagerSeat) and resolve(Workspace, CONFIG.ManagerSeat):IsA("Seat"), "Workspace." .. table.concat(CONFIG.ManagerSeat, "."))
            	need(resolve(Workspace, CONFIG.SpawnFolder), "Workspace." .. table.concat(CONFIG.SpawnFolder, "."))
            	for _, name in ipairs({ CONFIG.TeamManager, CONFIG.TeamCashier, CONFIG.TeamBreak }) do
            		need(Teams:FindFirstChild(name), "Teams." .. name)
            	end
            	for _, name in ipairs(CONFIG.Jobs) do need(Teams:FindFirstChild(name), "Teams." .. name) end
            	need(LocalPlayer:FindFirstChild(CONFIG.StatMoney), "Player." .. CONFIG.StatMoney)
            	for _, name in ipairs({ CONFIG.DoughFolder, CONFIG.DrinkFolder, CONFIG.BoxFolder, CONFIG.BoxingRoom, CONFIG.BoxingTable, CONFIG.DoughLock, CONFIG.Ovens, CONFIG.Houses }) do
            		need(Workspace:FindFirstChild(name), "Workspace." .. name)
            	end
            	for _, path in ipairs({ CONFIG.BoxBelt, CONFIG.DewBelt, CONFIG.TrashLock }) do
            		need(resolve(Workspace, path), "Workspace." .. table.concat(path, "."))
            	end
            	need(spotPart(CONFIG.TableSpot), "Spots." .. CONFIG.TableSpot)
            	need(spotPart(CONFIG.DewSpot), "Spots." .. CONFIG.DewSpot)
            	if #problems > 0 then error("Pizza Place module: build mismatch -> " .. table.concat(problems, "; "), 0) end
            
            	-- =================================================================================
            	-- helpers
            	-- =================================================================================
            	local running, destroyed = false, false
            	local conns = {}
            	local function hold(c) conns[#conns + 1] = c return c end
            	local function teamName() local t = LocalPlayer.Team return t and t.Name or "" end
            	local function character()
            		local c = LocalPlayer.Character
            		local h = c and c:FindFirstChildOfClass("Humanoid")
            		local r = c and c:FindFirstChild("HumanoidRootPart")
            		if h and r and h.Health > 0 then return c, h, r end
            		return nil
            	end
            	local function teleport(cf)
            		local c, h, r = character()
            		if not c then return false end
            		if h.SeatPart then h.Sit = false end
            		r.AssemblyLinearVelocity = Vector3.zero
            		c:PivotTo(cf)
            		return true
            	end
            	local function spawnCF(job)
            		local folder = resolve(Workspace, CONFIG.SpawnFolder)
            		for _, s in ipairs(folder and folder:GetChildren() or {}) do
            			if s.Name == job and s:IsA("BasePart") then return s.CFrame + CONFIG.SpawnLift end
            		end
            		return nil
            	end
            	local function managerSeat() return resolve(Workspace, CONFIG.ManagerSeat) end
            	local function horizontalDistance(a, b)
            		return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
            	end
            
            	local activeRegisterIndex = 1
            	local function closestWalkInRegister(head)
            		local bestIdx, bestDist
            		for i = 1, 2 do
            			local d = horizontalDistance(head.Position, CONFIG.Registers[i][4])
            			if not bestDist or d < bestDist then
            				bestIdx, bestDist = i, d
            			end
            		end
            		return bestIdx, bestDist
            	end
            
            	local function readyCustomerForRegister(index)
            		local register = CONFIG.Registers[index]
            		local customers = Workspace:FindFirstChild("Customers")
            		if not register or not customers then return nil end
            		local best, bestDistance
            		local customerSpot = register[4]
            		for _, customer in ipairs(customers:GetChildren()) do
            			local head = customer:FindFirstChild("Head")
            			if head and head:FindFirstChild("Dialog") then
            				local hrp = customer:FindFirstChild("HumanoidRootPart")
            				local hum = customer:FindFirstChildOfClass("Humanoid")
            				if index == 3 then
            					local dist = horizontalDistance(head.Position, customerSpot)
            					local speed = hrp and hrp.AssemblyLinearVelocity.Magnitude or 0
            					if dist <= 8 and speed < 1.5 and (not bestDistance or dist < bestDistance) then
            						best, bestDistance = customer, dist
            					end
            				else
            					local closestIdx, dist = closestWalkInRegister(head)
            					local walkingHere = hum and horizontalDistance(hum.WalkToPoint, customerSpot) <= 4.5 and dist <= 16
            					if closestIdx == index and (dist <= 10 or walkingHere) then
            						if not bestDistance or dist < bestDistance then
            							best, bestDistance = customer, dist
            						end
            					end
            				end
            			end
            		end
            		return best
            	end
            
            	local function registerWithReadyCustomer()
            		if F.pz_legit_reg3 == true and readyCustomerForRegister(3) then return 3 end
            		if readyCustomerForRegister(activeRegisterIndex) then return activeRegisterIndex end
            		local bestIndex, bestDistance
            		local _, _, root = character()
            		for index = 1, #CONFIG.Registers do
            			if readyCustomerForRegister(index) then
            				local distance = root and (root.Position - CONFIG.Registers[index][3]).Magnitude or 0
            				if not bestDistance or distance < bestDistance then
            					bestIndex, bestDistance = index, distance
            				end
            			end
            		end
            		return bestIndex
            	end
            
            	local function registerModel()
            		local index = F.pz_legit == true and activeRegisterIndex or ((F.pz_register or 0) + 1)
            		local r = CONFIG.Registers[index] or CONFIG.Registers[1]
            		return Workspace:FindFirstChild(r[2]), r[3]
            	end
            
            	-- The cashier order event is emitted only after the customer conversation starts.
            	local startConversation = Workspace:FindFirstChild("Main") and Workspace.Main:FindFirstChild("StartConversation")
            	local dialogRemote = Workspace:FindFirstChild("Dialog")
            	local lastTalkAt = -math.huge
            	local activeCustomer
            
            	local function selectCorrectCustomerResponse(kind, options)
            		if kind ~= "ShowResponseOptions" or type(options) ~= "table" then return end
            		if not activeCustomer or not dialogRemote or not dialogRemote:IsA("RemoteEvent") then return end
            		local head = activeCustomer:FindFirstChild("Head")
            		local dialogSimple = head and head:FindFirstChild("DialogSimple")
            		if not dialogSimple then return end
            
            		for _, option in ipairs(options) do
            			if typeof(option) == "Instance" and option:IsA("DialogChoice") and option.Name == "Correct" then
            				task.defer(function()
            					if activeCustomer == nil or not dialogRemote then return end
            					local ok, err = pcall(function()
            						dialogRemote:FireServer("ResponseSelected", option, head)
            					end)
            					if not ok then Log("ResponseSelected failed: " .. tostring(err)) end
            				end)
            				return
            			end
            		end
            	end
            	local function startNearestCustomerConversation()
            		if not startConversation or not startConversation:IsA("BindableEvent") then return end
            		if os.clock() - lastTalkAt < 1.25 then return end
            		local _, _, root = character()
            		local customers = Workspace:FindFirstChild("Customers")
            		if not root or not customers then return end
            
            		local nearestCustomer, nearestHead, nearestDistance
            		if F.pz_legit == true then
            			local stand = CONFIG.Registers[activeRegisterIndex] and CONFIG.Registers[activeRegisterIndex][3]
            			if not stand or (root.Position - stand).Magnitude > 7 then return end
            			local targetCust = readyCustomerForRegister(activeRegisterIndex)
            			local head = targetCust and targetCust:FindFirstChild("Head")
            			if head and head:FindFirstChild("Dialog") and (head.Position - root.Position).Magnitude <= 20 then
            				nearestCustomer, nearestHead = targetCust, head
            			end
            		else
            			for _, customer in ipairs(customers:GetChildren()) do
            				local head = customer:FindFirstChild("Head")
            				if head and head:FindFirstChild("Dialog") then
            					local distance = (head.Position - root.Position).Magnitude
            					if distance <= 20 and (not nearestDistance or distance < nearestDistance) then
            						nearestCustomer, nearestHead, nearestDistance = customer, head, distance
            					end
            				end
            			end
            		end
            
            		if nearestHead then
            			activeCustomer = nearestCustomer
            			lastTalkAt = os.clock()
            			local ok, err = pcall(function() startConversation:Fire(nearestHead) end)
            			if not ok then Log("StartConversation failed: " .. tostring(err)) end
            		end
            	end
            
            	local lastChange = -math.huge
            	local function changeJob(name)
            		if teamName() == CONFIG.TeamManager then Log("quit the Manager job first, job switch skipped") return false end
            		if os.clock() - lastChange < CONFIG.JobSwitchGap then return false end
            		lastChange = os.clock()
            		local ok, err = pcall(Utility.SendData, Utility, CONFIG.ChangeJob, CONFIG.PlayerChannel, nil, name)
            		if not ok then Log("ChangeJob failed: " .. tostring(err)) end
            		return ok
            	end
            	local function ensureJob(name)
            		if teamName() == name then return true end
            		changeJob(name)
            		return false
            	end
            
            	local function managerOccupied()
            		local t = Teams:FindFirstChild(CONFIG.TeamManager)
            		for _, p in ipairs(t and t:GetPlayers() or {}) do
            			if p ~= LocalPlayer then return true, p end
            		end
            		return false
            	end
            
            	-- =================================================================================
            	-- UI
            	-- =================================================================================
            	local infoJob, infoManager
            	local StatusSec = PanelL:CollapsingHeader("Status", true)
            	infoJob = StatusSec:Info("Job :", "-")
            	infoManager = StatusSec:Info("Manager :", "-")
            	local infoCoins = StatusSec:Info("Coins :", "0")
            	local infoCandy = StatusSec:Info("Candy canes :", "0")
            
            	local JobSec = PanelL:CollapsingHeader("Job switcher", true)
            	JobSec:Dropdown("Job", "pz_job", CONFIG.Jobs, { byName = true, default = CONFIG.Jobs[1] })
            	JobSec:Button("Switch job", function()
            		local job = F.pz_job
            		if type(job) == "string" and Teams:FindFirstChild(job) then lastChange = -math.huge changeJob(job) end
            	end)
            
            	local MgrSec = PanelL:CollapsingHeader("Manager", true)
            	MgrSec:Label("Replaces the Manager Teleport gamepass: takes the chair when the manager leaves.")
            	MgrSec:Toggle("Auto-take Manager chair when free", "pz_mgr_auto", nil, false)
            	MgrSec:Toggle("Return to previous spot after attempt", "pz_mgr_return", nil, true)
            	MgrSec:Slider("Attempt window (s)", "pz_mgr_window", 2, 15, 0, 6)
            	local claimNow
            
            	local FarmSec = PanelR:CollapsingHeader("Farm", true)
            	local CashierSec = FarmSec:CollapsingHeader("Cashier", true)
            	CashierSec:Label("Answers customer orders with the correct register button.")
            	CashierSec:Toggle("Enable auto-farm", "pz_farm", nil, false)
            	CashierSec:Toggle("Legit farm mode (walk between registers)", "pz_legit", nil, false)
            	CashierSec:Toggle("Prioritize Register 3 / auto-open dialog", "pz_legit_reg3", nil, false)
            	CashierSec:Toggle("Auto serverhop (60s no customers)", "pz_cashier_serverhop", nil, false)
            	CashierSec:Label("Legit mode checks all 3 registers and walks only to a waiting customer.")
            	local regNames = {}
            	for i, r in ipairs(CONFIG.Registers) do regNames[i] = r[1] end
            	CashierSec:Dropdown("Register", "pz_register", regNames, { default = 0 })
            	CashierSec:Toggle("Stand at the register", "pz_farm_stand", nil, true)
            	CashierSec:Slider("Min reaction (s)", "pz_delay_min", 0.3, 5, 1, 0.7)
            	CashierSec:Slider("Max reaction (s)", "pz_delay_max", 0.3, 8, 1, 1.6)
            	local infoFarm = CashierSec:Info("Farm :", "Off")
            	local infoOrders = CashierSec:Info("Orders :", "0")
            	local infoMoney = CashierSec:Info("Money :", "+0")
            	local infoRate = CashierSec:Info("Orders / hour :", "-")
            
            	local CookSec = FarmSec:CollapsingHeader("Cook", false)
            	CookSec:Toggle("Auto Cook", "pz_cook_farm", nil, false)
            	CookSec:Toggle("Prioritize bonus orders (2x / 10x)", "pz_cook_priority_bonus", nil, false)
            	CookSec:Label("One pizza at a time: dough -> table -> sauce/cheese/topping -> oven, then the next one. Cooked pizzas go to the conveyor, drink orders are served too. The character does not move; only the pizza / bottle is moved.")
            
            	local BoxerSec = FarmSec:CollapsingHeader("Pizza Boxer", false):Disabled(true)
            	BoxerSec:Toggle("Auto Pizza Boxer", "pz_boxer_farm", nil, false)
            	BoxerSec:Label("Open box -> put pizza -> slice with the Pizza Slicer -> close box -> box belt. Drinks go to the drink belt. The character does not move.")
            
            	local DeliverySec = FarmSec:CollapsingHeader("Delivery", false)
            	DeliverySec:Toggle("Auto Delivery (teleport)", "pz_delivery_farm", nil, false)
            	DeliverySec:Label("Takes ready orders, teleports in front of the door and walks onto the porch mat.")
            	FarmSec:Toggle("Auto collect paycheck", "pz_auto_paycheck", nil, false)
            	local infoJobFarm = FarmSec:Info("Active farm :", "Off")
            
            	-- teleports
            	local LocSec = TpL:CollapsingHeader("Locations", true)
            	local LOCATIONS = {
            		{ "Pizzeria (On Break spawn)", function() return spawnCF(CONFIG.TeamBreak) end },
            		{ "Manager office (chair)", function() local s = managerSeat() return s and (s.CFrame + CONFIG.SpawnLift) or nil end },
            		{ "Cashier registers", function() return spawnCF("Cashier") end },
            		{ "Cook kitchen", function() return spawnCF("Cook") end },
            		{ "Pizza Boxer room", function() return spawnCF("Pizza Boxer") end },
            		{ "Delivery garage", function() return spawnCF("Delivery") end },
            		{ "Supplier island", function() return spawnCF("Supplier") end },
            	}
            	for _, loc in ipairs(LOCATIONS) do
            		LocSec:Button(loc[1], function()
            			local cf = loc[2]()
            			if not cf then Log("location not found: " .. loc[1]) return end
            			if not teleport(cf) then Log("no live character, teleport skipped") end
            		end)
            	end
            
            	local PlrSec = TpR:CollapsingHeader("Players", true)
            	local playerDD = PlrSec:Dropdown("Player", "pz_tp_player", { "-" }, { byName = true, default = "-" })
            	local function refreshPlayers()
            		local names = {}
            		for _, p in ipairs(Players:GetPlayers()) do
            			if p ~= LocalPlayer then names[#names + 1] = p.Name end
            		end
            		table.sort(names, function(a, b) return a:lower() < b:lower() end)
            		if #names == 0 then names = { "-" } end
            		playerDD:SetOptions(names)
            		local keep = false
            		for _, n in ipairs(names) do if n == F.pz_tp_player then keep = true break end end
            		if not keep then playerDD:Set(names[1]) end
            	end
            	PlrSec:Button("Refresh list", refreshPlayers)
            	PlrSec:Button("Teleport to player", function()
            		local target = Players:FindFirstChild(tostring(F.pz_tp_player))
            		local root = target and target.Character and target.Character:FindFirstChild("HumanoidRootPart")
            		if not root then Log("player has no character") return end
            		teleport(root.CFrame * CFrame.new(0, 3, 3))
            	end)
            	refreshPlayers()
            	connect(Players.PlayerAdded, function() task.defer(refreshPlayers) end)
            	connect(Players.PlayerRemoving, function() task.defer(refreshPlayers) end)
            
            	-- misc
            	local defaultCamMaxZoom = tonumber(LocalPlayer.CameraMaxZoomDistance) or 128
            	local MiscSec = MiscL:CollapsingHeader("Utility", true)
            	MiscSec:Toggle("Anti-AFK", "pz_afk", nil, true)
            	MiscSec:Toggle("Snowball rapid fire", "pz_snowball_fast", nil, false)
            	MiscSec:Slider("Maximum distance camera", "pz_cam_max_zoom", 10, 500, 0, defaultCamMaxZoom)
            	local PassSec = MiscL:CollapsingHeader("Gamepasses", true)
            	PassSec:Label("Passes are verified by the server (gear, radio, boat, house upgrades), so they cannot be unlocked from the client.")
            	PassSec:Label("Manager Teleport is replaced by the Manager auto-take above.")
            
            	local function restoreHopFlags()
            		local data = _G.__FLOWED_CATS_HOP_FLAGS
            		if type(data) ~= "table" and type(isfile) == "function" and type(readfile) == "function" then
            			local okExists, exists = pcall(isfile, CONFIG.HopConfigFile)
            			if okExists and exists then
            				local okRead, raw = pcall(readfile, CONFIG.HopConfigFile)
            				if okRead and type(raw) == "string" and raw ~= "" then
            					local okDec, dec = pcall(HttpService.JSONDecode, HttpService, raw)
            					if okDec and type(dec) == "table" then data = dec end
            				end
            				if type(delfile) == "function" then pcall(delfile, CONFIG.HopConfigFile) end
            			end
            		end
            		if type(data) == "table" then
            			_G.__FLOWED_CATS_HOP_FLAGS = nil
            			for k, v in pairs(data) do
            				F[k] = v
            			end
            		end
            	end
            	restoreHopFlags()
            
            	-- =================================================================================
            	-- manager chair claim
            	-- =================================================================================
            	local claiming, lastClaim, claimFails = false, -math.huge, 0
            	local claimNote = "-"
            	local function claimCooldown() return math.min(8 * (1 + claimFails), 60) end
            	claimNow = function(forced)
            		if claiming or not running or teamName() == CONFIG.TeamManager then return end
            		local seat = managerSeat()
            		if not seat then return end
            		claiming = true
            		task.spawn(function()
            			local c = character()
            			local saved = c and c:GetPivot()
            			local deadline = os.clock() + math.clamp(tonumber(F.pz_mgr_window) or 6, 2, 15)
            			while running and os.clock() < deadline and teamName() ~= CONFIG.TeamManager do
            				if not forced and managerOccupied() then break end
            				local _, hum = character()
            				if not hum then break end
            				teleport(seat.CFrame + CONFIG.SpawnLift)
            				task.wait(0.15)
            				pcall(seat.Sit, seat, hum)
            				task.wait(0.25)
            			end
            			local got = teamName() == CONFIG.TeamManager
            			claimFails = got and 0 or claimFails + 1
            			claimNote = got and "taken" or (managerOccupied() and "occupied" or "chair refused")
            			if not got and saved and F.pz_mgr_return ~= false and character() then teleport(saved) end
            			lastClaim = os.clock()
            			claiming = false
            		end)
            	end
            	MgrSec:Button("Try to take the chair now", function() claimNow(true) end)
            
            	-- =================================================================================
            	-- cashier farm + auto serverhop
            	-- =================================================================================
            	local answered = setmetatable({}, { __mode = "k" })
            	local sent, lastOrderAt, t0 = 0, -math.huge, os.clock()
            	local lastCustomerSeenAt = os.clock()
            	local hopping = false
            	local baseOrders, baseMoney = 0, 0
            	local function money() local v = LocalPlayer:FindFirstChild(CONFIG.StatMoney) return v and tonumber(v.Value) or 0 end
            	local function candyCanes() return tonumber(LocalPlayer:GetAttribute("ChristmasCandyCanes")) or 0 end
            	local function orders() return tonumber(LocalPlayer:GetAttribute(CONFIG.StatOrders)) or 0 end
            	local function resetStats() sent, t0, baseOrders, baseMoney = 0, os.clock(), orders(), money() end
            
            	local function collectPersistFlags()
            		local out = {}
            		for k, v in pairs(F) do
            			if type(k) == "string" and k:sub(1, 3) == "pz_" then
            				local tv = type(v)
            				if tv == "boolean" or tv == "number" or tv == "string" then
            					out[k] = v
            				end
            			end
            		end
            		return out
            	end
            
            	local function fetchPublicServers(placeId)
            		local url = ("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Desc&limit=100&excludeFullGames=true"):format(placeId)
            		local ok, raw = pcall(function() return game:HttpGet(url) end)
            		if (not ok or type(raw) ~= "string") and type(request) == "function" then
            			local okReq, resp = pcall(request, { Url = url, Method = "GET" })
            			if okReq and type(resp) == "table" then raw = resp.Body ok = type(raw) == "string" end
            		end
            		if not ok or type(raw) ~= "string" then return nil end
            		local okDec, body = pcall(HttpService.JSONDecode, HttpService, raw)
            		if not (okDec and type(body) == "table" and type(body.data) == "table") then return nil end
            		local servers = {}
            		for _, v in next, body.data do
            			if type(v) == "table" and tonumber(v.playing) and tonumber(v.maxPlayers) and v.playing < v.maxPlayers and v.id ~= game.JobId then
            				table.insert(servers, 1, v.id)
            			end
            		end
            		return servers
            	end
            
            	local function serverHop()
            		if hopping then return end
            		hopping = true
            		local savedFlags = collectPersistFlags()
            		if type(ctx.SaveConfig) == "function" then pcall(ctx.SaveConfig) end
            
            		local okJson, encoded = pcall(HttpService.JSONEncode, HttpService, savedFlags)
            		if okJson and type(encoded) == "string" then
            			if type(writefile) == "function" then
            				pcall(writefile, CONFIG.HopConfigFile, encoded)
            			end
            			local qfn = queue_on_teleport or queueteleport or (syn and syn.queue_on_teleport)
            			if type(qfn) == "function" then
            				local bootstrap = type(ctx.Bootstrap) == "string" and ctx.Bootstrap
            					or (type(_G.FlowedCatsBootstrap) == "string" and _G.FlowedCatsBootstrap or "")
            				local loaderUrl = type(ctx.LoaderUrl) == "string" and ctx.LoaderUrl
            					or (type(_G.FlowedCatsLoaderUrl) == "string" and _G.FlowedCatsLoaderUrl or "")
            				local bootstrapFile = type(ctx.BootstrapFile) == "string" and ctx.BootstrapFile or "Scripts/flowed.cats/upd.lua"
            				local payload = ([[
repeat task.wait(0.2) until game:IsLoaded()
local ok, data = pcall(function()
	return game:GetService("HttpService"):JSONDecode(%q)
end)
if ok and type(data) == "table" then
	_G.__FLOWED_CATS_HOP_FLAGS = data
end
local bootstrap = %q
local loaderUrl = %q
local bootstrapFile = %q
if bootstrap ~= "" then
	local fn = loadstring(bootstrap)
	if fn then task.spawn(fn) end
elseif loaderUrl ~= "" then
	local okGet, src = pcall(game.HttpGet, game, loaderUrl)
	if okGet and type(src) == "string" then
		local fn = loadstring(src)
		if fn then task.spawn(fn) end
	end
elseif type(isfile) == "function" and type(readfile) == "function" then
	for _, p in ipairs({ bootstrapFile, "flowed.cats/upd.lua", "upd.lua" }) do
		if p ~= "" and isfile(p) then
			local okRead, src = pcall(readfile, p)
			if okRead and type(src) == "string" then
				local fn = loadstring(src)
				if fn then task.spawn(fn) break end
			end
		end
	end
end
]]):format(encoded, bootstrap, loaderUrl, bootstrapFile)
            				pcall(qfn, payload)
            			end
            		end
            
            		if type(ctx.OnServerHop) == "function" then
            			pcall(ctx.OnServerHop, savedFlags)
            		end
            
            		task.spawn(function()
            			local servers = fetchPublicServers(game.PlaceId)
            			if servers and #servers > 0 then
            				Log("Serverhop: teleporting to new server...")
            				local targetId = servers[math.random(1, #servers)]
            				local okTp, err = pcall(TeleportService.TeleportToPlaceInstance, TeleportService, game.PlaceId, targetId, LocalPlayer)
            				if not okTp then
            					Log("Serverhop failed: " .. tostring(err))
            				else
            					task.wait(12)
            				end
            			else
            				Log("Serverhop: couldn't find an available server")
            			end
            			lastCustomerSeenAt = os.clock()
            			hopping = false
            		end)
            	end
            
            	local function onOrder(want, customer)
            		if not (running and F.pz_farm == true) then return end
            		if type(want) ~= "string" or typeof(customer) ~= "Instance" then return end
            		if teamName() ~= CONFIG.TeamCashier then return end
            		if answered[customer] and os.clock() - answered[customer] < 5 then return end
            		answered[customer] = os.clock()
            		lastOrderAt = os.clock()
            		lastCustomerSeenAt = os.clock()
            		local lo = tonumber(F.pz_delay_min) or 0.7
            		local hi = math.max(lo, tonumber(F.pz_delay_max) or 1.6)
            		task.delay(lo + (hi - lo) * math.random(), function()
            			if not (running and F.pz_farm == true) or teamName() ~= CONFIG.TeamCashier then return end
            			local model = registerModel()
            			if not model then return end
            			local ok, err = pcall(Network.FireServer, Network, CONFIG.OrderMessage, customer, want, model)
            			if ok then sent += 1 else Log("OrderComplete failed: " .. tostring(err)) end
            		end)
            	end
            
            	-- =================================================================================
            	-- shared job-farm helpers (Cook / Pizza Boxer / Delivery)
            	-- =================================================================================
            	local workerGen = 0
            	local workerStatus = "Off"
            	local function alive(gen) return running and not destroyed and gen == workerGen end
            	local function wf(name) return Workspace:FindFirstChild(name) end
            
            	local function fire(name, ...)
            		local ok, err = pcall(Network.FireServer, Network, name, ...)
            		if not ok then Log(name .. " failed: " .. tostring(err)) end
            		return ok
            	end
            	local function invoke(name, ...)
            		local ok, res = pcall(Network.InvokeServer, Network, name, ...)
            		if not ok then Log(name .. " failed: " .. tostring(res)) return false end
            		return res == true
            	end
            	local function waitFor(gen, fn, timeout, step)
            		local deadline = os.clock() + timeout
            		repeat
            			local v = fn()
            			if v then return v end
            			task.wait(step or 0.1)
            		until os.clock() >= deadline or not alive(gen)
            		return fn()
            	end
            	local function isFree(part)
            		if not part or not part.Parent or part.Anchored then return false end
            		local cd = part:FindFirstChild("CurrentDragger")
            		return cd == nil or cd.Value == nil or cd.Value == LocalPlayer
            	end
            	local function moveObject(job, part, cf, keepAnchored)
            		if not part or not part.Parent or not ensureJob(job) then return false end
            		pcall(function() draggingStarted:FireServer(part) end)
            		fire("UpdateProperty", part, "Anchored", true)
            		task.wait(0.08)
            		if not ensureJob(job) then
            			fire("UpdateProperty", part, "Anchored", false)
            			return false
            		end
            		fire("UpdateProperty", part, "CFrame", cf)
            		task.wait(0.15)
            		if not keepAnchored then fire("UpdateProperty", part, "Anchored", false) end
            		return true
            	end
            	local function topOf(part, thickness)
            		return part.CFrame + Vector3.new(0, (part.Size.Y + thickness) / 2, 0)
            	end
            	local function fetchOrders()
            		local ok, data = pcall(function() return getOrders:InvokeServer() end)
            		if ok and type(data) == "table" and type(data.AllOrders) == "table" then return data.AllOrders end
            		return nil
            	end
            
            	-- =================================================================================
            	-- Cook: strictly one pizza (or bottle) at a time, character never moves
            	-- =================================================================================
            	local claimedOrders = {}
            	local function doughFrame(d)
            		local sg = d:FindFirstChild("SG")
            		return sg and sg:FindFirstChild("Frame")
            	end
            	local function hasIngredient(d, name)
            		local f = doughFrame(d)
            		return f ~= nil and f:FindFirstChild(name) ~= nil
            	end
            	local function isFlat(d) return d.Name == "Dough" and d:IsA("BasePart") and d.Size.Y ~= 1 end
            	local function isBadDough(d)
            		for _, n in ipairs({ "HasBugs", "IsBurned", "Cold" }) do
            			local v = d:FindFirstChild(n)
            			if v and v.Value == true then return true end
            		end
            		return false
            	end
            	local function ovenHasDough(oven)
            		local bottom = oven:FindFirstChild("Bottom")
            		if not bottom then return true end
            		for _, d in ipairs(wf(CONFIG.DoughFolder):GetChildren()) do
            			if d:IsA("BasePart") and d.Name == "Dough" and (d.Position - bottom.Position).Magnitude < 3.5 then return true end
            		end
            		return false
            	end
            	local function ovenDetector(oven)
            		local door = oven and oven:FindFirstChild("Door")
            		local cd = door and door:FindFirstChild("ClickDetector")
            		local det = cd and cd:FindFirstChild("Detector")
            		return (det and det:IsA("RemoteEvent")) and det or nil
            	end
            	local function setOvenOpen(gen, oven, wantOpen)
            		if not oven or not oven.Parent then return false end
            		local openVal = oven:FindFirstChild("IsOpen")
            		local cookingVal = oven:FindFirstChild("IsCooking")
            		if not openVal then return false end
            		if openVal.Value == wantOpen then return true end
            		local det = ovenDetector(oven)
            		if not det then return false end
            		for _ = 1, 2 do
            			if not alive(gen) then return false end
            			pcall(det.FireServer, det)
            			local done = waitFor(gen, function()
            				return openVal.Value == wantOpen or (not wantOpen and cookingVal and cookingVal.Value)
            			end, 1.5, 0.1)
            			if done then return true end
            		end
            		return openVal.Value == wantOpen
            	end
            	local function freeOven()
            		local closedFallback
            		for _, oven in ipairs(wf(CONFIG.Ovens):GetChildren()) do
            			local open, cooking, bottom = oven:FindFirstChild("IsOpen"), oven:FindFirstChild("IsCooking"), oven:FindFirstChild("Bottom")
            			if open and cooking and bottom and not cooking.Value and not ovenHasDough(oven) then
            				if open.Value then
            					return oven
            				elseif not closedFallback then
            					closedFallback = oven
            				end
            			end
            		end
            		return closedFallback
            	end
            	local function ovenContaining(d)
            		for _, oven in ipairs(wf(CONFIG.Ovens):GetChildren()) do
            			local bottom = oven:FindFirstChild("Bottom")
            			if bottom and (d.Position - bottom.Position).Magnitude < 4 then return oven end
            		end
            		return nil
            	end
            	local function ovenIsCookingAt(d)
            		local oven = ovenContaining(d)
            		local cooking = oven and oven:FindFirstChild("IsCooking")
            		return cooking ~= nil and cooking.Value == true
            	end
            
            	local function collectCooked(gen)
            		for _, d in ipairs(wf(CONFIG.DoughFolder):GetChildren()) do
            			if alive(gen) and isFlat(d) and hasIngredient(d, "MeltedCheese") and isFree(d) and not ovenIsCookingAt(d) then
            				local oven = ovenContaining(d)
            				if oven and oven:FindFirstChild("IsOpen") and not oven.IsOpen.Value then
            					setOvenOpen(gen, oven, true)
            				end
            				local cf
            				if isBadDough(d) then
            					cf = resolve(Workspace, CONFIG.TrashLock).CFrame
            				else
            					cf = topOf(wf(CONFIG.DoughLock), d.Size.Y)
            				end
            				if moveObject("Cook", d, cf, false) then return true end
            			end
            		end
            		return false
            	end
            
            	local function pickRawDough()
            		for _, d in ipairs(wf(CONFIG.DoughFolder):GetChildren()) do
            			if d:IsA("BasePart") and d.Name == "Dough" and d.Size.Y == 1 and isFree(d) then return d end
            		end
            		return nil
            	end
            
            	local function makePizza(gen, topping)
            		local raw = pickRawDough()
            		if not raw then return false, "No dough" end
            		local tableSpot = spotPart(CONFIG.TableSpot)
            		local tableCF = CFrame.new(tableSpot.Position + Vector3.new(0, 1, 0))
            		if not moveObject("Cook", raw, tableCF, true) then return false, "Switching to Cook..." end
            		if not invoke("SquishDough", raw) then
            			fire("UpdateProperty", raw, "Anchored", false)
            			return false, "Squish refused"
            		end
            		local flat = waitFor(gen, function()
            			for _, d in ipairs(wf(CONFIG.DoughFolder):GetChildren()) do
            				if isFlat(d) and not doughFrame(d):FindFirstChildWhichIsA("GuiObject") and (d.Position - tableSpot.Position).Magnitude < 5 and isFree(d) then
            					return d
            				end
            			end
            		end, 3, 0.1)
            		if not flat then return false, "Dough did not flatten" end
            		local list = { "TomatoSauce", "Cheese" }
            		if topping and topping ~= "" then list[#list + 1] = topping end
            		for _, ing in ipairs(list) do
            			local added = false
            			for _ = 1, 4 do
            				if not alive(gen) or not ensureJob("Cook") then task.wait(0.3) else
            					fire("AddIngredientToPizza", flat, ing)
            					if waitFor(gen, function() return hasIngredient(flat, ing) end, 1, 0.1) then added = true break end
            				end
            			end
            			if not added then return false, "Ingredient " .. ing .. " failed" end
            		end
            		local deadline = os.clock() + 30
            		while alive(gen) and os.clock() < deadline do
            			local oven = freeOven()
            			if oven then
            				if oven:FindFirstChild("IsOpen") and not oven.IsOpen.Value then
            					setOvenOpen(gen, oven, true)
            				end
            				if oven:FindFirstChild("IsOpen") and oven.IsOpen.Value then
            					local cf = topOf(oven.Bottom, flat.Size.Y)
            					if moveObject("Cook", flat, cf, false) then
            						task.wait(0.25)
            						setOvenOpen(gen, oven, false)
            						task.wait(0.25)
            						if (flat.Position - oven.Bottom.Position).Magnitude < 3.5 then return true, "In oven" end
            					end
            				end
            			else
            				collectCooked(gen)
            			end
            			task.wait(0.4)
            		end
            		return false, "No free oven"
            	end
            
            	local function makeDrink(gen)
            		local bottle
            		for _, b in ipairs(wf(CONFIG.DrinkFolder):GetChildren()) do
            			if b.Name == "MountainDew" and isFree(b) then bottle = b break end
            		end
            		if not bottle then return false, "No bottles" end
            		local spot = spotPart(CONFIG.DewSpot)
            		local cf = CFrame.new(spot.Position + Vector3.new(0, (spot.Size.Y + bottle.Size.Y) / 2, 0))
            		if not moveObject("Cook", bottle, cf, false) then return false, "Switching to Cook..." end
            		return true, "Drink sent"
            	end
            
            	local function colorsClose(a, b)
            		return math.abs(a.R - b.R) < 0.04 and math.abs(a.G - b.G) < 0.04 and math.abs(a.B - b.B) < 0.04
            	end
            
            	local function boardBonusMap()
            		local bonus = {}
            		local ordersFolder = wf(CONFIG.OrdersFolder)
            		if not ordersFolder then return bonus end
            		for _, cell in ipairs(ordersFolder:GetChildren()) do
            			local sg = cell:FindFirstChild("SG")
            			local img = sg and sg:FindFirstChild("ImageLabel")
            			local orderName = img and CONFIG.OrderIcons[img.Image]
            			if orderName then
            				local mult = 1
            				if cell:FindFirstChild("X10") or (cell:IsA("BasePart") and cell.Material == Enum.Material.Neon) then
            					mult = 10
            				elseif cell:FindFirstChild("X2") or (cell:IsA("BasePart") and (colorsClose(cell.Color, CONFIG.BonusOrderColor) or not colorsClose(cell.Color, CONFIG.NormalOrderColor))) then
            					mult = 2
            				end
            				if mult > (bonus[orderName] or 1) then
            					bonus[orderName] = mult
            				end
            			end
            		end
            		return bonus
            	end
            
            	local function orderPriorityScore(order, boardBonus)
            		local mult = tonumber(order.Multiplier) or 1
            		if mult <= 1 and boardBonus then
            			local b = boardBonus[tostring(order.Order)]
            			if b and b > mult then mult = b end
            		end
            		local score = mult
            		if order.ItemType then score += 0.5 end
            		return score
            	end
            
            	local function nextKitchenOrder()
            		local all = fetchOrders()
            		if not all then return nil end
            		local useBonus = F.pz_cook_priority_bonus == true
            		local boardBonus = useBonus and boardBonusMap() or nil
            		local best, bestScore
            		for _, o in pairs(all) do
            			local recipe = CONFIG.Recipes[tostring(o.Order)]
            			local claimedAt = claimedOrders[o.Id]
            			if o.Phase == 2 and recipe and not (claimedAt and os.clock() - claimedAt < 120) then
            				local score = useBonus and orderPriorityScore(o, boardBonus) or 1
            				if not best or score > bestScore or (score == bestScore and o.Id < best.Id) then
            					best, bestScore = o, score
            				end
            			end
            		end
            		return best
            	end
            
            	local function cookStep(gen)
            		if not ensureJob("Cook") then return "Switching to Cook..." end
            		if collectCooked(gen) then return "Collecting pizza" end
            		local order = nextKitchenOrder()
            		if not order then return "Waiting for kitchen orders" end
            		local recipe = CONFIG.Recipes[tostring(order.Order)]
            		claimedOrders[order.Id] = os.clock()
            		if recipe.drink then
            			local ok, msg = makeDrink(gen)
            			if not ok then claimedOrders[order.Id] = nil end
            			return msg
            		end
            		local ok, msg = makePizza(gen, recipe.topping)
            		if not ok then claimedOrders[order.Id] = nil end
            		return ok and ("Cooked " .. tostring(order.Order)) or msg
            	end
            
            	-- =================================================================================
            	-- Pizza Boxer: open box -> pizza -> slice -> close -> belt (character never moves)
            	-- =================================================================================
            	local function findTool(name)
            		local c = LocalPlayer.Character
            		return (c and c:FindFirstChild(name)) or LocalPlayer.Backpack:FindFirstChild(name)
            	end
            	local function ensureSlicer(gen)
            		local tool = findTool(CONFIG.Slicer)
            		if tool then return tool end
            		if not ensureJob("Pizza Boxer") then return nil end
            		fire("OpenDrawer")
            		local lying = waitFor(gen, function()
            			for _, d in ipairs(Workspace:GetDescendants()) do
            				if d:IsA("Tool") and d.Name == CONFIG.Slicer and d.Parent == Workspace then return d end
            			end
            		end, 3, 0.2)
            		if lying then fire("AddPizzaToBackpack", lying) end
            		return waitFor(gen, function() return findTool(CONFIG.Slicer) end, 3, 0.2)
            	end
            
            	local function boxerStep(gen)
            		if not ensureJob("Pizza Boxer") then return "Switching to Pizza Boxer..." end
            		local room = wf(CONFIG.BoxingRoom)
            		for _, d in ipairs(room:GetChildren()) do
            			if d.Name == "Dew" and isFree(d) then
            				local belt = resolve(Workspace, CONFIG.DewBelt)
            				if moveObject("Pizza Boxer", d, topOf(belt, d.Size.Y), false) then return "Drink to belt" end
            			end
            		end
            		local pizza
            		for _, z in ipairs(room:GetChildren()) do
            			if z.Name == "Pizza" and isFree(z) then pizza = z break end
            		end
            		if not pizza then return "Waiting for pizza" end
            		local box
            		for _, b in ipairs(wf(CONFIG.BoxFolder):GetChildren()) do
            			if b.Name == "BoxClosed" and b:FindFirstChild("Logo") and b:FindFirstChild("HasPizzaInside")
            				and not b.HasPizzaInside.Value and not b:GetAttribute("WasClosed") and isFree(b) then
            				box = b break
            			end
            		end
            		if not box then return "Waiting for boxes" end
            
            		local tbl = wf(CONFIG.BoxingTable)
            		local spotCF = tbl.CFrame * CFrame.new(3, 0, 0) + Vector3.new(0, (tbl.Size.Y + box.Size.Y) / 2, 0)
            		if not moveObject("Pizza Boxer", box, spotCF, true) then return "Switching to Pizza Boxer..." end
            		if not ensureJob("Pizza Boxer") or not invoke("OpenBox", box) then
            			fire("UpdateProperty", box, "Anchored", false)
            			return "OpenBox refused"
            		end
            		local open = waitFor(gen, function()
            			for _, b in ipairs(wf(CONFIG.BoxFolder):GetChildren()) do
            				if b.Name == "BoxOpen" and (b.Position - spotCF.Position).Magnitude < 5 then return b end
            			end
            		end, 3, 0.1)
            		if not open then return "Box did not open" end
            
            		local placed = false
            		for _ = 1, 3 do
            			if not alive(gen) then return "Stopped" end
            			if ensureJob("Pizza Boxer") and pizza.Parent then
            				pcall(function() draggingStarted:FireServer(pizza) end)
            				fire("UpdateProperty", pizza, "Anchored", true)
            				task.wait(0.08)
            				fire("UpdateProperty", pizza, "CFrame", open.CFrame:ToWorldSpace(CFrame.new(0, -2, 0)))
            				fire("UpdateProperty", open, "Anchored", true)
            				fire("AssignPizzaToBox", open, pizza)
            				if waitFor(gen, function() return open.Pizza.Value == pizza end, 1.5, 0.1) then placed = true break end
            			else
            				task.wait(0.3)
            			end
            		end
            		if not placed then
            			fire("UpdateProperty", pizza, "Anchored", false)
            			return "Pizza not placed"
            		end
            
            		local slicer = ensureSlicer(gen)
            		local _, hum = character()
            		if not slicer or not hum then return "No Pizza Slicer" end
            		hum:EquipTool(slicer)
            		waitFor(gen, function() return LocalPlayer.Character and LocalPlayer.Character:FindFirstChild(CONFIG.Slicer) end, 2, 0.1)
            		for _ = 1, 3 do
            			if open.IsSliced.Value then break end
            			if ensureJob("Pizza Boxer") then fire("SlicePizza", open, math.random(1, 50000)) end
            			waitFor(gen, function() return open.IsSliced.Value end, 1.2, 0.1)
            		end
            		if not open.IsSliced.Value then
            			hum:UnequipTools()
            			return "Slice failed"
            		end
            
            		local before = {}
            		for _, b in ipairs(wf(CONFIG.BoxFolder):GetChildren()) do before[b] = true end
            		local openPos = open.Position
            		for _ = 1, 2 do
            			if ensureJob("Pizza Boxer") then fire("CloseBox", open) end
            			if waitFor(gen, function() return not open.Parent end, 1.5, 0.1) then break end
            		end
            		local closed = waitFor(gen, function()
            			for _, b in ipairs(wf(CONFIG.BoxFolder):GetChildren()) do
            				if not before[b] and b.Name == "BoxClosed" and b:FindFirstChild("HasPizzaInside") and (b.Position - openPos).Magnitude < 8 then return b end
            			end
            		end, 4, 0.1)
            		hum:UnequipTools()
            		if not closed then return "Closed box not found" end
            		local belt = resolve(Workspace, CONFIG.BoxBelt)
            		if not moveObject("Pizza Boxer", closed, topOf(belt, closed.Size.Y), false) then return "Switching to Pizza Boxer..." end
            		return "Boxed a pizza"
            	end
            
            	-- =================================================================================
            	-- Delivery: pick up all orders for the same house, tp 7 studs out, walk onto porch
            	-- =================================================================================
            	local deliveryFails = {}
            	local function resolveHouse(h)
            		if typeof(h) == "Instance" then return h end
            		return wf(CONFIG.Houses):FindFirstChild(tostring(h))
            	end
            	local function ownTool(tool)
            		return tool.Parent == LocalPlayer.Backpack or tool.Parent == LocalPlayer.Character
            	end
            	local function porchOf(house)
            		local cu = house and house:FindFirstChild("CurrentUpgrade")
            		cu = cu and cu.Value
            		return cu and cu:FindFirstChild("GivePizza")
            	end
            	local function porchApproachCF(porch, houseModel)
            		local rv = Vector3.new(porch.CFrame.RightVector.X, 0, porch.CFrame.RightVector.Z)
            		local outDir
            		if rv.Magnitude > 0.01 then
            			outDir = rv.Unit
            		elseif houseModel then
            			local away = Vector3.new(porch.Position.X - houseModel:GetPivot().Position.X, 0, porch.Position.Z - houseModel:GetPivot().Position.Z)
            			outDir = away.Magnitude > 0.01 and away.Unit or Vector3.new(0, 0, 1)
            		else
            			outDir = Vector3.new(0, 0, 1)
            		end
            		local standPos = porch.Position + outDir * 7 + Vector3.new(0, 3, 0)
            		local lookTarget = Vector3.new(porch.Position.X, standPos.Y, porch.Position.Z)
            		return CFrame.lookAt(standPos, lookTarget)
            	end
            
            	local function deliveryStep(gen)
            		if not ensureJob("Delivery") then return "Switching to Delivery..." end
            		local all = fetchOrders()
            		if not all then return "No order data" end
            
            		local usableOrders = {}
            		local best
            		for _, o in pairs(all) do
            			local tool = o.Object
            			if o.Phase == 5 and typeof(tool) == "Instance" and tool:IsA("Tool") and tool.Parent ~= nil then
            				local failedAt = deliveryFails[tool]
            				local usable = ownTool(tool) or tool.Parent == Workspace
            				if usable and not (failedAt and os.clock() - failedAt.t < 45 and failedAt.n >= 2) then
            					usableOrders[#usableOrders + 1] = o
            					local bestOwned = best and ownTool(best.Object)
            					local curOwned = ownTool(tool)
            					if not best or (curOwned and not bestOwned) or (curOwned == bestOwned and o.Id < best.Id) then
            						best = o
            					end
            				end
            			end
            		end
            		if not best then return "Waiting for orders to deliver" end
            
            		local targetHouseKey = best.House
            		local houseModel = resolveHouse(targetHouseKey)
            		local porch = porchOf(houseModel)
            		if not porch then return "Porch not found" end
            
            		local houseOrders = {}
            		for _, o in ipairs(usableOrders) do
            			if o.House == targetHouseKey then
            				houseOrders[#houseOrders + 1] = o
            			end
            		end
            		table.sort(houseOrders, function(a, b) return a.Id < b.Id end)
            
            		local readyTools = {}
            		for _, o in ipairs(houseOrders) do
            			local tool = o.Object
            			if tool.Parent == Workspace then
            				fire("AddPizzaToBackpack", tool)
            				if waitFor(gen, function() return ownTool(tool) end, 3, 0.1) then
            					readyTools[#readyTools + 1] = tool
            				else
            					local f = deliveryFails[tool] or { n = 0, t = 0 }
            					deliveryFails[tool] = { n = f.n + 1, t = os.clock() }
            				end
            			elseif ownTool(tool) then
            				readyTools[#readyTools + 1] = tool
            			end
            		end
            		if #readyTools == 0 then return "Pickup failed" end
            
            		local approachCF = porchApproachCF(porch, houseModel)
            		teleport(approachCF)
            		task.wait(0.15)
            
            		local deliveredCount = 0
            		for idx, tool in ipairs(readyTools) do
            			if not alive(gen) then return "Stopped" end
            			if tool.Parent and ownTool(tool) then
            				local _, hum, root = character()
            				if not hum or not root then return "No character" end
            				if (root.Position - porch.Position).Magnitude > 25 then
            					teleport(approachCF)
            					task.wait(0.15)
            				end
            				if tool.Parent ~= LocalPlayer.Character then hum:EquipTool(tool) end
            				waitFor(gen, function() return tool.Parent == LocalPlayer.Character end, 1.5, 0.1)
            
            				local nextMoveAt = 0
            				local retriedApproach = false
            				local startAt = os.clock()
            				local delivered = waitFor(gen, function()
            					if not tool.Parent or not ownTool(tool) then return true end
            					local _, h, r = character()
            					if h and r then
            						if tool.Parent ~= LocalPlayer.Character then h:EquipTool(tool) end
            						local dist = (r.Position - porch.Position).Magnitude
            						if dist > 25 then
            							teleport(approachCF)
            							nextMoveAt = 0
            						elseif dist <= 2.5 and not retriedApproach and os.clock() - startAt > 2.5 then
            							retriedApproach = true
            							h:MoveTo(approachCF.Position)
            							task.wait(0.5)
            							nextMoveAt = 0
            						elseif os.clock() >= nextMoveAt then
            							h:MoveTo(porch.Position)
            							nextMoveAt = os.clock() + 0.35
            						end
            					end
            					return false
            				end, 10, 0.15)
            
            				if delivered then
            					deliveredCount += 1
            					deliveryFails[tool] = nil
            					if idx < #readyTools then
            						local _, h = character()
            						if h then
            							h:MoveTo(approachCF.Position)
            						end
            						waitFor(gen, function()
            							local _, _, r2 = character()
            							return r2 and (r2.Position - porch.Position).Magnitude >= 5
            						end, 1.8, 0.1)
            						task.wait(0.6)
            					end
            				else
            					local f = deliveryFails[tool] or { n = 0, t = 0 }
            					deliveryFails[tool] = { n = f.n + 1, t = os.clock() }
            				end
            			end
            		end
            
            		if deliveredCount > 0 then
            			return ("Delivered %d to %s"):format(deliveredCount, tostring(targetHouseKey))
            		end
            		return "Delivery timed out"
            	end
            
            	-- single worker thread for the three job farms (priority Cook > Boxer > Delivery)
            	local function runWorker(gen)
            		while alive(gen) do
            			local mode
            			if F.pz_cook_farm == true then mode = cookStep
            			elseif F.pz_boxer_farm == true then mode = boxerStep
            			elseif F.pz_delivery_farm == true then mode = deliveryStep end
            			if mode and teamName() ~= CONFIG.TeamManager and not claiming then
            				local ok, status = pcall(mode, gen)
            				if ok then
            					workerStatus = status or "Working"
            				else
            					workerStatus = "Error: " .. tostring(status)
            					Log(workerStatus)
            					task.wait(1)
            				end
            				task.wait(0.15)
            			else
            				workerStatus = mode and "Manager - farm paused" or "Off"
            				task.wait(0.4)
            			end
            		end
            	end
            
            	-- =================================================================================
            	-- paycheck auto-collect
            	-- =================================================================================
            	local lastPaycheckAt = -math.huge
            	local function tryCollectPaycheck()
            		if F.pz_auto_paycheck ~= true then return end
            		if os.clock() - lastPaycheckAt < 3 then return end
            		local pg = LocalPlayer:FindFirstChild("PlayerGui")
            		local guiTop = pg and pg:FindFirstChild("GuiTop")
            		local paycheck = guiTop and guiTop:FindFirstChild("Paycheck")
            		local cashOut = paycheck and paycheck:FindFirstChild("CashOut")
            		if paycheck and paycheck:IsA("GuiObject") and paycheck.Visible and cashOut and cashOut:IsA("GuiButton") and cashOut.Visible then
            			lastPaycheckAt = os.clock()
            			if type(firesignal) == "function" then
            				pcall(firesignal, cashOut.MouseButton1Click)
            				pcall(firesignal, cashOut.Activated)
            			elseif type(getconnections) == "function" then
            				for _, sig in ipairs({ cashOut.MouseButton1Click, cashOut.Activated }) do
            					local ok, list = pcall(getconnections, sig)
            					if ok and type(list) == "table" then
            						for _, c in ipairs(list) do
            							pcall(function() c:Fire() end)
            						end
            					end
            				end
            			end
            		end
            	end
            
            	-- =================================================================================
            	-- main tick (status, manager chair, cashier, paycheck, camera)
            	-- =================================================================================
            	local farmWas = false
            	local hopToggleWas = false
            	local acc = 0
            	local function tickStep()
            		local targetZoom = tonumber(F.pz_cam_max_zoom)
            		if targetZoom and LocalPlayer.CameraMaxZoomDistance ~= targetZoom then
            			LocalPlayer.CameraMaxZoomDistance = targetZoom
            		end
            		tryCollectPaycheck()
            
            		local team = teamName()
            		local mgrBusy, mgrPlayer = managerOccupied()
            		if F.pz_mgr_auto == true and not claiming and team ~= CONFIG.TeamManager and not mgrBusy
            			and os.clock() - lastClaim > claimCooldown() then
            			claimNow(false)
            		end
            
            		local farm = F.pz_farm == true
            		local cookFarm = F.pz_cook_farm == true
            		local boxerFarm = F.pz_boxer_farm == true
            		local deliveryFarm = F.pz_delivery_farm == true
            		local shopOn = F.pz_cashier_serverhop == true
            		if farm ~= farmWas then
            			farmWas = farm
            			if farm then
            				resetStats()
            				lastCustomerSeenAt = os.clock()
            			end
            		end
            		if shopOn ~= hopToggleWas then
            			hopToggleWas = shopOn
            			if shopOn then lastCustomerSeenAt = os.clock() end
            		end
            
            		local status, color = "Off", nil
            		if claiming then
            			status = "Taking Manager chair..."
            		elseif team == CONFIG.TeamManager then
            			status = (farm or cookFarm or boxerFarm or deliveryFarm) and "Manager - farm paused" or "Off"
            		elseif cookFarm or boxerFarm or deliveryFarm then
            			status = workerStatus
            		elseif farm then
            			if team ~= CONFIG.TeamCashier then
            				changeJob(CONFIG.TeamCashier)
            				lastCustomerSeenAt = os.clock()
            				status = "Switching to Cashier..."
            			else
            				local _, hum, root = character()
            				local requestedRegister = registerWithReadyCustomer()
            				if F.pz_legit == true then
            					if requestedRegister then
            						activeRegisterIndex = requestedRegister
            						local stand = CONFIG.Registers[activeRegisterIndex][3]
            						if hum and root and (root.Position - stand).Magnitude > 3.5 then
            							hum:MoveTo(Vector3.new(stand.X, root.Position.Y, stand.Z))
            						end
            					end
            				elseif F.pz_farm_stand ~= false then
            					activeRegisterIndex = (F.pz_register or 0) + 1
            					local _, stand = registerModel()
            					if root and stand and (root.Position - stand).Magnitude > 12 then teleport(CFrame.new(stand)) end
            				end
            				startNearestCustomerConversation()
            				if requestedRegister then
            					lastCustomerSeenAt = os.clock()
            				end
            				if shopOn and not hopping and os.clock() - lastCustomerSeenAt >= CONFIG.ServerHopNoCustomerSeconds then
            					serverHop()
            				end
            				status = hopping and "Serverhopping..."
            					or (F.pz_legit == true and (requestedRegister and "Legit farming" or "Legit waiting")
            					or ((os.clock() - lastOrderAt < 45) and "Farming" or "Waiting for customers"))
            			end
            		end
            
            		infoJob(team ~= "" and team or "-")
            		infoManager(team == CONFIG.TeamManager and ("you (" .. claimNote .. ")")
            			or (mgrBusy and mgrPlayer and mgrPlayer.Name or ("vacant (" .. claimNote .. ")")))
            		infoCoins(('%d'):format(money()))
            		infoCandy(('%d'):format(candyCanes()))
            		infoFarm(status, color)
            		infoJobFarm(cookFarm and "Cook" or (boxerFarm and "Pizza Boxer" or (deliveryFarm and "Delivery" or "Off")))
            		local done = math.max(0, orders() - baseOrders)
            		infoOrders(("%d sent / %d counted"):format(sent, done))
            		infoMoney(("%+d"):format(money() - baseMoney))
            		local elapsed = os.clock() - t0
            		infoRate(farm and elapsed > 30 and ("%d"):format(done / (elapsed / 3600)) or "-")
            	end
            
            	-- =================================================================================
            	-- lifecycle
            	-- =================================================================================
            	local snowballFiring = false
            	local function stop()
            		running = false
            		workerGen += 1
            		LocalPlayer.CameraMaxZoomDistance = defaultCamMaxZoom
            		for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
            		table.clear(conns)
            	end
            	local function start()
            		if running then return end
            		running = true
            		farmWas = false
            		hopToggleWas = false
            		lastCustomerSeenAt = os.clock()
            		workerGen += 1
            		local gen = workerGen
            		task.spawn(runWorker, gen)
            		hold(connect(RunService.Heartbeat, function(dt)
            			acc += dt
            			if acc < 0.5 then return end
            			acc = 0
            			tickStep()
            		end))
            		hold(connect(orderEvent.OnClientEvent, onOrder))
            		if dialogRemote and dialogRemote:IsA("RemoteEvent") then
            			hold(connect(dialogRemote.OnClientEvent, selectCorrectCustomerResponse))
            		end
            		hold(connect(UserInputService.InputBegan, function(input, processed)
            			if processed or F.pz_snowball_fast ~= true or input.UserInputType ~= Enum.UserInputType.MouseButton1 or snowballFiring then return end
            			snowballFiring = true
            			task.spawn(function()
            				while running and snowballFiring and F.pz_snowball_fast == true do
            					local c = LocalPlayer.Character
            					local snowball = c and c:FindFirstChild("Snowball")
            					local clicked = snowball and snowball:FindFirstChild("Clicked")
            					if clicked and clicked:IsA("RemoteEvent") then pcall(clicked.FireServer, clicked, Mouse.Hit.Position) end
            					task.wait(0.08)
            				end
            			end)
            		end))
            		hold(connect(UserInputService.InputEnded, function(input)
            			if input.UserInputType == Enum.UserInputType.MouseButton1 then snowballFiring = false end
            		end))
            		hold(connect(LocalPlayer.Idled, function()
            			if F.pz_afk ~= true then return end
            			local ok, vu = pcall(function() return game:GetService("VirtualUser") end)
            			if ok and vu then pcall(function() vu:CaptureController() vu:ClickButton2(Vector2.new()) end) end
            		end))
            		Log("started (" .. CONFIG.Version .. ")")
            	end
            
            	return {
            		version = CONFIG.Version,
            		setEnabled = function(on)
            			if destroyed then return end
            			if on then start() else stop() end
            		end,
            		destroy = function()
            			if destroyed then return end
            			stop()
            			destroyed = true
            		end,
            	}
            end
        ]==]
    },
}
--/modules !end

--//service
if not game:IsLoaded() then
    game.Loaded:Wait()
end
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local CAS = game:GetService("ContextActionService")
local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local LocalPlayer = Players.LocalPlayer
    or (function()
        Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
        return Players.LocalPlayer
    end)()
local Camera = workspace.CurrentCamera

local req = request or http_request or (syn and syn.request)
local mouserel = mousemoverel or (syn and syn.mousemoverel)
local loadstr = loadstring or load
local hasDrawing = Drawing ~= nil and pcall(function()
    return Drawing.new
end) and type(Drawing.new) == "function"
local fs = {
    write = writefile,
    read = readfile,
    isfile = isfile,
    isfolder = isfolder,
    mk = makefolder,
    list = listfiles,
    del = delfile,
}
local fsOk = fs.write and fs.read and fs.isfile and fs.isfolder and fs.mk and fs.list and fs.del and true or false

local genv = (getgenv and getgenv()) or _G
-- mobile block: Flow Executor (PC) only
if UIS.TouchEnabled and not UIS.KeyboardEnabled then
    task.spawn(function()
        local msg = "flowed.cats\nHub does not support mobile devices\nFlow Executor (PC) only"
        local ok = pcall(function()
            local g = Instance.new("ScreenGui")
            g.Name = "FlowedMobileBlock"
            g.IgnoreGuiInset = true
            g.DisplayOrder = 10010
            g.ResetOnSpawn = false
            g.Parent = (gethui and gethui()) or game:GetService("CoreGui")
            local f = Instance.new("Frame")
            f.Size = UDim2.fromScale(1, 1)
            f.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
            f.Parent = g
            local t = Instance.new("TextLabel")
            t.Size = UDim2.fromScale(1, 1)
            t.BackgroundTransparency = 1
            t.TextColor3 = Color3.new(1, 1, 1)
            t.Font = Enum.Font.GothamBold
            t.TextScaled = true
            t.Text = msg
            t.Parent = f
            task.wait(6)
            g:Destroy()
        end)
        if not ok then
            warn("[flowed.cats] " .. msg:gsub("\n", " | "))
        end
        pcall(function()
            LocalPlayer:Kick(msg)
        end)
    end)
    return
end
local setId = setthreadidentity or setidentity or set_thread_identity
local getId = getthreadidentity or getidentity or get_thread_identity
local realRequire = require
genv.__flowedRequire = function(m)
    if not (setId and getId) then return realRequire(m) end
    local prev = getId()
    pcall(setId, 2)
    local ok, res = pcall(realRequire, m)
    pcall(setId, prev)
    if not ok then error(res, 0) end
    return res
end
local PLACE_ID = tonumber(genv.FlowedPlaceId) or game.PlaceId

local function safeFileName(s)
    s = tostring(s or "Module"):gsub("[^%w%._%-]+", "_")
    return s ~= "" and s or "Module"
end
local function configPath(moduleName, configName)
    return CONFIG.Folder .. "/" .. tostring(PLACE_ID) .. "/" .. safeFileName(moduleName) .. "/" .. safeFileName(configName or "default") .. ".cfg"
end

local function log(msg)
    print("[flowed.cats] " .. tostring(msg))
end
local function isUrl(u)
    return type(u) == "string" and u:match("^https?://") ~= nil and not u:find("PUT_")
end

-- re-execute safe: tear down the previous instance first (old name too)
for _, k in ipairs({ "flowedwtf", "flowedcats" }) do
    if genv[k] and genv[k].Unload then
        pcall(genv[k].Unload)
    end
    genv[k] = nil
end
do -- sweep leftovers of a previous run that could not unload itself (older build, error during unload)
    local roots = {}
    pcall(function()
        if gethui then roots[#roots + 1] = gethui() end
    end)
    pcall(function()
        roots[#roots + 1] = game:GetService("CoreGui")
    end)
    pcall(function()
        local lp = game:GetService("Players").LocalPlayer
        roots[#roots + 1] = lp and lp:FindFirstChildOfClass("PlayerGui")
    end)
    for _, root in ipairs(roots) do
        for _, child in ipairs(root:GetChildren()) do
            if child:IsA("ScreenGui") and (child.Name == CONFIG.Name or child.Name == "FlowedSettingsLayer") then
                pcall(function()
                    child:Destroy()
                end)
            end
        end
    end
end

local conns, cleanups = {}, {}
local function track(c)
    conns[#conns + 1] = c
    return c
end

local function httpGet(url)
    local ok, body = pcall(function()
        return game:HttpGet(url)
    end)
    if ok and type(body) == "string" and #body > 0 then
        return body
    end
    if req then
        local ok2, r = pcall(req, { Url = url, Method = "GET" })
        if ok2 and r and r.StatusCode == 200 and r.Body and #r.Body > 0 then
            return r.Body
        end
    end
    return nil
end
--//service end

--//error-layer
local lastErr = {}
local function report(tag, msg, trace)
    msg = tostring(msg)
    local key, now = tag .. "|" .. msg, os.clock()
    if lastErr[key] and now - lastErr[key] < 3 then
        return
    end
    lastErr[key] = now
    warn(("[flowed.cats][%s] %s%s"):format(tag, msg, trace and trace ~= "" and ("\n" .. trace) or ""))
end
local function errHandler(e)
    return { msg = tostring(e), trace = debug.traceback("", 2) }
end
local function try(tag, fn, ...)
    local r = table.pack(xpcall(fn, errHandler, ...))
    if r[1] then
        return true, table.unpack(r, 2, r.n)
    end
    report(tag, r[2].msg, r[2].trace)
    return false, r[2].msg
end
local function guard(tag, fn)
    if type(fn) ~= "function" then
        return fn
    end
    return function(...)
        local r = table.pack(xpcall(fn, errHandler, ...))
        if r[1] then
            return table.unpack(r, 2, r.n)
        end
        report(tag, r[2].msg, r[2].trace)
    end
end
--//error-layer end

--//generic-features
local ACCENT = Color3.fromRGB(125, 142, 64)
local F = {
    esp_enable = false,
    esp_skeleton = true,
    esp_highlight = true,
    esp_box = true,
    esp_team = true,
    esp_names = true,
    esp_dist = true,
    esp_vis_check = false,
    esp_max_dist = 450,
    esp_box_style = 0,
    esp_box_color = ACCENT,
    esp_skel_color = ACCENT,
    esp_text_color = Color3.new(1, 1, 1),
    esp_hl_fill = ACCENT,
    esp_hl_outline = ACCENT,
    aim_enable = false,
    aim_team = true,
    aim_wall = true,
    aim_smooth = 0.35,
    fov_enable = true,
    fov_color = ACCENT,
    fov_size = 120,
    fov_style = 0,
    aim_part = 0,
    aim_type = 0,
    aim_key = "",
    aim_key_type = 2,
    aim_exceptions = {},
    hitbox_enable = false,
    hitbox_size = 10,
    hitbox_part = "HumanoidRootPart",
    hitbox_transp = 1,
    aspect_enable = false,
    aspect_x = 1,
    aspect_y = 1,
    view_fov_enable = false,
    view_fov = 70,
    menu_key = CONFIG.MenuKey,
}
local KEYS, KEYSET = {}, {}
local Controls, Pending, ModOn = {}, {}, {}
local currentConfigModule = "Global"

local function reg(key, default)
    if F[key] == nil then
        F[key] = default
    end
    if key:sub(1, 1) ~= "_" and not KEYSET[key] then
        KEYSET[key] = true
        KEYS[#KEYS + 1] = key
    end
end
for k in pairs(F) do
    reg(k)
end

local function bindControl(key, setFn)
    Controls[key] = setFn
    local p = Pending[key]
    if p ~= nil then
        Pending[key] = nil
        pcall(setFn, p)
    end
end

local function enumItem(kind, name)
    local ok, v = pcall(function()
        return Enum[kind][name]
    end)
    return ok and v or nil
end
local function bindName(s)
    if not s or s == "" then
        return "none"
    end
    local kind, name = s:match("^(%w+):(%w+)$")
    if not kind then
        return "none"
    end
    if kind == "UserInputType" then
        local n = name:gsub("MouseButton", "Mouse ")
        return n
    end
    return name
end
local function bindDown(s)
    if not s or s == "" then
        return false
    end
    local kind, name = s:match("^(%w+):(%w+)$")
    if kind == "KeyCode" then
        local kc = enumItem("KeyCode", name)
        return kc ~= nil and UIS:IsKeyDown(kc)
    end
    if kind == "UserInputType" then
        local ut = enumItem("UserInputType", name)
        return ut ~= nil and UIS:IsMouseButtonPressed(ut)
    end
    return false
end
local function bindMatches(input, s)
    if not s or s == "" then
        return false
    end
    local kind, name = s:match("^(%w+):(%w+)$")
    local item = kind and enumItem(kind, name)
    if not item then
        return false
    end
    if kind == "KeyCode" then
        return input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == item
    end
    return input.UserInputType == item
end
local function inputToBind(i)
    if i.UserInputType == Enum.UserInputType.Keyboard then
        if i.KeyCode == Enum.KeyCode.Escape then
            return ""
        end
        return "KeyCode:" .. i.KeyCode.Name
    end
    if i.UserInputType == Enum.UserInputType.MouseButton2 or i.UserInputType == Enum.UserInputType.MouseButton3 then
        return "UserInputType:" .. i.UserInputType.Name
    end
    return nil
end

-- filesystem: folders, legacy migration, assets
local Assets = {}
local function ensureDirs()
    if not fsOk then
        return false
    end
    for _, p in ipairs({ CONFIG.Folder, CONFIG.Folder .. "/" .. tostring(PLACE_ID), CONFIG.Folder .. "/assets" }) do
        if not fs.isfolder(p) then
            pcall(fs.mk, p)
        end
    end
    return true
end
local function legacyCopy(rel)
    local from, to = CONFIG.LegacyFolder .. "/" .. rel, CONFIG.Folder .. "/" .. rel
    if fs.isfile(from) and not fs.isfile(to) then
        pcall(function()
            fs.write(to, fs.read(from))
        end)
    end
end
local function migrateLegacy()
    if not (ensureDirs() and fs.isfolder(CONFIG.LegacyFolder)) then
        return
    end
    legacyCopy("ui.cfg")
    legacyCopy("assets/Icon.png")
    local dir = CONFIG.LegacyFolder .. "/configs"
    if fs.isfolder(dir) then
        local ok, files = pcall(fs.list, dir)
        if ok then
            for _, p in ipairs(files) do
                local n = p:match("([^/\\]+%.cfg)$")
                if n then
                    legacyCopy("configs/" .. n)
                end
            end
        end
    end
end
local function loadAssets()
    if not (ensureDirs() and getcustomasset) then
        log("assets: executor has no filesystem/getcustomasset, skipping")
        return
    end
    migrateLegacy()
    for name, url in pairs(ASSETS) do
        local path = CONFIG.Folder .. "/assets/" .. name .. ".png"
        if isUrl(url) then
            local body = httpGet(url)
            if body then
                pcall(fs.write, path, body)
            elseif not fs.isfile(path) then
                log("assets: download failed for " .. name)
            end
        else
            log("assets: url for '" .. name .. "' is not set")
        end
        if fs.isfile(path) then
            local ok, id = pcall(getcustomasset, path)
            if ok then
                Assets[name] = id
            end
        end
    end
end

-- modules: compile everything first (syntax errors are reported, never fatal)
local Registry = {} -- PlaceId -> { entry, factory, err }
local function compileModules()
    for pid, entry in pairs(MODULES) do
        local rec = { pid = pid, entry = entry }
        Registry[pid] = rec
        if not loadstr then
            rec.err = "executor has no loadstring"
            report(entry.Name, rec.err)
        else
            local fn, e = loadstr("local require=__flowedRequire;" .. entry.Source, "=" .. entry.Name)
            if not fn then
                rec.err = "compile error: " .. tostring(e)
                report(entry.Name, rec.err)
            else
                local ok, factory = try(entry.Name, fn)
                if ok and type(factory) == "function" then
                    rec.factory = factory
                else
                    rec.err = ok and "module chunk must return function(ctx)" or tostring(factory)
                    if ok then
                        report(entry.Name, rec.err)
                    end
                end
            end
        end
    end
end

-- =====================================================================================
-- UI toolkit (layout 1:1 with flowed_wtf.rbxmx)
-- =====================================================================================
local T = {
    bg = Color3.fromRGB(25, 25, 25),
    bar = Color3.fromRGB(20, 20, 20),
    deep = Color3.fromRGB(15, 15, 15),
    col = Color3.fromRGB(20, 20, 20),
    panel = Color3.fromRGB(30, 30, 30),
    el = Color3.fromRGB(35, 35, 35),
    body = Color3.fromRGB(26, 26, 26),
    line = Color3.fromRGB(45, 45, 45),
    inactive = Color3.fromRGB(65, 65, 65),
    accent = ACCENT,
    text = Color3.new(1, 1, 1),
    dim = Color3.fromRGB(160, 160, 160),
    sub = Color3.fromRGB(125, 125, 125),
    line2 = Color3.fromRGB(30, 30, 30),
    err = Color3.fromRGB(200, 80, 80),
    -- flowed.cats v3 layout tokens
    card = Color3.fromRGB(30, 30, 30), -- sidebar / content / section card
    cardBody = Color3.fromRGB(35, 35, 35), -- section body
    tab = Color3.fromRGB(35, 35, 35), -- sidebar tab button
    ctl = Color3.fromRGB(44, 44, 44), -- controls placed on a section body
    text2 = Color3.fromRGB(240, 240, 240),
}
local ALIGN_L, ALIGN_R, ALIGN_C = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right, Enum.TextXAlignment.Center
local AUTO_Y = Enum.AutomaticSize.Y
local TW_FAST = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function new(class, props, parent)
    local o = Instance.new(class)
    if o:IsA("GuiObject") then
        o.BorderSizePixel = 0
    end
    for k, v in pairs(props or {}) do
        o[k] = v
    end
    if parent then
        o.Parent = parent
    end
    return o
end
local UI_FLAT = true -- v3 look: square corners everywhere (false = previous rounded look)
local function corner(p, r)
    return new("UICorner", { CornerRadius = UDim.new(0, UI_FLAT and 0 or (r or 5)) }, p)
end
local function corner4(p, tl, tr, bl, br) -- per-corner radii (new UICorner properties), falls back to the max
    if UI_FLAT then
        tl, tr, bl, br = 0, 0, 0, 0
    end
    local c = new("UICorner", { CornerRadius = UDim.new(0, math.max(tl, tr, bl, br)) }, p)
    pcall(function()
        c.TopLeftRadius, c.TopRightRadius = UDim.new(0, tl), UDim.new(0, tr)
        c.BottomLeftRadius, c.BottomRightRadius = UDim.new(0, bl), UDim.new(0, br)
    end)
    return c
end
local function stroke(p, col, tr)
    return new("UIStroke", {
        Color = col or T.line,
        Thickness = 1,
        Transparency = tr or 0.1,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, p)
end
local function pad(p, l, t, r, b)
    return new("UIPadding", {
        PaddingLeft = UDim.new(0, l),
        PaddingTop = UDim.new(0, t),
        PaddingRight = UDim.new(0, r),
        PaddingBottom = UDim.new(0, b),
    }, p)
end
local function setFont(obj, url, weight, style, fallback)
    if fallback then
        obj.Font = fallback
    end
    pcall(function()
        obj.FontFace = Font.new(url, weight or Enum.FontWeight.Regular, style or Enum.FontStyle.Normal)
    end)
end
local ARIAL = "rbxasset://fonts/families/Arial.json"
local TITLE_FONT = "rbxassetid://12187365977"

local FONT_V2 = "rbxassetid://12187373592"
local function lbl(props, parent)
    local d = {
        BackgroundTransparency = 1,
        TextColor3 = T.text,
        Font = Enum.Font.Arial,
        TextSize = 14,
        TextXAlignment = ALIGN_L,
    }
    for k, v in pairs(props) do
        d[k] = v
    end
    return new("TextLabel", d, parent)
end
local function shadow(parent, props)
    local ok, s = pcall(Instance.new, "UIShadow")
    if not ok or not s then
        return nil
    end
    for k, v in pairs(props) do
        pcall(function()
            s[k] = v
        end)
    end
    s.Parent = parent
    return s
end

local gui = new("ScreenGui", {
    Name = CONFIG.Name,
    ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 10001,
    IgnoreGuiInset = true,
})
if syn and syn.protect_gui then
    pcall(syn.protect_gui, gui)
end
local parentOk = pcall(function()
    gui.Parent = (gethui and gethui()) or game:GetService("CoreGui")
end)
if not parentOk or not gui.Parent then
    gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
end

local Menu = { open = false, ready = false }
local captureFn = nil -- keybind capture, consumed by the global InputBegan below
local savedMouseBehavior = UIS.MouseBehavior
local savedMouseIconEnabled = UIS.MouseIconEnabled
local mouseUnlocked = false

-- shared drag handler for sliders / color picker (screen-space mouse position)
local activeDrag = nil
local function uiMousePosition()
    local p = UIS:GetMouseLocation()
    local inset = GuiService:GetGuiInset()
    return Vector2.new(p.X - inset.X, p.Y - inset.Y)
end
track(UIS.InputChanged:Connect(function(i)
    if activeDrag and i.UserInputType == Enum.UserInputType.MouseMovement then
        activeDrag(uiMousePosition())
    end
end))
track(UIS.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 then
        activeDrag = nil
    end
end))
local function beginDrag(fn)
    activeDrag = fn
    fn(uiMousePosition())
end

-- font independent chevron (two rotated bars): open = pointing down, closed = pointing right
local function chevron(parent, open)
    local box = new("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -8, 0.5, 0),
        Size = UDim2.fromOffset(12, 12),
        BackgroundTransparency = 1,
        Rotation = open and 0 or -90,
    }, parent)
    for _, b in ipairs({ { 3.5, 45 }, { 8.5, -45 } }) do
        corner(
            new("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromOffset(b[1], 5.5),
                Size = UDim2.fromOffset(8, 2),
                Rotation = b[2],
                BackgroundColor3 = T.dim,
            }, box),
            1
        )
    end
    return function(o)
        TweenService:Create(box, TW_FAST, { Rotation = o and 0 or -90 }):Play()
    end
end

-- tag = module / area name used in console errors
local function makeSection(scroll, tag)
    local S, order = {}, 0
    local function nextOrder()
        order += 1
        return order
    end
    local function row(h)
        return new(
            "Frame",
            { Size = UDim2.new(1, 0, 0, h), BackgroundTransparency = 1, LayoutOrder = nextOrder() },
            scroll
        )
    end
    local function styleBtn(b)
        b.BackgroundColor3 = T.ctl
        corner(b, 5)
        stroke(b, T.line, 0.1)
        return b
    end
    local function cb(fn)
        return guard(tag, fn)
    end
    local function attachDisabledOverlay(target, radius, onToggle)
        local overlay = new("Frame", {
            Name = "DisabledOverlay",
            Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = Color3.new(25, 25, 25),
            BackgroundTransparency = 0.55,
            Active = true,
            Visible = false,
            ZIndex = 20,
        }, target)
        if radius then
            corner(overlay, radius)
        end
        return function(state)
            local disabled = state == true
            overlay.Visible = disabled
            if onToggle then
                onToggle(disabled)
            end
        end
    end

    function S:Header(text)
        return lbl(
            { Text = text, TextXAlignment = ALIGN_C, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = nextOrder() },
            scroll
        )
    end
    function S:CollapsingHeader(text, open)
        local isOpen = open ~= false
        local isDisabled = false
        local wrapper = new("Frame", {
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = AUTO_Y,
            BackgroundTransparency = 1,
            LayoutOrder = nextOrder(),
        }, scroll)
        local section = new("Frame", {
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = AUTO_Y,
            BackgroundColor3 = T.card,
        }, wrapper)
        corner(section, 5)
        stroke(section, T.line, 0)
        pad(section, 5, 5, 5, 5)
        new("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }, section)
        local head = new(
            "TextButton",
            { Size = UDim2.new(1, 0, 0, 26), Text = "", AutoButtonColor = false, BackgroundTransparency = 1, LayoutOrder = 1 },
            section
        )
        local headLbl = lbl({
            Text = tostring(text),
            TextColor3 = T.text2,
            TextSize = 16,
            Position = UDim2.fromOffset(5, 0),
            Size = UDim2.new(1, -30, 1, 0),
        }, head)
        setFont(headLbl, FONT_V2, Enum.FontWeight.Regular, Enum.FontStyle.Normal, Enum.Font.Arial)
        local setChev = chevron(head, isOpen)
        local body = new("CanvasGroup", {
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = AUTO_Y,
            BackgroundColor3 = T.cardBody,
            BackgroundTransparency = 0,
            Visible = isOpen,
            GroupTransparency = isOpen and 0 or 1,
            LayoutOrder = 2,
        }, section)
        pad(body, 6, 6, 6, 6)
        new("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }, body)
        local bodyTween
        head.Activated:Connect(function()
            if isDisabled then
                return
            end
            isOpen = not isOpen
            setChev(isOpen)
            if bodyTween then bodyTween:Cancel() end
            if isOpen then
                body.Visible = true
                body.GroupTransparency = 1
                bodyTween = TweenService:Create(body, TW_FAST, { GroupTransparency = 0 })
                bodyTween:Play()
            else
                bodyTween = TweenService:Create(body, TW_FAST, { GroupTransparency = 1 })
                bodyTween.Completed:Once(function()
                    if not isOpen then body.Visible = false end
                end)
                bodyTween:Play()
            end
        end)
        local setDisabled = attachDisabledOverlay(wrapper, 5, function(disabled)
            isDisabled = disabled
        end)
        local sub = makeSection(body, tag)
        function sub:Disabled(state)
            setDisabled(state)
            return sub
        end
        return sub
    end
    function S:Separator()
        local s = new(
            "Frame",
            { Name = "separator", Size = UDim2.new(1, 0, 0, 3), BackgroundColor3 = T.line, LayoutOrder = nextOrder() },
            scroll
        )
        corner(s, 1)
        return s
    end
    function S:Label(text, color)
        return lbl({
            Text = text,
            TextColor3 = color or T.dim,
            Size = UDim2.new(1, 0, 0, 18),
            AutomaticSize = AUTO_Y,
            TextWrapped = true,
            LayoutOrder = nextOrder(),
        }, scroll)
    end
    function S:Info(title, value)
        local r = row(28)
        local titleStr = tostring(title)
        local longTitle = #titleStr > 15
        lbl({
            Name = "TitleLabel",
            Text = titleStr,
            Size = UDim2.fromScale(longTitle and 0.65 or 0.3, 1),
            TextXAlignment = longTitle and ALIGN_L or ALIGN_C,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, r)
        local v = lbl({
            Name = "ValueLabel",
            Text = tostring(value),
            Position = UDim2.fromScale(longTitle and 0.65 or 0.32, 0),
            Size = UDim2.fromScale(longTitle and 0.35 or 0.68, 1),
            TextXAlignment = longTitle and ALIGN_R or ALIGN_L,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, r)
        setFont(v, ARIAL, Enum.FontWeight.Regular, Enum.FontStyle.Italic, Enum.Font.Arial)
        return function(t, color)
            v.Text = tostring(t)
            v.TextColor3 = color or T.text
        end
    end
    function S:Button(text, fn)
        local isDisabled = false
        local b = new("TextButton", {
            Size = UDim2.new(1, 0, 0, 26),
            Text = text,
            TextColor3 = T.text,
            Font = Enum.Font.Arial,
            TextSize = 14,
            TextXAlignment = ALIGN_C,
            AutoButtonColor = true,
            LayoutOrder = nextOrder(),
        }, scroll)
        styleBtn(b)
        local setDisabled = attachDisabledOverlay(b, 5, function(disabled)
            isDisabled = disabled
            b.AutoButtonColor = not disabled
        end)
        local g = cb(fn)
        b.Activated:Connect(function()
            if isDisabled then
                return
            end
            if g then
                task.spawn(g)
            end
        end)
        return setmetatable({
            Disabled = function(self, state)
                setDisabled(state)
                return self
            end,
            Destroy = function()
                b:Destroy()
            end,
        }, {
            __index = b,
            __newindex = b,
        })
    end
    function S:TextBox(placeholder)
        local tb = new("TextBox", {
            Size = UDim2.new(1, 0, 0, 26),
            Text = "",
            PlaceholderText = placeholder,
            PlaceholderColor3 = T.dim,
            TextColor3 = T.text,
            Font = Enum.Font.Arial,
            TextSize = 14,
            ClearTextOnFocus = false,
            LayoutOrder = nextOrder(),
        }, scroll)
        styleBtn(tb)
        return tb
    end

    function S:Toggle(label, key, onChange, default)
        reg(key, default or false)
        local g = cb(onChange)
        local isDisabled = false
        local b = new(
            "TextButton",
            { Size = UDim2.new(1, 0, 0, 26), Text = "", AutoButtonColor = false, LayoutOrder = nextOrder() },
            scroll
        )
        styleBtn(b)
        lbl({ Text = label, Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -36, 1, 0) }, b)
        local box = new(
            "Frame",
            { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(14, 14) },
            b
        )
        corner(box, 3)
        local setDisabled = attachDisabledOverlay(b, 5, function(disabled)
            isDisabled = disabled
        end)
        local function paint()
            box.BackgroundColor3 = F[key] and T.accent or T.line
        end
        local function set(v, fire)
            F[key] = v and true or false
            paint()
            if fire and g then
                task.spawn(g, F[key])
            end
        end
        paint()
        b.Activated:Connect(function()
            if isDisabled then
                return
            end
            set(not F[key], true)
        end)
        bindControl(key, function(v)
            set(v == true or v == 1, true)
        end)
        return {
            Disabled = function(self, state)
                setDisabled(state)
                return self
            end,
        }
    end

    function S:Slider(label, key, min, max, dec, default, onChange)
        reg(key, default)
        local g = cb(onChange)
        local r = row(38)
        lbl({ Text = label, Size = UDim2.new(0.6, 0, 0, 18) }, r)
        local val = lbl({
            TextXAlignment = ALIGN_R,
            TextColor3 = T.dim,
            Position = UDim2.fromScale(0.6, 0),
            Size = UDim2.new(0.4, 0, 0, 18),
        }, r)
        local track_ = new(
            "Frame",
            { Position = UDim2.fromOffset(0, 24), Size = UDim2.new(1, 0, 0, 6), BackgroundColor3 = T.ctl },
            r
        )
        corner(track_, 3)
        stroke(track_)
        local fill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = T.accent }, track_)
        corner(fill, 3)
        local hit = new(
            "TextButton",
            { Position = UDim2.fromOffset(0, 16), Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, Text = "" },
            r
        )
        local function paint()
            fill.Size = UDim2.fromScale(math.clamp((F[key] - min) / (max - min), 0, 1), 1)
            val.Text = string.format("%." .. dec .. "f", F[key])
        end
        local function set(v, fire)
            v = tonumber(v) or F[key]
            v = math.clamp(v, min, max)
            local m = 10 ^ dec
            F[key] = math.floor(v * m + 0.5) / m
            paint()
            if fire and g then
                task.spawn(g, F[key])
            end
        end
        paint()
        hit.InputBegan:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 then
                beginDrag(function(m)
                    local a = (m.X - track_.AbsolutePosition.X) / math.max(track_.AbsoluteSize.X, 1)
                    set(min + (max - min) * math.clamp(a, 0, 1), true)
                end)
            end
        end)
        bindControl(key, function(v)
            set(v, true)
        end)
    end

    function S:Input(label, key, min, max, default, onChange, isInt)
        reg(key, default)
        local g = cb(onChange)
        local r = row(26)
        lbl({ Text = label, Size = UDim2.new(1, -80, 1, 0) }, r)
        local tb = new("TextBox", {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, 0, 0, 0),
            Size = UDim2.fromOffset(72, 26),
            TextColor3 = T.text,
            Font = Enum.Font.Arial,
            TextSize = 14,
            ClearTextOnFocus = false,
            Text = "",
        }, r)
        styleBtn(tb)
        local function paint()
            tb.Text = isInt and string.format("%d", F[key]) or string.format("%.2f", F[key])
        end
        local function set(v, fire)
            v = tonumber(v) or F[key]
            v = math.clamp(v, min, max)
            if isInt then
                v = math.floor(v + 0.5)
            end
            F[key] = v
            paint()
            if fire and g then
                task.spawn(g, v)
            end
        end
        paint()
        tb.FocusLost:Connect(function()
            set(tb.Text, true)
        end)
        bindControl(key, function(v)
            set(v, true)
        end)
    end

    -- key == nil -> value kept locally (used by the config picker). byName -> value is the option string, else 0-based index
    function S:Dropdown(label, key, options, opts)
        opts = opts or {}
        local byName = opts.byName
        local localv = opts.default
        local onSelect = cb(opts.onSelect)
        if key then
            reg(key, opts.default or (byName and options[1] or 0))
        end
        local cont = new("Frame", {
            Size = UDim2.new(1, 0, 0, 26),
            AutomaticSize = AUTO_Y,
            BackgroundTransparency = 1,
            LayoutOrder = nextOrder(),
        }, scroll)
        new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, cont)
        local head = new(
            "TextButton",
            { Size = UDim2.new(1, 0, 0, 26), Text = "", AutoButtonColor = false, LayoutOrder = 1 },
            cont
        )
        styleBtn(head)
        local headTxt = lbl({ Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -30, 1, 0) }, head)
        local setChev = chevron(head, false)
        local list = new("Frame", {
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = AUTO_Y,
            BackgroundTransparency = 1,
            Visible = false,
            LayoutOrder = 2,
        }, cont)
        new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, list)
        local function get()
            if key then
                return F[key]
            end
            return localv
        end
        local function paint()
            local v = get()
            local shown
            if byName then
                shown = (v == nil or v == "") and "-" or tostring(v)
            else
                shown = options[(tonumber(v) or 0) + 1] or "-"
            end
            headTxt.Text = label .. " : " .. shown
        end
        local function set(v, fire)
            if byName then
                v = tostring(v or "")
            else
                v = math.clamp(math.floor(tonumber(v) or 0), 0, math.max(#options - 1, 0))
            end
            if key then
                F[key] = v
            else
                localv = v
            end
            paint()
            if fire and onSelect then
                task.spawn(onSelect, v)
            end
        end
        local function rebuild()
            for _, c in ipairs(list:GetChildren()) do
                if c:IsA("GuiObject") then
                    c:Destroy()
                end
            end
            for idx, name in ipairs(options) do
                local ob = new("TextButton", {
                    Size = UDim2.new(1, 0, 0, 22),
                    Text = name,
                    TextColor3 = T.text,
                    Font = Enum.Font.Arial,
                    TextSize = 14,
                    AutoButtonColor = true,
                    LayoutOrder = idx,
                }, list)
                ob.BackgroundColor3 = T.panel
                corner(ob)
                ob.Activated:Connect(function()
                    set(byName and name or (idx - 1), true)
                    list.Visible = false
                    setChev(false)
                end)
            end
        end
        rebuild()
        paint()
        head.Activated:Connect(function()
            list.Visible = not list.Visible
            setChev(list.Visible)
        end)
        if key then
            bindControl(key, function(v)
                set(v, true)
            end)
        end
        return {
            SetOptions = function(_, o)
                options = o
                rebuild()
                paint()
            end,
            Get = function()
                return get()
            end,
            Set = function(_, v)
                set(v, false)
            end,
        }
    end

    function S:Color(label, key, default)
        reg(key, default)
        local cont = new("Frame", {
            Size = UDim2.new(1, 0, 0, 26),
            AutomaticSize = AUTO_Y,
            BackgroundTransparency = 1,
            LayoutOrder = nextOrder(),
        }, scroll)
        new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, cont)
        local head = new(
            "TextButton",
            { Size = UDim2.new(1, 0, 0, 26), Text = "", AutoButtonColor = false, LayoutOrder = 1 },
            cont
        )
        styleBtn(head)
        lbl({ Text = label, Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -40, 1, 0) }, head)
        local sw = new(
            "Frame",
            { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(20, 14) },
            head
        )
        corner(sw, 3)
        stroke(sw, T.text, 0.7)
        local pk = new(
            "Frame",
            { Size = UDim2.new(1, 0, 0, 110), BackgroundColor3 = T.panel, Visible = false, LayoutOrder = 2 },
            cont
        )
        corner(pk)
        pad(pk, 5, 5, 5, 5)
        local h, s, v = F[key]:ToHSV()
        local sv = new("Frame", { Size = UDim2.new(1, -24, 1, 0), BackgroundColor3 = Color3.fromHSV(h, 1, 1) }, pk)
        local wh = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1) }, sv)
        new("UIGradient", {
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0),
                NumberSequenceKeypoint.new(1, 1),
            }),
        }, wh)
        local bl = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0) }, sv)
        new("UIGradient", {
            Rotation = 90,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1),
                NumberSequenceKeypoint.new(1, 0),
            }),
        }, bl)
        local knob = new("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.fromOffset(8, 8),
            BackgroundTransparency = 1,
            ZIndex = 3,
        }, sv)
        corner(knob, 4)
        stroke(knob, T.text, 0)
        local hue = new("Frame", {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.fromScale(1, 0),
            Size = UDim2.new(0, 16, 1, 0),
            BackgroundColor3 = Color3.new(1, 1, 1),
        }, pk)
        local seq = {}
        for i = 0, 6 do
            seq[#seq + 1] = ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(math.min(i / 6, 0.999), 1, 1))
        end
        new("UIGradient", { Rotation = 90, Color = ColorSequence.new(seq) }, hue)
        local hknob = new(
            "Frame",
            { AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.new(1, 0, 0, 3), BackgroundColor3 = T.text, ZIndex = 3 },
            hue
        )

        -- swatch, picker and F[key] are always painted from the same h/s/v so the menu shows the in-game colour
        local function paint()
            sw.BackgroundColor3 = F[key]
            sv.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
            knob.Position = UDim2.fromScale(s, 1 - v)
            hknob.Position = UDim2.fromScale(0, h)
        end
        local function commit()
            F[key] = Color3.fromHSV(h, s, v)
            paint()
        end
        paint()
        sv.InputBegan:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 then
                beginDrag(function(m)
                    s = math.clamp((m.X - sv.AbsolutePosition.X) / math.max(sv.AbsoluteSize.X, 1), 0, 1)
                    v = 1 - math.clamp((m.Y - sv.AbsolutePosition.Y) / math.max(sv.AbsoluteSize.Y, 1), 0, 1)
                    commit()
                end)
            end
        end)
        hue.InputBegan:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 then
                beginDrag(function(m)
                    h = math.clamp((m.Y - hue.AbsolutePosition.Y) / math.max(hue.AbsoluteSize.Y, 1), 0, 0.999)
                    commit()
                end)
            end
        end)
        head.Activated:Connect(function()
            pk.Visible = not pk.Visible
        end)
        bindControl(key, function(c)
            if typeof(c) == "table" and #c == 3 then
                c = Color3.new(c[1], c[2], c[3])
            end
            if typeof(c) == "Color3" then
                F[key] = c
                h, s, v = c:ToHSV()
                paint()
            end
        end)
    end

    function S:Keybind(label, key, onChange)
        reg(key, "")
        local g = cb(onChange)
        local b = new(
            "TextButton",
            { Size = UDim2.new(1, 0, 0, 26), Text = "", AutoButtonColor = false, LayoutOrder = nextOrder() },
            scroll
        )
        styleBtn(b)
        local txt =
            lbl({ Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -16, 1, 0), TextXAlignment = ALIGN_C }, b)
        local listening = false
        local function paint()
            txt.Text = listening and "Press a key...  (Esc = clear)" or (label .. " : " .. bindName(F[key]))
        end
        local function set(s, fire)
            F[key] = s or ""
            listening = false
            paint()
            if fire and g then
                task.spawn(g, F[key])
            end
        end
        paint()
        b.Activated:Connect(function()
            if listening then
                return
            end
            listening = true
            paint()
            captureFn = function(s)
                set(s, true)
            end
        end)
        bindControl(key, function(s)
            set(type(s) == "string" and s or "", false)
        end)
    end

    function S:PlayerList(key)
        reg(key, {})
        local box = new("Frame", {
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = AUTO_Y,
            BackgroundTransparency = 1,
            LayoutOrder = nextOrder(),
        }, scroll)
        new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, box)
        local function rebuild()
            for _, c in ipairs(box:GetChildren()) do
                if c:IsA("GuiObject") then
                    c:Destroy()
                end
            end
            local n = 0
            for _, p in ipairs(Players:GetPlayers()) do
                if p ~= LocalPlayer then
                    n += 1
                    local name = p.Name
                    local b = new(
                        "TextButton",
                        { Size = UDim2.new(1, 0, 0, 22), Text = "", AutoButtonColor = false, LayoutOrder = n },
                        box
                    )
                    styleBtn(b)
                    lbl({ Text = name, Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -36, 1, 0) }, b)
                    local mark = new("Frame", {
                        AnchorPoint = Vector2.new(1, 0.5),
                        Position = UDim2.new(1, -8, 0.5, 0),
                        Size = UDim2.fromOffset(12, 12),
                    }, b)
                    corner(mark, 3)
                    local function paint()
                        mark.BackgroundColor3 = F[key][name] and T.accent or T.line
                    end
                    paint()
                    b.Activated:Connect(function()
                        F[key][name] = (not F[key][name]) or nil
                        paint()
                    end)
                end
            end
            if n == 0 then
                lbl({ Text = "no players", TextColor3 = T.dim, Size = UDim2.new(1, 0, 0, 18) }, box)
            end
        end
        rebuild()
        track(Players.PlayerAdded:Connect(function()
            task.defer(rebuild)
        end))
        track(Players.PlayerRemoving:Connect(function()
            task.defer(rebuild)
        end))
        bindControl(key, function(arr)
            local set = {}
            if type(arr) == "table" then
                for _, n in ipairs(arr) do
                    set[tostring(n)] = true
                end
            end
            F[key] = set
            rebuild()
        end)
    end

    return S
end

-- =====================================================================================
-- window (flowed.cats v3: Window > Tabs (sidebar) + Content > columns)
-- =====================================================================================
local window = new("CanvasGroup", {
    Name = "Window",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Size = UDim2.fromOffset(900, 520),
    Position = UDim2.fromScale(0.5, 0.5),
    BackgroundColor3 = T.bg,
    BackgroundTransparency = 0.05,
    ClipsDescendants = true,
    GroupTransparency = 1,
    Visible = false,
}, gui)

-- Responsive scale: keep the original 900x520 layout, scale it down to fit
-- smaller phones/tablets, and keep it centered on every viewport.
local menuScale = new("UIScale", {
    Name = "AutoScale",
    Scale = 1,
}, window)

local settingsPopupScale
local function updateMenuScale()
    local camera = workspace.CurrentCamera
    if not camera then return end

    local viewport = camera.ViewportSize
    local isTouch = UIS.TouchEnabled
    -- On phones reserve room for the floating toggle and account for portrait
    -- layouts: the original 900x520 window must fit inside the usable screen.
    local availableX = math.max(1, viewport.X - (isTouch and 24 or 32))
    local availableY = math.max(1, viewport.Y - (isTouch and 100 or 32))
    local scale = math.min(1, availableX / 900, availableY / 520)
    if isTouch then
        scale = math.min(scale, 0.72)
    end
    menuScale.Scale = math.max(isTouch and 0.25 or 0.35, scale)
    if settingsPopupScale then
        settingsPopupScale.Scale = menuScale.Scale
    end
end

updateMenuScale()

local viewportConnection
local function bindViewportCamera(camera)
    if viewportConnection then
        viewportConnection:Disconnect()
        viewportConnection = nil
    end
    if camera then
        viewportConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateMenuScale)
        track(viewportConnection)
    end
    updateMenuScale()
end

bindViewportCamera(workspace.CurrentCamera)
track(workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
    bindViewportCamera(workspace.CurrentCamera)
end))

corner(window, 5)
stroke(window, T.line, 0)
shadow(window, {
    BlurRadius = UDim.new(0, 15),
    Color = Color3.new(0, 0, 0),
    Inset = false,
    Offset = UDim2.new(),
    Spread = UDim2.fromOffset(5, 5),
    Transparency = 0.5,
    ShowBehindParent = true,
    ZIndex = -1,
})
pad(window, 10, 10, 10, 10)
new("UIListLayout", {
    FillDirection = Enum.FillDirection.Horizontal,
    HorizontalAlignment = Enum.HorizontalAlignment.Left,
    VerticalAlignment = Enum.VerticalAlignment.Top,
    SortOrder = Enum.SortOrder.LayoutOrder,
    Padding = UDim.new(0, 10),
}, window)

local modalBtn = new("TextButton", {
    Size = UDim2.fromScale(1, 1),
    BackgroundTransparency = 1,
    Text = "",
    Modal = false,
    Active = true,
    Selectable = false,
    AutoButtonColor = false,
    Visible = false,
    ZIndex = 9,
}, gui) -- captures clicks outside the menu while it is open
window.ZIndex = 10

-- watermark (bottom-left): icon | name | version | game
local wm = new("Frame", {
    Name = "Watermark",
    AnchorPoint = Vector2.new(0, 1),
    Position = UDim2.new(0, 12, 1, -12),
    Size = UDim2.fromOffset(0, 35),
    AutomaticSize = Enum.AutomaticSize.X,
    BackgroundColor3 = T.bg,
    BackgroundTransparency = 0.05,
    Visible = false,
    ZIndex = 1, -- watermark stays behind the menu
    Active = false,
}, gui)
wm.ZIndex = 1
-- The watermark is display-only and must never intercept clicks intended
-- for the game or for UI elements underneath it.
pcall(function()
    wm.Interactable = false
end)
corner(wm, 5)
stroke(wm, T.line2, 0)
pad(wm, 5, 5, 10, 5)
new("UIListLayout", {
    FillDirection = Enum.FillDirection.Horizontal,
    VerticalAlignment = Enum.VerticalAlignment.Center,
    SortOrder = Enum.SortOrder.LayoutOrder,
    Padding = UDim.new(0, 6),
}, wm)
local wmIcon = new("ImageLabel", {
    Size = UDim2.fromOffset(25, 25),
    BackgroundTransparency = 1,
    Image = "",
    ScaleType = Enum.ScaleType.Fit,
    LayoutOrder = 0,
}, wm)
corner(wmIcon, 4)
local wmName = lbl({ Text = CONFIG.Name, TextSize = 20, Size = UDim2.fromOffset(0, 25), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 1 }, wm)
setFont(wmName, FONT_V2, Enum.FontWeight.Medium, Enum.FontStyle.Normal, Enum.Font.GothamBold)
local wmVer = lbl({ Text = CONFIG.Version, TextSize = 16, TextColor3 = T.sub, Size = UDim2.fromOffset(0, 25), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 2 }, wm)
setFont(wmVer, FONT_V2, Enum.FontWeight.Light, Enum.FontStyle.Normal, Enum.Font.Arial)

-- Mobile menu toggle: fixed near the top-center by default, draggable by touch/mouse.
local setMenuVisible -- assigned below; forward declaration for the toggle callback
local mobileToggle = new("TextButton", {
    Name = "MobileMenuToggle",
    AnchorPoint = Vector2.new(0.5, 0),
    Position = UDim2.new(0.5, 0, 0, 25),
    Size = UDim2.fromOffset(132, 36),
    BackgroundColor3 = T.bg,
    BackgroundTransparency = 0.06,
    Text = "MENU  •  OPEN",
    TextColor3 = T.text,
    TextSize = 13,
    Font = Enum.Font.GothamSemibold,
    AutoButtonColor = true,
    Active = true,
    Selectable = false,
    Visible = UIS.TouchEnabled,
    ZIndex = 30,
}, gui)
corner(mobileToggle, 8)
stroke(mobileToggle, T.line2, 0)
pcall(function() mobileToggle.Interactable = true end)

local toggleDragging = false
local toggleDragInput = nil
local toggleDragStart = nil
local toggleStartPosition = nil
local toggleDragged = false
mobileToggle.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
        toggleDragging = true
        toggleDragged = false
        toggleDragInput = input
        toggleDragStart = input.Position
        toggleStartPosition = mobileToggle.Position
    end
end)
UIS.InputChanged:Connect(function(input)
    if not toggleDragging then return end
    if input == toggleDragInput or input.UserInputType == Enum.UserInputType.MouseMovement then
        local delta = input.Position - toggleDragStart
        if delta.Magnitude > 5 then toggleDragged = true end
        if toggleDragged then
            mobileToggle.Position = UDim2.new(
                toggleStartPosition.X.Scale,
                toggleStartPosition.X.Offset + delta.X,
                toggleStartPosition.Y.Scale,
                toggleStartPosition.Y.Offset + delta.Y
            )
        end
    end
end)
UIS.InputEnded:Connect(function(input)
    if toggleDragging and (input == toggleDragInput or input.UserInputType == Enum.UserInputType.MouseButton1) then
        toggleDragging = false
        toggleDragInput = nil
    end
end)
mobileToggle.Activated:Connect(function()
    if toggleDragged then
        toggleDragged = false
        return
    end
    if not Menu.ready then return end
    Menu.open = not Menu.open
    setMenuVisible(Menu.open)
end)
local wmMod = lbl({ Text = "not supported", TextSize = 16, TextColor3 = T.sub, Size = UDim2.fromOffset(0, 25), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 3 }, wm)
setFont(wmMod, FONT_V2, Enum.FontWeight.Light, Enum.FontStyle.Normal, Enum.Font.Arial)

-- sidebar (v3 "Tabs"): Icon / Title / sub-title / tab list / [Settings | version]
local SIDEBAR_W, SIDEBAR_ICON, SIDE_BOTTOM_H, TAB_H = 150, 140, 28, 34
local sidebar = new("Frame", {
    Name = "Tabs",
    Size = UDim2.new(0, SIDEBAR_W, 1, 0),
    BackgroundColor3 = T.card,
    BackgroundTransparency = 0.5,
    ClipsDescendants = true,
    Active = true,
    LayoutOrder = 0,
}, window)
stroke(sidebar, T.line, 0)
pad(sidebar, 5, 5, 5, 5)
new("UIListLayout", {
    FillDirection = Enum.FillDirection.Vertical,
    HorizontalAlignment = Enum.HorizontalAlignment.Center,
    VerticalAlignment = Enum.VerticalAlignment.Top,
    SortOrder = Enum.SortOrder.LayoutOrder,
    Padding = UDim.new(0, 5),
}, sidebar)

local icon = new("ImageLabel", {
    Name = "Icon",
    Size = UDim2.fromScale(1, 1),
    BackgroundTransparency = 1,
    Image = "",
    ScaleType = Enum.ScaleType.Fit,
    LayoutOrder = 1,
}, sidebar)
new("UIAspectRatioConstraint", {
    AspectRatio = 1,
    DominantAxis = Enum.DominantAxis.Width,
    AspectType = Enum.AspectType.ScaleWithParentSize,
}, icon)
local titleLbl = lbl({
    Name = "Title",
    Text = CONFIG.Name,
    TextColor3 = T.text2,
    TextSize = 22,
    TextXAlignment = ALIGN_C,
    Size = UDim2.new(1, 0, 0, 26),
    LayoutOrder = 2,
}, sidebar)
setFont(titleLbl, FONT_V2, Enum.FontWeight.Regular, Enum.FontStyle.Normal, Enum.Font.Arial)
local subTitle = lbl({
    Name = "sub-title",
    Text = "not supported",
    TextSize = 14,
    TextColor3 = T.sub,
    TextXAlignment = ALIGN_C,
    TextTruncate = Enum.TextTruncate.AtEnd,
    Size = UDim2.new(1, 0, 0, 16),
    LayoutOrder = 3,
}, sidebar)
setFont(subTitle, FONT_V2, Enum.FontWeight.Light, Enum.FontStyle.Normal, Enum.Font.Arial)

local tabList = new("ScrollingFrame", {
    Name = "Tabs",
    Size = UDim2.new(1, 0, 1, -(SIDEBAR_ICON + 26 + 16 + SIDE_BOTTOM_H + 5 * 4)),
    BackgroundTransparency = 1,
    ClipsDescendants = true,
    ScrollBarThickness = 0,
    CanvasSize = UDim2.new(),
    AutomaticCanvasSize = AUTO_Y,
    ScrollingDirection = Enum.ScrollingDirection.Y,
    LayoutOrder = 4,
}, sidebar)
new("UIListLayout", {
    FillDirection = Enum.FillDirection.Vertical,
    HorizontalAlignment = Enum.HorizontalAlignment.Left,
    VerticalAlignment = Enum.VerticalAlignment.Top,
    SortOrder = Enum.SortOrder.LayoutOrder,
    Padding = UDim.new(0, 5),
}, tabList)

local bottom = new("Frame", {
    Name = "Bottom",
    Size = UDim2.new(1, 0, 0, SIDE_BOTTOM_H),
    BackgroundTransparency = 1,
    LayoutOrder = 5,
}, sidebar)
new("UIListLayout", {
    FillDirection = Enum.FillDirection.Horizontal,
    HorizontalAlignment = Enum.HorizontalAlignment.Left,
    VerticalAlignment = Enum.VerticalAlignment.Center,
    SortOrder = Enum.SortOrder.LayoutOrder,
    Padding = UDim.new(0, 5),
}, bottom)
local settingsBtn = new("ImageButton", {
    Name = "Settings",
    Size = UDim2.fromOffset(SIDE_BOTTOM_H, SIDE_BOTTOM_H),
    BackgroundColor3 = T.tab,
    Image = "",
    ScaleType = Enum.ScaleType.Fit,
    AutoButtonColor = true,
    LayoutOrder = 1,
}, bottom)
corner(settingsBtn, 4)
local settingsDots = lbl({
    Text = "~",
    TextXAlignment = ALIGN_C,
    Size = UDim2.fromScale(1, 1),
    TextColor3 = T.dim,
    Font = Enum.Font.GothamBold,
}, settingsBtn)
local verLbl = lbl({
    Name = "Version",
    Text = CONFIG.Version,
    TextColor3 = T.text2,
    TextSize = 16,
    TextTruncate = Enum.TextTruncate.AtEnd,
    Size = UDim2.new(1, -(SIDE_BOTTOM_H + 5), 1, 0),
    LayoutOrder = 2,
}, bottom)
setFont(verLbl, FONT_V2, Enum.FontWeight.Regular, Enum.FontStyle.Normal, Enum.Font.Arial)

local function setSub(text, color)
    subTitle.Text = text
    subTitle.TextColor3 = color or T.sub
    wmMod.Text = text
end

-- content (v3 "Content"): tab stages (each stage holds up to 4 column cards) are mounted here
local mainFrame = new("Frame", {
    Name = "Content",
    Size = UDim2.new(1, -(SIDEBAR_W + 10), 1, 0),
    BackgroundColor3 = T.card,
    BackgroundTransparency = 0.5,
    ClipsDescendants = true,
    LayoutOrder = 1,
}, window)
stroke(mainFrame, T.line, 0)
pad(mainFrame, 5, 5, 5, 5)

local settingsLayer = new("ScreenGui", {
    Name = "FlowedSettingsLayer",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    DisplayOrder = 10002, -- must be above the main gui (10001), otherwise the popup is drawn behind the menu
    ZIndexBehavior = Enum.ZIndexBehavior.Global,
}, gui.Parent)
local settingsPopup = new("Frame", {
    Name = "SettingsPopup",
    AnchorPoint = Vector2.new(0, 1),
    Position = UDim2.fromOffset(0, 0),
    Size = UDim2.fromOffset(230, 232),
    BackgroundColor3 = T.panel,
    Visible = false,
    ZIndex = 100,
}, gui)
settingsPopupScale = new("UIScale", {
    Name = "AutoScale",
    Scale = menuScale.Scale,
}, settingsPopup)
corner(settingsPopup, 5)
stroke(settingsPopup, T.line, 0.1)
pad(settingsPopup, 5, 5, 5, 5)
new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, settingsPopup)
local keyLabel = lbl({
    Text = "Menu key: " .. bindName(F.menu_key),
    TextColor3 = T.dim,
    Size = UDim2.new(1, 0, 0, 18),
    ZIndex = 101,
    LayoutOrder = 1,
}, settingsPopup)
local keyButton = new("TextButton", {
    Text = "Change key",
    TextColor3 = T.text,
    Font = Enum.Font.Arial,
    TextSize = 13,
    AutoButtonColor = false,
    Size = UDim2.new(1, 0, 0, 24),
    BackgroundColor3 = T.el,
    ZIndex = 101,
    LayoutOrder = 2,
}, settingsPopup)
corner(keyButton, 4)
stroke(keyButton, T.line, 0.15)
local cfgName = new("TextBox", {
    PlaceholderText = "Config name",
    Text = "",
    ClearTextOnFocus = false,
    TextColor3 = T.text,
    PlaceholderColor3 = T.dim,
    Font = Enum.Font.Arial,
    TextSize = 13,
    Size = UDim2.new(1, 0, 0, 24),
    BackgroundColor3 = T.el,
    ZIndex = 101,
    LayoutOrder = 3,
}, settingsPopup)
corner(cfgName, 4)
stroke(cfgName, T.line, 0.15)
local cfgStatus =
    lbl({ Text = "", TextColor3 = T.dim, Size = UDim2.new(1, 0, 0, 14), ZIndex = 101, LayoutOrder = 4 }, settingsPopup)
local cfgCreate = new("TextButton", {
    Text = "Create config",
    TextColor3 = T.text,
    Font = Enum.Font.Arial,
    TextSize = 13,
    AutoButtonColor = false,
    Size = UDim2.new(1, 0, 0, 22),
    BackgroundColor3 = T.el,
    ZIndex = 101,
    LayoutOrder = 5,
}, settingsPopup)
corner(cfgCreate, 4)
stroke(cfgCreate, T.line, 0.15)
local cfgOverwrite = new("TextButton", {
    Text = "Overwrite config",
    TextColor3 = T.text,
    Font = Enum.Font.Arial,
    TextSize = 13,
    AutoButtonColor = false,
    Size = UDim2.new(1, 0, 0, 22),
    BackgroundColor3 = T.el,
    ZIndex = 101,
    LayoutOrder = 6,
}, settingsPopup)
corner(cfgOverwrite, 4)
stroke(cfgOverwrite, T.line, 0.15)
local cfgLoad = new("TextButton", {
    Text = "Load config",
    TextColor3 = T.text,
    Font = Enum.Font.Arial,
    TextSize = 13,
    AutoButtonColor = false,
    Size = UDim2.new(1, 0, 0, 22),
    BackgroundColor3 = T.el,
    ZIndex = 101,
    LayoutOrder = 7,
}, settingsPopup)
corner(cfgLoad, 4)
stroke(cfgLoad, T.line, 0.15)
local cfgDelete = new("TextButton", {
    Text = "Delete config",
    TextColor3 = Color3.fromRGB(255, 160, 120),
    Font = Enum.Font.Arial,
    TextSize = 13,
    AutoButtonColor = false,
    Size = UDim2.new(1, 0, 0, 22),
    BackgroundColor3 = T.el,
    ZIndex = 101,
    LayoutOrder = 8,
}, settingsPopup)
corner(cfgDelete, 4)
stroke(cfgDelete, T.line, 0.15)
local unloadButton = new("TextButton", {
    Text = "Unload",
    TextColor3 = Color3.fromRGB(255, 120, 120),
    Font = Enum.Font.Arial,
    TextSize = 13,
    AutoButtonColor = false,
    Size = UDim2.new(1, 0, 0, 22),
    BackgroundColor3 = T.el,
    ZIndex = 101,
    LayoutOrder = 9,
}, settingsPopup)
corner(unloadButton, 4)
stroke(unloadButton, T.line, 0.15)
local function configEncode(v, seen)
    local kind = typeof(v)
    if kind == "Color3" then
        return { __type = "Color3", r = v.R, g = v.G, b = v.B }
    end
    if type(v) == "table" then
        seen = seen or {}
        if seen[v] then return nil end
        seen[v] = true
        local out = {}
        for k, x in pairs(v) do
            local ek = type(k) == "string" and k or tostring(k)
            local ev = configEncode(x, seen)
            if ev ~= nil then out[ek] = ev end
        end
        seen[v] = nil
        return out
    end
    if type(v) == "string" or type(v) == "number" or type(v) == "boolean" then return v end
    return nil
end
local function configDecode(v)
    if type(v) ~= "table" then return v end
    if v.__type == "Color3" then return Color3.new(tonumber(v.r) or 1, tonumber(v.g) or 1, tonumber(v.b) or 1) end
    local out = {}
    for k, x in pairs(v) do out[k] = configDecode(x) end
    return out
end
local function currentConfigPath(name)
    local configName = tostring(name or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if configName == "" then configName = "default" end
    local dir = CONFIG.Folder .. "/" .. tostring(PLACE_ID) .. "/" .. safeFileName(currentConfigModule)
    if fsOk and not fs.isfolder(dir) then pcall(fs.mk, dir) end
    return configPath(currentConfigModule, configName)
end
local function configAction(name, action)
    if not fsOk then cfgStatus.Text = "Filesystem unavailable" return end
    local path = currentConfigPath(name)
    if action == "delete" then
        if fs.isfile(path) then pcall(fs.del, path) cfgStatus.Text = "Deleted: " .. path else cfgStatus.Text = "Config not found" end
        return
    end
    if action == "load" then
        if not fs.isfile(path) then cfgStatus.Text = "Config not found" return end
        local ok, raw = pcall(fs.read, path)
        if not ok then cfgStatus.Text = "Read failed" return end
        local parsedOk, data = pcall(function() return HttpService:JSONDecode(raw) end)
        if not parsedOk or type(data) ~= "table" then cfgStatus.Text = "Invalid config" return end
        for key, value in pairs(data.flags or {}) do
            local decoded = configDecode(value)
            F[key] = decoded
            if Controls[key] then pcall(Controls[key], decoded) else Pending[key] = decoded end
        end
        cfgStatus.Text = "Loaded: " .. path
        return
    end
    if action == "create" and fs.isfile(path) then cfgStatus.Text = "Already exists" return end
    local flags = {}
    for key, value in pairs(F) do flags[key] = configEncode(value) end
    local ok, raw = pcall(function()
        return HttpService:JSONEncode({ version = 1, placeId = PLACE_ID, module = currentConfigModule, flags = flags })
    end)
    if not ok then cfgStatus.Text = "Encode failed" return end
    local wrote = pcall(fs.write, path, raw)
    cfgStatus.Text = wrote and ((action == "create" and "Created: " or "Saved: ") .. path) or "Write failed"
end

local menuTween
local MENU_BLOCK_ACTION = "flowedMenuInputBlock"
local function sinkMenuInput()
    return Enum.ContextActionResult.Sink
end
local function setMenuInput(on)
    if on then
        if not mouseUnlocked then
            savedMouseBehavior = UIS.MouseBehavior
            savedMouseIconEnabled = UIS.MouseIconEnabled
        end
        UIS.MouseBehavior = Enum.MouseBehavior.Default
        UIS.MouseIconEnabled = true
        pcall(function()
            if UIS.TouchEnabled then
                -- Do not sink touch globally: mobile GUI buttons and the floating
                -- open/close control must still receive taps.
                CAS:BindActionAtPriority(
                    MENU_BLOCK_ACTION, sinkMenuInput, false, 2000,
                    Enum.UserInputType.MouseButton1,
                    Enum.UserInputType.MouseButton2,
                    Enum.UserInputType.MouseButton3
                )
            else
                CAS:BindActionAtPriority(
                    MENU_BLOCK_ACTION, sinkMenuInput, false, 2000,
                    Enum.UserInputType.MouseButton1,
                    Enum.UserInputType.MouseButton2,
                    Enum.UserInputType.MouseButton3,
                    Enum.UserInputType.Touch
                )
            end
        end)
        modalBtn.Modal = true
        modalBtn.Visible = true
        mouseUnlocked = true
    else
        if not mouseUnlocked then
            return
        end
        modalBtn.Visible = false
        modalBtn.Modal = false
        pcall(function()
            CAS:UnbindAction(MENU_BLOCK_ACTION)
        end)
        pcall(function()
            UIS.MouseBehavior = savedMouseBehavior
        end)
        pcall(function()
            UIS.MouseIconEnabled = savedMouseIconEnabled
        end)
        mouseUnlocked = false
    end
end
setMenuVisible = function(on)
    if mobileToggle then
        mobileToggle.Text = on and "MENU  •  CLOSE" or "MENU  •  OPEN"
    end
    if menuTween then
        menuTween:Cancel()
    end
    setMenuInput(on == true)
    if on then
        window.Visible = true
        window.GroupTransparency = 1
        menuTween = TweenService:Create(
            window,
            TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            { GroupTransparency = 0 }
        )
        menuTween:Play()
    else
        settingsPopup.Visible = false
        menuTween = TweenService:Create(
            window,
            TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
            { GroupTransparency = 1 }
        )
        menuTween.Completed:Once(function()
            if not Menu.open then
                window.Visible = false
            end
        end)
        menuTween:Play()
    end
end
settingsBtn.Activated:Connect(function()
    local p = settingsBtn.AbsolutePosition
    local s = settingsBtn.AbsoluteSize
    local wp = window.AbsolutePosition
    -- the popup is a child of the same ScreenGui as the window, so both share one coordinate space
    local origin = gui.AbsolutePosition
    local POPUP_DY = 0 -- manual nudge in px: negative = higher, positive = lower
    -- bottom edge flush with the button's bottom edge, never above the window top
    local bottomY = math.max(p.Y + s.Y, wp.Y + 10 + settingsPopup.AbsoluteSize.Y)
    settingsPopup.Position = UDim2.fromOffset(p.X + s.X + 5 - origin.X, bottomY - origin.Y + POPUP_DY)
    settingsPopup.Visible = not settingsPopup.Visible
end)
keyButton.Activated:Connect(function()
    keyLabel.Text = "Press a key..."
    captureFn = function(value)
        F.menu_key = value
        keyLabel.Text = "Menu key: " .. bindName(value)
    end
end)
cfgCreate.Activated:Connect(function()
    configAction(cfgName.Text, "create")
end)
cfgOverwrite.Activated:Connect(function()
    configAction(cfgName.Text, "overwrite")
end)
cfgLoad.Activated:Connect(function()
    configAction(cfgName.Text, "load")
end)
cfgDelete.Activated:Connect(function()
    configAction(cfgName.Text, "delete")
end)

local unloadAll = function() end -- assigned below, once the ESP / hitbox / camera functions exist
unloadButton.Activated:Connect(function()
    unloadAll()
end)

do -- drag by the sidebar
    local dragging, dragStart, startPos = false, nil, nil
    track(sidebar.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging, dragStart, startPos = true, i.Position, window.Position
        end
    end))
    track(UIS.InputChanged:Connect(function(i)
        if
            dragging
            and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch)
        then
            local d = i.Position - dragStart
            if d.Magnitude > 3 then
                settingsPopup.Visible = false
            end -- the popup lives in its own ScreenGui: hide it instead of leaving it behind
            window.Position =
                UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end))
    track(UIS.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end))
end

-- tab registry. Settings is a hidden tab opened from the sidebar button.
local Tabs, TabOrder, currentTab, lastTab = {}, 0, nil, "Info"
local visibleTab, tabTransitionId = nil, 0
local TAB_SWITCH_COOLDOWN = 0.3
local lastTabSwitch = -math.huge
local tabAnimating = false
local tabTweens = {}
local PAGE_FAR = 0.82 -- scale of a page "far away"
local function cancelTabTweens()
    for _, tween in ipairs(tabTweens) do
        pcall(function()
            tween:Cancel()
        end)
    end
    table.clear(tabTweens)
end
local function selectTab(name)
    if not Tabs[name] or name == currentTab then
        return
    end
    if os.clock() - lastTabSwitch < TAB_SWITCH_COOLDOWN or tabAnimating then
        return
    end
    lastTabSwitch = os.clock()
    tabAnimating = true
    local previous = visibleTab and Tabs[visibleTab]
    local nextTab = Tabs[name]
    tabTransitionId += 1
    local transition = tabTransitionId
    cancelTabTweens()
    currentTab = name
    for n, t in pairs(Tabs) do
        local on = n == name
        if t.btn then
            TweenService:Create(t.title, TW_FAST, { TextColor3 = on and T.text or T.dim }):Play()
            TweenService:Create(t.btn, TW_FAST, { BackgroundColor3 = on and T.ctl or T.tab }):Play()
            TweenService:Create(
                t.stroke,
                TW_FAST,
                { Color = on and T.accent or T.line, Transparency = on and 0 or 0.3 }
            ):Play()
        end
    end
    -- the new page flies in from the distance (small + transparent -> full size)
    local function flyIn()
        if transition ~= tabTransitionId then
            return
        end
        nextTab.stage.GroupTransparency = 1
        nextTab.scale.Scale = PAGE_FAR
        nextTab.stage.Visible = true
        local info = TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
        local a = TweenService:Create(nextTab.stage, info, { GroupTransparency = 0 })
        local b = TweenService:Create(nextTab.scale, info, { Scale = 1 })
        tabTweens = { a, b }
        a:Play()
        b:Play()
        b.Completed:Once(function()
            if transition ~= tabTransitionId then
                return
            end
            visibleTab = name
            tabAnimating = false
            table.clear(tabTweens)
        end)
    end
    if not previous then
        flyIn()
        return
    end
    -- the old page flies away into the distance (shrinks + fades)
    local info = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
    local a = TweenService:Create(previous.stage, info, { GroupTransparency = 1 })
    local b = TweenService:Create(previous.scale, info, { Scale = PAGE_FAR })
    tabTweens = { a, b }
    a.Completed:Once(function()
        if transition ~= tabTransitionId then
            return
        end
        previous.stage.Visible = false
        previous.scale.Scale = 1
        flyIn()
    end)
    a:Play()
    b:Play()
end
local function addTab(name, opts)
    opts = opts or {}
    local tag = opts.tag or name
    local tab = { name = name, index = TabOrder + 1, cols = {} }
    if not opts.hidden then
        TabOrder += 1
        local btn = new("TextButton", {
            Name = "Tab",
            Size = UDim2.new(1, 0, 0, TAB_H),
            BackgroundColor3 = T.tab,
            Text = "",
            AutoButtonColor = false,
            ClipsDescendants = true,
            LayoutOrder = TabOrder,
        }, tabList)
        local tabStroke = stroke(btn, T.line, 0.3)
        local textX = 8
        if opts.icon then -- opts.icon = "rbxassetid://..." (square slot, like the v3 tab Icon)
            new("ImageLabel", {
                Name = "Icon",
                Size = UDim2.fromOffset(TAB_H, TAB_H),
                BackgroundTransparency = 1,
                Image = opts.icon,
                ScaleType = Enum.ScaleType.Fit,
            }, btn)
            textX = TAB_H + 5
        end
        local title = lbl({
            Name = "Name",
            Text = name,
            TextColor3 = T.dim,
            TextSize = 16,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Position = UDim2.fromOffset(textX, 0),
            Size = UDim2.new(1, -(textX + 4), 1, 0),
        }, btn)
        setFont(title, FONT_V2, Enum.FontWeight.Regular, Enum.FontStyle.Normal, Enum.Font.Arial)
        tab.btn, tab.title, tab.stroke = btn, title, tabStroke
        btn.Activated:Connect(function()
            lastTab = name
            selectTab(name)
        end)
    end

    -- stage = the whole page (CanvasGroup): this is what flies away / flies in
    tab.stage = new("CanvasGroup", {
        Name = name,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        GroupTransparency = 1,
        Visible = false,
    }, mainFrame)
    tab.scale = new("UIScale", { Scale = 1 }, tab.stage)
    new("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        VerticalAlignment = Enum.VerticalAlignment.Top,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 5),
    }, tab.stage)

    local function relayout() -- visible columns share the width equally
        local n = 0
        for _, c in ipairs(tab.cols) do
            if c.Visible then
                n += 1
            end
        end
        n = math.max(n, 1)
        for _, c in ipairs(tab.cols) do
            c.Size = UDim2.new(1 / n, -(5 * (n - 1)) / n, 1, 0)
        end
    end
    local function column(order, visible)
        local card = new("Frame", {
            Name = "Column",
            LayoutOrder = order,
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            Visible = visible,
        }, tab.stage)
        local sc = new("ScrollingFrame", {
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            ScrollBarThickness = 2,
            CanvasSize = UDim2.new(),
            AutomaticCanvasSize = AUTO_Y,
            ScrollingDirection = Enum.ScrollingDirection.Y,
            ScrollBarImageColor3 = T.accent,
            ScrollBarImageTransparency = 1,
            VerticalScrollBarInset = Enum.ScrollBarInset.None,
            ClipsDescendants = true,
        }, card)
        pad(sc, 1, 1, 1, 1)
        new("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }, sc)
        sc.ChildAdded:Connect(function(c) -- a column appears as soon as a module puts something into it
            if c:IsA("GuiObject") and not card.Visible then
                card.Visible = true
                relayout()
            end
        end)
        tab.cols[#tab.cols + 1] = card
        return makeSection(sc, tag)
    end
    tab.Left = column(1, false)
    tab.LeftCenter = column(2, false)
    tab.RightCenter = column(3, false)
    tab.Right = column(4, false)
    tab.Panel1 = tab.Left
    tab.Panel2 = tab.LeftCenter
    tab.Panel3 = tab.RightCenter
    tab.Panel4 = tab.Right
    relayout()

    Tabs[name] = tab
    return tab
end

track(settingsBtn.Activated:Connect(function()
    if currentTab == "Settings" then
        selectTab(lastTab or "Info")
    else
        lastTab = currentTab
        selectTab("Settings")
    end
end))

-- =====================================================================================
-- splash loader (visual): real boot stages drive the bar
-- =====================================================================================
local function makeLoader()
    local L, t0 = {}, os.clock()
    local card = new("CanvasGroup", { -- only a fade container: no gradient here
        Name = "Loader",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        GroupTransparency = 1,
        ZIndex = 1000,
    }, gui)
    local bg = new("Frame", { -- gradient lives ONLY on the background
        Name = "Background",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(1, 1, 1),
        ZIndex = 1000,
    }, card)
    local bgGrad = new("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(30, 38, 16)),
            ColorSequenceKeypoint.new(0.5, Color3.fromRGB(92, 108, 44)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(24, 30, 14)),
        }),
        Rotation = 12,
    }, bg)
    local ico = new("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, -34),
        Size = UDim2.fromOffset(80, 80),
        BackgroundTransparency = 1,
        Image = ICON_ID,
        ImageColor3 = Color3.new(1, 1, 1),
        ScaleType = Enum.ScaleType.Fit,
        ZIndex = 1001,
    }, card)
    corner(ico, 4)
    local title = lbl({
        Text = CONFIG.Name,
        TextSize = 44,
        TextColor3 = Color3.new(1, 1, 1),
        Position = UDim2.new(0.5, -300, 0.5, 12),
        Size = UDim2.fromOffset(600, 58),
        TextXAlignment = ALIGN_C,
        ZIndex = 1001,
    }, card)
    setFont(title, FONT_V2, Enum.FontWeight.Medium, Enum.FontStyle.Normal, Enum.Font.GothamBold)
    local titleGrad = new("UIGradient", { -- gradient only on the flowed.cats text
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(170, 205, 80)),
            ColorSequenceKeypoint.new(0.5, Color3.fromRGB(245, 255, 170)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(170, 205, 80)),
        }),
        Rotation = 0,
    }, title)
    local spinConn = RunService.RenderStepped:Connect(function()
        if card.Parent then
            local t = os.clock()
            bgGrad.Offset = Vector2.new(math.sin(t * 2) * 0.7, 0)
            bgGrad.Rotation = math.cos(t * 0.4) * 12
            titleGrad.Offset = Vector2.new(math.sin(t * 1.5) * 0.35, 0)
        end
    end)
    lbl({
        Text = CONFIG.Version .. "  -  by " .. CONFIG.Developer,
        TextColor3 = Color3.fromRGB(220, 230, 190),
        TextSize = 13,
        TextXAlignment = ALIGN_C,
        Position = UDim2.new(0.5, -300, 0.5, 72),
        Size = UDim2.fromOffset(600, 18),
        ZIndex = 1001,
    }, card)
    local status = lbl({
        Text = "Starting...",
        TextColor3 = Color3.fromRGB(245, 245, 245),
        TextSize = 14,
        TextXAlignment = ALIGN_C,
        Position = UDim2.new(0.5, -150, 0.5, 108),
        Size = UDim2.fromOffset(300, 16),
        ZIndex = 1001,
    }, card)
    local pct = lbl({
        Text = "0%",
        TextColor3 = Color3.fromRGB(245, 245, 245),
        TextSize = 14,
        TextXAlignment = ALIGN_R,
        Position = UDim2.new(0.5, 154, 0.5, 108),
        Size = UDim2.fromOffset(46, 16),
        ZIndex = 1001,
    }, card)
    local rail = new("Frame", {
        Position = UDim2.new(0.5, -180, 0.5, 132),
        Size = UDim2.fromOffset(360, 4),
        BackgroundColor3 = Color3.fromRGB(70, 80, 50),
        ZIndex = 1001,
    }, card)
    corner(rail, 2)
    local fill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(190, 220, 95), ZIndex = 1002 }, rail)
    corner(fill, 2)
    TweenService:Create(card, TweenInfo.new(0.25), { GroupTransparency = 0 }):Play()

    function L.step(text, frac)
        status.Text = text
        pct.Text = string.format("%d%%", math.floor(frac * 100 + 0.5))
        TweenService:Create(
            fill,
            TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            { Size = UDim2.fromScale(frac, 1) }
        ):Play()
        task.wait(0.1)
    end
    function L.icon(id)
        ico.Image = id
    end
    function L.finish()
        local left = 1.3 - (os.clock() - t0)
        if left > 0 then
            task.wait(left)
        end
        L.step("Ready", 1)
        task.wait(0.3)
        local tw = TweenService:Create(card, TweenInfo.new(0.3), { GroupTransparency = 1 })
        tw:Play()
        tw.Completed:Wait()
        spinConn:Disconnect()
        card:Destroy()
    end
    return L
end

local function updateESP(p)
    local d = EDraw[p]
    if not d then
        return
    end
    local h = EHigh[p]
    local c = p.Character
    local root = c and c:FindFirstChild("HumanoidRootPart")
    local hum = c and c:FindFirstChildOfClass("Humanoid")
    if not F.esp_enable or not root or not hum or hum.Health <= 0 then
        return hideESP(d, h)
    end
    local camPos = Camera.CFrame.Position
    local _, onScreen = Camera:WorldToViewportPoint(root.Position)
    local dist = (root.Position - camPos).Magnitude
    if not onScreen or dist > F.esp_max_dist then
        return hideESP(d, h)
    end
    local same = isTeammate(p)
    if F.esp_team and same then
        return hideESP(d, h)
    end

    -- box colour is the menu colour; the occlusion tint is opt-in (it flickered with the camera angle)
    local color = same and ALLY or F.esp_box_color
    if F.esp_vis_check and not isVisible(c, camPos) then
        color = OCCLUDED
    end

    for _, l in ipairs(d.box) do
        l.Visible = false
    end
    if d.name then
        d.name.Visible = false
        d.dist.Visible = false
    end
    local size, cf = c:GetExtentsSize(), root.CFrame
    local top, tz = vp2((cf * CFrame.new(0, size.Y / 2, 0)).Position)
    local bot, bz = vp2((cf * CFrame.new(0, -size.Y / 2, 0)).Position)
    local upright = tz > 0 and bz > 0

    if hasDrawing then
        if F.esp_box then
            if F.esp_box_style == 0 then -- 2D
                if upright then
                    local hh = math.abs(bot.Y - top.Y)
                    local y0 = math.min(top.Y, bot.Y)
                    local cx = (top.X + bot.X) / 2
                    local w = hh * 0.65
                    local tl = Vector2.new(cx - w / 2, y0)
                    drawLine(d.box[1], tl, tl + Vector2.new(0, hh), color)
                    drawLine(d.box[2], tl + Vector2.new(w, 0), tl + Vector2.new(w, hh), color)
                    drawLine(d.box[3], tl, tl + Vector2.new(w, 0), color)
                    drawLine(d.box[4], tl + Vector2.new(0, hh), tl + Vector2.new(w, hh), color)
                end
            else -- 3D wire cube
                local pts, front = {}, true
                for i = 1, 8 do
                    local bx, by, bz2 = (i - 1) % 2, math.floor((i - 1) / 2) % 2, math.floor((i - 1) / 4)
                    local pt, z = vp2(
                        (cf * CFrame.new(
                            (bx * 2 - 1) * size.X / 2,
                            (by * 2 - 1) * size.Y / 2,
                            (bz2 * 2 - 1) * size.Z / 2
                        )).Position
                    )
                    pts[i] = pt
                    if z <= 0 then
                        front = false
                    end
                end
                if front then
                    for i, e in ipairs(CUBE_EDGES) do
                        drawLine(d.box[i], pts[e[1]], pts[e[2]], color)
                    end
                end
            end
        end
        if upright and (F.esp_names or F.esp_dist) then
            local y0, y1 = math.min(top.Y, bot.Y), math.max(top.Y, bot.Y)
            local cx = (top.X + bot.X) / 2
            if F.esp_names then
                d.name.Text = (p.DisplayName ~= "" and p.DisplayName) or p.Name
                d.name.Position = Vector2.new(cx, y0 - 16)
                d.name.Color = F.esp_text_color
                d.name.Visible = true
            end
            if F.esp_dist then
                d.dist.Text = string.format("[%d]", math.floor(dist + 0.5))
                d.dist.Position = Vector2.new(cx, y1 + 2)
                d.dist.Color = F.esp_text_color
                d.dist.Visible = true
            end
        end
    end

    if F.esp_skeleton and hasDrawing then
        local upper = c:FindFirstChild("UpperTorso") or c:FindFirstChild("Torso")
        local lower = c:FindFirstChild("LowerTorso") or c:FindFirstChild("Torso")
        local head = c:FindFirstChild("Head")
        local function bone(name, a, b)
            local l = d.skel[name]
            if not l then
                return
            end
            if not a or not b then
                l.Visible = false
                return
            end
            local pa, za = vp2(a.Position)
            local pb, zb = vp2(b.Position)
            if za <= 0 or zb <= 0 then
                l.Visible = false
                return
            end
            drawLine(l, pa, pb, F.esp_skel_color)
        end
        if c:FindFirstChild("UpperTorso") ~= nil then -- R15
            local lu, ll, lh =
                c:FindFirstChild("LeftUpperArm"), c:FindFirstChild("LeftLowerArm"), c:FindFirstChild("LeftHand")
            local ru, rl, rh =
                c:FindFirstChild("RightUpperArm"), c:FindFirstChild("RightLowerArm"), c:FindFirstChild("RightHand")
            local lth, lsh, lf =
                c:FindFirstChild("LeftUpperLeg"), c:FindFirstChild("LeftLowerLeg"), c:FindFirstChild("LeftFoot")
            local rth, rsh, rf =
                c:FindFirstChild("RightUpperLeg"), c:FindFirstChild("RightLowerLeg"), c:FindFirstChild("RightFoot")
            bone("Head", head, upper)
            bone("UpperSpine", upper, lower)
            bone("LeftShoulder", upper, lu)
            bone("LeftUpperArm", lu, ll)
            bone("LeftLowerArm", ll, lh)
            bone("RightShoulder", upper, ru)
            bone("RightUpperArm", ru, rl)
            bone("RightLowerArm", rl, rh)
            bone("LeftHip", lower, lth)
            bone("LeftUpperLeg", lth, lsh)
            bone("LeftLowerLeg", lsh, lf)
            bone("RightHip", lower, rth)
            bone("RightUpperLeg", rth, rsh)
            bone("RightLowerLeg", rsh, rf)
        else -- R6: one part per limb, every limb to Torso
            local torso = c:FindFirstChild("Torso") or upper
            bone("Head", head, torso)
            bone("LeftShoulder", torso, c:FindFirstChild("Left Arm"))
            bone("RightShoulder", torso, c:FindFirstChild("Right Arm"))
            bone("LeftHip", torso, c:FindFirstChild("Left Leg"))
            bone("RightHip", torso, c:FindFirstChild("Right Leg"))
        end
    else
        for _, l in pairs(d.skel) do
            l.Visible = false
        end
    end

    if h then
        if F.esp_highlight then
            if h.Parent ~= c then
                h.Parent = c
            end
            h.FillColor = F.esp_hl_fill
            h.OutlineColor = F.esp_hl_outline
            h.Enabled = true
        else
            h.Enabled = false
        end
    end
end

-- ---- AIM --------------------------------------------------------------------------
local fovCircle
local function fovCenter()
    if F.fov_style == 0 and not UIS.TouchEnabled then return UIS:GetMouseLocation() end
    return Camera.ViewportSize / 2
end
local function aimTargetPart(c)
    if F.aim_part == 1 then
        return c:FindFirstChild("UpperTorso") or c:FindFirstChild("Torso")
    end
    return c:FindFirstChild("Head")
end
local function closestTarget()
    local center = fovCenter()
    local best, bestDist
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and not F.aim_exceptions[p.Name] then
            local c = p.Character
            local part = c and aimTargetPart(c)
            local hum = c and c:FindFirstChildOfClass("Humanoid")
            if
                part
                and hum
                and hum.Health > 0
                and not (F.aim_team and isTeammate(p))
                and not (F.aim_wall and not isVisible(c, Camera.CFrame.Position))
            then
                local pos, on = Camera:WorldToViewportPoint(part.Position)
                if on then
                    local dd = (Vector2.new(pos.X, pos.Y) - center).Magnitude
                    if dd <= F.fov_size and (not bestDist or dd < bestDist) then
                        best, bestDist = part, dd
                    end
                end
            end
        end
    end
    return best
end
local aimSwitchOn, aimPrev = false, false
local function aimActive() -- Hold / Switch / Always; no key bound = always on
    local d = (not UIS:GetFocusedTextBox()) and bindDown(F.aim_key)
    local active = true
    if F.aim_key ~= "" and F.aim_key_type == 0 then
        active = d
    elseif F.aim_key ~= "" and F.aim_key_type == 1 then
        if d and not aimPrev then
            aimSwitchOn = not aimSwitchOn
        end
        active = aimSwitchOn
    end
    aimPrev = d
    return active
end
local function aimStep()
    Camera = workspace.CurrentCamera
    if not Camera then
        return
    end
    local aimVisible = F.aim_enable and aimActive() and not Menu.open
    if fovCircle then
        fovCircle.Visible = F.fov_enable and aimVisible
        if fovCircle.Visible then
            fovCircle.Color = F.fov_color
            fovCircle.Position = fovCenter()
            fovCircle.Radius = F.fov_size
        end
    end
    if not aimVisible then
        return
    end
    local target = closestTarget()
    if not target then
        return
    end
    local alpha = math.clamp(F.aim_smooth, 0.01, 1)
    if F.aim_type == 0 and mouserel then
        local pos = Camera:WorldToViewportPoint(target.Position)
        local delta = (Vector2.new(pos.X, pos.Y) - Camera.ViewportSize / 2) * alpha
        mouserel(delta.X, delta.Y)
    else -- Camera type (also the fallback without mousemoverel)
        Camera.CFrame = Camera.CFrame:Lerp(CFrame.new(Camera.CFrame.Position, target.Position), alpha)
    end
end

-- ---- VIEW: aspect ratio + FOV -------------------------------------------------------
local aLastBase, aLastOut
local function camSame(a, b)
    return (a.Position - b.Position).Magnitude < 1e-5
        and (a.LookVector - b.LookVector).Magnitude < 1e-5
        and (a.UpVector - b.UpVector).Magnitude < 1e-5
end
local function aspectStep()
    local cam = workspace.CurrentCamera
    if not cam then
        return
    end
    if not F.aspect_enable then
        if aLastBase and aLastOut and camSame(cam.CFrame, aLastOut) then
            cam.CFrame = aLastBase
        end
        aLastBase, aLastOut = nil, nil
        return
    end
    local base = cam.CFrame
    if aLastOut and camSame(base, aLastOut) then
        base = aLastBase
    end
    aLastBase = base
    local x, y = math.clamp(F.aspect_x, 0.1, 1), math.clamp(F.aspect_y, 0.1, 1)
    aLastOut = base * CFrame.new(0, 0, 0, x, 0, 0, 0, y, 0, 0, 0, 1)
    cam.CFrame = aLastOut
end
local viewFovOrig
local function viewFovStep()
    local cam = workspace.CurrentCamera
    if not cam then
        return
    end
    if F.view_fov_enable then
        if viewFovOrig == nil then
            viewFovOrig = cam.FieldOfView
        end
        if cam.FieldOfView ~= F.view_fov then
            cam.FieldOfView = F.view_fov
        end
    elseif viewFovOrig ~= nil then
        cam.FieldOfView = viewFovOrig
        viewFovOrig = nil
    end
end

-- ---- HITBOX -----------------------------------------------------------------------
local hbModified, hbPlayerData, hbEngineConns, hbRunning = {}, {}, {}, false
local function hbDisconnect(list)
    for _, c in ipairs(list) do
        if typeof(c) == "RBXScriptConnection" and c.Connected then
            c:Disconnect()
        end
    end
end
local function hbFindLimb(c)
    return c:FindFirstChild(F.hitbox_part)
end
local function hbRestoreLimb(limb)
    local d = hbModified[limb]
    if not d then
        return
    end
    hbDisconnect(d.conns)
    if limb.Parent then
        limb.Size = d.size
        limb.Transparency = d.transp
        limb.CanCollide = d.collide
    end
    hbModified[limb] = nil
end
local function hbApplyLimb(limb)
    if not limb or not limb.Parent or hbModified[limb] then
        return
    end
    local sz = Vector3.new(F.hitbox_size, F.hitbox_size, F.hitbox_size)
    local tr = F.hitbox_transp
    local d = { size = limb.Size, transp = limb.Transparency, collide = limb.CanCollide, conns = {} }
    hbModified[limb] = d
    limb.Size = sz
    limb.Transparency = tr
    limb.CanCollide = false
    table.insert(
        d.conns,
        limb:GetPropertyChangedSignal("Size"):Connect(function()
            if hbModified[limb] then
                limb.Size = sz
            end
        end)
    )
    table.insert(
        d.conns,
        limb:GetPropertyChangedSignal("Transparency"):Connect(function()
            if hbModified[limb] then
                limb.Transparency = tr
            end
        end)
    )
    table.insert(
        d.conns,
        limb:GetPropertyChangedSignal("CanCollide"):Connect(function()
            if hbModified[limb] then
                limb.CanCollide = false
            end
        end)
    )
end
local function hbSetupPlayer(p)
    if p == LocalPlayer or isTeammate(p) or hbPlayerData[p.Name] then
        return
    end
    local pd = { conns = {} }
    hbPlayerData[p.Name] = pd
    local function handleChar(c)
        if not c then
            return
        end
        local function tryApply()
            if c:FindFirstChildOfClass("ForceField") then
                local ff
                ff = c.ChildRemoved:Connect(function(x)
                    if x:IsA("ForceField") then
                        ff:Disconnect()
                        tryApply()
                    end
                end)
                table.insert(pd.conns, ff)
                return
            end
            local hum = c:FindFirstChildOfClass("Humanoid")
            if not hum or hum.Health <= 0 then
                return
            end
            local limb = hbFindLimb(c)
            if limb then
                hbApplyLimb(limb)
            end
            table.insert(
                pd.conns,
                c.ChildAdded:Connect(function(x)
                    if x:IsA("BasePart") and x.Name == F.hitbox_part then
                        hbApplyLimb(x)
                    end
                end)
            )
            table.insert(
                pd.conns,
                hum.Died:Connect(function()
                    local l = hbFindLimb(c)
                    if l then
                        hbRestoreLimb(l)
                    end
                end)
            )
        end
        task.delay(0.15, function()
            if hbPlayerData[p.Name] then
                tryApply()
            end
        end)
        table.insert(
            pd.conns,
            p.CharacterRemoving:Connect(function()
                local l = hbFindLimb(c)
                if l then
                    hbRestoreLimb(l)
                end
            end)
        )
    end
    table.insert(pd.conns, p.CharacterAdded:Connect(handleChar))
    if p.Character then
        handleChar(p.Character)
    end
end
local function hbRemovePlayer(p)
    local pd = hbPlayerData[p.Name]
    if not pd then
        return
    end
    hbDisconnect(pd.conns)
    hbPlayerData[p.Name] = nil
    if p.Character then
        local l = hbFindLimb(p.Character)
        if l then
            hbRestoreLimb(l)
        end
    end
end
local function hbStart()
    if hbRunning then
        return
    end
    hbRunning = true
    for _, p in ipairs(Players:GetPlayers()) do
        hbSetupPlayer(p)
    end
    table.insert(
        hbEngineConns,
        Players.PlayerAdded:Connect(function(p)
            if hbRunning then
                hbSetupPlayer(p)
            end
        end)
    )
    table.insert(hbEngineConns, Players.PlayerRemoving:Connect(hbRemovePlayer))
end
local function hbStop()
    if not hbRunning then
        return
    end
    hbRunning = false
    hbDisconnect(hbEngineConns)
    hbEngineConns = {}
    for name, pd in pairs(hbPlayerData) do
        hbDisconnect(pd.conns)
        hbPlayerData[name] = nil
    end
    for limb in pairs(hbModified) do
        hbRestoreLimb(limb)
    end
end
local hbToken = 0
local function hbSync() -- debounced: enable / size / part / transparency changed
    hbToken += 1
    local my = hbToken
    task.delay(0.15, function()
        if my ~= hbToken then
            return
        end
        hbStop()
        if F.hitbox_enable then
            hbStart()
        end
    end)
end

local EDraw, EHigh = {}, {}
local ALLY = Color3.fromRGB(80, 160, 255)
local OCCLUDED = Color3.fromRGB(255, 80, 80)
local CUBE_EDGES = {
    { 1, 2 }, { 3, 4 }, { 5, 6 }, { 7, 8 },
    { 1, 3 }, { 2, 4 }, { 5, 7 }, { 6, 8 },
    { 1, 5 }, { 2, 6 }, { 3, 7 }, { 4, 8 },
}
local BONES = {
    "Head", "UpperSpine", "LeftShoulder", "LeftUpperArm", "LeftLowerArm",
    "RightShoulder", "RightUpperArm", "RightLowerArm", "LeftHip", "LeftUpperLeg",
    "LeftLowerLeg", "RightHip", "RightUpperLeg", "RightLowerLeg",
}

local function vp2(pos)
    local v = Camera:WorldToViewportPoint(pos)
    return Vector2.new(v.X, v.Y), v.Z
end
local function drawLine(l, a, b, color)
    l.From, l.To, l.Color, l.Visible = a, b, color, true
end
local function hideESP(d, h)
    for _, l in ipairs(d.box) do l.Visible = false end
    for _, l in pairs(d.skel) do l.Visible = false end
    if d.name then d.name.Visible = false end
    if d.dist then d.dist.Visible = false end
    if h then h.Enabled = false end
end
local function isTeammate(p)
    return LocalPlayer.Team ~= nil and p.Team == LocalPlayer.Team
end
local visParams = RaycastParams.new()
visParams.FilterType = Enum.RaycastFilterType.Exclude
local function isVisible(c, camPos)
    local root = c:FindFirstChild("HumanoidRootPart")
    if not root then return false end
    visParams.FilterDescendantsInstances = { LocalPlayer.Character, c }
    return workspace:Raycast(camPos, root.Position - camPos, visParams) == nil
end

local function newLine()
    local l = Drawing.new("Line")
    l.Thickness, l.Visible = 1, false
    return l
end
local function newText()
    local t = Drawing.new("Text")
    t.Size, t.Center, t.Outline, t.Visible = 13, true, true, false
    return t
end
local function createESP(p)
    if p == LocalPlayer or EDraw[p] then return end
    local d = { box = {}, skel = {} }
    if hasDrawing then
        for i = 1, 12 do d.box[i] = newLine() end
        for _, n in ipairs(BONES) do d.skel[n] = newLine() end
        d.name, d.dist = newText(), newText()
    end
    EDraw[p] = d
    local h = Instance.new("Highlight")
    h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    h.Enabled = false
    EHigh[p] = h
end
local function removeESP(p)
    local d, h = EDraw[p], EHigh[p]
    if d then
        for _, l in ipairs(d.box) do pcall(function() l:Remove() end) end
        for _, l in pairs(d.skel) do pcall(function() l:Remove() end) end
        if d.name then pcall(function() d.name:Remove() end) end
        if d.dist then pcall(function() d.dist:Remove() end) end
    end
    if h then pcall(function() h:Destroy() end) end
    EDraw[p], EHigh[p] = nil, nil
end

local function debugCheckNil()
    local checks = {
        createESP = createESP,
        removeESP = removeESP,
        updateESP = updateESP,
        track = track,
        report = report,
        guard = guard,
        aimStep = aimStep,
        aspectStep = aspectStep,
        viewFovStep = viewFovStep,
        Drawing = Drawing,
        Drawing_new = Drawing and Drawing.new,
        RunService = RunService,
        Players = Players,
    }
    for k, v in pairs(checks) do
        if type(v) ~= "function"
            and not (k == "Drawing" and type(v) == "table")
            and not (k == "RunService" and typeof(v) == "Instance")
            and not (k == "Players" and typeof(v) == "Instance")
        then
            warn("[NIL CHECK] " .. k .. " = " .. tostring(v) .. " (type: " .. type(v) .. ")")
        end
    end
end

local genericOn = false
local function startGeneric()
    if genericOn then
        return
    end --8334
    genericOn = true
    for _, p in ipairs(Players:GetPlayers()) do
        createESP(p) -- :8334 function startGeneric
    end
    track(Players.PlayerAdded:Connect(createESP))
    track(Players.PlayerRemoving:Connect(removeESP))
    track(RunService.RenderStepped:Connect(function()
        Camera = workspace.CurrentCamera
        if not Camera then
            return
        end
        for p in pairs(EDraw) do
            local ok, e = pcall(updateESP, p)
            if not ok then
                report("ESP", e)
            end
        end
    end))
    if hasDrawing then
        fovCircle = Drawing.new("Circle")
        fovCircle.Visible = false
        fovCircle.Thickness = 1
        fovCircle.NumSides = 64
        fovCircle.Filled = false
    end
    local camPrio = Enum.RenderPriority.Camera.Value + 1
    RunService:BindToRenderStep("flowedAim", camPrio, guard("Aimbot", aimStep))
    RunService:BindToRenderStep("flowedAspect", camPrio, guard("Aspect", aspectStep))
    RunService:BindToRenderStep("flowedFov", camPrio + 1, guard("View FOV", viewFovStep))
end

local function buildGenericTabs()
    -- ESP
    local tEsp = addTab("ESP")
    tEsp.Left:Header("ESP")
    tEsp.Left:Toggle("Enable", "esp_enable")
    tEsp.Left:Toggle("Skeleton", "esp_skeleton")
    tEsp.Left:Toggle("Highlights", "esp_highlight")
    tEsp.Left:Toggle("Box", "esp_box")
    tEsp.Left:Toggle("Names", "esp_names")
    tEsp.Left:Toggle("Distance", "esp_dist")
    tEsp.Left:Separator()
    tEsp.Left:Toggle("Team check", "esp_team")
    tEsp.Left:Toggle("Tint hidden players", "esp_vis_check")
    tEsp.Right:Header("Customization")
    tEsp.Right:Input("Max distance", "esp_max_dist", 0, 100000, 450, nil, true)
    tEsp.Right:Color("Skeleton color", "esp_skel_color", F.esp_skel_color)
    tEsp.Right:Color("Highlight fill", "esp_hl_fill", F.esp_hl_fill)
    tEsp.Right:Color("Highlight outline", "esp_hl_outline", F.esp_hl_outline)
    tEsp.Right:Color("Box color", "esp_box_color", F.esp_box_color)
    tEsp.Right:Color("Text color", "esp_text_color", F.esp_text_color)
    tEsp.Right:Dropdown("Box style", "esp_box_style", { "2D", "3D" })

    -- AIM
    local tAim = addTab("Aimbot")
    tAim.Left:Header("Aimbot")
    tAim.Left:Toggle("Enable", "aim_enable")
    tAim.Left:Toggle("Team check", "aim_team")
    tAim.Left:Toggle("Wall check", "aim_wall")
    tAim.Left:Slider("Smooth", "aim_smooth", 0, 1, 2, 0.35)
    tAim.Left:Separator()
    tAim.Left:Toggle("FOV", "fov_enable")
    tAim.Left:Color("FOV color", "fov_color", F.fov_color)
    tAim.Left:Input("FOV size", "fov_size", 1, 4000, 120, nil, true)
    tAim.Left:Dropdown("FOV style", "fov_style", { "Mouse", "Center" })
    tAim.Right:Dropdown("Part to aim", "aim_part", { "Head", "Torso" })
    tAim.Right:Dropdown("Type", "aim_type", { "Mouse", "Camera" })
    tAim.Right:Separator()
    tAim.Right:Keybind("Aimbot keybind", "aim_key")
    tAim.Right:Dropdown("Keybind type", "aim_key_type", { "Hold", "Switch", "Always" })
    tAim.Right:Label("not binded = always on")
    tAim.Right:Separator()
    tAim.Right:Header("Players aimbot exceptions")
    tAim.Right:PlayerList("aim_exceptions")

    -- Utils: left stays empty, everything lives under "View" on the right
    local tUtil = addTab("Utils")
    tUtil.Right:Header("View")
    local ar = tUtil.Right:CollapsingHeader("Aspect Ratio", false)
    ar:Toggle("Enable", "aspect_enable")
    ar:Slider("X", "aspect_x", 0.1, 1, 1, 1)
    ar:Slider("Y", "aspect_y", 0.1, 1, 1, 1)
    ar:Button("Reset", function()
        Controls.aspect_x(1)
        Controls.aspect_y(1)
    end)
    local fv = tUtil.Right:CollapsingHeader("FOV", false)
    fv:Toggle("Enable", "view_fov_enable")
    fv:Slider("FOV", "view_fov", 30, 120, 0, 70)
    fv:Button("Reset", function()
        Controls.view_fov(70)
    end)
    local hb = tUtil.Right:CollapsingHeader("Hitbox Extender", false)
    hb:Toggle("Enable", "hitbox_enable", hbSync)
    local ddPart = hb:Dropdown(
        "Part",
        "hitbox_part",
        { "HumanoidRootPart" },
        { byName = true, default = "HumanoidRootPart", onSelect = hbSync }
    )
    hb:Input("Size", "hitbox_size", 1, 1024, 10, hbSync, true)
    hb:Slider("Part transparency", "hitbox_transp", 0, 1, 2, 1, hbSync)

    local function refreshParts() -- this character's real BaseParts (R15 / R6 / whatever the place uses)
        local names, seen = { "HumanoidRootPart" }, { HumanoidRootPart = true }
        local c = LocalPlayer.Character
        if c then
            for _, p in ipairs(c:GetChildren()) do
                if p:IsA("BasePart") and not seen[p.Name] then
                    seen[p.Name] = true
                    names[#names + 1] = p.Name
                end
            end
        end
        ddPart:SetOptions(names)
    end
    track(LocalPlayer.CharacterAdded:Connect(function()
        task.wait(1)
        refreshParts()
    end))
    task.spawn(refreshParts)
end

-- =====================================================================================
-- module mounting + unload
-- =====================================================================================
local mounted -- { name, api }

-- returns ok, tabName. A broken module still gets a tab that shows the error.
local function mountModule(rec)
    local entry = rec.entry
    local name = entry.Name
    currentConfigModule = name
    local tabName = entry.TabName or name
    local tab = addTab(tabName, { tag = name })
    tab.Left:Header(name .. " " .. entry.Version)
    if not rec.factory then
        tab.Left:Label("Module failed to load:", T.err)
        tab.Left:Label(tostring(rec.err), T.err)
        return false, name
    end

    local api
    local function addModuleTab(extraName, opts)
        extraName = tostring(extraName or "")
        if extraName == "" or Tabs[extraName] then
            return nil
        end
        return addTab(extraName, opts or {})
    end

    local ctx = {
        Players = Players,
        RunService = RunService,
        UserInputService = UIS,
        LocalPlayer = LocalPlayer,
        Panel = tab.Left,
        Right = tab.Right,
        Panel1 = tab.Left,
        Panel2 = tab.LeftCenter,
        Panel3 = tab.RightCenter,
        Panel4 = tab.Right,
        Columns = { tab.Left, tab.LeftCenter, tab.RightCenter, tab.Right },
        Flags = F,
        AddTab = addModuleTab,
        SaveConfig = function()
            configAction("__autohop", "overwrite")
        end,
        BootstrapFile = "Scripts/flowed.cats/upd.lua",
        Track = track,
        Connect = function(signal, fn)
            return track(signal:Connect(guard(name, fn)))
        end,
        Safe = function(fn)
            return guard(name, fn)
        end,
        Log = function(msg)
            log("[" .. name .. "] " .. tostring(msg))
        end,
    }

    local ok, res = try(name, rec.factory, ctx)
    if not ok or type(res) ~= "table" then
        tab.Right:Label("Module failed to start:", T.err)
        tab.Right:Label(ok and "module did not return an API table" or tostring(res), T.err)
        return false, name
    end

    api = res
    if api.setEnabled then
        -- The module is mounted immediately; individual features keep their own off defaults.
        try(name, api.setEnabled, true)
    end
    mounted = { name = name, api = api }
    return true, tabName
end

unloadAll = function()
    Menu.ready = false
    setMenuInput(false)
    if mounted and mounted.api and mounted.api.destroy then
        try(mounted.name, mounted.api.destroy)
    end
    for _, c in ipairs(conns) do
        pcall(function()
            c:Disconnect()
        end)
    end
    table.clear(conns)
    for _, n in ipairs({ "flowedAim", "flowedAspect", "flowedFov" }) do
        pcall(function()
            RunService:UnbindFromRenderStep(n)
        end)
    end
    F.aspect_enable, F.view_fov_enable = false, false
    pcall(aspectStep)
    pcall(viewFovStep)
    pcall(hbStop)
    for p in pairs(EDraw or {}) do
        pcall(removeESP, p)
    end
    if fovCircle then
        pcall(function()
            fovCircle:Remove()
        end)
        fovCircle = nil
    end
    genv.flowedwtf = nil
    genv.flowedcats = nil
    pcall(function()
        settingsLayer:Destroy()
    end)
    pcall(function()
        gui:Destroy()
    end)
end
genv.flowedcats = {
    Unload = function()
        unloadAll()
    end,
}


--// boot
local function boot()
    local loader = makeLoader()
    loader.step("Loading assets...", 0.2)
    loadAssets()
    loader.step("Compiling modules...", 0.45)
    compileModules()
    loader.step("Detecting game...", 0.6)
    local rec = Registry[PLACE_ID]
    log(("PlaceId %d -> %s"):format(PLACE_ID, rec and rec.entry.Name or "no module"))
    loader.step("Building menu...", 0.8)

    local modOk, firstTab = false, nil
    if rec then
        if fsOk then
            local hopPath = configPath(rec.entry.Name, "__autohop")
            if fs.isfile(hopPath) then
                local okRead, raw = pcall(fs.read, hopPath)
                if okRead and type(raw) == "string" then
                    local okDec, data = pcall(function() return HttpService:JSONDecode(raw) end)
                    if okDec and type(data) == "table" and type(data.flags) == "table" then
                        for key, value in pairs(data.flags) do
                            local decoded = configDecode(value)
                            F[key] = decoded
                            Pending[key] = decoded
                        end
                    end
                end
                pcall(fs.del, hopPath)
            end
        end
        loader.step("Loading game module...", 0.82)
        local mountCallOk, mountOk, mountTab = try("Boot", mountModule, rec)
        if mountCallOk then
            modOk, firstTab = mountOk, mountTab
        else
            modOk, firstTab = false, rec.entry.TabName or rec.entry.Name
            loader.step("Module failed - opening fallback menu...", 0.86)
        end
        if modOk then
            setSub(rec.entry.Name .. " " .. rec.entry.Version, T.accent)
        else
            setSub(rec.entry.Name .. ": error", T.err)
        end
    else
        setSub("not supported")
    end -- 8653 function boot
    if not modOk then -- unsupported game or broken module: generic ESP / Aimbot / Utils
        buildGenericTabs()
        startGeneric()
    end
    firstTab = firstTab or "ESP"
    lastTab = firstTab
    selectTab(firstTab)
    icon.Image = ICON_ID

    wmIcon.Image = icon.Image
    loader.icon(ICON_ID)

    loader.finish()
    Menu.open = true
    Menu.ready = true

    wm.Visible = true
    setMenuVisible(true)
end

track(UIS.InputBegan:Connect(function(input, processed)
    if not Menu.ready then
        return
    end
    if captureFn then
        local value = inputToBind(input)
        if value then
            captureFn(value)
            captureFn = nil
        end
        return
    end
    if bindMatches(input, F.menu_key) then
        Menu.open = not Menu.open
        setMenuVisible(Menu.open)
        return
    end
    if processed then return end
end)) --8692

task.spawn(function()
    local ok, err = xpcall(boot, function(e)
        return debug.traceback(tostring(e), 2)
    end)
    if not ok then
        report("Boot", err)
        local l = gui:FindFirstChild("Loader")
        if l then
            l:Destroy()
        end -- a failed boot must not leave the splash covering the screen
        Menu.open = true
        Menu.ready = true

    wm.Visible = true
        setMenuVisible(true)
    end
end)
