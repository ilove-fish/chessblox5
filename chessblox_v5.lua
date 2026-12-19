-- Kay was here Lol

pcall(function()
	game:GetService("StarterGui"):SetCore("SendNotification", {
		Title = "FishHelper",
		Text = "Originally created by Ginour and extended by FishNamedKay",
		Duration = 8,
	})
end)
print("FishHelper - Originally created by Ginour and extended by FishNamedKay")

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local ENV = (getgenv and getgenv()) or _G

local CFG = {
	QUICK = 0.15,
	ROUNDS = { { 99, 0.015 }, { 8, 0.1 }, { 3, 0.6 } },
	DEPTH = 14,
	NEAR = 60,
	GREAT_GAP = 150,
	BRILLIANT_GAP = 30,
	WINNING = 400,
	LOSING = -150,
	SAC = 2,
	PONDER = true,
	PIECE_SCORES = true, -- matiin ke false kalau kerasa berat/lag
}

local VAL = { [0] = 0, 1, 3, 3, 5, 9, 0 }
local PROMO, NONE = { 5, 4, 3, 2 }, { false }
local PROMO_LETTER = { [4] = "R", [3] = "B", [2] = "N" }
local STALE = {}

-- warna per rating move (dipakai untuk arrow suggestion DAN arrow akurasi move yang baru dimainkan)
local COLORS = {
	brilliant  = { Color3.fromRGB(10, 189, 227), "!!" },  -- biru terang
	great      = { Color3.fromRGB(92, 139, 176), "!" },
	best       = { Color3.fromRGB(150, 188, 75), "1" },
	good       = { Color3.fromRGB(235, 205, 80), "2" },   -- kuning
	inaccuracy = { Color3.fromRGB(240, 170, 60), "?!" },  -- kuning ke oren
	mistake    = { Color3.fromRGB(230, 120, 40), "?" },   -- oren
	blunder    = { Color3.fromRGB(140, 20, 20), "??" },  -- merah darah
}

local KIND_NAME = {
	brilliant = "Brilliant", great = "Great", best = "Best", good = "Good",
	inaccuracy = "Inaccuracy", mistake = "Mistake", blunder = "Blunder",
}

if ENV.__FishHelperStop then pcall(ENV.__FishHelperStop) end

local lp = Players.LocalPlayer
local alive, layer, folder, ui = true, nil, nil, nil

ENV.__FishHelperStop = function()
	alive = false
	if layer then layer:Destroy() end
	if folder then folder:Destroy() end
	if ui and ui.gui then ui.gui:Destroy() end
end

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	o.Parent = parent
	return o
end

------------------------------------------------------------
-- EVAL BAR + ACCURACY
------------------------------------------------------------
local stats = { [1] = { sum = 0, n = 0 }, [-1] = { sum = 0, n = 0 } }
local pending, curId, myColor = nil, nil, nil
local lastMoveMark -- arrow akurasi untuk move terakhir yang DIMAINKAN: {f,t,kind,id,ply}
local pieceScores, pieceScoresKey = {}, nil -- squareIndex -> 0..100 (dihitung di main loop)

local function winPct(cp)
	cp = math.clamp(cp, -1000, 1000)
	return 50 + 50 * (2 / (1 + math.exp(-0.00368208 * cp)) - 1)
end

local function accOf(before, after)
	local d = math.max(0, winPct(before) - winPct(after))
	return math.clamp(103.1668 * math.exp(-0.04354 * d) - 3.1669, 0, 100), d
end

local function rate(d)
	if d < 2 then return "Best", COLORS.best[1] end
	if d < 5 then return "Good", COLORS.good[1] end
	if d < 10 then return "Inaccuracy", COLORS.inaccuracy[1] end
	if d < 20 then return "Mistake", COLORS.mistake[1] end
	return "Blunder", COLORS.blunder[1]
end

local function kindFromD(d)
	if d < 2 then return "best" end
	if d < 5 then return "good" end
	if d < 10 then return "inaccuracy" end
	if d < 20 then return "mistake" end
	return "blunder"
end

local function matchSuggestion(suggestions, from, to)
	for _, sug in ipairs(suggestions or {}) do
		if sug.f == from and sug.t == to then return sug.kind end
	end
end

local function fmtEval(w)
	if w > 29800 then return "M" .. math.ceil((30001 - w) / 2) end
	if w < -29800 then return "-M" .. math.ceil((30001 + w) / 2) end
	return string.format("%+.1f", w / 100)
end

local function buildUI()
	if ui and ui.gui.Parent then return ui end
	local g = make("ScreenGui", { Name = "FishHelperUI", ResetOnSpawn = false, DisplayOrder = 50 }, nil)
	local ok = pcall(function() g.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
	if not ok or not g.Parent then g.Parent = lp:WaitForChild("PlayerGui") end

	local panel = make("Frame", {
		Size = UDim2.fromOffset(140, 240),
		Position = UDim2.new(0, 8, 0.35, 0),
		BackgroundColor3 = Color3.fromRGB(25, 25, 30),
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
	}, g)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, panel)

	local bar = make("Frame", {
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.fromOffset(22, 224),
		BackgroundColor3 = Color3.fromRGB(35, 35, 35),
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, panel)
	make("UICorner", { CornerRadius = UDim.new(0, 4) }, bar)
	local fill = make("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0.5),
		BackgroundColor3 = Color3.fromRGB(240, 240, 240),
		BorderSizePixel = 0,
	}, bar)

	local function label(y, h, size, text)
		return make("TextLabel", {
			Position = UDim2.fromOffset(38, y),
			Size = UDim2.fromOffset(98, h),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold,
			TextSize = size,
			TextColor3 = Color3.new(1, 1, 1),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			TextWrapped = true,
			Text = text,
		}, panel)
	end

	local evalText = label(8, 30, 22, "0.0")
	evalText.Size = UDim2.fromOffset(70, 30)
	local wAcc = label(48, 40, 13, "White\n--")
	local bAcc = label(94, 40, 13, "Black\n--")
	local lastLbl = label(142, 40, 13, "Last: --")

	local btn = make("TextButton", {
		Position = UDim2.fromOffset(114, 6),
		Size = UDim2.fromOffset(20, 20),
		BackgroundColor3 = Color3.fromRGB(60, 60, 68),
		BorderSizePixel = 0,
		Font = Enum.Font.GothamBold,
		TextSize = 16,
		TextColor3 = Color3.new(1, 1, 1),
		Text = "-",
	}, panel)
	make("UICorner", { CornerRadius = UDim.new(0, 4) }, btn)

	local minimized = false
	btn.Activated:Connect(function()
		minimized = not minimized
		bar.Visible = not minimized
		wAcc.Visible = not minimized
		bAcc.Visible = not minimized
		lastLbl.Visible = not minimized
		if minimized then
			panel.Size = UDim2.fromOffset(100, 32)
			evalText.Position = UDim2.fromOffset(8, 2)
			evalText.Size = UDim2.fromOffset(64, 28)
			btn.Position = UDim2.fromOffset(74, 6)
			btn.Text = "+"
		else
			panel.Size = UDim2.fromOffset(140, 240)
			evalText.Position = UDim2.fromOffset(38, 8)
			evalText.Size = UDim2.fromOffset(70, 30)
			btn.Position = UDim2.fromOffset(114, 6)
			btn.Text = "-"
		end
	end)

	ui = {
		gui = g,
		fill = fill,
		evalText = evalText,
		wAcc = wAcc,
		bAcc = bAcc,
		lastLbl = lastLbl,
	}
	return ui
end

local function setEval(score, turn, color)
	if not alive then return end
	local u = buildUI()
	local w = score * turn
	local share = 1 / (1 + math.exp(-0.00368208 * math.clamp(w, -1500, 1500)))
	local flip = color == -1
	u.fill.AnchorPoint = flip and Vector2.new(0, 0) or Vector2.new(0, 1)
	u.fill.Position = flip and UDim2.fromScale(0, 0) or UDim2.fromScale(0, 1)
	TweenService:Create(u.fill, TweenInfo.new(0.25), { Size = UDim2.fromScale(1, share) }):Play()
	u.evalText.Text = fmtEval(w)
end

local function refreshAcc()
	local u = buildUI()
	for color, lab in pairs({ [1] = u.wAcc, [-1] = u.bAcc }) do
		local st = stats[color]
		local name = color == 1 and "White" or "Black"
		if myColor == color then name = name .. " (you)" end
		lab.Text = name .. "\n" .. (st.n > 0 and string.format("%.1f%%", st.sum / st.n) or "--")
	end
end

local function resetStats()
	stats[1].sum, stats[1].n, stats[-1].sum, stats[-1].n = 0, 0, 0, 0
	pending = nil
	lastMoveMark = nil
	pieceScores, pieceScoresKey = {}, nil
	if ui and ui.gui.Parent then
		ui.lastLbl.Text = "Last: --"
		ui.lastLbl.TextColor3 = Color3.new(1, 1, 1)
	end
	refreshAcc()
end

local function record(turn, kind, d)
	local acc = math.clamp(103.1668 * math.exp(-0.04354 * d) - 3.1669, 0, 100)
	stats[turn].sum = stats[turn].sum + acc
	stats[turn].n = stats[turn].n + 1
	local u = buildUI()
	u.lastLbl.Text = "Last (" .. (turn == 1 and "W" or "B") .. "): " .. KIND_NAME[kind] .. " " .. COLORS[kind][2]
	u.lastLbl.TextColor3 = COLORS[kind][1]
	refreshAcc()
end

-- top = eval terbaik di posisi SEKARANG (s), suggestions = daftar move terbaik (kind: best/great/brilliant)
-- untuk posisi SEKARANG (dipakai nanti buat ngecek move yang BENERAN dimainkan dari posisi ini)
local function track(s, ply, top, suggestions)
	if not top then
		pending = nil
		return
	end
	if pending and pending.id == s.id and pending.ply == ply - 1 then
		local before, after = pending.score, -top
		local d = math.max(0, winPct(before) - winPct(after))
		local kind = s.last and matchSuggestion(pending.suggestions, s.last.from, s.last.to)
		kind = kind or kindFromD(d)
		record(pending.turn, kind, d)
		if s.last then
			lastMoveMark = { f = s.last.from, t = s.last.to, kind = kind, id = s.id, ply = ply, played = true }
		end
	end
	pending = { id = s.id, ply = ply, turn = s.turn, score = top, suggestions = suggestions }
end

------------------------------------------------------------
-- BOARD ARROWS + PIN LOCKS + PIECE ACCURACY
------------------------------------------------------------
local function labelOf(a)
	if a.mate then return "M" .. a.mate end
	return COLORS[a.kind][2] .. (PROMO_LETTER[a.p] and ("=" .. PROMO_LETTER[a.p]) or "")
end

-- label lengkap buat arrow move yang BARU DIMAINKAN (bukan suggestion), misal "Mistake", "Brilliant"
local function fullLabelOf(a)
	if a.mate then return "Mate in " .. a.mate end
	return KIND_NAME[a.kind] or labelOf(a)
end

local function getLayer()
	if layer and layer.Parent then return layer end
	local b = lp.PlayerGui:FindFirstChild("Board2D")
	local sq = b and b:FindFirstChild("Squares", true)
	if not sq then return end
	layer = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 9 }, sq)
	return layer
end

local function point(i, flip)
	local x, y = (i - 1) % 8, (i - 1) // 8
	if flip then x = 7 - x else y = 7 - y end
	return Vector2.new((x + 0.5) / 8, (y + 0.5) / 8)
end

local function colorForScore(v)
	if v >= 66 then return Color3.fromRGB(90, 180, 90) end
	if v >= 33 then return Color3.fromRGB(230, 200, 60) end
	return Color3.fromRGB(210, 70, 60)
end

-- gembok hitam 2D, ditaro di tengah-kanan kotak
local function drawLocks2D(l, pins, flip)
	for idx in pairs(pins or {}) do
		local c = point(idx, flip)
		local holder = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(c.X + 0.3 / 8, c.Y),
			Size = UDim2.fromScale(0.045, 0.045),
			BackgroundTransparency = 1,
			ZIndex = 11,
		}, l)
		local shackle = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.55),
			Size = UDim2.fromScale(0.62, 0.55),
			BackgroundTransparency = 1,
			ZIndex = 11,
		}, holder)
		make("UICorner", { CornerRadius = UDim.new(1, 0) }, shackle)
		make("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 2.2, Transparency = 0 }, shackle)
		local body = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.95, 0.55),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
			ZIndex = 12,
		}, holder)
		make("UICorner", { CornerRadius = UDim.new(0, 2) }, body)
	end
end

-- angka akurasi posisi tiap piece (2D), ditaro bawah-kiri kotak
local function drawScores2D(l, scores, flip)
	for idx, v in pairs(scores or {}) do
		local c = point(idx, flip)
		make("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(c.X - 0.3 / 8, c.Y + 0.33 / 8),
			Size = UDim2.fromScale(0.055, 0.035),
			BackgroundColor3 = colorForScore(v),
			BackgroundTransparency = 0.1,
			BorderSizePixel = 0,
			Font = Enum.Font.GothamBold,
			TextScaled = true,
			Text = math.floor(v + 0.5) .. "%",
			TextColor3 = Color3.new(0, 0, 0),
			ZIndex = 11,
		}, l)
	end
end

local function draw2(list, flip, pins, scores)
	local l = getLayer()
	if not l then return end
	l:ClearAllChildren()
	for _, a in ipairs(list or {}) do
		local c = COLORS[a.kind]
		local p0, p1 = point(a.f, flip), point(a.t, flip)
		local d = p1 - p0
		local body = math.max(0, d.Magnitude - 0.045)
		local mid = p0 + d.Unit * (body / 2)
		local tip = p0 + d.Unit * (d.Magnitude - 0.025)
		local rot = math.deg(math.atan2(d.Y, d.X))
		local shaft = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(mid.X, mid.Y),
			Size = UDim2.new(body, 0, 0.024, 0),
			Rotation = rot,
			BackgroundColor3 = c[1],
			BackgroundTransparency = 0.25,
			BorderSizePixel = 0,
			ZIndex = 9,
		}, l)
		make("UICorner", { CornerRadius = UDim.new(1, 0) }, shaft)
		make("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(tip.X, tip.Y),
			Size = UDim2.fromScale(0.075, 0.075),
			Rotation = rot + 90,
			BackgroundTransparency = 1,
			TextScaled = true,
			Text = utf8.char(9650),
			TextColor3 = c[1],
			TextTransparency = 0.25,
			ZIndex = 9,
		}, l)
		if a.played then
			local text = fullLabelOf(a)
			local w = math.clamp(#text * 0.013 + 0.03, 0.1, 0.24)
			local badge = make("TextLabel", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(p1.X + 0.07, p1.Y - 0.06),
				Size = UDim2.fromScale(w, 0.045),
				BackgroundColor3 = c[1],
				BorderSizePixel = 0,
				TextScaled = true,
				Font = Enum.Font.GothamBold,
				Text = text,
				TextColor3 = Color3.new(1, 1, 1),
				ZIndex = 10,
			}, l)
			make("UICorner", { CornerRadius = UDim.new(0, 6) }, badge)
		else
			local badge = make("TextLabel", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(p1.X + 0.05, p1.Y - 0.05),
				Size = UDim2.fromScale(0.07, 0.07),
				BackgroundColor3 = c[1],
				BorderSizePixel = 0,
				TextScaled = true,
				Font = Enum.Font.GothamBold,
				Text = labelOf(a),
				TextColor3 = Color3.new(1, 1, 1),
				ZIndex = 10,
			}, l)
			make("UICorner", { CornerRadius = UDim.new(1, 0) }, badge)

			if a.delta then
				local sign = a.delta >= 0 and "+" or ""
				local deltaBadge = make("TextLabel", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(p1.X + 0.05, p1.Y + 0.05),
					Size = UDim2.fromScale(0.075, 0.04),
					BackgroundColor3 = a.delta >= 0 and Color3.fromRGB(70, 160, 70) or Color3.fromRGB(170, 60, 60),
					BorderSizePixel = 0,
					TextScaled = true,
					Font = Enum.Font.GothamBold,
					Text = sign .. math.floor(a.delta + 0.5) .. "%",
					TextColor3 = Color3.new(1, 1, 1),
					ZIndex = 10,
				}, l)
				make("UICorner", { CornerRadius = UDim.new(0, 5) }, deltaBadge)
			end
		end
	end
	drawLocks2D(l, pins, flip)
	drawScores2D(l, scores, flip)
end

local function tableInfo(id)
	local root = workspace:FindFirstChild("ChessTables")
	if not root then return end
	for _, m in ipairs(root:GetChildren()) do
		if m:GetAttribute("TableId") == id then
			local board = m:FindFirstChild("Board")
			if not board then return end
			local surface = board.Size.Y / 2 + 0.02
			local sqs = m:FindFirstChild("Squares")
			local p = sqs and sqs:FindFirstChildWhichIsA("BasePart")
			if p then surface = board.CFrame:PointToObjectSpace(p.Position + p.CFrame.UpVector * p.Size.Y / 2).Y + 0.002 end
			return board, m:GetAttribute("SquareSize") or 0.375, surface
		end
	end
end

local function draw3(list, s, pins, scores)
	local hasPins = pins and next(pins)
	local hasScores = scores and next(scores)
	if not (folder and folder.Parent) then
		if not list and not hasPins and not hasScores then return end
		folder = make("Folder", { Name = "FishHelper" }, workspace)
	end
	folder:ClearAllChildren()
	if not s then return end
	local board, sq, surface = tableInfo(s.id)
	if not board then return end
	local up = board.CFrame.UpVector
	local right = board.CFrame.RightVector
	local fwd = board.CFrame.LookVector
	local function at(i)
		return (board.CFrame * CFrame.new(((i - 1) % 8 + 1 - 4.5) * sq, surface, -((i - 1) // 8 + 1 - 4.5) * sq)).Position + up * 0.02
	end
	for _, a in ipairs(list or {}) do
		local c = COLORS[a.kind]
		local p0, p1 = at(a.f), at(a.t)
		local dir = (p1 - p0).Unit
		local side = dir:Cross(up).Unit
		local hl, hw = sq * 0.42, sq * 0.5
		local body = math.max(0.01, (p1 - p0).Magnitude - hl - sq * 0.12)
		local start = p0 + dir * (sq * 0.12)
		local model = make("Model", {}, folder)
		make("Highlight", {
			FillColor = c[1],
			FillTransparency = 0.15,
			OutlineTransparency = 1,
			DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
			Adornee = model,
		}, model)
		local function part(class, size, cf)
			return make(class, {
				Anchored = true,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				CastShadow = false,
				Material = Enum.Material.SmoothPlastic,
				Color = c[1],
				Size = size,
				CFrame = cf,
			}, model)
		end
		local shaft = part("Part", Vector3.new(sq * 0.17, 0.008, body), CFrame.lookAt(start + dir * (body / 2), start + dir * body, up))
		local headC = start + dir * body + dir * (hl / 2)
		part("WedgePart", Vector3.new(0.008, hw / 2, hl), CFrame.fromMatrix(headC - side * (hw / 4), up, -side, -dir))
		part("WedgePart", Vector3.new(0.008, hw / 2, hl), CFrame.fromMatrix(headC + side * (hw / 4), -up, side, -dir))
		local labelText = a.played and fullLabelOf(a) or labelOf(a)
		local tag = make("BillboardGui", {
			Size = a.played and UDim2.fromOffset(math.clamp(#labelText * 7 + 10, 60, 130), 26) or UDim2.fromOffset(30, 26),
			AlwaysOnTop = true,
			Adornee = shaft,
			StudsOffsetWorldSpace = Vector3.new(0, 0.3, 0),
		}, shaft)
		local text = make("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = c[1],
			TextColor3 = Color3.new(1, 1, 1),
			Font = Enum.Font.GothamBold,
			TextSize = 15,
			Text = labelText,
		}, tag)
		make("UICorner", { CornerRadius = UDim.new(a.played and 0 or 1, a.played and 6 or 0) }, text)

		if (not a.played) and a.delta then
			local sign = a.delta >= 0 and "+" or ""
			local deltaTag = make("BillboardGui", {
				Size = UDim2.fromOffset(34, 20),
				AlwaysOnTop = true,
				Adornee = shaft,
				StudsOffsetWorldSpace = Vector3.new(0, -0.3, 0),
			}, shaft)
			local deltaLbl = make("TextLabel", {
				Size = UDim2.fromScale(1, 1),
				BackgroundColor3 = a.delta >= 0 and Color3.fromRGB(70, 160, 70) or Color3.fromRGB(170, 60, 60),
				TextColor3 = Color3.new(1, 1, 1),
				Font = Enum.Font.GothamBold,
				TextSize = 13,
				Text = sign .. math.floor(a.delta + 0.5) .. "%",
			}, deltaTag)
			make("UICorner", { CornerRadius = UDim.new(0, 4) }, deltaLbl)
		end
	end

	-- gembok hitam 3D, ditaro di tengah-kanan kotak
	for idx in pairs(pins or {}) do
		local pos = at(idx) + right * (sq * 0.3)
		local anchor = make("Part", {
			Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
			Transparency = 1, Size = Vector3.new(0.05, 0.05, 0.05), CFrame = CFrame.new(pos),
		}, folder)
		local bb = make("BillboardGui", {
			Size = UDim2.fromOffset(22, 22), AlwaysOnTop = true, Adornee = anchor,
		}, anchor)
		local holder = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, bb)
		local shackle = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.55),
			Size = UDim2.fromScale(0.62, 0.55),
			BackgroundTransparency = 1,
		}, holder)
		make("UICorner", { CornerRadius = UDim.new(1, 0) }, shackle)
		make("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 2.2, Transparency = 0 }, shackle)
		local body = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.95, 0.55),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
		}, holder)
		make("UICorner", { CornerRadius = UDim.new(0, 2) }, body)
	end

	-- angka akurasi posisi tiap piece (3D)
	for idx, v in pairs(scores or {}) do
		local pos = at(idx) - right * (sq * 0.3) + fwd * (sq * 0.3)
		local anchor = make("Part", {
			Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
			Transparency = 1, Size = Vector3.new(0.05, 0.05, 0.05), CFrame = CFrame.new(pos),
		}, folder)
		local bb = make("BillboardGui", {
			Size = UDim2.fromOffset(26, 16), AlwaysOnTop = true, Adornee = anchor,
		}, anchor)
		local lbl = make("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = colorForScore(v),
			BackgroundTransparency = 0.1,
			BorderSizePixel = 0,
			Font = Enum.Font.GothamBold,
			TextScaled = true,
			Text = math.floor(v + 0.5) .. "%",
			TextColor3 = Color3.new(0, 0, 0),
		}, bb)
		make("UICorner", { CornerRadius = UDim.new(0, 3) }, lbl)
	end
end

-- deteksi pin: piece (bukan king) yang kalau digerakin bakal nge-expose king-nya sendiri ke skak
local pinsCache = {}
local function computePins(board)
	local pinned = {}
	for _, color in ipairs({ 1, -1 }) do
		local k
		for i = 1, 64 do
			if board[i] == 6 * color then k = i break end
		end
		if k then
			local kx, ky = (k - 1) % 8, (k - 1) // 8
			local function scan(dirs, sliderTypes)
				for _, d in ipairs(dirs) do
					local x, y = kx + d[1], ky + d[2]
					local firstIdx, firstPiece
					while x >= 0 and x <= 7 and y >= 0 and y <= 7 do
						local idx = y * 8 + x + 1
						local p = board[idx] or 0
						if p ~= 0 then
							if not firstIdx then
								firstIdx, firstPiece = idx, p
							else
								local absP = math.abs(p)
								if p * color < 0 and sliderTypes[absP] and firstPiece * color > 0 then
									pinned[firstIdx] = true
								end
								break
							end
						end
						x, y = x + d[1], y + d[2]
					end
				end
			end
			scan({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }, { [4] = true, [5] = true }) -- rook/queen
			scan({ { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }, { [3] = true, [5] = true }) -- bishop/queen
		end
	end
	return pinned
end

local function getPins(s)
	local ply = s.ply or 0
	if pinsCache.id == s.id and pinsCache.ply == ply then return pinsCache.pins end
	local pins = computePins(s.board)
	pinsCache = { id = s.id, ply = ply, pins = pins }
	return pins
end

local function draw(list, s)
	if not alive then return end
	local combined = list
	if lastMoveMark and s and lastMoveMark.id == s.id then
		combined = { lastMoveMark }
		for _, a in ipairs(list or {}) do combined[#combined + 1] = a end
	end
	local pins = s and s.board and getPins(s) or nil
	local scores
	if CFG.PIECE_SCORES and s then
		local key = s.id .. ":" .. (s.ply or 0)
		if pieceScoresKey == key then scores = pieceScores end
	end
	local b = lp.PlayerGui:FindFirstChild("Board2D")
	local two = b and b.Enabled
	draw2(two and combined or nil, s and s.color == -1, pins, scores)
	draw3(not two and combined or nil, s, pins, scores)
end

------------------------------------------------------------
-- ENGINE HELPERS
------------------------------------------------------------
local function findModule(name)
	for _, root in ipairs({ RS, game }) do
		for _, d in ipairs(root:GetDescendants()) do
			if d.Name == name and d:IsA("ModuleScript") then return d end
		end
	end
end

local function inferCastle(b)
	local c = 0
	if b[5] == 6 then
		if b[8] == 4 then c = c + 1 end
		if b[1] == 4 then c = c + 2 end
	end
	if b[61] == -6 then
		if b[64] == -4 then c = c + 4 end
		if b[57] == -4 then c = c + 8 end
	end
	return c
end

local function inferEP(s)
	local l = s.last
	if l and l.from and l.to and math.abs(l.to - l.from) == 16 and math.abs(s.board[l.to] or 0) == 1 then
		return (l.from + l.to) // 2
	end
end

local function after(b, f, t, promo)
	local n = table.clone(b)
	local p = n[f]
	local sign = p > 0 and 1 or -1
	local kind = math.abs(p)
	if kind == 6 and math.abs(t - f) == 2 then
		local rf, rt = t > f and f + 3 or f - 4, t > f and f + 1 or f - 1
		n[rt], n[rf] = n[rf], 0
	elseif kind == 1 and (t - f) % 8 ~= 0 and (n[t] or 0) == 0 then
		n[t - 8 * sign] = 0
	end
	n[t], n[f] = p, 0
	if kind == 1 and (t > 56 or t < 9) then n[t] = (promo or 5) * sign end
	return n
end

local function sameBoard(a, b)
	for i = 1, 64 do
		if (a[i] or 0) ~= (b[i] or 0) then return false end
	end
	return true
end

------------------------------------------------------------
-- MAIN
------------------------------------------------------------
task.spawn(function()
	buildUI()
	refreshAcc()

	local mod = findModule("ReviewEngine")
	if not mod then return warn("FishHelper: ReviewEngine not found") end
	local ok, RE = pcall(require, mod)
	if not ok then return warn("FishHelper: ReviewEngine failed to load") end
	local bm = findModule("OpeningBook")
	local okb, book = pcall(function() return bm and require(bm) end)
	if not okb then book = nil end
	local api = lp:WaitForChild("PlayerGui"):WaitForChild("Board2DApi", 60)
	if not api then return warn("FishHelper: Board2DApi not found") end

	local cur, nps = nil, 30000
	local lastYield = os.clock()
	local function slice()
		if os.clock() - lastYield > 0.03 then
			task.wait()
			lastYield = os.clock()
			local c = api:Invoke("state")
			if not (c and c.id == cur.id and (c.ply or 0) == (cur.ply or 0)) then error(STALE) end
		end
	end

	local function show(list)
		local c = api:Invoke("state")
		if c and c.id == cur.id and (c.ply or 0) == (cur.ply or 0) then draw(list, cur) end
	end

	local function legal(from, to)
		local list = api:Invoke("targets", from)
		if type(list) == "table" then
			for _, sq in ipairs(list) do
				if sq == to then return true end
			end
		end
		return false
	end

	local function think(sec)
		local t0 = os.clock()
		local raw, sc, _, nodes = RE.search(math.max(300, sec * nps / 2), CFG.DEPTH, nil, slice)
		local dt = os.clock() - t0
		if dt > 0.05 and nodes and nodes > 0 then nps = nps * 0.6 + nodes / dt * 0.4 end
		return raw, sc
	end

	local function score(m, sec)
		RE.play(m)
		local _, sc = think(sec)
		RE.takeBack(m)
		return -sc
	end

	local function sacrifice(s, c)
		local pv = VAL[math.abs(s.board[c.f])]
		if pv < 3 then return false end
		local gain = VAL[math.abs(s.board[c.t] or 0)]
		local loss = 0
		RE.play(c.m)
		for o = 1, 64 do
			if (s.board[o] or 0) * s.turn < 0 then
				local r = RE.find(o, c.t)
				if r then
					RE.play(r)
					local back = 0
					for q = 1, 64 do
						if (s.board[q] or 0) * s.turn > 0 and RE.find(q, c.t) then
							back = VAL[math.abs(s.board[o])]
							break
						end
					end
					RE.takeBack(r)
					loss = math.max(loss, pv - back)
				end
			end
		end
		RE.takeBack(c.m)
		return loss - gain >= CFG.SAC
	end

	-- akurasi posisi tiap piece: mobilitas (dibanding mobilitas khas tipe itu) dikurangi penalti kalau "nggantung"
	local TYPICAL_MOBILITY = { 4, 8, 13, 14, 27, 8 } -- pawn,knight,bishop,rook,queen,king

	local function computePieceScores(s)
		local moves, attackMap = {}, {}
		for _, color in ipairs({ 1, -1 }) do
			local okSet = pcall(RE.setBoard, s.board, color, inferCastle(s.board), inferEP(s))
			if okSet then
				for from = 1, 64 do
					local pc = s.board[from] or 0
					if pc * color > 0 then
						local absPc = math.abs(pc)
						local dests = {}
						for to = 1, 64 do
							local found = false
							if absPc == 1 and (to > 56 or to < 9) then
								for _, p in ipairs(PROMO) do
									if RE.find(from, to, p) then found = true break end
								end
							else
								found = RE.find(from, to, false) and true or false
							end
							if found then
								dests[#dests + 1] = to
								attackMap[to] = attackMap[to] or {}
								table.insert(attackMap[to], { color = color, value = VAL[absPc] })
							end
						end
						moves[from] = dests
					end
				end
			end
		end
		-- balikin engine ke posisi sebenarnya biar ga ganggu analyse/ponder setelahnya
		pcall(RE.setBoard, s.board, s.turn, inferCastle(s.board), inferEP(s))

		local result = {}
		for from, dests in pairs(moves) do
			local pc = s.board[from]
			local color = pc > 0 and 1 or -1
			local absPc = math.abs(pc)
			local mobility = math.clamp(#dests / (TYPICAL_MOBILITY[absPc] or 8), 0, 1) * 100

			local penalty, minEnemy, attackers, defenders = 0, math.huge, 0, 0
			for _, e in ipairs(attackMap[from] or {}) do
				if e.color ~= color then
					attackers = attackers + 1
					minEnemy = math.min(minEnemy, e.value)
				else
					defenders = defenders + 1
				end
			end
			if attackers > 0 then
				if defenders == 0 then
					penalty = 70
				elseif minEnemy < VAL[absPc] then
					penalty = 50
				elseif attackers > defenders then
					penalty = 25
				end
			end

			result[from] = math.clamp(mobility - penalty, 0, 100)
		end
		return result
	end

	-- aktivitas satu piece di satu board (board/turn boleh hipotetis).
	-- WAJIB panggil RE.setBoard(board, turn, ...) dulu sebelum manggil ini.
	local function pieceActivitySingle(board, color, sq)
		local pc = board[sq] or 0
		if pc == 0 then return nil end
		local absPc = math.abs(pc)

		local function reach(from, to)
			if math.abs(board[from] or 0) == 1 and (to > 56 or to < 9) then
				for _, p in ipairs(PROMO) do
					if RE.find(from, to, p) then return true end
				end
				return false
			end
			return RE.find(from, to, false) and true or false
		end

		local destCount = 0
		for to = 1, 64 do
			if to ~= sq and reach(sq, to) then destCount = destCount + 1 end
		end
		local mobility = math.clamp(destCount / (TYPICAL_MOBILITY[absPc] or 8), 0, 1) * 100

		local attackers, defenders, minEnemy = 0, 0, math.huge
		for from2 = 1, 64 do
			local p2 = board[from2] or 0
			if from2 ~= sq and p2 ~= 0 and reach(from2, sq) then
				local pColor = p2 > 0 and 1 or -1
				if pColor == color then
					defenders = defenders + 1
				else
					attackers = attackers + 1
					minEnemy = math.min(minEnemy, VAL[math.abs(p2)])
				end
			end
		end
		local penalty = 0
		if attackers > 0 then
			if defenders == 0 then
				penalty = 70
			elseif minEnemy < VAL[absPc] then
				penalty = 50
			elseif attackers > defenders then
				penalty = 25
			end
		end
		return math.clamp(mobility - penalty, 0, 100)
	end

	-- buat tiap suggestion move: hitung naik/turunnya akurasi piece itu kalau move itu dimainkan
	local function annotateDeltas(s, suggestions)
		for _, sug in ipairs(suggestions) do
			local color = s.board[sug.f] > 0 and 1 or -1

			local before = pieceScores[sug.f]
			if not before then
				local okB = pcall(RE.setBoard, s.board, color, inferCastle(s.board), inferEP(s))
				if okB then before = pieceActivitySingle(s.board, color, sug.f) end
			end

			local newBoard = after(s.board, sug.f, sug.t, sug.p)
			local okA = pcall(RE.setBoard, newBoard, color, inferCastle(newBoard), nil)
			local afterVal
			if okA then afterVal = pieceActivitySingle(newBoard, color, sug.t) end

			pcall(RE.setBoard, s.board, s.turn, inferCastle(s.board), inferEP(s)) -- balikin ke posisi asli

			if before and afterVal then
				sug.delta = afterVal - before
			end
		end
	end

	local function classify(s, list)
		local out, top = {}, list[1]
		for i = 1, math.min(3, #list) do
			local c = list[i]
			if top.s - c.s <= CFG.NEAR then
				local kind = "best"
				if c.s >= CFG.LOSING and top.s <= CFG.WINNING and top.s - c.s <= CFG.BRILLIANT_GAP and sacrifice(s, c) then
					kind = "brilliant"
				elseif i == 1 and list[2] and top.s - list[2].s >= CFG.GREAT_GAP then
					kind = "great"
				end
				out[#out + 1] = {
					f = c.f,
					t = c.t,
					p = c.p,
					kind = kind,
					mate = c.s > 29800 and math.ceil((30001 - c.s) / 2) or nil,
				}
			end
		end
		return out
	end

	local function byScore(a, b)
		if a.r ~= b.r then return a.r > b.r end
		return a.s > b.s
	end

	local function analyse(tgt, emit, real, onScore)
		RE.setBoard(tgt.board, tgt.turn, inferCastle(tgt.board), inferEP(tgt))
		lastYield = os.clock()
		local filter = real and tgt.turn == tgt.color
		local list = {}
		for from = 1, 64 do
			local pc = tgt.board[from] or 0
			if pc * tgt.turn > 0 then
				for to = 1, 64 do
					for _, p in ipairs(math.abs(pc) == 1 and (to > 56 or to < 9) and PROMO or NONE) do
						local m = RE.find(from, to, p)
						if m and (not filter or legal(from, to)) then
							list[#list + 1] = { m = m, f = from, t = to, p = p or nil, r = 0, s = -1e9 }
						end
					end
				end
			end
		end
		if #list == 0 then return end

		if book and (tgt.ply or 0) < 26 then
			local picks = {}
			for _, c in ipairs(list) do
				if book.has(after(tgt.board, c.f, c.t, c.p), -tgt.turn) then picks[#picks + 1] = c end
			end
			if #picks > 0 then
				if #picks > 3 then
					for _, c in ipairs(picks) do c.s = score(c.m, CFG.ROUNDS[1][2]) end
					table.sort(picks, function(a, b) return a.s > b.s end)
				end
				local out = {}
				for i = 1, math.min(3, #picks) do
					out[i] = { f = picks[i].f, t = picks[i].t, p = picks[i].p, kind = "best" }
				end
				annotateDeltas(tgt, out)
				emit(out)
				return out, nil
			end
		end

		local raw = think(CFG.QUICK)
		if raw and raw ~= 0 then
			local f, t, p = RE.squares(raw)
			for _, c in ipairs(list) do
				if c.f == f and c.t == t and c.p == p then
					emit({ { f = f, t = t, p = p, kind = "best" } })
					break
				end
			end
		end

		local out
		for r, rd in ipairs(CFG.ROUNDS) do
			for i = 1, math.min(rd[1], #list) do
				list[i].s = score(list[i].m, rd[2])
				list[i].r = r
			end
			table.sort(list, byScore)
			out = classify(tgt, list)
			annotateDeltas(tgt, out)
			emit(out)
			if onScore then onScore(list[1].s) end
		end
		return out, list[1].s
	end

	RE.newGame()
	local key, lastPly, ponder

	while alive do
		local good, err = pcall(function()
			local s = api:Invoke("state")
			if not (s and s.board and s.status == "playing") then
				key = nil
				return draw(nil, nil)
			end
			local ply = s.ply or 0
			myColor = s.color
			if lastPly and ply < lastPly then RE.newGame() end
			if (lastPly and ply < lastPly) or curId ~= s.id then resetStats() end
			curId = s.id
			lastPly = ply

			local k = s.id .. ":" .. ply
			if k == key then return end
			draw(nil, s)
			cur = s

			if CFG.PIECE_SCORES then
				local scoreKey = s.id .. ":" .. ply
				if pieceScoresKey ~= scoreKey then
					local okS, result = pcall(computePieceScores, s)
					if okS then
						pieceScores, pieceScoresKey = result, scoreKey
					end
				end
			end

			local pc = ponder
			ponder = nil
			if pc and pc.done and pc.turn == s.turn and sameBoard(pc.board, s.board) then
				local hit = {}
				for _, a in ipairs(pc.out) do
					if legal(a.f, a.t) then hit[#hit + 1] = a end
				end
				if #hit > 0 then
					show(hit)
					if pc.top then setEval(pc.top, s.turn, s.color) end
					track(s, ply, pc.top, hit)
					key = k
					return
				end
			end

			local done, res, top = pcall(analyse, s, show, true, function(sc)
				setEval(sc, s.turn, s.color)
			end)
			if not done and res ~= STALE then warn("FishHelper: " .. tostring(res)) end
			if done or res ~= STALE then key = k end
			if done then track(s, ply, top, res) end

			if done and CFG.PONDER and s.turn ~= s.color and res and res[1] then
				local a = res[1]
				local guess = { board = after(s.board, a.f, a.t, a.p), turn = -s.turn }
				ponder = guess
				local ok2, e2, e3 = pcall(analyse, {
					board = guess.board,
					turn = guess.turn,
					color = s.color,
					ply = ply + 1,
					last = { from = a.f, to = a.t },
				}, function(l) guess.out = l end, false)
				if ok2 then
					guess.done = true
					guess.top = e3
				elseif e2 ~= STALE then
					warn("FishHelper: " .. tostring(e2))
				end
			end
		end)
		if not good then warn("FishHelper: " .. tostring(err)) end
		task.wait(0.15)
	end
end)
