--!strict
-- OverheadHealthBar.luau (ReplicatedStorage/Modules/OverheadHealthBar)
-- Constructor unificado de barras de vida flotantes (BillboardGui):
--   - Elimina cualquier barra vieja duplicada (EnemyHealthBar / GuardianHealthBar / EnemyOverheadHUD)
--   - Enemigos Normales (MaxDistance = 65): compacto [Nvl X] Nombre + barra roja + estela de daño retardada + HP
--   - Minijefe (Nvl 22) y Jefe (Nvl 25) (MaxDistance = 120): barra grande ornamentada dorada [MINIJEFE · NVL 22] / [JEFE · NVL 25]
--     en fuente Fondamento con contorno negro + barra carmesí con estela blanca de daño y destrucción limpia al morir.

local TweenService = game:GetService("TweenService")

local OverheadHealthBar = {}

export type BarRank = "Normal" | "MiniBoss" | "Boss"

export type BarOptions = {
	Adornee: BasePart,
	Humanoid: Humanoid,
	DisplayName: string,
	Level: number,
	Rank: BarRank,
	StudsOffsetY: number?,
}

local function addTextStroke(lbl: TextLabel, thickness: number)
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(10, 10, 14)
	st.Thickness = thickness
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	st.Parent = lbl
end

function OverheadHealthBar.Attach(model: Model, opts: BarOptions): BillboardGui
	-- Limpiar barras antiguas duplicadas en cualquier parte del modelo
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BillboardGui") and (d.Name == "EnemyHealthBar" or d.Name == "GuardianHealthBar" or d.Name == "EnemyOverheadHUD") then
			d:Destroy()
		end
	end

	local isBossTier = (opts.Rank == "Boss" or opts.Rank == "MiniBoss")
	local bb = Instance.new("BillboardGui")
	bb.Name = "EnemyOverheadHUD"
	bb.AlwaysOnTop = true
	bb.ResetOnSpawn = false
	bb.Active = false
	bb:SetAttribute("EnemyLevel", opts.Level)
	bb:SetAttribute("EnemyRank", opts.Rank)

	if opts.Rank == "Boss" then
		bb.Size = UDim2.new(0, 320, 0, 68)
		bb.StudsOffset = Vector3.new(0, opts.StudsOffsetY or 11.0, 0)
		bb.MaxDistance = 120
	elseif opts.Rank == "MiniBoss" then
		bb.Size = UDim2.new(0, 286, 0, 62)
		bb.StudsOffset = Vector3.new(0, opts.StudsOffsetY or 8.2, 0)
		bb.MaxDistance = 120
	else
		bb.Size = UDim2.new(0, 200, 0, 44)
		bb.StudsOffset = Vector3.new(0, opts.StudsOffsetY or 5.4, 0)
		bb.MaxDistance = 65
	end
	bb.Parent = opts.Adornee

	-- Contenedor raíz
	local root = Instance.new("Frame")
	root.Name = "BarRoot"
	root.Size = UDim2.new(1, 0, 1, 0)
	root.BackgroundTransparency = if isBossTier then 0.14 else 1
	root.BackgroundColor3 = Color3.fromRGB(14, 12, 18)
	root.BorderSizePixel = 0
	root.Parent = bb

	if isBossTier then
		Instance.new("UICorner", root).CornerRadius = UDim.new(0, 8)
		local outerStroke = Instance.new("UIStroke")
		outerStroke.Color = if opts.Rank == "Boss" then Color3.fromRGB(245, 188, 52) else Color3.fromRGB(232, 152, 62)
		outerStroke.Thickness = 2.4
		outerStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		outerStroke.Parent = root

		local rankTag = Instance.new("TextLabel")
		rankTag.Name = "RankTag"
		rankTag.Size = UDim2.new(1, -12, 0, 18)
		rankTag.Position = UDim2.new(0, 6, 0, 3)
		rankTag.BackgroundTransparency = 1
		rankTag.Font = Enum.Font.Fondamento
		rankTag.TextSize = if opts.Rank == "Boss" then 16 else 14
		rankTag.TextColor3 = if opts.Rank == "Boss" then Color3.fromRGB(255, 214, 92) else Color3.fromRGB(255, 148, 122)
		rankTag.Text = if opts.Rank == "Boss"
			then string.format("[JEFE · NVL %d]", opts.Level)
			else string.format("[MINIJEFE · NVL %d]", opts.Level)
		rankTag.Parent = root
		addTextStroke(rankTag, 1.8)

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Name = "NameLabel"
		nameLbl.Size = UDim2.new(1, -12, 0, 16)
		nameLbl.Position = UDim2.new(0, 6, 0, 20)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = Enum.Font.FredokaOne
		nameLbl.TextSize = 13
		nameLbl.TextColor3 = Color3.fromRGB(250, 242, 232)
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl.Text = opts.DisplayName
		nameLbl.Parent = root
		addTextStroke(nameLbl, 1.5)
	else
		-- Fila de encabezado: [Nvl X] (coloreable por cliente según diferencia) + Nombre
		local headerRow = Instance.new("Frame")
		headerRow.Size = UDim2.new(1, 0, 0, 18)
		headerRow.Position = UDim2.new(0, 0, 0, 0)
		headerRow.BackgroundTransparency = 1
		headerRow.Parent = root

		local hLayout = Instance.new("UIListLayout")
		hLayout.FillDirection = Enum.FillDirection.Horizontal
		hLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		hLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		hLayout.Padding = UDim.new(0, 5)
		hLayout.Parent = headerRow

		local lvlBadge = Instance.new("TextLabel")
		lvlBadge.Name = "LevelBadge"
		lvlBadge.LayoutOrder = 1
		lvlBadge.AutomaticSize = Enum.AutomaticSize.X
		lvlBadge.Size = UDim2.new(0, 0, 1, 0)
		lvlBadge.BackgroundTransparency = 1
		lvlBadge.Font = Enum.Font.FredokaOne
		lvlBadge.TextSize = 13
		lvlBadge.TextColor3 = Color3.fromRGB(253, 224, 71)
		lvlBadge.Text = string.format("[Nvl %d]", opts.Level)
		lvlBadge.Parent = headerRow
		addTextStroke(lvlBadge, 1.5)

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Name = "NameLabel"
		nameLbl.LayoutOrder = 2
		nameLbl.AutomaticSize = Enum.AutomaticSize.X
		nameLbl.Size = UDim2.new(0, 0, 1, 0)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = Enum.Font.FredokaOne
		nameLbl.TextSize = 13
		nameLbl.TextColor3 = Color3.fromRGB(246, 240, 234)
		nameLbl.Text = opts.DisplayName
		nameLbl.Parent = headerRow
		addTextStroke(nameLbl, 1.5)
	end

	-- Pista de la barra de vida + estela retardada + relleno carmesí + número de HP
	local track = Instance.new("Frame")
	track.Name = "HPTrack"
	track.Size = if isBossTier then UDim2.new(1, -16, 0, 18) else UDim2.new(1, -10, 0, 15)
	track.Position = if isBossTier then UDim2.new(0, 8, 1, -24) else UDim2.new(0, 5, 0, 22)
	track.BackgroundColor3 = Color3.fromRGB(22, 16, 20)
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.Parent = root
	Instance.new("UICorner", track).CornerRadius = UDim.new(0, 5)

	local tStroke = Instance.new("UIStroke")
	tStroke.Color = Color3.fromRGB(10, 10, 14)
	tStroke.Thickness = 1.6
	tStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	tStroke.Parent = track

	local trail = Instance.new("Frame")
	trail.Name = "DamageTrail"
	trail.Size = UDim2.new(1, 0, 1, 0)
	trail.BackgroundColor3 = if isBossTier then Color3.fromRGB(255, 250, 240) else Color3.fromRGB(248, 225, 175)
	trail.BorderSizePixel = 0
	trail.ZIndex = 2
	trail.Parent = track
	Instance.new("UICorner", trail).CornerRadius = UDim.new(0, 4)

	local fill = Instance.new("Frame")
	fill.Name = "HPFill"
	fill.Size = UDim2.new(1, 0, 1, 0)
	fill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	fill.BorderSizePixel = 0
	fill.ZIndex = 3
	fill.Parent = track
	Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 4)

	local fGrad = Instance.new("UIGradient")
	fGrad.Color = if isBossTier
		then ColorSequence.new(Color3.fromRGB(225, 32, 48), Color3.fromRGB(128, 12, 24))
		else ColorSequence.new(Color3.fromRGB(232, 52, 58), Color3.fromRGB(152, 22, 30))
	fGrad.Rotation = 90
	fGrad.Parent = fill

	local hpNum = Instance.new("TextLabel")
	hpNum.Name = "HPText"
	hpNum.Size = UDim2.new(1, -6, 1, 0)
	hpNum.Position = UDim2.new(0, 3, 0, 0)
	hpNum.BackgroundTransparency = 1
	hpNum.Font = Enum.Font.FredokaOne
	hpNum.TextSize = if isBossTier then 12 else 10
	hpNum.TextColor3 = Color3.fromRGB(255, 252, 246)
	hpNum.Text = string.format("%d / %d", math.floor(opts.Humanoid.Health), math.floor(opts.Humanoid.MaxHealth))
	hpNum.ZIndex = 4
	hpNum.Parent = track
	addTextStroke(hpNum, 1.3)

	-- Actualización suave en tiempo real + estela blanca/crema retardada + limpieza al morir
	local lastRatio = 1.0
	local fillTween: Tween? = nil
	local trailTween: Tween? = nil

	local function refreshHP()
		if not bb.Parent then return end
		local maxHP = math.max(1, opts.Humanoid.MaxHealth)
		local curHP = math.max(0, opts.Humanoid.Health)
		local ratio = math.clamp(curHP / maxHP, 0, 1)
		hpNum.Text = string.format("%d / %d", math.floor(curHP + 0.5), math.floor(maxHP + 0.5))

		if fillTween then fillTween:Cancel() end
		fillTween = TweenService:Create(fill, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = UDim2.new(ratio, 0, 1, 0),
		})
		fillTween:Play()

		if ratio < lastRatio then
			if trailTween then trailTween:Cancel() end
			trailTween = TweenService:Create(trail, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = UDim2.new(ratio, 0, 1, 0),
			})
			trailTween:Play()
		else
			if trailTween then trailTween:Cancel() end
			trail.Size = UDim2.new(ratio, 0, 1, 0)
		end
		lastRatio = ratio
	end

	opts.Humanoid.HealthChanged:Connect(refreshHP)
	opts.Humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(refreshHP)
	opts.Humanoid.Died:Connect(function()
		if bb.Parent then
			task.delay(0.25, function()
				if bb.Parent then
					bb:Destroy()
				end
			end)
		end
	end)

	refreshHP()
	return bb
end

return OverheadHealthBar
