"""Loads the MPFB human generator (GPL, kept outside this repository) and gives access to its services.
MPFB_SRC points at mpfb2/src/mpfb, MH_ASSETS at a folder with the unpacked CC0 asset packs."""
import importlib, os, sys

SRC = os.environ.get("MPFB_SRC", "/home/claude/mh/mpfb2/src/mpfb")
ASSETS = os.environ.get("MH_ASSETS", "/home/claude/mh/assets")
USER = os.environ.get("MPFB_USER", "/home/claude/mh/blender_user")
os.environ["BLENDER_USER_RESOURCES"] = USER


def load():
    import bpy
    d = os.path.join(USER, "extensions/user_default")
    os.makedirs(d, exist_ok=True)
    if not os.path.lexists(d + "/mpfb"): os.symlink(SRC, d + "/mpfb")
    out = os.dup(1); null = os.open(os.devnull, os.O_WRONLY); os.dup2(null, 1)
    try: bpy.ops.preferences.addon_enable(module="bl_ext.user_default.mpfb")
    finally: sys.stdout.flush(); os.dup2(out, 1)
    return bpy


def service(module, name):
    return getattr(importlib.import_module("bl_ext.user_default.mpfb." + module), name)


def asset(kind, name):
    """Full path of an .mhclo or .mhmat asset by folder name."""
    d = os.path.join(ASSETS, kind, name)
    for f in sorted(os.listdir(d)):
        if f.endswith(".mhmat" if kind == "skins" else ".mhclo"): return os.path.join(d, f)
    raise FileNotFoundError(d)
