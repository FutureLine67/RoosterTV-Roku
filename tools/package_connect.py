#!/usr/bin/env python3
"""Build Roku Connect release artifacts.

Products (built from the same checkout, different manifests):
    connect  -> dist/roostertv-roku-connect.zip
    full     -> dist/roostertv-roku-connect-full.zip (legacy artifact name)

Both products cold-launch ConnectScene and play Connect items in the full
native player. Both launch Connect; the full app requires a local, two-step
choice in the Connect device screen.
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

# Both artifact names have the same Connect-first behavior.
CONNECT_ONLY_MANIFEST = [
    "title=Rooster TV Connect",
    "subtitle=Connect a phone or remote to this Roku",
    "connect_product=full",
    "connect_player_scene=MainScene",
    "connect_player_fallback=MainSceneBase",
    "connect_full_scene=MainScene",
    "connect_full_fallback=MainSceneBase",
    "connect_full_label=Open full Rooster TV",
    "public_store=1",
]

FULL_MANIFEST = [line for line in CONNECT_ONLY_MANIFEST if not line.startswith("public_store=")] + ["public_store=0"]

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
    "components/MainScene.xml",
    "components/MainScene.brs",
    "components/views/PlayerScreen.xml",
    "components/Playback.brs",
]

REQUIRED_FULL = REQUIRED_CONNECT + [
    "components/MainSceneBase.xml",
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
    override_keys = {line.split("=", 1)[0] for line in extra_lines if "=" in line}
    body = newline.join(line for line in text.splitlines() if line.split("=", 1)[0].strip() not in override_keys) + newline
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
    # The Connect-only product ships the full app code so Connect playback can
    # use the full Nuvio player. The full app UI is hidden at runtime instead.
    return full_files()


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
    keys = manifest_keys(manifest_text)
    if keys.get("connect_product") != "full":
        ok = fail("Connect manifest must enable intentional full-app entry")
    if keys.get("public_store") != "1":
        ok = fail("restricted Connect manifest must limit add-on resources")
    if keys.get("connect_player_scene") != "MainScene":
        ok = fail("connect-only manifest connect_player_scene is not MainScene")
    if keys.get("connect_full_scene") != "MainScene" or keys.get("connect_full_label") != "Open full Rooster TV":
        ok = fail("Connect manifest is missing the intentional full-app entry")
    return check_refs_against(files, "connect-only") and ok


def check_full(files, manifest_text):
    ok = True
    for required in REQUIRED_FULL:
        if required not in files:
            ok = fail("combined package is missing " + required)
    keys = manifest_keys(manifest_text)
    if keys.get("connect_product") != "full":
        ok = fail("combined manifest connect_product is not full")
    if keys.get("public_store") != "0":
        ok = fail("unrestricted Connect manifest must allow all add-on resources")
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
    lan_modes = parser.add_mutually_exclusive_group()
    lan_modes.add_argument("--lan-only", action="store_true", help="build both editions with local Connect only")
    lan_modes.add_argument("--lan-only-full", action="store_true", help="build only the combined app with local Connect")
    args = parser.parse_args()

    base_manifest = read_manifest()
    connect_files = connect_only_files()
    full_app_files = full_files()
    full_lan_only = args.lan_only or args.lan_only_full
    connect_manifest_lines = CONNECT_ONLY_MANIFEST + (["connect_lan_only=true"] if args.lan_only else [])
    connect_manifest = manifest_with(base_manifest, connect_manifest_lines)
    full_manifest_lines = FULL_MANIFEST + (["connect_lan_only=true"] if full_lan_only else [])
    full_manifest = manifest_with(base_manifest, full_manifest_lines)
    ok = check_connect_only(connect_files, connect_manifest)
    ok = check_full(full_app_files, full_manifest) and ok

    connect_name = "roostertv-roku-connect-lan.zip" if args.lan_only else "roostertv-roku-connect.zip"
    full_name = "roostertv-roku-connect-full-lan.zip" if full_lan_only else "roostertv-roku-connect-full.zip"
    out_dir = os.path.abspath(args.out_dir)
    connect_path = os.path.join(out_dir, connect_name)
    full_path = os.path.join(out_dir, full_name)
    if not ok:
        print("Connect product check failed")
        return 1
    print("check ok: Connect-first %d files; legacy-named Connect-first %d files" % (len(connect_files), len(full_app_files)))
    if args.check:
        return 0

    write_zip(connect_path, connect_files, base_manifest, connect_manifest_lines)
    write_zip(full_path, full_app_files, base_manifest, full_manifest_lines)

    records = []
    for path, product in [(connect_path, "connect"), (full_path, "full")]:
        with zipfile.ZipFile(path, "r") as archive:
            bad = archive.testzip()
            if bad is not None:
                return 1 if fail(product + " has a corrupt entry: " + bad) else 1
            stored = set(archive.namelist())
            if product == "connect":
                if "components/MainScene.brs" not in stored or "components/views/PlayerScreen.xml" not in stored:
                    return 1 if fail("connect-only ZIP is missing the full player files") else 1
                keys = manifest_keys(archive.read("manifest").decode("utf-8"))
                if keys.get("connect_product") != "full" or keys.get("connect_player_scene") != "MainScene":
                    return 1 if fail("connect-only ZIP manifest is wrong") else 1
                if keys.get("connect_full_scene") != "MainScene":
                    return 1 if fail("Connect ZIP is missing the intentional full-app entry") else 1
                if (keys.get("connect_lan_only") == "true") != args.lan_only:
                    return 1 if fail("Connect ZIP has the wrong Connect mode") else 1
            else:
                if "components/MainScene.brs" not in stored or "components/views/PlayerScreen.xml" not in stored:
                    return 1 if fail("combined ZIP is missing full-app files") else 1
                keys = manifest_keys(archive.read("manifest").decode("utf-8"))
                if keys.get("connect_full_scene") != "MainScene":
                    return 1 if fail("combined ZIP manifest is wrong") else 1
                if (keys.get("connect_lan_only") == "true") != full_lan_only:
                    return 1 if fail("combined ZIP has the wrong Connect mode") else 1
        record = describe(path, product, keys)
        record.pop("texts", None)
        records.append(record)
        print("ok   %-36s %7.1f KB  %4d files  product=%s" % (record["file"], record["bytes"] / 1024.0, record["fileCount"], product))

    manifest_path = os.path.join(out_dir, "roostertv-roku-connect-builds.json")
    with open(manifest_path, "w", encoding="utf-8") as handle:
        json.dump({"schema": 1, "products": records}, handle, indent=2, sort_keys=True)
        handle.write("\n")
    print(manifest_path)
    return 0



if __name__ == "__main__":
    sys.exit(main())
