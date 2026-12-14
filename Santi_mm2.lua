-- santi mm2 | Luau optimizado para PC y móvil
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

-- Limpieza si se re-ejecuta
local oldGui = PlayerGui:FindFirstChild("SantiMM2_GUI")
if oldGui then
	oldGui:Destroy()
end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "SantiMM2_GUI"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = PlayerGui

-- ==========================================
-- UTILIDADES UI & ARRASTRE (PC + MÓVIL)
-- ==========================================
local function addCorner(instance, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 8)
	c.Parent = instance
	return c
end

local function addStroke(instance, color, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color or Color3.fromRGB(70, 70, 85)
	s.Thickness = thickness or 1.2
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = instance
	return s
end

local function makeDirectDraggable(frame, getLockedFn)
	local dragging = false
	local dragInput = nil
	local dragStart = nil
	local startPos = nil

	frame.InputBegan:Connect(function(input)
		if getLockedFn and getLockedFn() then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = frame.Position
			dragInput = input

			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end)

	frame.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			dragInput = input
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if dragging and input == dragInput then
			if getLockedFn and getLockedFn() then
				dragging = false
				return
			end
			local delta = input.Position - dragStart
			frame.Position = UDim2.new(
				startPos.X.Scale,
				startPos.X.Offset + delta.X,
				startPos.Y.Scale,
				startPos.Y.Offset + delta.Y
			)
		end
	end)
end

local function attachHoldToMove(frame, triggerButton, getLockedFn, onQuickTap, onMoveStateChange)
	local holding = false
	local moving = false
	local holdToken = 0
	local activeInput = nil
	local startPosInput = nil
	local startFramePos = nil

	local function stopDrag()
		holdToken += 1
		holding = false
		activeInput = nil
		if moving then
			moving = false
			if onMoveStateChange then onMoveStateChange(false) end
		end
	end

	triggerButton.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end

		activeInput = input
		startPosInput = input.Position
		startFramePos = frame.Position
		holding = true
		moving = false
		holdToken += 1
		local myToken = holdToken

		if not (getLockedFn and getLockedFn()) then
			task.delay(0.35, function()
				if holding and myToken == holdToken and not (getLockedFn and getLockedFn()) then
					moving = true
					if onMoveStateChange then onMoveStateChange(true) end
				end
			end)
		end

		input.Changed:Connect(function()
			if input.UserInputState == Enum.UserInputState.End then
				local wasMoving = moving
				stopDrag()
				if not wasMoving and onQuickTap then
					onQuickTap()
				end
			end
		end)
	end)

	UserInputService.InputChanged:Connect(function(input)
		if not holding or input ~= activeInput then return end
		if getLockedFn and getLockedFn() then
			stopDrag()
			return
		end

		local delta = input.Position - startPosInput
		if not moving and delta.Magnitude > 14 then
			moving = true
			if onMoveStateChange then onMoveStateChange(true) end
		end

		if moving then
			frame.Position = UDim2.new(
				startFramePos.X.Scale,
				startFramePos.X.Offset + delta.X,
				startFramePos.Y.Scale,
				startFramePos.Y.Offset + delta.Y
			)
		end
	end)
end

-- ==========================================
-- LÓGICA DE MM2 (ROLES, AIMBOT, FARM, FLING)
-- ==========================================
local function getCharacter()
	return LocalPlayer.Character
end

local function getRoot()
	local char = getCharacter()
	return char and char:FindFirstChild("HumanoidRootPart")
end

local function getPlayerRole(plr)
	if not plr then return "Innocent" end
	local bp = plr:FindFirstChild("Backpack")
	local char = plr.Character

	local hasKnife = (bp and bp:FindFirstChild("Knife")) or (char and char:FindFirstChild("Knife"))
	local hasGun = (bp and bp:FindFirstChild("Gun")) or (char and char:FindFirstChild("Gun"))
		or (bp and bp:FindFirstChild("Revolver")) or (char and char:FindFirstChild("Revolver"))

	if hasKnife then
		return "Murderer"
	elseif hasGun then
		return "Sheriff"
	end
	return "Innocent"
end

local function findMurderer()
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer and getPlayerRole(plr) == "Murderer" then
			return plr
		end
	end
	return nil
end

local function findClosestPlayer()
	local myRoot = getRoot()
	if not myRoot then return nil end

	local closestPlr = nil
	local shortestDist = math.huge

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer and plr.Character then
			local targetRoot = plr.Character:FindFirstChild("HumanoidRootPart")
			local hum = plr.Character:FindFirstChildOfClass("Humanoid")
			if targetRoot and hum and hum.Health > 0 then
				local dist = (targetRoot.Position - myRoot.Position).Magnitude
				if dist < shortestDist then
					shortestDist = dist
					closestPlr = plr
				end
			end
		end
	end
	return closestPlr
end

local function isPartVisible(originPos, targetPart, ignoreChar)
	if not targetPart or not targetPart:IsA("BasePart") then return false end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local filter = {}
	if LocalPlayer.Character then table.insert(filter, LocalPlayer.Character) end
	if ignoreChar then table.insert(filter, ignoreChar) end
	params.FilterDescendantsInstances = filter

	local dir = targetPart.Position - originPos
	local result = Workspace:Raycast(originPos, dir, params)
	return result == nil
end

local function pickSmartMurderPart(murderPlr)
	local char = murderPlr and murderPlr.Character
	if not char then return nil end

	local head = char:FindFirstChild("Head")
	local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
	local root = char:FindFirstChild("HumanoidRootPart")
	local hum = char:FindFirstChildOfClass("Humanoid")

	local myRoot = getRoot()
	local originPos = (myRoot and (myRoot.Position + Vector3.new(0, 1.5, 0))) or Vector3.zero

	local isJumpingHard = false
	local isStill = false

	if root then
		local vy = root.AssemblyLinearVelocity.Y
		local horizSpeed = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude
		local state = hum and hum:GetState()
		if math.abs(vy) > 12 or state == Enum.HumanoidStateType.Jumping or state == Enum.HumanoidStateType.Freefall then
			isJumpingHard = true
		elseif horizSpeed < 1.5 and math.abs(vy) < 1.5 then
			isStill = true
		end
	end

	if isJumpingHard then
		local chest = torso or root or head
		if chest and isPartVisible(originPos, chest, char) then
			return chest
		end
	end

	if isStill and head and isPartVisible(originPos, head, char) then
		return head
	end

	local candidateOrder = {
		torso,
		root,
		head,
		char:FindFirstChild("RightHand"),
		char:FindFirstChild("LeftHand"),
		char:FindFirstChild("Right Arm"),
		char:FindFirstChild("Left Arm"),
		char:FindFirstChild("RightLowerArm"),
		char:FindFirstChild("LeftLowerArm"),
		char:FindFirstChild("RightFoot"),
		char:FindFirstChild("LeftFoot"),
	}

	for _, part in ipairs(candidateOrder) do
		if part and part:IsA("BasePart") and isPartVisible(originPos, part, char) then
			return part
		end
	end

	return torso or root or head
end

local function equipToolByName(name)
	local char = getCharacter()
	if not char then return nil end
	local equipped = char:FindFirstChild(name)
	if equipped and equipped:IsA("Tool") then
		return equipped
	end
	local bp = LocalPlayer:FindFirstChild("Backpack")
	local tool = bp and bp:FindFirstChild(name)
	if tool and tool:IsA("Tool") then
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then
			hum:EquipTool(tool)
			return tool
		end
	end
	return nil
end

local function snapAimBodyAt(targetPos)
	local root = getRoot()
	if not root or not targetPos then return end
	local flatTarget = Vector3.new(targetPos.X, root.Position.Y, targetPos.Z)
	root.CFrame = CFrame.lookAt(root.Position, flatTarget)
end

local function fireToolAtPosition(tool, targetPos)
	if not tool or not targetPos then return end

	for _, desc in ipairs(tool:GetDescendants()) do
		if desc:IsA("RemoteEvent") then
			pcall(function() desc:FireServer(1, targetPos, "AH") end)
			pcall(function() desc:FireServer(targetPos) end)
			pcall(function() desc:FireServer(CFrame.new(targetPos)) end)
		elseif desc:IsA("RemoteFunction") then
			task.spawn(function()
				pcall(function() desc:InvokeServer(1, targetPos, "AH") end)
				pcall(function() desc:InvokeServer(targetPos) end)
			end)
		end
	end

	tool:Activate()
end

local function shotMurderAction()
	local murder = findMurderer()
	if not murder then return end

	local aimPart = pickSmartMurderPart(murder)
	if not aimPart then return end

	local gun = equipToolByName("Gun") or equipToolByName("Revolver")
	if not gun then return end

	local predictedPos = aimPart.Position + (aimPart.AssemblyLinearVelocity * 0.08)
	snapAimBodyAt(predictedPos)
	task.wait()
	fireToolAtPosition(gun, predictedPos)
end

local function throwKnifeAction()
	local closest = findClosestPlayer()
	if not closest or not closest.Character then return end

	local targetPart = closest.Character:FindFirstChild("UpperTorso")
		or closest.Character:FindFirstChild("Torso")
		or closest.Character:FindFirstChild("HumanoidRootPart")
		or closest.Character:FindFirstChild("Head")
	if not targetPart then return end

	local knife = equipToolByName("Knife")
	if not knife then return end

	local predictedPos = targetPart.Position + (targetPart.AssemblyLinearVelocity * 0.08)
	snapAimBodyAt(predictedPos)
	task.wait()

	local throwRemote = knife:FindFirstChild("Throw", true)
	if throwRemote and throwRemote:IsA("RemoteEvent") then
		pcall(function() throwRemote:FireServer(CFrame.new(predictedPos), predictedPos) end)
		pcall(function() throwRemote:FireServer(predictedPos) end)
	end

	fireToolAtPosition(knife, predictedPos)
end

local function grabGunAction()
	local root = getRoot()
	if not root then return end

	local gunDrop = Workspace:FindFirstChild("GunDrop", true)
	if gunDrop and gunDrop:IsA("BasePart") then
		local prevCF = root.CFrame
		root.CFrame = gunDrop.CFrame + Vector3.new(0, 2, 0)
		task.delay(0.35, function()
			if root and root.Parent and not (LocalPlayer.Backpack:FindFirstChild("Gun") or (LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Gun"))) then
				root.CFrame = prevCF
			end
		end)
	end
end

-- ==========================================
-- FLING MEJORADO (MÁS TIEMPO Y EMPUJE)
-- ==========================================
local selectedFlingPlayer = nil
local isFlingingNow = false

local orbitOffsets = {
	Vector3.new(0, 0, -1.8),
	Vector3.new(1.8, 0, 0),
	Vector3.new(0, 0, 1.8),
	Vector3.new(-1.8, 0, 0),
}

local function flingTargetPlayer(targetPlr)
	if isFlingingNow then return end
	local myRoot = getRoot()
	local myChar = getCharacter()
	if not myRoot or not myChar or not targetPlr or not targetPlr.Character then return end

	local targetRoot = targetPlr.Character:FindFirstChild("HumanoidRootPart")
	local targetHum = targetPlr.Character:FindFirstChildOfClass("Humanoid")
	if not targetRoot or not targetHum or targetHum.Health <= 0 then return end

	isFlingingNow = true
	local savedCF = myRoot.CFrame
	local hum = myChar:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.PlatformStand = true
		hum:ChangeState(Enum.HumanoidStateType.Physics)
	end

	local prevCanCollide = {}
	for _, part in ipairs(myChar:GetDescendants()) do
		if part:IsA("BasePart") then
			prevCanCollide[part] = part.CanCollide
			part.CanCollide = false
		end
	end

	local bav = Instance.new("BodyAngularVelocity")
	bav.AngularVelocity = Vector3.new(0, 45000, 0)
	bav.MaxTorque = Vector3.new(math.huge, math.huge, math.huge)
	bav.P = math.huge
	bav.Parent = myRoot

	local bv = Instance.new("BodyVelocity")
	bv.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
	bv.P = math.huge
	bv.Velocity = Vector3.new(0, 2400, 0)
	bv.Parent = myRoot

	local startClock = os.clock()
	local duration = 2.4
	local step = 0

	while os.clock() - startClock < duration do
		if not targetRoot or not targetRoot.Parent or not myRoot or not myRoot.Parent then break end
		local tHum = targetPlr.Character and targetPlr.Character:FindFirstChildOfClass("Humanoid")
		if not tHum or tHum.Health <= 0 then break end

		step += 1
		local off = orbitOffsets[(step % #orbitOffsets) + 1]
		local outDir = Vector3.new(off.X, 0, off.Z)
		if outDir.Magnitude < 0.01 then
			outDir = Vector3.new(0, 0, -1)
		else
			outDir = outDir.Unit
		end

		local spinAngle = (os.clock() - startClock) * 60
		myRoot.CFrame = CFrame.new(targetRoot.Position + off) * CFrame.Angles(spinAngle, spinAngle * 1.4, spinAngle * 0.7)
		bv.Velocity = Vector3.new(outDir.X * 2600, 2400, outDir.Z * 2600)
		myRoot.AssemblyLinearVelocity = bv.Velocity
		myRoot.AssemblyAngularVelocity = Vector3.new(45000, 45000, 45000)
		task.wait(0.025)
	end

	bv:Destroy()
	bav:Destroy()

	for part, oldCollide in pairs(prevCanCollide) do
		if part and part.Parent then
			part.CanCollide = oldCollide
		end
	end

	if myRoot and myRoot.Parent then
		myRoot.AssemblyLinearVelocity = Vector3.zero
		myRoot.AssemblyAngularVelocity = Vector3.zero
		myRoot.CFrame = savedCF
	end
	if hum and hum.Parent then
		hum.PlatformStand = false
		hum:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
	isFlingingNow = false
end

-- ==========================================
-- AUTO FARM (BOCA ABAJO + NOCLIP EN MAPAS GRANDES)
-- ==========================================
local autoFarmEnabled = false
local farmCycleDone = false

local realCollectibleKeywords = {
	"coin",
	"candy",
	"snow",
	"flake",
	"token",
}

local function isPartInPlayerCharacter(part)
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character and part:IsDescendantOf(plr.Character) then
			return true
		end
	end
	return false
end

local function isValidCollectiblePart(part)
	if not part or not part:IsA("BasePart") or not part.Parent then return false end
	if isPartInPlayerCharacter(part) then return false end

	local maxDim = math.max(part.Size.X, part.Size.Y, part.Size.Z)
	if maxDim > 14 then return false end
	if part.Position.Y > 140 or part.Position.Y < -120 then return false end

	local nameLower = string.lower(part.Name)
	local parentLower = string.lower(part.Parent.Name)

	for _, kw in ipairs(realCollectibleKeywords) do
		if string.find(nameLower, kw, 1, true) or string.find(parentLower, kw, 1, true) then
			return true
		end
	end

	return false
end

local function findNearestCollectible()
	local root = getRoot()
	if not root then return nil end

	local bestPart = nil
	local bestDist = math.huge

	local coinContainer = Workspace:FindFirstChild("CoinContainer", true)
	local searchRoots = coinContainer and { coinContainer } or { Workspace }

	for _, container in ipairs(searchRoots) do
		for _, desc in ipairs(container:GetDescendants()) do
			if isValidCollectiblePart(desc) then
				local dist = (desc.Position - root.Position).Magnitude
				if dist < bestDist then
					bestDist = dist
					bestPart = desc
				end
			end
		end
	end

	return bestPart
end

local function setFarmNoclipState(active)
	local char = getCharacter()
	if not char then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.PlatformStand = active
		if active then
			hum:ChangeState(Enum.HumanoidStateType.Physics)
		else
			hum:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end
	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") then
			part.CanCollide = not active
		end
	end
end

local function isBagFull()
	for _, gui in ipairs(PlayerGui:GetDescendants()) do
		if gui:IsA("TextLabel") then
			local txt = string.lower(gui.Text)
			if string.find(txt, "bag full", 1, true) or string.find(txt, "full", 1, true) then
				return true
			end
			local cur, maxVal = string.match(txt, "(%d+)%s*/%s*(%d+)")
			if cur and maxVal and tonumber(cur) >= tonumber(maxVal) and tonumber(maxVal) >= 10 then
				return true
			end
		end
	end
	return false
end

local function resetFarmPositionAndState()
	local root = getRoot()
	setFarmNoclipState(false)
	if root then
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		root.CFrame = CFrame.new(root.Position + Vector3.new(0, 1.5, 0))
	end
	farmCycleDone = false
end

RunService.Stepped:Connect(function()
	if autoFarmEnabled and not isFlingingNow then
		local char = getCharacter()
		if char then
			for _, part in ipairs(char:GetDescendants()) do
				if part:IsA("BasePart") and part.CanCollide then
					part.CanCollide = false
				end
			end
		end
	end
end)

task.spawn(function()
	while true do
		task.wait(0.14)
		if autoFarmEnabled and not isFlingingNow then
			local root = getRoot()
			local char = getCharacter()
			if root and char then
				setFarmNoclipState(true)
				if isBagFull() and not farmCycleDone then
					farmCycleDone = true
					resetFarmPositionAndState()
				else
					local targetPart = findNearestCollectible()
					if targetPart then
						root.AssemblyLinearVelocity = Vector3.zero
						root.AssemblyAngularVelocity = Vector3.zero
						root.CFrame = CFrame.new(targetPart.Position) * CFrame.Angles(math.pi, 0, 0)
					end
				end
			end
		end
	end
end)

-- ==========================================
-- ESP CON AURA + NOMBRE CHICO
-- ==========================================
local espEnabled = false
local espVisualsFolder = Instance.new("Folder")
espVisualsFolder.Name = "SantiMM2_ESP_Visuals"
espVisualsFolder.Parent = ScreenGui

local playerEspCache = {}
local gunEspHighlight = nil
local gunEspGui = nil
local gunEspLabel = nil

local function ensurePlayerVisuals(plr)
	if playerEspCache[plr] then
		return playerEspCache[plr]
	end

	local hl = Instance.new("Highlight")
	hl.Name = "SantiMM2_Aura"
	hl.FillTransparency = 0.55
	hl.OutlineTransparency = 0.05
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.Enabled = false
	hl.Parent = espVisualsFolder

	local bg = Instance.new("BillboardGui")
	bg.Name = "SantiMM2_NameTag"
	bg.Size = UDim2.new(0, 74, 0, 14)
	bg.StudsOffset = Vector3.new(0, 2.25, 0)
	bg.AlwaysOnTop = true
	bg.Enabled = false
	bg.Parent = espVisualsFolder

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, 0, 1, 0)
	lbl.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
	lbl.BackgroundTransparency = 0.35
	lbl.TextColor3 = Color3.new(1, 1, 1)
	lbl.TextSize = 9
	lbl.TextScaled = false
	lbl.Font = Enum.Font.GothamBold
	lbl.Parent = bg
	addCorner(lbl, 4)

	local entry = { highlight = hl, gui = bg, label = lbl }
	playerEspCache[plr] = entry
	return entry
end

local function ensureGunVisuals()
	if not gunEspHighlight then
		gunEspHighlight = Instance.new("Highlight")
		gunEspHighlight.Name = "SantiMM2_GunAura"
		gunEspHighlight.FillColor = Color3.fromRGB(255, 215, 60)
		gunEspHighlight.OutlineColor = Color3.fromRGB(255, 235, 130)
		gunEspHighlight.FillTransparency = 0.45
		gunEspHighlight.OutlineTransparency = 0.1
		gunEspHighlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		gunEspHighlight.Enabled = false
		gunEspHighlight.Parent = espVisualsFolder
	end

	if not gunEspGui then
		gunEspGui = Instance.new("BillboardGui")
		gunEspGui.Name = "SantiMM2_GunTag"
		gunEspGui.Size = UDim2.new(0, 44, 0, 13)
		gunEspGui.StudsOffset = Vector3.new(0, 1.3, 0)
		gunEspGui.AlwaysOnTop = true
		gunEspGui.Enabled = false
		gunEspGui.Parent = espVisualsFolder

		gunEspLabel = Instance.new("TextLabel")
		gunEspLabel.Size = UDim2.new(1, 0, 1, 0)
		gunEspLabel.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
		gunEspLabel.BackgroundTransparency = 0.35
		gunEspLabel.Text = "GUN"
		gunEspLabel.TextColor3 = Color3.fromRGB(255, 220, 75)
		gunEspLabel.TextSize = 9
		gunEspLabel.Font = Enum.Font.GothamBold
		gunEspLabel.Parent = gunEspGui
		addCorner(gunEspLabel, 4)
	end
end

local function hideAllESP()
	for _, entry in pairs(playerEspCache) do
		entry.highlight.Enabled = false
		entry.gui.Enabled = false
		entry.highlight.Adornee = nil
		entry.gui.Adornee = nil
	end
	if gunEspHighlight then
		gunEspHighlight.Enabled = false
		gunEspHighlight.Adornee = nil
	end
	if gunEspGui then
		gunEspGui.Enabled = false
		gunEspGui.Adornee = nil
	end
end

local function refreshESP()
	if not espEnabled then
		hideAllESP()
		return
	end

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			local entry = ensurePlayerVisuals(plr)
			local char = plr.Character
			local head = char and (char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart"))
			local hum = char and char:FindFirstChildOfClass("Humanoid")

			if char and head and hum and hum.Health > 0 then
				local role = getPlayerRole(plr)
				local color = Color3.fromRGB(165, 235, 175)
				if role == "Murderer" then
					color = Color3.fromRGB(255, 65, 75)
				elseif role == "Sheriff" then
					color = Color3.fromRGB(75, 165, 255)
				end

				entry.highlight.Adornee = char
				entry.highlight.FillColor = color
				entry.highlight.OutlineColor = color
				entry.highlight.Enabled = true

				entry.gui.Adornee = head
				entry.label.Text = plr.Name
				entry.label.TextColor3 = color
				entry.gui.Enabled = true
			else
				entry.highlight.Enabled = false
				entry.gui.Enabled = false
			end
		end
	end

	ensureGunVisuals()
	local gunDrop = Workspace:FindFirstChild("GunDrop", true)
	if gunDrop and gunDrop:IsA("BasePart") then
		gunEspHighlight.Adornee = gunDrop
		gunEspHighlight.Enabled = true
		gunEspGui.Adornee = gunDrop
		gunEspGui.Enabled = true
	else
		gunEspHighlight.Enabled = false
		gunEspGui.Enabled = false
	end
end

Players.PlayerRemoving:Connect(function(plr)
	local entry = playerEspCache[plr]
	if entry then
		entry.highlight:Destroy()
		entry.gui:Destroy()
		playerEspCache[plr] = nil
	end
end)

task.spawn(function()
	while true do
		task.wait(0.45)
		if espEnabled then
			refreshESP()
		end
	end
end)

-- ==========================================
-- ANTI FLING OPTIMIZADO
-- ==========================================
local antiFlingEnabled = false
local lastAntiFling = 0

RunService.Heartbeat:Connect(function()
	if not antiFlingEnabled then return end
	local now = os.clock()
	if now - lastAntiFling < 0.12 then return end
	lastAntiFling = now

	local root = getRoot()
	local char = getCharacter()
	if root and char then
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum and hum:GetState() == Enum.HumanoidStateType.Physics then
			hum:ChangeState(Enum.HumanoidStateType.GettingUp)
		end

		local vel = root.AssemblyLinearVelocity
		local ang = root.AssemblyAngularVelocity
		if vel.Magnitude > 95 then
			root.AssemblyLinearVelocity = Vector3.new(0, math.clamp(vel.Y, -50, 50), 0)
		end
		if ang.Magnitude > 20 then
			root.AssemblyAngularVelocity = Vector3.zero
		end

		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") then
				part.CustomPhysicalProperties = PhysicalProperties.new(1, 0.3, 0, 1, 1)
			end
		end
	end
end)

-- ==========================================
-- BOTONES FLOTANTES (SHOT, TIRAR, TIME, FLING CON CANECA)
-- ==========================================
local function createFloatingActionButton(config)
	local hasTrash = config.HasTrash == true
	local rightPad = hasTrash and 66 or 36

	local frame = Instance.new("Frame")
	frame.Name = config.Name
	frame.Size = config.Size or UDim2.new(0, hasTrash and 168 or 138, 0, 44)
	frame.Position = config.Position
	frame.BackgroundColor3 = Color3.fromRGB(24, 24, 30)
	frame.Visible = false
	frame.Parent = ScreenGui
	addCorner(frame, 10)
	local stroke = addStroke(frame, Color3.fromRGB(90, 90, 115), 1.4)

	local locked = false

	local actionBtn = Instance.new("TextButton")
	actionBtn.Size = UDim2.new(1, -rightPad, 1, 0)
	actionBtn.Position = UDim2.new(0, 0, 0, 0)
	actionBtn.BackgroundTransparency = 1
	actionBtn.Text = config.Text
	actionBtn.TextColor3 = Color3.fromRGB(240, 240, 248)
	actionBtn.TextSize = 12
	actionBtn.Font = Enum.Font.GothamBold
	actionBtn.Parent = frame

	local lockBtn = Instance.new("TextButton")
	lockBtn.Size = UDim2.new(0, 28, 0, 32)
	lockBtn.Position = UDim2.new(1, hasTrash and -62 or -32, 0.5, -16)
	lockBtn.BackgroundColor3 = Color3.fromRGB(36, 36, 46)
	lockBtn.Text = "🔓"
	lockBtn.TextColor3 = Color3.fromRGB(235, 235, 240)
	lockBtn.TextSize = 13
	lockBtn.Font = Enum.Font.GothamBold
	lockBtn.Parent = frame
	addCorner(lockBtn, 8)

	local trashBtn = nil
	if hasTrash then
		trashBtn = Instance.new("TextButton")
		trashBtn.Size = UDim2.new(0, 28, 0, 32)
		trashBtn.Position = UDim2.new(1, -31, 0.5, -16)
		trashBtn.BackgroundColor3 = Color3.fromRGB(130, 35, 45)
		trashBtn.Text = "🗑️"
		trashBtn.TextColor3 = Color3.new(1, 1, 1)
		trashBtn.TextSize = 13
		trashBtn.Font = Enum.Font.GothamBold
		trashBtn.Parent = frame
		addCorner(trashBtn, 8)

		trashBtn.MouseButton1Click:Connect(function()
			frame.Visible = false
			if config.OnTrash then
				config.OnTrash()
			end
		end)
	end

	local function setLocked(state)
		locked = state
		lockBtn.Text = locked and "🔒" or "🔓"
		lockBtn.BackgroundColor3 = locked and Color3.fromRGB(140, 45, 55) or Color3.fromRGB(36, 36, 46)
		stroke.Color = locked and Color3.fromRGB(220, 80, 95) or Color3.fromRGB(90, 90, 115)
	end

	lockBtn.MouseButton1Click:Connect(function()
		setLocked(not locked)
	end)

	attachHoldToMove(
		frame,
		actionBtn,
		function() return locked end,
		function()
			if config.OnClick then
				task.spawn(config.OnClick)
			end
		end,
		function(isMoving)
			if not locked then
				stroke.Color = isMoving and Color3.fromRGB(255, 200, 70) or Color3.fromRGB(90, 90, 115)
			end
		end
	)

	return frame, actionBtn, setLocked
end

-- 1) Shot murder
local shotFrame = createFloatingActionButton({
	Name = "Float_ShotMurder",
	Text = "Shot murder",
	Position = UDim2.new(0.68, 0, 0.25, 0),
	OnClick = shotMurderAction
})

-- 2) Tirar cuchillo
local knifeFrame = createFloatingActionButton({
	Name = "Float_TirarCuchillo",
	Text = "tirar cuchillo",
	Position = UDim2.new(0.68, 0, 0.36, 0),
	OnClick = throwKnifeAction
})

-- 3) Fling flotante con candado y caneca para quitarlo
local flingFloatFrame, flingFloatBtn = createFloatingActionButton({
	Name = "Float_FlingTarget",
	Text = "fling",
	HasTrash = true,
	Position = UDim2.new(0.64, 0, 0.47, 0),
	OnClick = function()
		if selectedFlingPlayer and selectedFlingPlayer.Parent then
			flingTargetPlayer(selectedFlingPlayer)
		end
	end,
	OnTrash = function()
		selectedFlingPlayer = nil
		if refreshFlingList then
			refreshFlingList()
		end
	end
})

-- 4) Time (3 min = 180s; auto-reinicio al iniciar/terminar ronda; 3 toques = candado invisible; 4 toques = ocultar)
local timeFrame = Instance.new("Frame")
timeFrame.Name = "Float_Time"
timeFrame.Size = UDim2.new(0, 128, 0, 42)
timeFrame.Position = UDim2.new(0.45, 0, 0.12, 0)
timeFrame.BackgroundColor3 = Color3.fromRGB(24, 24, 30)
timeFrame.Visible = false
timeFrame.Parent = ScreenGui
local timeCorner = addCorner(timeFrame, 10)
local timeStroke = addStroke(timeFrame, Color3.fromRGB(80, 150, 230), 1.4)

local timeInvisibleLock = false
local tapCount = 0
local lastTapClock = 0
local timeRemaining = 180
local lastResetClock = 0

local timeBtn = Instance.new("TextButton")
timeBtn.Size = UDim2.new(1, 0, 1, 0)
timeBtn.BackgroundTransparency = 1
timeBtn.Text = "time: 03:00"
timeBtn.TextColor3 = Color3.fromRGB(240, 245, 255)
timeBtn.TextSize = 13
timeBtn.Font = Enum.Font.GothamBold
timeBtn.Parent = timeFrame

local function resetMatchTimer()
	local now = os.clock()
	if now - lastResetClock < 2 then return end
	lastResetClock = now
	timeRemaining = 180
	timeBtn.Text = "time: 03:00"
end

local function applyInvisibleLockState(active)
	timeInvisibleLock = active
	if active then
		timeFrame.BackgroundTransparency = 1
		timeCorner.CornerRadius = UDim.new(0, 0)
		timeStroke.Transparency = 1
		timeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	else
		timeFrame.BackgroundTransparency = 0
		timeCorner.CornerRadius = UDim.new(0, 10)
		timeStroke.Transparency = 0
		timeBtn.TextColor3 = Color3.fromRGB(240, 245, 255)
	end
end

attachHoldToMove(
	timeFrame,
	timeBtn,
	function() return timeInvisibleLock end,
	function()
		local now = os.clock()
		if now - lastTapClock > 1.2 then
			tapCount = 0
		end
		lastTapClock = now
		tapCount += 1

		if tapCount == 3 then
			applyInvisibleLockState(not timeInvisibleLock)
		elseif tapCount >= 4 then
			tapCount = 0
			applyInvisibleLockState(false)
			timeFrame.Visible = false
		end
	end,
	function(isMoving)
		if not timeInvisibleLock then
			timeStroke.Color = isMoving and Color3.fromRGB(255, 200, 70) or Color3.fromRGB(80, 150, 230)
		end
	end
)

LocalPlayer.CharacterAdded:Connect(function()
	farmCycleDone = false
	setFarmNoclipState(false)
	resetMatchTimer()
end)

task.spawn(function()
	local prevMurderUserId = nil
	local hadActiveRound = false

	while true do
		task.wait(1.2)
		local murder = findMurderer()
		local currentMurderId = murder and murder.UserId or nil

		if currentMurderId and currentMurderId ~= prevMurderUserId then
			resetMatchTimer()
			farmCycleDone = false
			hadActiveRound = true
		elseif not currentMurderId and hadActiveRound then
			resetMatchTimer()
			farmCycleDone = false
			hadActiveRound = false
		end

		prevMurderUserId = currentMurderId
	end
end)

task.spawn(function()
	while true do
		task.wait(1)
		if timeRemaining > 0 then
			timeRemaining -= 1
		else
			resetMatchTimer()
		end
		local mins = math.floor(timeRemaining / 60)
		local secs = timeRemaining % 60
		timeBtn.Text = string.format("time: %02d:%02d", mins, secs)
	end
end)

-- ==========================================
-- MENÚ PRINCIPAL (santi mm2) CON APARTADOS
-- ==========================================
local reopenBtn = Instance.new("TextButton")
reopenBtn.Name = "Reopen_SantiMM2"
reopenBtn.Size = UDim2.new(0, 104, 0, 34)
reopenBtn.Position = UDim2.new(0.03, 0, 0.2, 0)
reopenBtn.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
reopenBtn.Text = "santi mm2"
reopenBtn.TextColor3 = Color3.fromRGB(245, 245, 255)
reopenBtn.TextSize = 13
reopenBtn.Font = Enum.Font.GothamBold
reopenBtn.Visible = false
reopenBtn.Parent = ScreenGui
addCorner(reopenBtn, 8)
addStroke(reopenBtn, Color3.fromRGB(110, 110, 145), 1.2)
makeDirectDraggable(reopenBtn, function() return false end)

local mainMenu = Instance.new("Frame")
mainMenu.Name = "MainMenu_SantiMM2"
mainMenu.Size = UDim2.new(0, 276, 0, 336)
mainMenu.Position = UDim2.new(0.5, -138, 0.5, -168)
mainMenu.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
mainMenu.Visible = false
mainMenu.Parent = ScreenGui
addCorner(mainMenu, 12)
addStroke(mainMenu, Color3.fromRGB(95, 95, 125), 1.5)
makeDirectDraggable(mainMenu, function() return false end)

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 38)
header.BackgroundColor3 = Color3.fromRGB(30, 30, 38)
header.Parent = mainMenu
addCorner(header, 12)

local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, -48, 1, 0)
titleLabel.Position = UDim2.new(0, 12, 0, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.Text = "santi mm2"
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.TextColor3 = Color3.fromRGB(250, 250, 255)
titleLabel.TextSize = 15
titleLabel.Font = Enum.Font.GothamBold
titleLabel.Parent = header

local exitBtn = Instance.new("TextButton")
exitBtn.Size = UDim2.new(0, 30, 0, 26)
exitBtn.Position = UDim2.new(1, -36, 0.5, -13)
exitBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 55)
exitBtn.Text = "X"
exitBtn.TextColor3 = Color3.new(1, 1, 1)
exitBtn.TextSize = 13
exitBtn.Font = Enum.Font.GothamBold
exitBtn.Parent = header
addCorner(exitBtn, 7)

exitBtn.MouseButton1Click:Connect(function()
	mainMenu.Visible = false
	reopenBtn.Visible = true
end)

reopenBtn.MouseButton1Click:Connect(function()
	reopenBtn.Visible = false
	mainMenu.Visible = true
end)

local tabBar = Instance.new("Frame")
tabBar.Size = UDim2.new(1, -16, 0, 30)
tabBar.Position = UDim2.new(0, 8, 0, 44)
tabBar.BackgroundTransparency = 1
tabBar.Parent = mainMenu

local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.Padding = UDim.new(0, 6)
tabLayout.Parent = tabBar

local pages = {}
local tabButtons = {}

local function createPage(name)
	local p = Instance.new("ScrollingFrame")
	p.Name = "Page_" .. name
	p.Size = UDim2.new(1, -16, 1, -84)
	p.Position = UDim2.new(0, 8, 0, 78)
	p.BackgroundTransparency = 1
	p.ScrollBarThickness = 4
	p.CanvasSize = UDim2.new(0, 0, 0, 310)
	p.Visible = false
	p.Parent = mainMenu

	local lay = Instance.new("UIListLayout")
	lay.Padding = UDim.new(0, 7)
	lay.Parent = p

	pages[name] = p
	return p, lay
end

local mainPage = createPage("Main")
local farmPage = createPage("farm")
local flingPage = createPage("fling")

local function switchTab(tabName)
	for name, page in pairs(pages) do
		page.Visible = (name == tabName)
	end
	for name, btn in pairs(tabButtons) do
		btn.BackgroundColor3 = (name == tabName) and Color3.fromRGB(65, 110, 210) or Color3.fromRGB(34, 34, 44)
	end
	if tabName == "fling" and refreshFlingList then
		refreshFlingList()
	end
end

local function createTabButton(tabName, labelText)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(0.32, 0, 1, 0)
	btn.BackgroundColor3 = Color3.fromRGB(34, 34, 44)
	btn.Text = labelText
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.TextSize = 12
	btn.Font = Enum.Font.GothamBold
	btn.Parent = tabBar
	addCorner(btn, 7)
	btn.MouseButton1Click:Connect(function()
		switchTab(tabName)
	end)
	tabButtons[tabName] = btn
end

createTabButton("Main", "Main")
createTabButton("farm", "farm")
createTabButton("fling", "fling")

local function createListButton(parent, text, callback)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1, -6, 0, 35)
	b.BackgroundColor3 = Color3.fromRGB(34, 34, 44)
	b.Text = text
	b.TextColor3 = Color3.fromRGB(240, 240, 248)
	b.TextSize = 12
	b.Font = Enum.Font.GothamBold
	b.Parent = parent
	addCorner(b, 8)
	addStroke(b, Color3.fromRGB(70, 70, 90), 1)
	b.MouseButton1Click:Connect(function()
		callback(b)
	end)
	return b
end

-- --- APARTADO MAIN ---
local shotVisible = false
createListButton(mainPage, "Shot murder (HUD)", function(btn)
	shotVisible = not shotVisible
	shotFrame.Visible = shotVisible
	btn.BackgroundColor3 = shotVisible and Color3.fromRGB(45, 115, 75) or Color3.fromRGB(34, 34, 44)
end)

local knifeVisible = false
createListButton(mainPage, "tirar cuchillo (HUD)", function(btn)
	knifeVisible = not knifeVisible
	knifeFrame.Visible = knifeVisible
	btn.BackgroundColor3 = knifeVisible and Color3.fromRGB(45, 115, 75) or Color3.fromRGB(34, 34, 44)
end)

createListButton(mainPage, "time (3 min HUD)", function(btn)
	local nextState = not timeFrame.Visible
	if nextState then
		resetMatchTimer()
		tapCount = 0
		applyInvisibleLockState(false)
	end
	timeFrame.Visible = nextState
	btn.BackgroundColor3 = nextState and Color3.fromRGB(45, 95, 145) or Color3.fromRGB(34, 34, 44)
end)

createListButton(mainPage, "ESP roles / gun: OFF", function(btn)
	espEnabled = not espEnabled
	btn.Text = espEnabled and "ESP roles / gun: ON" or "ESP roles / gun: OFF"
	btn.BackgroundColor3 = espEnabled and Color3.fromRGB(45, 115, 75) or Color3.fromRGB(34, 34, 44)
	if espEnabled then
		refreshESP()
	else
		hideAllESP()
	end
end)

createListButton(mainPage, "coger gun", function()
	grabGunAction()
end)

createListButton(mainPage, "anti fling: OFF", function(btn)
	antiFlingEnabled = not antiFlingEnabled
	btn.Text = antiFlingEnabled and "anti fling: ON" or "anti fling: OFF"
	btn.BackgroundColor3 = antiFlingEnabled and Color3.fromRGB(45, 115, 75) or Color3.fromRGB(34, 34, 44)
end)

-- --- APARTADO FARM ---
local farmInfo = Instance.new("TextLabel")
farmInfo.Size = UDim2.new(1, -6, 0, 52)
farmInfo.BackgroundColor3 = Color3.fromRGB(27, 27, 35)
farmInfo.TextWrapped = true
farmInfo.Text = "Recolecta monedas/caramelos/copos boca abajo y atravesando paredes/pisos."
farmInfo.TextColor3 = Color3.fromRGB(210, 215, 230)
farmInfo.TextSize = 11
farmInfo.Font = Enum.Font.Gotham
farmInfo.Parent = farmPage
addCorner(farmInfo, 8)

createListButton(farmPage, "auto farm: OFF", function(btn)
	autoFarmEnabled = not autoFarmEnabled
	farmCycleDone = false
	btn.Text = autoFarmEnabled and "auto farm: ON" or "auto farm: OFF"
	btn.BackgroundColor3 = autoFarmEnabled and Color3.fromRGB(45, 115, 75) or Color3.fromRGB(34, 34, 44)
	if autoFarmEnabled then
		setFarmNoclipState(true)
	else
		resetFarmPositionAndState()
	end
end)

-- --- APARTADO FLING ---
local flingListContainer = Instance.new("Frame")
flingListContainer.Size = UDim2.new(1, -6, 0, 220)
flingListContainer.BackgroundTransparency = 1
flingListContainer.Parent = flingPage

local flingListLayout = Instance.new("UIListLayout")
flingListLayout.Padding = UDim.new(0, 6)
flingListLayout.Parent = flingListContainer

function refreshFlingList()
	for _, child in ipairs(flingListContainer:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end

	local entries = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			local role = getPlayerRole(plr)
			local priority = 3
			if role == "Murderer" then
				priority = 1
			elseif role == "Sheriff" then
				priority = 2
			end
			table.insert(entries, { player = plr, role = role, priority = priority })
		end
	end

	table.sort(entries, function(a, b)
		if a.priority ~= b.priority then
			return a.priority < b.priority
		end
		return string.lower(a.player.Name) < string.lower(b.player.Name)
	end)

	local count = 0
	for _, item in ipairs(entries) do
		count += 1
		local plr = item.player
		local role = item.role
		local isSelected = (selectedFlingPlayer == plr)

		local pBtn = Instance.new("TextButton")
		pBtn.Size = UDim2.new(1, 0, 0, 32)
		pBtn.Font = Enum.Font.GothamBold
		pBtn.TextSize = 12
		pBtn.Parent = flingListContainer
		addCorner(pBtn, 7)

		if role == "Murderer" then
			pBtn.Text = "🔪 " .. plr.Name .. " [MURDER]"
			pBtn.BackgroundColor3 = isSelected and Color3.fromRGB(190, 45, 55) or Color3.fromRGB(115, 30, 38)
			pBtn.TextColor3 = Color3.fromRGB(255, 225, 228)
		elseif role == "Sheriff" then
			pBtn.Text = "🔫 " .. plr.Name .. " [SHERIFF]"
			pBtn.BackgroundColor3 = isSelected and Color3.fromRGB(45, 115, 210) or Color3.fromRGB(30, 68, 125)
			pBtn.TextColor3 = Color3.fromRGB(225, 240, 255)
		else
			pBtn.Text = plr.Name
			pBtn.BackgroundColor3 = isSelected and Color3.fromRGB(65, 110, 210) or Color3.fromRGB(34, 34, 44)
			pBtn.TextColor3 = Color3.fromRGB(235, 235, 245)
		end

		pBtn.MouseButton1Click:Connect(function()
			selectedFlingPlayer = plr
			flingFloatBtn.Text = "fling: " .. plr.Name
			flingFloatFrame.Visible = true
			refreshFlingList()
		end)
	end

	flingListContainer.Size = UDim2.new(1, -6, 0, math.max(36, count * 38))
	flingPage.CanvasSize = UDim2.new(0, 0, 0, math.max(240, count * 38 + 20))
end

task.spawn(function()
	while true do
		task.wait(1.5)
		if pages["fling"].Visible then
			refreshFlingList()
		end
	end
end)

switchTab("Main")

-- ==========================================
-- PANTALLA DE CONTRASEÑA (1123)
-- ==========================================
local keyFrame = Instance.new("Frame")
keyFrame.Name = "KeyFrame_SantiMM2"
keyFrame.Size = UDim2.new(0, 240, 0, 155)
keyFrame.Position = UDim2.new(0.5, -120, 0.5, -77)
keyFrame.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
keyFrame.Parent = ScreenGui
addCorner(keyFrame, 12)
addStroke(keyFrame, Color3.fromRGB(100, 100, 130), 1.5)

local keyTitle = Instance.new("TextLabel")
keyTitle.Size = UDim2.new(1, -20, 0, 28)
keyTitle.Position = UDim2.new(0, 10, 0, 10)
keyTitle.BackgroundTransparency = 1
keyTitle.Text = "santi mm2 - contraseña"
keyTitle.TextColor3 = Color3.fromRGB(245, 245, 255)
keyTitle.TextSize = 14
keyTitle.Font = Enum.Font.GothamBold
keyTitle.Parent = keyFrame

local keyBox = Instance.new("TextBox")
keyBox.Size = UDim2.new(1, -28, 0, 36)
keyBox.Position = UDim2.new(0, 14, 0, 44)
keyBox.BackgroundColor3 = Color3.fromRGB(36, 36, 46)
keyBox.PlaceholderText = "Escribe la contraseña..."
keyBox.Text = ""
keyBox.ClearTextOnFocus = false
keyBox.TextColor3 = Color3.new(1, 1, 1)
keyBox.TextSize = 14
keyBox.Font = Enum.Font.Gotham
keyBox.Parent = keyFrame
addCorner(keyBox, 8)
addStroke(keyBox, Color3.fromRGB(75, 75, 95), 1)

local submitBtn = Instance.new("TextButton")
submitBtn.Size = UDim2.new(1, -28, 0, 36)
submitBtn.Position = UDim2.new(0, 14, 0, 92)
submitBtn.BackgroundColor3 = Color3.fromRGB(65, 110, 210)
submitBtn.Text = "Entrar"
submitBtn.TextColor3 = Color3.new(1, 1, 1)
submitBtn.TextSize = 14
submitBtn.Font = Enum.Font.GothamBold
submitBtn.Parent = keyFrame
addCorner(submitBtn, 8)

local function unlockHub()
	keyFrame:Destroy()
	mainMenu.Visible = true
end

submitBtn.MouseButton1Click:Connect(function()
	if keyBox.Text == "1123" then
		unlockHub()
	else
		keyBox.Text = ""
		keyBox.PlaceholderText = "Contraseña incorrecta"
	end
end)

keyBox.FocusLost:Connect(function(enterPressed)
	if enterPressed and keyBox.Text == "1123" then
		unlockHub()
	end
end)
