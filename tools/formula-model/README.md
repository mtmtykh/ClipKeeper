# 数式を読む学習済みの模型（任意）

ClipKeeper の「この Mac の学習済みの模型」で使う模型を作る手順。
模型は pix2tex（LaTeX-OCR、Lukas Blecher、MIT ライセンス）の学習済みの重みを Core ML に変換したもの。
変換したあとは、Python も通信も使わず、Mac の中だけで動く。

## 作り方

```sh
uv venv -p 3.11 .venv && source .venv/bin/activate
uv pip install "pix2tex==0.1.4" "torch==2.5.1" "coremltools==8.1" "timm==0.5.4" "x-transformers==0.15.0" "transformers==4.36.2" "numpy<2"
mkdir out && python convert.py out        # 初回は重み（約 100 MB）を GitHub から取ってくる
```

`out/` にできた次の4つを `~/Library/Application Support/ClipKeeper/Models/Formula/` に置く。
`.mlpackage` を置いた場合は、初めて使うときにアプリが `.mlmodelc` にコンパイルする。

- FormulaEncoder.mlpackage（画像 → 特徴、可変の大きさ、32 の倍数、最大 192×672）
- FormulaDecoder.mlpackage（特徴と語の列 → 次の語、列の長さは 160 に固定）
- formula_vocab.json（語の一覧と前処理の値。`glyphHeight` は文字の高さを何画素にそろえるか。9 が最もよく当たった）
- formula_pos.bin（位置の埋め込み。大きさが可変なので、アプリの側で切り出して渡す）

## 変換の工夫

- timm の SAME パディングは入力の大きさから量を計算するので、そのままでは可変の大きさで変換できない。
  入力は常に 32 の倍数なのでパディングの量は一定になり、一定の値に置き換えて変換した（元の encoder と出力の差は 0）。
- 位置の埋め込みの切り出しは pix2tex の `CustomVisionTransformer.forward_features` と同じ番号の付け方を Swift で行う。
- 語の選び方は、pix2tex の既定（温度 0.2 の抽選）ではなく、毎回最も確からしい語を選ぶ（結果が毎回同じになる）。
