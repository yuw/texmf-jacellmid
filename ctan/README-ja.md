# jacellmid

表のセルの中で和文を天地中央に置くLaTeXパッケージ（LuaTeX-ja，(u)pTeX）．

版20261215.0，2026年12月15日．
作者：木枝祐介（Yuwsuke Kieda）

英語のREADMEは`README.md`にある．

## 概要

LaTeXの表では，セルの中身はベースラインの上に置かれ，行の高さと深さは支柱（`\strutbox`を`\arraystretch`倍したもの．高さと深さの比は7対3）で決まる．
和文の字はボディーの中央にデザインされているので，ボディーの中心は行の中央と一致しない．

このパッケージを読み込むと，以降の`tabular`のセルで和文のボディーの中心が行の中央（上下の罫線の中央）に配置される．
セルにも列指定にも何も書き足さない．

表の高さ，罫線の位置，`colortbl`の塗りの範囲，列幅は変わらない．
和文と欧文を同じ量だけ動かすので，和欧混植のセルでも両者のベースラインの関係は変わらない．
動かす量は，表ごとに支柱（`\@arstrutbox`）から求める．
クラス，字の大きさ，JFM，`\arraystretch`，`\extrarowheight`を変えても，その表の値で求め直す．

ほかに，次のことができる．

- 和文のボディーと横罫線とのアキの指定（`rulesep`）．
  行は中身によらない一定の高さになり，中身がボディーの外に出る行は必要な分だけ伸びる．
- `\hline`の太さの相殺（`rulecompensate`）．
  罫線を挟んだ行送りが，罫線のないときと同じになる．
- 図や大きい数式で高さが決まる行での，中身の置き直し（LuaTeX-jaだけ）．

## 使い方

```latex
\usepackage{jacellmid}

\begin{tabular}{|c|c|}\hline
  和文 & English \\\hline
\end{tabular}
```

```latex
\usepackage[rulesep=halfleading]{jacellmid}   % 読み込むときに
\jacellmidsetup{rulesep=halfleading}          % あとから．行間の半分
\jacellmidsetup{rulesep=6pt}                  % 寸法
\jacellmidsetup{rulesep=halfleading,overhang=.2\zw}   % はみ出してよい量も指定する
```

どのキーも`\usepackage[...]{jacellmid}`と`\jacellmidsetup{...}`の両方で使える．
`\jacellmidsetup`はグループに従い，値は表を組むたびに評価される．

| キー | 既定 | 概要 | (u)pTeX |
|---|---|---|---|
| `off` / `on` | `on` | 無効にする／有効にする．`\jacellmiddisable`・`\jacellmidenable`と同じ | ○ |
| `refchar=`字 | `漢` | ボディーの中心を測るのに使う字 | ○ |
| `tall=true`／`false` | `true` | 背の高い行を，組み上がった行の中央に置き直す | ― |
| `baseline=row`／`cell` | `row` | 置き直すとき，`row`は字を含むセルを同じ量だけ動かして行のベースラインを揃える．`cell`はセルごとに和文を行の中央へ寄せる | ― |
| `percell` | 切 | セルごとに字の大きさが違うときに，その大きさで中央を求める | ― |
| `env={...}` | `{tabular,tabular*}` | 行を置き直す処理を働かせる環境．数式の中の`array`，`longtable`，`tabularx`は，ここか`\jacellmidaddenv`で加える | ― |
| `rulesep=`値 | なし | 和文のボディーと横罫線とのアキ（上下とも）．値は寸法，`+2pt`のような増減，`halfleading`（行間の半分），`linegap`（行間） | ○※ |
| `abovesep=`寸法 | なし | 上のアキだけを指定する | ○ |
| `belowsep=`寸法 | なし | 下のアキだけを指定する | ○ |
| `overhang=`寸法 | `0pt` | 中身が和文のボディーからはみ出してよい量．この範囲に収まる行は伸ばさない | ― |
| `inksep=`寸法 | `rulesep`と同じ | はみ出してよい量を超えた中身と，横罫線との最小距離 | ― |
| `rulecompensate=true`／`false` | 自動 | `\hline`の太さを相殺する．アキを指定すると有効になる | ○ |
| `reset` | ― | アキと罫線の相殺を，設定なしに戻す（ほかのキーは変えない） | ○ |

○は(u)pTeXでも効くもの，―は受け付けるが何もしないもの（同じソースが通るように受け付けるだけ）．
※(u)pTeXでは`halfleading`は何も変えない．アキは表の全体に一律に効く．

命令：`\jacellmidsetup`，`\jacellmidenable`，`\jacellmiddisable`，`\jacellmidon`，`\jacellmidoff`，`\jacellmidaddenv`，`\jacellmidmeasure`．

## 動作要件

- LuaLaTeX（LuaTeX-ja），またはpLaTeX／upLaTeX．
  pdfTeXとXeTeXでは読み込むとエラーになる．
- LaTeX 2022-06-01以降．
  TeX Live 2025と2026で確かめている（判定の出力が両者で一致する）．
- `array`を自動で読み込む．
  ほかのパッケージは読み込まない．
- 横組だけ．
  縦組では何もしない．

エンジンによって方法が違う．LuaTeX-jaはセルの中身を動かし，(u)pTeXは支柱の高さと深さの配分を変える．
(u)pTeXには，背の高い行の置き直し，`percell`，列やセルごとの切り換えがない．

## 制限

- `longtable`の横罫線と，`booktabs`の罫線には，罫線の太さの相殺は効かない（天地中央と横罫線とのアキは効く）．
- `tabularray`は対象でない．
- `lua-ul`の下線は，字と一緒には動かない．

## 説明書

説明書には英語版（`-en`）と日本語版（`-ja`）がある．

- `doc/jacellmid-en.pdf`，`doc/jacellmid-ja.pdf`：マニュアル（使い方，オプション，エンジンによる違い，他のパッケージとの併用，制限）．
- `doc/jacellmid-technical-en.pdf`，`doc/jacellmid-technical-ja.pdf`：技術編（仕組み，フックとコールバック，検証，既知の問題）．
- `doc/jacellmid-typography-en.pdf`，`doc/jacellmid-typography-ja.pdf`：タイポグラフィ編（何を何に対して置き，何を動かさないか）．
- `doc/jacellmid-theory-en.pdf`，`doc/jacellmid-theory-ja.pdf`：理論編（要請，定義，命題と証明，モデルと実装の照らし合わせ）．

説明書の見本と数値は，組むたびに実際の表から計測して出している．
`doc/jacellmid-doc.sty`と`doc/jacellmid-doc.lua`は，見本を組んで測るための部品である．
説明書の本体では測れない値は，`doc/jacellmid-doc-booktabs.dat`（`jacellmid-doc-booktabs.tex`をLuaLaTeXで組むと書き出される）と`doc/jacellmid-doc-uptex.dat`（`jacellmid-doc-uptex.tex`をupLaTeXで組むと書き出される）にあり，説明書が読み込む．

説明書を組むには，`doc/`でそれぞれをLuaLaTeXで2回組む．
jlreq，LuaTeX-ja，TikZ，xcolor，colortbl，amsmath，fancyvrb，hologo，jslogo，hyperrefが要る．

テストと，理論編の命題を確かめるLean 4のファイルは，リポジトリにある：
https://github.com/yuw/texmf-jacellmid

## インストール

| ファイル | 置く場所 |
|---|---|
| `tex/jacellmid.sty`，`tex/jacellmid-luatex.def`，`tex/jacellmid-ptex.def`，`tex/jacellmid-oldarray.def` | `tex/latex/jacellmid/` |
| `tex/jacellmid.lua` | `tex/lualatex/jacellmid/` |
| `doc/*`，`README.md`，`README-ja.md`，`LICENSE` | `doc/latex/jacellmid/` |

## ライセンス

MIT License（`LICENSE`）．
