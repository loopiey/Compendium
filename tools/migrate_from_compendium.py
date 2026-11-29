#!/usr/bin/env python3
"""Carry saved data over from the addon's old name (Compendium) to Tome of Forever.

WoW keeps an addon's saved data in a file named after the addon's folder, so after the rename the game looks for
TomeOfForever.lua and never reads Compendium.lua. This copies every Compendium.lua under WTF (account-wide and
per character) to TomeOfForever.lua with the variables renamed. The old files are left as they are.

    python tools/migrate_from_compendium.py            # WTF next to this AddOns folder
    python tools/migrate_from_compendium.py --force    # replace TomeOfForever.lua files that already exist

Quit the game first: it writes these files when you log out, and would overwrite the copies.
"""
import argparse
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
WTF = os.path.normpath(os.path.join(HERE, "..", "..", "..", "..", "WTF"))
NAMES = {"CompendiumDB": "TomeOfForeverDB", "CompendiumCharDB": "TomeOfForeverCharDB"}


def game_running():
    if os.name != "nt":
        return False
    out = subprocess.run(["tasklist"], capture_output=True, text=True).stdout.lower()
    return "wow.exe" in out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--force", action="store_true")
    args = ap.parse_args()
    if game_running():
        sys.exit("WoW is running. Quit the game completely, then run this again.")
    done = 0
    for d, _, files in os.walk(WTF):
        if os.path.basename(d) != "SavedVariables" or "Compendium.lua" not in files:
            continue
        src, dst = os.path.join(d, "Compendium.lua"), os.path.join(d, "TomeOfForever.lua")
        if os.path.exists(dst) and not args.force:
            print("skipped (already there):", dst)
            continue
        text = open(src, encoding="utf-8").read()
        for old, new in NAMES.items():
            text = re.sub(r"^%s\b" % old, new, text, flags=re.M)
        with open(dst, "w", encoding="utf-8", newline="") as f:
            f.write(text)
        print("copied:", dst)
        done += 1
    print("%d file(s) carried over." % done)


if __name__ == "__main__":
    main()
