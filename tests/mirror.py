#!/usr/bin/env python3
"""Runs CarPlay's mirror behind the wheel (view/mirror.c, view/display.c, view/convert.c) on an emulated Cortex-A15, with a display chip of plain memory.

  python tests/mirror.py [folder for the pictures]      needs: pip install ziglang pillow "unicorn>=2"

It shows that the picture, the choices and the way back to the car's own map are right. It does not show what a car does."""
import os
import struct
import sys

from PIL import Image, ImageDraw
from unicorn import UC_ARCH_ARM, UC_HOOK_BLOCK, UC_HOOK_CODE, UC_MODE_ARM, Uc
from unicorn.arm_const import *

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(HERE, "ihu"))
import toolchain  # noqa: E402

OUT = os.path.join(HERE, "build", "tests")
SHOTS = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else OUT
R = [UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3]
HEAP, STACK, STUBS, END, PICTURE, DU = 0x20000000, 0x60000000, 0x70000000, 0x7000FFF0, 0x50000000, 0xFEB00000
BACK = (10, 20, 30)


def build():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(SHOTS, exist_ok=True)
    tc = toolchain.Ihu(os.path.join(HERE, "ihu", "openihu"), OUT)
    tc.imports("coredll", [os.path.join(tc.sdk, "spec", "coredll.spec"), os.path.join(HERE, "view", "coredll_more.spec")])
    flags, objs = tc.cflags + ["-Wall", "-Wextra", "-Wframe-larger-than=3900", "-I" + os.path.join(HERE, "ihu", "libc")], []
    for name, more in (("view/display.c", ["-DTEST"]), ("view/mirror.c", []), ("view/convert.c", ["-mfpu=neon"]), ("view/util.c", []), ("tests/mirror_unit.c", [])):
        obj, src = os.path.join(OUT, os.path.basename(name)[:-2] + ".o"), os.path.join(HERE, name)
        if more == ["-DTEST"]:                    # its Sleep lets the others work
            wrap = os.path.join(OUT, "display_wrap.c")
            open(wrap, "w").write('#include "%s/view/unit.h"\n#undef Sleep\n#define Sleep test_sleep\nvoid test_sleep(DWORD);\n#include "%s"\n' % (HERE, src))
            src = wrap
        toolchain.subprocess.check_call(tc.cc + flags + more + ["-c", "-o", obj, src])
        objs.append(obj)
    return tc.link("mirror.exe", objs, ["coredll"])


def picture():
    """like a map on CarPlay's upright screen: a card, a road, the car, the bar with the apps; each corner has a colour of its own"""
    im = Image.new("RGB", (748, 856), (30, 42, 60))
    d = ImageDraw.Draw(im)
    for i in range(0, 900, 90):
        d.line((0, i, 748, i - 200), fill=(70, 84, 108), width=10)
    d.line((374, 760, 374, 420, 560, 240, 560, 0), fill=(70, 170, 255), width=26)
    d.polygon([(374, 560), (344, 630), (374, 612), (404, 630)], fill=(255, 255, 255))
    d.rounded_rectangle((20, 20, 330, 190), 20, fill=(0, 120, 80))
    d.text((40, 40), "350 m", fill="white", font_size=70)
    d.text((40, 125), "Stationsweg", fill="white", font_size=40)
    d.rectangle((0, 740, 748, 856), fill=(18, 18, 20))
    for i in range(5):
        d.rounded_rectangle((60 + i * 130, 758, 140 + i * 130, 838), 18, fill=(200 - 30 * i, 60 + 40 * i, 90))
    for at, c in (((0, 0), (255, 0, 0)), ((728, 0), (0, 255, 0)), ((0, 836), (0, 0, 255)), ((728, 836), (255, 255, 0))):
        d.rectangle((at[0], at[1], at[0] + 19, at[1] + 19), fill=c)
    return im


def nv12(im):
    w, h = im.size
    r, g, b = (list(c.getdata() if not hasattr(c, "get_flattened_data") else c.get_flattened_data()) for c in im.split())
    y = bytes(max(16, min(235, 16 + (66 * r[i] + 129 * g[i] + 25 * b[i] + 128 >> 8))) for i in range(w * h))
    uv = bytearray()
    for j in range(0, h, 2):
        for i in range(j * w, j * w + w, 2):
            uv += bytes((128 + (-38 * r[i] - 74 * g[i] + 112 * b[i] + 128 >> 8), 128 + (112 * r[i] - 94 * g[i] - 18 * b[i] + 128 >> 8)))
    return y + bytes(uv)


def main():
    exe = open(build(), "rb").read()
    uc = Uc(UC_ARCH_ARM, UC_MODE_ARM)
    uc.ctl_set_cpu_model(UC_CPU_ARM_CORTEX_A15)
    uc.reg_write(UC_ARM_REG_C1_C0_2, uc.reg_read(UC_ARM_REG_C1_C0_2) | 0xF << 20)
    uc.reg_write(UC_ARM_REG_FPEXC, 0x40000000)
    u32 = lambda a: struct.unpack("<I", uc.mem_read(a, 4))[0]
    put = lambda a, *v: uc.mem_write(a, struct.pack("<%dI" % len(v), *v))
    pe = struct.unpack_from("<I", exe, 0x3C)[0]
    entry, base, size, imports = (struct.unpack_from("<I", exe, pe + 24 + o)[0] for o in (16, 28, 56, 104))
    for at, n in ((base, (size + 0xFFF) & ~0xFFF), (HEAP, 0x4000000), (STACK, 0x400000), (STUBS, 0x10000), (PICTURE - 0x1000, 0x201000), (DU, 0x70000), (0xE6150000, 0x1000), (0x80100000, 0x1000000)):
        uc.mem_map(at, n)
    for i in range(struct.unpack_from("<H", exe, pe + 6)[0]):
        vs, va, rs, ro = struct.unpack_from("<4I", exe, pe + 24 + struct.unpack_from("<H", exe, pe + 20)[0] + 40 * i + 8)
        uc.mem_write(base + va, exe[ro:ro + min(rs, vs)])
    names, at = [], base + imports
    while u32(at + 12):
        k, ilt, iat = 0, base + (u32(at) or u32(at + 16)), base + u32(at + 16)
        while u32(ilt + 4 * k):
            stub = STUBS + 4 * len(names)
            names.append(bytes(uc.mem_read(base + u32(ilt + 4 * k) + 2, 96)).split(b"\0")[0].decode())
            uc.mem_write(stub, b"\x70\x47\x00\xbf")
            put(iat + 4 * k, stub | 1)
            k += 1
        at += 20
    # the display chip as an IHU 3.2 has it: the middle screen, and the driver display with the car's map on layer 2
    put(0xE61501C4, 1 << 22)
    put(DU + 0x40, 0, 768, 0, 1024); put(DU + 0x30040, 0, 1440, 0, 540)
    put(DU + 0x11020, 0x50001, 0x20)
    for n, w, h, a, b in ((1, 768, 1024, 0x80600000, 0x80600000), (2, 640, 480, 0x80200000, 0x80400000), (5, 768, 1024, 0x80900000, 0x80900000), (7, 768, 1024, 0x80C00000, 0)):
        r = DU + n * 0x100
        put(r + 4, w); put(r + 0x10, w, h); put(r + 0x20, a, b); put(r + 0x90, 1)
    cars = struct.pack("<I", 0xFF000000 | BACK[0] << 16 | BACK[1] << 8 | BACK[2]) * (640 * 480)
    uc.mem_write(0x80200000, cars); uc.mem_write(0x80400000, cars)
    im = picture()
    put(PICTURE - 16, 856)
    uc.mem_write(PICTURE, nv12(im))
    state = {"heap": HEAP, "ticks": 10000, "count": None, "ended": False}
    said, shots = [], {}

    def block(uc, address, size, _):
        if state["count"] is not None: state["count"] += size

    def called(uc, address, size, _):
        name = names[(address - STUBS) // 4]
        a, ret = [uc.reg_read(r) for r in R], 0
        if name == "LocalAlloc": ret = state["heap"]; state["heap"] += (a[1] + 15) & ~15
        elif name == "GetTickCount": ret = state["ticks"]
        elif name == "Sleep": state["ticks"] += a[0]
        elif name == "OutputDebugStringW":
            s = bytes(uc.mem_read(a[0], 400)).decode("utf-16-le", "replace").split("\0")[0]
            if s.startswith("shot"):
                shown = bytes(uc.mem_read(u32(DU + 0x220), 640 * 480 * 4))
                shots[s[5:]] = Image.frombytes("RGB", (640, 480), shown, "raw", "BGRX")
                shots[s[5:]].save(os.path.join(SHOTS, "mirror-%s.png" % s[5:]))
            elif s == "count": state["count"] = 0
            elif s == "counted": state["took"], state["count"] = state["count"], None
            elif s == "end": state["ended"] = True; uc.emu_stop()
            elif s != "time": said.append(s)
        uc.reg_write(R[0], ret)
    uc.hook_add(UC_HOOK_CODE, called, begin=STUBS, end=STUBS + 0xFFFF)
    uc.hook_add(UC_HOOK_BLOCK, block)
    uc.reg_write(R[2], STACK + 0x380000)
    uc.reg_write(UC_ARM_REG_SP, STACK + 0x300000)
    uc.reg_write(UC_ARM_REG_LR, END)
    uc.emu_start(base + entry, END)

    near = lambda p, q: all(abs(a - b) < 14 for a, b in zip(p, q))
    def expect(name, wide, step, top_rows, y0):
        """every dot that is far from an edge of the picture has the colour it has there"""
        bad = n = 0
        left, x0 = (640 - wide) // 2, (748 - wide * step) / 2
        for j in range(0, 384, 5):
            for i in range(0, 640, 5):
                got, x, y = shots[name].getpixel((i, 40 + j)), x0 + (i - left + .5) * step, y0 + (j - top_rows + .5) * step
                if i < left or i >= left + wide or not (0 <= y < 856): want = (0, 0, 0)
                else:
                    around = [im.getpixel((min(747, max(0, int(x + dx))), min(855, max(0, int(y + dy))))) for dx in (-4, 0, 4) for dy in (-4, 0, 4)]
                    if len(set(around)) > 1: continue
                    want = around[0]
                n += 1; bad += not near(got, want)
        said.append("%s the view '%s' is the right part of CarPlay's picture (%d dots looked at, %d wrong)" % ("FAIL" if bad or n < 2000 else "ok", name, n, bad))
    whole = 856 / 384
    expect("all", int(748 / whole) & ~15, whole, 0, 0)
    expect("upper", 448, 748 / 448, 0, 0)
    expect("lower", 448, 748 / 448, 0, 856 - 384 * 748 / 448)
    expect("close", 640, 748 / 640, 0, (856 - 384 * 748 / 640) / 2)
    outside = all(shots[n].getpixel((x, y)) == (0, 0, 0) for n in shots for x in range(0, 640, 9) for y in (0, 39, 424, 479))
    said.append(("ok" if outside else "FAIL") + " above and below the picture it is black")
    said.append(("ok" if state["ended"] else "FAIL") + " the test came to its end; at the end the layer is led to the car's %s" % ("map again" if u32(DU + 0x220) == 0x80200000 else "FAIL"))
    print("\n".join(said))
    print("one picture: about %.1f million instructions" % (state["took"] / 3 / 1e6))
    good = state["ended"] and not any("FAIL" in s for s in said)
    print("all good" if good else "FAILED")
    return 0 if good else 1


if __name__ == "__main__":
    sys.exit(main())
