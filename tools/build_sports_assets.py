"""Generate small reusable SceneGraph backgrounds and the Sports eye icon."""
from pathlib import Path
from PIL import Image, ImageDraw
import math

root = Path(__file__).resolve().parents[1] / "images"


def patch(name, radius, stroke=0):
    size = radius * 2 + 2
    scale = 4
    image = Image.new("RGBA", (size*scale,size*scale))
    draw = ImageDraw.Draw(image)
    draw.rounded_rectangle((scale,scale,(size-1)*scale-1,(size-1)*scale-1),
                           radius=radius*scale, fill=None if stroke else "white",
                           outline="white" if stroke else None, width=stroke*scale)
    image = image.resize((size,size),Image.Resampling.LANCZOS)
    # Android-format nine-patch stretch and content markers, supported by Poster.
    draw = ImageDraw.Draw(image)
    draw.line((size//2,0,size//2,0),fill="black")
    draw.line((0,size//2,0,size//2),fill="black")
    draw.line((1,size-1,size-2,size-1),fill="black")
    draw.line((size-1,1,size-1,size-2),fill="black")
    image.save(root/(name+".9.png"))


for name,radius in [("sports-pill",32),("sports-game",24),("sports-edit",18)]:
    patch(name,radius)
    patch(name+"-ring",radius,2)
    patch(name+"-focus",radius,4)

size=256
image=Image.new("RGBA",(size,size))
draw=ImageDraw.Draw(image)
points=[]
start=(12,4.5)
for a,b,end in [((7,4.5),(2.73,7.61),(1,12)),((2.73,16.39),(7,19.5),(12,19.5)),
                ((17,19.5),(21.27,16.39),(23,12)),((21.27,7.61),(17,4.5),(12,4.5))]:
    for i in range(21):
        t=i/20
        points.append(tuple((start[k]*(1-t)**3+3*a[k]*(1-t)**2*t+3*b[k]*(1-t)*t*t+end[k]*t**3)*size/24 for k in [0,1]))
    start=end
draw.polygon(points,fill="white")
draw.ellipse(tuple(v*size/24 for v in [6.5,6.5,17.5,17.5]),fill=(0,0,0,0))
draw.ellipse(tuple(v*size/24 for v in [8.7,8.7,15.3,15.3]),fill="white")
image.resize((64,64),Image.Resampling.LANCZOS).save(root/"sports-eye.png")

for name in ["my","events","tables","networks"]:
    image=Image.new("RGBA",(256,256))
    draw=ImageDraw.Draw(image)
    s=256/24
    def line(points):
        draw.line([(x*s,y*s) for x,y in points],fill="white",width=round(2*s),joint="curve")
    if name=="my":
        points=[]
        for i in range(10):
            angle=-math.pi/2+i*math.pi/5
            radius=10 if i%2==0 else 4.5
            points.append((12+math.cos(angle)*radius,12+math.sin(angle)*radius))
        line(points+[points[0]])
    elif name=="events":
        draw.rounded_rectangle((4*s,5*s,20*s,22*s),radius=2*s,outline="white",width=round(2*s))
        line([(4,10),(20,10)])
        line([(8,2),(8,7)])
        line([(16,2),(16,7)])
        draw.rectangle((8*s,14*s,12*s,18*s),fill="white")
    elif name=="tables":
        line([(6,3),(18,3),(17,11),(12,15),(7,11),(6,3)])
        line([(6,5),(2,5),(3,10),(7,12)])
        line([(18,5),(22,5),(21,10),(17,12)])
        line([(12,15),(12,20)])
        line([(7,21),(17,21)])
    else:
        for radius in [5,8,11]:
            draw.arc(((12-radius)*s,(11-radius)*s,(12+radius)*s,(11+radius)*s),195,345,fill="white",width=round(1.7*s))
        draw.ellipse((10*s,9*s,14*s,13*s),fill="white")
        line([(12,12),(7,22)])
        line([(12,12),(17,22)])
        line([(9,18),(15,18)])
    image.resize((64,64),Image.Resampling.LANCZOS).save(root/("sports-"+name+".png"))
