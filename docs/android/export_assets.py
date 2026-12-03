#!/usr/bin/env python3
"""
Copy QuizSpark's artwork and sounds into an Android project.

    python3 docs/android/export_assets.py  /path/to/android/app/src/main

Run it from the root of the iOS repository. It reads docs/android/data/assets.json,
so the names it writes are the ones the port guide uses.

  * Images go to  res/drawable-nodpi/<android_name>.png
    "nodpi" because every picture is drawn at fixed fractions of the screen
    (see the guide), never at a density-bucketed size. Do not let Android
    scale them per density bucket.
  * Sounds go to  res/raw/<name>.<ext>
  * The 29 images nothing in the app uses are skipped unless --all is given.
  * The app icon is copied to  ic_launcher_source.png  next to res/, as the
    source for Android Studio's Image Asset wizard (Android needs an adaptive
    icon, which the wizard builds from it).

Nothing is converted. The PNGs total about 126 MB; converting them to WebP in
Android Studio (right-click res -> Convert to WebP, lossless for anything with
transparency) cuts that by well over half and is strongly recommended before
release.
"""
import json
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))


def main() -> int:
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    copy_all = "--all" in sys.argv
    if len(args) != 1:
        print(__doc__)
        return 2
    target = os.path.abspath(args[0])
    with open(os.path.join(HERE, "data", "assets.json"), encoding="utf-8") as f:
        catalog = json.load(f)

    drawable = os.path.join(target, "res", "drawable-nodpi")
    raw = os.path.join(target, "res", "raw")
    os.makedirs(drawable, exist_ok=True)
    os.makedirs(raw, exist_ok=True)

    unused = set(catalog.get("unreferenced", []))
    copied = skipped = 0
    for image in catalog["images"]:
        if image["name"] in unused and not copy_all:
            skipped += 1
            continue
        src = os.path.join(REPO, catalog["assetCatalog"], image["name"] + ".imageset", image["file"])
        ext = os.path.splitext(image["file"])[1].lower()
        shutil.copyfile(src, os.path.join(drawable, image["android"] + ext))
        copied += 1

    for sound in catalog["sounds"]:
        src = os.path.join(REPO, sound["file"])
        shutil.copyfile(src, os.path.join(target, sound["android"]))

    icon = os.path.join(REPO, catalog["appIcon"]["file"])
    shutil.copyfile(icon, os.path.join(target, "ic_launcher_source.png"))

    print(f"{copied} images -> {drawable}")
    print(f"{skipped} unused images skipped (pass --all to copy them too)")
    print(f"{len(catalog['sounds'])} sounds -> {raw}")
    print(f"app icon -> {os.path.join(target, 'ic_launcher_source.png')}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
