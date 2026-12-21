"""Create two static TV font faces from the owned Android Inter asset.

Run with fonttools installed. Keep the upstream OFL beside the generated faces.
"""
from pathlib import Path
from urllib.request import urlopen
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

root = Path(__file__).resolve().parents[1]
source = root.parent / "AndroidTV/app/src/main/res/font/inter_variable.ttf"
output = root / "assets/fonts"
output.mkdir(exist_ok=True)
for weight, style in [(400,"Regular"),(700,"Bold")]:
    font = instantiateVariableFont(TTFont(source), {"wght":weight,"opsz":14}, inplace=True)
    for name in font["name"].names:
        if name.nameID in [1,4,6,16,17,2]:
            text = {1:"Rooster TV Sports",2:style,4:"Rooster TV Sports "+style,
                    6:"RoosterTVSports-"+style,16:"Rooster TV Sports",17:style}[name.nameID]
            name.string = text.encode(name.getEncoding())
    path = output / ("RoosterTVSports-"+style+".ttf")
    font.save(path)
    print(path.name,path.stat().st_size)
(output/"Inter-OFL.txt").write_bytes(urlopen("https://raw.githubusercontent.com/rsms/inter/master/LICENSE.txt").read())
(output/"README.txt").write_text("Static 400/700 weight instances of the Android TV Inter font, renamed Rooster TV Sports.\n"
    "Original copyright and SIL Open Font License remain in the font metadata and Inter-OFL.txt.\n"
    "Regenerate with tools/build_sports_fonts.py and fonttools.\n",encoding="utf8")
