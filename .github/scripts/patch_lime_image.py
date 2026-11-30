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
old = (
    "\t@:noCompletion private function __fromFile(path:String, onload:Image->Void = null, onerror:Void->Void = null):Bool\n"
    "\t{\n"
    "\t\t#if (js && html5)\n"
    "\t\tvar image:JSImage = untyped #if haxe4 js.Syntax.code #else __js__ #end ('new window.Image ()');"
)
new = (
    "\t@:noCompletion private function __fromFile(path:String, onload:Image->Void = null, onerror:Void->Void = null):Bool\n"
    "\t{\n"
    "\t\t#if (js && html5)\n"
    "\t\tvar __imgs:Dynamic = untyped js.Browser.window.__CNE_FS_IMAGES;\n"
    "\t\tif (__imgs != null)\n"
    "\t\t{\n"
    "\t\t\tvar __img:Dynamic = Reflect.field(__imgs, path);\n"
    "\t\t\tif (__img == null) __img = Reflect.field(__imgs, StringTools.urlDecode(path));\n"
    "\t\t\tif (__img != null)\n"
    "\t\t\t{\n"
    "\t\t\t\t__image = __img;\n"
    "\t\t\t\tif (onload != null) onload(this);\n"
    "\t\t\t\treturn true;\n"
    "\t\t\t}\n"
    "\t\t}\n"
    "\t\tvar __fs:Dynamic = untyped js.Browser.window.__CNE_FS_url;\n"
    "\t\tif (__fs != null)\n"
    "\t\t{\n"
    "\t\t\tvar mapped:Dynamic = __fs(path);\n"
    "\t\t\tif (mapped != null) path = cast mapped;\n"
    "\t\t}\n"
    "\t\tvar image:JSImage = untyped #if haxe4 js.Syntax.code #else __js__ #end ('new window.Image ()');"
)
if old in s:
    open(p, 'w', encoding='utf-8').write(s.replace(old, new, 1))
    print('IMAGE_PATCHED')
else:
    print('NO_MATCH')
