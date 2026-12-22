#!/usr/bin/env python3
"""Build the two isolated Roku Connect products.

Products (built from the same checkout into isolated allowlists):
    connect  -> dist/roostertv-roku-connect.zip       (receiver only)
    full     -> dist/roostertv-roku-connect-full.zip  (receiver + full app)

Both products cold-launch ConnectScene. The receiver-only package uses an
explicit allowlist and is rejected if it contains full-app files, the full
scene name, the full-app button label, or a missing static dependency.
"""

import argparse
import hashlib
import json
import os
import re
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_DIST = os.path.join(ROOT, "dist")
PKG_REF = re.compile(r"pkg:/([A-Za-z0-9_./+-]+)")

# Explicit allowlist for the Connect-only product. Nothing else may enter.
CONNECT_ONLY_ALLOWLIST = [
    "manifest",
    "LICENSE",
    "source/main.brs",
    "components/Connect.brs",
    "components/Http.brs",
    "components/I18n.brs",
    "components/Util.brs",
    "components/connect/ConnectScene.xml",
    "components/connect/ConnectScene.brs",
    "components/connect/ConnectReceiver.xml",
    "components/connect/ConnectReceiver.brs",
    "components/connect/ConnectTask.xml",
    "components/connect/ConnectTask.brs",
    "images/icon_hd.png",
    "images/icon_fhd.png",
    "images/splash_hd.jpg",
    "images/splash_fhd.jpg",
]

# Dynamic locale files loaded by source/main.brs.
CONNECT_ONLY_DIRS = ["locale"]

CONNECT_ONLY_FORBIDDEN_FILES = [
    "components/MainScene.xml",
    "components/MainScene.brs",
    "components/MainSceneBase.xml",
    "components/views/",
    "components/tasks/",
    "components/Rooster.brs",
    "components/Account.brs",
]

CONNECT_ONLY_FORBIDDEN_TEXT = [
    "MainScene",
    "Open full Rooster TV",
]

REQUIRED_CONNECT = [
    "manifest",
    "source/main.brs",
    "components/Connect.brs",
    "components/connect/ConnectScene.xml",
    "components/connect/ConnectScene.brs",
    "components/connect/ConnectReceiver.xml",
    "components/connect/ConnectReceiver.brs",
    "components/connect/ConnectTask.xml",
    "components/connect/ConnectTask.brs",
    "locale/en.json",
]

REQUIRED_FULL = REQUIRED_CONNECT + [
    "components/MainScene.xml",
    "components/MainScene.brs",
    "components/MainSceneBase.xml",
    "components/views/PlayerScreen.xml",
    "web/index.html",
]


def fail(msg):
    print("FAIL " + msg)
    return False


def read_text(rel):
    with open(os.path.join(ROOT, rel), "r", encoding="utf-8", errors="replace") as handle:
        return handle.read()


def read_manifest():
    return read_text("manifest")


def manifest_with(text, extra_lines):
    newline = "\r\n" if "\r\n" in text else "\n"
    body = text.rstrip("\r\n") + newline
    for line in extra_lines:
        body += line + newline
    return body


def manifest_keys(text):
    keys = {}
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        keys[key.strip()] = value.strip()
    return keys


def connect_only_files():
    files = []
    for rel in CONNECT_ONLY_ALLOWLIST:
        if not os.path.isfile(os.path.join(ROOT, rel)):
            fail("allowlisted file is missing: " + rel)
            continue
        files.append(rel)
    for directory in CONNECT_ONLY_DIRS:
        base = os.path.join(ROOT, directory)
        if not os.path.isdir(base):
            fail("allowlisted directory is missing: " + directory)
            continue
        for name in sorted(os.listdir(base)):
            full = os.path.join(base, name)
            if os.path.isfile(full):
                files.append((directory + "/" + name).replace(os.sep, "/"))
    return sorted(set(files))


def full_files():
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import package  # existing full-app packager
    return sorted(set(package.package_files()))


def check_refs_against(files, label):
    present = set(files)
    ok = True
    for rel in files:
        if not (rel.endswith(".brs") or rel.endswith(".xml") or rel == "manifest"):
            continue
        text = read_text(rel)
        for ref in PKG_REF.findall(text):
            target = ref.rstrip(".")
            if any(p == target or p.startswith(target) for p in present):
                continue
            ok = fail(label + ": pkg:/" + target + " used by " + rel + " is not in the package")
    return ok


def check_connect_only(files, manifest_text):
    ok = True
    for required in REQUIRED_CONNECT:
        if required not in files:
            ok = fail("connect-only package is missing " + required)
    for rel in files:
        if rel in CONNECT_ONLY_FORBIDDEN_FILES or any(rel.startswith(prefix) for prefix in CONNECT_ONLY_FORBIDDEN_FILES if prefix.endswith("/")):
            ok = fail("connect-only package contains forbidden full-app file " + rel)
    keys = manifest_keys(manifest_text)
    if keys.get("connect_product") != "connect":
        ok = fail("connect-only manifest connect_product is not connect")
    if "connect_full_scene" in keys or "connect_full_label" in keys:
        ok = fail("connect-only manifest contains full-product keys")
    for rel in files:
        if not (rel.endswith(".brs") or rel.endswith(".xml") or rel == "manifest"):
            continue
        text = read_text(rel)
        for token in CONNECT_ONLY_FORBIDDEN_TEXT:
            if token in text:
                ok = fail("connect-only package contains forbidden token " + repr(token) + " in " + rel)
    return check_refs_against(files, "connect-only") and ok


def check_full(files, manifest_text):
    ok = True
    for required in REQUIRED_FULL:
        if required not in files:
            ok = fail("combined package is missing " + required)
    keys = manifest_keys(manifest_text)
    if keys.get("connect_product") != "full":
        ok = fail("combined manifest connect_product is not full")
    if keys.get("connect_full_scene") != "MainScene":
        ok = fail("combined manifest connect_full_scene is not MainScene")
    if keys.get("connect_full_label") != "Open full Rooster TV":
        ok = fail("combined manifest connect_full_label is missing")
    return check_refs_against(files, "combined") and ok


def write_zip(path, files, manifest_text, extra_lines):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as archive:
        archive.writestr(
            zipfile.ZipInfo("manifest", date_time=(1980, 1, 1, 0, 0, 0)),
            manifest_with(manifest_text, extra_lines),
        )
        for rel in files:
            if rel == "manifest":
                continue
            archive.write(os.path.join(ROOT, rel), rel)


def describe(path, product, manifest):
    digest = hashlib.sha256()
    with open(path, "rb") as handle:
        for chunk in iter(lambda: handle.read(65536), b""):
            digest.update(chunk)
    with zipfile.ZipFile(path, "r") as archive:
        names = archive.namelist()
        texts = {}
        for name in names:
            if name.endswith(".brs") or name.endswith(".xml") or name == "manifest":
                texts[name] = archive.read(name).decode("utf-8", "replace")
    return {
        "product": product,
        "file": os.path.basename(path),
        "bytes": os.path.getsize(path),
        "sha256": digest.hexdigest(),
        "fileCount": len(names),
        "files": names,
        "manifest": manifest,
        "texts": texts,
    }


def main():
    parser = argparse.ArgumentParser(description="Build isolated Roku Connect products.")
    parser.add_argument("--check", action="store_true", help="validate allowlists and dependencies without writing ZIPs")
    parser.add_argument("--out-dir", default=DEFAULT_DIST, help="output directory (default dist/)")
    args = parser.parse_args()

    base_manifest = read_manifest()
    connect_files = connect_only_files()
    full_app_files = full_files()
    connect_manifest = manifest_with(base_manifest, ["connect_product=connect"])
    full_manifest = manifest_with(base_manifest, [
        "connect_product=full",
        "connect_full_scene=MainScene",
        "connect_full_fallback=MainSceneBase",
        "connect_full_label=Open full Rooster TV",
    ])
    ok = check_connect_only(connect_files, connect_manifest)
    ok = check_full(full_app_files, full_manifest) and ok

    connect_name = "roostertv-roku-connect.zip"
    full_name = "roostertv-roku-connect-full.zip"
    out_dir = os.path.abspath(args.out_dir)
    connect_path = os.path.join(out_dir, connect_name)
    full_path = os.path.join(out_dir, full_name)
    if not ok:
        print("Connect product check failed")
        return 1
    print("check ok: connect-only %d files; combined %d files" % (len(connect_files), len(full_app_files)))
    if args.check:
        return 0

    write_zip(connect_path, connect_files, base_manifest, ["connect_product=connect"])
    write_zip(full_path, full_app_files, base_manifest, [
        "connect_product=full",
        "connect_full_scene=MainScene",
        "connect_full_fallback=MainSceneBase",
        "connect_full_label=Open full Rooster TV",
    ])

    records = []
    for path, product in [(connect_path, "connect"), (full_path, "full")]:
        with zipfile.ZipFile(path, "r") as archive:
            bad = archive.testzip()
            if bad is not None:
                return 1 if fail(product + " has a corrupt entry: " + bad) else 1
            stored = set(archive.namelist())
            if product == "connect":
                if any(name in stored for name in ["components/MainScene.brs", "components/MainScene.xml"]):
                    return 1 if fail("connect-only ZIP contains full app files") else 1
                if any(name.startswith("components/views/") for name in stored):
                    return 1 if fail("connect-only ZIP contains full views") else 1
                text_blob = "\n".join(archive.read(n).decode("utf-8", "replace") for n in stored if n.endswith(".brs") or n.endswith(".xml"))
                if "MainScene" in text_blob or "Open full Rooster TV" in text_blob:
                    return 1 if fail("connect-only ZIP contains full-app token") else 1
                keys = manifest_keys(archive.read("manifest").decode("utf-8"))
                if keys.get("connect_product") != "connect" or "connect_full_scene" in keys:
                    return 1 if fail("connect-only ZIP manifest is wrong") else 1
            else:
                if "components/MainScene.brs" not in stored or "components/views/PlayerScreen.xml" not in stored:
                    return 1 if fail("combined ZIP is missing full-app files") else 1
                keys = manifest_keys(archive.read("manifest").decode("utf-8"))
                if keys.get("connect_full_scene") != "MainScene":
                    return 1 if fail("combined ZIP manifest is wrong") else 1
        record = describe(path, product, manifest_keys(open_manifest_for(product, base_manifest)))
        record.pop("texts", None)
        records.append(record)
        print("ok   %-36s %7.1f KB  %4d files  product=%s" % (record["file"], record["bytes"] / 1024.0, record["fileCount"], product))

    manifest_path = os.path.join(out_dir, "roostertv-roku-connect-builds.json")
    with open(manifest_path, "w", encoding="utf-8") as handle:
        json.dump({"schema": 1, "products": records}, handle, indent=2, sort_keys=True)
        handle.write("\n")
    print(manifest_path)
    return 0


def open_manifest_for(product, base_manifest):
    if product == "connect":
        return manifest_with(base_manifest, ["connect_product=connect"])
    return manifest_with(base_manifest, [
        "connect_product=full",
        "connect_full_scene=MainScene",
        "connect_full_fallback=MainSceneBase",
        "connect_full_label=Open full Rooster TV",
    ])


if __name__ == "__main__":
    sys.exit(main())
