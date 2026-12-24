# Identity

- `marks.py`: the nine skill sigils, the two crests and the title, as numbers. `geometry.py` has the shapes they are built from.
- `python3 tools/icon/build.py` writes them into `SkillIcon.swift`, `ForceMark.swift` and `Logo.imageset`. Don't edit those outlines by hand.
- `python3 tools/icon/sheets.py <folder>` reads them back from the Swift files and makes two HTML contact sheets, `sigils.html` and `crests.html`.
- `scene.py` renders the app icon in Blender's Cycles from the game's own soldier and monster; `picture.py` paints the sky and finishes it.
  `appicon.py` grades it for the light, dark and tinted Home Screens and writes `AppIcon.appiconset`.
- `python3 tools/icon/keyart.py <folder>` draws the App Store's key art, wide and tall, through `tools/lookdev`. It isn't part of the app.

```sh
python3 tools/icon/scene.py icon icon.png 1024 1024 96
python3 tools/icon/appicon.py icon.png.exr
```

Needs Python with `bpy`, `numpy`, `scipy` and `Pillow`. The outlines are our own; the sources of the models and textures in the icon are in `docs/CREDITS.md`.
