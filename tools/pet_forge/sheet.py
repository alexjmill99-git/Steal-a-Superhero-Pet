"""Join review renders side by side: uv run --with pillow python tools/pet_forge/sheet.py out.png in1.png in2.png ..."""
import sys
from PIL import Image
ims = [Image.open(p).convert("RGBA") for p in sys.argv[2:]]
h = min(i.height for i in ims); ims = [i.resize((int(i.width * h / i.height), h)) for i in ims]
out = Image.new("RGB", (sum(i.width for i in ims), h), (235, 235, 235)); x = 0
for i in ims:
    out.paste(i, (x, 0), i); x += i.width
out.save(sys.argv[1])
