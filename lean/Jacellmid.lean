/-
jacellmidパッケージの理論編（doc/latex/jacellmid/jacellmid-theory-ja.pdf）の命題を，
Lean 4で書き直したもの．文とここの定理の対応は，その文書の「Leanによる確認」の節にある．

確かめ方：lean/check.sh（Lean 4とMathlibの入った作業場所で動かす）

長さは有理数で表す．縦の位置は，行のベースラインから上向きに測る．
-/
import Mathlib.Tactic.Linarith
import Mathlib.Tactic.Ring
import Mathlib.Tactic.FieldSimp
import Mathlib.Tactic.NormNum
import Mathlib.Algebra.Order.Field.Rat
import Mathlib.Algebra.Order.AbsoluteValue.Basic

namespace Jacellmid

/-! ## 行の中央と，動かす量 -/

/-- 高さ`h`，深さ`d`の行（またはボディー）の中央の，ベースラインからの高さ -/
def mid (h d : ℚ) : ℚ := (h - d) / 2

/-- 動かす量δ（下向きが正）．ボディーの高さ`p`と深さ`q`，支柱の高さ`hs`と深さ`ds` -/
def delta (p q hs ds : ℚ) : ℚ := mid p q - mid hs ds

/-- 命題「天地中央」：中身をδだけ下げると，ボディーの中心は行の中央に来る -/
theorem center_after_shift (p q hs ds : ℚ) :
    mid p q - delta p q hs ds = mid hs ds := by
  unfold delta; ring

/-- 命題「天地中央」：下げた中身が支柱に収まるなら，行の高さと深さは支柱のままである -/
theorem row_unchanged (p q hs ds δ : ℚ) (h1 : p - δ ≤ hs) (h2 : q + δ ≤ ds) :
    max hs (p - δ) = hs ∧ max ds (q + δ) = ds :=
  ⟨max_eq_left h1, max_eq_left h2⟩

/-- 例：この文書の本文の値（ボディー8.8と1.2，支柱11.9と5.1）では，δは0.4 -/
example : delta (88/10) (12/10) (119/10) (51/10) = 4/10 := by
  norm_num [delta, mid]

/-! ## δの符号 -/

/-- 支柱の高さが`a * H`，深さが`a * D`のときのδ（`c`はボディーの中心の高さ） -/
def deltaA (c a H D : ℚ) : ℚ := c - a * (H - D) / 2

/-- 系「δの符号」：δが0になるのは，`a = 2c/(H - D)`のときだけ -/
theorem deltaA_zero_iff (c a H D : ℚ) (hHD : D < H) :
    deltaA c a H D = 0 ↔ a = 2 * c / (H - D) := by
  have hpos : (0 : ℚ) < H - D := by linarith
  have hne : H - D ≠ 0 := ne_of_gt hpos
  unfold deltaA
  constructor
  · intro h
    field_simp
    linarith
  · intro h
    rw [h]
    field_simp
    ring

/-- 系「δの符号」：`a`が大きいほどδは小さい -/
theorem deltaA_anti (c a a' H D : ℚ) (hHD : D < H) (h : a < a') :
    deltaA c a' H D < deltaA c a H D := by
  unfold deltaA
  have hpos : (0 : ℚ) < H - D := by linarith
  have : a * (H - D) < a' * (H - D) := mul_lt_mul_of_pos_right h hpos
  linarith

/-- 例：この文書の本文の値では，符号が変わるのは`a = 3.8/3.4`（約1.12） -/
example : deltaA (38/10) (38/34) (119/10) (51/10) = 0 := by
  norm_num [deltaA]

/-! ## 支柱の配分（(u)pTeX） -/

/-- 配分を変えた支柱の高さと深さ（`T`は高さと深さの和，`c`はボディーの中心の高さ） -/
def splitH (T c : ℚ) : ℚ := T / 2 + c
def splitD (T c : ℚ) : ℚ := T / 2 - c

/-- 命題「支柱の配分」：高さと深さの和は変わらない -/
theorem split_total (T c : ℚ) : splitH T c + splitD T c = T := by
  unfold splitH splitD; ring

/-- 命題「支柱の配分」：行の中央は，ボディーの中心に来る -/
theorem split_mid (T c : ℚ) : mid (splitH T c) (splitD T c) = c := by
  unfold mid splitH splitD; ring

/-- 命題「2つの方法の一致」：行の下端からボディーの中心までの距離は，
中身を下げる方法でも，支柱の配分を変える方法でも，行の高さと深さの和の半分である -/
theorem same_position (p q hs ds : ℚ) :
    (mid p q - delta p q hs ds) + ds = (hs + ds) / 2
    ∧ mid p q + splitD (hs + ds) (mid p q) = (hs + ds) / 2 := by
  unfold delta mid splitD
  constructor <;> ring

/-! ## 中身を動かす量の切り詰め -/

/-- 量`u`を，範囲`[lo, hi]`に詰める -/
def clamp (u lo hi : ℚ) : ℚ := max lo (min u hi)

theorem clamp_mem (u lo hi : ℚ) (h : lo ≤ hi) :
    lo ≤ clamp u lo hi ∧ clamp u lo hi ≤ hi := by
  unfold clamp
  exact ⟨le_max_left _ _, max_le h (min_le_right _ _)⟩

theorem clamp_id (u lo hi : ℚ) (h1 : lo ≤ u) (h2 : u ≤ hi) : clamp u lo hi = u := by
  unfold clamp
  rw [min_eq_left h2, max_eq_right h1]

/-- 補題「動かせる範囲」：中身（上端`t`，下端`b`）が行に収まっていれば，
動かせる範囲`[-d - b, h - t]`は0を含む -/
theorem range_has_zero (h d t b : ℚ) (ht : t ≤ h) (hb : -d ≤ b) :
    -d - b ≤ 0 ∧ 0 ≤ h - t := ⟨by linarith, by linarith⟩

/-- 命題「はみ出さない」：範囲の中の量だけ動かした中身は，行に収まる -/
theorem stays_inside (h d t b u : ℚ) (h1 : -d - b ≤ u) (h2 : u ≤ h - t) :
    t + u ≤ h ∧ -d ≤ b + u := ⟨by linarith, by linarith⟩

/-- 命題「中央に置く」：目標`τ`といまの中心`κ`との差が範囲に入っていれば，
動かした後の中心は目標に一致する -/
theorem reaches_target (τ κ lo hi : ℚ) (h1 : lo ≤ τ - κ) (h2 : τ - κ ≤ hi) :
    κ + clamp (τ - κ) lo hi = τ := by
  rw [clamp_id _ _ _ h1 h2]; ring

/-- 命題「中央に置く」の，段落のあるとき：いまの中心`κ`から，段落のいちばん上の行と
いちばん下の行の位置`yt`，`yb`の平均だけ上の点は，動かす量が範囲に入っていれば，
動かした後に目標に一致する -/
theorem block_reaches_target (τ κ yt yb lo hi : ℚ)
    (h1 : lo ≤ τ - (yt + yb) / 2 - κ) (h2 : τ - (yt + yb) / 2 - κ ≤ hi) :
    κ + (yt + yb) / 2 + clamp (τ - (yt + yb) / 2 - κ) lo hi = τ := by
  rw [clamp_id _ _ _ h1 h2]; ring

/-- 命題「行のベースライン」：同じ量だけ動かした2つのセルのベースラインの差は，変わらない -/
theorem baseline_kept (y1 y2 u : ℚ) : (y1 + u) - (y2 + u) = y1 - y2 := by ring

/-! ## 横罫線とのアキ：一定の高さと，一定の大きさ -/

/-- 一定の高さの，ベースラインから行の端までの長さ．`y`は行の位置（上側ならいちばん上の行の高さ，
下側ならいちばん下の行の深さ），`s`は支柱（上側なら高さ，下側なら深さ），`α`は`rulesep`の値，
`l`は行間の半分 -/
def fixedEdge (y s α l : ℚ) : ℚ := max s (y + s - l + α)

/-- 一定の大きさの，ベースラインから端までの長さ．`ω`ははみ出してよい量 -/
def zoneEdge (y s l ω : ℚ) : ℚ := y + s - l + ω

/-- 定義「一定の高さと一定の大きさ」：2つの端の間は，`max (l - y) α - ω`である．
段落のない行（`y = 0`）では，`max l α - ω`になる -/
theorem fixed_sub_zone (y s α l ω : ℚ) :
    fixedEdge y s α l - zoneEdge y s l ω = max (l - y) α - ω := by
  unfold fixedEdge zoneEdge
  rcases le_total (l - y) α with h | h
  · rw [max_eq_right (by linarith), max_eq_right h]; ring
  · rw [max_eq_left (by linarith), max_eq_left h]; ring

/-- 段落のない行では，一定の高さは，支柱を`max 0 (α - l)`だけ広げたものである -/
theorem fixed_no_lines (s α l : ℚ) : fixedEdge 0 s α l = s + max 0 (α - l) := by
  unfold fixedEdge
  rcases le_total α l with h | h
  · rw [max_eq_left (by linarith), max_eq_left (by linarith)]; ring
  · rw [max_eq_right (by linarith), max_eq_right (by linarith)]; ring

/-- 一定の大きさの上の端は，ボディーの中心を支柱の中央に置いたときの，ボディーの上端に`ω`を
足した所にある（`B`はボディーの大きさ．行間の半分は`(hs + ds - B) / 2`） -/
theorem zone_is_body (hs ds B ω : ℚ) :
    zoneEdge 0 hs ((hs + ds - B) / 2) ω = mid hs ds + B / 2 + ω := by
  unfold zoneEdge mid; ring

/-- 行の端：`base`と，一定の大きさ`Z`を超えた中身`e`それぞれの`e + γ`との最大 -/
def edge (base Z γ : ℚ) : List ℚ → ℚ
  | [] => base
  | e :: es => max (if Z < e then e + γ else base) (edge base Z γ es)

theorem base_le_edge (base Z γ : ℚ) (es : List ℚ) : base ≤ edge base Z γ es := by
  induction es with
  | nil => simp [edge]
  | cons e es ih => exact le_max_of_le_right ih

/-- 命題「アキを設定した行の性質」（最小距離）：一定の大きさを超えた中身は，
行の端から`γ`以上離れる -/
theorem edge_ok (base Z γ : ℚ) (es : List ℚ) :
    ∀ e ∈ es, Z < e → e + γ ≤ edge base Z γ es := by
  induction es with
  | nil => intro e he; cases he
  | cons a es ih =>
    intro e he hz
    rcases List.mem_cons.mp he with rfl | he
    · unfold edge; rw [ite_eq_left hz]; exact le_max_left _ _
    · exact le_trans (ih e he hz) (le_max_right _ _)

/-- 命題「アキを設定した行の性質」（必要なだけ）：`base`以上で，超えた中身から`γ`以上離れる端の
うち，最も小さい -/
theorem edge_least (base Z γ H : ℚ) (es : List ℚ) (hb : base ≤ H)
    (hok : ∀ e ∈ es, Z < e → e + γ ≤ H) : edge base Z γ es ≤ H := by
  induction es with
  | nil => simpa [edge] using hb
  | cons a es ih =>
    have hrest : ∀ e ∈ es, Z < e → e + γ ≤ H :=
      fun e he => hok e (List.mem_cons_of_mem a he)
    unfold edge
    refine max_le ?_ (ih hrest)
    split_ifs with hz
    · exact hok a (List.mem_cons_self) hz
    · exact hb

/-- 命題「アキを設定した行の性質」（一定の高さ）：どの中身も一定の大きさに収まっていれば，
行の端は`base`のままである -/
theorem edge_fixed (base Z γ : ℚ) (es : List ℚ) (h : ∀ e ∈ es, e ≤ Z) :
    edge base Z γ es = base := by
  induction es with
  | nil => simp [edge]
  | cons a es ih =>
    have ha : ¬ Z < a := not_lt.mpr (h a (List.mem_cons_self))
    have hrest : ∀ e ∈ es, e ≤ Z := fun e he => h e (List.mem_cons_of_mem a he)
    unfold edge
    rw [ite_eq_right ha, ih hrest, max_self]

/-- 注意「段差」：最小距離`γ`が，一定の高さと一定の大きさの差以下なら，一定の大きさに収まる
中身は，はじめから一定の高さの端から`γ`以上離れている -/
theorem no_jump (R Z γ e : ℚ) (hγ : γ ≤ R - Z) (he : e ≤ Z) : e + γ ≤ R := by linarith

/-- 注意「段差」：最小距離を設定しないとき（`γ = max 0 (α - ω)`）．一定の高さと一定の大きさの差
`max l α - ω`が0以上なら，`γ`はその差以下である -/
theorem default_gamma_le (l α ω : ℚ) (h : 0 ≤ max l α - ω) :
    max 0 (α - ω) ≤ max l α - ω := by
  apply max_le h
  have h1 : α ≤ max l α := le_max_right l α
  linarith

/-- 注意「段差」：最小距離が0のとき，行の中にある中身（`e ≤ h0`）は，行を伸ばさない -/
theorem zero_gamma_keeps (h0 R e : ℚ) (he : e ≤ h0) :
    max (max h0 R) (e + 0) = max h0 R := by
  rw [add_zero]
  exact max_eq_left (le_trans he (le_max_left h0 R))

/-- 一定の大きさに収まっている側に取る余白 -/
def margin (R Z γ : ℚ) : ℚ := max 0 (min (R - Z) γ)

theorem margin_nonneg (R Z γ : ℚ) : 0 ≤ margin R Z γ := le_max_left _ _

theorem margin_le (R Z γ : ℚ) (h : Z ≤ R) : margin R Z γ ≤ R - Z := by
  unfold margin
  exact max_le (by linarith) (min_le_left _ _)

theorem margin_le_gamma (R Z γ : ℚ) (hγ : 0 ≤ γ) : margin R Z γ ≤ γ := by
  unfold margin
  exact max_le hγ (min_le_right _ _)

/-- まとまりが収まるのに足りない大きさ．行の高さ`H`と深さ`D`，まとまりの大きさ`S`，
上と下に取る余白`mp`，`mm` -/
def lack (H D S mp mm : ℚ) : ℚ := max 0 (S + mp + mm - (H + D))

theorem lack_nonneg (H D S mp mm : ℚ) : 0 ≤ lack H D S mp mm := le_max_left _ _

/-- 手順の4：足りない大きさを上下に半分ずつ足すと，まとまりが収まる -/
theorem fits_after (H D S mp mm : ℚ) :
    S + mp + mm ≤ (H + lack H D S mp mm / 2) + (D + lack H D S mp mm / 2) := by
  have := le_max_right 0 (S + mp + mm - (H + D))
  unfold lack; linarith

/-- 命題「アキを設定した行の性質」（必要なだけ）：高さが`H`以上，深さが`D`以上で，
まとまりの収まる行の大きさは，`H + D + lack`以上である -/
theorem size_least (H D S mp mm H' D' : ℚ) (hH : H ≤ H') (hD : D ≤ D')
    (hfit : S + mp + mm ≤ H' + D') : H + D + lack H D S mp mm ≤ H' + D' := by
  unfold lack
  rcases le_total (S + mp + mm - (H + D)) 0 with h | h
  · rw [max_eq_left h]; linarith
  · rw [max_eq_right h]; linarith

/-- 補題「半分ずつ足す」：上下に同じ量を足しても，行の中央は変わらない -/
theorem half_mid (H D e : ℚ) : mid (H + e / 2) (D + e / 2) = mid H D := by
  unfold mid; ring

/-- 手順の5：まとまりが収まる行では，動かせる範囲は空でない -/
theorem range_nonempty (H D Ep Em mp mm : ℚ) (h : (Ep - Em) + mp + mm ≤ H + D) :
    -D + mm - Em ≤ H - mp - Ep := by linarith

/-- 命題「アキを設定した行の性質」（最小距離，収まり）：範囲の中の量`u`だけ動かしたまとまりは，
行の上端から`mp`以上，下端から`mm`以上離れる -/
theorem placed_ok (H D Ep Em mp mm u : ℚ) (h1 : -D + mm - Em ≤ u) (h2 : u ≤ H - mp - Ep) :
    mp ≤ H - (Ep + u) ∧ mm ≤ D + (Em + u) := ⟨by linarith, by linarith⟩

/-- 命題「伸ばしたまとまりのアキ」：まとまりがちょうど収まる行では，アキは上が`mp`，下が`mm`になる -/
theorem exact_gap (H D Ep Em mp mm u : ℚ) (h : (Ep - Em) + mp + mm = H + D)
    (h1 : -D + mm - Em ≤ u) (h2 : u ≤ H - mp - Ep) :
    H - (Ep + u) = mp ∧ D + (Em + u) = mm := ⟨by linarith, by linarith⟩

/-- 命題「アキを設定した行の性質」（一定の高さ）：一定の大きさに収まるまとまりは，
一定の高さの行を伸ばさない -/
theorem zone_group_fits (Rp Rm Zp Zm Ep Em mp mm : ℚ) (hS : Ep - Em ≤ Zp + Zm)
    (hp : mp ≤ Rp - Zp) (hm : mm ≤ Rm - Zm) : lack Rp Rm (Ep - Em) mp mm = 0 := by
  unfold lack
  exact max_eq_left (by linarith)

/-- 命題「段落だけで高さの決まる行」：高さ`hs`，深さ`ds - y`の行（`y`はいちばん下の行の位置）では，
寄せる先は支柱の中央である．1行目にある和文は，すでにそこにある -/
theorem stack_target (hs ds y : ℚ) : mid hs (ds - y) - (0 + y) / 2 = mid hs ds := by
  unfold mid; ring

/-- 例：この文書の本文の値（行の高さ11.92，深さ5.1，`\Large`のボディーの大きさ14，最小距離3.5）
では，足りない大きさは3.98で，行の大きさは21になる -/
example : lack (1192/100) (51/10) 14 (35/10) (35/10) = 398/100 := by
  norm_num [lack]

/-! ## 行間を基準にする最小距離 -/

/-- 命題「行間の半分」：ボディーの大きさ`B`に，行間`T - B`の半分の2倍を加えると，`T`に戻る -/
theorem halfleading_noop (T B : ℚ) : B + 2 * ((T - B) / 2) = T := by ring

/-- 命題「行間の半分」：`rulesep`が行間の半分なら，一定の高さは支柱のままである -/
theorem halfleading_fixed (y s l : ℚ) (hy : 0 ≤ y) : fixedEdge y s l l = y + s := by
  unfold fixedEdge
  rw [max_eq_right (by linarith)]; ring

/-- 命題「行間」：`rulesep`が行間`2 * l`（`0 ≤ l`）なら，一定の高さの行の大きさは，
支柱の高さと深さの和に`2 * l`を足したものである -/
theorem linegap_fixed (hs ds l : ℚ) (hl : 0 ≤ l) :
    fixedEdge 0 hs (2 * l) l + fixedEdge 0 ds (2 * l) l = hs + ds + 2 * l := by
  rw [fixed_no_lines, fixed_no_lines, max_eq_right (by linarith)]; ring

/-- 命題「行間」：ボディーの大きさに，行間の2倍を加えると，`2T - B` -/
theorem linegap_total (T B : ℚ) : B + 2 * (T - B) = 2 * T - B := by ring

/-- 支柱だけで高さの決まる行で，中央に置いた大きさ`B`のボディーと，行の端とのアキは，行間の半分 -/
theorem centered_gap (T B c : ℚ) :
    splitH T c - (c + B / 2) = (T - B) / 2 ∧ splitD T c + (c - B / 2) = (T - B) / 2 := by
  unfold splitH splitD
  constructor <;> ring

/-- 系「大きい字に合わせる」：最小距離を`(T - B)/2 + (Bmax - B)/2`にすると，
大きさ`Bmax`のボディーと行の端とのアキは，行間の半分`(T - B)/2`になる -/
theorem recipe (T B Bmax : ℚ) :
    ((B + 2 * ((T - B) / 2 + (Bmax - B) / 2)) - Bmax) / 2 = (T - B) / 2 := by ring

/-! ## 横罫線のまとまり -/

/-- 太さ`w`の罫線`n`本を，間隔`s`で並べたまとまりの厚さ -/
def span (n : ℕ) (w s : ℚ) : ℚ := n * w + (n - 1) * s

theorem span_one (w s : ℚ) : span 1 w s = w := by
  unfold span; push_cast; ring

/-- 命題「横罫線のまとまり」(i)：前後に厚さの半分ずつの負のアキを入れると，
行送り方向に占める長さは0 -/
theorem group_zero (n : ℕ) (w s : ℚ) :
    -(span n w s / 2) + span n w s + -(span n w s / 2) = 0 := by ring

/-- 行の境が`y0`のとき，`k`本目（1から）の罫線の中心の位置（下向きが正） -/
def ruleMid (y0 : ℚ) (n : ℕ) (w s : ℚ) (k : ℕ) : ℚ :=
  y0 - span n w s / 2 + (k - 1) * (w + s) + w / 2

/-- 命題「横罫線のまとまり」(ii)：隣り合う罫線の中心の間隔は`w + s`で，相殺しないときと同じ -/
theorem rule_spacing (y0 : ℚ) (n : ℕ) (w s : ℚ) (k : ℕ) :
    ruleMid y0 n w s (k + 1) - ruleMid y0 n w s k = w + s := by
  unfold ruleMid; push_cast; ring

/-- 命題「横罫線のまとまり」(iii)：まとまりの上端と下端の中央は，行の境にある -/
theorem group_center (y0 : ℚ) (n : ℕ) (w s : ℚ) :
    ((y0 - span n w s / 2) + (y0 - span n w s / 2 + span n w s)) / 2 = y0 := by ring

/-- 最初の罫線の中心と最後の罫線の中心の中央も，行の境にある -/
theorem group_center_mid (y0 : ℚ) (n : ℕ) (w s : ℚ) :
    (ruleMid y0 n w s 1 + ruleMid y0 n w s n) / 2 = y0 := by
  unfold ruleMid span
  push_cast
  ring

/-- 例：この文書の本文の値（太さ0.34142，間隔2）の二重罫線の厚さ -/
example : span 2 (34142/100000) 2 = 268284/100000 := by
  norm_num [span]

/-! ## 整数の計算 -/

/-- 補題「切り捨て」：実装は長さを整数（sp）で持ち，2で割るときに切り捨てる．
誤差は1未満である -/
theorem floor_half (x : Int) : 2 * (x / 2) ≤ x ∧ x ≤ 2 * (x / 2) + 1 := by omega

end Jacellmid
