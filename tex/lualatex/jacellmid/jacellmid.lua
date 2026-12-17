-- jacellmid.lua --- 経路B:組み上がった行のノードを後処理する
--
-- Copyright (c) 2026 Yuwsuke Kieda
-- MIT License．全文はリポジトリのLICENSEにある．
-- <https://github.com/yuw/texmf-jacellmid>
--
-- 経路A（jacellmid.sty）はセルを組んでいる時点の\@arstrutboxから δ を決める．
-- これでは足りない場面が2つある．
--
--   (a)行の高さが背の高い内容（画像・\multirow・大きい数式）で決まる場合．
--       セルを組んでいる時点では最終的な行の高さが分からない
--   (b)セルの中だけフォントサイズを変えた場合．δ は表全体の地のフォントで
--       計算されているので，そのセルでは合わない
--
-- どちらも「行のセルが出そろったあと」なら解ける．そこで
-- hpack_filterを使い，行が1つのボックスに組まれる直前
-- （groupcode == "fin_row"）に中身を置き直す．
--
--   * この時点で行の高さと深さは決まっている（セルの高さ・深さの最大．(a)が解ける）
--   * グリフのフォントからJFMのボディーを引ける（(b)が解ける）
--   * tabularでも数式内のarrayでもlongtableでも同じように発火する．
--     longtableは改ページするので1つのボックスに取れないが，この方式なら効く
--
-- 設計上の約束:
--   * コールバックを**常駐させない**．対象の環境に入るときだけ登録し，出たら外す．
--     入れ子は数えて，いちばん外側を出るときに外す
--   * LuaTeX本体のcallback.registerは呼ばず，LaTeXのluatexbase.add_to_callbackを通す．
--     hpack_filterは複数の関数を登録できる種類なので，ほかのパッケージと共存できる
--   * 罫線（rule）には触らない．罫線・colortblの塗り・\@arstrutはすべてruleで，
--     これらが動くと互換性の要件（ドキュメントの「壊さないもの」）を壊す．
--     動かすのはグリフと，
--     rule以外のボックスだけ（= baselineshiftと同じ範囲）

jacellmid = jacellmid or {}

jacellmid.version = "v20261217.0"

local HLIST = node.id("hlist")
local VLIST = node.id("vlist")
local GLYPH = node.id("glyph")
local RULE  = node.id("rule")
-- ハイフンなどの行分割候補．中身のグリフはトップレベルのリストには
-- 現れず，pre / post / replaceの中にぶら下がっている．
local DISC  = node.id("disc")
-- \halign の途中ではセルはunsetノードのままである．
-- 行を組む時点（fin_row）はfin_alignの前なので，
-- セルをhlistだと思って探すと見つからない．
-- 縦方向の寸法はこの時点で確定しているので，処理には支障がない．
local UNSET = node.id("unset")

local function is_boxlike(n)
  return n.id == HLIST or n.id == VLIST or n.id == UNSET
end
local function is_cellish(n)
  return n.id == HLIST or n.id == UNSET
end

local RUNNING = -1073741824
-- hlistのsubtype．段落の行と，組み終えた表の行
local LINE, ALIGNROW = 1, 4
local TOL     = 655      -- 0.01pt

jacellmid.mode   = "off"  -- "off" / "tall" / "all"
jacellmid.baseline = "row" -- "row"（行のベースラインを揃える）/ "cell"（セルごと）
jacellmid.nest   = 0
jacellmid.tables = {}       -- 表の通し番号 → その表の設定
local CBNAME    = "hpack_filter"
local CBDESC    = "jacellmid.center_alignment_rows"

--------------------------------------------------------------------
-- 和文判定（probe.luaと同じ粗い判定で足りる）
--------------------------------------------------------------------
local function is_ja(c)
  if not c then return false end
  return (c >= 0x3000 and c <= 0x303F)
      or (c >= 0x3040 and c <= 0x30FF)
      or (c >= 0x3400 and c <= 0x4DBF)
      or (c >= 0x4E00 and c <= 0x9FFF)
      or (c >= 0xFF00 and c <= 0xFFEF)
end

--------------------------------------------------------------------
-- そのグリフのフォントにおける「ボディーの中心」（sp）．
--
-- グリフノードが持つheight/depthはOpenType実体のインク境界の値であって
-- JFMのボディーではない．ボディーはLuaTeX-jaの
-- font_metric_table[フォント番号].char_type[文字クラス]にあり，
-- すでにそのフォントのサイズに掛かった値が入っている．
-- ここを見ているので，セルごとにフォントサイズが違っても正しく出る．
--------------------------------------------------------------------
local function ja_embox(g)
  local t = luatexja and luatexja.jfont and luatexja.jfont.font_metric_table
  if not t then return nil end
  local fmt = t[g.font]
  if not fmt or not fmt.char_type then return nil end
  local ct = fmt.chars and fmt.chars[g.char] or 0
  local m = fmt.char_type[ct] or fmt.char_type[0]
  if not m or not m.height then return nil end
  return m
end

local function ja_embox_center(g)
  local m = ja_embox(g)
  if not m then return nil end
  -- Lua 5.3以降の/は必ず浮動小数を返す．ノードの寸法は整数なので
  -- ここで//を使わないと，代入時に
  -- 「number has no integer representation」で落ちる．
  return (m.height - m.depth) // 2
end

--------------------------------------------------------------------
-- セルの中の最初の和文グリフを探す．
-- 戻り値:ボディーの中心+そこまでの累積シフト（= いまの中心）
--
-- 1つのセルに複数のフォントサイズが混じっている場合は最初の和文に合わせる．
-- どれか1つを選ぶしかないので，予測しやすいほうを採る．
--
-- **ベースラインの上にある和文だけを採る．**上付き・下付き・\raisebox で
-- 持ち上げた和文は基準にしない．
-- 引用番号の上付きに全角の閉じ括弧「）」が入る組版では，それが
-- セルの最初の和文になる．小さく持ち上げられた括弧の中心を行の中心に
-- 合わせると，セル全体が下がり，行のベースラインが崩れる．
--
-- 「ベースラインの上」とは，累積シフトが0か，経路Aのずらし量δに等しいもの．
-- 数式の中の和文は1文字ずつ箱に包まれ，LuaTeX-jaがその箱をδだけ下げる
-- （shiftに入る）．0だけを採ると，数式の中の和文をすべて取りこぼす．
--
-- **段落の行にある和文も採る．**p / m / b列のセルや\parbox の中身は縦のボックスで，
-- その中に段落の行（subtype 1）が並ぶ．行にある和文は，その行のベースラインから測った
-- 中心を返す（行が縦のボックスのどこにあるかは足さない）．段落のまとまりの位置は，
-- いちばん上の行といちばん下の行（cell_lines）で別に扱う．
-- 段落の行でない縦のボックス（分数，上下限，入れ子の表）の中の和文は採らない．
--------------------------------------------------------------------
local function on_baseline(offset)
  local d = jacellmid.delta or 0
  return math.abs(offset) <= 1 or math.abs(offset + d) <= 1
end

local cell_ja_center

local function para_ja_center(head)
  local n = head
  while n do
    local c
    if n.id == HLIST and n.subtype == LINE then
      c = cell_ja_center(n.head, 0)
    elseif n.id == VLIST then
      c = para_ja_center(n.head)
    end
    if c then return c end
    n = n.next
  end
end

cell_ja_center = function(head, offset)
  offset = offset or 0
  local n = head
  while n do
    if n.id == GLYPH and is_ja(n.char) and on_baseline(offset) then
      local c = ja_embox_center(n)
      if c then return c + (n.yoffset or 0) + offset end
    elseif is_cellish(n) then
      -- unsetノードにはshiftフィールドがないのでhlistのときだけ見る
      local s = (n.id == HLIST) and (n.shift or 0) or 0
      local c = cell_ja_center(n.head, offset - s)
      if c then return c end
    elseif n.id == VLIST then
      local c = para_ja_center(n.head)
      if c then return c end
    end
    n = n.next
  end
end

--------------------------------------------------------------------
-- 行ストラット（\@arstrut）を探す．
-- \unhcopy されているので，行の最初のセルの中に「幅ゼロ・runningでない
-- ht/dpを持つrule」として直接現れる．罫線なのでbaselineshiftでも動かない．
--
-- 注意: 行を組む時点では行のボックスはまだなく，セルにもsubtypeが
--       付いていない（alignment(4) / cell(5)が付くのは後）．
--       subtypeで判定してはいけない．行の直下のunset／hlistをセルとみなす．
--------------------------------------------------------------------
local function row_strut(row)
  local function scan(head, depth)
    local n = head
    while n do
      if n.id == RULE and n.width == 0
         and n.height and n.height > RUNNING
         and n.depth and n.depth > RUNNING then
        return n.height, n.depth
      elseif is_cellish(n) and depth < 2 then
        local h, d = scan(n.head, depth + 1)
        if h then return h, d end
      end
      n = n.next
    end
  end
  return scan(row.head, 0)
end

--------------------------------------------------------------------
-- セルの中身の範囲．横罫線とのアキ（\jacellmidsetup{rulesep=...}）の判定に使う．
--
--   和文グリフ … ボディー．jacellmidが中央そろえに使っているのと同じ基準で，
--                 「一」の行と「漢」の行で高さが変わらない
--   和文以外の文字 … インク境界
--   ボックス   … 支柱（幅ゼロのrule）を除いた外形
--
-- ボックスの外形には，中に入っている支柱の高さと深さが含まれる．arrayはp / m / b列の
-- セルを箱に組み，その箱の中に\@arstrutbox と同じ寸法の支柱を入れるので，外形のまま
-- 測ると，段落のセルは行いっぱいの大きさに見える．そこで，寸法が中身から自然に
-- 決まっているボックスに限って，中に入って支柱を除いた範囲を求める．
--
--   * 自然に決まっているとは，高さと深さが，TeXがその中身から組むときの値と
--     一致すること．\raisebox[..][..]，\vphantom，\smash，高さを指定した\parbox，
--     図のように寸法を明示したボックスは一致しないので，外形のまま測る
--   * 描画や座標変換の命令（pdf_literalなど）を含むボックスは，中身の位置を
--     追えないので，外形のまま測る
--   * ボックスの中では，幅のあるruleは見えるものとして数える（枠，画像，分数の横線）．
--     高さがrunningのruleは，そのボックスの高さと深さに従う
--   * 縦のボックスは，中身の位置を変えずに，上端のボックスと下端のボックスが
--     支柱でふくらんでいるぶんだけを差し引く
--
-- 求めた範囲は必ず外形の内側になる．
--
-- セルの直下のruleは数えない．縦罫線，colortblの塗り，\@arstrut がこれに当たる．
--------------------------------------------------------------------
local GLUE    = node.id("glue")
local KERN    = node.id("kern")
local WHATSIT = node.id("whatsit")

local DRAWING = {}
do
  local names = { pdf_literal = true, pdf_setmatrix = true, pdf_save = true,
                  pdf_restore = true, special = true, late_special = true }
  for k, v in pairs(node.whatsits()) do
    if names[v] then DRAWING[k] = true end
  end
end

local function has_drawing(head)
  local n = head
  while n do
    if n.id == WHATSIT and DRAWING[n.subtype] then return true end
    n = n.next
  end
  return false
end

local function mx(a, b) if b and (a == nil or b > a) then return b end return a end
local function mn(a, b) if b and (a == nil or b < a) then return b end return a end

local box_extent

-- 横のリストを測る．
--   toplevel   … セルの直下．ruleは数えない
--   boxh, boxd … runningなruleが従う寸法（ボックスの中のとき）
-- 戻り値: top, bot（支柱を除いた中身の範囲．ベースラインが0で上が正．なければnil），
--         nh, nd（TeXがこの中身から組むときの高さと深さ．支柱を含む）
--
-- nh, ndはLuaTeXの組み方に合わせる．グリフの深さは，yoffsetが正のときだけ
-- そのぶん浅くなり，負のとき（下げたとき）には深くならない．LuaTeX-jaは下げたぶんの
-- 深さを幅ゼロのruleで補っているので，ruleを含めて数えれば合う．
local function list_extent(head, toplevel, boxh, boxd)
  local top, bot
  local nh, nd = 0, 0
  local n = head
  while n do
    local id = n.id
    if id == GLYPH then
      local y = n.yoffset or 0
      local gh, gd = n.height + y, n.depth - (y > 0 and y or 0)
      if gh > nh then nh = gh end
      if gd > nd then nd = gd end
      local h, d = n.height, n.depth
      if is_ja(n.char) then
        local m = ja_embox(n)
        if m then h, d = m.height, m.depth end
      end
      top = mx(top, h + y)
      bot = mn(bot, -d + y)
    elseif id == HLIST or id == VLIST then
      local s = n.shift or 0
      if n.height - s > nh then nh = n.height - s end
      if n.depth  + s > nd then nd = n.depth  + s end
      local t, b = box_extent(n)
      if t then
        top = mx(top, t - s)
        bot = mn(bot, b - s)
      end
    elseif id == RULE then
      local h, d = n.height, n.depth
      if h ~= RUNNING and h > nh then nh = h end
      if d ~= RUNNING and d > nd then nd = d end
      if not toplevel and n.width ~= 0 then
        if h == RUNNING then h = boxh or 0 end
        if d == RUNNING then d = boxd or 0 end
        top = mx(top, h)
        bot = mn(bot, -d)
      end
    elseif id == DISC then
      -- 改行しない限り見えるのはreplace．そこだけ数えれば足りる
      local t, b, h2, d2 = list_extent(n.replace, toplevel, boxh, boxd)
      top = mx(top, t)
      bot = mn(bot, b)
      if h2 > nh then nh = h2 end
      if d2 > nd then nd = d2 end
    elseif id == GLUE and n.leader then
      local l = n.leader
      if l.id ~= RULE or l.height ~= RUNNING then
        if l.height > nh then nh = l.height end
      end
      if l.id ~= RULE or l.depth ~= RUNNING then
        if l.depth > nd then nd = l.depth end
      end
    end
    n = n.next
  end
  return top, bot, nh, nd
end

-- 縦のボックスの中のグルーが，組まれたあとに占める量
local function set_glue(box, g)
  local w = g.width
  if box.glue_sign == 1 and g.stretch_order == box.glue_order then
    w = w + math.floor(g.stretch * box.glue_set + 0.5)
  elseif box.glue_sign == 2 and g.shrink_order == box.glue_order then
    w = w - math.floor(g.shrink * box.glue_set + 0.5)
  end
  return w
end

-- ボックスを，支柱を除いて測る．
-- 戻り値: top, bot（ボックスのベースラインが0．shiftは含めない）．見えるものがなければnil
box_extent = function(b)
  local H, D = b.height, b.depth
  if has_drawing(b.head) then return H, -D end
  if b.id == HLIST then
    local top, bot, nh, nd = list_extent(b.head, false, H, D)
    -- 組み終えた表のセル（入れ子の表）は，高さと深さが行のものに置き換わっている
    local cell = (b.subtype == 5)
    local nat_h = cell or math.abs(nh - H) <= 2
    local nat_d = cell or math.abs(nd - D) <= 2
    if top == nil then
      if nat_h and nat_d then return nil end
      return H, -D
    end
    local t  = nat_h and top or H
    local bt = nat_d and bot or -D
    if t > H then t = H end
    if bt < -D then bt = -D end
    return t, bt
  end
  local first, last
  local total = 0
  local n = b.head
  while n do
    local id = n.id
    local sz
    if id == HLIST or id == VLIST or id == RULE then sz = n.height + n.depth
    elseif id == GLUE then sz = set_glue(b, n)
    elseif id == KERN then sz = n.kern end
    if sz then
      total = total + sz
      if sz ~= 0 or id == HLIST or id == VLIST then
        first = first or n
        last = n
      end
    end
    n = n.next
  end
  local t, bt = H, -D
  if first and (first.id == HLIST or first.id == VLIST) then
    local t1 = box_extent(first)
    if t1 then t = H - (first.height - t1) end
  end
  -- 下端は，中身がボックスの下端まで詰まっているときだけ差し引く
  if last and (last.id == HLIST or last.id == VLIST)
     and math.abs(total - (H + D)) <= TOL then
    local _, b1 = box_extent(last)
    if b1 then bt = -D + (last.depth + b1) end
  end
  return t, bt
end

local function body_extent(head)
  local top, bot = list_extent(head, true)
  return top, bot
end

--------------------------------------------------------------------
-- セルの中の段落（縦のボックス）について，最初の行と最後の行のベースラインの位置．
-- 戻り値: yt（いちばん上の行．0以上），yb（いちばん下の行．0以下）．
--         セルのベースラインが0で上が正
--
-- p / m / b列のセルや入れ子の表では，文字の行がセルのベースライン以外にもある．
-- 「一定の高さ」と「一定の大きさ」は行ごとの量なので，いちばん上の行と
-- いちばん下の行にも当てはめる．
--
-- 行とみなすのは，段落の行（subtype 1）と表の行（subtype 4）だけ．分数や上下限の
-- ような数式の縦のボックス，先頭が罫線やグルーのボックスには，行がないものとする．
--------------------------------------------------------------------
local function vbox_lines(v, y0, yt, yb)
  local first, last
  local total = 0
  local n = v.head
  while n do
    local id = n.id
    local sz
    if id == HLIST or id == VLIST or id == RULE then sz = n.height + n.depth
    elseif id == GLUE then sz = set_glue(v, n)
    elseif id == KERN then sz = n.kern end
    if sz then
      total = total + sz
      if sz ~= 0 or id == HLIST or id == VLIST then
        first = first or n
        last = n
      end
    end
    n = n.next
  end
  -- 先頭や末尾がグルーや罫線のときは，行がないものとする
  if first and (first.id == HLIST or first.id == VLIST) then
    local y = y0 + v.height - first.height
    if first.id == VLIST then
      yt, yb = vbox_lines(first, y, yt, yb)
    elseif first.subtype == LINE or first.subtype == ALIGNROW then
      if y > yt then yt = y end
    end
  end
  if last and (last.id == HLIST or last.id == VLIST)
     and math.abs(total - (v.height + v.depth)) <= TOL then
    local y = y0 - v.depth + last.depth
    if last.id == VLIST then
      yt, yb = vbox_lines(last, y, yt, yb)
    elseif last.subtype == LINE or last.subtype == ALIGNROW then
      if y < yb then yb = y end
    end
  end
  return yt, yb
end

local function cell_lines(head, y0, depth, yt, yb)
  local n = head
  while n do
    if n.id == VLIST then
      yt, yb = vbox_lines(n, y0 - (n.shift or 0), yt, yb)
    elseif n.id == HLIST and depth < 3 then
      yt, yb = cell_lines(n.head, y0 - (n.shift or 0), depth + 1, yt, yb)
    end
    n = n.next
  end
  return yt, yb
end

--------------------------------------------------------------------
-- セルの「動かす対象」のインク境界．ruleは含めない（動かさないので）．
--------------------------------------------------------------------
local function content_extent(head)
  local top, bot
  local function take(t, b)
    if t == nil then return end
    if top == nil or t > top then top = t end
    if bot == nil or b < bot then bot = b end
  end
  local n = head
  while n do
    if n.id == GLYPH then
      local y = n.yoffset or 0
      take(n.height + y, -(n.depth) + y)
    elseif n.id == HLIST or n.id == VLIST then
      local y = -(n.shift or 0)
      take(n.height + y, -(n.depth) + y)
    elseif n.id == DISC then
      -- 改行しない限り見えるのはreplace．そこだけ数えれば足りる
      take(content_extent(n.replace))
    end
    n = n.next
  end
  return top, bot
end

--------------------------------------------------------------------
-- セルが文字を含むか．含まないもの（画像・\rule だけのセル）には
-- ベースラインがないので，行のベースラインを揃える対象にしない．
--------------------------------------------------------------------
local function has_glyph(head)
  local n = head
  while n do
    if n.id == GLYPH then return true end
    if (n.id == HLIST or n.id == VLIST or n.id == UNSET) and has_glyph(n.head) then
      return true
    end
    if n.id == DISC and (has_glyph(n.replace) or has_glyph(n.pre) or has_glyph(n.post)) then
      return true
    end
    n = n.next
  end
  return false
end

--------------------------------------------------------------------
-- 中身をupだけ上へ動かす．ruleには触らない．
--   glyph   … yoffsetは上が正
--   box     … shiftは下が正
--   leaders … 罫や箱を並べるグルー．下線（lua-ulなど），\hrulefill，\dotfill がこれに当たる．
--             字と一緒に動かさないと，下線が元の高さに取り残される．
--             罫は，高さと深さの両方が決まっているものだけを動かす．どちらかが成り行きの罫
--             （colortblの塗りがそうである）は，行の寸法に従うものなので動かさない．
--             箱は，その中身を動かす
--------------------------------------------------------------------
local move_up

local function lead_up(g, up)
  local l = g.leader
  if l.id == RULE then
    if l.height ~= RUNNING and l.depth ~= RUNNING then
      l.height = l.height + up
      l.depth  = l.depth - up
    end
  elseif l.id == HLIST then
    move_up(l.head, up)
  end
end

move_up = function(head, up)
  local n = head
  while n do
    if n.id == GLYPH then
      n.yoffset = (n.yoffset or 0) + up
    elseif n.id == HLIST or n.id == VLIST then
      n.shift = (n.shift or 0) - up
    elseif n.id == GLUE then
      if n.leader then lead_up(n, up) end
    elseif n.id == DISC then
      -- discの中も動かさないと，ハイフンだけ元の高さに取り残される．
      -- 改行したときに使われるpre / postも忘れずに動かす．
      move_up(n.pre,     up)
      move_up(n.post,    up)
      move_up(n.replace, up)
    end
    n = n.next
  end
end

--------------------------------------------------------------------
-- マクロの層（LuaTeX-jaのベースラインの補正）は字を動かすが，罫のleadersは動かさない．
-- 下線や\hrulefill が，字からδだけ離れたままになる．そこで，罫のleadersのとなりの字が
-- δだけ動いていれば，罫も同じだけ動かす．
--
--   * となりの字は，同じリストの中で，後ろ，前の順に探す（箱の中の最初の字も見る）．
--     字が動いていない所（\jacellmidoff のセル，表の外で組んだ箱）の罫は動かさない
--   * 縦のリストの中のleaders（縦に並べるもの）は扱わない
--   * 内側の表の行には入らない．その表の行を組むときに，済ませてある
--------------------------------------------------------------------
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

local function neighbor_glyph(g)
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

local function follow_leaders(head, horizontal, delta)
  local n = head
  while n do
    local id = n.id
    if id == GLUE then
      local l = n.leader
      if l and horizontal and l.id == RULE
         and l.height ~= RUNNING and l.depth ~= RUNNING then
        local g = neighbor_glyph(n)
        if g and math.abs((g.yoffset or 0) + delta) <= 1 then
          lead_up(n, -delta)
        end
      end
    elseif id == HLIST then
      if n.subtype ~= ALIGNROW then follow_leaders(n.head, true, delta) end
    elseif id == VLIST then
      follow_leaders(n.head, false, delta)
    end
    n = n.next
  end
end

--------------------------------------------------------------------
-- 行1つを処理する
--------------------------------------------------------------------
-- jacellmid.debug = trueにすると何をしたかログに出る．動かないときの一次調査用
local function dbg(...)
  if jacellmid.debug then texio.write_nl("[JACELLMID] " .. string.format(...)) end
end

--------------------------------------------------------------------
-- 横罫線とのアキを設定した行．
--
--   一定の高さ   … 支柱を，地のボディーから罫線までがrulesepになるところまで
--                   上下に広げた行．中身によらない（halfleadingなら支柱そのもの）
--   一定の大きさ … 地のボディーの上下に，はみ出してよい量（overhang）を足した範囲
--   最小距離     … 一定の大きさを超えた中身と，行の端との距離（inksep．
--                   指定がなければrulesepからoverhangを引いた量）
--
-- 中身が一定の大きさに収まっていれば，行は一定の高さのままにする．超えたときは，
-- 超えた側の行の端を，中身から最小距離のところまで広げる．上と下は別々に決める．
--
-- 文字のあるセルは行の中央へ寄せるので，寄せれば収まるなら行を広げない．
-- 収まらないときだけ，足りない総高さを上下に半分ずつ足す．
--------------------------------------------------------------------
local SLACK = 2    -- 寸法の丸めで一定の大きさをわずかに超えたものを，超えたとみなさない

local function process_row_sep(row, sh, sd, above, below, ca, cb)
  local h0, d0 = row.height, row.depth
  local body = jacellmid.body or 0
  local hl = ((sh + sd) - body) // 2
  local tau = jacellmid.overhang or 0

  -- セルの中身の範囲と，段落のいちばん上の行（yt）といちばん下の行（yb）
  local cells = {}
  local yt, yb = 0, 0
  local n = row.head
  while n do
    if is_cellish(n) then
      local t, b = body_extent(n.head)
      local ct, cb = cell_lines(n.head, 0, 0, 0, 0)
      cells[#cells+1] = { node = n, top = t, bot = b, yt = ct, yb = cb }
      if ct > yt then yt = ct end
      if cb < yb then yb = cb end
    end
    n = n.next
  end

  -- 一定の高さ．行のベースラインでは支柱を下回らない．段落のいちばん上の行と
  -- いちばん下の行では，その行のボディーからrulesepの所まで．
  -- 段落の行にも支柱の高さを与えると，支柱を持たない段落（\parbox など）の行が，
  -- rulesepが行間の半分より小さいときに，中身と関係なく伸びる
  local R0h = math.max(sh, yt + sh - hl + above)
  local R0d = math.max(sd, -yb + sd - hl + below)
  -- 一定の大きさ（ベースラインから上と下）
  local zt = yt + sh - hl + tau
  local zb = -yb + sd - hl + tau
  -- 一定の大きさに収まっている中身を動かすときに，行の端とのあいだに残す余白
  local mt = math.max(0, math.min(R0h - zt, ca))
  local mb = math.max(0, math.min(R0d - zb, cb))

  -- 1) 何も動かさないときに要る行
  local H1, D1 = math.max(h0, R0h), math.max(d0, R0d)
  for _, x in ipairs(cells) do
    if x.top then
      if x.top > zt + SLACK and x.top + ca > H1 then H1 = x.top + ca end
      if -x.bot > zb + SLACK and -x.bot + cb > D1 then D1 = -x.bot + cb end
    end
  end
  if jacellmid.mode ~= "all" and (H1 + D1) <= (sh + sd) + TOL then
    row.height, row.depth = H1, D1
    return
  end

  -- 2) 動かすまとまり．行のベースラインを揃えるとき（row）は，文字のあるセル全部で1つ．
  --    セルごとに動かすとき（cell）は，和文のあるセルがそれぞれ1つ．
  --    基準にする和文のないものは動かさない
  local groups = {}
  if jacellmid.baseline == "cell" then
    for _, x in ipairs(cells) do
      local cur = x.top and cell_ja_center(x.node.head, 0)
      if cur then
        groups[#groups+1] = { cells = { x }, cur = cur, top = x.top, bot = x.bot,
                              yt = x.yt, yb = x.yb }
        x.moving = true
      end
    end
  else
    local g = { cells = {}, yt = 0, yb = 0 }
    for _, x in ipairs(cells) do
      if has_glyph(x.node.head) then
        g.cells[#g.cells+1] = x
        if x.yt > g.yt then g.yt = x.yt end
        if x.yb < g.yb then g.yb = x.yb end
        if not g.cur then g.cur = cell_ja_center(x.node.head, 0) end
        if x.top then
          g.top = mx(g.top, x.top)
          g.bot = mn(g.bot, x.bot)
        end
      end
    end
    if g.cur and g.top then
      for _, x in ipairs(g.cells) do x.moving = true end
      groups[1] = g
    end
  end

  -- 3) 動かさないものと，一定の高さで決まる行
  local H, D = math.max(h0, R0h), math.max(d0, R0d)
  for _, x in ipairs(cells) do
    if x.top and not x.moving then
      if x.top > zt + SLACK and x.top + ca > H then H = x.top + ca end
      if -x.bot > zb + SLACK and -x.bot + cb > D then D = -x.bot + cb end
    end
  end

  -- 4) 動かすまとまりが収まるだけの総高さ．和文を支柱の中央に置いたとき，まとまりが
  --    一定の大きさを上か下に超えるなら，上にも下にも最小距離を取る．収まるなら上の余白を取る．
  --    超える側だけに最小距離を取ると，上と下の余白が違ってくる．まとまりは行の中で
  --    1か所にしか置けなくなり，大きい字が行の中央から外れる
  local e = 0
  for _, g in ipairs(groups) do
    local over = (2 * (g.top - g.cur) > 2 * zt - (sh - sd) + 2 * SLACK)
              or (2 * (g.cur - g.bot) > 2 * zb + (sh - sd) + 2 * SLACK)
    g.mt = over and ca or mt
    g.mb = over and cb or mb
    local need = (g.top - g.bot) + g.mt + g.mb - (H + D)
    if need > e then e = need end
  end
  if e > 0 then
    H = H + e // 2
    D = D + (e - e // 2)
  end
  row.height, row.depth = H, D
  dbg("row:アキのため ht %d→%d，dp %d→%d", h0, H, d0, D)

  -- 5) 収まる範囲で，行の中央へ寄せる．
  --    まとまりの中に段落があるときは，基準の和文のある行ではなく，
  --    いちばん上の行からいちばん下の行までの中央を，行の中央へ寄せる．
  --    段落だけで高さの決まる行では，これで動かす量が0になる
  local tall = (H + D) > (sh + sd) + TOL
  local target = tall and (H - D) // 2 or (sh - sd) // 2
  for _, g in ipairs(groups) do
    local up = target - (g.yt + g.yb) // 2 - g.cur
    local hi = (H - g.mt) - g.top
    local lo = (-D + g.mb) - g.bot
    if up > hi then up = hi end
    if up < lo then up = lo end
    if up ~= 0 then
      for _, x in ipairs(g.cells) do move_up(x.node.head, up) end
    end
  end
end

local function process_row(row)
  local sh, sd = row_strut(row)
  -- ストラットが見つからない行は触らない．
  -- \hline だけの行やlongtableの空行がこれに当たる
  if not sh then dbg("row ht=%d dp=%d:ストラットなし．素通し",
                     row.height, row.depth) return end

  -- 罫のleadersを，マクロの層が動かした字に合わせる
  local delta = jacellmid.delta or 0
  if delta ~= 0 then
    local c = row.head
    while c do
      if is_cellish(c) then follow_leaders(c.head, true, delta) end
      c = c.next
    end
  end

  local above, below = jacellmid.abovesep or 0, jacellmid.belowsep or 0
  local mode = jacellmid.sepmode or 0
  if mode ~= 0 then
    -- 行間（leading）= ストラットの総高さ − ボディー．
    -- ストラットは行から読むので\arraystretch にも自動で追随する．
    --
    --   mode 1 (halfleading) … 行間の半分．罫線がないときの
    --     「ボディーと行の端とのアキ」そのものなので，一定の高さは支柱と同じになる
    --   mode 2 (linegap) … 行間そのもの
    local leading = (sh + sd) - (jacellmid.body or 0)
    above = (mode == 1) and (leading // 2) or leading
    if above < 0 then above = 0 end
    below = above
  end
  -- 最小距離．指定がなければ，rulesepからoverhangを引いた量（0より小さくはしない）．
  -- 中身が一定の大きさをちょうど超えたときに要る行の端が，一定の高さの端と一致するので，
  -- はみ出しが増えていくときに行の高さが跳ばない
  local ink = jacellmid.inksep or -1
  local tau = jacellmid.overhang or 0
  local ca = (ink >= 0) and ink or math.max(0, above - tau)
  local cb = (ink >= 0) and ink or math.max(0, below - tau)
  if above > 0 or below > 0 or ca > 0 or cb > 0 then
    return process_row_sep(row, sh, sd, above, below, ca, cb)
  end

  -- ここから下は，横罫線とのアキを設定していない行
  local h0, d0 = row.height, row.depth
  local tall = (row.height + row.depth) > (sh + sd) + TOL
  -- tallモードでは伸びた行だけ．allモードでは全部（フォントサイズ違いのため）
  if jacellmid.mode ~= "all" and not tall then return end

  local target = tall and (row.height - row.depth) // 2 or (sh - sd) // 2
  dbg("row ht=%d dp=%d strut=%d/%d tall=%s target=%d",
      row.height, row.depth, sh, sd, tostring(tall), target)

  if jacellmid.baseline == "cell" then
    -- セルごとに，その中の和文を行の中央へ動かす．
    -- セルによって動かす量が違うので，行のベースラインは揃わない
    local c = row.head
    while c do
      if is_cellish(c) then           -- 行の直下のボックス = セル
        local cur = cell_ja_center(c.head, 0)
        dbg("  cell wd=%d cur=%s", c.width, tostring(cur))
        -- 和文のないセルは基準が決まらないので触らない
        if cur then
          -- 段落があるときは，いちばん上の行からいちばん下の行までの中央を寄せる
          local yt, yb = cell_lines(c.head, 0, 0, 0, 0)
          local up = target - (yt + yb) // 2 - cur
          if up ~= 0 then
            local top, bot = content_extent(c.head)
            if top and bot then
              -- 動かした結果が行からはみ出さないように詰める．
              -- 行の高さを決めている当のセルは，これでupが0になる
              if top + up > row.height  then up = row.height - top end
              if bot + up < -row.depth  then up = -row.depth - bot end
              if up ~= 0 then move_up(c.head, up) end
            end
          end
        end
      end
      c = c.next
    end
  else
    -- 行のベースラインを揃える（既定）．文字を含むセルをすべて同じ量だけ動かす．
    --
    -- 量は，行の中で最初に見つかったベースライン上の和文を行の中央へ寄せる量．
    -- ただし文字を含むどのセルも行からはみ出さない範囲に詰める．
    -- どのセルも行に収まっているので，0は必ずその範囲に入る．
    --
    -- 画像や\rule だけのセルにはベースラインがないので，揃える対象にも
    -- はみ出しの制約にも入れない（動かさない）．行の高さを画像が決めていても，
    -- 和文のラベルは行の中央に来る．
    local cur
    local lo, hi = -math.huge, math.huge
    local yt, yb = 0, 0
    local cells = {}
    local c = row.head
    while c do
      if is_cellish(c) and has_glyph(c.head) then
        cells[#cells+1] = c
        if not cur then cur = cell_ja_center(c.head, 0) end
        yt, yb = cell_lines(c.head, 0, 0, yt, yb)
        local top, bot = content_extent(c.head)
        if top and bot then
          if h0 - top < hi then hi = h0 - top end
          if -d0 - bot > lo then lo = -d0 - bot end
        end
      end
      c = c.next
    end
    dbg("  row: cur=%s 許容[%s, %s] セル%d", tostring(cur), tostring(lo), tostring(hi), #cells)
    -- 和文のない行は基準が決まらないので触らない
    if cur then
      -- 段落があるときは，いちばん上の行からいちばん下の行までの中央を寄せる
      local up = target - (yt + yb) // 2 - cur
      if up > hi then up = hi end
      if up < lo then up = lo end
      if up ~= 0 then
        for _, cc in ipairs(cells) do move_up(cc.head, up) end
      end
    end
  end
end

--------------------------------------------------------------------
-- 行の高さと深さ．行のボックスはまだないので，TeXが行を組むときと同じ規則
-- （直下のボックスとruleの高さ・深さの最大．0より小さくはならない）で求める．
-- 戻り値: 高さ，深さ，最初のunsetノード
--------------------------------------------------------------------
local function row_dims(head)
  local h, d, first = 0, 0, nil
  local n = head
  while n do
    if n.id == UNSET then
      first = first or n
      if n.height > h then h = n.height end
      if n.depth  > d then d = n.depth  end
    elseif n.id == HLIST or n.id == VLIST then
      local s = n.shift or 0
      if n.height - s > h then h = n.height - s end
      if n.depth  + s > d then d = n.depth  + s end
    elseif n.id == RULE then
      if n.height > h then h = n.height end
      if n.depth  > d then d = n.depth  end
    end
    n = n.next
  end
  return h, d, first
end

--------------------------------------------------------------------
-- コールバック本体
--
-- 行のセル（unsetノード）とそのあいだのグルーの並びが渡される．
-- 行の高さと深さは，このあとTeXがセルの最大から決める．行を伸ばすときは
-- セル1つの高さと深さを大きくしておけば，行全体がその寸法になる
-- （セルの高さと深さは，表を組み終えるときに行のものへ置き換えられる）．
--------------------------------------------------------------------
local SETTINGS = { "sepmode", "body", "abovesep", "belowsep", "overhang",
                   "inksep", "baseline", "delta" }

local function filter(head, groupcode)
  if groupcode == "fin_row" and jacellmid.mode ~= "off" then
    -- この行の表の設定．行を組んでいる所の\jacellmid@tblid が，表の通し番号である．
    -- 番号のない行（無効にした表，縦組の表）は処理しない
    local s = jacellmid.tables[tex.count["jacellmid@tblid"]]
    if not s then return head end
    for _, k in ipairs(SETTINGS) do jacellmid[k] = s[k] end
    local h, d, first = row_dims(head)
    if first then
      local row = { head = head, height = h, depth = d }
      process_row(row)
      if row.height > h then first.height = row.height end
      if row.depth  > d then first.depth  = row.depth  end
    end
  end
  return head
end

--------------------------------------------------------------------
-- 対象の環境に入るとき/出るとき．入れ子は数える．
-- @param mode     "tall"（伸びた行だけ）または"all"（全行）
-- @param abovesep 和文のボディーと上の罫線とのアキ（sp）
-- @param belowsep 同じく下側（sp）
--------------------------------------------------------------------
function jacellmid.enter(mode, abovesep, belowsep)
  if jacellmid.nest == 0 then
    jacellmid.tables = {}
    jacellmid.mode = mode
    jacellmid.abovesep = tonumber(abovesep) or 0
    jacellmid.belowsep = tonumber(belowsep) or 0
    if mode ~= "off" then
      luatexbase.add_to_callback(CBNAME, filter, CBDESC)
      jacellmid.registered = true
    end
  end
  jacellmid.nest = jacellmid.nest + 1
end

function jacellmid.leave()
  jacellmid.nest = jacellmid.nest - 1
  if jacellmid.nest <= 0 then
    jacellmid.nest = 0
    if jacellmid.registered then
      luatexbase.remove_from_callback(CBNAME, CBDESC)
      jacellmid.registered = false
    end
    jacellmid.mode = "off"
    jacellmid.tables = {}
  end
end

--------------------------------------------------------------------
-- 表の設定を受け取る．行を組むときに，その行の表の番号で引く．
-- 対象の環境の外では行を処理しないので，覚えない．
-- @param id 表の通し番号
-- @param t  設定（寸法はsp）
--------------------------------------------------------------------
function jacellmid.tell(id, t)
  if jacellmid.nest > 0 then jacellmid.tables[id] = t end
end

return jacellmid
