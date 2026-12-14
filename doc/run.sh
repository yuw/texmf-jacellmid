#!/bin/sh
# run.sh --- jacellmidのテスト実行
#
# Copyright (c) 2026 Yuwsuke Kieda
# MIT License．全文はリポジトリのLICENSEにある．
# <https://github.com/yuw/texmf-jacellmid>
#
#   ./run.sh measure   基本量を測ってログの[MEASURE]行を表示
#   ./run.sh visual    01-visual.pdfを作る（適用前後の目視比較）
#   ./run.sh cases     02-cases.pdfを作る（互換性ケース）
#   ./run.sh check     03-checkの数値判定（リグレッションテスト本体）
#   ./run.sh shift     04-shiftのbaselineshift挙動確認
#   ./run.sh pcolumn   05-pcolumn.pdfを作る（p{} / b{}列の判断材料）
#   ./run.sh doc       説明書（マニュアル編，技術編，タイポグラフィ編，理論編）を作る
#   ./run.sh theory    理論編の命題をLeanで確かめ，モデルと実装を照らし合わせる
#   ./run.sh uptex     (u)pTeXバックエンドの判定（uplatexが要る）
#   ./run.sh oldarray  arrayを巻き戻して（v2.6）新旧の[CHECK]出力を照合する
#   ./run.sh deps      ほかのパッケージに依存していないことを確かめる
#                      （lua-ulが無い場合と，利用者が読み込んだ場合で結果が同じか）
#   ./run.sh tagging   タグ付きPDF（tagging=on）との共存を確かめる
#                      （pdfinfoで構造木，verapdfでPDF/UA-2．無ければその項だけ飛ばす）
#   ./run.sh crosstl   別のTeX Liveを実機で走らせて出力を照合する
#                      例: JACELLMID_OTHER_TL=/usr/local/texlive/2025 ./run.sh crosstl
#   ./run.sh probe     probe.luaの動作確認（subtype一覧とダンプ）
#   ./run.sh all
#   ./run.sh clean     生成物をbackup/に退避（削除はしない）

set -e

# max_print_lineを広げないと\typeout の行が79バイトで折り返され，
# [MEASURE]行の後半（MISALIGNなど）が読めなくなる．
# コマンドラインオプションではなく環境変数で渡す（luatexはこれを見る）．
max_print_line=10000
export max_print_line
LUALATEX="lualatex -interaction=nonstopmode -file-line-error"

# このスクリプトはtexmfツリーの doc/ に置いてある．
# リポジトリのトップがtexmfツリーそのものなので，1つ上がツリーの根になる．
#
#   <root>/            ← TEXMF．ここをkpathseaに見せる
#   ├── doc/
#   │   ├── run.sh     ← これ
#   │   ├── test/      テストと計測（gitの管理外）
#   │   ├── backup/    退避先（gitの管理外）
#   │   └── latex/jacellmid/
#   └── tex/{latex,lualatex}/jacellmid/
HERE=$(cd "$(dirname "$0")" && pwd)   # <root>/doc
TEXMF=$(dirname "$HERE")              # <root>
TESTDIR="$HERE/test"
DOCDIR="$HERE/latex/jacellmid"
BACKUPDIR="$HERE/backup"

# TEXMFAUXTREESで「追加のツリー」として見せる（末尾のコンマが要る）．
#
# TEXMFHOMEを上書きしないこと．利用者が ~/Library/texmfなどに置いている
# ものが見えなくなる．TEXMFAUXTREESなら足すだけで済む．
#
# この形でテストすると，実際にインストールしたときと同じ探索経路を通る．
# .sty / .defはtex/latex/，.luaはtex/lualatex/からkpathseaが見つける．
TEXMFAUXTREES="$TEXMF,"
export TEXMFAUXTREES

die() { echo "ERROR: $*" >&2; exit 1; }

# ログにTeXのエラーが出ていないかを見る．
#
# **これを見ないと穴が空く．** nonstopmodeではエラーがあってもexit 0で
# 終わることがあり，[CHECK] RESULT: PASS だけを見ていると素通しになる．
# たとえば，キー宣言の中に生の = を書くと
# 「Misplaced '=' in key-value input」が出るが，判定は通る．
#
# -file-line-error を付けてあるので，エラーは ./file:行: か ! で始まる．
# Error を含む語（infwarerr など）にマッチさせないよう，行頭だけを見る．
# ログに書き出した\showbox 形式のボックスから，横罫線の色を上から順に並べる．
# 07-uptex.texの罫線の色の検査で使う（(u)pTeXはTeXの中からspecialを読めない）．
#   $1 ログ  $2 開始マーカー  $3 終了マーカー
rulecolors() {
    sed -n "/\[$2\]/,/\[$3\]/p" "$1" | awk '
      /\\special\{color push rgb / {
          match($0, /rgb [0-9.]+ [0-9.]+ [0-9.]+/)
          st[++d] = substr($0, RSTART + 4, RLENGTH - 4); next }
      /\\special\{color pop\}/ { if (d > 0) d--; next }
      /\\rule\([0-9.]+\+[0-9.]+\)x[0-9.]+/ {
          w = $0; sub(/.*\)x/, "", w); if (w + 0 < 1) next
          c = (d > 0) ? st[d] : "0 0 0"
          n = (c == "1 0 0") ? "赤" : (c == "0 0 1") ? "青" : (c == "0 0 0") ? "黒" : c
          out = out (out == "" ? "" : ",") n }
      END { print out }'
}

# [CHECK]行だけを取り出す．RESULT行の末尾にページ出力（[1{...}]）や
# 入力ファイル名（(./...)）が続くことがあるので落としてから比べる．
checklines() {
    grep -E '^\[CHECK\]' "$1" | sed -e 's/ \[[0-9].*//' -e 's/ (\.\/.*//'
}

texerr() {
    # grep -c はマッチ0のときexit 1を返す．|| echo 0 と書くと
    # 出力が「0」と「0」の2行になって数値比較が壊れる．
    # -q で有無だけ見て，件数は必要になってから数える．
    #
    # \CheckCommand の警告（Command \foo has changed）もここで落とす．
    # jacellmidが想定していない定義を上書きした，という意味だからである．
    # たとえば，colortblの\hline を上書きして罫線の色を消すと，この警告が出る．
    pat='^\./|^! |^LaTeX Warning: Command .* has changed\.'
    grep -qE "$pat" "$1" 2>/dev/null || return 0
    echo "FAIL: $1 にTeXのエラーか\\CheckCommandの警告があります"
    grep -E "$pat" "$1" | head -10
    return 1
}

command -v lualatex >/dev/null 2>&1 || die "lualatexが見つかりません．TeX Liveを入れてください．"

build() {
    cd "$TESTDIR" || die "test/がありません"
    $LUALATEX "$1.tex" > "$1.out" 2>&1 || {
        echo "--- コンパイル失敗: $1.tex ---"
        grep -E '^\./|^!|Error' "$1.out" | head -40
        return 1
    }
    texerr "$1.out" || return 1
    echo "OK: test/$1.pdf"
}

case "${1:-all}" in
    measure)
        build 00-measure
        echo
        echo "==== 実測値 ===="
        grep '\[MEASURE\]' "$TESTDIR/00-measure.out" || echo "(MEASURE行なし)"
        echo
        echo "ドキュメントの「ずれの大きさ」の表と突き合わせること．"
        ;;
    visual)
        build 01-visual
        echo "test/01-visual.pdfを目で見て確認してください．"
        ;;
    cases)
        build 02-cases
        echo "test/02-cases.pdfを目で見て確認してください．"
        ;;
    check)
        build 03-check || true
        echo
        echo "==== 数値判定 ===="
        grep '\[CHECK\]' "$TESTDIR/03-check.out" || echo "(CHECK行なし)"
        grep -q '\[CHECK\] RESULT: PASS' "$TESTDIR/03-check.out" || {
            echo "FAIL"; exit 1; }
        texerr "$TESTDIR/03-check.out" || exit 1
        echo "PASS"
        ;;
    probe)
        cd "$TESTDIR" || die "test/がありません"
        cat > _probe-run.tex <<'EOF'
\documentclass[a4paper,10pt]{ltjsarticle}
\usepackage{array}
\begin{document}
\directlua{dofile("probe.lua")}
\directlua{probe.subtypes()}
\setbox0\hbox{\begin{tabular}{|c|c|}\hline 和文 & Latin \\\hline\end{tabular}}
\directlua{probe.dump(0)}
\directlua{probe.check(0)}
\copy0
\end{document}
EOF
        $LUALATEX _probe-run.tex > _probe-run.out 2>&1 || true
        grep -E '\[PROBE\]|\[CHECK\]' _probe-run.out || {
            echo "PROBE出力がありません．ログを確認してください:"
            tail -30 _probe-run.out
        }
        ;;
    tagging)
        cd "$TESTDIR" || die "test/がありません"
        echo "==== タグ付きPDFとの共存 ===="
        ok=1
        # 3つの版を組む．0=読み込まない 1=既定 2=横罫線とのアキあり
        for m in 0 1 2; do
            for pass in 1 2; do
                $LUALATEX -jobname=08-tagging-$m \
                    "\def\JCMMODE{$m}\input{08-tagging.tex}" \
                    > 08-tagging-$m.out 2>&1 || true
            done
            # LaTeX 2025-11-01より前のカーネルは tagging キーを知らない
            # （testphase=... の時代）．タグ付けが効かないまま組まれるので，
            # 何を比べても意味がない．ここで全部飛ばす．
            # TeX Live 2025を初期状態のまま更新していないと2024-11-01である
            # （同じTL2025でも凍結版は2025-11-01）．
            if [ $m = 0 ] && grep -q "document/metadata/tagging' is unknown" 08-tagging-0.out; then
                echo "SKIP: このLaTeXカーネルは\\DocumentMetadata{tagging=on}を知りません（2025-11-01より前）．"
                exit 0
            fi
            texerr 08-tagging-$m.out || ok=0
        done
        # 構造木（Table/TR/TDとテキスト）が3版で一致するか
        if command -v pdfinfo >/dev/null 2>&1; then
            for m in 0 1 2; do
                pdfinfo -struct-text 08-tagging-$m.pdf > 08-tagging-$m.struct 2>&1
            done
            if [ -s 08-tagging-0.struct ] \
               && cmp -s 08-tagging-0.struct 08-tagging-1.struct \
               && cmp -s 08-tagging-0.struct 08-tagging-2.struct; then
                echo "[CHECK] 構造木: 3版が一致（$(wc -l < 08-tagging-0.struct | tr -d ' ')行）"
            else
                echo "[CHECK] 構造木: 一致しない   <-- NG"
                diff 08-tagging-0.struct 08-tagging-1.struct | head -5
                diff 08-tagging-0.struct 08-tagging-2.struct | head -5
                ok=0
            fi
        else
            echo "SKIP: pdfinfoがないので構造木は比べていません．"
        fi
        # PDF/UA-2
        if command -v verapdf >/dev/null 2>&1; then
            for m in 0 1 2; do
                r=$(verapdf -f ua2 --format text 08-tagging-$m.pdf 2>/dev/null \
                    | grep -oE '^(PASS|FAIL)' | head -1)
                echo "[CHECK] PDF/UA-2（版$m）: ${r:-判定できず}"
                [ "$r" = PASS ] || ok=0
            done
        else
            echo "SKIP: verapdfがないのでPDF/UA-2は検証していません．"
        fi
        # 既存の数値判定をtagging=onで走らせ，[CHECK]行が通常版と一致するか．
        # タグ付けが中央そろえ・罫線・横罫線とのアキに影響しないことを見る．
        # ここではTeXのエラーは見ない．TL2025のタグ付け（tagpdf 0.99y）は
        # 06-regressの\multirow の表で\ERRORtbl を出すが，jacellmidを
        # 読み込まなくても同じ4件が出る（jacellmid由来ではない）．
        for t in 03-check 06-regress; do
            $LUALATEX -jobname=$t-plain "\input{$t.tex}" > /dev/null 2>&1 || true
            $LUALATEX -jobname=$t-tag \
                "\DocumentMetadata{tagging=on}\input{$t.tex}" > /dev/null 2>&1 || true
            checklines $t-plain.log > $t-plain.chk
            checklines $t-tag.log > $t-tag.chk
            if [ -s $t-plain.chk ] && cmp -s $t-plain.chk $t-tag.chk; then
                echo "[CHECK] $t: tagging=onでも[CHECK]行が一致（$(wc -l < $t-plain.chk | tr -d ' ')行）"
            else
                echo "[CHECK] $t: tagging=onで[CHECK]行が変わった   <-- NG"
                diff $t-plain.chk $t-tag.chk | head -5
                ok=0
            fi
        done
        [ $ok = 1 ] || { echo "FAIL"; exit 1; }
        echo "PASS"
        ;;
    uptex)
        cd "$TESTDIR" || die "test/がありません"
        command -v uplatex >/dev/null 2>&1 || die "uplatexが見つかりません．"
        uplatex -interaction=nonstopmode -file-line-error 07-uptex.tex \
            > 07-uptex.out 2>&1 || true
        # 相互参照のために2回
        uplatex -interaction=nonstopmode -file-line-error 07-uptex.tex \
            > 07-uptex.out 2>&1 || true
        if command -v dvipdfmx >/dev/null 2>&1; then
            dvipdfmx -q 07-uptex.dvi >/dev/null 2>&1 && echo "OK: test/07-uptex.pdf"
        fi
        echo
        echo "==== (u)pTeXバックエンドの判定 ===="
        grep '\[CHECK\]' 07-uptex.out || echo "(CHECK行なし)"
        grep -q '\[CHECK\] RESULT: PASS' 07-uptex.out || { echo "FAIL"; exit 1; }
        texerr 07-uptex.out || exit 1
        # 罫線の色．(u)pTeXではTeXの中から色のspecialを読めないので，
        # 07-uptex.texがログに書き出したボックスの中身をここで読む．
        # 横罫線は「高さ・深さ・幅がどれも数値で，幅が1pt以上」のruleである
        # （縦罫線は高さが*，ストラットは幅が0）．
        got=$(rulecolors 07-uptex.log RULECOLOR-BEGIN RULECOLOR-END)
        want="赤,赤,青,赤,赤"
        if [ "$got" = "$want" ]; then
            echo "[CHECK] RULECOLOR: $got"
        else
            echo "[CHECK] RULECOLOR: 期待 $want だが ${got:-（読み取れず）}   <-- NG"
            echo "FAIL"; exit 1
        fi
        echo "PASS"
        ;;
    doc)
        cd "$DOCDIR" || die "$DOCDIRがありません"
        # 説明書は4編あり，それぞれに日本語版（-ja）と英語版（-en）がある．
        # 見本の表は実際に組み，数値は組んだあとで測って出す
        # （jacellmid-doc.sty，jacellmid-doc.lua）．
        #
        # 先に，説明書の本体では測れない値を作る補助の文書を組む．
        #   jacellmid-doc-booktabs.tex … booktabsと併用したときの値（LuaLaTeX）
        #   jacellmid-doc-uptex.tex    … (u)pTeXでの値（upLaTeX．DVIは使わない）
        # 結果は.datに書き出され，説明書が読み込む．.datは配布物に含める．
        #
        # ログを<名前>.outに落としてはいけない．.outはhyperrefがしおりに使う
        # ファイル名で，上書きするとログをLaTeXが読み込んでしまう．
        log=jacellmid.build.log
        $LUALATEX jacellmid-doc-booktabs.tex > "$log" 2>&1 </dev/null || {
            echo "--- コンパイル失敗: jacellmid-doc-booktabs.tex ---"
            grep -E '^\./|^!|Error' "$log" | head -40; exit 1; }
        texerr "$log" || exit 1
        if command -v uplatex >/dev/null 2>&1; then
            uplatex -interaction=nonstopmode -file-line-error jacellmid-doc-uptex.tex \
                > "$log" 2>&1 </dev/null || {
                echo "--- コンパイル失敗: jacellmid-doc-uptex.tex ---"
                grep -E '^\./|^!|Error' "$log" | head -40; exit 1; }
            texerr "$log" || exit 1
        else
            echo "SKIP: uplatexがないので，(u)pTeXでの値は前に作ったもの（.dat）を使います．"
        fi
        for d in jacellmid-ja jacellmid-technical-ja jacellmid-typography-ja jacellmid-theory-ja \
                 jacellmid-en jacellmid-technical-en jacellmid-typography-en jacellmid-theory-en; do
            # 目次と相互参照のために2回まわす
            for i in 1 2; do
                $LUALATEX "$d.tex" > "$log" 2>&1 </dev/null || {
                    echo "--- コンパイル失敗: $d.tex ---"
                    grep -E '^\./|^!|Error' "$log" | head -40; exit 1; }
            done
            texerr "$log" || exit 1
            # 文に書いた値と測った値の食い違い，参照の抜け，行のはみ出し
            if grep -E 'jcmdoc: MISMATCH|(Reference|Citation).*undefined|^Overfull|Missing character' \
                    "$d.log" > /dev/null; then
                echo "FAIL: $d.logに食い違いか体裁の問題があります"
                grep -E 'jcmdoc: MISMATCH|(Reference|Citation).*undefined|^Overfull|Missing character' \
                    "$d.log" | head -20
                exit 1
            fi
            # 英語版は，日本語版と同じ見本を同じ数だけ測っていること
            case "$d" in
                *-en)
                    ja="${d%-en}-ja"
                    if [ "$(grep -c '^jcmdoc: ' "$d.log")" != "$(grep -c '^jcmdoc: ' "$ja.log")" ]; then
                        echo "FAIL: $d.texの実測の数が$ja.texと違います" \
                             "（$(grep -c '^jcmdoc: ' "$d.log")件と$(grep -c '^jcmdoc: ' "$ja.log")件）"
                        exit 1
                    fi ;;
            esac
            echo "OK: doc/latex/jacellmid/$d.pdf（実測$(grep -c '^jcmdoc: ' "$d.log")件，食い違いなし）"
        done
        ;;
    theory)
        # 理論編（jacellmid-theory-ja.tex，jacellmid-theory-en.tex）の確認．
        #   (1) 命題をLeanで確かめる（lean/check.sh）．Leanの作業場所がなければ飛ばす
        #   (2) モデル（theory-model.lua．式を実装とは独立に書いたもの）の予測と，
        #       組んだ表の実測を比べる（09-theory.tex）
        if [ -x "$TEXMF/lean/check.sh" ]; then
            set +e
            "$TEXMF/lean/check.sh"; st=$?
            set -e
            case $st in
                0) ;;
                2) echo "SKIP: Leanの作業場所がないので，Leanでの確認はしていません．" ;;
                *) echo "FAIL: Leanの証明が通りません"; exit 1 ;;
            esac
        fi
        build 09-theory || true
        echo
        echo "==== モデルと実装の照らし合わせ ===="
        grep -E '^\[THEORY\] (----|=====|RESULT|支柱だけの行|2回目の伸長)' "$TESTDIR/09-theory.out" || echo "(THEORY行なし)"
        grep -E '^\[THEORY\].*NG$' "$TESTDIR/09-theory.out" | head -20 || true
        if grep -q '\[THEORY\] RESULT: PASS' "$TESTDIR/09-theory.out"; then
            echo "PASS"
        else
            echo "FAIL"
            exit 1
        fi
        ;;
    crosstl)
        # 別のTeX Liveを実機で走らせ，[CHECK]出力がこちらと一致するか見る．
        # 巻き戻し（oldarray）はarrayだけを差し替える模擬なので，
        # longtableなど他のパッケージの世代までは合わせられない．
        # 実機があるならこちらのほうが確実である．
        other=${JACELLMID_OTHER_TL:-/usr/local/texlive/2025}
        obin="$other/bin/universal-darwin"
        [ -x "$obin/lualatex" ] || die "$obin/lualatexがありません（JACELLMID_OTHER_TLで指定できます）"
        cd "$TESTDIR" || die "test/がありません"
        here_bin=$(dirname "$(command -v lualatex)")
        for tag in this other; do
            case $tag in
                this)  bin="$here_bin" ;;
                other) bin="$obin" ;;
            esac
            "$bin/lualatex" -interaction=nonstopmode -file-line-error -jobname=cross-$tag \
                "\\input{06-regress.tex}" > cross-$tag.out 2>&1 || true
            if [ -x "$bin/uplatex" ]; then
                "$bin/uplatex" -interaction=nonstopmode -file-line-error -jobname=crossup-$tag \
                    "\\input{07-uptex.tex}" > crossup-$tag.out 2>&1 || true
            fi
        done
        rc=0
        for f in cross-this cross-other crossup-this crossup-other; do
            [ -f "$f.out" ] || continue
            texerr "$f.out" || rc=1
        done
        for pair in cross crossup; do
            [ -f "$pair-this.out" ] || continue
            [ -f "$pair-other.out" ] || continue
            grep '\[CHECK\]' "$pair-this.out"  | sed 's/ \[[0-9].*//' > "$pair-this.chk"
            grep '\[CHECK\]' "$pair-other.out" | sed 's/ \[[0-9].*//' > "$pair-other.chk"
            echo
            echo "==== $pair: $(command -v lualatex | sed 's|/bin/.*||')と$other ===="
            grep -h '\[INFO\] array' "$pair-this.out" "$pair-other.out" || true
            if diff -q "$pair-this.chk" "$pair-other.chk" >/dev/null; then
                echo "一致: $(wc -l < "$pair-this.chk" | tr -d ' ')行"
            else
                diff "$pair-this.chk" "$pair-other.chk" | head -30
                rc=1
            fi
        done
        [ "$rc" -eq 0 ] && echo && echo "PASS" || { echo; echo "FAIL"; exit 1; }
        ;;
    oldarray)
        # TeX Live 2025相当のarray（v2.6）に巻き戻して同じ内容を走らせ，
        # 新arrayのときと[CHECK]出力が1行も違わないことを確かめる．
        #
        # longtableのケースは両方で飛ばす（\JCMNOLT）．TL2026のlongtable.styは
        # array 2.7bの内部命令を使うので，arrayだけ巻き戻すと壊れるためである．
        # これは巻き戻しという模擬のほうの限界で，本物のTL2025では
        # longtableも2025版なので問題にならない．
        cd "$TESTDIR" || die "test/がありません"
        $LUALATEX "\def\JCMNOLT{}\input{06-regress.tex}" \
            > 06-newarray.out 2>&1 || true
        $LUALATEX "\def\JCMOLDARRAY{}\def\JCMNOLT{}\input{06-regress.tex}" \
            > 06-oldarray.out 2>&1 || true
        for f in 06-newarray 06-oldarray; do
            grep -q '\[CHECK\] RESULT: PASS' "$f.out" || {
                echo "FAIL: $fがPASSしていません"
                grep -E '^\./|^!|Error' "$f.out" | head -20
                exit 1
            }
            texerr "$f.out" || exit 1
        done
        # 行末に紛れ込むページ番号などを落としてから比べる
        sed 's/ \[1{.*//' 06-newarray.out | grep '\[CHECK\]' > 06-newarray.chk
        sed 's/ \[1{.*//' 06-oldarray.out | grep '\[CHECK\]' > 06-oldarray.chk
        echo
        echo "==== 新array/旧arrayの照合 ===="
        if diff -q 06-newarray.chk 06-oldarray.chk >/dev/null; then
            echo "一致: $(wc -l < 06-newarray.chk | tr -d ' ')行の[CHECK]が新旧で同一"
            grep -h '\[INFO\]' 06-newarray.out 06-oldarray.out || true
            echo "PASS"
        else
            echo "不一致:"
            diff 06-newarray.chk 06-oldarray.chk | head -40
            echo "FAIL"
            exit 1
        fi
        # (u)pTeX側も同じ照合をする
        if command -v uplatex >/dev/null 2>&1; then
            # longtableは両方で飛ばす（\JCMNOLT）．理由はLuaTeX側と同じで，
            # arrayだけ巻き戻すとTL2026のlongtable.styが壊れるためである．
            uplatex -interaction=nonstopmode -jobname=07-newarray \
                "\\def\\JCMNOLT{}\\input{07-uptex.tex}" > 07-newarray.out 2>&1 || true
            uplatex -interaction=nonstopmode -jobname=07-oldarray \
                "\\def\\JCMOLDARRAY{}\\input{07-uptex.tex}" > 07-oldarray.out 2>&1 || true
            grep '\[CHECK\]' 07-newarray.out | sed 's/ \[[0-9].*//' > 07-newarray.chk
            grep '\[CHECK\]' 07-oldarray.out | sed 's/ \[[0-9].*//' > 07-oldarray.chk
            echo
            echo "==== (u)pTeX側の照合 ===="
            if diff -q 07-newarray.chk 07-oldarray.chk >/dev/null; then
                echo "一致: $(wc -l < 07-newarray.chk | tr -d ' ')行"
                grep -h '\[INFO\] array' 07-newarray.out 07-oldarray.out || true
                echo "PASS"
            else
                diff 07-newarray.chk 07-oldarray.chk | head -20
                echo "FAIL"
                exit 1
            fi
        else
            echo "SKIP: uplatexがないので(u)pTeX側の照合はしていません．"
        fi
        ;;
    deps)
        # jacellmidが読み込むのはarrayだけ，という約束を確かめる．
        #
        # (1) 配布ファイルの中身を見る．\RequirePackage はarrayだけ，
        #     Luaからほかのファイルを読み込まないこと．
        # 1行に複数あっても拾えるよう，1つずつ取り出してから見る
        bad=$(grep -noE 'RequirePackage(\[[^]]*\])?\{[^}]*\}' "$TEXMF"/tex/latex/jacellmid/* \
              | grep -v '{array}$' || true)
        [ -z "$bad" ] || { echo "FAIL: array以外を読み込んでいます"; echo "$bad"; exit 1; }
        bad=$(grep -nE '(^|[^.[:alnum:]_])(require|dofile|loadfile)[ ("'"'"']' \
              "$TEXMF"/tex/lualatex/jacellmid/*.lua | grep -v '^[^:]*:[0-9]*: *--' || true)
        [ -z "$bad" ] || { echo "FAIL: Luaからほかのファイルを読み込んでいます"; echo "$bad"; exit 1; }
        echo "OK: 読み込むパッケージはarrayだけ"
        # (2) lua-ulのファイルが見つからない場合と，利用者がlua-ulを読み込んだ場合とで，
        #     何もしないときと[CHECK]出力が1行も違わないこと．
        #     ノード層が，lua-ulのファイル（pre_append_to_vlist_filter.lua）の
        #     有無によらずに働くことを見る．
        cd "$TESTDIR" || die "test/がありません"
        $LUALATEX "\input{06-regress.tex}" > 06-deps-plain.out 2>&1 || true
        $LUALATEX "\def\JCMNOLUAUL{}\input{06-regress.tex}" > 06-deps-none.out 2>&1 || true
        runs="06-deps-plain 06-deps-none"
        if kpsewhich lua-ul.sty >/dev/null 2>&1; then
            $LUALATEX "\def\JCMLUAUL{}\input{06-regress.tex}" > 06-deps-with.out 2>&1 || true
            runs="$runs 06-deps-with"
        else
            echo "SKIP: lua-ulがないので，読み込んだ場合は試していません．"
        fi
        for f in $runs; do
            grep -q '\[CHECK\] RESULT: PASS' "$f.out" || {
                echo "FAIL: $fがPASSしていません"
                grep -E '^\./|^!|Error|NG' "$f.out" | head -20
                exit 1
            }
            texerr "$f.out" || exit 1
            checklines "$f.out" > "$f.chk"
            grep -h '\[INFO\] pre_append' "$f.out" | sed "s/^/$f: /" || true
        done
        # まねが効いていること（効いていなければ，この検査は何も見ていない）
        grep -q '\[INFO\] pre_append_to_vlist_filter = no' 06-deps-none.out || {
            echo "FAIL: lua-ulのファイルを隠せていません（検査になっていません）"; exit 1; }
        for f in $runs; do
            [ "$f" = 06-deps-plain ] && continue
            diff -q 06-deps-plain.chk "$f.chk" >/dev/null || {
                echo "不一致: 06-deps-plainと$f"
                diff 06-deps-plain.chk "$f.chk" | head -40
                echo "FAIL"; exit 1
            }
        done
        echo "一致: $(wc -l < 06-deps-plain.chk | tr -d ' ')行の[CHECK]がどの場合も同一"
        echo "PASS"
        ;;
    regress)
        build 06-regress || true
        echo
        echo "==== 互換性の自動判定 ===="
        grep '\[CHECK\]' "$TESTDIR/06-regress.out" || echo "(CHECK行なし)"
        if grep -q '\[CHECK\] RESULT: PASS' "$TESTDIR/06-regress.out"; then
            echo "PASS"
        else
            echo "FAIL"
            exit 1
        fi
        ;;
    pcolumn)
        build 05-pcolumn
        echo "test/05-pcolumn.pdfを目で見て，p{} / b{}列の扱いを決めてください．"
        ;;
    shift)
        build 04-shift || true
        echo
        grep '\[SHIFT\]' "$TESTDIR/04-shift.out" || echo "(SHIFT行なし)"
        ;;
    all)
        # checkとregressは失敗したら止める（set -eが効く）
        "$0" measure
        "$0" check
        "$0" regress
        "$0" deps
        "$0" theory
        "$0" oldarray
        "$0" visual
        "$0" cases
        "$0" pcolumn
        "$0" doc
        "$0" tagging
        # uplatexが入っていない環境でもallが通るようにする
        if command -v uplatex >/dev/null 2>&1; then
            "$0" uptex
        else
            echo "SKIP: uplatexがないので(u)pTeXバックエンドは試していません．"
        fi
        # 別のTeX Liveがあれば実機で突き合わせる
        other=${JACELLMID_OTHER_TL:-/usr/local/texlive/2025}
        if [ -x "$other/bin/universal-darwin/lualatex" ]; then
            "$0" crosstl
        else
            echo "SKIP: $otherがないのでTeX Live間の照合はしていません．"
        fi
        ;;
    clean)
        # 削除はしない．日付つきのbackup/に退避するだけ（安全側）．
        #
        # 説明書のPDFと.datは退避の対象にしない．**あれは配布物**で，
        # gitで管理している成果物である．中間ファイルと一緒に片づけては
        # いけない．組み直したいなら ./run.sh doc．
        stamp=$(date +%Y%m%d)
        dest="$BACKUPDIR/$stamp/build-$(date +%H%M%S)"
        mkdir -p "$dest"
        moved=0
        for f in "$TESTDIR"/*.aux "$TESTDIR"/*.log "$TESTDIR"/*.pdf "$TESTDIR"/*.out \
                 "$TESTDIR"/*.dvi "$TESTDIR"/*.chk \
                 "$DOCDIR"/*.aux "$DOCDIR"/*.log \
                 "$DOCDIR"/*.toc "$DOCDIR"/*.out "$DOCDIR"/*.dvi; do
            [ -e "$f" ] || continue
            mv "$f" "$dest/" && moved=$((moved + 1))
        done
        if [ "$moved" -eq 0 ]; then
            rmdir "$dest" 2>/dev/null || true
            echo "退避するものはありませんでした．"
        else
            echo "$moved個のファイルを$destに退避しました．"
        fi
        ;;
    *)
        sed -n '2,17p' "$0"
        exit 1
        ;;
esac
