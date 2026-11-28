#!/usr/bin/env python3
"""Make lime's image loader read from the page's in-memory asset disk."""
import glob
import sys

paths = glob.glob('.haxelib/lime/git/src/lime/graphics/Image.hx')
if not paths:
    paths = glob.glob('.haxelib/lime/**/graphics/Image.hx', recursive=True)
if not paths:
    print('Image.hx not found')
    sys.exit(0)

p = paths[0]
s = open(p, encoding='utf-8').read()
old = "var image:JSImage = untyped js.Syntax.code('new window.Image ()');"
new = (
    "var __fs:Dynamic = untyped js.Browser.window.__CNE_FS_url;\n"
    "\t\tif (__fs != null)\n"
    "\t\t{\n"
    "\t\t\tvar mapped:Dynamic = __fs(path);\n"
    "\t\t\tif (mapped != null) path = cast mapped;\n"
    "\t\t}\n"
    "\t\t" + old
)
if old in s:
    open(p, 'w', encoding='utf-8').write(s.replace(old, new, 1))
    print('IMAGE_PATCHED')
else:
    print('NO_MATCH')
