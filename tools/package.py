#!/usr/bin/env python3
"""Build the Roku sideload ZIPs for every edition and check the package.

Usage:
    python tools/package.py            # build all editions into dist/
    python tools/package.py --check    # check only, write no ZIP

Editions:
    roostertv-roku.zip            base channel
    roostertv-roku-iptv.zip       + edition=iptv
    roostertv-roku-iptv-lite.zip  + edition=iptv and lite=1

The repository manifest stays untouched. The edition lines are added to the
manifest copy inside each ZIP, the same way the README describes a manual
build.
"""

import argparse
import os
import re
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DIST = os.path.join(ROOT, "dist")

# Top level entries that go into the channel package. `web` holds the phone
# setup pages that ServerTask.brs opens from pkg:/web, and LICENSE is required
# by the GPL, so both must ship.
PACKAGE_ENTRIES = [
    "manifest",
    "source",
    "components",
    "images",
    "locale",
    "web",
    "assets",
    "LICENSE",
]

EDITIONS = [
    ("roostertv-roku.zip", []),
    ("roostertv-roku-iptv.zip", ["edition=iptv"]),
    ("roostertv-roku-iptv-lite.zip", ["edition=iptv", "lite=1"]),
]

REQUIRED_MANIFEST_KEYS = ["title", "major_version", "minor_version", "build_version"]

# pkg:/ references in BrightScript and SceneGraph XML.
PKG_REF = re.compile(r"pkg:/([A-Za-z0-9_./+-]+)")


def fail(msg):
    print("FAIL " + msg)
    return False


def read_manifest():
    path = os.path.join(ROOT, "manifest")
    with open(path, "r", encoding="utf-8") as handle:
        return handle.read()


def manifest_with(text, extra_lines):
    if not extra_lines:
        return text
    newline = "\r\n" if "\r\n" in text else "\n"
    body = text.rstrip("\r\n") + newline
    for line in extra_lines:
        body += line + newline
    return body


def package_files():
    """Return the list of relative file paths that make up the channel."""
    files = []
    for entry in PACKAGE_ENTRIES:
        path = os.path.join(ROOT, entry)
        if os.path.isfile(path):
            files.append(entry)
            continue
        if not os.path.isdir(path):
            print("note: optional entry missing: " + entry)
            continue
        for folder, dirs, names in os.walk(path):
            dirs.sort()
            for name in sorted(names):
                full = os.path.join(folder, name)
                files.append(os.path.relpath(full, ROOT).replace(os.sep, "/"))
    return files


def check_manifest(text):
    ok = True
    keys = {}
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        keys[key.strip()] = value.strip()
    for key in REQUIRED_MANIFEST_KEYS:
        if not keys.get(key):
            ok = fail("manifest has no " + key)
    for key in ["mm_icon_focus_hd", "mm_icon_focus_fhd"]:
        ref = keys.get(key, "")
        if not ref.startswith("pkg:/"):
            ok = fail("manifest " + key + " is not a pkg:/ path")
            continue
        if not os.path.isfile(os.path.join(ROOT, ref[5:])):
            ok = fail("manifest " + key + " points at a missing file: " + ref)
    if keys.get("ui_resolutions", "").strip() not in ["hd", "fhd", "hd, fhd", "fhd, hd"]:
        ok = fail("manifest ui_resolutions is " + repr(keys.get("ui_resolutions", "")))
    return ok


def check_pkg_refs(files):
    """Every static pkg:/ reference must exist in the package."""
    ok = True
    present = set(files)
    missing = {}
    for rel in files:
        if not (rel.endswith(".brs") or rel.endswith(".xml") or rel == "manifest"):
            continue
        with open(os.path.join(ROOT, rel), "r", encoding="utf-8", errors="replace") as handle:
            text = handle.read()
        for ref in PKG_REF.findall(text):
            target = ref.rstrip(".")
            # Some paths are assembled at run time, for example
            # "pkg:/images/c/d" + size + ".png" or "pkg:/locale/" + lang,
            # so a reference is valid when it is a full path or a prefix of
            # a packaged path.
            if any(p == target or p.startswith(target) for p in present):
                continue
            missing.setdefault(target, rel)
    for target, source in sorted(missing.items()):
        ok = fail("pkg:/" + target + " used by " + source + " is not in the package")
    return ok


def build(name, extra_lines, files, manifest_text):
    os.makedirs(DIST, exist_ok=True)
    out = os.path.join(DIST, name)
    if os.path.exists(out):
        os.remove(out)
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as archive:
        archive.writestr(
            zipfile.ZipInfo("manifest", date_time=(1980, 1, 1, 0, 0, 0)),
            manifest_with(manifest_text, extra_lines),
        )
        for rel in files:
            if rel == "manifest":
                continue
            archive.write(os.path.join(ROOT, rel), rel)
    with zipfile.ZipFile(out, "r") as archive:
        bad = archive.testzip()
        if bad is not None:
            return fail(name + " has a corrupt entry: " + bad)
        stored = archive.namelist()
        if "manifest" not in stored:
            return fail(name + " has no manifest")
        if "source/main.brs" not in stored:
            return fail(name + " has no source/main.brs")
        if "web/index.html" not in stored:
            return fail(name + " has no phone setup page")
        edition = ""
        for line in archive.read("manifest").decode("utf-8").splitlines():
            if line.startswith("edition="):
                edition = line.split("=", 1)[1].strip()
        want = "iptv" if extra_lines else ""
        if edition != want:
            return fail(name + " edition is " + repr(edition) + ", expected " + repr(want))
    size = os.path.getsize(out) / 1024.0
    print("ok   %-32s %6.1f KB  %4d files  edition=%s"
          % (name, size, len(files) + 1, want or "base"))
    return True


def main():
    parser = argparse.ArgumentParser(description="Package the Roku channel.")
    parser.add_argument("--check", action="store_true", help="check only, write no ZIP")
    args = parser.parse_args()

    manifest_text = read_manifest()
    ok = check_manifest(manifest_text)
    files = package_files()
    if not files:
        ok = fail("nothing to package")
    ok = check_pkg_refs(files) and ok
    for required in ["source/main.brs", "components/MainScene.xml", "web/index.html"]:
        if required not in files:
            ok = fail("package is missing " + required)
    if not ok:
        print("package check failed")
        return 1

    print("check ok: %d files" % len(files))
    if args.check:
        return 0

    for name, extra in EDITIONS:
        if not build(name, extra, files, manifest_text):
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
