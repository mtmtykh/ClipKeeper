# pix2tex（LaTeX-OCR, MIT）を Core ML に変換する（画像の大きさは可変。位置の埋め込みは外から渡す）。
import sys, json, numpy as np, torch, coremltools as ct
from pix2tex.cli import LatexOCR
import torch.nn.functional as F
import timm.models.layers.std_conv as stdc, timm.models.layers.pool2d_same as pls
# 入力の幅と高さは 32 の倍数なので、SAME のパディングの量は大きさによらず一定。変換できるよう一定の値で埋める。
def pad_same_static(x, k, s, d=(1, 1), value=0):
    ph = max((k[0] - 1) * d[0] + 1 - s[0], 0); pw = max((k[1] - 1) * d[1] + 1 - s[1], 0)
    if ph > 0 or pw > 0:
        x = F.pad(x, [pw // 2, pw - pw // 2, ph // 2, ph - ph // 2], value=value)
    return x
stdc.pad_same = pad_same_static; pls.pad_same = pad_same_static
torch.set_grad_enabled(False)
out_dir = sys.argv[1]
m = LatexOCR(); A = m.args; model = m.model.eval(); E = model.encoder
H, W, L, P = A.max_height, A.max_width, 160, A.patch_size

class Enc(torch.nn.Module):
    def __init__(s, e): super().__init__(); s.e = e
    def forward(s, img, pos):
        x = s.e.patch_embed(img)
        x = torch.cat((s.e.cls_token.expand(1, -1, -1), x), dim=1)
        x = x + pos
        for blk in s.e.blocks: x = blk(x)
        return s.e.norm(x)

class Dec(torch.nn.Module):
    def __init__(s, d): super().__init__(); s.d = d
    def forward(s, tokens, context): return s.d(tokens.long(), context=context)

def pos_for(h, w):
    hp, wp = h // P, w // P
    ind = (torch.arange(hp) * (W // P - wp)).repeat_interleave(wp) + torch.arange(hp * wp)
    ind = torch.cat((torch.zeros(1), ind + 1)).long()
    return E.pos_embed[:, ind]

enc = Enc(E).eval()
# 元の encoder と同じ結果になるか確かめる
img = torch.randn(1, 1, 64, 320)
ref = E(img); got = enc(img, pos_for(64, 320))
print("encoder diff", (ref - got).abs().max().item())
t_enc = torch.jit.trace(enc, (img, pos_for(64, 320)))
hdim = ct.RangeDim(lower_bound=32, upper_bound=H, default=64)
wdim = ct.RangeDim(lower_bound=32, upper_bound=W, default=320)
ndim = ct.RangeDim(lower_bound=2, upper_bound=(H // P) * (W // P) + 1, default=81)
enc_ml = ct.convert(t_enc, inputs=[ct.TensorType(name="image", shape=(1, 1, hdim, wdim)), ct.TensorType(name="pos", shape=(1, ndim, A.dim))],
                    outputs=[ct.TensorType(name="context")], minimum_deployment_target=ct.target.macOS14, compute_precision=ct.precision.FLOAT32)
enc_ml.save(f"{out_dir}/FormulaEncoder.mlpackage")

dec = Dec(model.decoder.net).eval()
toks = torch.zeros(1, L, dtype=torch.int32); ctx = torch.randn(1, 81, A.dim)
t_dec = torch.jit.trace(dec, (toks, ctx))
cdim = ct.RangeDim(lower_bound=2, upper_bound=(H // P) * (W // P) + 1, default=81)
dec_ml = ct.convert(t_dec, inputs=[ct.TensorType(name="tokens", shape=toks.shape, dtype=np.int32), ct.TensorType(name="context", shape=(1, cdim, A.dim))],
                    outputs=[ct.TensorType(name="logits")], minimum_deployment_target=ct.target.macOS14, compute_precision=ct.precision.FLOAT16)
dec_ml.save(f"{out_dir}/FormulaDecoder.mlpackage")

E.pos_embed.detach().numpy().astype("<f4").tofile(f"{out_dir}/formula_pos.bin")
vocab = m.tokenizer.get_vocab(); inv = {int(i): t for t, i in vocab.items()}
json.dump({"tokens": [inv.get(i, "") for i in range(max(inv) + 1)], "bos": A.bos_token, "eos": A.eos_token, "pad": A.pad_token,
           "maxHeight": H, "maxWidth": W, "patch": P, "dim": A.dim, "length": L, "mean": 0.7931, "std": 0.1738, "glyphHeight": 10},
          open(f"{out_dir}/formula_vocab.json", "w"), ensure_ascii=False)
print("saved")
