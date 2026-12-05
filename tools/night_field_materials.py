"""Prepare the original Night Field material and foliage atlases for Godot.

Run with the bundled source atlases or pass your own. The resulting textures
are checked in; no Python dependencies or authoring inputs are needed to play.
"""
import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

OUT = Path(__file__).resolve().parents[1] / "assets" / "night_field"
SOURCE = Path(__file__).resolve().with_name("night_field_sources")


def quadrant(im, col, row):
    w, h = im.size
    return im.crop((col*w//2, row*h//2, (col+1)*w//2, (row+1)*h//2))


def repeat_edges(pixels, axis, band=14):
    """Meet opposing edges halfway within a narrow blended strip."""
    view = np.swapaxes(pixels, 0, axis)
    a, b = view[:band].copy(), view[-band:][::-1].copy()
    u = np.linspace(1, 0, band)[:, None, None]
    weight = .5*u*u*(3-2*u)
    view[:band] = a*(1-weight) + b*weight
    view[-band:] = (b*(1-weight) + a*weight)[::-1]


def material(image, name, relief, roughness):
    pixels = np.array(image.convert("RGB"), dtype=np.float32)
    repeat_edges(pixels, 0)
    repeat_edges(pixels, 1)
    color = Image.fromarray(np.uint8(pixels))
    color.save(OUT/f"{name}.jpg", quality=93)
    y = np.asarray(color.convert("L").filter(ImageFilter.GaussianBlur(0.7)), dtype=float)/255
    dx = (np.roll(y,1,1)-np.roll(y,-1,1))*relief
    dy = (np.roll(y,-1,0)-np.roll(y,1,0))*relief
    normal = np.dstack((dx,dy,np.ones_like(dx)))
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    Image.fromarray(np.uint8((normal+1)*127.5)).save(OUT/f"{name}-normal.png")
    values = np.uint8(np.clip(roughness+(y-y.mean())*47,0,255))
    Image.fromarray(values).save(OUT/f"{name}-rough.jpg",quality=88)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("surface",nargs="?",type=Path,default=SOURCE/"source-atlas.webp")
    parser.add_argument("foliage",nargs="?",type=Path,default=SOURCE/"foliage-atlas.webp")
    parser.add_argument("--glass",type=Path,default=SOURCE/"glass-atlas.webp")
    args = parser.parse_args()
    surface = Image.open(args.surface)
    foliage = Image.open(args.foliage).convert("RGBA")
    for i, (name,relief,roughness) in enumerate([
        ("clapboard",2.9,194),("bark",3.2,224),("duff",2.2,216),("loam",2.7,186)
    ]):
        material(quadrant(surface,i%2,i//2),name,relief,roughness)
    for i, name in enumerate(["cedar-spray","fir-tip","sword-fern","wild-oats"]):
        cutout = quadrant(foliage,i%2,i//2)
        # Isolate the specimen from tiny stray alpha fragments on quadrant edges.
        cutout = cutout.crop((3,3,cutout.width-3,cutout.height-3))
        cutout.thumbnail((506,506),Image.Resampling.LANCZOS)
        tile = Image.new("RGBA",(512,512))
        tile.paste(cutout,((512-cutout.width)//2,(512-cutout.height)//2))
        tile.save(OUT/f"{name}.png")
    glass = Image.open(args.glass).convert("RGB")
    w,h = glass.size
    for i,name in enumerate(["star-glass","oat-glass"]):
        tile = glass.crop((i*w//2,0,(i+1)*w//2,h))
        y,x = np.where(np.max(np.asarray(tile),axis=2)>47)
        trimmed = tile.crop((x.min()-2,y.min()-2,x.max()+3,y.max()+3))
        trimmed.thumbnail((600,640),Image.Resampling.LANCZOS)
        trimmed.save(OUT/f"{name}.jpg",quality=94)


if __name__ == "__main__":
    main()
