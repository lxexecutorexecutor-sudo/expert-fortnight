-- BloxForge IA + Auto-Sync Plugin para Roblox Studio
-- Guarda este archivo como BloxForgeSync.server.lua en tu carpeta de Plugins de Roblox Studio (Plugins -> Plugins Folder).
-- Activa "Allow HTTP Requests" en Game Settings -> Security.
-- Incluye:
--   1) Ventana nativa de IA dentro de Roblox Studio (escribe lo que quieres y lo construye directo).
--   2) Auto-Sync en segundo plano para construir automaticamente lo que pidas desde la web.

local HttpService = game:GetService("HttpService")
local ChangeHistoryService = game:GetService("ChangeHistoryService")

local LATEST_ENDPOINT = "https://ais-dev-6tgcvzd7zezew4fucls5rq-435526265523.us-west2.run.app/api/studio/latest?session=bf_5CFfzgI0cV"
local GENERATE_ENDPOINT = "https://ais-dev-6tgcvzd7zezew4fucls5rq-435526265523.us-west2.run.app/api/v1/roblox"
local SESSION_ID = "bf_5CFfzgI0cV"
local POLL_INTERVAL = 2

local toolbar = plugin:CreateToolbar("BloxForge AI")
local widgetButton = toolbar:CreateButton(
	"Abrir IA",
	"Abre el asistente de IA de BloxForge dentro de Roblox Studio",
	"rbxassetid://4458901886"
)
local autoSyncButton = toolbar:CreateButton(
	"Auto-Sync",
	"Escucha automaticamente cada cambio generado en la web y lo construye en Studio",
	"rbxassetid://4458901886"
)
local syncNowButton = toolbar:CreateButton(
	"Sincronizar",
	"Descarga y construye manualmente el ultimo proyecto generado",
	"rbxassetid://4458901886"
)

local widgetInfo = DockWidgetPluginGuiInfo.new(
	Enum.InitialDockState.Right,
	true,
	false,
	320,
	380,
	260,
	260
)
local widget = plugin:CreateDockWidgetPluginGui("BloxForgeIAWidget", widgetInfo)
widget.Title = "BloxForge IA"

local root = Instance.new("Frame")
root.Size = UDim2.fromScale(1, 1)
root.BackgroundColor3 = Color3.fromRGB(15, 21, 33)
root.BorderSizePixel = 0
root.Parent = widget

local padding = Instance.new("UIPadding")
padding.PaddingTop = UDim.new(0, 12)
padding.PaddingBottom = UDim.new(0, 12)
padding.PaddingLeft = UDim.new(0, 12)
padding.PaddingRight = UDim.new(0, 12)
padding.Parent = root

local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, 0, 0, 24)
titleLabel.BackgroundTransparency = 1
titleLabel.Text = "Agente IA para Roblox Studio"
titleLabel.TextColor3 = Color3.fromRGB(241, 245, 249)
titleLabel.Font = Enum.Font.GothamBold
titleLabel.TextSize = 15
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Parent = root

local promptBox = Instance.new("TextBox")
promptBox.Position = UDim2.new(0, 0, 0, 34)
promptBox.Size = UDim2.new(1, 0, 0, 130)
promptBox.BackgroundColor3 = Color3.fromRGB(11, 15, 23)
promptBox.BorderColor3 = Color3.fromRGB(30, 41, 59)
promptBox.TextColor3 = Color3.fromRGB(241, 245, 249)
promptBox.PlaceholderColor3 = Color3.fromRGB(100, 116, 139)
promptBox.PlaceholderText = "Ej: Crea una tienda de monedas con leaderstats y boton para comprar velocidad..."
promptBox.Text = ""
promptBox.TextWrapped = true
promptBox.MultiLine = true
promptBox.ClearTextOnFocus = false
promptBox.Font = Enum.Font.Gotham
promptBox.TextSize = 13
promptBox.TextXAlignment = Enum.TextXAlignment.Left
promptBox.TextYAlignment = Enum.TextYAlignment.Top
promptBox.Parent = root

local promptCorner = Instance.new("UICorner")
promptCorner.CornerRadius = UDim.new(0, 8)
promptCorner.Parent = promptBox

local promptPad = Instance.new("UIPadding")
promptPad.PaddingTop = UDim.new(0, 8)
promptPad.PaddingLeft = UDim.new(0, 8)
promptPad.PaddingRight = UDim.new(0, 8)
promptPad.Parent = promptBox

local buildBtn = Instance.new("TextButton")
buildBtn.Position = UDim2.new(0, 0, 0, 174)
buildBtn.Size = UDim2.new(1, 0, 0, 38)
buildBtn.BackgroundColor3 = Color3.fromRGB(37, 99, 235)
buildBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
buildBtn.Font = Enum.Font.GothamBold
buildBtn.TextSize = 14
buildBtn.Text = "Construir con IA"
buildBtn.AutoButtonColor = true
buildBtn.Parent = root

local btnCorner = Instance.new("UICorner")
btnCorner.CornerRadius = UDim.new(0, 8)
btnCorner.Parent = buildBtn

local statusLabel = Instance.new("TextLabel")
statusLabel.Position = UDim2.new(0, 0, 0, 224)
statusLabel.Size = UDim2.new(1, 0, 1, -224)
statusLabel.BackgroundTransparency = 1
statusLabel.Text = "Listo. Escribe lo que necesitas o usa Auto-Sync desde la web."
statusLabel.TextColor3 = Color3.fromRGB(148, 163, 184)
statusLabel.Font = Enum.Font.Gotham
statusLabel.TextSize = 12
statusLabel.TextWrapped = true
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.TextYAlignment = Enum.TextYAlignment.Top
statusLabel.Parent = root

local isAutoSync = true
local lastAppliedVersion = 0
local isFetching = false
local isGenerating = false
local currentProjectData = nil

autoSyncButton:SetActive(isAutoSync)
widgetButton:SetActive(widget.Enabled)

local function toValue(val)
	if type(val) ~= "table" then
		return val
	end
	if val.type == "Vector3" then
		return Vector3.new(val.x or 0, val.y or 0, val.z or 0)
	elseif val.type == "Vector2" then
		return Vector2.new(val.x or 0, val.y or 0)
	elseif val.type == "Color3" then
		return Color3.new(val.r or 1, val.g or 1, val.b or 1)
	elseif val.type == "UDim2" then
		return UDim2.new(val.xs or 0, val.xo or 0, val.ys or 0, val.yo or 0)
	elseif val.type == "Enum" then
		local ok, enumVal = pcall(function()
			local enumName = string.gsub(tostring(val.enumType), "^Enum%.", "")
			return Enum[enumName][val.value]
		end)
		if ok then return enumVal end
	end
	return nil
end

local function getServiceTarget(serviceName)
	if serviceName == "Workspace" then
		return workspace
	elseif serviceName == "StarterPlayerScripts" then
		return game:GetService("StarterPlayer"):WaitForChild("StarterPlayerScripts")
	elseif serviceName == "StarterCharacterScripts" then
		return game:GetService("StarterPlayer"):WaitForChild("StarterCharacterScripts")
	end
	return game:GetService(serviceName)
end

local function buildNode(node, parent, projectId)
	local existing = parent:FindFirstChild(node.name)
	local inst
	if existing and existing.ClassName == node.className and node.className == "Folder" then
		inst = existing
	else
		if existing and existing.ClassName == node.className then
			existing:Destroy()
		end
		inst = Instance.new(node.className)
		inst.Name = node.name
	end

	pcall(function()
		inst:SetAttribute("BloxForgeProjectId", projectId)
	end)

	if type(node.properties) == "table" then
		for k, v in pairs(node.properties) do
			if k ~= "Name" and k ~= "Source" and k ~= "Parent" then
				local converted = toValue(v)
				if converted ~= nil then
					pcall(function()
						inst[k] = converted
					end)
				end
			end
		end
	end

	if type(node.source) == "string" and inst:IsA("LuaSourceContainer") then
		inst.Source = node.source
	end

	inst.Parent = parent

	if type(node.children) == "table" then
		for _, child in ipairs(node.children) do
			buildNode(child, inst, projectId)
		end
	end
end

local function applyProjectToStudio(project)
	currentProjectData = project
	local version = tonumber(project.updatedAt) or os.time() * 1000
	lastAppliedVersion = version
	local projectId = tostring(project.id or "default")

	ChangeHistoryService:SetWaypoint("BloxForge IA Start")
	for _, rootNode in ipairs(project.nodes) do
		local target = getServiceTarget(rootNode.service or "Workspace")
		buildNode(rootNode, target, projectId)
	end
	ChangeHistoryService:SetWaypoint("BloxForge IA End")

	statusLabel.Text = "Construido: " .. tostring(project.title) .. "\n\n" .. tostring(project.summary or "")
	print("[BloxForge IA] Construido en Studio: " .. tostring(project.title))
end

local function syncProject(force)
	if isFetching or isGenerating then return end
	isFetching = true

	local ok, raw = pcall(function()
		return HttpService:GetAsync(LATEST_ENDPOINT)
	end)

	if not ok then
		isFetching = false
		if force then
			statusLabel.Text = "Error de conexion. Activa Allow HTTP Requests en Game Settings -> Security."
		end
		return
	end

	local decodedOk, data = pcall(function()
		return HttpService:JSONDecode(raw)
	end)

	if not decodedOk or not data then
		isFetching = false
		return
	end

	if data.empty or not data.project or not data.project.nodes then
		isFetching = false
		if force then
			statusLabel.Text = "Aun no hay un proyecto publicado en esta sesion."
		end
		return
	end

	local version = tonumber(data.version) or tonumber(data.project.updatedAt) or 0
	if not force and version <= lastAppliedVersion then
		isFetching = false
		return
	end

	applyProjectToStudio(data.project)
	isFetching = false
end

buildBtn.MouseButton1Click:Connect(function()
	local text = promptBox.Text
	if isGenerating or not text or string.gsub(text, "%s+", "") == "" then
		return
	end

	isGenerating = true
	buildBtn.Text = "Construyendo con IA..."
	statusLabel.Text = "Generando scripts Luau e instancias en el servidor..."

	local payload = HttpService:JSONEncode({
		prompt = text,
		currentProject = currentProjectData,
		sessionId = SESSION_ID,
		speed = "fast",
	})

	local ok, raw = pcall(function()
		return HttpService:PostAsync(GENERATE_ENDPOINT, payload, Enum.HttpContentType.ApplicationJson)
	end)

	if not ok then
		statusLabel.Text = "Error al conectar con la IA: " .. tostring(raw)
		buildBtn.Text = "Construir con IA"
		isGenerating = false
		return
	end

	local decodedOk, data = pcall(function()
		return HttpService:JSONDecode(raw)
	end)

	if decodedOk and data and data.project and data.project.nodes then
		applyProjectToStudio(data.project)
		promptBox.Text = ""
	else
		statusLabel.Text = "Error en respuesta: " .. tostring(data and data.error or "Formato invalido")
	end

	buildBtn.Text = "Construir con IA"
	isGenerating = false
end)

widgetButton.Click:Connect(function()
	widget.Enabled = not widget.Enabled
	widgetButton:SetActive(widget.Enabled)
end)

autoSyncButton.Click:Connect(function()
	isAutoSync = not isAutoSync
	autoSyncButton:SetActive(isAutoSync)
	statusLabel.Text = isAutoSync and "Auto-Sync ACTIVADO." or "Auto-Sync PAUSADO."
end)

syncNowButton.Click:Connect(function()
	syncProject(true)
end)

task.spawn(function()
	while true do
		if isAutoSync then
			syncProject(false)
		end
		task.wait(POLL_INTERVAL)
	end
end)
