#!/usr/bin/env python3
# Static checks for the project. Development tool; not shipped with the game.
#
# What it checks:
#   1. Every .gd file parses (gdtoolkit's GDScript parser).
#   2. Project rules from docs/decisions.md (D-02): no bare string statements
#      (a parse error from Godot 4.8), unique class_name values, autoload scripts
#      without class_name, scene and resource references that exist.
#   3. Engine API use, checked against an index built from Godot's class
#      reference: method names and argument counts on typed receivers, constants
#      and enum values on engine classes, global functions, annotations and type
#      names. This catches invented or misspelled APIs without running Godot.
#
# Usage:
#   python3 tools/dev/static_check.py                 # check the project
#   python3 tools/dev/static_check.py --build-index <godot-source-dir>
#
# The index (tools/dev/api_index.json.gz) is committed, so the check works
# without the engine source. Rebuild it when the engine baseline changes.
#
# Requires: Python 3.9+, and gdtoolkit 4.x for the parse step
# (pip install "gdtoolkit==4.*").

from __future__ import annotations

import argparse
import gzip
import json
import os
import re
import sys
import xml.etree.ElementTree as ET
from dataclasses import dataclass, field
from pathlib import Path
from typing import Optional

ROOT = Path(__file__).resolve().parents[2]
INDEX_PATH = ROOT / "tools" / "dev" / "api_index.json.gz"
SKIP_DIRS = {".godot", ".git", "addons", "build", "export", ".import"}

BUILTIN_TYPES = {
    "void", "bool", "int", "float", "String", "StringName", "NodePath",
    "Vector2", "Vector2i", "Vector3", "Vector3i", "Vector4", "Vector4i",
    "Rect2", "Rect2i", "Transform2D", "Transform3D", "Plane", "Quaternion",
    "AABB", "Basis", "Projection", "Color", "RID", "Object", "Callable",
    "Signal", "Dictionary", "Array", "PackedByteArray", "PackedInt32Array",
    "PackedInt64Array", "PackedFloat32Array", "PackedFloat64Array",
    "PackedStringArray", "PackedVector2Array", "PackedVector3Array",
    "PackedColorArray", "PackedVector4Array", "Variant",
}


# ---------------------------------------------------------------------------
# Index building
# ---------------------------------------------------------------------------

def _method_entry(m: ET.Element) -> list:
    params = m.findall("param")
    required = sum(1 for p in params if p.get("default") is None)
    qualifiers = m.get("qualifiers") or ""
    ret = m.find("return")
    ret_type = ret.get("type") if ret is not None else "void"
    if ret is not None and ret.get("enum"):
        ret_type = "int"
    vararg = "vararg" in qualifiers
    return [required, len(params), ret_type, "static" in qualifiers, vararg]


def build_index(godot_src: Path) -> dict:
    xml_files = list((godot_src / "doc" / "classes").glob("*.xml"))
    xml_files += list(godot_src.glob("modules/*/doc_classes/*.xml"))
    classes: dict = {}
    global_funcs: dict = {}
    global_consts: set = set()
    singletons: set = set()
    annotations: set = set()
    for path in xml_files:
        root = ET.parse(path).getroot()
        name = root.get("name")
        if name in ("@GlobalScope", "@GDScript"):
            methods = root.find("methods")
            if methods is not None:
                for m in methods.findall("method"):
                    global_funcs[m.get("name")] = _method_entry(m)
            members = root.find("members")
            if members is not None:
                for m in members.findall("member"):
                    singletons.add(m.get("name"))
            consts = root.find("constants")
            if consts is not None:
                for c in consts.findall("constant"):
                    global_consts.add(c.get("name"))
                    if c.get("enum"):
                        global_consts.add(c.get("enum"))
            ann = root.find("annotations")
            if ann is not None:
                for a in ann.findall("annotation"):
                    annotations.add(a.get("name"))
            continue
        entry = {
            "inherits": root.get("inherits") or "",
            "methods": {},
            "props": {},
            "signals": [],
            "consts": {},
            "enums": {},
        }
        methods = root.find("methods")
        if methods is not None:
            for m in methods.findall("method"):
                entry["methods"][m.get("name")] = _method_entry(m)
        constructors = root.find("constructors")
        if constructors is not None:
            counts = []
            for c in constructors.findall("constructor"):
                counts.append(len(c.findall("param")))
            entry["ctor"] = [min(counts) if counts else 0, max(counts) if counts else 0]
        members = root.find("members")
        if members is not None:
            for m in members.findall("member"):
                t = m.get("type") or "Variant"
                if m.get("enum"):
                    t = "int"
                entry["props"][m.get("name")] = t
        signals = root.find("signals")
        if signals is not None:
            entry["signals"] = [s.get("name") for s in signals.findall("signal")]
        consts = root.find("constants")
        if consts is not None:
            for c in consts.findall("constant"):
                cname = c.get("name")
                enum_name = c.get("enum")
                value = c.get("value") or ""
                ctype = "int"
                if name in BUILTIN_TYPES and not re.match(r"^-?\d+$", value):
                    ctype = name
                entry["consts"][cname] = ctype
                if enum_name:
                    entry["enums"].setdefault(enum_name, []).append(cname)
        classes[name] = entry
    return {
        "engine": "4.7.2-stable",
        "classes": classes,
        "global_funcs": global_funcs,
        "global_consts": sorted(global_consts),
        "singletons": sorted(singletons),
        "annotations": sorted(annotations),
    }


# ---------------------------------------------------------------------------
# Project model
# ---------------------------------------------------------------------------

@dataclass
class FuncInfo:
    name: str
    required: int
    total: int
    ret: str
    static: bool
    line: int


@dataclass
class ClassInfo:
    name: str               # class_name, inner class name or file stem
    path: str
    extends: str            # engine class, project class or res:// path
    funcs: dict = field(default_factory=dict)
    vars: dict = field(default_factory=dict)
    consts: dict = field(default_factory=dict)
    enums: dict = field(default_factory=dict)
    signals: set = field(default_factory=set)
    inner: dict = field(default_factory=dict)
    global_name: str = ""
    outer: Optional["ClassInfo"] = None


class Report:
    def __init__(self) -> None:
        self.errors: list[str] = []
        self.warnings: list[str] = []

    def error(self, path: str, line: int, msg: str) -> None:
        self.errors.append(f"{path}:{line}: error: {msg}")

    def warn(self, path: str, line: int, msg: str) -> None:
        self.warnings.append(f"{path}:{line}: warning: {msg}")


def _tok(node) -> str:
    return str(node)


def _is_tree(node) -> bool:
    return hasattr(node, "data")


def _line(node, default: int = 0) -> int:
    try:
        return node.meta.line
    except Exception:
        try:
            return node.line
        except Exception:
            return default


def split_chain(getattr_node):
    ch = getattr_node.children
    return ch[0], [_tok(c) for c in ch[2::2]]


def _type_name(raw: str) -> str:
    raw = raw.strip()
    if raw.startswith("Array["):
        return "Array"
    if raw.startswith("Dictionary["):
        return "Dictionary"
    return raw


def _type_parts(raw: str) -> list[str]:
    # Array[Foo] -> [Array, Foo]; Dictionary[K, V] -> [Dictionary, K, V]
    raw = raw.strip()
    m = re.match(r"^(Array|Dictionary)\[(.*)\]$", raw)
    if m:
        inner = [p.strip() for p in m.group(2).split(",")]
        return [m.group(1)] + inner
    return [raw]


class Project:
    def __init__(self, index: dict, report: Report) -> None:
        self.idx = index
        self.classes_engine: dict = index["classes"]
        self.report = report
        self.scripts: dict[str, ClassInfo] = {}      # res path -> info
        self.global_classes: dict[str, ClassInfo] = {}
        self.autoloads: dict[str, str] = {}           # name -> res path
        self.trees: dict[str, object] = {}
        self.all_method_names: set = set()
        for c in self.classes_engine.values():
            self.all_method_names.update(c["methods"].keys())
            self.all_method_names.update(c["props"].keys())
        self.all_method_names.update(index["global_funcs"].keys())

    # -- engine helpers ------------------------------------------------------
    def engine_chain(self, cls: str) -> list[dict]:
        out = []
        seen = set()
        while cls and cls in self.classes_engine and cls not in seen:
            seen.add(cls)
            out.append(self.classes_engine[cls])
            cls = self.classes_engine[cls]["inherits"]
        return out

    def engine_method(self, cls: str, name: str):
        for c in self.engine_chain(cls):
            if name in c["methods"]:
                return c["methods"][name]
        if cls in BUILTIN_TYPES or cls in self.classes_engine:
            obj = self.classes_engine.get("Object")
            if obj and name in obj["methods"] and cls not in BUILTIN_TYPES:
                return obj["methods"][name]
        return None

    def engine_member(self, cls: str, name: str) -> Optional[str]:
        # Returns a type for properties, constants and signals; None if missing.
        for c in self.engine_chain(cls):
            if name in c["props"]:
                return c["props"][name]
            if name in c["consts"]:
                return c["consts"][name]
            if name in c["enums"]:
                return "enum"
            if name in c["signals"]:
                return "Signal"
            if name in c["methods"]:
                return "Callable"
        return None

    # -- project helpers -----------------------------------------------------
    def resolve_class(self, name: str, ctx: Optional[ClassInfo]) -> Optional[ClassInfo]:
        if not name:
            return None
        if name.startswith('"res://') or name.startswith("res://"):
            return self.scripts.get(name.strip('"'))
        parts = name.split(".")
        head = parts[0]
        found: Optional[ClassInfo] = None
        c = ctx
        while c is not None and found is None:
            if head in c.inner:
                found = c.inner[head]
            elif head in c.consts and isinstance(c.consts[head], str) and c.consts[head].startswith("script:"):
                found = self.scripts.get(c.consts[head][7:])
            c = c.outer
        if found is None and ctx is not None and head == ctx.name and ctx.outer is None:
            found = ctx
        if found is None:
            found = self.global_classes.get(head)
        for p in parts[1:]:
            if found is None:
                return None
            found = found.inner.get(p)
        return found

    def base_of(self, info: ClassInfo) -> tuple[Optional[ClassInfo], str]:
        # Returns (project base class, engine base class name).
        ext = info.extends
        seen = set()
        cur = info
        while True:
            if not ext:
                return (None, "RefCounted")
            proj = self.resolve_class(ext, cur.outer or cur)
            if proj is not None:
                if id(proj) in seen:
                    return (None, "Object")
                seen.add(id(proj))
                return (proj, "")
            return (None, ext)

    def engine_root_of(self, info: ClassInfo) -> str:
        cur = info
        guard = 0
        while cur is not None and guard < 32:
            guard += 1
            proj, eng = self.base_of(cur)
            if proj is None:
                return eng
            cur = proj
        return "Object"

    def find_func(self, info: ClassInfo, name: str):
        cur = info
        guard = 0
        while cur is not None and guard < 32:
            guard += 1
            if name in cur.funcs:
                return cur.funcs[name]
            proj, eng = self.base_of(cur)
            if proj is None:
                return self.engine_method(eng, name)
            cur = proj
        return None

    def find_member_type(self, info: ClassInfo, name: str) -> Optional[str]:
        cur = info
        guard = 0
        while cur is not None and guard < 32:
            guard += 1
            if name in cur.vars:
                return cur.vars[name] or "Variant"
            if name in cur.consts:
                v = cur.consts[name]
                return v if v else "Variant"
            if name in cur.signals:
                return "Signal"
            if name in cur.enums:
                return "enum:" + name
            if name in cur.inner:
                return "class:" + name
            if name in cur.funcs:
                return "Callable"
            proj, eng = self.base_of(cur)
            if proj is None:
                return self.engine_member(eng, name)
            cur = proj
        return None

    def is_known_type(self, raw: str, ctx: Optional[ClassInfo]) -> bool:
        for part in _type_parts(raw):
            if not part:
                continue
            if part in BUILTIN_TYPES or part in self.classes_engine:
                continue
            if self.resolve_class(part, ctx) is not None:
                continue
            if "." in part:
                head, tail = part.split(".", 1)
                if head in self.classes_engine and tail in self.classes_engine[head]["enums"]:
                    continue
                pc = self.resolve_class(head, ctx)
                if pc is not None and (tail in pc.enums or tail in pc.inner):
                    continue
                if pc is not None:
                    found = False
                    cur = pc
                    while cur is not None and not found:
                        found = tail in cur.enums
                        cur, _ = self.base_of(cur)
                    if found:
                        continue
            else:
                # Enum declared in this class or an outer class or a base class.
                c = ctx
                found = False
                while c is not None and not found:
                    cur = c
                    guard = 0
                    while cur is not None and not found and guard < 32:
                        guard += 1
                        found = part in cur.enums
                        cur, _ = self.base_of(cur)
                    c = c.outer
                if found:
                    continue
                if part in self.idx["global_consts"]:
                    continue
            return False
        return True


# ---------------------------------------------------------------------------
# Pass 1: collect declarations
# ---------------------------------------------------------------------------

def _func_info(header, line: int, static: bool) -> FuncInfo:
    name = _tok(header.children[0])
    required = 0
    total = 0
    ret = "Variant"
    for ch in header.children[1:]:
        if _is_tree(ch) and ch.data == "func_args":
            for arg in ch.children:
                if not _is_tree(arg):
                    continue
                total += 1
                has_default = any(_is_tree(c) and c.data == "expr" for c in arg.children)
                if not has_default and arg.data != "func_arg_inf":
                    required += 1
        elif not _is_tree(ch):
            ret = _tok(ch)
    return FuncInfo(name, required, total, ret, static, line)


def _infer_literal_type(expr) -> str:
    node = expr
    while _is_tree(node) and node.data == "expr" and len(node.children) == 1:
        node = node.children[0]
    if not _is_tree(node):
        text = _tok(node)
        if re.match(r"^-?\d+$", text) or re.match(r"^0x[0-9a-fA-F_]+$", text):
            return "int"
        if re.match(r"^-?[\d_]*\.[\d_]*(e-?\d+)?$", text) or re.match(r"^-?\d+e-?\d+$", text):
            return "float"
        if text in ("true", "false"):
            return "bool"
        return ""
    if node.data == "string":
        return "String"
    if node.data == "string_name":
        return "StringName"
    if node.data == "node_path":
        return "NodePath"
    if node.data == "array":
        return "Array"
    if node.data in ("dict", "c_dict", "eq_dict"):
        return "Dictionary"
    if node.data == "standalone_call" and node.children and not _is_tree(node.children[0]):
        callee = _tok(node.children[0])
        if callee == "preload" and len(node.children) > 1:
            arg = node.children[1]
            while _is_tree(arg) and arg.data == "expr":
                arg = arg.children[0]
            if _is_tree(arg) and arg.data == "string":
                path = _tok(arg.children[0]).strip('"')
                if path.endswith(".gd"):
                    return "script:" + path
        if callee in BUILTIN_TYPES:
            return callee
    if node.data == "getattr_call":
        ga = node.children[0]
        if _is_tree(ga) and ga.data == "getattr" and len(ga.children) == 3:
            recv, _, name = ga.children
            if not _is_tree(recv) and _tok(name) == "new":
                return _tok(recv)
    if node.data == "actual_type_cast":
        return _tok(node.children[-1])
    return ""


def collect_class(project: Project, body_nodes, info: ClassInfo, path: str) -> None:
    pending_static = False
    for node in body_nodes:
        if not _is_tree(node):
            continue
        d = node.data
        if d == "extends_stmt":
            info.extends = "".join(_tok(c) for c in node.children if not _is_tree(c))
            if not info.extends and node.children:
                info.extends = _tok(node.children[0].children[0]) if _is_tree(node.children[0]) else ""
        elif d == "classname_stmt":
            info.global_name = _tok(node.children[0])
            info.name = info.global_name
            for ch in node.children[1:]:
                if _is_tree(ch) and ch.data == "extends_stmt":
                    info.extends = _tok(ch.children[0])
        elif d in ("class_var_stmt", "static_class_var_stmt"):
            inner = node.children[0]
            if d == "static_class_var_stmt" and _is_tree(inner) and inner.data == "class_var_stmt":
                inner = inner.children[0]
            name = _tok(inner.children[0])
            vtype = ""
            if inner.data.startswith("class_var_typed"):
                vtype = _tok(inner.children[1])
            elif inner.data == "class_var_inf" and len(inner.children) > 1:
                vtype = _infer_literal_type(inner.children[1])
            info.vars[name] = vtype
        elif d == "const_stmt":
            inner = node.children[0]
            name = _tok(inner.children[0])
            ctype = ""
            if inner.data == "const_typed_assigned" or inner.data == "const_typed_assgnd":
                ctype = _tok(inner.children[1])
            elif len(inner.children) > 1:
                ctype = _infer_literal_type(inner.children[-1])
            info.consts[name] = ctype
        elif d == "enum_stmt":
            inner = node.children[0]
            if inner.data == "enum_named":
                ename = _tok(inner.children[0])
                values = []
                for el in inner.children[1].children:
                    values.append(_tok(el.children[0]) if _is_tree(el) and el.children else _tok(el))
                info.enums[ename] = values
            else:
                for el in inner.children[0].children if _is_tree(inner.children[0]) else []:
                    vname = _tok(el.children[0]) if _is_tree(el) and el.children else _tok(el)
                    info.consts[vname] = "int"
        elif d == "signal_stmt":
            info.signals.add(_tok(node.children[0]))
        elif d == "static_func_def":
            fd = node.children[0]
            f = _func_info(fd.children[0], _line(fd), True)
            info.funcs[f.name] = f
        elif d == "func_def":
            f = _func_info(node.children[0], _line(node), False)
            info.funcs[f.name] = f
        elif d == "class_def":
            cname = _tok(node.children[0])
            sub = ClassInfo(cname, path, "RefCounted", outer=info)
            rest = node.children[1:]
            if rest and _is_tree(rest[0]) and rest[0].data == "extends_stmt":
                sub.extends = _tok(rest[0].children[0])
                rest = rest[1:]
            elif rest and not _is_tree(rest[0]):
                sub.extends = _tok(rest[0])
                rest = rest[1:]
            collect_class(project, rest, sub, path)
            info.inner[cname] = sub
    del pending_static


# ---------------------------------------------------------------------------
# Pass 2: check bodies
# ---------------------------------------------------------------------------

class Checker:
    def __init__(self, project: Project, info: ClassInfo, path: str) -> None:
        self.p = project
        self.info = info
        self.path = path
        self.r = project.report

    # -- types ---------------------------------------------------------------
    def type_of_name(self, name: str, scope: dict) -> str:
        if name in scope:
            return scope[name] or ""
        if name == "self":
            return "self"
        t = self.p.find_member_type(self.info, name)
        if t:
            return t
        c = self.info.outer
        while c is not None:
            t = self.p.find_member_type(c, name)
            if t and (t.startswith("enum:") or t.startswith("class:")):
                return t
            c = c.outer
        if name in self.p.autoloads:
            return "autoload:" + name
        if name in self.p.idx["singletons"]:
            return "singleton:" + name
        if name in self.p.classes_engine or name in BUILTIN_TYPES:
            return "classref:" + name
        if self.p.resolve_class(name, self.info) is not None:
            return "projclass:" + name
        return ""

    def class_for_type(self, t: str):
        # Returns ("engine", name) / ("project", ClassInfo) / (None, None).
        if not t or t in ("Variant", "enum") or t.startswith("enum:"):
            return (None, None)
        if t == "self":
            return ("project", self.info)
        if t.startswith("autoload:"):
            path = self.p.autoloads[t[9:]]
            info = self.p.scripts.get(path)
            return ("project", info) if info else (None, None)
        if t.startswith("singleton:"):
            return ("engine", t[10:])
        if t.startswith("script:"):
            info = self.p.scripts.get(t[7:])
            return ("project", info) if info else (None, None)
        if t.startswith("class:"):
            info = self.p.resolve_class(t[6:], self.info)
            return ("project", info) if info else (None, None)
        base = _type_name(t)
        if base in self.p.classes_engine:
            return ("engine", base)
        info = self.p.resolve_class(base, self.info)
        if info is not None:
            return ("project", info)
        return (None, None)

    def expr_type(self, node, scope: dict) -> str:
        while _is_tree(node) and node.data in ("expr", "par_expr") and len(node.children) == 1:
            node = node.children[0]
        if not _is_tree(node):
            text = _tok(node)
            if re.match(r"^[A-Za-z_]\w*$", text):
                return self.type_of_name(text, scope)
            return _infer_literal_type(node)
        lit = _infer_literal_type(node)
        if lit:
            return lit
        if node.data == "getattr" and len(node.children) >= 3:
            recv, names = split_chain(node)
            return self.chain_type(recv, names, scope)
        if node.data == "getattr_call":
            ga = node.children[0]
            if _is_tree(ga) and ga.data == "getattr" and len(ga.children) >= 3:
                recv, names = split_chain(ga)
                recv_t = self.chain_type(recv, names[:-1], scope) if len(names) > 1 else self.expr_type(recv, scope)
                return self.call_return_type(recv_t, names[-1])
        if node.data == "standalone_call" and node.children and not _is_tree(node.children[0]):
            callee = _tok(node.children[0])
            f = self.p.find_func(self.info, callee)
            if isinstance(f, FuncInfo):
                return f.ret
            if isinstance(f, list):
                return f[2]
            g = self.p.idx["global_funcs"].get(callee)
            if g:
                return g[2]
        return ""

    def member_type(self, recv_t: str, name: str) -> str:
        if recv_t.startswith("classref:"):
            cls = recv_t[9:]
            t = self.p.engine_member(cls, name)
            return t or ""
        if recv_t.startswith("projclass:"):
            info = self.p.resolve_class(recv_t[10:], self.info)
            if info is not None:
                if name in info.inner:
                    return "class:" + (info.global_name or info.name) + "." + name if info.global_name else ""
                return self.p.find_member_type(info, name) or ""
            return ""
        kind, cls = self.class_for_type(recv_t)
        if kind == "engine":
            return self.p.engine_member(cls, name) or ""
        if kind == "project":
            return self.p.find_member_type(cls, name) or ""
        return ""

    def chain_type(self, recv, names: list, scope: dict) -> str:
        t = self.expr_type(recv, scope)
        for n in names:
            if not t:
                return ""
            t = self.member_type(t, n)
        return t

    def call_return_type(self, recv_t: str, name: str) -> str:
        if recv_t.startswith("classref:"):
            cls = recv_t[9:]
            if name == "new":
                return cls
            m = self.p.engine_method(cls, name)
            return m[2] if m else ""
        if recv_t.startswith("projclass:"):
            if name == "new":
                return recv_t[10:]
            info = self.p.resolve_class(recv_t[10:], self.info)
            if info is not None:
                f = self.p.find_func(info, name)
                if isinstance(f, FuncInfo):
                    return f.ret
            return ""
        kind, cls = self.class_for_type(recv_t)
        if kind == "engine":
            m = self.p.engine_method(cls, name)
            return m[2] if m else ""
        if kind == "project" and cls is not None:
            f = self.p.find_func(cls, name)
            if isinstance(f, FuncInfo):
                return f.ret
            if isinstance(f, list):
                return f[2]
        return ""

    # -- checks --------------------------------------------------------------
    def check_arity(self, line: int, label: str, entry, nargs: int) -> None:
        if isinstance(entry, FuncInfo):
            lo, hi, vararg = entry.required, entry.total, False
        else:
            lo, hi, vararg = entry[0], entry[1], entry[4]
        if nargs < lo or (nargs > hi and not vararg):
            want = f"{lo}" if lo == hi else f"{lo}-{hi}"
            if vararg:
                want = f"{lo}+"
            self.r.error(self.path, line, f"{label} takes {want} argument(s), got {nargs}")

    def check_type(self, raw: str, line: int) -> None:
        if not raw:
            return
        if not self.p.is_known_type(raw, self.info):
            self.r.error(self.path, line, f"unknown type '{raw}'")

    def check_call(self, node, scope: dict, line: int) -> None:
        ga = node.children[0]
        args = node.children[1:]
        nargs = len(args)
        if not (_is_tree(ga) and ga.data == "getattr" and len(ga.children) >= 3):
            return
        recv, names = split_chain(ga)
        name = names[-1]
        head_label = _tok(recv) if not _is_tree(recv) else "expression"
        if len(names) > 1:
            recv_t = self.chain_type(recv, names[:-1], scope)
            recv_label = head_label + "." + ".".join(names[:-1])
        else:
            recv_t = self.expr_type(recv, scope)
            recv_label = head_label
        if len(names) == 1 and not _is_tree(recv) and _tok(recv) == "super":
            proj, eng = self.p.base_of(self.info)
            entry = self.p.find_func(proj, name) if proj else self.p.engine_method(eng, name)
            if entry is None:
                self.r.error(self.path, line, f"super.{name}() not found in base class")
            else:
                self.check_arity(line, f"super.{name}()", entry, nargs)
            return
        if name in ("call", "callv", "call_deferred", "emit", "connect", "disconnect", "bind", "unbind", "is_connected", "get_object", "get_method", "rpc", "rpc_id", "is_null", "is_valid"):
            return
        if recv_t.startswith("classref:"):
            cls = recv_t[9:]
            if name == "new":
                return
            m = self.p.engine_method(cls, name)
            if m is None:
                self.r.error(self.path, line, f"{cls}.{name}() is not in the {cls} class reference")
            else:
                self.check_arity(line, f"{cls}.{name}()", m, nargs)
            return
        if recv_t.startswith("projclass:"):
            if name == "new":
                info = self.p.resolve_class(recv_t[10:], self.info)
                if info is not None:
                    init = self.p.find_func(info, "_init")
                    if isinstance(init, FuncInfo):
                        self.check_arity(line, f"{recv_t[10:]}.new()", init, nargs)
                return
            info = self.p.resolve_class(recv_t[10:], self.info)
            if info is not None:
                f = self.p.find_func(info, name)
                if f is None:
                    self.r.error(self.path, line, f"{recv_t[10:]}.{name}() is not declared")
                else:
                    self.check_arity(line, f"{recv_t[10:]}.{name}()", f, nargs)
            return
        if recv_t.startswith("class:") and name == "new":
            return
        kind, cls = self.class_for_type(recv_t)
        if kind == "engine":
            m = self.p.engine_method(cls, name)
            if m is None:
                prop = self.p.engine_member(cls, name)
                if prop == "Callable":
                    return
                self.r.error(self.path, line, f"'{recv_label}' is a {cls}; {cls}.{name}() is not in the class reference")
            else:
                self.check_arity(line, f"{cls}.{name}()", m, nargs)
            return
        if kind == "project" and cls is not None:
            f = self.p.find_func(cls, name)
            if f is None:
                mt = self.p.find_member_type(cls, name)
                if mt == "Callable":
                    return
                self.r.error(self.path, line, f"'{recv_label}' ({cls.global_name or cls.name}) has no method {name}()")
            else:
                self.check_arity(line, f"{cls.global_name or cls.name}.{name}()", f, nargs)
            return
        # Unknown receiver type: the name must exist somewhere.
        if name not in self.p.all_method_names and not self.p_any_project_func(name):
            self.r.error(self.path, line, f"method '{name}' exists neither in the engine nor in the project")

    def p_any_project_func(self, name: str) -> bool:
        for info in self.p.all_infos:
            if name in info.funcs or name in info.vars:
                return True
        return False

    def check_standalone(self, node, scope: dict, line: int) -> None:
        if not node.children or _is_tree(node.children[0]):
            return
        callee = _tok(node.children[0])
        nargs = len(node.children) - 1
        if callee in scope:
            return
        f = self.p.find_func(self.info, callee)
        if f is not None:
            self.check_arity(line, f"{callee}()", f, nargs)
            return
        c = self.info.outer
        while c is not None:
            f = self.p.find_func(c, callee)
            if isinstance(f, FuncInfo) and f.static:
                self.check_arity(line, f"{callee}()", f, nargs)
                return
            c = c.outer
        g = self.p.idx["global_funcs"].get(callee)
        if g is not None:
            self.check_arity(line, f"{callee}()", g, nargs)
            return
        if callee in BUILTIN_TYPES or callee in self.p.classes_engine:
            return
        if self.p.resolve_class(callee, self.info) is not None:
            return
        self.r.error(self.path, line, f"unknown function '{callee}()'")

    def check_getattr(self, node, scope: dict, line: int) -> None:
        if len(node.children) < 3:
            return
        recv, names = split_chain(node)
        self.check_chain(recv, names, scope, line)

    def check_chain(self, recv, names: list, scope: dict, line: int) -> None:
        if not names:
            return
        if not _is_tree(recv):
            self.check_getattr_names(_tok(recv), names[0], scope, line)
            label = _tok(recv)
        else:
            label = "expression"
            t0 = self.expr_type(recv, scope)
            self.check_member_on_type(t0, names[0], label, line)
        t = self.member_type(self.expr_type(recv, scope), names[0])
        label = label + "." + names[0]
        for n in names[1:]:
            if not t:
                return
            self.check_member_on_type(t, n, label, line)
            t = self.member_type(t, n)
            label = label + "." + n

    def check_member_on_type(self, t: str, name: str, label: str, line: int) -> None:
        if not t or ":" in t or t in ("Dictionary", "Object", "Variant", "self"):
            return
        if _type_name(t) == "Dictionary":
            return
        kind, cls = self.class_for_type(t)
        if kind == "engine":
            if self.p.engine_member(cls, name) is None and self.p.engine_method(cls, name) is None:
                self.r.error(self.path, line, f"'{label}' is a {cls}; {cls}.{name} is not in the class reference")
        elif kind == "project" and cls is not None:
            if self.p.find_member_type(cls, name) is None and self.p.find_func(cls, name) is None:
                self.r.error(self.path, line, f"'{label}' ({cls.global_name or cls.name}) has no member '{name}'")

    def check_getattr_names(self, recv_name: str, name: str, scope: dict, line: int) -> None:
        if recv_name in ("self", "super"):
            return
        t = self.type_of_name(recv_name, scope)
        if t.startswith("classref:"):
            cls = t[9:]
            if self.p.engine_member(cls, name) is None and self.p.engine_method(cls, name) is None:
                self.r.error(self.path, line, f"{cls}.{name} is not in the {cls} class reference")
        elif t.startswith("singleton:"):
            cls = t[10:]
            if self.p.engine_member(cls, name) is None and self.p.engine_method(cls, name) is None:
                self.r.error(self.path, line, f"{cls}.{name} is not in the {cls} class reference")
        elif t.startswith("enum:"):
            ename = t[5:]
            values = None
            c = self.info
            while c is not None and values is None:
                cur = c
                guard = 0
                while cur is not None and values is None and guard < 32:
                    guard += 1
                    values = cur.enums.get(ename)
                    cur, _ = self.p.base_of(cur)
                c = c.outer
            if values is not None and name not in values:
                self.r.error(self.path, line, f"enum {ename} has no value {name}")
        elif t.startswith("projclass:"):
            info = self.p.resolve_class(t[10:], self.info)
            if info is not None and name != "new":
                if self.p.find_member_type(info, name) is None:
                    self.r.error(self.path, line, f"{t[10:]}.{name} is not declared")
        elif t.startswith("autoload:"):
            info = self.p.scripts.get(self.p.autoloads[t[9:]])
            if info is not None and self.p.find_member_type(info, name) is None and self.p.find_func(info, name) is None:
                self.r.error(self.path, line, f"autoload {t[9:]} has no member '{name}'")
        elif t and ":" not in t:
            self.check_member_on_type(t, name, recv_name, line)

    def check_shadow(self, name: str, kind: str, line: int) -> None:
        # Godot's SHADOWED_VARIABLE / SHADOWED_VARIABLE_BASE_CLASS warnings:
        # a parameter or local named like a member of this class, a project
        # base class or the engine base class. They print in the editor on
        # every script reload, so they are errors here.
        if not name or name == "_" or name.startswith("_"):
            return
        cur = self.info
        guard = 0
        while cur is not None and guard < 32:
            guard += 1
            if name in cur.vars or name in cur.consts or name in cur.funcs or name in cur.signals:
                where = "the current class" if cur is self.info else f"the base class {cur.name}"
                self.r.error(self.path, line, f'the {kind} "{name}" shadows a member declared in {where}; rename it')
                return
            cur, _ = self.p.base_of(cur)
        root = self.p.engine_root_of(self.info)
        if self.p.engine_member(root, name) is not None:
            self.r.error(self.path, line, f'the {kind} "{name}" shadows a member of the engine base class {root}; rename it')

    def walk(self, node, scope: dict) -> None:
        if not _is_tree(node):
            return
        d = node.data
        line = _line(node)
        if d in ("func_def",):
            header = node.children[0]
            local = dict()
            self._params = set()
            for ch in header.children[1:]:
                if _is_tree(ch) and ch.data == "func_args":
                    for arg in ch.children:
                        if not _is_tree(arg):
                            continue
                        aname = _tok(arg.children[0])
                        self.check_shadow(aname, "parameter", line)
                        self._params.add(aname)
                        if arg.data in ("func_arg_typed", "func_arg_typed_default"):
                            atype = _tok(arg.children[1])
                            self.check_type(atype, line)
                            local[aname] = atype
                        else:
                            local[aname] = ""
                elif not _is_tree(ch):
                    self.check_type(_tok(ch), line)
            for ch in node.children[1:]:
                self.walk(ch, local)
            return
        if d == "lambda":
            local = dict(scope)
            header = node.children[0]
            for ch in header.children:
                if _is_tree(ch) and ch.data == "func_args":
                    for arg in ch.children:
                        if _is_tree(arg):
                            local[_tok(arg.children[0])] = _tok(arg.children[1]) if arg.data.startswith("func_arg_typed") else ""
            for ch in node.children[1:]:
                self.walk(ch, local)
            return
        if d == "class_def":
            cname = _tok(node.children[0])
            sub = self.info.inner.get(cname)
            if sub is not None:
                Checker(self.p, sub, self.path).walk_body(node.children[1:])
            return
        if d in ("docstr_stmt",):
            self.r.error(self.path, line, "bare string statement (used as a comment); Godot 4.8 rejects this. Use # comments")
            return
        if d == "expr_stmt":
            inner = node.children[0]
            while _is_tree(inner) and inner.data == "expr" and len(inner.children) == 1:
                inner = inner.children[0]
            if _is_tree(inner) and inner.data == "string":
                self.r.error(self.path, line, "bare string statement (used as a comment); Godot 4.8 rejects this. Use # comments")
                return
        if d in ("func_var_stmt",):
            inner = node.children[0]
            name = _tok(inner.children[0])
            self.check_shadow(name, "local variable", line)
            if name in getattr(self, "_params", set()):
                self.r.error(self.path, line, f'local variable "{name}" has the same name as a parameter of its function; Godot rejects this')
            if inner.data.startswith("func_var_typed"):
                vtype = _tok(inner.children[1])
                self.check_type(vtype, line)
                scope[name] = vtype
            else:
                scope[name] = self.expr_type(inner.children[1], scope) if len(inner.children) > 1 else ""
        if d in ("class_var_stmt", "static_class_var_stmt"):
            inner = node.children[0]
            if _is_tree(inner) and inner.data == "class_var_stmt":
                inner = inner.children[0]
            if _is_tree(inner) and inner.data.startswith("class_var_typed"):
                self.check_type(_tok(inner.children[1]), line)
        if d == "const_stmt":
            inner = node.children[0]
            if _is_tree(inner) and "typed" in inner.data:
                self.check_type(_tok(inner.children[1]), line)
        if d in ("for_stmt", "for_stmt_typed"):
            var = node.children[0]
            if not _is_tree(var):
                self.check_shadow(_tok(var), "loop variable", line)
                if d == "for_stmt_typed":
                    scope[_tok(var)] = _tok(node.children[1])
                else:
                    scope[_tok(var)] = ""
        if d == "annotation":
            first = node.children[0] if node.children else None
            aname = "@" + (_tok(first) if first is not None and not _is_tree(first) else "")
            if aname != "@" and aname not in self.p.idx["annotations"]:
                self.r.error(self.path, line, f"unknown annotation {aname}")
        if d == "actual_type_cast":
            self.check_type(_tok(node.children[-1]), line)
        if d == "type_test":
            last = node.children[-1]
            if not _is_tree(last):
                self.check_type(_tok(last), line)
        if d in ("enum_stmt", "signal_stmt"):
            return
        if d == "attr_pattern":
            parts = [_tok(c) for c in node.children if not _is_tree(c) and _tok(c) != "."]
            if len(parts) == 2:
                self.check_getattr_names(parts[0], parts[1], scope, line)
            return
        if d == "getattr_call":
            self.check_call(node, scope, line)
            ga = node.children[0]
            if _is_tree(ga) and ga.data == "getattr" and ga.children:
                recv, names = split_chain(ga)
                if len(names) > 1:
                    self.check_chain(recv, names[:-1], scope, line)
                self.walk(ga.children[0], scope)
            for ch in node.children[1:]:
                self.walk(ch, scope)
            return
        if d == "standalone_call":
            self.check_standalone(node, scope, line)
        elif d == "getattr":
            self.check_getattr(node, scope, line)
        elif d not in ("func_header",):
            self.check_bare_names(node, scope, line)
        for ch in node.children:
            self.walk(ch, scope)

    def check_bare_names(self, node, scope: dict, line: int) -> None:
        # ALL_CAPS identifiers used as values must be constants declared in
        # the project or the engine (catches misspelled KEY_/JOY_/... names).
        for ch in node.children:
            if _is_tree(ch):
                continue
            if getattr(ch, "type", "") != "NAME":
                continue
            name = _tok(ch)
            if not re.match(r"^[A-Z][A-Z0-9_]+$", name) or name in scope:
                continue
            if name in self.p.idx["global_consts"] or name in ("PI", "TAU", "INF", "NAN"):
                continue
            if self.p.find_member_type(self.info, name) is not None:
                continue
            c = self.info.outer
            found = False
            while c is not None and not found:
                found = self.p.find_member_type(c, name) is not None
                c = c.outer
            if found or name in self.p.global_classes or name in self.p.classes_engine:
                continue
            self.r.error(self.path, line, f"unknown constant '{name}'")

    def walk_body(self, nodes) -> None:
        for n in nodes:
            if _is_tree(n) and n.data == "extends_stmt":
                ext = _tok(n.children[0]) if n.children else ""
                if ext and not ext.startswith('"') and not self.p.is_known_type(ext, self.info.outer or self.info):
                    self.r.error(self.path, _line(n), f"extends unknown class '{ext}'")
                continue
            if _is_tree(n) and n.data == "static_func_def":
                self.walk(n.children[0], {})
                continue
            self.walk(n, {})


# ---------------------------------------------------------------------------
# Project files
# ---------------------------------------------------------------------------

def res_path(path: Path) -> str:
    return "res://" + path.relative_to(ROOT).as_posix()


def iter_files(suffixes: tuple) -> list[Path]:
    out = []
    for dirpath, dirnames, filenames in os.walk(ROOT):
        dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS]
        for fn in filenames:
            if fn.endswith(suffixes):
                out.append(Path(dirpath) / fn)
    return sorted(out)


def read_autoloads() -> dict:
    out = {}
    pg = ROOT / "project.godot"
    if not pg.exists():
        return out
    section = ""
    for raw in pg.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if line.startswith("[") and line.endswith("]"):
            section = line[1:-1]
            continue
        if section == "autoload" and "=" in line:
            k, v = line.split("=", 1)
            out[k.strip()] = v.strip().strip('"').lstrip("*")
    return out


def check_resources(report: Report) -> None:
    uid_seen: dict = {}
    for path in iter_files((".tscn", ".tres")):
        text = path.read_text(encoding="utf-8")
        rel = path.relative_to(ROOT).as_posix()
        for i, line in enumerate(text.splitlines(), 1):
            m = re.search(r'path="(res://[^"]+)"', line)
            if m:
                target = ROOT / m.group(1)[6:]
                if not target.exists():
                    report.error(rel, i, f"referenced file does not exist: {m.group(1)}")
            if i == 1:
                um = re.search(r'uid="(uid://[^"]+)"', line)
                if um:
                    if um.group(1) in uid_seen:
                        report.error(rel, i, f"duplicate uid {um.group(1)} (also in {uid_seen[um.group(1)]}); delete the uid header and let the editor assign one")
                    uid_seen[um.group(1)] = rel


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--build-index", metavar="GODOT_SOURCE_DIR")
    ap.add_argument("--quiet", action="store_true")
    args = ap.parse_args()

    if args.build_index:
        index = build_index(Path(args.build_index))
        with gzip.open(INDEX_PATH, "wt", encoding="utf-8") as fh:
            json.dump(index, fh, separators=(",", ":"), sort_keys=True)
        print(f"Wrote {INDEX_PATH.relative_to(ROOT)}: {len(index['classes'])} classes")
        return 0

    if not INDEX_PATH.exists():
        print("API index missing; build it with --build-index <godot-source>")
        return 2
    with gzip.open(INDEX_PATH, "rt", encoding="utf-8") as fh:
        index = json.load(fh)

    try:
        from gdtoolkit.parser import parser as gd_parser
    except ImportError:
        print("gdtoolkit is not installed: pip install \"gdtoolkit==4.*\"")
        return 2

    report = Report()
    project = Project(index, report)
    project.autoloads = read_autoloads()
    project.all_infos = []

    scripts = iter_files((".gd",))
    for path in scripts:
        rel = path.relative_to(ROOT).as_posix()
        code = path.read_text(encoding="utf-8")
        if not code.endswith("\n"):
            code += "\n"
        try:
            tree = gd_parser.parse(code, gather_metadata=True)
        except Exception as exc:
            msg = str(exc).splitlines()[0] if str(exc) else exc.__class__.__name__
            line = getattr(exc, "line", 0)
            report.error(rel, line, f"parse error: {msg}")
            continue
        project.trees[res_path(path)] = tree
        info = ClassInfo(path.stem, rel, "RefCounted")
        collect_class(project, tree.children, info, rel)
        project.scripts[res_path(path)] = info
        if info.global_name:
            if info.global_name in index["classes"] or info.global_name in index["singletons"]:
                report.error(rel, 1, f"class_name {info.global_name} collides with an engine class")
            if info.global_name in project.global_classes:
                other = project.global_classes[info.global_name].path
                report.error(rel, 1, f"class_name {info.global_name} is also declared in {other}")
            project.global_classes[info.global_name] = info

    def gather(info: ClassInfo) -> None:
        project.all_infos.append(info)
        for sub in info.inner.values():
            gather(sub)

    for info in project.scripts.values():
        gather(info)

    for info in project.all_infos:
        for fname, f in info.funcs.items():
            if fname in index["global_funcs"]:
                report.warn(info.path, f.line, f"method {fname}() shadows the global function of the same name")

    for name, res in project.autoloads.items():
        info = project.scripts.get(res)
        if info is None:
            report.error("project.godot", 1, f"autoload {name} points to missing script {res}")
        elif info.global_name:
            report.error(info.path, 1, f"autoload script must not declare class_name ({info.global_name})")

    for res, tree in project.trees.items():
        info = project.scripts[res]
        Checker(project, info, info.path).walk_body(tree.children)

    check_resources(report)

    for w in report.warnings:
        print(w)
    for e in report.errors:
        print(e)
    if not args.quiet or report.errors:
        print(f"static_check: {len(scripts)} scripts, {len(report.errors)} error(s), {len(report.warnings)} warning(s)")
    return 1 if report.errors else 0


if __name__ == "__main__":
    sys.exit(main())
