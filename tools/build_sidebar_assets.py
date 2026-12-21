"""Rasterize the bundled Apache-licensed Material icons for the Roku rail."""
from pathlib import Path
from PIL import Image, ImageFont, ImageDraw
import shutil

root = Path(__file__).resolve().parents[1]
source = root.parent / 'WebOS/assets/fonts/MaterialIcons-Regular.woff2'
font = ImageFont.truetype(str(source), 256)
icons = {'calendar': 0xEBCC, 'local': 0xE0C8, 'sports': 0xEA23}
for name, code in icons.items():
    image = Image.new('RGBA', (256, 256))
    ImageDraw.Draw(image).text((0, 0), chr(code), font=font, fill='white')
    assert image.getbbox(), name
    for size, destination in [(64, root/'images'/f'ic_{name}.png'),
                              (40, root/'images/s'/f'ic_{name}_40.png')]:
        destination.parent.mkdir(exist_ok=True)
        image.resize((size, size), Image.Resampling.LANCZOS).save(destination)
shutil.copy2(source.with_name('MaterialIcons-NOTICE.txt'), root/'assets/fonts/MaterialIcons-NOTICE.txt')
print('Generated six small sidebar assets; retained the Material Icons notice.')
