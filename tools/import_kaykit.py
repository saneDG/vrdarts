#!/usr/bin/env python3
"""Copies the KayKit models the game uses, without the animations and textures it doesn't need.

Usage: import_kaykit.py FOLDER, where FOLDER holds clones of the packs from
https://github.com/KayKit-Game-Assets (Adventures, Skeletons, Dungeon Remastered, Halloween Bits).
All of them are by Kay Lousberg, www.kaylousberg.com, and are CC0."""
import json
import struct
import sys
from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / "assets" / "kaykit"
MOVES = {"Idle", "Unarmed_Idle", "Cheer", "Sit_Chair_Idle", "Sit_Floor_Idle", "Jump_Full_Short", "Hit_A", "Taunt",
         "Interact", "Spellcast_Raise", "Death_C_Skeletons", "Death_C_Skeletons_Resurrect"}
PEOPLE = ["Knight", "Barbarian", "Mage", "Rogue_Hooded", "Skeleton_Minion", "Skeleton_Mage", "Skeleton_Warrior"]
# name: which texture it uses
DUNGEON = """wall wall_arched wall_archedwindow_open pillar_decorated pillar floor_wood_large floor_tile_large
    banner_patternA_red banner_shield_blue banner_triple_green banner_patternB_yellow banner_shield_red
    table_long_decorated_A table_medium_tablecloth_decorated_B table_long chair stool barrel_large_decorated barrel_large
    barrel_small_stack keg_decorated keg torch_mounted candle_triple candle_thin chest_gold coin_stack_large shelf_small_candles
    shelves sword_shield_gold box_stacked bottle_A_green bottle_A_brown bottle_B_green bottle_C_brown""".split()
HALLOWEEN = ["pumpkin_orange_jackolantern", "skull_candle"]
SIZES = {5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4}


def read(path):
    data = path.read_bytes()
    if path.suffix == ".glb":
        n = struct.unpack("<I", data[12:16])[0]
        gltf = json.loads(data[20:20 + n])
        return gltf, [data[28 + n:]]
    gltf = json.loads(data)
    return gltf, [(path.parent / b["uri"]).read_bytes() for b in gltf["buffers"]]


def write(path, g, buffers, plain):
    if plain:  # Props share one texture, which the game puts on them itself.
        for key in ("images", "textures", "samplers", "materials"):
            g.pop(key, None)
        for m in g["meshes"]:
            for p in m["primitives"]:
                p.pop("material", None)
                p["attributes"].pop("TANGENT", None)
    g["animations"] = [a for a in g.get("animations", []) if a["name"] in MOVES]
    if not g["animations"]:
        del g["animations"]
    used = set()
    for m in g["meshes"]:
        for p in m["primitives"]:
            used.update(p["attributes"].values())
            if "indices" in p:
                used.add(p["indices"])
    for s in g.get("skins", []):
        used.add(s["inverseBindMatrices"])
    for a in g.get("animations", []):
        for s in a["samplers"]:
            used.update((s["input"], s["output"]))
    order = sorted(used)
    accessor = {old: new for new, old in enumerate(order)}
    g["accessors"] = [g["accessors"][i] for i in order]
    views, blob, view = [], bytearray(), {}

    def keep(i):
        if i not in view:
            v = dict(g["bufferViews"][i])
            start = v.get("byteOffset", 0)
            while len(blob) % 4:
                blob.append(0)
            part = buffers[v["buffer"]][start:start + v["byteLength"]]
            v.update(buffer=0, byteOffset=len(blob))
            blob.extend(part)
            view[i] = len(views)
            views.append(v)
        return view[i]

    for a in g["accessors"]:
        a["bufferView"] = keep(a["bufferView"])
    for im in g.get("images", []):
        im["bufferView"] = keep(im["bufferView"])
    g["bufferViews"] = views
    for m in g["meshes"]:
        for p in m["primitives"]:
            p["attributes"] = {k: accessor[v] for k, v in p["attributes"].items()}
            if "indices" in p:
                p["indices"] = accessor[p["indices"]]
    for s in g.get("skins", []):
        s["inverseBindMatrices"] = accessor[s["inverseBindMatrices"]]
    for a in g.get("animations", []):
        for s in a["samplers"]:
            s["input"], s["output"] = accessor[s["input"]], accessor[s["output"]]
    while len(blob) % 4:
        blob.append(0)
    g["buffers"] = [{"byteLength": len(blob)}]
    text = json.dumps(g, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)) + struct.pack("<I4s", len(text), b"JSON")
                     + text + struct.pack("<I4s", len(blob), b"BIN\0") + bytes(blob))


def main():
    source = Path(sys.argv[1])
    files = {}
    for p in sorted(source.rglob("*.gl*")):
        if ".git" not in p.parts and "Samples" not in p.parts:
            name = p.name.split(".")[0]
            # The .glb files stand alone, so they win over a .gltf of the same name.
            if name not in files or p.suffix == ".glb":
                files[name] = p
    for name in PEOPLE:
        write(OUT / "people" / f"{name}.glb", *read(files[name]), False)
    for name in DUNGEON + HALLOWEEN:
        write(OUT / "props" / f"{name}.glb", *read(files[name]), True)
    for wanted, saved in (("dungeon_texture.png", "dungeon.png"), ("halloweenbits_texture.png", "halloween.png")):
        found = [p for p in source.rglob(wanted) if ".git" not in p.parts]
        (OUT / saved).write_bytes(found[0].read_bytes())
    (OUT / "LICENSE.txt").write_text("Models, animations and textures by Kay Lousberg, www.kaylousberg.com.\n"
                                     "Released under Creative Commons Zero (CC0).\n")


main()
