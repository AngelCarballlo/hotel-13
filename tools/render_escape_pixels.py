"""Original 16 px story tiles and actors for Hotel 13: La última noche (Pillow)."""
from PIL import Image, ImageDraw
from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / "escape" / "hotel-tiles.png"
def actor(im, porter, direction, stride, alert=False):
    """Four hand-drawn directions and two leg states, not full-sprite bobbing."""
    if direction == 3:
        im.alpha_composite(actor(Image.new("RGBA",(16,16)),porter,1,stride,alert)
                           .transpose(Image.Transpose.FLIP_LEFT_RIGHT))
        return im
    d=ImageDraw.Draw(im)
    r=d.rectangle
    poly=d.polygon
    side=direction==1
    rear=direction==0
    edge="#201e2b" if porter else "#252c30"
    dark="#4f3945" if porter else "#405b55"
    coat="#835060" if porter else "#83a68c"
    highlight="#a76168" if porter else "#b1bd8f"
    face="#cdc1ab" if porter else "#d6a77a"
    if side:
        poly([(5,6),(10,6),(12,9),(11,12),(5,13),(4,9)],fill=edge)
        poly([(5,8),(10,7),(11,10),(10,12),(5,12)],fill=coat)
        r((6,7,9,8),highlight)
        r((6,12,8,14 if stride else 13),dark)
        r((9,12,10,14 if not stride else 13),edge)
        r((5 if stride else 6,14,7 if stride else 8,15),edge)
        r((10 if stride else 9,13,12 if stride else 11,14),dark)
        r((6,2,11,6),edge)
        r((8,3,11,5),face)
        r((11,4,12,4),face)
        d.point((11,4),fill="#ffe2a3" if alert else "#453736")
        r((5,1,11,2),highlight)
        if porter:
            r((11,9,12,10),"#aa8971")
            d.point((11,11),fill="#dd8b65")
        else:
            r((10,8 if stride else 9,12,9 if stride else 10),highlight)
            r((12,8 if stride else 9,13,9 if stride else 10),"#efc378")
    else:
        poly([(5,6),(10,6),(12,8),(12,11),(10,13),(5,13),(3,11),(3,8)],fill=edge)
        poly([(5,7),(10,7),(11,8),(11,12),(4,12),(4,8)],fill=coat)
        r((4,8,6,9),highlight);r((10,9,11,11),dark)
        r((6,9,9,11),dark)
        if porter:
            r((7,8,8,9),"#d0ad78")
            line=d.line
            line((7,10,7,12),fill="#b17770")
        elif rear:
            r((6,9,9,10),"#61776a");r((6,10,9,11),"#495e59")
        else:
            r((7,10,8,10),"#d2ba77")
        r((5,12,7,14 if stride else 13),dark);r((9,12,11,14 if not stride else 13),dark)
        r((4,14 if stride else 13,7,15 if stride else 14),edge);r((9,13 if stride else 14,12,14 if stride else 15),edge)
        r((4,3,11,7),edge);r((5,2,10,3),highlight if not rear else dark)
        r((5,4,10,6),dark if rear else face)
        if not rear:
            d.point((6,5),fill="#ffe2a3" if alert else "#4b453a")
            d.point((9,5),fill="#ffe2a3" if alert else "#4b453a")
        if not porter:
            r((3,9 if stride else 10,4,10 if stride else 11),"#efc378")
    return im

sheet=Image.new("RGBA",(128,96),(0,0,0,0))
for i in range(48):
    im=Image.new("RGBA",(16,16),(0,0,0,0))
    d=ImageDraw.Draw(im)
    r=d.rectangle
    line=d.line
    poly=d.polygon
    if i<4:
        shades=["#55716c","#526961","#566d68","#617268"]
        r((0,0,15,15),"#415653")
        for yy in (0,8):
            split=(4 if (yy+i)%3==0 else 8)
            for x1,x2 in ((0,split-1),(split,15)):
                r((x1,yy+1,x2-1,yy+7),shades[(i+x1+yy//8)%4])
                line((x1+1,yy+1,x2-2,yy+1),fill="#64796e")
                d.point((x2-2,yy+6),fill="#4a615b")
        if i==3:
            line((1,2,4,4,4,6,6,7),fill="#3e4c47")
        if i==1:
            line((11,9,13,11,12,13,14,15),fill="#425a57")
    elif i in (4,5):
        r((0,0,15,15),"#643b3c" if i==4 else "#514d43")
        for a in range(0,16,2):
            line((a,0,a,15),fill="#744448" if i==4 else "#6c6050")
        r((0,0,15,1),"#9e7d57"); r((0,14,15,15),"#362f33")
        for x in (4,11):
            for y in (4,11):
                d.point((x,y),fill="#bb8e58")
    elif i in (6,7,8):
        r((0,0,15,15),"#202f34")
        r((0,0,15,13),("#3e5554","#34494b","#435653")[i-6])
        r((0,0,15,1),"#738373"); r((0,11,15,12),"#253b3e")
        for yy in (4,8):
            line((0,yy,15,yy),fill="#32474b")
            line(((i+yy)%8,yy,(i+yy)%8,yy+2),fill="#2e4447")
    elif i==9:
        r((1,0,14,15),"#272c31"); r((2,1,13,13),"#906b48"); r((3,2,12,12),"#554c3c")
        for y in (4,8,11): line((4,y,11,y),fill="#786742")
        r((10,7,11,8),"#d8ad67"); r((1,14,14,15),"#aa8552")
    elif i==10:
        r((1,0,14,2),"#6d6c53"); r((1,0,2,15),"#837752"); r((13,0,14,15),"#837752")
        r((2,13,13,15),"#5d6250")
    elif i==11:
        # A linen alcove, not a closed cupboard: the middle stays visibly open.
        r((1,1,14,14),"#293332"); r((1,1,14,2),"#947b60")
        r((5,4,10,13),"#222b31"); r((5,12,10,14),"#34444a")
        poly([(2,3),(7,3),(6,6),(5,7),(5,9),(6,13),(2,13)],fill="#a9a58b")
        poly([(13,3),(8,3),(9,6),(10,7),(10,9),(9,13),(13,13)],fill="#a9a58b")
        line((3,4,3,7,2,12),fill="#c9c3a5")
        line((12,4,12,7,13,12),fill="#c9c3a5")
        line((5,4,4,6,4,9,5,12),fill="#727868")
        line((10,4,11,6,11,9,10,12),fill="#727868")
        line((2,8,5,8),fill="#a1ad93"); line((10,8,13,8),fill="#a1ad93")
    elif i==12:
        d.ellipse((4,4,11,12),fill="#746859")
        d.ellipse((4,3,11,9),fill="#f3cb7c")
        r((6,11,9,13),"#a28351");r((7,4,8,6),"#fff0c1")
    elif i==13:
        r((2,6,5,10),"#e4b85c"); r((3,7,4,9),"#6a5747")
        r((5,7,12,8),"#f6d684");r((10,9,11,10),"#df9f52")
        d.point((2,6),fill="#faffca")
    elif i==14:
        r((3,3,12,13),"#334744"); r((4,4,11,11),"#788478");r((6,5,9,10),"#384441")
        line((8,6,8,9),fill="#dfb370",width=2);r((5,11,6,12),"#d69866")
    elif i==15:
        r((1,1,14,14),"#263941");r((2,2,13,13),"#506d64");r((3,3,12,12),"#384941")
        r((3,3,12,4),"#98a880"); r((4,6,11,7),"#748575");r((5,8,10,9),"#65796b");r((6,10,9,11),"#52665e")
    elif i==16:
        r((2,2,13,14),"#654b48");r((3,3,12,13),"#7e5146");r((4,7,11,8),"#b87d66")
        r((6,4,9,5),"#d5a176");r((6,10,9,12),"#552e35")
    elif i in (17,18,19,20):
        actor(im,False,i-17,False)
    elif i in (21,22):
        actor(im,True,2,False,i==22)
    elif i==23:
        r((1,3,15,14),"#3a4745");r((2,3,14,6),"#8c8d75");r((3,7,13,13),"#5e6153")
        for x in (5,10):r((x,8,x+1,12),"#394d47")
    elif i==24:
        r((1,2,14,14),"#364548");r((2,2,13,4),"#8d8364");r((2,5,13,13),"#4a6156")
        for y in (6,9,12):r((2,y,13,y+1),"#5c776a")
        r((9,7,11,9),"#e0ad68")
    elif i==25:
        for x,y in [(2,11),(4,11),(10,9),(12,4),(1,3),(8,13)]:d.point((x,y),fill="#9a8b61")
    elif i==26:
        r((2,2,13,13),"#293d46");r((2,1,13,2),"#6e8475")
        for k in range(3): line((4,5+k*3,11,5+k*3),fill="#546b62")
    elif i==27:
        r((1,4,14,14),"#3a4544");r((2,2,13,5),"#a19a75");r((3,5,12,12),"#74674c")
        for y in (6,9):r((5,y,10,y+1),"#4a443d")
    elif i in (28,29):
        r((0,0,15,15),"#4c4a49")
        for y in range(0,16,4):
            cut=4+(y*3+5*(i-28))%7
            r((0,y,cut-1,y+2),"#6d6659")
            r((cut+1,y,15,y+2),"#66655a")
            line((1,y+2,cut-1,y+2),fill="#514e48")
            line((cut+2,y,14,y),fill="#787463")
    elif i==30:
        r((0,0,15,15),"#48635e")
        poly([(0,7),(4,5),(10,5),(15,3),(15,11),(11,10),(4,13),(0,11)],fill="#4c7777")
        line((0,8,4,7,8,7,12,6,15,6),fill="#5d8581")
        line((3,10,6,10,9,9,13,10),fill="#577f7b")
    elif i==31:
        r((3,3,12,12),"#283f44");r((4,4,11,11),"#6e7770")
        for y in (5,7,9,11):
            line((4,y,11,y),fill="#354b4a")
    elif 32<=i<40:
        actor(im,False,(i-32)//2,i%2==1)
    elif 40<=i<48:
        actor(im,True,(i-40)//2,i%2==1,False)
    sheet.alpha_composite(im,((i%8)*16,(i//8)*16))
OUT.parent.mkdir(exist_ok=True)
sheet.save(OUT,optimize=True)
