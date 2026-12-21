"""Compare the selected Today chip against the captured Android emulator frame.

This checks one layout anchor; it does not certify full-screen visual parity.
Usage: python check_sports_reference.py android.png roku.png [result.json]
"""
from PIL import Image
from pathlib import Path
import json
import sys


def today_box(path):
    image=Image.open(path).convert("RGB")
    scale=image.width/1920
    points=[]
    for y in range(round(132*scale),round(196*scale)):
        for x in range(round(400*scale),round(1200*scale)):
            if min(image.getpixel((x,y)))>=230:
                points.append((x,y))
    if not points:
        raise ValueError("No selected Today chip in reference area: "+str(path))
    box=[min(x for x,y in points),min(y for x,y in points),max(x for x,y in points)+1,max(y for x,y in points)+1]
    return [round(value/scale,2) for value in box]


reference=today_box(Path(sys.argv[1]))
candidate=today_box(Path(sys.argv[2]))
delta=max(abs(a-b) for a,b in zip(reference,candidate))
result={"anchor":"Selected Today chip","reference1920":reference,"candidate1920":candidate,"maxPixelDelta":delta,
        "scope":"One date-chip anchor only; fixture game content and other views are not compared."}
print(json.dumps(result,indent=2))
if len(sys.argv)>3:
    Path(sys.argv[3]).write_text(json.dumps(result,indent=2)+"\n",encoding="utf8")
if delta>2:
    raise SystemExit("Today chip differs by more than two normalized pixels")
