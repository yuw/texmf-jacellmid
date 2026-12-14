-- jacellmid-doc.lua：jacellmidの説明書の共通部品（見本の表を組んだあとで測る）
--
-- Copyright (c) 2026 Yuwsuke Kieda
-- MIT License．全文はリポジトリのLICENSEにある．
-- <https://github.com/yuw/texmf-jacellmid>
--
-- 説明書に書く寸法は，手で打たずに，文書を組むたびにここで測って出す．
-- 測った値は「jcmdoc: 名前 式 = 値」としてログにも書く．
-- 文に書いた値と測った値を比べる\jcmdexpect が食い違うと，ログに
-- 「jcmdoc: MISMATCH」と書く（./run.sh docがこれを見て失敗にする）．
--
-- 座標の約束：
--   * 縦位置yは，表（行の並び）の上端から下向きに測る（sp）
--   * 行やセルの中の量は，その行のベースラインから上向きに測る（sp）

jcmdoc = jcmdoc or {}

local HLIST = node.id("hlist")
local VLIST = node.id("vlist")
local GLYPH = node.id("glyph")
local RULE  = node.id("rule")
local GLUE  = node.id("glue")
local KERN  = node.id("kern")
local DISC  = node.id("disc")
local MATH  = node.id("math")
local RUNNING = -1073741824

-- 組み上がった表では，行のhlistにalignment，セルのhlistにcellのsubtypeが付く
local ALIGN, CELL
for k, v in pairs(node.subtypes("hlist")) do
  if v == "alignment" then ALIGN = k elseif v == "cell" then CELL = k end
end

jcmdoc.data = {}

local function is_ja(c)
  if not c then return false end
  return (c >= 0x3000 and c <= 0x303F)
      or (c >= 0x3040 and c <= 0x30FF)
      or (c >= 0x3400 and c <= 0x4DBF)
      or (c >= 0x4E00 and c <= 0x9FFF)
      or (c >= 0xFF00 and c <= 0xFFEF)
end

-- 和文のボディー（JFMの高さと深さ．そのフォントの大きさを掛けた値）
local function embox(g)
  local t = luatexja and luatexja.jfont and luatexja.jfont.font_metric_table
  local fmt = t and t[g.font]
  if not fmt or not fmt.char_type then return nil end
  local ct = fmt.chars and fmt.chars[g.char] or 0
  local m = fmt.char_type[ct] or fmt.char_type[0]
  if not m or not m.height then return nil end
  return m
end

-- 組まれた箱の中でのグルーの長さ
local function gluew(g, parent)
  local w = g.width or 0
  if parent and parent.glue_set and parent.glue_set ~= 0 then
    if parent.glue_sign == 1 and g.stretch_order == parent.glue_order then
      w = w + g.stretch * parent.glue_set
    elseif parent.glue_sign == 2 and g.shrink_order == parent.glue_order then
      w = w - g.shrink * parent.glue_set
    end
  end
  return math.floor(w + 0.5)
end

-- 横の並びの要素の幅
local function hwidth(n, parent)
  if n.id == HLIST or n.id == VLIST or n.id == GLYPH then return n.width
  elseif n.id == RULE then return (n.width == RUNNING) and 0 or n.width
  elseif n.id == GLUE then return gluew(n, parent)
  elseif n.id == KERN then return n.kern
  elseif n.id == MATH then return n.surround or 0
  elseif n.id == DISC then
    local w, m = 0, n.replace
    while m do w = w + hwidth(m, nil); m = m.next end
    return w
  end
  return 0
end

-- 縦の並びの要素の高さ（高さ＋深さ）
local function vsize(n, parent)
  if n.id == HLIST or n.id == VLIST then return n.height + n.depth
  elseif n.id == RULE then
    local h = (n.height == RUNNING) and 0 or n.height
    local d = (n.depth == RUNNING) and 0 or n.depth
    return h + d
  elseif n.id == GLUE then return gluew(n, parent)
  elseif n.id == KERN then return n.kern
  end
  return 0
end

-- 行の並び（alignmentのhlistを子に持つvlist）を探す．
-- 箱bの基準点は(x, y)．yは外側の箱の上端から下向きに測ったベースラインの位置
local function find_rows(b, x, y)
  if b.id == VLIST then
    local n = b.head
    while n do
      if n.id == HLIST and n.subtype == ALIGN then return b, x, y end
      n = n.next
    end
    local cy = y - b.height
    n = b.head
    while n do
      if n.id == HLIST or n.id == VLIST then
        local r, rx, ry = find_rows(n, x + (n.shift or 0), cy + n.height)
        if r then return r, rx, ry end
      end
      cy = cy + vsize(n, b)
      n = n.next
    end
  elseif b.id == HLIST then
    local cx = x
    local n = b.head
    while n do
      if n.id == HLIST or n.id == VLIST then
        local r, rx, ry = find_rows(n, cx, y + (n.shift or 0))
        if r then return r, rx, ry end
      end
      cx = cx + hwidth(n, b)
      n = n.next
    end
  end
end

-- 累積のずらし量offsetが，ベースラインの上のものか（上付きなどでないか）．
-- 0か，マクロ層のずらし量δに等しいもの（数式の中の和文は箱ごとδだけ下がる）
local function on_baseline(offset)
  local d = (jacellmid and jacellmid.delta) or 0
  return math.abs(offset) <= 1 or math.abs(offset + d) <= 1
end

-- セルの中を調べる．
--   head   並びの先頭
--   parent その並びを持つ箱（グルーの長さを求めるため）
--   x      並びの左端（表の左端から）
--   off    その並びのベースラインの，行のベースラインからの高さ（上が正）
--   c      結果を入れる表
--   top    セルの直下の並びか（最小距離の測り方は直下だけを見る）
local scan

-- 縦に積まれた中身（vlist v．そのベースラインの高さがo）：
-- 子ごとにベースラインの高さを求めて中を調べる
local function vscan(v, x, o, c)
  local pos, m = 0, v.head
  while m do
    if m.id == HLIST or m.id == VLIST then
      local b = o + v.height - pos - m.height
      if m.id == HLIST then scan(m.head, m, x + (m.shift or 0), b, c, false)
      else vscan(m, x + (m.shift or 0), b, c) end
    end
    pos = pos + vsize(m, v)
    m = m.next
  end
end

scan = function(head, parent, x, off, c, top)
  local function ext(t, b)
    if c.et == nil or t > c.et then c.et = t end
    if c.eb == nil or b < c.eb then c.eb = b end
  end
  local function ink(t, b)
    if c.it == nil or t > c.it then c.it = t end
    if c.ib == nil or b < c.ib then c.ib = b end
  end
  local cx = x
  local n = head
  while n do
    if n.id == GLYPH then
      local y = (n.yoffset or 0) + off
      ink(n.height + y, -n.depth + y)
      c.nglyph = (c.nglyph or 0) + 1
      if c.base == nil and on_baseline(off) then c.base = y end
      local m = is_ja(n.char) and embox(n) or nil
      if m and c.jac == nil and on_baseline(off) then
        c.jbt = m.height + y
        c.jbb = -m.depth + y
        c.jac = (m.height - m.depth) / 2 + y
        c.jx, c.jw = cx, n.width
        -- その字のインク境界（上端，下端，中央）
        c.jit, c.jib = n.height + y, -n.depth + y
        c.jic = (n.height - n.depth) / 2 + y
      end
      if top then
        if m then ext(m.height + y, -m.depth + y)
        else ext(n.height + y, -n.depth + y) end
      end
    elseif n.id == HLIST then
      local o = off - (n.shift or 0)
      if top then ext(n.height + o, -n.depth + o) end
      scan(n.head, n, cx, o, c, false)
    elseif n.id == VLIST then
      local o = off - (n.shift or 0)
      if top then ext(n.height + o, -n.depth + o) end
      vscan(n, cx, o, c)
    elseif n.id == DISC then
      scan(n.replace, parent, cx, off, c, top)
    end
    cx = cx + hwidth(n, parent)
    n = n.next
  end
end

-- 組んだ箱boxnumの中の表を測り，nameの名前で覚える
function jcmdoc.analyze(boxnum, name)
  local outer = tex.box[boxnum]
  local res = { r = {}, rules = {}, pitch = {},
                wd = outer.width, boxht = outer.height, boxdp = outer.depth }
  jcmdoc.data[name] = res
  local v, vx, vy = find_rows(outer, 0, outer.height)
  if not v then
    texio.write_nl("log", "jcmdoc: MISMATCH " .. name .. "：表が見つからない")
    return
  end
  res.ox, res.oy = vx, vy - v.height
  res.total = v.height + v.depth
  local y = 0
  local n = v.head
  while n do
    if n.id == RULE then
      local s = vsize(n, v)
      res.rules[#res.rules + 1] = { top = y, bot = y + s, mid = y + s / 2, th = s }
      y = y + s
    elseif n.id == HLIST and n.subtype == ALIGN then
      local row = { top = y, ht = n.height, dp = n.depth, base = y + n.height,
                    bot = y + n.height + n.depth, tot = n.height + n.depth,
                    center = (n.height - n.depth) / 2, wd = n.width, c = {} }
      local cx, m = n.shift or 0, n.head
      while m do
        if m.id == HLIST or m.id == VLIST then
          local c = { x = cx, wd = m.width }
          if m.id == HLIST then scan(m.head, m, cx, 0, c, true) end
          if c.jac then
            c.diff = c.jac - row.center
            c.bty, c.bby = row.base - c.jbt, row.base - c.jbb
          end
          for _, k in ipairs({ "it", "et" }) do
            if c[k] and (row[k] == nil or c[k] > row[k]) then row[k] = c[k] end
          end
          for _, k in ipairs({ "ib", "eb" }) do
            if c[k] and (row[k] == nil or c[k] < row[k]) then row[k] = c[k] end
          end
          row.c[#row.c + 1] = c
        end
        cx = cx + hwidth(m, n)
        m = m.next
      end
      -- 行の端から中身まで：インク境界（ink）と，最小距離の測り方（ext）
      if row.it then
        row.inkup, row.inkdn = row.ht - row.it, row.dp + row.ib
        row.ity, row.iby = row.base - row.it, row.base - row.ib
      end
      if row.et then row.extup, row.extdn = row.ht - row.et, row.dp + row.eb end
      res.r[#res.r + 1] = row
      y = y + row.tot
    else
      y = y + vsize(n, v)
    end
    n = n.next
  end
  for i = 1, #res.r - 1 do
    res.pitch[i] = res.r[i + 1].base - res.r[i].base
  end
end

local function fmt(sp, digits)
  local s = string.format("%." .. (digits or 3) .. "f", sp / 65536)
  if tonumber(s) == 0 then s = s:gsub("^%-", "") end
  return s
end

-- nameの表について，式exprの値（sp）を求める．
-- 式の中では，r（行），rules（横罫線），pitch（行送り），total（表の高さ）などが使える
local function eval(name, expr)
  local d = jcmdoc.data[name]
  if not d then return nil, "測っていない名前" end
  local env = setmetatable({
    r = d.r, rules = d.rules, pitch = d.pitch, total = d.total, wd = d.wd,
    boxht = d.boxht, boxdp = d.boxdp,
    n = function(t) return #t end,
    D = function(name) return jcmdoc.data[name] end,   -- ほかの名前で測った表
    max = math.max, min = math.min, abs = math.abs,
    pt = function(x) return x * 65536 end,
  }, { __index = function() return nil end })
  local f, err = load("return " .. expr, "expr", "t", env)
  if not f then return nil, err end
  local ok, v = pcall(f)
  if not ok then return nil, v end
  if type(v) ~= "number" then return nil, "数でない" end
  return v
end

-- 文書に書く形にする：負の符号は数式のマイナスにする
local function typeset(s)
  if s:sub(1, 1) == "-" then return "\\ensuremath{-}" .. s:sub(2) end
  return s
end

-- 単位を付ける：数と単位の間に細いアキ（TeXの \, ）を入れる．手で書く「10\,pt」と同じ形にする
local function with_unit(s, unit)
  if unit and unit ~= "" then return s .. "\\," .. unit end
  return s
end

-- 文書に値を書く
function jcmdoc.val(name, expr, digits, unit)
  local v, err = eval(name, expr)
  if not v then
    texio.write_nl("log", "jcmdoc: MISMATCH " .. name .. " " .. expr .. "：" .. tostring(err))
    tex.sprint("??")
    return
  end
  local s = fmt(v, digits)
  texio.write_nl("log", "jcmdoc: " .. name .. " " .. expr .. " = " .. s .. "pt")
  tex.sprint(with_unit(typeset(s), unit))
end

-- TeXの寸法（sp）を書く
function jcmdoc.dim(sp, digits, unit)
  tex.sprint(with_unit(typeset(fmt(sp, digits)), unit))
end

-- TeXの寸法を文字列のまま書く（.datに書き出すとき）
function jcmdoc.rawdim(sp, digits, unit)
  tex.sprint(-2, fmt(sp, digits) .. (unit or ""))
end

-- 値を文字列のまま書く（.datに書き出すとき．負の符号はそのまま）
function jcmdoc.raw(name, expr, digits, unit)
  local v = eval(name, expr)
  tex.sprint(-2, (v and fmt(v, digits) or "??") .. (unit or ""))
end

-- 測った値が，期待する値（sp）と合っているかを確かめる（何も出力しない）
function jcmdoc.expect(name, expr, expected, tol)
  local v, err = eval(name, expr)
  tol = tol or 131
  if not v then
    texio.write_nl("log", "jcmdoc: MISMATCH " .. name .. " " .. expr .. "：" .. tostring(err))
  elseif math.abs(v - expected) > tol then
    texio.write_nl("log", "jcmdoc: MISMATCH " .. name .. " " .. expr .. " = " .. fmt(v, 5)
      .. "pt，期待 " .. fmt(expected, 5) .. "pt")
  else
    texio.write_nl("log", "jcmdoc: ok " .. name .. " " .. expr .. " = " .. fmt(v, 5) .. "pt")
  end
end

-- 拡大図に重ねる線を，TikZの命令として出す（座標の単位はpt，縦は下向き）
--   行の中央（破線），和文のボディー（細い枠）とその中央（短い線）
function jcmdoc.overlay(name, scale, what)
  local d = jcmdoc.data[name]
  if not d or not d.ox then return end
  what = what or "center,body"
  local function X(x) return string.format("%.3f", (d.ox + x) / 65536 * scale) end
  local function Y(y) return string.format("%.3f", (d.oy + y) / 65536 * scale) end
  local out = {}
  for _, row in ipairs(d.r) do
    if what:find("base", 1, true) then
      out[#out + 1] = "\\draw[jcmd base] (" .. X(0) .. "," .. Y(row.base) .. ") -- ("
        .. X(row.wd) .. "," .. Y(row.base) .. ");"
    end
    if what:find("center", 1, true) then
      local yc = row.base - row.center
      out[#out + 1] = "\\draw[jcmd rowcenter] (" .. X(0) .. "," .. Y(yc) .. ") -- ("
        .. X(row.wd) .. "," .. Y(yc) .. ");"
    end
    if what:find("body", 1, true) then
      for _, c in ipairs(row.c) do
        if c.jac then
          out[#out + 1] = "\\draw[jcmd body] (" .. X(c.jx) .. "," .. Y(c.bty) .. ") rectangle ("
            .. X(c.jx + c.jw) .. "," .. Y(c.bby) .. ");"
          local yc = row.base - c.jac
          out[#out + 1] = "\\draw[jcmd bodycenter] (" .. X(c.jx) .. "," .. Y(yc) .. ") -- ("
            .. X(c.jx + c.jw) .. "," .. Y(yc) .. ");"
        end
      end
    end
    if what:find("ink", 1, true) then
      for _, c in ipairs(row.c) do
        if c.jac then
          out[#out + 1] = "\\draw[jcmd ink] (" .. X(c.jx) .. "," .. Y(row.base - c.jit)
            .. ") rectangle (" .. X(c.jx + c.jw) .. "," .. Y(row.base - c.jib) .. ");"
          local yc = row.base - c.jic
          out[#out + 1] = "\\draw[jcmd inkcenter] (" .. X(c.jx) .. "," .. Y(yc) .. ") -- ("
            .. X(c.jx + c.jw) .. "," .. Y(yc) .. ");"
        end
      end
    end
  end
  tex.print(out)
end

return jcmdoc
