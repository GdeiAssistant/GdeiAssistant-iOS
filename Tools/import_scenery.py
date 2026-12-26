#!/usr/bin/env python3
"""Import the Lingnan scenery SVGs of the web repository into the asset catalog.

Usage: python3 Tools/import_scenery.py <web>/frontend/src/assets/scenery

The web repository draws and colours the artwork (design/generate-illustrations.mjs), so change it
there and import it again; everything in Assets.xcassets/Scenery is generated.
"""

import json
import re
import shutil
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "GdeiAssistant-iOS/Assets.xcassets/Scenery"
SVG = "{http://www.w3.org/2000/svg}"

# Image set -> (drawn height in points, light source, dark source). Xcode rasterises at this height.
IMAGES = {
    "landmark-tower": (116, "tower-day", "tower-night"),
    "landmark-diaolou": (106, "diaolou-day", "diaolou-night"),
    "landmark-rams": (88, "rams-day", "rams-night"),
    "landmark-lion": (90, "lion-day", "lion-night"),
    "landmark-qilou": (66, "qilou-day", "qilou-night"),
    "landmark-chenjiaci": (80, "chenjiaci-day", "chenjiaci-night"),
    "landmark-kapok": (86, "kapok-day", "kapok-night"),
    "landmark-frangipani": (84, "frangipani-day", "frangipani-night"),
    "scene-street": (90, "street-day", "street-night"),
    "scene-street-dusk": (90, "street-dusk", None),
    "scene-temple": (105, "chenjiaci-day", "chenjiaci-night"),
    "scene-temple-dusk": (105, "chenjiaci-dusk", None),
    "scene-rams": (72, "rams-far-day", "rams-far-night"),
    "scene-rams-dusk": (72, "rams-far-dusk", None),
    "scene-tower": (206, "tower-far-day", "tower-night"),
    "scene-tower-dusk": (206, "tower-far-dusk", None),
    "street-line": (72, "street-line", None),
    "avatar-default": (96, "avatar-default", None),
}
TEMPLATES = {"street-line"}


def resolve(value, variables):
    return re.sub(r"var\((--[\w-]+)\)", lambda match: variables[match.group(1)], value)


def emit(node, variables, symbols, parts):
    """Write one element; asset catalogs know neither <use> nor CSS variables."""
    tag = node.tag.replace(SVG, "")
    if tag == "defs":
        return
    if tag == "use":
        left = float(node.get("x", "0"))
        if left >= symbols["width"]:
            return
        colours = dict(re.findall(r"(--[\w-]+):\s*([^;]+)", node.get("style", "")))
        parts.append(f'<g transform="translate({left:g} 0)">')
        emit(symbols[node.get("href").lstrip("#")], {**variables, **colours}, symbols, parts)
        parts.append("</g>")
        return
    attributes = "".join(
        f' {name}="{resolve(value, variables)}"' for name, value in node.attrib.items() if name != "id"
    )
    if len(node) == 0:
        parts.append(f"<{tag}{attributes}/>")
        return
    parts.append(f"<{tag}{attributes}>")
    for child in node:
        emit(child, variables, symbols, parts)
    parts.append(f"</{tag}>")


def convert(source, target, height):
    root = ET.parse(source).getroot()
    view_width, view_height = map(float, root.get("viewBox").split()[2:])
    symbols = {node.get("id"): node for node in root.iter() if node.get("id")}
    symbols["width"] = view_width
    parts = [
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{root.get("viewBox")}"'
        f' width="{height * view_width / view_height:.2f}" height="{height}">'
    ]
    for child in root:
        emit(child, {}, symbols, parts)
    target.write_text("".join(parts) + "</svg>\n", encoding="utf-8")


def write_contents(folder, body):
    info = {"info": {"author": "xcode", "version": 1}}
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "Contents.json").write_text(json.dumps({**body, **info}, indent=2) + "\n", encoding="utf-8")


def main():
    source = Path(sys.argv[1])
    if OUT.exists():
        shutil.rmtree(OUT)
    write_contents(OUT, {})
    for name, (height, light, dark) in IMAGES.items():
        folder = OUT / f"{name}.imageset"
        images = [{"filename": f"{name}.svg", "idiom": "universal"}]
        if dark:
            images.append({
                "appearances": [{"appearance": "luminosity", "value": "dark"}],
                "filename": f"{name}-night.svg",
                "idiom": "universal",
            })
        intent = "template" if name in TEMPLATES else "original"
        write_contents(folder, {"images": images, "properties": {"template-rendering-intent": intent}})
        convert(source / f"{light}.svg", folder / f"{name}.svg", height)
        if dark:
            convert(source / f"{dark}.svg", folder / f"{name}-night.svg", height)
    print(f"{len(IMAGES)} image sets written to {OUT}")


if __name__ == "__main__":
    main()
