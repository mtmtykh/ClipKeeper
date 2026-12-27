# 数式を読む学習済みモデル（任意）

ClipKeeper の「この Mac の学習済みモデル」で使うモデルの作り方を説明する。
モデルは pix2tex（LaTeX-OCR、Lukas Blecher、MIT ライセンス）の学習済みの重みを Core ML に変換したものである。
変換したあとは Python も通信も使わず、Mac の中だけで動く。

## 作り方

```sh
uv venv -p 3.11 .venv && source .venv/bin/activate
uv pip install "pix2tex==0.1.4" "torch==2.5.1" "coremltools==8.1" "timm==0.5.4" "x-transformers==0.15.0" "transformers==4.36.2" "numpy<2"
mkdir out && python convert.py out        # 初回は重み（約 100 MB）を GitHub から取ってくる
```

`out/` にできた次の4つのファイルを `~/Library/Application Support/ClipKeeper/Models/Formula/` に置く。
`.mlpackage` を置いた場合は、初めて使うときにアプリが `.mlmodelc` にコンパイルする。

- FormulaEncoder.mlpackage: 画像から特徴を求める。画像の大きさは可変で、32 の倍数、最大 192×672。
- FormulaDecoder.mlpackage: 特徴と語の列から次の語を求める。列の長さは 160 に固定。
- formula_vocab.json: 語の一覧と前処理の値。`glyphHeight` は文字の高さを何画素にそろえるかの値で、9 が最もよく当たった。
- formula_pos.bin: 位置の埋め込み。画像の大きさが可変なので、アプリの側で切り出して渡す。

## 変換の工夫

- timm の SAME パディングは入力の大きさから量を計算するので、そのままでは可変の大きさで変換できない。入力は常に 32 の倍数でパディングの量が一定になるため、計算を一定の値に置き換えて変換した（元の encoder との出力の差は 0）。
- 位置の埋め込みは pix2tex の `CustomVisionTransformer.forward_features` と同じ番号の付け方で、Swift の側で切り出す。
- 語は pix2tex の既定（温度 0.2 の抽選）を使わず、毎回最も確からしいものを選ぶ。そのため、結果は毎回同じになる。
