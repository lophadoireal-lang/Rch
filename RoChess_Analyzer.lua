--!nocheck
--=====================================================================
--  RoChess Analyzer — mũi tên gợi ý nước đi (bản tự tính bằng engine)
--=====================================================================
--  Màu mũi tên:
--    ĐỎ          = sai lầm
--    VÀNG        = ?
--    XANH LÁ     = xuất sắc
--    XANH DƯƠNG  = thiên tài
--
--  Phím tắt:  RightShift  = ẩn/hiện menu
--             RightControl = bật/tắt mũi tên
--=====================================================================

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace        = game:GetService("Workspace")
local LocalPlayer      = Players.LocalPlayer

--=====================================================================
-- 1) CẤU HÌNH
--=====================================================================
local CONFIG = {
	Enabled        = true,     -- công tắc tổng
	ShowArrows     = true,     -- hiện mũi tên
	ArrowCount     = 4,        -- số mũi tên (1..6)
	OrderBestFirst = true,     -- true: mũi tên #1 là nước tốt nhất
	EngineDepth    = 3,        -- độ sâu tính toán (2..4)
	RainbowMenu    = true,     -- menu 7 màu
	ShowLabel      = true,     -- hiện tên nước đi cạnh mũi tên
	AnalyzeFor     = "white",  -- "white" | "black"  (màu quân của bạn)
	ShowEnemyTurn  = false,    -- vẫn hiện khi tới lượt đối thủ
	RefreshEvery   = 2.0,      -- giây, tự đọc lại bàn cờ
	Thickness      = 4,
	HeadLength     = 24,
	HeadAngleDeg   = 26,
	SquarePattern  = "^([a-hA-H])[%-_ ]?([1-8])$",
	CustomReader   = nil,      -- function() return "FEN..." end  (nếu bạn tự lấy được FEN)
}

local COLORS = {
	red    = Color3.fromRGB(255, 65, 65),
	yellow = Color3.fromRGB(255, 205, 60),
	green  = Color3.fromRGB(70, 220, 90),
	blue   = Color3.fromRGB(70, 165, 255),
}

--=====================================================================
-- 2) CORE CỜ VUA (FEN, luật đi, đánh giá, tìm kiếm)
--=====================================================================
local FILES = "abcdefgh"

local function idx(f, r) return r * 8 + f + 1 end
local function fileOf(i) return (i - 1) % 8 end
local function rankOf(i) return math.floor((i - 1) / 8) end

local KNIGHT = {{1,2},{2,1},{2,-1},{1,-2},{-1,-2},{-2,-1},{-2,1},{-1,2}}
local BISHOP = {{1,1},{1,-1},{-1,1},{-1,-1}}
local ROOKD  = {{1,0},{-1,0},{0,1},{0,-1}}
local KINGD  = {{1,1},{1,0},{1,-1},{0,1},{0,-1},{-1,1},{-1,0},{-1,-1}}

local VAL = { P = 100, N = 320, B = 330, R = 500, Q = 900, K = 20000 }

local PST = {}

PST.P = {
	  0,  0,  0,  0,  0,  0,  0,  0,
	 50, 50, 50, 50, 50, 50, 50, 50,
	 10, 10, 20, 30, 30, 20, 10, 10,
	  5,  5, 10, 25, 25, 10,  5,  5,
	  0,  0,  0, 20, 20,  0,  0,  0,
	  5, -5,-10,  0,  0,-10, -5,  5,
	  5, 10, 10,-20,-20, 10, 10,  5,
	  0,  0,  0,  0,  0,  0,  0,  0,
}
PST.N = {
	-50,-40,-30,-30,-30,-30,-40,-50,
	-40,-20,  0,  0,  0,  0,-20,-40,
	-30,  0, 10, 15, 15, 10,  0,-30,
	-30,  5, 15, 20, 20, 15,  5,-30,
	-30,  0, 15, 20, 20, 15,  0,-30,
	-30,  5, 10, 15, 15, 10,  5,-30,
	-40,-20,  0,  5,  5,  0,-20,-40,
	-50,-40,-30,-30,-30,-30,-40,-50,
}
PST.B = {
	-20,-10,-10,-10,-10,-10,-10,-20,
	-10,  0,  0,  0,  0,  0,  0,-10,
	-10,  0,  5, 10, 10,  5,  0,-10,
	-10,  5,  5, 10, 10,  5,  5,-10,
	-10,  0, 10, 10, 10, 10,  0,-10,
	-10, 10, 10, 10, 10, 10, 10,-10,
	-10,  5,  0,  0,  0,  0,  5,-10,
	-20,-10,-10,-10,-10,-10,-10,-20,
}
PST.R = {
	  0,  0,  0,  0,  0,  0,  0,  0,
	  5, 10, 10, 10, 10, 10, 10,  5,
	 -5,  0,  0,  0,  0,  0,  0, -5,
	 -5,  0,  0,  0,  0,  0,  0, -5,
	 -5,  0,  0,  0,  0,  0,  0, -5,
	 -5,  0,  0,  0,  0,  0,  0, -5,
	 -5,  0,  0,  0,  0,  0,  0, -5,
	  0,  0,  0,  5,  5,  0,  0,  0,
}
PST.Q = {
	-20,-10,-10, -5, -5,-10,-10,-20,
	-10,  0,  0,  0,  0,  0,  0,-10,
	-10,  0,  5,  5,  5,  5,  0,-10,
	 -5,  0,  5,  5,  5,  5,  0, -5,
	  0,  0,  5,  5,  5,  5,  0, -5,
	-10,  5,  5,  5,  5,  5,  0,-10,
	-10,  0,  5,  0,  0,  0,  0,-10,
	-20,-10,-10, -5, -5,-10,-10,-20,
}
PST.K = {
	-30,-40,-40,-50,-50,-40,-40,-30,
	-30,-40,-40,-50,-50,-40,-40,-30,
	-30,-40,-40,-50,-50,-40,-40,-30,
	-30,-40,-40,-50,-50,-40,-40,-30,
	-20,-30,-30,-40,-40,-30,-30,-20,
	-10,-20,-20,-20,-20,-20,-20,-10,
	 20, 20,  0,  0,  0,  0, 20, 20,
	 20, 30, 10,  0,  0, 10, 30, 20,
}

local function isWhitePiece(p) return p:match("%u") ~= nil end

local function fromFEN(fen)
	local st = { board = {}, turn = true, castling = "-", ep = nil, halfmove = 0 }
	local parts = {}
	for p in fen:gmatch("%S+") do parts[#parts + 1] = p end
	if not parts[1] then return nil end
	local rows = {}
	for r in parts[1]:gmatch("[^/]+") do rows[#rows + 1] = r end
	if #rows ~= 8 then return nil end
	for ri = 1, 8 do
		local rank = 8 - ri
		local f = 0
		for ch in rows[ri]:gmatch(".") do
			if ch:match("%d") then
				f = f + tonumber(ch)
			else
				st.board[idx(f, rank)] = ch
				f = f + 1
			end
		end
	end
	st.turn = (parts[2] ~= "b")
	st.castling = parts[3] or "-"
	if parts[4] and parts[4] ~= "-" then
		local ff = FILES:find(parts[4]:sub(1, 1))
		local rr = tonumber(parts[4]:sub(2, 2))
		if ff and rr then st.ep = idx(ff - 1, rr - 1) end
	end
	st.halfmove = tonumber(parts[5] or "0") or 0
	return st
end

local function boardToFEN(st)
	local out = {}
	for r = 7, 0, -1 do
		local empty = 0
		local row = {}
		for f = 0, 7 do
			local p = st.board[idx(f, r)]
			if p then
				if empty > 0 then row[#row + 1] = tostring(empty); empty = 0 end
				row[#row + 1] = p
			else
				empty = empty + 1
			end
		end
		if empty > 0 then row[#row + 1] = tostring(empty) end
		out[#out + 1] = table.concat(row)
	end
	local ep = "-"
	if st.ep then
		ep = FILES:sub(fileOf(st.ep) + 1, fileOf(st.ep) + 1) .. tostring(rankOf(st.ep) + 1)
	end
	return table.concat(out, "/") .. " " .. (st.turn and "w" or "b") .. " " ..
		(st.castling or "-") .. " " .. ep .. " " .. tostring(st.halfmove or 0) .. " 1"
end

local function kingSq(b, white)
	local target = white and "K" or "k"
	for i = 1, 64 do
		if b[i] == target then return i end
	end
	return nil
end

local function isAttacked(b, sq, byWhite)
	local f, r = fileOf(sq), rankOf(sq)

	-- tốt
	local dir = byWhite and 1 or -1
	local pr = r - dir
	if pr >= 0 and pr <= 7 then
		for _, df in ipairs({-1, 1}) do
			local nf = f + df
			if nf >= 0 and nf <= 7 then
				local p = b[idx(nf, pr)]
				if p and p:upper() == "P" and isWhitePiece(p) == byWhite then return true end
			end
		end
	end

	-- mã
	for _, d in ipairs(KNIGHT) do
		local nf, nr = f + d[1], r + d[2]
		if nf >= 0 and nf <= 7 and nr >= 0 and nr <= 7 then
			local p = b[idx(nf, nr)]
			if p and p:upper() == "N" and isWhitePiece(p) == byWhite then return true end
		end
	end

	-- vua
	for _, d in ipairs(KINGD) do
		local nf, nr = f + d[1], r + d[2]
		if nf >= 0 and nf <= 7 and nr >= 0 and nr <= 7 then
			local p = b[idx(nf, nr)]
			if p and p:upper() == "K" and isWhitePiece(p) == byWhite then return true end
		end
	end

	-- xe / hậu / tượng
	local function slide(dirs, types)
		for _, d in ipairs(dirs) do
			local nf, nr = f, r
			while true do
				nf, nr = nf + d[1], nr + d[2]
				if nf < 0 or nf > 7 or nr < 0 or nr > 7 then break end
				local p = b[idx(nf, nr)]
				if p then
					if isWhitePiece(p) == byWhite and types:find(p:upper(), 1, true) then return true end
					break
				end
			end
		end
		return false
	end

	if slide(ROOKD, "RQ") then return true end
	if slide(BISHOP, "BQ") then return true end

	return false
end

local function inCheck(st, white)
	local ks = kingSq(st.board, white)
	if not ks then return false end
	return isAttacked(st.board, ks, not white)
end

-- sinh nước đi giả hợp lệ (chưa lọc tự chiếu)
local function genMoves(st, white)
	local moves = {}
	local b = st.board

	for i = 1, 64 do
		local p = b[i]
		if p and (isWhitePiece(p) == white) then
			local f, r = fileOf(i), rankOf(i)
			local pc = p:upper()

			if pc == "P" then
				local dir = white and 1 or -1
				local startRank = white and 1 or 6
				local promoRank = white and 7 or 0
				local nr = r + dir

				if nr >= 0 and nr <= 7 then
					local one = idx(f, nr)
					if not b[one] then
						if nr == promoRank then
							for _, pr in ipairs({"Q", "R", "B", "N"}) do
								moves[#moves + 1] = {from = i, to = one, promo = pr}
							end
						else
							moves[#moves + 1] = {from = i, to = one}
							if r == startRank then
								local two = idx(f, r + 2 * dir)
								if not b[two] then
									moves[#moves + 1] = {from = i, to = two, double = true}
								end
							end
						end
					end

					for _, df in ipairs({-1, 1}) do
						local nf = f + df
						if nf >= 0 and nf <= 7 then
							local t = idx(nf, nr)
							local tp = b[t]
							if tp and (isWhitePiece(tp) ~= white) then
								if nr == promoRank then
									for _, pr in ipairs({"Q", "R", "B", "N"}) do
										moves[#moves + 1] = {from = i, to = t, promo = pr}
									end
								else
									moves[#moves + 1] = {from = i, to = t}
								end
							elseif st.ep == t and not tp then
								moves[#moves + 1] = {from = i, to = t, ep = true}
							end
						end
					end
				end

			elseif pc == "N" or pc == "K" then
				local dirs = (pc == "N") and KNIGHT or KINGD
				for _, d in ipairs(dirs) do
					local nf, nr = f + d[1], r + d[2]
					if nf >= 0 and nf <= 7 and nr >= 0 and nr <= 7 then
						local t = idx(nf, nr)
						local tp = b[t]
						if (not tp) or (isWhitePiece(tp) ~= white) then
							moves[#moves + 1] = {from = i, to = t}
						end
					end
				end

				-- nhập thành
				if pc == "K" then
					local baseRank = white and 0 or 7
					if r == baseRank and f == 4 then
						local kingChar = white and "K" or "k"
						local rookChar = white and "R" or "r"
						local rights = st.castling or "-"
						if rights:find(kingChar, 1, true) and b[idx(5, baseRank)] == nil and b[idx(6, baseRank)] == nil
							and b[idx(7, baseRank)] == rookChar then
							if (not isAttacked(b, idx(4, baseRank), not white))
								and (not isAttacked(b, idx(5, baseRank), not white))
								and (not isAttacked(b, idx(6, baseRank), not white)) then
								moves[#moves + 1] = {from = idx(4, baseRank), to = idx(6, baseRank), castle = "K"}
							end
						end
						local qChar = white and "Q" or "q"
						if rights:find(qChar, 1, true) and b[idx(3, baseRank)] == nil and b[idx(2, baseRank)] == nil
							and b[idx(1, baseRank)] == nil and b[idx(0, baseRank)] == rookChar then
							if (not isAttacked(b, idx(4, baseRank), not white))
								and (not isAttacked(b, idx(3, baseRank), not white))
								and (not isAttacked(b, idx(2, baseRank), not white)) then
								moves[#moves + 1] = {from = idx(4, baseRank), to = idx(2, baseRank), castle = "Q"}
							end
						end
					end
				end

			else
				local dirs
				if pc == "B" then dirs = BISHOP
				elseif pc == "R" then dirs = ROOKD
				else dirs = KINGD end

				for _, d in ipairs(dirs) do
					local nf, nr = f, r
					while true do
						nf, nr = nf + d[1], nr + d[2]
						if nf < 0 or nf > 7 or nr < 0 or nr > 7 then break end
						local t = idx(nf, nr)
						local tp = b[t]
						if not tp then
							moves[#moves + 1] = {from = i, to = t}
						else
							if isWhitePiece(tp) ~= white then
								moves[#moves + 1] = {from = i, to = t}
							end
							break
						end
					end
				end
			end
		end
	end

	return moves
end

local function makeMove(st, m)
	local b = st.board
	local piece = b[m.from]
	local u = {
		ep = st.ep, castling = st.castling, half = st.halfmove,
		captured = b[m.to], moved = piece,
		epCaptured = nil, epSquare = nil, isep = m.ep,
	}

	b[m.from] = nil
	b[m.to] = m.promo or piece

	if m.ep then
		local capSq = idx(fileOf(m.to), rankOf(m.from))
		u.epCaptured = b[capSq]
		u.epSquare = capSq
		b[capSq] = nil
	end

	if m.castle then
		local rr = rankOf(m.from)
		if m.castle == "K" then
			b[idx(5, rr)] = b[idx(7, rr)]
			b[idx(7, rr)] = nil
		else
			b[idx(3, rr)] = b[idx(0, rr)]
			b[idx(0, rr)] = nil
		end
	end

	-- cập nhật quyền nhập thành
	local cr = st.castling or "-"
	if cr ~= "-" then
		local pc = piece:upper()
		local fromF, fromR = fileOf(m.from), rankOf(m.from)
		local toF, toR = fileOf(m.to), rankOf(m.to)
		if pc == "K" then
			if isWhitePiece(piece) then cr = cr:gsub("[KQ]", "")
			else cr = cr:gsub("[kq]", "") end
		end
		if fromF == 7 and fromR == 0 then cr = cr:gsub("K", "") end
		if fromF == 0 and fromR == 0 then cr = cr:gsub("Q", "") end
		if fromF == 7 and fromR == 7 then cr = cr:gsub("k", "") end
		if fromF == 0 and fromR == 7 then cr = cr:gsub("q", "") end
		if toF == 7 and toR == 0 then cr = cr:gsub("K", "") end
		if toF == 0 and toR == 0 then cr = cr:gsub("Q", "") end
		if toF == 7 and toR == 7 then cr = cr:gsub("k", "") end
		if toF == 0 and toR == 7 then cr = cr:gsub("q", "") end
		if cr == "" then cr = "-" end
	end
	st.castling = cr

	if m.double then
		st.ep = idx(fileOf(m.from), (rankOf(m.from) + rankOf(m.to)) / 2)
	else
		st.ep = nil
	end

	if m.captured or m.ep then
		st.halfmove = 0
	else
		st.halfmove = (st.halfmove or 0) + 1
	end

	st.turn = not st.turn
	return u
end

local function unmakeMove(st, m, u)
	local b = st.board

	b[m.to] = u.captured
	b[m.from] = u.moved

	if u.isep then
		b[u.epSquare] = u.epCaptured
	end

	if m.castle then
		local rr = rankOf(m.from)
		if m.castle == "K" then
			b[idx(7, rr)] = b[idx(5, rr)]
			b[idx(5, rr)] = nil
		else
			b[idx(0, rr)] = b[idx(3, rr)]
			b[idx(3, rr)] = nil
		end
	end

	st.ep = u.ep
	st.castling = u.castling
	st.halfmove = u.half
	st.turn = not st.turn
end

local function evaluate(st)
	local b = st.board
	local score = 0
	for i = 1, 64 do
		local p = b[i]
		if p then
			local white = isWhitePiece(p)
			local pc = p:upper()
			local f, r = fileOf(i), rankOf(i)
			local psti = white and ((7 - r) * 8 + f + 1) or (r * 8 + f + 1)
			local s = (VAL[pc] or 0) + ((PST[pc] and PST[pc][psti]) or 0)
			score = score + (white and s or -s)
		end
	end
	return st.turn and score or -score
end

local MATE = 100000

local function moveScore(st, m)
	local cap = st.board[m.to]
	local s = 0
	if cap then s = s + (VAL[cap:upper()] or 0) * 10 end
	if m.promo then s = s + (VAL[m.promo] or 0) end
	return s
end

local function search(st, depth, alpha, beta, ply)
	if depth <= 0 then return evaluate(st) end

	local white = st.turn
	local moves = genMoves(st, white)
	table.sort(moves, function(a, b) return moveScore(st, a) > moveScore(st, b) end)

	local best = -math.huge
	local anyLegal = false

	for _, m in ipairs(moves) do
		local u = makeMove(st, m)
		if not inCheck(st, white) then
			anyLegal = true
			local sc = -search(st, depth - 1, -beta, -alpha, ply + 1)
			unmakeMove(st, m, u)
			if sc > best then best = sc end
			if best > alpha then alpha = best end
			if alpha >= beta then return best end
		else
			unmakeMove(st, m, u)
		end
	end

	if not anyLegal then
		if inCheck(st, white) then return -MATE + ply else return 0 end
	end

	return best
end

local function analyzeRoot(st, depth)
	local white = st.turn
	local moves = genMoves(st, white)
	local results = {}

	for _, m in ipairs(moves) do
		local u = makeMove(st, m)
		if not inCheck(st, white) then
			local sc = -search(st, depth - 1, -math.huge, math.huge, 1)
			unmakeMove(st, m, u)
			results[#results + 1] = {move = m, score = sc}
			if #results % 4 == 0 then task.wait() end
		else
			unmakeMove(st, m, u)
		end
	end

	table.sort(results, function(a, b) return a.score > b.score end)
	return results
end

-- SAN cho tên nước đi
local function toSAN(st, m)
	local b = st.board
	local piece = b[m.from]
	if not piece then return "??" end
	local white = isWhitePiece(piece)
	local pc = piece:upper()
	local toSq = FILES:sub(fileOf(m.to) + 1, fileOf(m.to) + 1) .. tostring(rankOf(m.to) + 1)
	local fromSq = FILES:sub(fileOf(m.from) + 1, fileOf(m.from) + 1) .. tostring(rankOf(m.from) + 1)

	if pc == "K" and m.castle then
		return (m.castle == "K") and "O-O" or "O-O-O"
	end

	local s = ""
	if pc ~= "P" then
		local sameFile, sameRank, total = false, false, 0
		local all = genMoves(st, white)
		for _, mm in ipairs(all) do
			if mm.to == m.to and mm.from ~= m.from then
				local pp = b[mm.from]
				if pp and pp:upper() == pc then
					total = total + 1
					if fileOf(mm.from) == fileOf(m.from) then sameFile = true end
					if rankOf(mm.from) == rankOf(m.from) then sameRank = true end
				end
			end
		end
		local dis = ""
		if total > 0 then
			if not sameFile then dis = FILES:sub(fileOf(m.from) + 1, fileOf(m.from) + 1)
			elseif not sameRank then dis = tostring(rankOf(m.from) + 1)
			else dis = fromSq end
		end
		s = pc .. dis
	end

	local isCap = (b[m.to] ~= nil) or m.ep
	if isCap then
		if pc == "P" then s = FILES:sub(fileOf(m.from) + 1, fileOf(m.from) + 1) end
		s = s .. "x"
	end

	s = s .. toSq
	if m.promo then s = s .. "=" .. m.promo end

	-- chiếu / chiếu hết (chỉ xét nước đi này)
	local u = makeMove(st, m)
	local opp = st.turn
	if inCheck(st, opp) then
		local legal = false
		for _, mm in ipairs(genMoves(st, opp)) do
			local uu = makeMove(st, mm)
			if not inCheck(st, opp) then
				legal = true
				unmakeMove(st, mm, uu)
				break
			end
			unmakeMove(st, mm, uu)
		end
		s = s .. (legal and "+" or "#")
	end
	unmakeMove(st, m, u)

	return s
end

--=====================================================================
-- 3) ĐỌC BÀN CỜ TỪ GAME (heuristic)
--=====================================================================
local detected = { tiles = nil, time = 0 }

local function sqIndexFromName(name)
	local f, r = name:match(CONFIG.SquarePattern)
	if not f then return nil end
	local ff = FILES:find(f:lower(), 1, true)
	if not ff then return nil end
	local rr = tonumber(r)
	if not rr then return nil end
	return idx(ff - 1, rr - 1)
end

local function detectTiles()
	local groups = {}

	for _, d in ipairs(Workspace:GetDescendants()) do
		if d:IsA("BasePart") then
			local i = sqIndexFromName(d.Name)
			if i then
				local key = (d.Parent and d.Parent:GetFullName()) or "?"
				local g = groups[key]
				if not g then
					g = { tiles = {}, count = 0 }
					groups[key] = g
				end
				if not g.tiles[i] then
					g.tiles[i] = d
					g.count = g.count + 1
				end
			end
		end
	end

	local bestSet, bestCount = nil, 0
	for _, g in pairs(groups) do
		if g.count > bestCount then bestSet, bestCount = g.tiles, g.count end
	end

	if bestCount >= 32 then return bestSet end
	return nil
end

local PIECE_WORDS = {
	pawn = "P", knight = "N", bishop = "B", rook = "R", queen = "Q", king = "K",
	horse = "N", castle = "R",
}

local function splitWords(name)
	local t = name:gsub("(%l)(%u)", "%1 %2")
	t = t:gsub("[^%a]", " "):lower()
	local out = {}
	for w in t:gmatch("%a+") do out[#out + 1] = w end
	return out
end

local function parsePieceName(name)
	local words = splitWords(name)
	local white, typ = nil, nil
	for _, w in ipairs(words) do
		if w == "white" then
			white = true
		elseif w == "black" then
			if white == nil then white = false end
		elseif PIECE_WORDS[w] then
			typ = PIECE_WORDS[w]
		elseif #w == 1 then
			if w == "w" and white == nil then white = true end
			if w == "b" and white == nil then white = false end
			local c = w:match("[pnbrqk]")
			if c then typ = c:upper() end
		end
	end
	return white, typ
end

local function readBoardFromGame()
	local tiles = detectTiles()
	if not tiles then return nil end

	local boardTbl = {}
	local tileList = {}
	for i, part in pairs(tiles) do
		tileList[#tileList + 1] = { i = i, part = part }
	end

	-- (a) quân là con của ô cờ
	local found = false
	for _, t in ipairs(tileList) do
		for _, ch in ipairs(t.part:GetChildren()) do
			if ch:IsA("BasePart") or ch:IsA("Model") then
				local w, typ = parsePieceName(ch.Name)
				if typ then
					if w == nil then
						-- thử attribute
						local a = ch:GetAttribute("White") or ch:GetAttribute("IsWhite") or ch:GetAttribute("Color")
						if type(a) == "boolean" then w = a
						elseif type(a) == "string" then w = (a:lower() == "white" or a:lower() == "w") end
					end
					if w ~= nil then
						boardTbl[t.i] = w and typ or typ:lower()
						found = true
					end
				end
			end
		end

		-- (b) attribute ngay trên ô
		local ap = t.part:GetAttribute("Piece") or t.part:GetAttribute("piece")
		if type(ap) == "string" and #ap <= 2 then
			local c = ap:sub(1, 1):upper() .. ap:sub(2, 2)
			if ap:match("^[PNBRQKpnbrqk]$") then
				boardTbl[t.i] = ap
				found = true
			elseif ap:match("^[wWbB][PNBRQKpnbrqk]$") then
				boardTbl[t.i] = (ap:sub(1, 1):lower() == "w") and ap:sub(2):upper() or ap:sub(2):lower()
				found = true
			end
		end
	end

	if found then return { board = boardTbl, tiles = tiles } end

	-- (c) quét toàn workspace, gán vào ô gần nhất theo XZ
	for _, d in ipairs(Workspace:GetDescendants()) do
		if d:IsA("BasePart") or d:IsA("Model") then
			local w, typ = parsePieceName(d.Name)
			if w ~= nil and typ then
				local pos
				if d:IsA("BasePart") then pos = d.Position
				elseif d.PrimaryPart then pos = d.PrimaryPart.Position
				else
					local ok, piv = pcall(function() return d:GetPivot().Position end)
					if ok then pos = piv end
				end

				if pos then
					local bestI, bestD = nil, math.huge
					for _, t in ipairs(tileList) do
						local p = t.part.Position
						local dx, dz = pos.X - p.X, pos.Z - p.Z
						local dd = dx * dx + dz * dz
						if dd < bestD then bestD, bestI = dd, t.i end
					end
					if bestI then
						local sz = tileList[1].part.Size
						local lim = math.max(sz.X, sz.Z) * 0.75
						if bestD <= lim * lim then
							boardTbl[bestI] = w and typ or typ:lower()
						end
					end
				end
			end
		end
	end

	local cnt = 0
	for _ in pairs(boardTbl) do cnt = cnt + 1 end
	if cnt == 0 then return nil end

	return { board = boardTbl, tiles = tiles }
end

--=====================================================================
-- 4) VẼ MŨI TÊN BẰNG Drawing
--=====================================================================
local HAS_DRAWING = (Drawing ~= nil) and (Drawing.new ~= nil)

local arrows = {}

local function newArrow()
	local shaft = Drawing.new("Line")
	shaft.Thickness = CONFIG.Thickness
	shaft.Transparency = 1
	shaft.Visible = false

	local h1 = Drawing.new("Line")
	h1.Thickness = CONFIG.Thickness
	h1.Transparency = 1
	h1.Visible = false

	local h2 = Drawing.new("Line")
	h2.Thickness = CONFIG.Thickness
	h2.Transparency = 1
	h2.Visible = false

	local txt = Drawing.new("Text")
	txt.Size = 16
	txt.Center = true
	txt.Outline = true
	txt.OutlineColor = Color3.new(0, 0, 0)
	txt.Font = 2
	txt.Visible = false

	return { shaft = shaft, h1 = h1, h2 = h2, txt = txt, active = false }
end

local function hideArrow(a)
	a.active = false
	a.shaft.Visible = false
	a.h1.Visible = false
	a.h2.Visible = false
	a.txt.Visible = false
end

local function hideAllArrows()
	for _, a in ipairs(arrows) do hideArrow(a) end
end

local function getArrow(i)
	if not arrows[i] then arrows[i] = newArrow() end
	return arrows[i]
end

local function proj(worldPos)
	local cam = Workspace.CurrentCamera
	if not cam then return nil end
	local v = cam:WorldToViewportPoint(worldPos)
	if v.Z <= 0 then return nil end
	return Vector2.new(v.X, v.Y)
end

local function rot2(v, a)
	local c, s = math.cos(a), math.sin(a)
	return Vector2.new(v.X * c - v.Y * s, v.X * s + v.Y * c)
end

local function drawArrow(a, fromWorld, toWorld, color, label)
	if not a then return end
	local p1 = proj(fromWorld)
	local p2 = proj(toWorld)
	if not p1 or not p2 then hideArrow(a) return end

	local d = p2 - p1
	local len = d.Magnitude
	if len < 6 then hideArrow(a) return end

	a.active = true
	a.shaft.From = p1
	a.shaft.To = p2
	a.shaft.Color = color
	a.shaft.Visible = true

	local dir = d / len
	local ang = math.rad(CONFIG.HeadAngleDeg)
	local hl = math.min(CONFIG.HeadLength, len * 0.45)
	local back = Vector2.new(-dir.X, -dir.Y)

	local ha = p2 + rot2(back, ang) * hl
	local hb = p2 + rot2(back, -ang) * hl

	a.h1.From = p2
	a.h1.To = ha
	a.h1.Color = color
	a.h1.Visible = true

	a.h2.From = p2
	a.h2.To = hb
	a.h2.Color = color
	a.h2.Visible = true

	if CONFIG.ShowLabel and label then
		a.txt.Position = p2 + Vector2.new(0, -18)
		a.txt.Text = label
		a.txt.Color = color
		a.txt.Visible = true
	else
		a.txt.Visible = false
	end
end

--=====================================================================
-- 5) MENU 7 MÀU
--=====================================================================
local function hsv(h, s, v)
	h = h % 1
	local i = math.floor(h * 6)
	local f = h * 6 - i
	local p = v * (1 - s)
	local q = v * (1 - f * s)
	local t = v * (1 - (1 - f) * s)
	i = i % 6
	if i == 0 then return Color3.new(v, t, p)
	elseif i == 1 then return Color3.new(q, v, p)
	elseif i == 2 then return Color3.new(p, v, t)
	elseif i == 3 then return Color3.new(p, q, v)
	elseif i == 4 then return Color3.new(t, p, v)
	else return Color3.new(v, p, q) end
end

local function mk(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		pcall(function() o[k] = v end)
	end
	o.Parent = parent
	return o
end

local gui = Instance.new("ScreenGui")
gui.Name = "RoChessAnalyzerUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 999

local okParent = pcall(function()
	gui.Parent = (gethui and gethui()) or game:GetService("CoreGui")
end)
if not okParent or not gui.Parent then
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
end

local root = mk("Frame", {
	Size = UDim2.fromOffset(310, 452),
	Position = UDim2.new(0, 40, 0, 60),
	BackgroundColor3 = Color3.fromRGB(22, 22, 28),
	BorderSizePixel = 0,
	Active = true,
}, gui)

local corner = mk("UICorner", { CornerRadius = UDim.new(0, 12) }, root)
local stroke = mk("UIStroke", { Thickness = 1.6, Color = Color3.fromRGB(90, 90, 110) }, root)

local rainbowObjects = {}

local function rainbow(inst, offset)
	rainbowObjects[#rainbowObjects + 1] = { obj = inst, off = offset or 0 }
	return inst
end

-- thanh tiêu đề
local header = rainbow(mk("Frame", {
	Size = UDim2.new(1, 0, 0, 42),
	Position = UDim2.fromOffset(0, 0),
	BackgroundColor3 = Color3.fromRGB(40, 40, 55),
	BorderSizePixel = 0,
}, root))

mk("UICorner", { CornerRadius = UDim.new(0, 12) }, header)

mk("TextLabel", {
	Size = UDim2.new(1, -70, 1, 0),
	Position = UDim2.fromOffset(12, 0),
	BackgroundTransparency = 1,
	Text = "RoChess Analyzer",
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBold,
	TextSize = 17,
	TextXAlignment = Enum.TextXAlignment.Left,
}, header)

local btnHide = mk("TextButton", {
	Size = UDim2.fromOffset(30, 30),
	Position = UDim2.new(1, -66, 0, 6),
	BackgroundColor3 = Color3.fromRGB(60, 60, 80),
	BorderSizePixel = 0,
	Text = "–",
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBold,
	TextSize = 18,
}, header)
mk("UICorner", { CornerRadius = UDim.new(0, 8) }, btnHide)

local btnClose = mk("TextButton", {
	Size = UDim2.fromOffset(30, 30),
	Position = UDim2.new(1, -32, 0, 6),
	BackgroundColor3 = Color3.fromRGB(150, 45, 45),
	BorderSizePixel = 0,
	Text = "×",
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBold,
	TextSize = 18,
}, header)
mk("UICorner", { CornerRadius = UDim.new(0, 8) }, btnClose)

local body = mk("Frame", {
	Size = UDim2.new(1, -20, 1, -52),
	Position = UDim2.fromOffset(10, 46),
	BackgroundTransparency = 1,
}, root)

-- kéo menu
do
	local dragging, dragStart, startPos = false, nil, nil
	header.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = root.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then dragging = false end
			end)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			root.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
		end
	end)
end

local cursorY = 0

local function nextRow(h)
	local y = cursorY
	cursorY = cursorY + (h or 34)
	return y
end

-- hàng toggle
local function makeToggle(text, default, cb)
	local row = mk("Frame", {
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.fromOffset(0, nextRow(34)),
		BackgroundTransparency = 1,
	}, body)

	mk("TextLabel", {
		Size = UDim2.new(1, -60, 1, 0),
		BackgroundTransparency = 1,
		Text = text,
		TextColor3 = Color3.fromRGB(230, 230, 240),
		Font = Enum.Font.Gotham,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, row)

	local btn = mk("TextButton", {
		Size = UDim2.fromOffset(52, 26),
		Position = UDim2.new(1, -52, 0, 2),
		BackgroundColor3 = default and Color3.fromRGB(60, 200, 100) or Color3.fromRGB(70, 70, 90),
		BorderSizePixel = 0,
		Text = default and "ON" or "OFF",
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 13,
	}, row)
	mk("UICorner", { CornerRadius = UDim.new(0, 8) }, btn)

	local state = default
	btn.MouseButton1Click:Connect(function()
		state = not state
		btn.Text = state and "ON" or "OFF"
		btn.BackgroundColor3 = state and Color3.fromRGB(60, 200, 100) or Color3.fromRGB(70, 70, 90)
		cb(state)
	end)

	return row
end

-- hàng slider
local function makeSlider(text, min, max, default, step, cb)
	local row = mk("Frame", {
		Size = UDim2.new(1, 0, 0, 46),
		Position = UDim2.fromOffset(0, nextRow(50)),
		BackgroundTransparency = 1,
	}, body)

	local lbl = mk("TextLabel", {
		Size = UDim2.new(1, 0, 0, 18),
		BackgroundTransparency = 1,
		Text = text .. ": " .. tostring(default),
		TextColor3 = Color3.fromRGB(230, 230, 240),
		Font = Enum.Font.Gotham,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, row)

	local bar = mk("Frame", {
		Size = UDim2.new(1, -8, 0, 10),
		Position = UDim2.fromOffset(0, 26),
		BackgroundColor3 = Color3.fromRGB(55, 55, 70),
		BorderSizePixel = 0,
	}, row)
	mk("UICorner", { CornerRadius = UDim.new(0, 5) }, bar)

	local fill = mk("Frame", {
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundColor3 = Color3.fromRGB(90, 160, 255),
		BorderSizePixel = 0,
	}, bar)
	mk("UICorner", { CornerRadius = UDim.new(0, 5) }, fill)

	local knob = mk("Frame", {
		Size = UDim2.fromOffset(16, 16),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
	}, bar)
	mk("UICorner", { CornerRadius = UDim.new(1, 0) }, knob)

	local value = default

	local function setValue(v)
		v = math.clamp(v, min, max)
		if step and step > 0 then
			v = math.floor((v - min) / step + 0.5) * step + min
		end
		value = v
		local alpha = (v - min) / (max - min)
		fill.Size = UDim2.new(alpha, 0, 1, 0)
		knob.Position = UDim2.new(alpha, 0, 0.5, 0)
		lbl.Text = text .. ": " .. tostring(v)
		cb(v)
	end

	do
		local dragging = false
		local function updateFromX(x)
			local abs = bar.AbsolutePosition.X
			local w = bar.AbsoluteSize.X
			if w <= 0 then return end
			local alpha = math.clamp((x - abs) / w, 0, 1)
			setValue(min + alpha * (max - min))
		end
		bar.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				updateFromX(input.Position.X)
			end
		end)
		UserInputService.InputChanged:Connect(function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				updateFromX(input.Position.X)
			end
		end)
		UserInputService.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = false
			end
		end)
	end

	setValue(default)
	return row
end

local function makeButton(text, cb)
	local btn = mk("TextButton", {
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.fromOffset(0, nextRow(34)),
		BackgroundColor3 = Color3.fromRGB(60, 60, 85),
		BorderSizePixel = 0,
		Text = text,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 14,
	}, body)
	mk("UICorner", { CornerRadius = UDim.new(0, 8) }, btn)
	btn.MouseButton1Click:Connect(cb)
	return btn
end

-- forward decl (được ghi đè ở phần 6)
function requestRefresh() end
function setStatus(s) end
function applyOrder() end
function drawCurrent(list) end
function runAnalysisWith(st, force) end

-- trạng thái
local statusLabel = mk("TextLabel", {
	Size = UDim2.new(1, 0, 0, 34),
	Position = UDim2.fromOffset(0, 0),
	BackgroundTransparency = 1,
	Text = "Đang khởi động...",
	TextColor3 = Color3.fromRGB(170, 170, 185),
	Font = Enum.Font.Gotham,
	TextSize = 12,
	TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
}, body)
cursorY = 36

makeToggle("Bật script", CONFIG.Enabled, function(v)
	CONFIG.Enabled = v
	if not v then hideAllArrows() end
end)

makeToggle("Hiện mũi tên", CONFIG.ShowArrows, function(v)
	CONFIG.ShowArrows = v
	if not v then hideAllArrows() end
end)

makeSlider("Số mũi tên", 1, 6, CONFIG.ArrowCount, 1, function(v)
	CONFIG.ArrowCount = math.floor(v + 0.5)
	requestRefresh()
end)

makeSlider("Độ sâu tính toán", 2, 4, CONFIG.EngineDepth, 1, function(v)
	CONFIG.EngineDepth = math.floor(v + 0.5)
end)

makeToggle("Menu 7 màu", CONFIG.RainbowMenu, function(v)
	CONFIG.RainbowMenu = v
end)

makeToggle("Hiện tên nước đi", CONFIG.ShowLabel, function(v)
	CONFIG.ShowLabel = v
end)

makeToggle("Tốt nhất trước", CONFIG.OrderBestFirst, function(v)
	CONFIG.OrderBestFirst = v
	applyOrder()
end)

makeToggle("Phân tích cho: Trắng", CONFIG.AnalyzeFor == "white", function(v)
	CONFIG.AnalyzeFor = v and "white" or "black"
	requestRefresh()
end)

-- ô FEN
local fenBox = mk("TextBox", {
	Size = UDim2.new(1, 0, 0, 30),
	Position = UDim2.fromOffset(0, nextRow(34)),
	BackgroundColor3 = Color3.fromRGB(38, 38, 50),
	BorderSizePixel = 0,
	PlaceholderText = "Dán FEN vào đây (nếu auto không đọc được)",
	PlaceholderColor3 = Color3.fromRGB(120, 120, 140),
	Text = "",
	TextColor3 = Color3.fromRGB(230, 230, 240),
	Font = Enum.Font.Code,
	TextSize = 12,
	ClearTextOnFocus = false,
}, body)
mk("UICorner", { CornerRadius = UDim.new(0, 8) }, fenBox)

makeButton("Phân tích FEN", function()
	local txt = fenBox.Text
	if #txt < 10 then
		setStatus("FEN chưa đúng — cần đủ 8 hàng.")
		return
	end
	local st = fromFEN(txt)
	if not st then
		setStatus("FEN không đọc được.")
		return
	end
	runAnalysisWith(st, true)
end)

--=====================================================================
-- 6) LOGIC PHÂN TÍCH + CẬP NHẬT MŨI TÊN
--=====================================================================
local curArrows = {}   -- {fromSq, toSq, color, label}
local lastFen = nil
local analyzing = false
local pendingRefresh = false

function setStatus(s)
	if statusLabel then statusLabel.Text = s end
end

function requestRefresh()
	pendingRefresh = true
	lastFen = nil
end

function applyOrder()
	if not curArrows or #curArrows == 0 then return end
	local n = math.min(CONFIG.ArrowCount, #curArrows)
	local list = {}
	for i = 1, n do list[i] = curArrows[i] end
	drawCurrent(list)
end

local function classify(gap)
	if gap <= 15 then return COLORS.blue
	elseif gap <= 60 then return COLORS.green
	elseif gap <= 180 then return COLORS.yellow
	else return COLORS.red end
end

local function tierName(c)
	if c == COLORS.blue then return "thiên tài"
	elseif c == COLORS.green then return "xuất sắc"
	elseif c == COLORS.yellow then return "?"
	else return "sai lầm" end
end

local function buildArrowList(st, results, n)
	local list = {}
	local bestScore = results[1].score
	for i = 1, math.min(n, #results) do
		local r = results[i]
		local gap = bestScore - r.score
		local color = classify(gap)
		list[i] = {
			from = r.move.from,
			to = r.move.to,
			color = color,
			score = r.score,
			san = toSAN(st, r.move),
		}
	end
	if not CONFIG.OrderBestFirst then
		local rev = {}
		for i = #list, 1, -1 do rev[#rev + 1] = list[i] end
		list = rev
	end
	return list
end

function drawCurrent(list)
	curArrows = list
	if not HAS_DRAWING then
		setStatus("Thiếu thư viện vẽ mũi tên (Drawing).")
		return
	end

	if not CONFIG.Enabled or not CONFIG.ShowArrows then
		hideAllArrows()
		return
	end

	local rd = detected.tiles
	if not rd then
		local okd, t = pcall(detectTiles)
		if okd then rd = t end
		detected.tiles = rd
	end
	if not rd then
		setStatus("Đã tính xong nhưng chưa thấy bàn cờ để vẽ mũi tên.")
		return
	end

	for i = 1, math.max(#list, #arrows) do
		local item = list[i]
		local a = arrows[i]
		if item and a then
			local fromPart = rd[item.from]
			local toPart = rd[item.to]
			if fromPart and toPart then
				drawArrow(a, fromPart.Position, toPart.Position, item.color, item.san)
			else
				hideArrow(a)
			end
		elseif a then
			hideArrow(a)
		end
	end

	if #list > 0 then
		local first = list[1]
		setStatus(string.format("Nước tốt nhất: %s (%s)  |  %d mũi tên",
			first.san or "?", tierName(first.color), #list))
	end
end

function runAnalysisWith(st, force)
	if analyzing then pendingRefresh = true return end
	analyzing = true

	task.spawn(function()
		local ok, err = pcall(function()
			if not kingSq(st.board, true) or not kingSq(st.board, false) then
				setStatus("Bàn cờ thiếu quân vua — kiểm tra lại cách đọc bàn cờ hoặc dán FEN.")
				return
			end

			setStatus("Đang tính...")
			local results = analyzeRoot(st, CONFIG.EngineDepth)

			if #results == 0 then
				setStatus("Không có nước đi hợp lệ.")
				return
			end

			local list = buildArrowList(st, results, CONFIG.ArrowCount)
			drawCurrent(list)
		end)

		if not ok then
			setStatus("Lỗi phân tích: " .. tostring(err))
		end

		analyzing = false
	end)
end

function runAuto()
	if analyzing then return end
	if not CONFIG.Enabled then hideAllArrows() return end

	local st = nil

	if CONFIG.CustomReader then
		local ok, fen = pcall(CONFIG.CustomReader)
		if ok and type(fen) == "string" and #fen >= 10 then
			st = fromFEN(fen)
		end
	end

	if not st then
		local ok, rd = pcall(readBoardFromGame)
		if ok and rd then
			detected.tiles = rd.tiles
			st = {
				board = rd.board,
				turn = (CONFIG.AnalyzeFor == "white"),
				castling = "-",
				ep = nil,
				halfmove = 0,
			}
		end
	end

	if not st then
		setStatus("Chưa đọc được bàn cờ — dán FEN vào ô bên dưới rồi bấm Phân tích.")
		return
	end

	local fen = boardToFEN(st)
	if fen == lastFen then return end
	lastFen = fen

	-- đồng bộ lượt đi với màu người chơi
	st.turn = (CONFIG.AnalyzeFor == "white")

	runAnalysisWith(st, true)
end

--=====================================================================
-- 7) VÒNG LẶP CHÍNH
--=====================================================================
local acc = 0
local rainbowT = 0

RunService.RenderStepped:Connect(function(dt)
	rainbowT = rainbowT + dt * 0.35

	if CONFIG.RainbowMenu then
		for i, r in ipairs(rainbowObjects) do
			local hue = (rainbowT * 0.12 + (i % 7) / 7) % 1
			r.obj.BackgroundColor3 = hsv(hue, 0.72, 0.95)
		end
	else
		for i, r in ipairs(rainbowObjects) do
			r.obj.BackgroundColor3 = Color3.fromRGB(45, 45, 60)
		end
	end

	-- cập nhật vị trí mũi tên theo camera mỗi frame
	if CONFIG.Enabled and CONFIG.ShowArrows then
		local rd = detected.tiles
		if rd and #curArrows > 0 then
			for i, item in ipairs(curArrows) do
				local a = arrows[i]
				if a then
					local fromPart = rd[item.from]
					local toPart = rd[item.to]
					if fromPart and toPart then
						drawArrow(a, fromPart.Position, toPart.Position, item.color, item.san)
					else
						hideArrow(a)
					end
				end
			end
		end
	end

	acc = acc + dt
	if acc >= CONFIG.RefreshEvery then
		acc = 0
		if CONFIG.Enabled then
			runAuto()
		end
	end
end)

-- phím tắt
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.KeyCode == Enum.KeyCode.RightShift then
		root.Visible = not root.Visible
	elseif input.KeyCode == Enum.KeyCode.RightControl then
		CONFIG.ShowArrows = not CONFIG.ShowArrows
		if not CONFIG.ShowArrows then hideAllArrows() end
		requestRefresh()
	end
end)

btnHide.MouseButton1Click:Connect(function()
	root.Size = (root.Size.Y.Offset > 60) and UDim2.fromOffset(310, 42) or UDim2.fromOffset(310, 452)
end)

btnClose.MouseButton1Click:Connect(function()
	pcall(function() gui:Destroy() end)
	hideAllArrows()
end)

-- khởi động
if not HAS_DRAWING then
	setStatus("Executor này không có Drawing — chỉ tính được nước đi, không vẽ mũi tên.")
else
	setStatus("Đang chờ bàn cờ...")
end

task.spawn(function()
	task.wait(1)
	runAuto()
end)

print("[RoChess Analyzer] loaded — RightShift: menu | RightControl: mũi tên")
