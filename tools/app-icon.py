# macOS 26 以降で枠に入れられないよう、余白のない四角で描く（角は macOS が丸める）
from PIL import Image, ImageDraw, ImageFilter, ImageFont
F='/System/Library/Fonts/Supplemental/'
import sys
S=4; N=1024*S
def rr(d,box,r,**k): d.rounded_rectangle([v*S for v in box],radius=r*S,**k)
img=Image.new("RGBA",(N,N),(0,0,0,0))
# 白い土台（上から下へごく薄い灰色）
base=Image.new("RGBA",(N,N),(0,0,0,0))
grad=Image.new("RGBA",(N,N))
gd=ImageDraw.Draw(grad)
for y in range(N):
    t=y/N; c=int(255-t*20); gd.line([(0,y),(N,y)],fill=(c,c,min(255,c+3),255))
mask=Image.new("L",(N,N),255)
base.paste(grad,(0,0),mask); img.alpha_composite(base)
d=ImageDraw.Draw(img)
# 後ろの紙（履歴が重なるようす）
sh2=Image.new("RGBA",(N,N),(0,0,0,0)); d2=ImageDraw.Draw(sh2)
rr(d2,(300,250,760,800),44,fill=(20,30,50,70)); sh2=sh2.filter(ImageFilter.GaussianBlur(14*S)); img.alpha_composite(sh2)
d=ImageDraw.Draw(img)
rr(d,(318,236,744,778),40,fill=(226,231,240,255))
# 板（濃い墨色）
sh3=Image.new("RGBA",(N,N),(0,0,0,0)); d3=ImageDraw.Draw(sh3)
rr(d3,(262,232,712,842),56,fill=(10,15,30,120)); sh3=sh3.filter(ImageFilter.GaussianBlur(20*S)); img.alpha_composite(sh3)
d=ImageDraw.Draw(img)
rr(d,(262,214,712,824),56,fill=(22,40,78,255))
rr(d,(262,214,712,824),56,outline=(52,74,118,255),width=4)
# 紙
rr(d,(304,290,670,782),22,fill=(252,253,255,255))
# 数式（明朝の積分）と、参考文献らしい線
f_big=ImageFont.truetype(F+'STIXGeneral.otf',230*S)
f_it=ImageFont.truetype(F+'STIXGeneralItalic.otf',92*S)
f_sm=ImageFont.truetype(F+'STIXGeneral.otf',40*S)
ink=(22,40,78,255)
d.text((326*S,272*S),"\u222B",font=f_big,fill=ink)
d.text((452*S,392*S),"f",font=f_it,fill=ink)
d.text((508*S,392*S),"dx",font=f_it,fill=ink)
d.line([(340*S,612*S),(634*S,612*S)],fill=(196,160,82,255),width=4*S)
for i,w in enumerate([294,250,272]):
    y=642+i*44
    d.text((340*S,(y-14)*S),f"[{i+1}]",font=f_sm,fill=(140,150,168,255))
    rr(d,(392,y,340+w,y+16),8,fill=(176,184,198,255))
# クリップ（青から水色の金属）
clip=Image.new("RGBA",(N,N),(0,0,0,0)); cg=ImageDraw.Draw(clip)
for y in range(150*S,300*S):
    t=(y-150*S)/(150*S)
    cg.line([(0,y),(N,y)],fill=(int(236-t*60),int(204-t*64),int(128-t*70),255))
cm=Image.new("L",(N,N),0); cmd=ImageDraw.Draw(cm)
rr(cmd,(392,178,582,300),34,fill=255)
cmd.rounded_rectangle([432*S,150*S,542*S,214*S],radius=32*S,fill=255)
cmd.rounded_rectangle([462*S,170*S,512*S,196*S],radius=13*S,fill=0)
shc=Image.new("RGBA",(N,N),(0,0,0,0)); shc.paste((40,30,10,110),(0,0),cm.filter(ImageFilter.GaussianBlur(10*S)))
img.alpha_composite(shc.transform(shc.size,Image.AFFINE,(1,0,0,0,1,-8*S)))
cl=Image.new("RGBA",(N,N),(0,0,0,0)); cl.paste(clip,(0,0),cm); img.alpha_composite(cl)
d=ImageDraw.Draw(img)
rr(d,(410,190,564,196),3,fill=(255,255,255,70))
img=img.crop((40*S,50*S,984*S,994*S)).resize((1024,1024),Image.LANCZOS).convert("RGB")
img.save(sys.argv[1])
