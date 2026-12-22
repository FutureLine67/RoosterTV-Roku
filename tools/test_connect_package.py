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
    def test_allowlist_is_receiver_only_and_has_no_full_sources(self):
        files = package_connect.connect_only_files()
        self.assertIn("source/main.brs", files)
        self.assertIn("components/connect/ConnectReceiver.brs", files)
        self.assertIn("components/connect/ConnectScene.xml", files)
        self.assertIn("components/connect/ConnectTask.xml", files)
        self.assertIn("locale/en.json", files)
        for forbidden in ("components/MainScene.brs", "components/MainScene.xml", "components/views/PlayerScreen.brs", "components/tasks/ServerTask.brs"):
            self.assertNotIn(forbidden, files)
        self.assertTrue(package_connect.check_connect_only(files, package_connect.manifest_with(read("manifest"), ["connect_product=connect"])))

    def test_connect_only_rejects_full_token_and_extra_file(self):
        files = package_connect.connect_only_files()
        manifest = package_connect.manifest_with(read("manifest"), ["connect_product=connect"])
        self.assertFalse(package_connect.check_connect_only(files + ["components/MainScene.brs"], manifest))
        bad_manifest = package_connect.manifest_with(read("manifest"), ["connect_product=connect", "connect_full_scene=MainScene"])
        self.assertFalse(package_connect.check_connect_only(files, bad_manifest))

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
                self.assertIn("connect_product=connect", manifest)
                self.assertNotIn("connect_full_scene", manifest)
                self.assertIn("components/connect/ConnectReceiver.brs", names)
                self.assertIn("components/Connect.brs", names)
                self.assertNotIn("components/MainScene.brs", names)
                self.assertNotIn("components/MainScene.xml", names)
                self.assertFalse(any(n.startswith("components/views/") for n in names))
                text = "\n".join(archive.read(n).decode("utf-8", "replace") for n in names if n.endswith(".brs") or n.endswith(".xml"))
                self.assertNotIn("MainScene", text)
                self.assertNotIn("Open full Rooster TV", text)
                self.assertLess(connect_zip.stat().st_size, 4 * 1024 * 1024)
            with zipfile.ZipFile(full_zip) as archive:
                names = set(archive.namelist())
                manifest = archive.read("manifest").decode("utf-8")
                self.assertIn("connect_product=full", manifest)
                self.assertIn("connect_full_scene=MainScene", manifest)
                self.assertIn("connect_full_label=Open full Rooster TV", manifest)
                self.assertIn("components/MainScene.brs", names)
                self.assertIn("components/views/PlayerScreen.xml", names)
                self.assertIn("components/connect/ConnectReceiver.brs", names)
            self.assertEqual(hashlib.sha256(connect_zip.read_bytes()).hexdigest(), records["products"][0]["sha256"])

    def test_store_products_are_separate_and_connect_only_keeps_no_full_code(self):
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
                    self.assertIn("components/connect/ConnectReceiver.brs", names)
                    if product == "connect":
                        self.assertNotIn("components/MainScene.brs", names)
                        self.assertNotIn("MainScene", manifest)
                    else:
                        self.assertIn("components/MainScene.brs", names)
                        self.assertIn("connect_full_scene=MainScene", manifest)
            self.assertTrue(package_store.strip_operations("function St_Addons() as object\n    return m.addons\nend function\n"))
            self.assertTrue(any(line.startswith("function St_Addons") for line in package_store.strip_operations("function St_Addons() as object\n    return m.addons\nend function\n").splitlines()))

    def test_receiver_contract_and_local_approval_guards(self):
        connect = read("components/Connect.brs")
        for endpoint in ["receivers/open", "receivers/heartbeat", "receivers/close", "challenges", "challenges/cancel", "inbox/wait", "inbox/ack", "decisions", "media/redeem", "media/refresh", "events", "sessions/end", "sessions/advance", "access/revoke"]:
            self.assertIn(endpoint, connect)
        receiver = read("components/connect/ConnectReceiver.brs")
        self.assertIn("waitMs: 20000", receiver)
        self.assertIn("Local TV remote only", read("components/connect/ConnectReceiver.xml"))
        # DecidePrompt is called only by local PromptKey/PromptPinKey paths, never remote commands.
        self.assertGreaterEqual(receiver.count("DecidePrompt("), 3)
        handle_start = receiver.index("function HandleCommand")
        handle_end = receiver.index("function CmdNavigation")
        self.assertNotIn("DecidePrompt", receiver[handle_start:handle_end])
        self.assertIn("PromptPinKey(prompt, key)", receiver)
        self.assertIn("Connect_VerifyLocalPin(profile, m.promptPin)", receiver)
        self.assertIn("PIN is not available on this TV build", receiver)
        self.assertIn("That PIN is not correct. Try again.", receiver)
        self.assertIn("The TV must decide this prompt locally.", receiver)
        self.assertIn("CmdOpenItem", receiver)
        self.assertIn("Connect_LocalExact", receiver)
        self.assertIn("NO_EXACT_MATCH", connect)
        for field in ["externalInput", "deepLink", "memWarning", "exitApp"]:
            self.assertIn(field, read("components/connect/ConnectScene.xml"))
        main = read("source/main.brs")
        for token in ["roInput", "roAppMemoryMonitor", "exitApp", "openFullRequested", "returnToConnect", "ConnectScene"]:
            self.assertIn(token, main)
        self.assertNotIn("MainScene", main)
        self.assertIn("returnToConnect", read("components/MainScene.xml"))
        self.assertIn("returnToConnect", read("components/MainSceneBase.xml"))

    def test_up_next_advance_and_local_confirmation_guards(self):
        receiver = read("components/connect/ConnectReceiver.brs")
        connect = read("components/Connect.brs")
        self.assertIn("nextOffered", receiver)
        self.assertIn("nextDismissed", receiver)
        self.assertIn("sub AdvanceNext(localConfirm as boolean)", receiver)
        self.assertIn("sessions/advance", connect)
        self.assertIn("nextRef: Str_Of(params.nextRef), successor: params.successor", connect)
        self.assertIn("localConsent: consent", connect)
        # Remote command handling can dismiss, but never advances or approves.
        handle_start = receiver.index("function HandleCommand")
        handle_end = receiver.index("function CmdNavigation")
        handle_block = receiver[handle_start:handle_end]
        self.assertNotIn("AdvanceNext(", handle_block)
        self.assertNotIn("DecidePrompt", handle_block)
        self.assertNotIn("CompleteLocalProfile", handle_block)
        # Guest and host-source sessions require a local OK; auto advance also needs profile autoplay.
        self.assertIn('Str_Of(m.active.ownerKind) <> "guest" and Str_Of(m.active.sourceMode) <> "host"', receiver)
        self.assertIn("Connect_NextAutoAllowed()", receiver)
        connect = read("components/Connect.brs")
        self.assertIn("function Connect_NextAutoAllowed() as boolean", connect)
        self.assertIn("function Connect_ActiveLocalProfile() as dynamic", connect)
        self.assertIn("autoplay: p.autoplay = true", connect)
        self.assertIn("if m.active.nextAuto", receiver)
        self.assertIn("AdvanceNext(true)", receiver)
        self.assertIn("AdvanceNext(false)", receiver)
        self.assertIn('if key = "select"\n            AdvanceNext(true)', receiver)
        self.assertIn("localConsent: localConfirm", receiver)
        self.assertIn("upNextPanel", read("components/connect/ConnectReceiver.xml"))
        # Local open failures must close the server session instead of leaving it opening.
        open_start = receiver.index("function CmdOpenItem")
        open_end = receiver.index("sub OpenMediaRequest")
        open_block = receiver[open_start:open_end]
        self.assertGreaterEqual(open_block.count('FinishActive("error", "ended"'), 2)
        # Prompt local-input rules remain: safe initial choice and key release before Select.
        self.assertIn("m.promptChoice = 0", receiver)
        self.assertIn("m.promptArmed = false", receiver)
        self.assertIn("Release the key, then press Select to answer.", receiver)

    def test_prompt_pin_and_autoplay_registry_fields(self):
        connect = read("components/Connect.brs")
        self.assertIn("function Connect_FindLocalProfile(profileId as dynamic) as dynamic", connect)
        self.assertIn("function Connect_LocalProfiles() as object", connect)
        receiver = read("components/connect/ConnectReceiver.brs")
        self.assertIn("PromptPinKey(prompt, key)", receiver)
        self.assertIn("Only decline is available.", receiver)
        self.assertIn("if m.active.nextDeadlineMs <= 0 then return", receiver)

    def test_local_profile_selection_and_pin_guards(self):
        receiver = read("components/connect/ConnectReceiver.brs")
        connect = read("components/Connect.brs")
        self.assertEqual(receiver.count('QueueSend("end", { reason: "profileSelected" }'), 1)
        self.assertIn("TrySelectProfile()", receiver)
        self.assertIn("CompleteLocalProfile(profile)", receiver)
        self.assertIn("Connect_LocalProfiles()", connect)
        self.assertIn("function Connect_HasLocalPin(profile as object)", connect)
        self.assertIn("Connect_HasLocalPin(p)", receiver)
        self.assertIn("Connect_VerifyLocalPin(profile, pin)", receiver)
        self.assertIn("function Connect_VerifyLocalPin(profile as object, pin as string)", connect)
        self.assertIn('if profile.pinEnabled', receiver)
        self.assertIn("Its PIN is not available here", receiver)
        self.assertIn('if Connect_AccountToken() = "" then acts.Push({ id: "signin", label: "Sign in" })', receiver)
        self.assertIn("Connect_VerifyLocalPin", connect)
        self.assertNotIn("print", connect)

    def test_exact_mapping_validation_is_typed_and_strict(self):
        connect = read("components/Connect.brs")
        self.assertIn("Connect_ValidExactTable", connect)
        self.assertIn("Connect_ValidateExactMapping", connect)
        self.assertIn("Connect_ValidContentKey", connect)
        self.assertIn('Connect_RegRead("exactMappings")', connect)
        self.assertIn('Connect_RegRead("exactIndex")', connect)
        for token in ["Connect_ValidExactUrl", "Connect_ValidExactContentType", "programRef", "startUtcMs", "endUtcMs"]:
            self.assertIn(token, connect)
        local = connect[connect.index("function Connect_LocalExact"):connect.index("' ---- Local account/profile selection helpers")]
        self.assertIn("Connect_ValidExactTable(raw, Connect_NowMs())", local)
        self.assertNotIn("table = raw", local)
        # Packaging allowlist remains independent of the full app.
        files = package_connect.connect_only_files()
        self.assertIn("components/connect/ConnectReceiver.brs", files)
        self.assertNotIn("components/MainScene.brs", files)

    def test_member_local_events_include_profile_index(self):
        connect = read("components/Connect.brs")
        receiver = read("components/connect/ConnectReceiver.brs")
        self.assertIn("function Connect_ParseProfileIndex(raw as dynamic) as integer", connect)
        self.assertIn("function Connect_LocalProfileEventId() as dynamic", connect)
        self.assertIn("profileIndex: profileIndex", connect)
        self.assertIn("params.profileId = ToInt(m.active.profileId, 0)", receiver)
        self.assertIn('Str_Of(m.active.ownerKind) = "member" and (Str_Of(m.active.sourceMode) = "tv" or Str_Of(m.active.sourceMode) = "local")', receiver)
        self.assertIn("Connect_LocalProfileEventId()", receiver)
        send_start = receiver.index("sub SendEvent")
        send_end = receiver.index("sub ClearPlayer")
        send_block = receiver[send_start:send_end]
        self.assertIn("params.profileId", send_block)
        self.assertNotIn('ownerKind) = "guest"', send_block)
        advance_start = receiver.index("sub HandleAdvanceResult")
        advance_end = receiver.index("sub RenderUpNext")
        self.assertIn("profileId: profileId", receiver[advance_start:advance_end])

    def test_connect_files_have_balanced_routines_and_valid_xml(self):
        import re
        import xml.etree.ElementTree as ET
        for rel in ["components/Connect.brs", "components/connect/ConnectReceiver.brs", "components/connect/ConnectTask.brs", "components/connect/ConnectScene.brs", "source/main.brs"]:
            text = read(rel)
            self.assertEqual(len(re.findall(r"(?m)^\s*sub\s+\w+", text)), len(re.findall(r"(?m)^\s*end sub\b", text)), rel)
            self.assertEqual(len(re.findall(r"(?m)^\s*function\s+\w+", text)), len(re.findall(r"(?m)^\s*end function\b", text)), rel)
            for line in text.splitlines():
                stripped = line.strip()
                if not stripped or stripped.startswith("'"):
                    continue
                self.assertNotIn("http://", stripped.lower(), rel + ": insecure URL")
        for rel in ["components/connect/ConnectReceiver.xml", "components/connect/ConnectScene.xml", "components/connect/ConnectTask.xml", "components/MainScene.xml", "components/MainSceneBase.xml"]:
            ET.parse(str(ROOT / rel))

    def test_existing_full_packager_check_still_passes(self):
        run = subprocess.run([sys.executable, str(TOOLS / "package.py"), "--check"], cwd=str(ROOT), capture_output=True, text=True)
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
