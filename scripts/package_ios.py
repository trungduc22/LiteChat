#!/usr/bin/env python3
"""Mach-O verifier, PNG icon generator, and pure-Python iOS .deb/.ipa builder."""

from __future__ import annotations

import argparse
import io
import math
import os
import struct
import tarfile
import time
import zipfile
import zlib
from pathlib import Path


def _png_chunk(tag: bytes, data: bytes) -> bytes:
    crc = zlib.crc32(tag + data) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)


def make_icon_png(size: int) -> bytes:
    """Render a clean indigo/teal rounded-badge gradient icon using pure zlib."""
    raw = bytearray()
    cx = size * 0.5
    cy = size * 0.5
    for y in range(size):
        raw.append(0)  # filter type 0
        ny = (y - cy) / (size * 0.5)
        t = y / max(1, size - 1)
        for x in range(size):
            nx = (x - cx) / (size * 0.5)
            # Base gradient: deep indigo (#162044) -> electric blue (#2663F5)
            r = int(22 + (38 - 22) * t)
            g = int(32 + (99 - 32) * t)
            b = int(68 + (245 - 68) * t)

            # Minimalist speech bubble ring + 3 dots
            dist = math.hypot(nx * 1.05, ny * 1.15)
            if 0.36 <= dist <= 0.52 or (0.34 < nx < 0.52 and 0.32 < ny < 0.50 and nx + ny > 0.72):
                r, g, b = 255, 255, 255
            elif dist < 0.36:
                for dx in (-0.17, 0.0, 0.17):
                    if math.hypot(nx - dx, ny) < 0.065:
                        r, g, b = 76, 224, 179
            raw.extend((r, g, b, 255))

    ihdr = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw), level=9)
    return (
        b"\x89PNG\r\n\x1a\n"
        + _png_chunk(b"IHDR", ihdr)
        + _png_chunk(b"IDAT", idat)
        + _png_chunk(b"IEND", b"")
    )


def generate_icons(resources_dir: Path) -> None:
    specs = {
        "AppIcon29x29@2x.png": 58,
        "AppIcon29x29@3x.png": 87,
        "AppIcon40x40@2x.png": 80,
        "AppIcon40x40@3x.png": 120,
        "AppIcon60x60@2x.png": 120,
        "AppIcon60x60@3x.png": 180,
        "AppIcon76x76@2x.png": 152,
    }
    resources_dir.mkdir(parents=True, exist_ok=True)
    for name, px in specs.items():
        (resources_dir / name).write_bytes(make_icon_png(px))
        print(f"Generated {name} ({px}x{px})")


def inspect_macho(path: Path) -> dict:
    data = path.read_bytes()
    magic = struct.unpack_from("<I", data, 0)[0]
    if magic != 0xFEEDFACF:
        raise AssertionError(f"Expected 64-bit little-endian Mach-O, got {hex(magic)}")
    cputype, _, _, ncmds = struct.unpack_from("<IIII", data, 4)
    if cputype != 0x0100000C:
        raise AssertionError(f"Expected arm64 cputype 0x0100000C, got {hex(cputype)}")

    off = 32
    minos = None
    sdk = None
    link_fmt = None
    has_chained = False
    has_exports_trie = False
    signed = False

    def fmt_ver(v: int) -> str:
        return f"{v >> 16}.{(v >> 8) & 0xFF}.{v & 0xFF}"

    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<II", data, off)
        if cmd == 0x24:  # LC_VERSION_MIN_IPHONEOS
            v, s = struct.unpack_from("<II", data, off + 8)
            minos, sdk = fmt_ver(v), fmt_ver(s)
            link_fmt = "LC_VERSION_MIN_IPHONEOS"
        elif cmd == 0x32:  # LC_BUILD_VERSION
            _, m, s, _ = struct.unpack_from("<IIII", data, off + 8)
            minos, sdk = fmt_ver(m), fmt_ver(s)
            link_fmt = "LC_BUILD_VERSION"
        elif cmd == 0x1D:  # LC_CODE_SIGNATURE
            signed = True
        elif cmd == 0x80000034:  # LC_DYLD_CHAINED_FIXUPS
            has_chained = True
        elif cmd == 0x80000033:  # LC_DYLD_EXPORTS_TRIE
            has_exports_trie = True
        off += cmdsize

    return {
        "minos": minos,
        "sdk": sdk,
        "link_fmt": link_fmt,
        "has_chained": has_chained,
        "has_exports_trie": has_exports_trie,
        "signed": signed,
    }


def _ar_member(name: str, payload: bytes) -> bytes:
    header = (
        f"{name:<16}{int(time.time()):<12}0     0     100644  {len(payload):<10}`\n"
    ).encode("ascii")
    out = header + payload
    if len(out) % 2 == 1:
        out += b"\n"
    return out


def _build_tar_gz(files: list[tuple[str, bytes, int]], dirs: list[str]) -> bytes:
    buf = io.BytesIO()
    now = int(time.time())
    with tarfile.open(fileobj=buf, mode="w:gz") as tf:
        for d in dirs:
            ti = tarfile.TarInfo(d)
            ti.type = tarfile.DIRTYPE
            ti.mode = 0o755
            ti.mtime = now
            tf.addfile(ti)
        for arcname, payload, mode in files:
            ti = tarfile.TarInfo(arcname)
            ti.size = len(payload)
            ti.mode = mode
            ti.mtime = now
            tf.addfile(ti, io.BytesIO(payload))
    return buf.getvalue()


def build_deb(out_deb: Path, control_text: str, app_dir: Path, rootless: bool) -> None:
    prefix = "var/jb/Applications" if rootless else "Applications"
    arch = "iphoneos-arm64" if rootless else "iphoneos-arm"
    depends = "firmware (>= 15.0)" if rootless else "firmware (>= 10.0)"

    lines = []
    for line in control_text.splitlines():
        if line.startswith("Architecture:"):
            lines.append(f"Architecture: {arch}")
        elif line.startswith("Depends:"):
            lines.append(f"Depends: {depends}")
        else:
            lines.append(line)

    files: list[tuple[str, bytes, int]] = []
    dirs = [".", "./Applications", f"./{prefix}", f"./{prefix}/{app_dir.name}"]
    if rootless:
        dirs = [".", "./var", "./var/jb", "./var/jb/Applications", f"./{prefix}/{app_dir.name}"]

    total_kb = 0
    for item in sorted(app_dir.rglob("*")):
        rel = item.relative_to(app_dir).as_posix()
        arc = f"./{prefix}/{app_dir.name}/{rel}"
        if item.is_dir():
            dirs.append(arc)
        else:
            raw = item.read_bytes()
            total_kb += (len(raw) + 1023) // 1024
            mode = 0o755 if item.name == "LiteChat" else 0o644
            files.append((arc, raw, mode))

    lines.append(f"Installed-Size: {max(1, total_kb)}")
    final_control = ("\n".join(lines) + "\n").encode("utf-8")

    app_path = f"/{prefix}/{app_dir.name}"
    uicache = "/var/jb/usr/bin/uicache" if rootless else "uicache"
    postinst = (
        f"#!/bin/sh\n"
        f"export PATH=\"/var/jb/usr/bin:/usr/sbin:/usr/bin:/sbin:/bin:$PATH\"\n"
        f"chmod 0755 {app_path}/LiteChat 2>/dev/null || true\n"
        f"{uicache} -p {app_path} 2>/dev/null || uicache 2>/dev/null || true\n"
    ).encode("utf-8")

    control_tgz = _build_tar_gz([("./control", final_control, 0o644), ("./postinst", postinst, 0o755)], ["."])
    data_tgz = _build_tar_gz(files, dirs)

    deb_bytes = (
        b"!<arch>\n"
        + _ar_member("debian-binary", b"2.0\n")
        + _ar_member("control.tar.gz", control_tgz)
        + _ar_member("data.tar.gz", data_tgz)
    )
    out_deb.parent.mkdir(parents=True, exist_ok=True)
    out_deb.write_bytes(deb_bytes)
    print(f"Built {out_deb} ({len(deb_bytes)} bytes, arch={arch})")


def build_ipa(out_ipa: Path, app_dir: Path) -> None:
    out_ipa.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(out_ipa, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        for item in sorted(app_dir.rglob("*")):
            if item.is_dir():
                continue
            rel = item.relative_to(app_dir).as_posix()
            arc = f"Payload/{app_dir.name}/{rel}"
            zi = zipfile.ZipInfo(arc, date_time=(2026, 12, 9, 0, 0, 0))
            zi.compress_type = zipfile.ZIP_DEFLATED
            perm = 0o755 if item.name == "LiteChat" else 0o644
            zi.external_attr = ((0o100000 | perm) << 16)
            zf.writestr(zi, item.read_bytes())
    print(f"Built {out_ipa} ({out_ipa.stat().st_size} bytes)")


def main() -> None:
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)

    g = sub.add_parser("icons")
    g.add_argument("resources_dir", type=Path)

    v = sub.add_parser("verify")
    v.add_argument("binary", type=Path)

    p = sub.add_parser("package")
    p.add_argument("--app-dir", required=True, type=Path)
    p.add_argument("--control", required=True, type=Path)
    p.add_argument("--out-dir", required=True, type=Path)
    p.add_argument("--version", required=True)

    args = ap.parse_args()
    if args.cmd == "icons":
        generate_icons(args.resources_dir)
    elif args.cmd == "verify":
        meta = inspect_macho(args.binary)
        print("Mach-O:", meta)
        assert meta["minos"] == "10.0.0", f"Expected minos=10.0.0, got {meta['minos']}"
        assert not meta["has_chained"], "Unexpected LC_DYLD_CHAINED_FIXUPS for iOS 10 compatibility"
        assert not meta["has_exports_trie"], "Unexpected LC_DYLD_EXPORTS_TRIE for iOS 10 compatibility"
        assert meta["signed"], "Expected ad-hoc LC_CODE_SIGNATURE"
    elif args.cmd == "package":
        meta = inspect_macho(args.app_dir / "LiteChat")
        print("Verified Mach-O:", meta)
        assert meta["minos"] == "10.0.0", f"Expected minos=10.0.0, got {meta['minos']}"
        assert not meta["has_chained"] and not meta["has_exports_trie"]
        assert meta["signed"]
        ctrl = args.control.read_text(encoding="utf-8")
        build_deb(args.out_dir / f"LiteChat-{args.version}-iOS10-14-rootful.deb", ctrl, args.app_dir, rootless=False)
        build_deb(args.out_dir / f"LiteChat-{args.version}-iOS15-18-rootless.deb", ctrl, args.app_dir, rootless=True)
        build_ipa(args.out_dir / f"LiteChat-{args.version}-iOS10-18.ipa", args.app_dir)


if __name__ == "__main__":
    main()
