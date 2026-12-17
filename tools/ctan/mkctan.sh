#!/bin/sh
# mkctan.sh --- CTANに出すアーカイブを作る
#
# Copyright (c) 2026 Yuwsuke Kieda
# MIT License．全文はリポジトリのLICENSEにある．
# <https://github.com/yuw/texmf-jacellmid>
#
#   build/ctan/jacellmid.zip（展開するとjacellmid/．CTANに出すのはこれだけ）
#   build/ctan/jacellmid.tds.zip（同じファイルをTDSの形に並べたもの．空のTEXMFに入れて組む確認用で，
#     CTANには出さない）
# READMEは，このリポジトリのREADME.md，README-ja.mdではなく，CTAN用のctan/README.md，ctan/README-ja.mdを入れる．
# 説明書は，マニュアル（jacellmid-en，jacellmid-ja）と，それを組むための部品だけを入れる．
# 技術編，タイポグラフィ編，理論編（.texと.pdf），試験（doc/test/），試験と説明書を組むスクリプト（doc/run.sh），
# Leanのファイル（lean/）は入れない．これらはリポジトリにあり，CTAN用のREADMEとマニュアルがリポジトリを案内する．
# マニュアルのPDFは，並べたソースとsty，def，luaだけで組み直して入れ，リポジトリに登録してあるPDFと
# ページ数が同じことを確かめる．
# 使い方：sh tools/ctan/mkctan.sh
#   版番号や日付が食い違う，などの問題があれば止まる．
#   TEXBINにTeX Liveの実行ファイルのディレクトリを指定できる．
# 中身は，gitに登録したファイルだけから作る．配る範囲にgitに登録していないファイルがあれば止まる
# （置いたままのメモや下書きを配らないため．配るならgit addしてから作る）．
# コミットの前に試すときは，MKCTAN_UNTRACKED=1を付けると，登録していないファイルも入れる．
# 前に作ったものは消さずに，build/backup/に移す．
set -e
root=$(cd "$(dirname "$0")/../.." && pwd)
cd "$root"
TEXBIN=${TEXBIN:-/usr/local/texlive/2026/bin/universal-darwin}
[ -d "$TEXBIN" ] && PATH=$TEXBIN:$PATH
export PATH
name=jacellmid
out="$root/build/ctan"
stage="$out/stage"
texdir=tex/latex/$name
luadir=tex/lualatex/$name
docdir=doc/latex/$name
# アーカイブに入れる説明書（マニュアル）と，入れない説明書（版の検査だけをする）
docs="$name-en $name-ja"
repodocs="$name-technical-en $name-typography-en $name-theory-en
  $name-technical-ja $name-typography-ja $name-theory-ja"

fail() { echo "mkctan: $*" >&2; exit 1; }

if [ -e "$out" ]; then
  old="$root/build/backup/$(date +%Y%m%d)"
  mkdir -p "$old"
  mv "$out" "$old/ctan.$(date +%Y%m%d_%H%M%S)"
fi
mkdir -p "$stage/$name" "$stage/tds" "$stage/docbuild"
pkg="$stage/$name"
tds="$stage/tds"

# 1. 版番号と日付（jacellmid.styの\ProvidesPackageが基準）
provides=$(sed -n 's/^\\ProvidesPackage{jacellmid}\[\([0-9/]*\) v\([0-9.]*\) .*/\1 \2/p' $texdir/$name.sty)
date=${provides% *}; ver=${provides#* }
[ -n "$date" ] && [ -n "$ver" ] || fail "cannot read \\ProvidesPackage"
isodate=$(echo "$date" | tr / -)
jdate=$(echo "$date" | awk -F/ '{printf "%d年%d月%d日", $1, $2, $3}')
for f in $name-luatex $name-ptex $name-oldarray; do
  grep -q "^\\\\ProvidesFile{$f.def}\\[$date v$ver " $texdir/$f.def || fail "$f.def: version/date is not '$date v$ver'"
done
grep -q "^jacellmid.version = \"v$ver\"$" $luadir/$name.lua || fail "$name.lua: version is not 'v$ver'"
grep -q "^\\\\ProvidesPackage{$name-doc}\\[$date v$ver " $docdir/$name-doc.sty || fail "$name-doc.sty: version/date is not '$date v$ver'"
grep -q "^Version $ver, $isodate\.$" ctan/README.md || fail "ctan/README.md: version/date is not 'Version $ver, $isodate.'"
grep -q "^版$ver，$jdate．$" ctan/README-ja.md || fail "ctan/README-ja.md: version/date is not '版$ver，$jdate．'"
for d in $docs $repodocs; do
  grep -q "^\\\\date{v$ver}$" $docdir/$d.tex || fail "$d.tex: \\date is not 'v$ver'"
done
echo "version $ver, $isodate"

# 2. 配る対象のファイル（gitに登録したもの）
#    このリポジトリのREADME（最上位と説明書のフォルダーの複製），tools/，試験，スクリプト，lean/，
#    マニュアルでない説明書（技術編，タイポグラフィ編，理論編）は除く
pick() {
  while read -r f; do [ -f "$f" ] && echo "$f"; done \
  | grep -v -e '^\.' -e '/\.' -e '^build/' -e '^tools/' -e '^doc/test/' -e '^doc/run\.sh$' -e '^lean/' \
           -e '^README\.md$' -e '^README-ja\.md$' \
           -e "^$docdir/README\.md$" -e "^$docdir/README-ja\.md$" \
           -e "^$docdir/$name-technical-" -e "^$docdir/$name-typography-" -e "^$docdir/$name-theory-" || true
}
untracked=$(git ls-files --others --exclude-standard | pick)
if [ -n "$MKCTAN_UNTRACKED" ]; then
  [ -z "$untracked" ] || echo "mkctan: including files not added to git: $(echo $untracked)" >&2
  files=$( (git ls-files --cached; git ls-files --others --exclude-standard) | sort -u | pick)
else
  [ -z "$untracked" ] || fail "files not added to git: $(echo $untracked)"
  files=$(git ls-files --cached | sort -u | pick)
fi
bad=$(echo "$files" | grep -v -E '^[A-Za-z0-9/._+-]+$' || true)
[ -z "$bad" ] || fail "bad file names: $bad"
# メールアドレスは配布物に書かない（PDFは除く．TeXの「\名前@名前」は数えない）
mail=$(echo "$files" | grep -v '\.pdf$' | xargs grep -I -n -o -E '(^|[^\\A-Za-z0-9._%+@-])[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}' 2>/dev/null || true)
[ -z "$mail" ] || fail "e-mail addresses in: $mail"

# 3. 並べる（CTANの展開した形と，TDSの形）．PDFはここでは並べず，4.で組んだものを入れる
put() { # put 元 先
  mkdir -p "$(dirname "$2")"; cp "$1" "$2"
}
for f in $files; do
  case "$f" in
    $docdir/*.pdf)                     ;;
    $texdir/*|$luadir/*)               put "$f" "$pkg/tex/${f##*/}";  put "$f" "$tds/$f" ;;
    $docdir/*)                         put "$f" "$pkg/doc/${f##*/}";  put "$f" "$tds/$f" ;;
    ctan/README.md|ctan/README-ja.md)  put "$f" "$pkg/${f#ctan/}";    put "$f" "$tds/$docdir/${f#ctan/}" ;;
    LICENSE)                           put "$f" "$pkg/$f";            put "$f" "$tds/$docdir/$f" ;;
    *) fail "no place for $f" ;;
  esac
done

# 4. マニュアルのPDFを，並べたソースとsty，def，luaだけで組む
#    （TEXINPUTSとLUAINPUTSで，並べたものを先に見せる）．
#    文に書いた値と測った値が食い違えば，ここで止まる．
#    説明書に載せる値のうち，補助の文書が測るもの（.dat）は，登録してあるものをそのまま使う．
command -v lualatex >/dev/null && command -v pdfinfo >/dev/null || fail "lualatex/pdfinfo not found in PATH"
pages() { pdfinfo "$1" | awk '/^Pages/{print $2}'; }
cp "$pkg"/doc/* "$stage/docbuild/"
(
  cd "$stage/docbuild"
  TEXINPUTS="$pkg/tex//:"; LUAINPUTS="$pkg/tex//:"; export TEXINPUTS LUAINPUTS
  [ "$(kpsewhich -format=lua $name.lua)" = "$pkg/tex/$name.lua" ] || fail "$name.lua is not the staged one"
  for d in $docs; do
    n=0
    while :; do
      n=$((n+1))
      lualatex -recorder -interaction=nonstopmode -halt-on-error "$d" >/dev/null 2>&1 </dev/null || fail "lualatex $d ($n)"
      grep -q -e 'may have changed' -e 'Rerun to get' "$d.log" || break
      [ "$n" -lt 4 ] || fail "$d: references do not settle"
    done
    grep -q "^Package: $name $date v$ver" "$d.log" || fail "$d: not typeset with $name v$ver"
    for s in $name.sty $name-luatex.def; do
      grep -q -x -F "INPUT $pkg/tex/$s" "$d.fls" || fail "$d: $s is not the staged one"
    done
    w=$(grep -c -E 'jcmdoc: MISMATCH|(Reference|Citation).*undefined|^Overfull|Missing character|^! ' "$d.log" || true)
    [ "$w" = 0 ] || fail "$d: $w problems (mismatch, undefined references, Overfull, missing characters or errors)"
    [ -f "$root/$docdir/$d.pdf" ] || fail "$d.pdf is not in $docdir"
    [ "$(pages "$d.pdf")" = "$(pages "$root/$docdir/$d.pdf")" ] \
      || fail "$d: $(pages "$d.pdf") pages, but $docdir/$d.pdf has $(pages "$root/$docdir/$d.pdf")"
    put "$d.pdf" "$pkg/doc/$d.pdf"; put "$d.pdf" "$tds/$docdir/$d.pdf"
  done
  # 英語版は，日本語版と同じ見本を同じ数だけ測っていること
  for d in $docs; do
    case "$d" in
      *-en) ja="${d%-en}-ja"
            [ "$(grep -c '^jcmdoc: ' "$d.log")" = "$(grep -c '^jcmdoc: ' "$ja.log")" ] \
              || fail "$d: the number of measurements differs from $ja" ;;
    esac
  done
)

# 5. 検査：ファイル名，改行コード，説明書のPDF，最上位のREADME，中間ファイル
cd "$stage"
bad=$(find $name tds | grep -v -E '^[A-Za-z0-9/._+-]+$' || true)
[ -z "$bad" ] || fail "bad file names: $bad"
crlf=$(find $name -type f \( -name '*.tex' -o -name '*.sty' -o -name '*.def' -o -name '*.lua' -o -name '*.md' -o -name '*.dat' \) -exec grep -l "$(printf '\r')" {} + || true)
[ -z "$crlf" ] || fail "CRLF line endings: $crlf"
for d in $docs; do
  [ -f "$name/doc/$d.pdf" ] && [ -f "$name/doc/$d.tex" ] || fail "missing doc/$d.pdf or doc/$d.tex"
done
for d in $repodocs; do
  [ ! -e "$name/doc/$d.pdf" ] && [ ! -e "$name/doc/$d.tex" ] || fail "doc/$d must not be in the archive"
done
[ -f "$name/README.md" ] && [ -f "$name/LICENSE" ] || fail "missing README.md or LICENSE"
junk=$(find $name tds -type f \( -name '*.aux' -o -name '*.log' -o -name '*.out' -o -name '*.toc' -o -name '*.fls' -o -name '*.dvi' \) || true)
[ -z "$junk" ] || fail "auxiliary files: $junk"
empty=$(find $name tds -type f -size 0)
[ -z "$empty" ] || fail "empty files: $empty"
# 2つの並べ方に同じファイルが入っていること
a=$(cd $name && find . -type f | sed 's#.*/##' | sort)
b=$(cd tds && find . -type f | sed 's#.*/##' | sort)
[ "$a" = "$b" ] || fail "the two layouts do not hold the same files"

# 6. パーミッション：ディレクトリは755，ファイルは644
find $name tds -type d -exec chmod 755 {} +
find $name tds -type f -exec chmod 644 {} +

# 7. まとめる
(cd tds && zip -q -r -X "$out/$name.tds.zip" tex doc)
zip -q -r -X "$out/$name.zip" $name
cd "$root"
echo "$out/$name.zip: $(unzip -l "$out/$name.zip" | tail -1 | awk '{print $2}') files (for CTAN)"
echo "$out/$name.tds.zip: $(unzip -l "$out/$name.tds.zip" | tail -1 | awk '{print $2}') files (for checking only)"
