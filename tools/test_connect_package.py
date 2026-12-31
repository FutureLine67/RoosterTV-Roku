#!/usr/bin/env python3
"""Checks for the isolated Roku Connect products and receiver source."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import zipfile

ROOT = Path(__file__).resolve().parents[1]
TOOLS = ROOT / "tools"
sys.path.insert(0, str(TOOLS))
import package_connect  # noqa: E402
import package_store  # noqa: E402


def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8", errors="replace")


class ConnectPackageTests(unittest.TestCase):
    def test_connect_only_ships_full_player_and_receiver(self):
        files = package_connect.connect_only_files()
        self.assertIn("source/main.brs", files)
        self.assertIn("components/connect/ConnectLanSession.brs", files)
        self.assertIn("components/connect/ConnectLanDiscovery.xml", files)
        self.assertIn("components/connect/ConnectLanRequest.xml", files)
        self.assertIn("locale/en.json", files)
        # Connect-only includes the full app code and player for Connect playback.
        for required in ("components/MainScene.brs", "components/MainScene.xml", "components/views/PlayerScreen.xml", "components/Playback.brs"):
            self.assertIn(required, files)
        manifest = package_connect.manifest_with(read("manifest"), package_connect.CONNECT_ONLY_MANIFEST)
        self.assertTrue(package_connect.check_connect_only(files, manifest))
        self.assertFalse(package_connect.check_connect_only([f for f in files if f != "components/Playback.brs"], manifest))

    def test_connect_requires_lan_only(self):
        files = package_connect.connect_only_files()
        bad = package_connect.manifest_with(read("manifest"), ["connect_lan_only=false"])
        self.assertFalse(package_connect.check_connect_only(files, bad))

    def test_build_writes_two_distinct_products_and_manifest(self):
        with tempfile.TemporaryDirectory() as tmp:
            run = subprocess.run([sys.executable, str(TOOLS / "package_connect.py"), "--out-dir", tmp], cwd=str(ROOT), capture_output=True, text=True)
            self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
            connect_zip = Path(tmp) / "roostertv-roku-connect.zip"
            full_zip = Path(tmp) / "roostertv-roku-connect-full.zip"
            records = json.loads((Path(tmp) / "roostertv-roku-connect-builds.json").read_text(encoding="utf-8"))
            self.assertEqual({p["product"] for p in records["products"]}, {"connect", "full"})
            self.assertNotEqual(records["products"][0]["sha256"], records["products"][1]["sha256"])
            with zipfile.ZipFile(connect_zip) as archive:
                names = set(archive.namelist())
                manifest = archive.read("manifest").decode("utf-8")
                self.assertIn("connect_product=full", manifest)
                self.assertIn("connect_lan_only=true", manifest)
                self.assertIn("public_store=1", manifest)
                self.assertIn("title=Rooster TV Connect", manifest)
                self.assertIn("subtitle=Connect a phone or remote to this Roku", manifest)
                self.assertEqual(sum(line.startswith("title=") for line in manifest.splitlines()), 1)
                self.assertIn("components/connect/ConnectLanSession.brs", names)
                self.assertNotIn("components/Connect.brs", names)
                self.assertIn("components/MainScene.brs", names)
                self.assertIn("components/MainScene.xml", names)
                self.assertIn("components/views/PlayerScreen.xml", names)
                self.assertIn("components/Playback.brs", names)
                self.assertLess(connect_zip.stat().st_size, 4 * 1024 * 1024)
            with zipfile.ZipFile(full_zip) as archive:
                names = set(archive.namelist())
                manifest = archive.read("manifest").decode("utf-8")
                self.assertIn("connect_product=full", manifest)
                self.assertIn("connect_lan_only=true", manifest)
                self.assertIn("public_store=0", manifest)
                self.assertIn("components/MainScene.brs", names)
                self.assertIn("components/views/PlayerScreen.xml", names)
                self.assertIn("components/connect/ConnectLanSession.brs", names)
            self.assertEqual(hashlib.sha256(connect_zip.read_bytes()).hexdigest(), records["products"][0]["sha256"])

    def test_store_products_ship_the_lan_receiver_and_ordinary_player(self):
        with tempfile.TemporaryDirectory() as tmp:
            run = subprocess.run([sys.executable, str(TOOLS / "package_connect.py"), "--out-dir", tmp], cwd=str(ROOT), capture_output=True, text=True)
            self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
            for product, name in [("connect", "roostertv-roku-connect.zip"), ("full", "roostertv-roku-connect-full.zip")]:
                source = Path(tmp) / name
                output = Path(tmp) / ("store-" + name)
                package_store.transform(source, output, False)
                with zipfile.ZipFile(output) as archive:
                    names = set(archive.namelist())
                    manifest = archive.read("manifest").decode("utf-8")
                    self.assertIn("public_store=1", manifest)
                    self.assertNotIn("web/index.html", names)
                    self.assertIn("components/connect/ConnectLanSession.brs", names)
                    if product == "connect":
                        self.assertIn("components/MainScene.brs", names)
                        self.assertIn("components/views/PlayerScreen.xml", names)
                    else:
                        self.assertIn("components/MainScene.brs", names)
            self.assertTrue(package_store.strip_operations("function St_Addons() as object\n    return m.addons\nend function\n"))
            self.assertTrue(any(line.startswith("function St_Addons") for line in package_store.strip_operations("function St_Addons() as object\n    return m.addons\nend function\n").splitlines()))

    def test_connect_files_have_balanced_routines_and_valid_xml(self):
        import re
        import xml.etree.ElementTree as ET
        for rel in ["components/connect/ConnectLanSession.brs", "components/connect/ConnectLanRequest.brs", "components/connect/ConnectLanDiscovery.brs", "source/main.brs"]:
            text = read(rel)
            self.assertEqual(len(re.findall(r"(?m)^\s*sub\s+\w+", text)), len(re.findall(r"(?m)^\s*end sub\b", text)), rel)
            self.assertEqual(len(re.findall(r"(?m)^\s*function\s+\w+", text)), len(re.findall(r"(?m)^\s*end function\b", text)), rel)
            for line in text.splitlines():
                stripped = line.strip()
                if not stripped or stripped.startswith("'"):
                    continue
                self.assertNotIn("http://", stripped.lower(), rel + ": insecure URL")
        for rel in ["components/connect/ConnectLanSession.xml", "components/connect/ConnectLanDiscovery.xml", "components/connect/ConnectLanRequest.xml", "components/MainScene.xml", "components/MainSceneBase.xml"]:
            ET.parse(str(ROOT / rel))

    def test_existing_full_packager_check_still_passes(self):
        run = subprocess.run([sys.executable, str(TOOLS / "package.py"), "--check"], cwd=str(ROOT), capture_output=True, text=True)
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)

if __name__ == "__main__":
    unittest.main(verbosity=2)
