"""Build two movable light-on-black eye layers and their shared geometry."""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageOps

out = Path("build/Nightwatch.app/Contents/Resources")
if len(sys.argv) == 1:
    image = Image.new("RGB", (1600, 1000), "#203448")
    draw = ImageDraw.Draw(image)
    draw.rounded_rectangle((500, 280, 1100, 720), 140, "#54dccc")
    draw.rounded_rectangle((550, 345, 1050, 620), 100, "black")
    draw.line((750, 667, 850, 667), "#203448", 12)
    for x in (690, 910):
        draw.ellipse((x-32, 450, x+32, 514), "white")
    polygons = [[[x-40, 440], [x+40, 440], [x+40, 520], [x-40, 520]]
                for x in (690, 910)]
    box, travel = [630, 420, 970, 540], [42, 26]
elif len(sys.argv) == 3:
    image = ImageOps.exif_transpose(Image.open(sys.argv[1])).convert("RGB")
    config = json.loads(Path(sys.argv[2]).read_text())
    polygons, box, travel = (config[k] for k in ("eyes", "box", "travel"))
else:
    sys.exit("Usage: bash build.sh [image.png geometry.json]")

w, h = image.size
l, t, r, b = box
dx, dy = travel
if not (len(polygons) == 2 and 0 <= l < r <= w and 0 <= t < b <= h
        and 0 < dx < w and 0 < dy < h):
    sys.exit("Invalid eye count, crop or travel")
previous = None
for index, polygon in enumerate(polygons):
    mask = Image.new("L", image.size)
    ImageDraw.Draw(mask).polygon([tuple(point) for point in polygon], 255)
    region = np.asarray(mask) > 0
    if previous is not None and (region & previous).any():
        sys.exit("Eye polygons overlap")
    previous = region
    alpha = np.where(region, np.asarray(image.convert("L")), 0)
    if alpha.max() < 100 or mask.crop(box).histogram()[255] != region.sum():
        sys.exit("Check crop and white eye positions")
    layer = Image.new("RGB", image.size, "white")
    layer.putalpha(Image.fromarray(np.where(alpha < 9, 0, alpha).astype("uint8")))
    layer.crop(box).save(out / f"{index}.png")
    image.paste("black", (0, 0, w, h), mask)
image.save(out / "scene.png")
geometry = dict(sceneWidth=w, sceneHeight=h, eyeWidth=r-l, eyeHeight=b-t,
                offsetX=(l+r-w)/2, offsetY=(h-t-b)/2, moveX=dx, moveY=dy)
Path("build/Geometry.swift").write_text("".join(
    f"let {name}: Double = {float(value)}\n" for name, value in geometry.items()))
