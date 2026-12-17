-- theory-model.lua：理論編のモデル（式）を，実装とは独立に書いたもの
--
-- Copyright (c) 2026 Yuwsuke Kieda
-- MIT License．全文はリポジトリのLICENSEにある．
--
-- 09-theory.texが，組んだ表の実測とここの予測を比べる．jacellmid.luaは読まない．
-- 長さはすべてsp（整数）．縦の位置は行のベースラインから上向きに測る．
-- 記号は理論編（jacellmid-theory-ja.tex）に合わせてある．

theory = theory or {}
theory.ng = 0
theory.count = 0

local TOL = 655   -- 背の高い行の判定の余裕（0.01pt）

-- TeXの\dimexpr の2での割り算（最も近い整数．ちょうど半分は0から遠いほうへ）
local function texhalf(x)
  if x >= 0 then return (x + 1) // 2 else return -((-x + 1) // 2) end
end

-- 定義：行の中央，ボディーの中心（実装は切り捨ての割り算を使う）
local function mid(h, d) return (h - d) // 2 end

-- 命題：動かす量δ．ボディーの中心（TeXの丸め）−支柱の中央（TeXの丸め）
function theory.delta(p, q, hs, ds)
  return texhalf(p - q) - texhalf(hs - ds)
end

local function clamp(u, lo, hi)
  if u > hi then u = hi end
  if u < lo then u = lo end
  return u
end

-- 確かめた場合の数（どれかが0だと，その場合を省いたモデルでも通ってしまう）
theory.seen = { fixed = 0, group = 0, overhang = 0, floor = 0, clamped = 0, jump = 0, lines = 0,
                parref = 0, block = 0 }

local EPS = 2   -- 丸めで一定の大きさをわずかに超えたものを，超えたとみなさない

-- 手順「横罫線とのアキを設定した行」．
--   L[i]：セルの範囲 et，eb．字を含むか glyph．いまの中心 kappa．段落の行 yt，yb
--   h0，d0：行のセルが出そろった時点の行
-- 戻り値：行の高さと深さ，セルごとの動かした量
local function row_sep(S, L, h0, d0, alpha, beta, ga, gb, mode)
  local hs, ds = S.hs, S.ds
  local Ts = hs + ds
  local half = (Ts - (S.p + S.q)) // 2        -- 行間の半分
  local omega = S.omega or 0
  local u = {}
  for i = 1, #L do u[i] = 0 end
  -- 行のいちばん上の行といちばん下の行
  local yt, yb = 0, 0
  for _, t in ipairs(L) do
    if t.yt > yt then yt = t.yt end
    if t.yb < yb then yb = t.yb end
  end
  if yb < 0 or yt > 0 then theory.seen.lines = theory.seen.lines + 1 end
  -- 定義：一定の高さR，一定の大きさZ，収まる側の余白μ
  local Rp = math.max(hs, yt + hs - half + alpha)
  local Rm = math.max(ds, -yb + ds - half + beta)
  local Zp = yt + hs - half + omega
  local Zm = -yb + ds - half + omega
  local mup = math.max(0, math.min(Rp - Zp, ga))
  local mum = math.max(0, math.min(Rm - Zm, gb))
  if Rp > hs and yt == 0 then theory.seen.floor = theory.seen.floor + 1 end
  if ga > Rp - Zp and omega > 0 then theory.seen.jump = theory.seen.jump + 1 end
  for _, t in ipairs(L) do
    if t.et and omega > 0 and (t.et > Zp - omega + EPS or -t.eb > Zm - omega + EPS)
       and t.et <= Zp + EPS and -t.eb <= Zm + EPS then
      theory.seen.overhang = theory.seen.overhang + 1
    end
  end
  -- 動かさないセルが求める行
  local function fixed(only)
    local H, D = math.max(h0, Rp), math.max(d0, Rm)
    for _, t in ipairs(L) do
      if t.et and (only == nil or not t.moving) then
        if t.et > Zp + EPS and t.et + ga > H then H = t.et + ga end
        if -t.eb > Zm + EPS and -t.eb + gb > D then D = -t.eb + gb end
      end
    end
    return H, D
  end
  -- 手順1：何も動かさないときの行
  local H1, D1 = fixed(nil)
  if mode ~= "all" and H1 + D1 <= Ts + TOL then return H1, D1, u end
  -- 手順2：動かすまとまり
  local groups = {}
  if S.baseline == "cell" then
    for i, t in ipairs(L) do
      if t.kappa and t.et then
        t.moving = true
        groups[#groups + 1] = { idx = { i }, kappa = t.kappa, Ep = t.et, Em = t.eb,
                                yt = t.yt, yb = t.yb }
      end
    end
  else
    local g = { idx = {}, yt = 0, yb = 0 }
    for i, t in ipairs(L) do
      if t.glyph then
        g.idx[#g.idx + 1] = i
        if not g.kappa then g.kappa = t.kappa end
        if t.et then
          if not g.Ep or t.et > g.Ep then g.Ep = t.et end
          if not g.Em or t.eb < g.Em then g.Em = t.eb end
        end
        if t.yt > g.yt then g.yt = t.yt end
        if t.yb < g.yb then g.yb = t.yb end
      end
    end
    if g.kappa and g.Ep then
      for _, i in ipairs(g.idx) do L[i].moving = true end
      groups[1] = g
    end
  end
  -- 手順3：動かさないセルと，一定の高さ
  local H, D = fixed(true)
  if H > math.max(h0, Rp) or D > math.max(d0, Rm) then theory.seen.fixed = theory.seen.fixed + 1 end
  -- 手順4：まとまりが収まるだけの大きさ
  local e = 0
  for _, g in ipairs(groups) do
    local over = (2 * (g.Ep - g.kappa) > 2 * Zp - (hs - ds) + 2 * EPS)
              or (2 * (g.kappa - g.Em) > 2 * Zm + (hs - ds) + 2 * EPS)
    g.mp = over and ga or mup
    g.mm = over and gb or mum
    local need = (g.Ep - g.Em) + g.mp + g.mm - (H + D)
    if need > e then e = need end
  end
  if e > 0 then
    theory.seen.group = theory.seen.group + 1
    H, D = H + e // 2, D + (e - e // 2)
  end
  -- 手順5：収まる範囲で，行の中央へ寄せる
  local tau = ((H + D) > Ts + TOL) and mid(H, D) or mid(hs, ds)
  for _, g in ipairs(groups) do
    local want = tau - (g.yt + g.yb) // 2 - g.kappa
    local v = clamp(want, -D + g.mm - g.Em, H - g.mp - g.Ep)
    if v ~= want then theory.seen.clamped = theory.seen.clamped + 1 end
    for _, i in ipairs(g.idx) do u[i] = v end
  end
  return H, D, u
end

-- 行の処理のモデル．
--   S.hs，S.ds：支柱の高さと深さ
--   S.p，S.q：地のボディーの高さと深さ
--   S.delta：マクロの層の動かす量
--   S.sep：rulesepの決め方（"none"，"dim"，"halfleading"，"linegap"），S.alpha，S.beta
--   S.omega：はみ出してよい量（overhang）．S.gamma：最小距離（inksep．なければrulesepからoverhangを引いた量）
--   S.baseline："row"か"cell"．S.percell，S.tall
--   cells[i]：{kind="ja", p=，q=，inkh=，inkd=}（その大きさのボディーと，インク境界）
--            {kind="al", inkh=，inkd=}（和文でない字）
--            {kind="par", lines=，skip=，align=，last=}（p列かb列の，地のフォントの段落．
--              lastは，最終行にある和文でない字）
--            {kind="box", H=，D=}（字を含まない箱）
-- 戻り値：行の高さと深さ，セルごとの動かした量u（上が正）
function theory.row(S, cells)
  local delta = S.delta
  -- マクロの層の後の，セルの範囲（字はδだけ下がる．箱は動かない）
  local h, d = S.hs, S.ds
  local L = {}
  for i, c in ipairs(cells) do
    local t = { yt = 0, yb = 0 }
    if c.kind == "ja" then
      t.glyph = true
      t.et, t.eb = c.p - delta, -c.q - delta          -- 測る範囲：ボディー
      t.ct, t.cb = c.inkh - delta, -c.inkd - delta    -- 動く範囲：インク境界
      t.kappa = mid(c.p, c.q) - delta                 -- いまの中心
      -- TeXが決める行の大きさ：字を含む箱の高さと深さ
      if c.p - delta > h then h = c.p - delta end
      if c.q + delta > d then d = c.q + delta end
    elseif c.kind == "al" then
      t.glyph = true
      t.et, t.eb = c.inkh - delta, -c.inkd - delta    -- 測る範囲：インク境界
      t.ct, t.cb = t.et, t.eb
      if t.et > h then h = t.et end
      if -t.eb > d then d = -t.eb end
    elseif c.kind == "par" then
      -- 1行目はセルのベースラインに，最終行はその drop 下にある．
      -- 箱の外形は，1行目の支柱の高さから，最終行の支柱の深さまで
      local drop = (c.lines - 1) * c.skip
      t.glyph = true
      t.kappa = mid(S.p, S.q) - delta                 -- 行のベースラインから測った，和文の中心
      -- 最終行の下端．和文だけならボディー，和文でない字があればそのインク境界との深いほう
      local low = S.q
      if c.last and c.last.inkd > low then low = c.last.inkd end
      if c.nostrut then
        -- \parbox[t]：支柱がない．箱の外形は，1行目のボディーの上端から最終行のボディーの下端まで
        t.et, t.eb = S.p - delta, -drop - low - delta
        t.ct, t.cb = t.et, t.eb
        t.yb = -drop
        if t.et > h then h = t.et end
        if -t.eb > d then d = -t.eb end
      elseif c.align == "b" then
        -- b列：最終行がセルのベースラインに，1行目はその drop 上にある
        t.et, t.eb = drop + S.p - delta, -low - delta
        t.ct, t.cb = drop + S.hs, -S.ds
        t.yt = drop
        if drop + S.hs > h then h = drop + S.hs end
      else
        t.et, t.eb = S.p - delta, -drop - low - delta   -- 測る範囲：支柱を除く
        t.ct, t.cb = S.hs, -(drop + S.ds)               -- 動く範囲：箱の外形
        t.yb = -drop
        if drop + S.ds > d then d = drop + S.ds end
      end
    else
      t.et, t.eb = c.H, -c.D
      t.ct, t.cb = c.H, -c.D
      if c.H > h then h = c.H end
      if c.D > d then d = c.D end
    end
    L[i] = t
  end
  local h0, d0 = h, d
  local u = {}
  for i = 1, #L do u[i] = 0 end
  local mode
  if S.sep ~= "none" or S.gamma or S.percell then mode = "all"
  elseif S.tall then mode = "tall" else mode = "off" end
  if mode == "off" then return h, d, u, L end
  -- 横罫線とのアキ
  local alpha, beta = S.alpha or 0, S.beta or 0
  if S.sep == "halfleading" or S.sep == "linegap" then
    local leading = (S.hs + S.ds) - (S.p + S.q)
    alpha = (S.sep == "halfleading") and (leading // 2) or leading
    if alpha < 0 then alpha = 0 end
    beta = alpha
  end
  -- 最小距離の指定がなければ，アキからはみ出してよい量を引いた量
  local omega = S.omega or 0
  local ga = S.gamma or math.max(0, alpha - omega)
  local gb = S.gamma or math.max(0, beta - omega)
  if alpha > 0 or beta > 0 or ga > 0 or gb > 0 then
    local H, D, v = row_sep(S, L, h0, d0, alpha, beta, ga, gb, mode)
    return H, D, v, L
  end
  -- 手順「アキを設定していない行」
  local tall = (h + d) > (S.hs + S.ds) + TOL
  if mode ~= "all" and not tall then return h, d, u, L end
  local target = tall and mid(h, d) or mid(S.hs, S.ds)
  if S.baseline == "cell" then
    for i, t in ipairs(L) do
      if t.kappa then
        u[i] = clamp(target - (t.yt + t.yb) // 2 - t.kappa, -d - t.cb, h - t.ct)
        if u[i] ~= 0 and (t.yt ~= 0 or t.yb ~= 0) then theory.seen.block = theory.seen.block + 1 end
      end
    end
  else
    local cur
    local lo, hi = -math.huge, math.huge
    local yt, yb = 0, 0
    for _, t in ipairs(L) do
      if t.glyph then
        if not cur then cur = t.kappa end
        if t.yt > yt then yt = t.yt end
        if t.yb < yb then yb = t.yb end
        if h0 - t.ct < hi then hi = h0 - t.ct end
        if -d0 - t.cb > lo then lo = -d0 - t.cb end
      end
    end
    if cur then
      local v = clamp(target - (yt + yb) // 2 - cur, lo, hi)
      if v ~= 0 and (yt ~= 0 or yb ~= 0) then theory.seen.block = theory.seen.block + 1 end
      for i, t in ipairs(L) do if t.glyph then u[i] = v end end
    end
  end
  return h, d, u, L
end

local function pt(sp) return string.format("%.5fpt", sp / 65536) end

-- 予測と実測を比べる
function theory.expect(label, got, want, tol)
  theory.count = theory.count + 1
  tol = tol or 3
  if got == nil or math.abs(got - want) > tol then
    theory.ng = theory.ng + 1
    texio.write_nl("[THEORY] " .. label .. "：実測 " .. (got and pt(got) or "なし")
      .. "，モデル " .. pt(want) .. "   <-- NG")
  else
    texio.write_nl("[THEORY] " .. label .. "：" .. pt(got))
  end
end

function theory.finish()
  local names = { fixed = "動かさないセルが行を伸ばした", group = "動かすまとまりが行を伸ばした",
                  overhang = "はみ出してよい量の中に収まった", floor = "一定の高さが支柱より大きい",
                  parref = "段落の和文を基準にして動かした", block = "アキを設定していない行で，段落のまとまりの中央を寄せた",
                  clamped = "寄せる量を範囲に詰めた", jump = "最小距離が余白より大きい",
                  lines = "段落のあるセル" }
  for _, k in ipairs({ "fixed", "group", "overhang", "floor", "clamped", "jump", "lines",
                       "parref", "block" }) do
    texio.write_nl("[THEORY] " .. names[k] .. "：" .. theory.seen[k] .. "件")
    if theory.seen[k] == 0 then
      theory.ng = theory.ng + 1
      texio.write_nl("[THEORY] " .. names[k] .. "行がない（確かめていないことになる）   <-- NG")
    end
  end
  texio.write_nl("[THEORY] ======== " .. theory.count .. "件，NG = " .. theory.ng .. " ========")
  texio.write_nl("[THEORY] RESULT: " .. (theory.ng == 0 and "PASS" or ("FAIL (" .. theory.ng .. ")")))
end

-- 箱の中の字の，インク境界の高さと深さの最大（ずらしを含む）
function theory.ink(boxnum)
  local GLYPH, HLIST, VLIST = node.id("glyph"), node.id("hlist"), node.id("vlist")
  local H, D = 0, 0
  local function w(n, off)
    while n do
      if n.id == GLYPH then
        local y = (n.yoffset or 0) + off
        if n.height + y > H then H = n.height + y end
        if n.depth - y > D then D = n.depth - y end
      elseif n.id == HLIST then w(n.head, off - (n.shift or 0)) end
      n = n.next
    end
  end
  w(tex.box[boxnum].head, 0)
  return H, D
end

--------------------------------------------------------------------
-- 09-theory.texから呼ぶ部分
--------------------------------------------------------------------
theory.ja = {}

-- ボディー（箱の高さと深さ）とインク境界を覚える
function theory.defja(key, p, q, boxnum)
  local H, D = theory.ink(boxnum)
  theory.ja[key] = { kind = "ja", p = p, q = q, inkh = H, inkd = D }
end

function theory.box(H, D)
  return { kind = "box", H = tex.sp(H), D = tex.sp(D) }
end

-- 和文でない字のインク境界を覚える
theory.al = {}
function theory.defal(key, boxnum)
  local H, D = theory.ink(boxnum)
  theory.al[key] = { kind = "al", inkh = H, inkd = D }
end

-- 地のフォントの段落（lines行．行送りskip）．alignは"p"か"b"．
-- lastは，最終行にある和文でない字（theory.alの値）
function theory.par(lines, skip, align, last)
  return { kind = "par", lines = lines, skip = skip, align = align or "p", last = last,
           nostrut = (align == "t") }
end

-- 1行の表について，モデルの予測と実測を比べる
--   S：モデルへの入力（hs，ds，p，q，deltatex，sep，alpha，beta，baseline，percell，tall，enabled）
function theory.case(label, S, cells)
  local r = jcmdoc.data[label] and jcmdoc.data[label].r[1]
  if not r then
    theory.ng = theory.ng + 1
    texio.write_nl("[THEORY] " .. label .. "：行がない   <-- NG")
    return
  end
  S.sep = S.sep or "none"
  S.baseline = S.baseline or "row"
  if S.tall == nil then S.tall = true end
  -- 命題：動かす量
  local dm = theory.delta(S.p, S.q, S.hs, S.ds)
  theory.expect(label .. " δ", S.deltatex, dm, 1)
  S.delta = S.deltatex
  local h, d, u, L = theory.row(S, cells)
  theory.expect(label .. " 行の高さ", r.ht, h)
  theory.expect(label .. " 行の深さ", r.dp, d)
  -- 和文のセルが1つもなく，段落の和文が基準になる行
  local onlypar, haspar = true, false
  for _, c in ipairs(cells) do
    if c.kind == "ja" then onlypar = false end
    if c.kind == "par" then haspar = true end
  end
  for i, c in ipairs(cells) do
    local m = r.c[i]
    if c.kind == "ja" then
      theory.expect(label .. " セル" .. i .. "のベースライン", m and m.base, -S.delta + u[i])
      theory.expect(label .. " セル" .. i .. "のボディーの上端", m and m.jbt, c.p - S.delta + u[i])
    elseif c.kind == "par" then
      -- 段落の箱は，外形ごと動く
      theory.expect(label .. " セル" .. i .. "の段落の箱の上端", m and m.et, L[i].ct + u[i])
      if onlypar and u[i] ~= 0 then theory.seen.parref = theory.seen.parref + 1 end
    end
  end
  return h, d, u
end

return theory
