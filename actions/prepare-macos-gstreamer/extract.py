#!/usr/bin/env python3
"""Extract the required universal macOS GStreamer SDK components on Linux."""
import argparse
import lzma
from pathlib import Path
import struct
import subprocess
import zlib
import xml.etree.ElementTree as ET

FRAMEWORK = "/Library/Frameworks/GStreamer.framework"
PREFIX = FRAMEWORK + "/Versions/1.0"


def read_exact(stream, size):
    data = stream.read(size)
    if len(data) != size:
        raise ValueError("Truncated PBZX payload")
    return data


def unpack_pbzx(stream, output, length=None):
    # Apple's flat packages use a stream of independently compressed CPIO blocks.
    end = stream.tell() + length if length is not None else None
    if read_exact(stream, 4) != b"pbzx":
        raise ValueError("Expected PBZX payload")
    block_size, = struct.unpack(">Q", read_exact(stream, 8))
    if not 0 < block_size <= 64 * 1024 * 1024:
        raise ValueError("Invalid PBZX block size")
    while end is None or stream.tell() < end:
        header = stream.read(16)
        if not header and end is None:
            break
        if len(header) != 16:
            raise ValueError("Truncated PBZX block header")
        raw_size, stored_size = struct.unpack(">QQ", header)
        if not 0 < raw_size <= block_size or not 0 < stored_size <= block_size:
            raise ValueError("Invalid PBZX block length")
        if end is not None and stream.tell() + stored_size > end:
            raise ValueError("PBZX block exceeds XAR member")
        data = read_exact(stream, stored_size)
        if stored_size != raw_size:
            data = lzma.decompress(data, format=lzma.FORMAT_XZ)
        if len(data) != raw_size:
            raise ValueError("Invalid PBZX decompressed size")
        output.write(data)


def xar_toc(stream):
    # Some libarchive versions concatenate duplicate XAR pathname fields from
    # these packages. Read the XAR table of contents directly instead.
    magic, size, version, compressed, uncompressed, _ = struct.unpack(
        ">4sHHQQI", read_exact(stream, 28))
    if magic != b"xar!" or version != 1 or size < 28 or compressed > 16 * 1024 * 1024:
        raise ValueError("Unsupported XAR header")
    stream.seek(size)
    toc = zlib.decompress(read_exact(stream, compressed))
    if len(toc) != uncompressed:
        raise ValueError("Invalid XAR table of contents")
    return ET.fromstring(toc).find("toc"), size + compressed


def xar_member(stream, toc, base, component, name, encoding):
    directory = next((item for item in toc.findall("file")
                      if item.findtext("name") == component), None)
    if directory is None:
        raise ValueError(f"Missing XAR component: {component}")
    member = next((item for item in directory.findall("file")
                   if item.findtext("name") == name), None)
    if member is None:
        raise ValueError(f"Missing XAR member: {component}/{name}")
    data = member.find("data")
    if data.find("encoding").attrib["style"] != encoding:
        raise ValueError(f"Unexpected XAR encoding: {component}/{name}")
    offset, length = int(data.findtext("offset")), int(data.findtext("length"))
    if offset < 0 or length <= 0:
        raise ValueError("Invalid XAR member range")
    stream.seek(base + offset)
    return length


def extract(package, framework, version, profile, devel=False):
    # Packages are checksum-verified by the caller. Never execute installer scripts.
    with package.open("rb") as stream:
        toc, base = xar_toc(stream)
        suffix = "-devel" if devel else ""
        core = ("base-system-1.0", "gstreamer-1.0-core")
        components = [f"{name}{suffix}-{version}-universal.pkg" for name in core]
        if profile == "full":
            # Include the optional plugins and their runtime dependencies for
            # application packagers. The consuming project selects what to ship.
            all_components = [item.findtext("name") for item in toc.findall("file")
                              if item.findtext("name", "").endswith(f"-{version}-universal.pkg")]
            components += [name for name in all_components if name not in components]
        framework_component = f"osx-framework-{version}-universal.pkg"
        # The framework metadata supplies its root symlinks and Resources.
        # It is part of the runtime installer, not the development installer.
        if not devel:
            components = [framework_component] + [name for name in components if name != framework_component]
        for component in components:
            length = xar_member(stream, toc, base, component, "PackageInfo", "application/x-gzip")
            info = ET.fromstring(zlib.decompress(read_exact(stream, length), wbits=47))
            location = info.attrib.get("install-location", "").rstrip("/")
            if location == PREFIX:
                destination = framework / "Versions/1.0"
            elif location == FRAMEWORK and component == framework_component:
                destination = framework
            else:
                raise ValueError(f"Unexpected SDK install location: {info.attrib}")
            destination.mkdir(parents=True, exist_ok=True)
            length = xar_member(stream, toc, base, component, "Payload", "application/octet-stream")
            # Only headers, dynamic libraries and pkg-config metadata are needed.
            # Skipping the large static libraries keeps the SDK footprint smaller.
            process = subprocess.Popen(
                ["bsdtar", "-xf", "-", "-C", str(destination), "--no-same-owner",
                 "--no-same-permissions", "--exclude", "*.a"],
                stdin=subprocess.PIPE,
            )
            try:
                with process.stdin as pipe:
                    unpack_pbzx(stream, pipe, length)
            finally:
                status = process.wait()
            if status:
                raise RuntimeError(f"CPIO extraction failed: {component}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("version")
    parser.add_argument("runtime", type=Path)
    parser.add_argument("devel", type=Path)
    parser.add_argument("framework", type=Path)
    parser.add_argument("--profile", choices=("core", "full"), default="core")
    args = parser.parse_args()
    args.framework.mkdir(parents=True, exist_ok=True)
    extract(args.runtime.resolve(), args.framework, args.version, args.profile)
    extract(args.devel.resolve(), args.framework, args.version, args.profile, devel=True)
    prefix = args.framework / "Versions/1.0"
    for pc in ("glib-2.0", "gobject-2.0", "gthread-2.0", "gstreamer-1.0",
               "gstreamer-app-1.0", "gstreamer-base-1.0", "gstreamer-audio-1.0",
               "gstreamer-video-1.0", "gstreamer-rtp-1.0"):
        if not (prefix / "lib/pkgconfig" / f"{pc}.pc").is_file():
            raise ValueError(f"Missing target SDK module: {pc}")


if __name__ == "__main__":
    main()
