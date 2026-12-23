"""Downloads the CC0 sources of the battlefield from Poly Haven into a cache outside the repository.

    python3 fetch.py <cache folder>

Then ground.py, mud.py, sky.py, wall.py (a and b), props.py and ruins.py make the textures and models, each on its own, and
../pack.py packs them. props.py also needs the human base meshes named in docs/CREDITS.md. preview_props.py shows results.
"""
import hashlib
import json
import os
import sys
import urllib.request

# Scan: resolution of its maps.
TEXTURES = {
    "dark_rock": "2k", "rock_face_03": "2k", "rock_boulder_dry": "2k", "slate_floor_03": "2k",
    "damaged_concrete_floor": "2k", "stone_tiles_02": "2k", "rock_boulder_cracked": "2k",
    "brown_mud_03": "2k", "burned_ground_01": "2k", "rocks_ground_02": "2k",
}
MODELS = {"kite_shield": "1k", "antique_estoc": "1k", "dead_tree_trunk_02": "1k"}
SKIES = {"overcast_soil_puresky": "2k"}
MAPS = {"Diffuse": "color", "nor_gl": "normal", "Rough": "rough", "Displacement": "height", "AO": "ao"}


def get(url):
    request = urllib.request.Request(url, headers={"User-Agent": "asset-fetch/1.0"})
    with urllib.request.urlopen(request, timeout=90) as reply:
        return reply.read()


def save(entry, path):
    if os.path.exists(path) and hashlib.md5(open(path, "rb").read()).hexdigest() == entry["md5"]:
        return
    data = get(entry["url"])
    if hashlib.md5(data).hexdigest() != entry["md5"]:
        raise RuntimeError("damaged download: " + entry["url"])
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as file:
        file.write(data)


def fetch_texture(name, size, cache):
    files = json.loads(get("https://api.polyhaven.com/files/" + name))
    for key, label in MAPS.items():
        if key in files:
            kinds = files[key][size]
            kind = "png" if key in ("Displacement", "nor_gl") and "png" in kinds else "jpg"
            save(kinds[kind], f"{cache}/{name}/{label}.{kind}")


def fetch_model(name, size, cache):
    entry = json.loads(get("https://api.polyhaven.com/files/" + name))["gltf"][size]["gltf"]
    save(entry, f"{cache}/{name}/{name}.gltf")
    for path, part in entry["include"].items():
        if ".." in path or path.startswith("/"):
            raise RuntimeError("odd path in " + name)
        save(part, f"{cache}/{name}/{path}")


def fetch_sky(name, size, cache):
    files = json.loads(get("https://api.polyhaven.com/files/" + name))
    save(files["hdri"][size]["hdr"], f"{cache}/{name}/{name}.hdr")


if __name__ == "__main__":
    for texture, size in TEXTURES.items():
        fetch_texture(texture, size, sys.argv[1])
        print(texture)
    for model, size in MODELS.items():
        fetch_model(model, size, sys.argv[1])
        print(model)
    for sky, size in SKIES.items():
        fetch_sky(sky, size, sys.argv[1])
        print(sky)
