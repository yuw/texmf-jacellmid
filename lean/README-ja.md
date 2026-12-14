# Leanによる確認

English: [README.md](README.md)

`doc/latex/jacellmid/jacellmid-theory-ja.pdf`（jacellmidパッケージの定式化）の命題を，Lean 4で書き直したもの．
文とLeanの定理の対応は，その文書の「Leanによる確認」の節にある．

| ファイル | 中身 |
|---|---|
| `Jacellmid.lean` | 動かす量と天地中央，δの符号，支柱の配分，動かす量の切り詰め，横罫線とのアキ（一定の高さと一定の大きさ，行の端，動かすまとまり，伸ばしたまとまりのアキ），行間を基準にするアキ，横罫線のまとまり，整数の切り捨て |

## 確かめ方

Lean 4とMathlibの入った作業場所で動かす．

```bash
lean/check.sh
```

作業場所は，環境変数`LEAN_WS`で指定する（既定は`~/lean/mathlib-ws`．Lean v4.35.0，Mathlib v4.35.0で確かめた）．
`ok   Jacellmid.lean`と出れば，すべての証明が通っている．作業場所がないときは，`SKIP`と出て終了コード2で終わる．

`doc/run.sh theory`は，これと，モデルと実装の照らし合わせ（`doc/test/09-theory.tex`）をまとめて行う．

## 確かめていること，いないこと

ここで確かめているのは，文書に書いた式（モデル）が，書いた性質を持つことである．モデルが`jacellmid.lua`やTeXの動作に合っていることは，Leanの証明では確かめられない．それは`doc/test/09-theory.tex`が，組んだ表の実測とモデルの予測を比べて確かめる．
