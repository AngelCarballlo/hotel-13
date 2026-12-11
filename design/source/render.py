"""Hotel 13 single-screen artwork. Pillow; draw at a true 195 px sprite grid."""
from itertools import product
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

i = Image.new("RGB", (195, 422), "#221c21")
d = ImageDraw.Draw(i)
def box(x,y,w,h,c): d.rectangle((x,y,x+w-1,y+h-1),fill=c)
def poly(p,c): d.polygon(p,fill=c)
def ln(x,y,xx,yy,c,w=1): d.line((x,y,xx,yy),fill=c,width=w)
def text(x,y,s,n,c,align='lt',bold=False):
    suff='-Bold' if bold else ''
    font=ImageFont.truetype(f'/usr/share/fonts/truetype/dejavu/DejaVuSansMono{suff}.ttf',n)
    d.text((x,y),s,font=font,fill=c,anchor=align)
def stamp(x,y,c,deep,s):
    box(x+2,y+4,85,32,'#1c181b');box(x,y,85,31,deep)
    box(x+2,y+2,81,27,c);box(x+4,y+4,77,22,deep)
    box(x+5,y+5,75,20,c);text(x+42,y+10,s,10,'#f1e4c4','mt',True)
    box(x+27,y+23,31,1,deep)
def coat(cx, cy, pal, small=False):
    # All character shapes share only the sprite palette, not traced source art.
    dark, coat, lapel, skin, light, hair, shade = pal
    def Q(pts,c): poly([(cx+x,cy+y) for x,y in pts],c)
    def B(x,y,w,h,c): box(cx+x,cy+y,w,h,c)
    Q([(-39,90),(-39,63),(-36,54),(-26,46),(-14,43),(-12,39),(-12,34),(15,34),(15,42),(25,46),(34,52),(39,64),(39,90)],dark)
    Q([(-38,78),(-37,60),(-32,53),(-17,46),(-12,48),(-3,61),(3,62),(17,49),(31,54),(37,63),(38,90),(-37,90)],coat)
    Q([(-26,52),(-15,46),(-2,64),(-8,72),(-3,78),(-4,90),(-14,90),(-16,77),(-22,70),(-17,66)],lapel)
    Q([(22,51),(14,46),(4,63),(9,72),(4,78),(5,90),(13,90),(17,76),(22,70),(17,66)],lapel)
    Q([(-8,45),(12,44),(4,60),(-4,60)],shade)
    Q([(-3,53),(5,53),(8,62),(2,72),(-5,62)],'#262534' if not small else dark)
    B(-25,79,10,1,lapel);B(12,82,9,2,dark)
    B(3,78,2,2,lapel);B(3,87,2,2,lapel);B(-25,56,2,10,lapel)
    Q([(-17,6),(-16,0),(-9,-7),(8,-7),(16,-1),(20,13),(19,27),(15,40),(9,46),(-4,47),(-12,43),(-18,37),(-22,25),(-22,14)],hair)
    Q([(-16,9),(-10,2),(4,3),(15,9),(16,19),(18,20),(17,29),(15,29),(13,37),(6,43),(-5,43),(-12,39),(-15,34),(-17,26),(-19,25),(-19,18)],skin)
    Q([(5,6),(15,10),(17,20),(17,29),(14,33),(12,38),(7,42),(0,42),(5,35),(6,24)],shade)
    Q([(-17,3),(-11,-3),(7,-5),(15,-1),(18,6),(16,13),(10,9),(10,7),(4,8),(2,5),(-3,5),(-5,9),(-13,10),(-16,17),(-18,16)],hair)
    B(-11,13,8,2,dark);B(4,13,7,2,dark);B(-8,19,3,2,light);B(6,19,3,2,light)
    B(-6,19,1,2,hair);B(8,19,1,2,hair)
    B(-1,20,2,8,light);B(1,27,3,1,shade);B(-7,33,12,2,shade);B(-5,33,5,1,dark)
    B(-9,26,2,2,light);B(-12,34,2,1,light);B(12,25,1,5,light)
    if not small: B(24,70,3,4,'#748077')
def reflection(cx,cy):
    pal=('#22272b','#333c41','#4b5352','#68645c','#8b7864','#272831','#4e4d4a')
    coat(cx,cy,pal,True)
def floor_number(n,x,y):
    box(x,y,25,14,'#302525');box(x+2,y+2,21,10,'#19191e')
    text(x+12,y+4,n,8,'#e1aa6d','mt',True)

# Booth wall; limited set of shared colors, hard edges.
box(0,0,195,36,'#2b2528');box(0,35,195,2,'#141418')
text(12,19,'Hotel 13',12,'#e8c89a',bold=True)
text(153,20,'00:47',9,'#e0b887','rt',True)
box(167,14,18,16,'#3e3538');box(172,18,2,8,'#d7c097');box(179,18,2,8,'#d7c097')
box(0,37,195,180,'#393036');box(0,37,195,114,'#474046')
for y in range(43,151,9):ln(0,y,194,y,'#50474b')
for x in [9,19,175,185]:
    box(x,37,2,137,'#322b32');box(x+2,37,1,137,'#5b4b4c')
box(0,47,195,4,'#6e594e');box(0,51,195,4,'#242329')
box(0,142,195,3,'#816155');box(0,145,195,6,'#332831')
# Elevator recess; its mirrored right side carries the actual clue.
poly([(31,69),(163,69),(172,77),(172,185),(23,185),(23,77)],'#25252b')
poly([(35,67),(159,67),(166,73),(166,184),(28,184),(28,73)],'#906751')
poly([(38,71),(156,71),(161,77),(161,182),(33,182),(33,77)],'#ba8b64')
box(39,77,116,104,'#3a3336');box(42,80,113,91,'#5d5050')
box(44,81,110,7,'#6c5347');box(47,83,104,2,'#d8a476')
box(43,88,111,67,'#63534e')
for y in range(91,154,8):ln(43,y,154,y,'#6c5a51')
box(111,88,37,72,'#423b3d');box(113,90,33,68,'#65575a')
box(115,92,29,64,'#3d4a4b')
# Mirror clipped to preserve the depth cue.
before=i.copy()
reflection(125,124)
poly([(134,111),(134,103),(136,97),(141,97),(144,100),(144,116),(140,120),(136,116),(136,111)],'#252c31')
box(139,104,1,1,'#8e7862')
poly([(137,111),(137,105),(139,105),(139,110),(140,110),(140,102),(141,102),(141,110),(143,107),(144,107),(144,116),(142,121),(138,120),(136,115),(135,113),(136,112)],'#a79a7f')
ln(139,116,142,116,'#6d6c60')
outside=i.copy()
outside.paste(before.crop((0,0,195,92)),(0,0))
outside.paste(before.crop((0,92,115,157)),(0,92))
outside.paste(before.crop((144,92,195,157)),(144,92))
outside.paste(before.crop((0,157,195,422)),(0,157))
i.paste(outside)
ln(116,109,130,94,'#637273');ln(119,111,137,94,'#4e5e5e')
box(0,172,195,17,'#30272b')
poly([(47,159),(151,159),(178,181),(18,181)],'#5c4645')
for sx in (27,54,77,111,144,168):ln(99,158,sx,181,'#382f36')
ln(36,170,155,170,'#aa7960')
box(30,81,4,91,'#6a4e42');box(162,81,3,91,'#6a4e42')
floor_number('13',86,56)
# Bell panel on wall, the style is functional not decorative.
box(177,111,12,18,'#211d26');box(178,113,10,14,'#63514a')
box(181,116,4,3,'#c78c66');box(181,122,4,3,'#251f28')
# Person in front of elevator; offset to let player see the reflected second head.
pal=('#242128','#8c4851','#ad6260','#c98871','#e1b095','#2c2833','#905c59')
coat(81,103,pal)
box(0,181,195,8,'#17171b');box(0,182,195,2,'#a17861')
box(0,189,195,30,'#4b3536');box(0,189,195,2,'#724d49');box(0,217,195,2,'#30252c')
text(98,201,'«Tengo reserva a mi nombre.»',8,'#e7d2ab','mt')
# Reservation sheet in the actual work area. No decorative labels, no answer overlay.
box(0,219,195,166,'#57433e'); box(0,222,195,3,'#634b41')
for y in (233,254,286,309,342,360,382):
    ln(0,y,194,y,'#58413c')
box(13,239,174,107,'#231d24');box(10,236,174,106,'#d8bf8c')
box(10,236,174,19,'#b4976b');box(10,254,174,1,'#907452')
text(18,243,'Reserva',11,'#3d3027',bold=True);text(175,245,'N.º 028',8,'#443a2b','rt',True)
ln(18,263,175,263,'#b19772')
text(18,270,'Mara Bell',12,'#302821',bold=True)
text(18,288,'Habitación',8,'#473a2c')
text(114,288,'Huéspedes',8,'#473a2c')
text(18,303,'13',16,'#382b25',bold=True);text(114,303,'1',16,'#382b25',bold=True)
ln(18,324,175,324,'#b19772')
text(18,331,'Entrada: 23:40',8,'#514135')
# Textural hand marks on the actual paper only.
for x,y in [(104,259),(68,274),(161,270),(143,281),(34,302),(152,312),(164,314),(161,315),(92,319),(89,321)]:
    box(x,y,1,1,'#bca277')
stamp(10,356,'#80434a','#572f38','Denegar')
stamp(100,356,'#42635b','#304840','Abrir')
box(0,391,195,31,'#282125');box(0,391,195,1,'#312a2b')
text(10,403,'Huésped 03 / 08',8,'#c1a68d')
text(185,403,'Turno 02',8,'#c1a68d','rt')

# The gameplay frame above is the single source for the elevator, visitor and slip.
out=Path(__file__).resolve().parents[1]/'screens'
out.mkdir(parents=True,exist_ok=True)
game=i.copy()
NEAR=Image.Resampling.NEAREST
def reset(w=195,h=422,c='#221c21'):
    global i,d
    i=Image.new('RGB',(w,h),c)
    d=ImageDraw.Draw(i)
def load(image):
    global i,d
    i=image.copy(); d=ImageDraw.Draw(i)
def png(name,scale=6):
    i.resize((i.width*scale,i.height*scale),NEAR).save(out/name,optimize=True)
def controls():
    stamp(10,356,'#80434a','#572f38','Denegar')
    stamp(100,356,'#42635b','#304840','Abrir')
def top(title, detail=''):
    box(0,0,195,36,'#2b2528');box(0,35,195,2,'#141418')
    text(12,19,title,12,'#e8c89a',bold=True)
    if detail: text(183,22,detail,8,'#c1a68d','rt')
def btn(x,y,w,s,c='#42635b',deep='#304840'):
    box(x+2,y+3,w,28,'#17171b');box(x,y,w,28,deep)
    box(x+2,y+2,w-4,24,c);box(x+4,y+4,w-8,20,deep);box(x+5,y+5,w-10,18,c)
    text(x+w//2,y+8,s,11,'#f1e4c4','mt',True)
def marquee(x,y,w,h,word,n):
    box(x-3,y+3,w+6,h,'#201e25');box(x,y,w,h,'#593e3e')
    box(x+2,y+2,w-4,h-4,'#a37d60');box(x+3,y+3,w-6,h-6,'#3b2e35')
    text(x+w//2,y+(h-n)//2,word,n,'#f3d09a','mt',True)
def lightwindow(x,y):
    box(x,y,12,22,'#251f2a')
    box(x+2,y+2,8,17,'#5d4944');box(x+3,y+3,6,14,'#bd8b63')
    box(x+4,y+4,4,9,'#d4a674')
    box(x+5,y+3,1,14,'#785b54');box(x+3,y+10,6,1,'#785b54')
    box(x-1,y+20,14,2,'#937062')
def exterior():
    # Draw original tile-repeated masonry and an isolated lobby canopy.
    box(0,0,195,422,'#1c1e28')
    box(0,62,195,168,'#262633')
    box(136,29,25,24,'#aaa28d');box(133,35,31,11,'#aaa28d')
    box(139,25,18,3,'#aaa28d');box(138,53,20,3,'#aaa28d')
    box(151,31,16,15,'#272836')
    for x,y in [(15,27),(34,48),(61,30),(109,36),(118,15),(175,80),(177,30),(83,14),(20,77)]:
        box(x,y,1,1,'#8e8581')
    poly([(0,152),(16,152),(16,121),(27,121),(27,179),(47,179),(47,113),(58,113),(58,203),(157,203),(157,126),(167,126),(167,108),(177,108),(177,170),(195,170),(195,258),(0,258)],'#30303a')
    poly([(21,264),(21,123),(32,123),(32,102),(58,102),(58,88),(69,88),(69,71),(125,71),(125,88),(138,88),(138,103),(154,103),(154,123),(172,123),(172,264)],'#523e47')
    box(69,72,56,9,'#79545a');box(61,88,75,7,'#785658');box(31,107,126,6,'#85625a')
    box(25,126,144,135,'#60474d')
    for y in range(132,258,8):
        ln(24,y,169,y,'#523d46')
        for x in range(25+(y%3)*3,167,13):box(x,y+1,1,6,'#563f46')
    for x,y in [(38,136),(65,136),(118,136),(145,136),(38,179),(65,179),(118,179),(145,179),(38,219),(145,219)]:
        lightwindow(x,y)
    box(79,116,37,8,'#65464d');box(84,118,27,3,'#a47b62')
    poly([(56,220),(64,206),(132,206),(140,220),(140,226),(56,226)],'#5c373e')
    box(56,224,84,4,'#c58a63');box(65,228,65,33,'#51363a')
    box(73,228,49,32,'#d09a6b');box(78,232,39,28,'#655252')
    box(79,234,37,17,'#846659');box(88,234,2,18,'#48343d');box(104,234,2,18,'#48343d')
    box(82,249,10,2,'#bea47a');box(104,249,10,2,'#bea47a')
    box(67,258,60,4,'#b28364');box(58,262,78,3,'#6a5050')
    box(0,265,195,22,'#292632')
    ln(1,269,192,269,'#483b47');ln(13,282,181,282,'#3c3440')
    poly([(69,266),(127,266),(160,284),(38,284)],'#554047')
    for xx in (52,72,121,140):ln(xx,282,98+(xx-98)//3,267,'#725359')
    marquee(54,149,88,31,'HOTEL 13',15)

# 01. Front door: title screen is a location, not a crop of the gameplay.
reset();exterior()
text(98,313,'Turno de noche',14,'#e7c99b','mt',True)
btn(23,341,149,'Empezar turno')
text(97,391,'Ajustes',9,'#c1a68d','mt')
png('01-entrada.png')

# 02. Approved reservation scene.
load(game);png('02-reserva.png')

# 03. Inspection expands the only interactive evidence without solving it.
load(game)
top('Inspección','00:39')
box(0,219,195,172,'#453a40');box(0,219,195,2,'#846650')
box(12,230,174,116,'#241e26');box(9,227,174,116,'#c8af83')
box(9,227,174,19,'#9b7959')
text(18,234,'Detalle del espejo',9,'#2c2524',bold=True)
mirror=game.crop((114,92,145,157)).resize((43,90),NEAR)
i.paste(mirror,(25,249))
box(19,249,5,90,'#655350')
box(68,249,2,90,'#655350')
box(75,253,99,81,'#d9c295')
text(82,261,'Reserva',10,'#3b2f27',bold=True)
ln(82,276,166,276,'#947959')
text(82,284,'Mara Bell',9,'#3b2f27')
text(82,299,'Huéspedes',8,'#594837')
text(82,312,'1',12,'#302821',bold=True)
btn(9,355,176,'Volver al mostrador','#6a5050','#49383c')
box(0,391,195,31,'#282125');box(0,391,195,1,'#312a2b')
text(10,403,'Huésped 03 / 08',8,'#c1a68d');text(185,403,'Turno 02',8,'#c1a68d','rt')
png('03-inspeccion.png')

# 04. Read the report and restart without hunting for the primary action.
reset(c='#3d3035');top('Fin del turno','Turno 02')
box(0,37,195,86,'#35292e');box(0,109,195,8,'#624742')
for y in (126,156,217,264,298,331):
    ln(0,y,194,y,'#503a3c')
# Rear desk with bell and lamp silhouetted in the now dark window.
box(25,51,106,52,'#1f2129');box(28,53,101,47,'#37313a')
box(32,57,92,41,'#292a36')
for x in (61,92):box(x,57,2,43,'#5d4c50')
box(157,60,4,39,'#9a735b');box(147,98,25,4,'#1c1b23')
poly([(148,61),(153,49),(168,49),(173,61)],'#b78d65')
box(149,63,23,2,'#5f4949')
poly([(44,107),(45,102),(50,99),(57,99),(62,103),(64,107)],'#9b7259')
box(49,97,9,2,'#3b2a34')
box(13,140,175,185,'#241f23');box(9,136,175,185,'#d3ba8e')
box(9,136,175,21,'#aa8b64');text(18,144,'Parte de recepción',10,'#392c27',bold=True)
text(19,177,'7 / 8',24,'#3c3028',bold=True)
text(19,212,'Decisiones correctas',9,'#493a2d')
ln(19,230,174,230,'#ac8f67')
text(19,243,'03  Mara Bell',10,'#3b3028',bold=True)
text(19,263,'Denegada correctamente',8,'#3c5546',bold=True)
text(19,280,'En el espejo había una mano',8,'#48392e')
text(19,293,'que no era suya.',8,'#48392e')
btn(10,342,175,'Repetir turno')
text(97,391,'Volver a recepción',9,'#e2cbab','mt')
png('04-resultados.png')

# Icon, opaque, purposely no title copy on the icon. Indicator alone identifies it.
reset(128,128,c='#26232d')
box(0,0,128,27,'#301f2a');box(0,105,128,23,'#211d26')
for x in (9,13,113,117):
    box(x,0,2,128,'#433039')
poly([(25,108),(25,33),(34,24),(94,24),(103,33),(103,108)],'#af7f63')
poly([(30,105),(30,35),(36,29),(92,29),(98,35),(98,105)],'#694d4e')
box(33,38,62,63,'#302a36')
box(37,39,25,62,'#574453');box(66,39,25,62,'#493e4c')
for x in (41,46,51,74,79,84):
    ln(x,42,x,98,'#79625e');ln(x+1,42,x+1,98,'#3c3443')
box(62,41,4,61,'#bf936e');box(63,41,1,61,'#f6c68b')
box(29,102,70,4,'#c59268');box(23,106,82,5,'#5c4950')
box(44,14,40,25,'#4c373c');box(47,17,34,19,'#1c1b23')
# 13 on the traditional dot display, designed as a bitmap glyph.
digits=['011001110','001000010','001001110','001000010','011101110']
for yy,row in enumerate(digits):
    for xx,v in enumerate(row):
        if v=='1':box(50+xx*3,19+yy*3,2,2,'#f0aa68')
png('icon.png',8)

# Loop: solid doors part across the existing lobby artwork. Holds keep it calm.
frames=[];durations=[]
for close,hold in [(56,500),(44,135),(32,120),(20,120),(9,125),(0,1300),(9,125),(20,120),(32,120),(44,140)]:
    load(game)
    if close:
        mid=97
        for x,w in [(mid-56,close),(mid+56-close,close)]:
            box(x,87,w,94,'#352b37')
            box(x+1,90,w-1,86,'#55434e')
            if w>5:
                box(x+2,92,w-4,82,'#634d53')
                for xx in range(x+4,x+w-2,4): box(xx,93,1,79,'#503f51')
            ln(x,87,x,180,'#a77862')
        ln(mid-56+close-1,87,mid-56+close-1,180,'#ba8964')
    frame=i.resize((390,844),NEAR)
    frames.append(frame.quantize(colors=80,dither=Image.Dither.NONE))
    durations.append(hold)
frames[0].save(out/'ascensor.gif',save_all=True,append_images=frames[1:],loop=0,duration=durations,disposal=2,optimize=True)
