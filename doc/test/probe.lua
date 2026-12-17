-- probe.lua --- 組み上がったボックスのノードをダンプして，
--               行とセルの実際の寸法・位置を調べるための道具．
--
-- 使い方（TeX側）:
--
--     \directlua{dofile("probe.lua")}
--     \setbox0\hbox{\begin{tabular}{|c|c|}\hline 和文 & Latin \\\hline\end{tabular}}
--     \directlua{probe.subtypes()}     % subtype名の対応表を出す
--     \directlua{probe.dump(0)}        % box0をダンプ
--     \copy0
--
-- 方針: subtypeの番号はハードコードしない．
--       実行時にnode.subtypes()から引く．番号はLuaTeXのバージョンで
--       変わりうるため．

probe = probe or {}

local HLIST = node.id("hlist")
local VLIST = node.id("vlist")
local GLYPH = node.id("glyph")
local RULE  = node.id("rule")
local GLUE  = node.id("glue")
local KERN  = node.id("kern")

-- sp -> ptの文字列
local function pt(sp)
  if sp == nil then return "nil" end
  return string.format("%.3fpt", sp / 65536)
end

-- subtype名の対応表を安全に取る
local function subtype_table(id)
  local ok, t = pcall(node.subtypes, node.type(id))
  if ok and type(t) == "table" then return t end
  return nil
end

local hlist_sub = subtype_table(HLIST)
local vlist_sub = subtype_table(VLIST)

local function subtype_name(n)
  local t = (n.id == HLIST and hlist_sub) or (n.id == VLIST and vlist_sub) or nil
  if t and t[n.subtype] then
    return string.format("%s(%d)", t[n.subtype], n.subtype)
  end
  return tostring(n.subtype)
end

--- hlist / vlistのsubtype名の一覧を出す．
--- alignment / cellに相当する名前を確かめるためのもの．
function probe.subtypes()
  texio.write_nl("[PROBE] ---- hlist subtypes ----")
  if hlist_sub then
    for k, v in pairs(hlist_sub) do
      texio.write_nl(string.format("[PROBE]   %s = %s", tostring(k), tostring(v)))
    end
  else
    texio.write_nl("[PROBE]   (node.subtypesが使えない．LuaTeXのマニュアルを確認すること)")
  end
  texio.write_nl("[PROBE] ---- vlist subtypes ----")
  if vlist_sub then
    for k, v in pairs(vlist_sub) do
      texio.write_nl(string.format("[PROBE]   %s = %s", tostring(k), tostring(v)))
    end
  end
end

-- 和文かどうかの判定（probe用の粗い判定で十分）．
-- CJK統合漢字/ひらがな/カタカナ/CJK記号/全角形．
local function is_ja(c)
  if not c then return false end
  return (c >= 0x3000 and c <= 0x303F)      -- CJKの記号・句読点
      or (c >= 0x3040 and c <= 0x30FF)      -- ひらがな・カタカナ
      or (c >= 0x3400 and c <= 0x4DBF)      -- 拡張A
      or (c >= 0x4E00 and c <= 0x9FFF)      -- 統合漢字
      or (c >= 0xFF00 and c <= 0xFFEF)      -- 半角・全角形
end

-- ノード列の中の「インク境界の上端・下端」を，そのリストのローカル座標で求める．
-- 和文の視覚的中心を出すために使う．
-- 戻り値: top, bottom（ベースラインを0とし，上を正とするsp値）．
-- 中身が空ならnil, nil
--
-- opts.skip_struts :幅ゼロのrule（\@arstrutなど）を無視する．
--   既定でこれを無効にすると，行ストラットが必ず最大になるので
--   ink centerが常に行の中心と一致し，測定の意味がなくなる．
-- opts.ja_only     :和文グリフだけを見る．
-- opts.boxes       :入れ子のhlist/vlistもインク境界として数える．
--
-- 注意: baselineshiftはglyphのyoffsetとして実現される．
--   n.heightだけを見るとshiftが見えないので，必ずyoffsetを足すこと．
local function ink_extent(head, shift, opts)
  shift = shift or 0
  opts = opts or {}
  local top, bot
  local function acc(t, b)
    if top == nil or t > top then top = t end
    if bot == nil or b < bot then bot = b end
  end
  local n = head
  while n do
    if n.id == GLYPH then
      if not (opts.ja_only and not is_ja(n.char)) then
        local yo = n.yoffset or 0
        acc(n.height + yo - shift, -(n.depth) + yo - shift)
      end
    elseif n.id == RULE then
      -- running dimension (nil/幅が -1073741824)は無視する
      local h, d, w = n.height, n.depth, n.width
      local is_strut = (w == 0)
      if not (opts.skip_struts and is_strut)
         and h and d and h > -1073741824 and d > -1073741824 then
        acc(h - shift, -d - shift)
      end
    elseif n.id == HLIST or n.id == VLIST then
      if opts.boxes then
        local s = n.shift or 0
        acc(n.height - s - shift, -(n.depth) - s - shift)
      end
    end
    n = n.next
  end
  return top, bot
end

local function indent(d) return string.rep("  ", d) end

local INK = { skip_struts = true, boxes = true }
local JA  = { skip_struts = true, ja_only = true }

local function walk(head, depth, maxdepth)
  local n = head
  while n do
    if n.id == HLIST or n.id == VLIST then
      local top, bot = ink_extent(n.head, 0, INK)
      local center = (top and bot) and pt((top + bot) / 2) or "n/a"
      texio.write_nl(string.format(
        "[PROBE] %s%s subtype=%s  ht=%s dp=%s wd=%s shift=%s  boxcenter=%s inkcenter=%s",
        indent(depth),
        node.type(n.id),
        subtype_name(n),
        pt(n.height), pt(n.depth), pt(n.width), pt(n.shift or 0),
        pt((n.height - n.depth) / 2),
        center))
      if depth < maxdepth then
        walk(n.head, depth + 1, maxdepth)
      end
    elseif n.id == GLYPH then
      texio.write_nl(string.format(
        "[PROBE] %sglyph U+%04X  ht=%s dp=%s yoffset=%s%s",
        indent(depth), n.char, pt(n.height), pt(n.depth), pt(n.yoffset or 0),
        is_ja(n.char) and "  [ja]" or ""))
    end
    n = n.next
  end
end

--- ボックスレジスタの中身をダンプする．
--- @param boxnumボックス番号
--- @param maxdepth何段まで潜るか（既定4）
function probe.dump(boxnum, maxdepth)
  maxdepth = maxdepth or 4
  local box = tex.getbox(boxnum)
  if not box then
    texio.write_nl("[PROBE] box " .. tostring(boxnum) .. " is void")
    return
  end
  texio.write_nl("[PROBE] ======== dump of box " .. tostring(boxnum) .. " ========")
  texio.write_nl(string.format(
    "[PROBE] root: ht=%s dp=%s wd=%s", pt(box.height), pt(box.depth), pt(box.width)))
  walk(box.head, 1, maxdepth)
  texio.write_nl("[PROBE] ======== end ========")
end

-- 入れ子のボックスまで潜って和文グリフのインク境界を求める．
-- 座標は呼び出し元のリストのベースラインを0とする．
local function ja_extent_deep(head, offset)
  offset = offset or 0
  local top, bot
  local function acc(t, b)
    if top == nil or t > top then top = t end
    if bot == nil or b < bot then bot = b end
  end
  local n = head
  while n do
    if n.id == GLYPH then
      if is_ja(n.char) then
        local yo = n.yoffset or 0
        acc(n.height + yo + offset, -(n.depth) + yo + offset)
      end
    elseif n.id == HLIST or n.id == VLIST then
      -- hlistの中身は同じベースライン．shiftは下向きが正．
      if n.id == HLIST then
        local t, b = ja_extent_deep(n.head, offset - (n.shift or 0))
        if t then acc(t, b) end
      end
      -- vlistは中身のベースラインが積み上がっていて単純には辿れないので，
      -- ここでは中に入らない（p{}セルの判定は別途考えること）．
    end
    n = n.next
  end
  return top, bot
end

-- 和文グリフのyoffset（= baselineshiftの実現形）を集める．
-- jacellmidは全和文グリフを同量ずらすので，値は1種類になるはず．
local function ja_yoffsets(head, offset, acc)
  offset = offset or 0
  acc = acc or {}
  local n = head
  while n do
    if n.id == GLYPH then
      if is_ja(n.char) then acc[#acc+1] = (n.yoffset or 0) + offset end
    elseif n.id == HLIST then
      ja_yoffsets(n.head, offset - (n.shift or 0), acc)
    end
    n = n.next
  end
  return acc
end

--- 和文の「ボディーの中心」をTeX側から教える．
--- \hbox{漢}の(\ht-\dp)/2をspで渡すこと．
--- グリフノードが持つheight/depthはOpenType実体のインク境界の値なので，
--- これだけではボディーは出せない．
--- なお下のja_embox_centerが使えるときはそちらを優先する．
--- この値はフォントサイズを変えたセルでは合わないため．
--- @param spボディーの中心（和文ベースラインから上向き正，sp）
function probe.set_ja_center(sp)
  probe.ja_center = sp
end

-- そのグリフのフォントにおけるボディーの中心（sp）．
-- LuaTeX-jaのfont_metric_tableにはサイズを掛けた値が入っているので，
-- セルごとにフォントサイズが違っても正しく出る．
local function ja_embox_center(g)
  local t = luatexja and luatexja.jfont and luatexja.jfont.font_metric_table
  if not t then return nil end
  local fmt = t[g.font]
  if not fmt or not fmt.char_type then return nil end
  local ct = fmt.chars and fmt.chars[g.char] or 0
  local m = fmt.char_type[ct] or fmt.char_type[0]
  if not m or not m.height then return nil end
  return (m.height - m.depth) // 2
end

-- セルの中の最初の和文グリフの「いまのボディーの中心」．
-- ベースラインの上にある和文だけを見る（jacellmid.luaのon_baselineと同じ）．
-- 上付きの中の和文（引用番号の全角括弧など）を「セルの和文」として測ると，
-- 正しく組めていてもNGになる．累積シフトが0か，経路Aのずらし量δ
-- （数式の中の和文の箱はδだけ下がる）に等しいものだけを採る．
local function on_baseline(offset)
  local d = (jacellmid and jacellmid.delta) or 0
  return math.abs(offset) <= 1 or math.abs(offset + d) <= 1
end

local function cell_ja_center(head, offset)
  offset = offset or 0
  local n = head
  while n do
    if n.id == GLYPH and is_ja(n.char) and on_baseline(offset) then
      local c = ja_embox_center(n) or probe.ja_center
      if c then return c + (n.yoffset or 0) + offset end
    elseif n.id == HLIST then
      local c = cell_ja_center(n.head, offset - (n.shift or 0))
      if c then return c end
    end
    n = n.next
  end
end

-- 行（hlist subtype=alignment）の中から\@arstrutを探して，その中心を返す．
-- \@arstrutは\unhcopy されているので，行の最初のセルの中に
-- 「幅ゼロ・runningでないht/dpを持つrule」として直接現れる．
-- 罫線なのでbaselineshiftでは動かない．
--
-- 判定の基準を「行ボックスの中心」ではなく「ストラットの中心」にするのが要点．
-- 背の高い内容で行が伸びた場合，行ボックスの中心は
-- 内容の中心であってストラットの中心ではないので，
-- 行ボックスを基準にすると経路Aの限界と実装の誤りが区別できなくなる．
local function row_strut_center(row)
  local function scan(head)
    local n = head
    while n do
      if n.id == RULE and n.width == 0
         and n.height and n.height > -1073741824
         and n.depth and n.depth > -1073741824 then
        return (n.height - n.depth) / 2, n.height + n.depth
      elseif n.id == HLIST and subtype_name(n):match("^cell") then
        local c, t = scan(n.head)
        if c then return c, t end
      end
      n = n.next
    end
  end
  return scan(row.head)
end

--- 判定用:行ストラットの中心と，各セルの和文の中心の差．
--- 実装が正しければ，和文を含むセルについてこの差が0に近づくはず．
--- 2つの基準を両方出す:
---   EMBOX = ボディーの中心（D-1案1）… probe.set_ja_centerが必要
---   INK   = 実際のインク境界の中心（D-1案3）
--- 合否判定はEMBOXで行う（案1を採用しているため）．
--- @param boxnumボックス番号
--- @param tol許容誤差pt（既定0.01pt）．超えたセル数を返す．
--- @param count falseを渡すとNGを総合判定に数えない．
---   「この設定ではずれるのが正しい」ことを示すケース用．
function probe.check(boxnum, tol, countng)
  tol = (tol or 0.01) * 65536
  local box = tex.getbox(boxnum)
  if not box then
    texio.write_nl("[CHECK] box " .. tostring(boxnum) .. " is void")
    return
  end
  local count, bad, tall = 0, 0, 0
  local function rec(head)
    local n = head
    while n do
      if n.id == HLIST or n.id == VLIST then
        if n.id == HLIST and subtype_name(n):match("^alignment") then
          local target, strut_total = row_strut_center(n)
          -- 背の高い行は「行ボックスの中心」が正解．経路Bがここを直す．
          -- 通常の行は「行ストラットの中心」が正解（経路Aの担当）．
          local is_tall = strut_total and (n.height + n.depth) > strut_total + 655
          if is_tall then target = (n.height - n.depth) / 2 end
          local c = n.head
          while c do
            if c.id == HLIST and subtype_name(c):match("^cell") then
              local top, bot = ja_extent_deep(c.head, 0)
              local ys = ja_yoffsets(c.head, 0)
              local emc = cell_ja_center(c.head, 0)
              if top and bot and emc and #ys > 0 and target then
                local y0, uniform = ys[1], true
                for _, y in ipairs(ys) do if y ~= y0 then uniform = false end end
                local inkc = (top + bot) / 2
                local diff = emc - target
                count = count + 1
                if is_tall then tall = tall + 1 end
                if math.abs(diff) > tol then bad = bad + 1 end
                texio.write_nl(string.format(
                  "[CHECK] cell #%d %s=%s EMBOX=%s DIFF=%s (INK diff=%s)%s",
                  count,
                  is_tall and "行中心(tall)" or "strut",
                  pt(target), pt(emc) .. (uniform and "" or " NOT-UNIFORM!"),
                  pt(diff), pt(inkc - target),
                  math.abs(diff) > tol and "   <-- NG" or ""))
              end
            end
            c = c.next
          end
        end
        rec(n.head)
      end
      n = n.next
    end
  end
  texio.write_nl("[CHECK] ======== box " .. tostring(boxnum) .. " ========")
  rec(box.head)
  local counted = (countng ~= false)
  texio.write_nl(string.format(
    "[CHECK] ======== %d cells with ja, %d NG (tol=%.3fpt),うちtall行 %d件%s ========",
    count, bad, tol / 65536, tall,
    counted and "" or "  [このNGは想定どおりなので総合判定に数えない]"))
  if counted then probe.ng = (probe.ng or 0) + bad end
  return bad
end

--------------------------------------------------------------------
-- 幾何の署名（罫線・塗り・列幅が動いていないことの自動判定）
--------------------------------------------------------------------
-- jacellmidは「グリフのyoffsetしか変えない」はずなので，
-- グリフを無視してボックスと罫線だけを辿った署名はON / OFFで完全に一致する．
-- 一致しなければ，行の高さか罫線か塗り範囲のどれかが動いたということ．
-- 互換性の要件は，これでほぼ機械判定できる．

-- 何を不変とみなすか．ノードを片端から並べて比べると，LuaTeX-jaが
-- baselineshiftのときに和文まわりのボックスを組み替える・ずらすぶんが
-- 全部「不一致」になって使いものにならない．それらは動くのが正しい．
--
-- 本当に動いてはいけないのは次の2つだけ:
--   1. ルートボックスのht / dp / wd（= 表が周囲の本文に対して動かないこと）
--   2. 幅のある罫線（幅ゼロでないrule）の**縦位置と寸法**
--      罫線とcolortblの塗りはどちらもruleなので，これ一本で
--      「罫線の位置」と「塗り範囲」の両方を判定できる
-- 加えて，列幅の確認のためにセルhlistの幅も見る．
--
-- 縦位置は，vlistでは子を積み上げ，hlistでは子が同じベースラインに乗る，
-- という規則で求める．tabularのvlistには可変グルーが入らない
-- （\lineskip=\baselineskip=0）ので，グルーの伸縮を考えなくても正確に出る．
--
-- 位置の原点は「いちばん近いvlistの上端」にとる（rootからの通し座標にしない）．
-- 入れ子のtabularや\parbox[c]は，セル内のテキストと一緒に δ だけ動くのが
-- 意図した挙動だから．原点を通しにすると，その意図した移動まで
-- 「罫線が動いた」と誤検出してしまう．内側の表の中で罫線が動いていないことは
-- 内側のvlistを原点にすればちゃんと見える．
--
-- running dimensionのrule（\vline）は親の高さいっぱいに伸びるので，
-- ベースラインが動いても見た目は変わらない．縦位置は記録しない．

local function sig_collect(head, y, out, depth, vertical)
  local n = head
  while n do
    if n.id == HLIST or n.id == VLIST then
      local name = subtype_name(n)
      local s = n.shift or 0
      -- vlistに入るときは原点をそのvlistの上端に取り直す
      local inner_y = (n.id == VLIST) and 0
                   or (vertical and (y + n.height) or (y + s))
      sig_collect(n.head, inner_y, out, depth + 1, n.id == VLIST)
      if name:match("^cell") or name:match("^alignment") then
        out[#out+1] = string.format("%s w%d", name, n.width)
      end
      if vertical then y = y + n.height + n.depth end
    elseif n.id == RULE then
      -- 幅ゼロのruleはインク境界を持たない（\@arstrutやLuaTeX-jaのボディー）．
      -- とくにボディーはbaselineshiftで動くのが正しいので見ない．
      if n.width ~= 0 and n.width > -1073741824 then
        local h = (n.height and n.height > -1073741824) and n.height or nil
        local d = (n.depth  and n.depth  > -1073741824) and n.depth  or nil
        if h == nil and d == nil then
          -- \vline:親の高さいっぱい．縦位置は意味を持たない
          out[#out+1] = string.format("vrule w%d", n.width)
        else
          out[#out+1] = string.format("rule@%d h%s d%s w%d",
            y, tostring(h), tostring(d), n.width)
        end
        if vertical then y = y + (h or 0) + (d or 0) end
      elseif vertical then
        y = y + (n.height or 0) + (n.depth or 0)
      end
    elseif n.id == GLUE and vertical then
      y = y + (n.width or 0)
    elseif n.id == KERN and vertical then
      y = y + (n.kern or 0)
    end
    n = n.next
  end
end

--- ボックスの幾何署名を文字列で返す．
--- 幅のある罫線の縦位置・寸法と，セル／行の幅，ルートの寸法だけを見る．
function probe.signature(boxnum)
  local box = tex.getbox(boxnum)
  if not box then return "(void)" end
  local out = {}
  sig_collect(box.head, box.id == VLIST and 0 or box.height,
              out, 1, box.id == VLIST)
  table.sort(out)
  table.insert(out, 1,
    string.format("root h%d d%d w%d", box.height, box.depth, box.width))
  return table.concat(out, "\n")
end

probe.sigs = probe.sigs or {}

--- 署名を覚える（jacellmid OFFで組んだボックスを渡す）．
function probe.remember(key, boxnum)
  probe.sigs[key] = probe.signature(boxnum)
end

--- 覚えた署名と比べる（同じ表をjacellmid ONで組んだボックスを渡す）．
--- 違っていれば最初の相違行を出してNGを数える．
function probe.compare(key, boxnum)
  local old, new = probe.sigs[key], probe.signature(boxnum)
  if old == nil then
    texio.write_nl("[CHECK] GEOM " .. key .. ": rememberされていません   <-- NG")
    probe.ng = (probe.ng or 0) + 1
    return
  end
  if old == new then
    texio.write_nl("[CHECK] GEOM " .. key .. ":一致（罫線・塗り・列幅は動いていない）")
    return
  end
  probe.ng = (probe.ng or 0) + 1
  texio.write_nl("[CHECK] GEOM " .. key .. ":不一致   <-- NG")
  local a, b = {}, {}
  for l in old:gmatch("[^\n]+") do a[#a+1] = l end
  for l in new:gmatch("[^\n]+") do b[#b+1] = l end
  for i = 1, math.max(#a, #b) do
    if a[i] ~= b[i] then
      texio.write_nl("[CHECK]   OFF: " .. tostring(a[i]))
      texio.write_nl("[CHECK]   ON : " .. tostring(b[i]))
      break
    end
  end
end

--- セルの中のグリフのyoffsetがそろっているかを見る（C-17）．
---
--- probe.checkは「和文の中心が行の中心に来ているか」しか見ないので，
--- 一部のグリフだけ動き損ねた，という壊れ方を拾えない．
--- discノード（ハイフンの行分割候補）の中のグリフがそれにあたる．
---
--- 数えるのは「見える位置にあるグリフ」．discはreplaceの中だけを見る
--- （改行しなければ見えるのはそれだから）．
function probe.same_yoffset(boxnum, key)
  local b = tex.box[boxnum]
  if not b then
    texio.write_nl("[CHECK] YOFF " .. key .. ": boxが空   <-- NG")
    probe.ng = (probe.ng or 0) + 1
    return
  end
  local DISC = node.id("disc")
  local seen = {}          -- yoffset -> そのオフセットを持つ文字
  local function walk(head)
    local n = head
    while n do
      if n.id == node.id("glyph") then
        local y = n.yoffset or 0
        seen[y] = seen[y] or utf8.char(n.char)
      elseif n.id == DISC then
        walk(n.replace)
      elseif n.head then
        walk(n.head)
      end
      n = n.next
    end
  end
  walk(b.head)
  local ys = {}
  for y in pairs(seen) do ys[#ys+1] = y end
  table.sort(ys)
  if #ys <= 1 then
    texio.write_nl("[CHECK] YOFF " .. key .. ":そろっている（"
      .. (#ys == 1 and pt(ys[1]) or "グリフなし") .. "）")
    return
  end
  probe.ng = (probe.ng or 0) + 1
  local parts = {}
  for _, y in ipairs(ys) do
    parts[#parts+1] = string.format("%s(%s)", pt(y), seen[y])
  end
  texio.write_nl("[CHECK] YOFF " .. key .. ":ばらばら "
    .. table.concat(parts, " ") .. "   <-- NG")
end

--- 行の幾何をそのまま出す（\jacellmidsetup の判定用）．
---
--- vboxに取った表の中から「行が並んでいるリスト」を探し，
--- 各行のht/dpと，罫線をまたいだベースライン間隔を出す．
--- 期待値は呼ぶ側が知っているので，ここでは数値を並べるだけにして，
--- 突き合わせは probe.expect にやらせる．
local function find_rowlist(n)
  while n do
    if n.id == node.id("vlist") or n.id == node.id("hlist") then
      local nh, nr, m = 0, 0, n.head
      while m do
        if m.id == node.id("hlist") then nh = nh + 1
        elseif m.id == node.id("rule") then nr = nr + 1 end
        m = m.next
      end
      if n.id == node.id("vlist") and (nh >= 2 or nr >= 1) then return n.head end
      local r = find_rowlist(n.head); if r then return r end
    end
    n = n.next
  end
end

--- 罫線をまたいだベースライン間隔（sp）の一覧を返す．
function probe.baseline_gaps(boxnum)
  local rows = find_rowlist(tex.box[boxnum].head)
  local gaps, y, prev = {}, 0, nil
  local n = rows
  while n do
    if n.id == node.id("rule") or n.id == node.id("glue") then
      y = y + (n.id == node.id("rule") and (n.height + n.depth) or (n.width or 0))
    elseif n.id == node.id("hlist") then
      local base = y + n.height
      if prev then gaps[#gaps+1] = base - prev end
      prev = base
      y = y + n.height + n.depth
    end
    n = n.next
  end
  return gaps
end

--- ベースライン間隔が全部 expected（sp）になっているか．
function probe.expect_gaps(boxnum, expected, key)
  local gaps = probe.baseline_gaps(boxnum)
  if #gaps == 0 then
    texio.write_nl("[CHECK] GAP " .. key .. ":行が2つ未満   <-- NG")
    probe.ng = (probe.ng or 0) + 1
    return
  end
  local bad = {}
  for _, g in ipairs(gaps) do
    if math.abs(g - expected) > 655 then bad[#bad+1] = pt(g) end
  end
  if #bad == 0 then
    texio.write_nl("[CHECK] GAP " .. key .. ":すべて" .. pt(expected)
      .. "（" .. #gaps .. "か所）")
  else
    probe.ng = (probe.ng or 0) + 1
    texio.write_nl("[CHECK] GAP " .. key .. ":期待" .. pt(expected)
      .. " だが " .. table.concat(bad, " ") .. "   <-- NG")
  end
end

--- 各行で「本体（和文はボディー，他はインク境界）と行の端」のアキが
--- min（sp）以上あるか．\jacellmidsetup{rulesep=...} の判定．
function probe.expect_clearance(boxnum, minsep, key)
  local rows = find_rowlist(tex.box[boxnum].head)
  local worst, nrow = nil, 0
  local n = rows
  while n do
    if n.id == node.id("hlist") then
      nrow = nrow + 1
      local top, bot = ja_extent_deep(n.head, 0)
      if top then
        local a, b = n.height - top, n.depth + bot
        if not worst or a < worst then worst = a end
        if b < worst then worst = b end
      end
    end
    n = n.next
  end
  if not worst then
    texio.write_nl("[CHECK] SEP " .. key .. ":測れる行がない   <-- NG")
    probe.ng = (probe.ng or 0) + 1
  elseif worst + 655 >= minsep then
    texio.write_nl("[CHECK] SEP " .. key .. ":最小" .. pt(worst)
      .. " >= " .. pt(minsep) .. "（" .. nrow .. "行）")
  else
    probe.ng = (probe.ng or 0) + 1
    texio.write_nl("[CHECK] SEP " .. key .. ":最小" .. pt(worst)
      .. " < " .. pt(minsep) .. "   <-- NG")
  end
end

--- 罫線の位置を基準に，そこからボディー境界までの距離を測る．
---
--- expect_clearance が見ているのは「行ボックスの端」までで，罫線そのものの
--- 位置ではない．rulesep が本当に罫線からの距離になっているかは，rule ノードを
--- 拾って測らないと分からない．
---
--- 既定（rulecompensate=true）では罫線ぶんを相殺しているので，
--- **罫線の中心**から測ったときに指定値と一致する．
--- rulecompensate=false なら罫線の物理的な端から一致する．
--- 引数 fromedge を真にすると端から測る．
---
--- インク境界ではなくボディー境界で測る．インク境界は文字とフォントで
--- 変わるので，指定値と厳密に比べられる量ではない．
function probe.expect_rulegap(boxnum, expected, key, fromedge)
  local RULE, HLIST, VLIST = node.id("rule"), node.id("hlist"), node.id("vlist")
  local GLUE, KERN = node.id("glue"), node.id("kern")
  local RUNNING = -1073741824

  -- 行の中の最初の和文グリフから，ボディーの上端・下端（ベースライン基準，
  -- 上が正）を出す．yoffset ぶん一緒に動く．
  local function body_edges(head, offset)
    offset = offset or 0
    local n = head
    while n do
      if n.id == node.id("glyph") and is_ja(n.char) then
        local c = ja_embox_center(n)
        if not c then return nil end
        local t = luatexja.jfont.font_metric_table[n.font]
        local ct = t.chars and t.chars[n.char] or 0
        local m = t.char_type[ct] or t.char_type[0]
        local half = (m.height + m.depth) // 2
        local yo = (n.yoffset or 0) + offset
        return c + half + yo, c - half + yo
      elseif n.id == HLIST then
        local a, b = body_edges(n.head, offset - (n.shift or 0))
        if a then return a, b end
      end
      n = n.next
    end
  end

  local head = find_rowlist(tex.box[boxnum].head)
  if not head then
    texio.write_nl("[CHECK] RULEGAP " .. key .. ":表がない   <-- NG")
    probe.ng = (probe.ng or 0) + 1
    return
  end
  local cur, items = 0, {}
  local n = head
  while n do
    if n.id == RULE then
      local h = (n.height == RUNNING) and 0 or n.height
      local d = (n.depth  == RUNNING) and 0 or n.depth
      items[#items+1] = {rule = true, top = cur, bot = cur + h + d}
      cur = cur + h + d
    elseif n.id == HLIST or n.id == VLIST then
      local up, dn = body_edges(n.head, 0)
      if up then
        items[#items+1] = {top = cur + n.height - up, bot = cur + n.height - dn}
      else
        items[#items+1] = {skip = true}
      end
      cur = cur + n.height + n.depth
    elseif n.id == GLUE then cur = cur + (n.width or 0)
    elseif n.id == KERN then cur = cur + (n.kern or 0)
    end
    n = n.next
  end

  local bad, cnt = {}, 0
  for i = 1, #items - 1 do
    local a, b = items[i], items[i+1]
    local function ref(r, lower)
      if fromedge then return lower and r.top or r.bot end
      return (r.top + r.bot) / 2
    end
    if a.rule and b and not b.rule and not b.skip then
      cnt = cnt + 1
      local g = b.top - ref(a, false)
      if math.abs(g - expected) > 655 then bad[#bad+1] = pt(g) end
    elseif b and b.rule and a and not a.rule and not a.skip then
      cnt = cnt + 1
      local g = ref(b, true) - a.bot
      if math.abs(g - expected) > 655 then bad[#bad+1] = pt(g) end
    end
  end
  local where = fromedge and "罫線の端" or "罫線の中心"
  if cnt == 0 then
    texio.write_nl("[CHECK] RULEGAP " .. key .. ":測れる境目がない   <-- NG")
    probe.ng = (probe.ng or 0) + 1
  elseif #bad == 0 then
    texio.write_nl("[CHECK] RULEGAP " .. key .. ":" .. where .. "から すべて"
      .. pt(expected) .. "（" .. cnt .. "箇所）")
  else
    probe.ng = (probe.ng or 0) + 1
    texio.write_nl("[CHECK] RULEGAP " .. key .. ":" .. where .. "から 期待"
      .. pt(expected) .. " だが " .. table.concat(bad, " ") .. "   <-- NG")
  end
end

--- 連続する罫線（\hline\hline …）の本数と，罫線どうしの間隔を見る．
---
--- 群の厚みを相殺しても，罫線どうしの間隔（\doublerulesep）は
--- 保たれていなければならない．潰すと二重罫線が1本に見える．
--- あわせて群の中心が行の境界に来ているか（対称に配置されたか）も見る．
function probe.expect_dblrule(boxnum, nrule, pitch, key)
  local RULE, HLIST, VLIST = node.id("rule"), node.id("hlist"), node.id("vlist")
  local GLUE, KERN = node.id("glue"), node.id("kern")
  local RUNNING = -1073741824

  local head = find_rowlist(tex.box[boxnum].head)
  if not head then
    texio.write_nl("[CHECK] DBLRULE " .. key .. ":表がない   <-- NG")
    probe.ng = (probe.ng or 0) + 1
    return
  end
  -- 上から積んで，rule の位置と行の境目を並べる
  local cur, seq = 0, {}
  local n = head
  while n do
    if n.id == RULE then
      local h = (n.height == RUNNING) and 0 or n.height
      local d = (n.depth  == RUNNING) and 0 or n.depth
      seq[#seq+1] = {rule = true, top = cur, bot = cur + h + d}
      cur = cur + h + d
    elseif n.id == HLIST or n.id == VLIST then
      seq[#seq+1] = {row = true, top = cur}
      cur = cur + n.height + n.depth
    elseif n.id == GLUE then cur = cur + (n.width or 0)
    elseif n.id == KERN then cur = cur + (n.kern or 0)
    end
    n = n.next
  end

  -- 行に挟まれた罫線群（表の上端・下端は境界がないので見ない）
  local bad, found = {}, 0
  local i = 1
  while i <= #seq do
    if seq[i].rule then
      local j = i
      while j < #seq and seq[j+1].rule do j = j + 1 end
      local prev, next_ = seq[i-1], seq[j+1]
      if prev and prev.row and next_ and next_.row then
        found = found + 1
        local cnt = j - i + 1
        if cnt ~= nrule then
          bad[#bad+1] = cnt .. "本"
        end
        for k = i, j - 1 do
          local gap = seq[k+1].top - seq[k].bot
          if math.abs(gap - pitch) > 655 then
            bad[#bad+1] = "間隔" .. pt(gap)
          end
        end
        -- 群の中心が行の境界（= 前の行の下端 = next_.top）に来ているか
        local center = (seq[i].top + seq[j].bot) / 2
        if math.abs(center - next_.top) > 655 then
          bad[#bad+1] = "中心が" .. pt(center - next_.top) .. "ずれ"
        end
      end
      i = j + 1
    else
      i = i + 1
    end
  end
  if found == 0 then
    texio.write_nl("[CHECK] DBLRULE " .. key .. ":行に挟まれた罫線がない   <-- NG")
    probe.ng = (probe.ng or 0) + 1
  elseif #bad == 0 then
    texio.write_nl("[CHECK] DBLRULE " .. key .. ":" .. nrule .. "本・間隔"
      .. pt(pitch) .. "・境界に対称（" .. found .. "群）")
  else
    probe.ng = (probe.ng or 0) + 1
    texio.write_nl("[CHECK] DBLRULE " .. key .. ":" .. table.concat(bad, " ")
      .. "   <-- NG")
  end
end

--- longtableの横罫線．
---
--- longtableは横罫線を「罫線だけの行」として組み，1本につき同じ位置に2回置く
--- （あいだで改ページしたとき，両方のページに罫線を出すため）．
--- 字のある行のベースラインの間隔（gap）と，字のある行に挟まれた罫線群の
--- 本数（nrule．重なった罫線は1本に数える），罫線どうしの間隔（pitch），
--- 群の中心が行の境にあるかを見る．nruleがnilのときは，間隔だけを見る．
function probe.expect_ltrule(boxnum, gap, nrule, pitch, key)
  local HLIST, VLIST, RULE = node.id("hlist"), node.id("vlist"), node.id("rule")
  local GLUE, KERN, GLYPH = node.id("glue"), node.id("kern"), node.id("glyph")
  local function has_glyph(h)
    for n in node.traverse(h) do
      if n.id == GLYPH then return true end
      if (n.id == HLIST or n.id == VLIST) and n.head and has_glyph(n.head) then
        return true
      end
    end
    return false
  end
  -- 上から積んで，字のある行と罫線の行を並べる
  local cur, seq = 0, {}
  local function walk(head)
    for n in node.traverse(head) do
      if n.id == HLIST then
        if n.head and has_glyph(n.head) then
          seq[#seq+1] = {row = true, top = cur, base = cur + n.height}
        elseif n.height + n.depth > 0 then
          local last = seq[#seq]
          if last and last.rule and last.top == cur then
            -- 同じ位置に重ねた2回目
          else
            seq[#seq+1] = {rule = true, top = cur, bot = cur + n.height + n.depth}
          end
        end
        cur = cur + n.height + n.depth
      elseif n.id == VLIST then walk(n.head)
      elseif n.id == RULE then cur = cur + n.height + n.depth
      elseif n.id == GLUE then cur = cur + (n.width or 0)
      elseif n.id == KERN then cur = cur + (n.kern or 0)
      end
    end
  end
  walk(tex.box[boxnum].head)

  local bad, prev, ngap, found = {}, nil, 0, 0
  for _, e in ipairs(seq) do
    if e.row then
      if prev then
        ngap = ngap + 1
        if math.abs(e.base - prev - gap) > 655 then
          bad[#bad+1] = "行送り" .. pt(e.base - prev)
        end
      end
      prev = e.base
    end
  end
  if nrule then
    local i = 1
    while i <= #seq do
      if seq[i].rule then
        local j = i
        while j < #seq and seq[j+1].rule do j = j + 1 end
        local before, after = seq[i-1], seq[j+1]
        if before and before.row and after and after.row then
          found = found + 1
          if j - i + 1 ~= nrule then bad[#bad+1] = (j - i + 1) .. "本" end
          for k = i, j - 1 do
            local d = seq[k+1].top - seq[k].bot
            if math.abs(d - pitch) > 655 then bad[#bad+1] = "間隔" .. pt(d) end
          end
          local center = (seq[i].top + seq[j].bot) / 2
          if math.abs(center - after.top) > 655 then
            bad[#bad+1] = "中心が" .. pt(center - after.top) .. "ずれ"
          end
        end
        i = j + 1
      else
        i = i + 1
      end
    end
  end
  if ngap == 0 or (nrule and found == 0) then
    texio.write_nl("[CHECK] LTRULE " .. key .. ":測れる行か罫線がない   <-- NG")
    probe.ng = (probe.ng or 0) + 1
  elseif #bad == 0 then
    texio.write_nl("[CHECK] LTRULE " .. key .. ":行送り" .. pt(gap)
      .. "（" .. ngap .. "か所）"
      .. (nrule and ("・" .. nrule .. "本・間隔" .. pt(pitch) .. "・境に対称（"
                     .. found .. "群）") or ""))
  else
    probe.ng = (probe.ng or 0) + 1
    texio.write_nl("[CHECK] LTRULE " .. key .. ":" .. table.concat(bad, " ")
      .. "   <-- NG")
  end
end

--- 表の横罫線（縦リスト直下のrule）の色を，上から順に並べて比べる．
---
--- colortblの\arrayrulecolor と\doublerulesepcolor が\hline に効いているかを見る．
--- jacellmidは\hline を置き換えるので，色の扱いを引き受け損ねると
--- 横罫線だけ黒になる．縦罫線は行の中なので
--- ここでは見ない．
---
--- 色は罫線の直前のcolorstack（push）で決まる．xcolorはグループの終わりで
--- popを出すので，スタックで追う．expectedは "赤,赤,青,赤,赤" のような並び．
function probe.expect_rulecolors(boxnum, expected, key)
  local WHATSIT, RULE = node.id("whatsit"), node.id("rule")
  local COLORSTACK
  for k, v in pairs(node.whatsits()) do if v == "pdf_colorstack" then COLORSTACK = k end end
  local function name(data)
    local r, g, b = (data or ""):match("^([%d.]+) ([%d.]+) ([%d.]+) rg")
    if not r then
      local k = (data or ""):match("^([%d.]+) g")
      if k == "0" then return "黒" end
      return data and data ~= "" and data or "黒"
    end
    local t = {["1 0 0"] = "赤", ["0 0 1"] = "青", ["0 0 0"] = "黒", ["0 1 0"] = "緑"}
    return t[r .. " " .. g .. " " .. b] or (r .. " " .. g .. " " .. b)
  end
  local head = find_rowlist(tex.box[boxnum].head)
  if not head then
    texio.write_nl("[CHECK] RULECOLOR " .. key .. ":表がない   <-- NG")
    probe.ng = (probe.ng or 0) + 1
    return
  end
  local stack, got = {}, {}
  local n = head
  while n do
    if n.id == WHATSIT and n.subtype == COLORSTACK then
      if n.command == 1 then stack[#stack+1] = n.data          -- push
      elseif n.command == 2 then stack[#stack] = nil            -- pop
      elseif n.command == 0 then stack[math.max(#stack,1)] = n.data end  -- set
    elseif n.id == RULE then
      got[#got+1] = name(stack[#stack])
    end
    n = n.next
  end
  local g = table.concat(got, ",")
  if g == expected then
    texio.write_nl("[CHECK] RULECOLOR " .. key .. ":" .. g)
  else
    probe.ng = (probe.ng or 0) + 1
    texio.write_nl("[CHECK] RULECOLOR " .. key .. ":期待 " .. expected
      .. " だが " .. g .. "   <-- NG")
  end
end

--- 行の端から，中身のインク境界までのアキを測る．
---
--- expect_clearance は和文のグリフしか見ないので，数式の行は測れない．
--- こちらはすべてのグリフを，数式の中（分数の分子・分母，総和の上下限など
--- 縦に積まれたもの）まで追って測る．
---
--- vlistの中身は上から積まれるので，子のベースラインを
---   （vlistの上端）−（そこまでに積んだ量）−（子の高さ）
--- で求めて再帰する．hlistの中身は同じベースラインに並び，shiftで上下する．
local function ink_deep(head, base, vertical, vtop)
  local GLYPH, HLIST, VLIST = node.id("glyph"), node.id("hlist"), node.id("vlist")
  local RULE, GLUE, KERN = node.id("rule"), node.id("glue"), node.id("kern")
  local RUNNING = -1073741824
  local top, dep
  local function acc(t, d)
    if t == nil then return end
    if top == nil or t > top then top = t end
    if dep == nil or d > dep then dep = d end
  end
  local pos = 0
  local n = head
  while n do
    local h = (n.id == RULE and n.height == RUNNING) and 0 or (n.height or 0)
    local d = (n.id == RULE and n.depth == RUNNING) and 0 or (n.depth or 0)
    -- この子のベースラインの高さ（親のベースライン基準，上が正）
    local b = vertical and (vtop - pos - h) or base
    if n.id == GLYPH then
      local yo = n.yoffset or 0
      acc(n.height + yo + b, n.depth - yo - b)
    elseif n.id == HLIST then
      acc(ink_deep(n.head, vertical and b or (b - (n.shift or 0)), false))
    elseif n.id == VLIST then
      local bb = vertical and b or (b - (n.shift or 0))
      acc(ink_deep(n.head, bb, true, bb + n.height))
    end
    if vertical then
      if n.id == HLIST or n.id == VLIST or n.id == RULE then pos = pos + h + d
      elseif n.id == GLUE then pos = pos + (n.width or 0)
      elseif n.id == KERN then pos = pos + (n.kern or 0) end
    end
    n = n.next
  end
  return top, dep
end

--- 表のrow行目（1から）の，行の端からインク境界までのアキが
--- up / down（sp）に一致するか．nil を渡した側は見ない．
function probe.expect_inkgap(boxnum, row, up, down, key)
  local n, k = find_rowlist(tex.box[boxnum].head), 0
  while n do
    if n.id == node.id("hlist") then
      k = k + 1
      if k == row then break end
    end
    n = n.next
  end
  if not n then
    texio.write_nl("[CHECK] INKGAP " .. key .. ":" .. row .. "行目がない   <-- NG")
    probe.ng = (probe.ng or 0) + 1
    return
  end
  local t, d = ink_deep(n.head, 0, false)
  local gu, gd = n.height - (t or 0), n.depth - (d or 0)
  local bad = {}
  if up and math.abs(gu - up) > 655 then bad[#bad+1] = "上 " .. pt(gu) .. "（期待" .. pt(up) .. "）" end
  if down and math.abs(gd - down) > 655 then bad[#bad+1] = "下 " .. pt(gd) .. "（期待" .. pt(down) .. "）" end
  if #bad == 0 then
    texio.write_nl("[CHECK] INKGAP " .. key .. ":上 " .. pt(gu) .. " / 下 " .. pt(gd))
  else
    probe.ng = (probe.ng or 0) + 1
    texio.write_nl("[CHECK] INKGAP " .. key .. ":" .. table.concat(bad, " ") .. "   <-- NG")
  end
end

--- 各行で，文字を含むセルのベースラインが揃っているか（baseline=row）．
---
--- セルのベースラインは，セルの中で累積シフトが0の最初のグリフの
--- yoffsetで代表させる．上付き・下付き・\raisebox で持ち上げた文字は
--- ベースラインではないので見ない．グリフが縦に積まれているだけのセル
--- （p列の段落・入れ子の表・総和の上下限など）は比べられないので飛ばす．
--- 比べられるセルが2つ以上ある行だけを判定する．
local function baseline_y(head, off)
  local GLYPH, HLIST = node.id("glyph"), node.id("hlist")
  local n = head
  while n do
    if n.id == GLYPH and off == 0 then return n.yoffset or 0 end
    if n.id == HLIST then
      local y = baseline_y(n.head, off - (n.shift or 0))
      if y then return y end
    end
    n = n.next
  end
end

function probe.check_rowbaseline(boxnum, key)
  local HLIST, UNSET = node.id("hlist"), node.id("unset")
  local n = find_rowlist(tex.box[boxnum].head)
  local nrow, judged, bad = 0, 0, {}
  while n do
    if n.id == HLIST then
      nrow = nrow + 1
      local ys = {}
      local c = n.head
      while c do
        if c.id == HLIST or c.id == UNSET then
          local y = baseline_y(c.head, 0)
          if y then ys[#ys+1] = y end
        end
        c = c.next
      end
      if #ys >= 2 then
        judged = judged + 1
        for i = 2, #ys do
          if math.abs(ys[i] - ys[1]) > 655 then
            local t = {}
            for _, y in ipairs(ys) do t[#t+1] = pt(y) end
            bad[#bad+1] = "行" .. nrow .. "（" .. table.concat(t, " / ") .. "）"
            break
          end
        end
      end
    end
    n = n.next
  end
  if #bad == 0 then
    texio.write_nl("[CHECK] ROWBASE " .. key .. ":揃っている（比べた行 " .. judged .. "）")
  else
    probe.ng = (probe.ng or 0) + 1
    texio.write_nl("[CHECK] ROWBASE " .. key .. ":揃っていない " .. table.concat(bad, " ") .. "   <-- NG")
  end
end

--- 行の総高さ（ht+dp）が expected（sp）になっているか．
--- linegapのように「行そのものが広がる」指定の判定に使う．
function probe.expect_rowtotal(boxnum, expected, key)
  local rows = find_rowlist(tex.box[boxnum].head)
  local n, bad, cnt = rows, {}, 0
  while n do
    if n.id == node.id("hlist") then
      cnt = cnt + 1
      local t = n.height + n.depth
      if math.abs(t - expected) > 655 then bad[#bad+1] = pt(t) end
    end
    n = n.next
  end
  if cnt == 0 then
    texio.write_nl("[CHECK] TOTAL " .. key .. ":行がない   <-- NG")
    probe.ng = (probe.ng or 0) + 1
  elseif #bad == 0 then
    texio.write_nl("[CHECK] TOTAL " .. key .. ":すべて" .. pt(expected)
      .. "（" .. cnt .. "行）")
  else
    probe.ng = (probe.ng or 0) + 1
    texio.write_nl("[CHECK] TOTAL " .. key .. ":期待" .. pt(expected)
      .. " だが " .. table.concat(bad, " ") .. "   <-- NG")
  end
end

--- row番目の行の高さと深さが ht，dp（sp）になっているか．
--- 「超えた側だけが伸びる」のように，上と下を別々に見る判定に使う．
function probe.expect_rowhd(boxnum, row, ht, dp, key)
  local rows = find_rowlist(tex.box[boxnum].head)
  local n, cnt, hit = rows, 0, nil
  while n do
    if n.id == node.id("hlist") then
      cnt = cnt + 1
      if cnt == row then hit = n end
    end
    n = n.next
  end
  if not hit then
    texio.write_nl("[CHECK] ROWHD " .. key .. ":" .. row .. "行目がない   <-- NG")
    probe.ng = (probe.ng or 0) + 1
  elseif math.abs(hit.height - ht) <= 655 and math.abs(hit.depth - dp) <= 655 then
    texio.write_nl("[CHECK] ROWHD " .. key .. ":高さ" .. pt(ht) .. " 深さ" .. pt(dp))
  else
    probe.ng = (probe.ng or 0) + 1
    texio.write_nl("[CHECK] ROWHD " .. key .. ":期待 " .. pt(ht) .. "/" .. pt(dp)
      .. " だが " .. pt(hit.height) .. "/" .. pt(hit.depth) .. "   <-- NG")
  end
end

--- row番目の行の，最初の字のyoffsetが expected（sp）になっているか．
--- 行の寸法は変わらないのに，中身だけが動いてしまう不具合を見る．
function probe.expect_yoffset(boxnum, row, expected, key)
  local rows = find_rowlist(tex.box[boxnum].head)
  local n, cnt, hit = rows, 0, nil
  while n do
    if n.id == node.id("hlist") then
      cnt = cnt + 1
      if cnt == row then hit = n end
    end
    n = n.next
  end
  local function first_glyph(head)
    local m = head
    while m do
      if m.id == node.id("glyph") then return m end
      if m.id == node.id("hlist") then
        local g = first_glyph(m.head)
        if g then return g end
      end
      m = m.next
    end
  end
  local g = hit and first_glyph(hit.head)
  if not g then
    texio.write_nl("[CHECK] YOFF " .. key .. ":字がない   <-- NG")
    probe.ng = (probe.ng or 0) + 1
  elseif math.abs(g.yoffset - expected) <= 3 then
    texio.write_nl("[CHECK] YOFF " .. key .. ":" .. pt(expected))
  else
    probe.ng = (probe.ng or 0) + 1
    texio.write_nl("[CHECK] YOFF " .. key .. ":期待 " .. pt(expected)
      .. " だが " .. pt(g.yoffset) .. "   <-- NG")
  end
end

--- 総合判定．run.shがこの行を見てexit codeを決める．
--- 罫や箱を並べるグルー（leaders）が，となりの字と同じだけ動いているかを見る．
--- \hrulefill，下線（lua-ul）は罫のleaders，\dotfill は箱のleadersである．
---
---   罫 … 高さと深さの両方が決まっているものだけを数える．動かす前の高さと深さ
---        （natht，natdp．省くと\hrulefill の0.4ptと0pt）から，となりの字のyoffsetだけ
---        動いていること．どちらかが成り行きの罫（colortblの塗り）は数えない．
---        成り行きの罫を誤って動かすと，成り行きでなくなって数に入り，ここで落ちる
---   箱 … 中の最初の字のyoffsetが，となりの字のyoffsetと同じであること
---
--- となりの字は，同じリストの中で後ろ，前の順に探す（ずらしていない箱の中も見る）．
--- quietが真なら[CHECK]行を出さない（失敗は数える）．環境によって組むかどうかが
--- 変わるケースに使う．
function probe.expect_leaders(boxnum, nrule, nbox, key, natht, natdp, quiet)
  natht, natdp = natht or 26214, natdp or 0
  local GLYPH, HLIST, VLIST, GLUE, RULE, DISC = node.id("glyph"), node.id("hlist"),
    node.id("vlist"), node.id("glue"), node.id("rule"), node.id("disc")
  local RUNNING = -1073741824
  local function first_glyph(n)
    if n.id == GLYPH then return n end
    if n.id == HLIST and (n.shift or 0) == 0 then
      local c = n.head
      while c do
        local g = first_glyph(c)
        if g then return g end
        c = c.next
      end
    elseif n.id == DISC and n.replace then
      return first_glyph(n.replace)
    end
  end
  local function neighbor(g)
    local n = g.next
    while n do
      local x = first_glyph(n)
      if x then return x end
      n = n.next
    end
    n = g.prev
    while n do
      local x = first_glyph(n)
      if x then return x end
      n = n.prev
    end
  end
  local rules, boxes, bad, worst = 0, 0, 0, 0
  local function walk(head)
    local n = head
    while n do
      if n.id == GLUE and n.leader then
        local l = n.leader
        local g = neighbor(n)
        local y = g and g.yoffset or 0
        if l.id == RULE and l.height ~= RUNNING and l.depth ~= RUNNING then
          rules = rules + 1
          local e = math.max(math.abs(l.height - natht - y), math.abs(natdp - l.depth - y))
          if e > worst then worst = e end
          if e > 3 then bad = bad + 1 end
        elseif l.id == HLIST then
          local lg = first_glyph(l)
          if lg then
            boxes = boxes + 1
            local e = math.abs(lg.yoffset - y)
            if e > worst then worst = e end
            if e > 3 then bad = bad + 1 end
          end
        end
      elseif n.id == HLIST or n.id == VLIST then
        walk(n.head)
      end
      n = n.next
    end
  end
  walk(tex.box[boxnum].head)
  local ok = (bad == 0 and rules == nrule and boxes == nbox)
  if not ok then probe.ng = (probe.ng or 0) + 1 end
  if ok and quiet then return end
  texio.write_nl((quiet and "[INFO] LEADERS " or "[CHECK] LEADERS ") .. key
    .. ":罫" .. rules .. "（期待" .. nrule .. "），箱" .. boxes .. "（期待" .. nbox
    .. "），字とのずれ最大" .. pt(worst) .. (ok and "" or "   <-- NG"))
end

--- 箱の中の最初の罫のleadersの，高さと深さ（sp）．表の外で組んだ下線の寸法を取るのに使う．
function probe.leader_rule(boxnum)
  local function walk(head)
    local n = head
    while n do
      if n.id == node.id("glue") and n.leader and n.leader.id == node.id("rule") then
        return n.leader.height, n.leader.depth
      elseif n.id == node.id("hlist") or n.id == node.id("vlist") then
        local h, d = walk(n.head)
        if h then return h, d end
      end
      n = n.next
    end
  end
  return walk(tex.box[boxnum].head)
end

--- 箱の中のすべての字のyoffsetが，期待した値であるかを見る．
function probe.expect_all_yoffset(boxnum, expected, key)
  local cnt, bad = 0, 0
  local function walk(head)
    local n = head
    while n do
      if n.id == node.id("glyph") then
        cnt = cnt + 1
        if math.abs(n.yoffset - expected) > 3 then bad = bad + 1 end
      elseif n.id == node.id("hlist") or n.id == node.id("vlist") then
        walk(n.head)
      end
      n = n.next
    end
  end
  walk(tex.box[boxnum].head)
  if cnt > 0 and bad == 0 then
    texio.write_nl("[CHECK] YOFFALL " .. key .. ":" .. cnt .. "字とも" .. pt(expected))
  else
    probe.ng = (probe.ng or 0) + 1
    texio.write_nl("[CHECK] YOFFALL " .. key .. ":" .. cnt .. "字のうち" .. bad
      .. "字が" .. pt(expected) .. "でない   <-- NG")
  end
end

--- 2つの箱の表の，指定した行の高さと深さが同じかを見る．
function probe.same_rowhd(boxa, rowa, boxb, rowb, key)
  local function pick(boxnum, row)
    local n, cnt = find_rowlist(tex.box[boxnum].head), 0
    while n do
      if n.id == node.id("hlist") then
        cnt = cnt + 1
        if cnt == row then return n end
      end
      n = n.next
    end
  end
  local a, b = pick(boxa, rowa), pick(boxb, rowb)
  if a and b and math.abs(a.height - b.height) <= 3 and math.abs(a.depth - b.depth) <= 3 then
    texio.write_nl("[CHECK] ROWSAME " .. key .. ":高さ" .. pt(a.height) .. " 深さ" .. pt(a.depth))
  else
    probe.ng = (probe.ng or 0) + 1
    texio.write_nl("[CHECK] ROWSAME " .. key .. ":"
      .. (a and (pt(a.height) .. "/" .. pt(a.depth)) or "行がない") .. " と "
      .. (b and (pt(b.height) .. "/" .. pt(b.depth)) or "行がない") .. "   <-- NG")
  end
end

--- 指定した行のセルの直下にある最初の縦の箱（段落のセルの中身）が，
--- 上へどれだけ動いているか（箱のshiftの符号を変えたもの）を見る．
function probe.expect_parup(boxnum, row, expected, key)
  local n, cnt, hit = find_rowlist(tex.box[boxnum].head), 0, nil
  while n do
    if n.id == node.id("hlist") then
      cnt = cnt + 1
      if cnt == row then hit = n end
    end
    n = n.next
  end
  local v
  local c = hit and hit.head
  while c and not v do
    if c.id == node.id("hlist") then
      local m = c.head
      while m and not v do
        if m.id == node.id("vlist") then v = m end
        m = m.next
      end
    end
    c = c.next
  end
  if not v then
    texio.write_nl("[CHECK] PARUP " .. key .. ":縦の箱がない   <-- NG")
    probe.ng = (probe.ng or 0) + 1
  elseif math.abs(-v.shift - expected) <= 3 then
    texio.write_nl("[CHECK] PARUP " .. key .. ":" .. pt(expected))
  else
    probe.ng = (probe.ng or 0) + 1
    texio.write_nl("[CHECK] PARUP " .. key .. ":期待 " .. pt(expected)
      .. " だが " .. pt(-v.shift) .. "   <-- NG")
  end
end

function probe.finish()
  local ng = probe.ng or 0
  if ng == 0 then
    texio.write_nl("[CHECK] RESULT: PASS")
  else
    texio.write_nl("[CHECK] RESULT: FAIL (" .. ng .. ")")
  end
end

return probe
