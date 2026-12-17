# jacellmid

表のセルの中で和文を天地中央に置くLaTeXパッケージ（LuaTeX-ja，(u)pTeX）．

English: [README.md](README.md)

## 何をするか

読み込むと，以降の`tabular`のセルで和文のボディーの中心が行の中央（上下の罫線の中央）に配置される．
セルにも列指定にも何も書き足さない．

```latex
\usepackage{jacellmid}

\begin{tabular}{|c|c|}\hline
  和文 & English \\\hline
\end{tabular}
```

表の高さ，罫線の位置，`colortbl`の塗りの範囲，列幅は変わらない．
和文と欧文を同じ量だけ動かすので，和欧混植のセルでも両者のベースラインの関係は変わらない．

LaTeXの表では，セルの中身はベースラインの上に置かれ，行の高さと深さは支柱（`\strutbox`を`\arraystretch`倍したもの．高さと深さの比は7対3）で決まる．
和文の字はボディーの中央にデザインされているので，ボディーの中心は行の中央と一致しない．
jacellmidは，表ごとに支柱（`\@arstrutbox`）から動かす量を求める．
クラス，字の大きさ，JFM，`\arraystretch`，`\extrarowheight`を変えても，その表の値で求め直す．

## 説明書

`doc/latex/jacellmid/`に4つの文書がある．
それぞれに英語版がある（ファイル名の`-ja`が`-en`になる）．

| 文書 | 内容 |
|---|---|
| `jacellmid-ja.pdf` | マニュアル．使い方，オプション，エンジンによる違い，他のパッケージとの併用，制限 |
| `jacellmid-technical-ja.pdf` | 技術編．仕組み，フックとコールバック，検証，既知の問題 |
| `jacellmid-typography-ja.pdf` | タイポグラフィ編．何を何に対して置き，何を動かさないか |
| `jacellmid-theory-ja.pdf` | 理論編．要請，定義，命題と証明，モデルと実装の照らし合わせ |

説明書の見本と数値は，組むたびに実際の表から計測して出している．
CTANの配布物に入っているのは，マニュアルだけである．

## セルと横罫線とのアキ

和文のボディーと横罫線とのアキを指定できる．
行はこのアキで決まり，中身によらない一定の高さになる．

```latex
\usepackage[rulesep=halfleading]{jacellmid}   % 読み込むときに
\jacellmidsetup{rulesep=halfleading}          % あとから．行間の半分
\jacellmidsetup{rulesep=6pt}                  % 寸法
\jacellmidsetup{rulesep=+2pt}                 % いまの値からの増減
\jacellmidsetup{rulesep=halfleading,overhang=.2\zw}   % はみ出してよい量も指定する
```

設定は`\jacellmidsetup`で行う．
`\usepackage`のオプションと同じキーが使える．
渡した値は表を組むたびに評価される．
プリアンブルに`\jacellmidsetup{rulesep=.5\baselineskip}`と書くと，`\small`の表では`\small`の`\baselineskip`で計算される．

`halfleading`は表の中の行間（行送り−ボディーの大きさ）の半分である．
和文だけの行がもとから持つアキに等しいので，行の高さは支柱のままになる．

中身が和文のボディーの外に出る行（欧文の「g」や括弧，数式の添え字，大きい字，図のある行）は，中身から`rulesep`と同じ距離を取れる大きさまで必要な分だけ伸びる．
`overhang`を指定すると，その量までのはみ出しでは伸びない．
`inksep`を指定すると，はみ出した中身から取る距離を`rulesep`と別の値にできる．
段落のセル（`p`列など）の中の支柱は中身に数えない．

アキを設定すると`\hline`の太さの相殺も働く．
横罫線の中心が行の境に来て，罫線を挟んでも行送りが変わらない．
どちらも設定しなければ働かない（読み込むだけなら，天地中央のほかはLaTeXの組み方のままである）．

## 背の高い行

図や大きい数式で行の高さが決まると，LuaTeX-jaでは行のセルが出そろった時点で行を調べ中身を置き直す．
既定では字を含むセルをすべて同じ量だけ動かすので，行のベースラインは揃ったままになる．
`\rule`や図だけのセルは揃える対象に入れない．

セルごとに和文を行の中央へ寄せるときは，`baseline=cell`を指定する（ベースラインは揃わなくなる）．

```latex
\jacellmidsetup{baseline=cell}
```

## オプション一覧

どのキーも`\usepackage[...]{jacellmid}`と`\jacellmidsetup{...}`の両方で使える．
`\jacellmidsetup`はグループに従い，値は表を組むときに決まる．

| キー | 既定 | 概要 | (u)pTeX |
|---|---|---|---|
| `off` / `on` | `on` | 無効にする／有効にする．`\jacellmiddisable`・`\jacellmidenable`と同じ | ○ |
| `refchar=`字 | `漢` | ボディーの中心を測るのに使う字 | ○ |
| `tall=true`／`false` | `true` | 背の高い行を，組み上がった行の中央に置き直す | ― |
| `baseline=row`／`cell` | `row` | 置き直すとき，`row`は字を含むセルを同じ量だけ動かして行のベースラインを揃える．`cell`はセルごとに和文を行の中央へ寄せる | ― |
| `percell` | 切 | セルごとに字の大きさが違うときに，その大きさで中央を求める．`baseline=cell`と組み合わせると，セルごとに中央に配置される | ― |
| `env={...}` | `{tabular,tabular*,tabularx}` | 行を置き直す処理を働かせる環境．数式の中の`array`と`longtable`は，ここか`\jacellmidaddenv`で加える | ― |
| `rulesep=`値 | なし | 和文のボディーと横罫線とのアキ（上下とも）．行の高さを決める．値は寸法，`+2pt`のような増減，`halfleading`（行間の半分），`linegap`（行間） | ○※ |
| `abovesep=`寸法 | なし | 上のアキだけを指定する | ○ |
| `belowsep=`寸法 | なし | 下のアキだけを指定する | ○ |
| `overhang=`寸法 | `0pt` | 中身が和文のボディーからはみ出してよい量．この範囲に収まる行は伸ばさない | ― |
| `inksep=`寸法 | `rulesep`−`overhang` | はみ出してよい量を超えた中身と，横罫線との最小距離 | ― |
| `rulecompensate=true`／`false` | 自動 | `\hline`の太さを相殺し，罫線を挟んだ行送りを罫線のないときと同じにする．アキを指定すると有効になる | ○ |
| `reset` | ― | アキと罫線の相殺を，設定なしに戻す（ほかのキーは変えない） | ○ |

○は(u)pTeXでも効くもの，―は受け付けるが何もしないもの（同じ原稿が通るように受け付けるだけ）．
※(u)pTeXでは`halfleading`は何も変えない（行間の半分は，支柱がもとから与えるアキである）．
(u)pTeXでは行ごとには変えられない（アキは表の全体に一律に効く）．

## 対応環境

| | |
|---|---|
| エンジン | LuaTeX（+ LuaTeX-ja），(u)pTeX |
| TeX Live | 2025，2026（判定の出力が両者で一致することを確かめている） |
| 必要なパッケージ | `array`（自動で読み込む）．ほかのパッケージは読み込まない |

pdfTeXとXeTeXでは読み込むとエラーになる．
縦組では何もしない．

エンジンによって方法が違う（LuaTeX-jaはセルの中身を動かし，(u)pTeXは支柱の高さと深さの配分を変える）．
マニュアルの「エンジンによる違い」の節を参照．

## 制限

- `booktabs`の罫線には，罫線の太さの相殺は効かない（天地中央と横罫線とのアキは効く）．
- `tabularray`は対象でない．
- (u)pTeXには，背の高い行の置き直し，`percell`，列やセルごとの切り換えがない．

詳しくはマニュアルの「制限事項」の節を参照．

## インストール

**このリポジトリの最上位が，texmfツリーそのもの**である（`texmf/`という中間のディレクトリはない）．
TEXMFHOMEなどに重ねて置くか，追加のツリーとして指定する．

```sh
# 追加のツリーとして使う（末尾のコンマが要る）
export TEXMFAUXTREES=/path/to/texmf-jacellmid,
```

```sh
# TEXMFHOMEに入れる場合
cp -R tex doc "$(kpsewhich -var-value=TEXMFHOME)"/
mktexlsr "$(kpsewhich -var-value=TEXMFHOME)"
```

## ディレクトリ構成

```
texmf-jacellmid/                  ← ここがTEXMF
├── tex
│   ├── latex/jacellmid/          .styと，エンジンごとの.def
│   └── lualatex/jacellmid/       行を置き直す処理のLua
├── doc
│   ├── latex/jacellmid/          説明書（4編の.texと.pdf．日本語版と英語版），共通部品，README
│   ├── run.sh                    テストと説明書を組むスクリプト
│   └── test/                     テストの文書
├── lean/                         理論編の命題の，Leanによる確認
├── ctan/                         CTANのアーカイブに入れるREADME
└── tools/ctan/                   CTANのアーカイブを作るスクリプト
```

`doc/test/`，`lean/`，`ctan/`，`tools/`は，TDSの並びからは外れる．
CTANのアーカイブ（`tools/ctan/mkctan.sh`で作る）には，`tex/`，マニュアルとそれを組むための部品，`ctan/`のREADME，`LICENSE`が入る．
技術編，タイポグラフィ編，理論編は入らない．

## テスト

```sh
cd doc
./run.sh all        # すべて
./run.sh check      # ボディーの中心と行の中央との差の判定
./run.sh regress    # jacellmidの有無で，罫線や列幅が変わらないことの判定
./run.sh deps       # 読み込むパッケージがarrayだけであること
./run.sh uptex      # (u)pTeXでの判定
./run.sh theory     # 理論編の命題（Lean）と，モデルと実装の照らし合わせ
./run.sh crosstl    # 別の年のTeX Liveと，判定の出力を照合
./run.sh doc        # 説明書を組む（測った値が文と合わないと失敗する）
```

`run.sh`はインストールしなくても試せる（`TEXMFAUXTREES`でリポジトリの最上位を足す）．

## 作者

Yuwsuke Kieda（木枝祐介）

## ライセンス

MIT License．Copyright (c) 2026 Yuwsuke Kieda

全文はリポジトリの`LICENSE`にある．
<https://github.com/yuw/texmf-jacellmid>
