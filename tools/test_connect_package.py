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
    def test_direct_player_controls_keep_video_visible(self):
        receiver = read("components/connect/ConnectReceiver.brs")
        layout = read("components/connect/ConnectReceiver.xml")
        self.assertIn('id="playerScrim"', layout)
        self.assertIn('m.bg.visible = false', receiver)
        self.assertIn('if LCase(Str_Of(m.video.state)) = "playing" then m.focusLabel.text = "> Pause"', receiver)
        self.assertIn('m.video.control = "pause"', receiver)
        self.assertIn('m.active.positionMs = targetMs', receiver)

    def test_native_handoff_event_reaches_main_loop(self):
        main = read("source/main.brs")
        self.assertIn('scene.observeField("openFullRequested", port)', main)
        self.assertIn('scene.observeField("fullConnectPlayback", port)', main)
        self.assertIn('field = LCase(Main_Str(msg.getField()))', main)
        self.assertIn('field = "fullconnectplayback"', main)
        self.assertIn('msg = wait(250, port)', main)
        self.assertIn('if msg = invalid and mode = "connect" then pendingSwitch = scene.openFullRequested = true', main)
        self.assertIn('flag = pendingSwitch', main)
        self.assertIn('type(value) = "Boolean"', main)

    def test_connect_only_ships_full_player_and_receiver(self):
        files = package_connect.connect_only_files()
        self.assertIn("source/main.brs", files)
        self.assertIn("components/connect/ConnectReceiver.brs", files)
        self.assertIn("components/connect/ConnectScene.xml", files)
        self.assertIn("components/connect/ConnectTask.xml", files)
        self.assertIn("locale/en.json", files)
        # Connect-only includes the full app code and player for Connect playback.
        for required in ("components/MainScene.brs", "components/MainScene.xml", "components/views/PlayerScreen.xml", "components/Playback.brs"):
            self.assertIn(required, files)
        manifest = package_connect.manifest_with(read("manifest"), package_connect.CONNECT_ONLY_MANIFEST)
        self.assertTrue(package_connect.check_connect_only(files, manifest))
        self.assertFalse(package_connect.check_connect_only([f for f in files if f != "components/Playback.brs"], manifest))

    def test_connect_requires_intentional_full_app_entry(self):
        files = package_connect.connect_only_files()
        bad_manifest = package_connect.manifest_with(read("manifest"), ["connect_product=connect"])
        self.assertFalse(package_connect.check_connect_only(files, bad_manifest))
        bad_label = package_connect.manifest_with(read("manifest"), ["connect_full_label="])
        self.assertFalse(package_connect.check_connect_only(files, bad_label))
        no_player = package_connect.manifest_with(read("manifest"), ["connect_player_scene="])
        self.assertFalse(package_connect.check_connect_only(files, no_player))

    def test_lan_only_packages_keep_each_editions_addon_policy(self):
        with tempfile.TemporaryDirectory() as tmp:
            run = subprocess.run([sys.executable, str(TOOLS / "package_connect.py"), "--lan-only", "--out-dir", tmp],
                                 cwd=str(ROOT), capture_output=True, text=True)
            self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
            for name, public_store in (
                ("roostertv-roku-connect-lan.zip", "1"),
                ("roostertv-roku-connect-full-lan.zip", "0"),
            ):
                with zipfile.ZipFile(Path(tmp) / name) as archive:
                    manifest = package_connect.manifest_keys(archive.read("manifest").decode("utf-8"))
                    self.assertEqual(manifest["connect_lan_only"], "true")
                    self.assertEqual(manifest["public_store"], public_store)
                    self.assertEqual(manifest["connect_player_scene"], "MainScene")
                    self.assertIn("components/connect/ConnectLanSession.xml", archive.namelist())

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
                self.assertIn("public_store=1", manifest)
                self.assertIn("title=Rooster TV Connect", manifest)
                self.assertIn("subtitle=Connect a phone or remote to this Roku", manifest)
                self.assertEqual(sum(line.startswith("title=") for line in manifest.splitlines()), 1)
                self.assertIn("connect_player_scene=MainScene", manifest)
                self.assertIn("connect_full_scene=MainScene", manifest)
                self.assertIn("connect_full_label=Open full Rooster TV", manifest)
                self.assertIn("components/connect/ConnectReceiver.brs", names)
                self.assertIn("components/Connect.brs", names)
                self.assertIn("components/MainScene.brs", names)
                self.assertIn("components/MainScene.xml", names)
                self.assertIn("components/views/PlayerScreen.xml", names)
                self.assertIn("components/Playback.brs", names)
                self.assertLess(connect_zip.stat().st_size, 4 * 1024 * 1024)
            with zipfile.ZipFile(full_zip) as archive:
                names = set(archive.namelist())
                manifest = archive.read("manifest").decode("utf-8")
                self.assertIn("connect_product=full", manifest)
                self.assertIn("public_store=0", manifest)
                self.assertIn("connect_full_scene=MainScene", manifest)
                self.assertIn("connect_full_label=Open full Rooster TV", manifest)
                self.assertIn("components/MainScene.brs", names)
                self.assertIn("components/views/PlayerScreen.xml", names)
                self.assertIn("components/connect/ConnectReceiver.brs", names)
            self.assertEqual(hashlib.sha256(connect_zip.read_bytes()).hexdigest(), records["products"][0]["sha256"])

    def test_store_products_are_separate_and_connect_only_hides_full_app(self):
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
                        self.assertIn("components/MainScene.brs", names)
                        self.assertIn("components/views/PlayerScreen.xml", names)
                        self.assertIn("connect_full_scene=MainScene", manifest)
                        self.assertIn("connect_full_label=Open full Rooster TV", manifest)
                    else:
                        self.assertIn("components/MainScene.brs", names)
                        self.assertIn("connect_full_scene=MainScene", manifest)
            self.assertTrue(package_store.strip_operations("function St_Addons() as object\n    return m.addons\nend function\n"))
            self.assertTrue(any(line.startswith("function St_Addons") for line in package_store.strip_operations("function St_Addons() as object\n    return m.addons\nend function\n").splitlines()))

    def test_receiver_contract_and_local_approval_guards(self):
        addon = read("components/Addon.brs")
        self.assertIn('name = "catalog" or name = "meta" or name = "subtitles"', addon)
        self.assertIn('if not Addon_AllowedResource(resource) then return false', addon)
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
        self.assertIn('if not Connect_OnlyBuild() and m.connectReq = invalid then startServer()', read("components/MainScene.brs"))
        self.assertIn('id="brandMark" uri="pkg:/images/logo_mark.png"', read("components/connect/ConnectReceiver.xml"))
        self.assertIn('<Poster id="nowArtwork"', read("components/connect/ConnectReceiver.xml"))
        self.assertNotIn('<Image ', read("components/connect/ConnectReceiver.xml"))
        self.assertIn('id="startupError"', read("components/connect/ConnectScene.xml"))
        self.assertIn('m.top.setFocus(true)', read("components/connect/ConnectScene.brs"))
        self.assertIn('if mode = "connect" then scene.setFocus(true)', main)
        self.assertIn('id="actionList"', read("components/connect/ConnectReceiver.xml"))
        for index in range(5):
            self.assertIn(f'id="actionRow{index}"', read("components/connect/ConnectReceiver.xml"))
        self.assertIn('sub RenderActionButtons()', receiver)
        self.assertIn('m.actionRings[i].visible = selected', receiver)
        self.assertIn('m.actionBackgrounds[i].color = "0xFFD2A3FF"', receiver)
        self.assertIn('m.actionBackgrounds[i].color = "0xB35600FF"', receiver)
        self.assertIn('id="signInQr"', read("components/connect/ConnectReceiver.xml"))
        self.assertIn('m.signInQr.uri = Net_QrUri(loginUrl)', receiver)
        self.assertIn('https://roostertv.app/link', receiver)
        self.assertIn('id: "signinRefresh"', receiver)
        self.assertIn('m.handoffIndicator.visible = m.active <> invalid', receiver)
        self.assertNotIn('MoveFocus(action)', receiver)
        actions = receiver[receiver.index("sub RebuildActions()"):receiver.index("sub ActivateFocusedAction()")]
        idle = actions[actions.index('else if m.view = "idle"'):actions.index('else if m.view = "pairing"')]
        self.assertNotIn('id: "full"', idle)
        self.assertIn('id: "fullInfo"', actions)
        self.assertIn('m.view = "fullConfirm"', receiver)
        self.assertIn('m.focusIndex = 1', receiver)
        remote_navigation = receiver[receiver.index("function CmdNavigation"):receiver.index("function CmdOpenItem")]
        self.assertIn('if action = "select" and m.view = "fullConfirm"', remote_navigation)
        # Hosted Connect playback hides the full app UI behind the player.
        self.assertIn('id="connectCover"', read("components/MainScene.xml"))
        scene = read("components/MainScene.brs")
        self.assertIn('m.top.findNode("connectCover")', scene)
        self.assertIn("m.connectCover.visible = true", scene)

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
        self.assertIn('if Str_Of(m.active.sourceMode) <> "host"', receiver)
        self.assertNotIn('Str_Of(m.active.ownerKind) <> "guest" and', receiver)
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
        # The dismiss parameter must not shadow the SendEvent function.
        self.assertIn("sub DismissNext(reportEvent as boolean)", receiver)
        self.assertNotIn("sendEvent as boolean", receiver)
        dismiss_block = receiver[receiver.index("sub DismissNext("):receiver.index("sub HandleAdvanceResult")]
        self.assertIn("if reportEvent and wasOffered", dismiss_block)
        self.assertIn("SendEvent(m.active.generation, \"nextDismissed\"", dismiss_block)
        self.assertIn("upNextPanel", read("components/connect/ConnectReceiver.xml"))
        # Local open failures must close the server session instead of leaving it opening.
        open_start = receiver.index("function CmdOpenItem")
        open_end = receiver.index("sub OpenMediaRequest")
        open_block = receiver[open_start:open_end]
        self.assertGreaterEqual(open_block.count('FinishActive("error", "ended"'), 2)
        # Prompt local-input rules remain: safe initial choice and key release before Select.
        # The prompt choice index must be separate from the promptChoice Label node.
        self.assertIn('m.promptChoice = m.top.findNode("promptChoice")', receiver)
        self.assertIn("m.promptChoiceIndex = 0", receiver)
        self.assertNotIn("m.promptChoice = 0", receiver)
        self.assertIn("choices[m.promptChoiceIndex]", receiver)
        # Resume after pause must use control="resume"; control="play" starts a new stream.
        self.assertIn('m.video.control = "resume"', receiver)
        self.assertIn("ResumePlayback()", receiver)
        self.assertIn("m.promptArmed = false", receiver)
        self.assertIn("Release the key, then press Select to answer.", receiver)
        release_block = receiver[receiver.index("if m.prompts.Count() > 0\n        if press"):receiver.index('if m.view = "profile" and m.profilePinEntry')]
        self.assertIn("m.promptArmed = true", release_block)
        self.assertIn("Render()", release_block)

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
        # Connect-only keeps the receiver and the full player.
        files = package_connect.connect_only_files()
        self.assertIn("components/connect/ConnectReceiver.brs", files)
        self.assertIn("components/MainScene.brs", files)

    def test_member_local_events_include_profile_index(self):
        connect = read("components/Connect.brs")
        receiver = read("components/connect/ConnectReceiver.brs")
        self.assertIn("function Connect_ParseProfileIndex(raw as dynamic) as integer", connect)
        self.assertIn("function Connect_LocalProfileEventId() as dynamic", connect)
        self.assertIn("profileIndex: profileIndex", connect)
        self.assertIn("params.profileId = ToInt(m.active.profileId, 0)", receiver)
        self.assertIn('Str_Of(m.active.ownerKind) = "member" and (Str_Of(m.active.sourceMode) = "tv" or Str_Of(m.active.sourceMode) = "local")', receiver)
        self.assertIn("Connect_LocalProfileEventId()", receiver)
        self.assertIn('fields["profileId"] = ToInt(params.profileId, 0)', connect)
        send_start = receiver.index("sub SendEvent")
        send_end = receiver.index("sub ClearPlayer")
        send_block = receiver[send_start:send_end]
        self.assertIn("params.profileId", send_block)
        self.assertNotIn('ownerKind) = "guest"', send_block)
        advance_start = receiver.index("sub HandleAdvanceResult")
        advance_end = receiver.index("sub RenderUpNext")
        self.assertIn("profileId: profileId", receiver[advance_start:advance_end])

    def test_late_auth_failure_from_old_session_does_not_reopen(self):
        connect = read("components/Connect.brs")
        receiver = read("components/connect/ConnectReceiver.brs")
        # A receiver request records the session it used; a 401 forgets the stored
        # session only when that session is still the stored one.
        call = connect[connect.index("function Connect_ReceiverCall"):connect.index("function Connect_TaskEnvelope")]
        self.assertIn("r.sentSession = { receiverId: session.receiverId, generation: session.generation }", call)
        self.assertIn("Str_Of(current.generation) = Str_Of(session.generation)", call)
        self.assertIn("Str_Of(current.token) = Str_Of(session.token)", call)
        self.assertEqual(call.count("Connect_ForgetSession()"), 1)
        self.assertIn("function IsStaleSessionResult(result as object) as boolean", receiver)
        poll = receiver[receiver.index("sub onPollResult"):receiver.index("sub SchedulePollRetry")]
        self.assertEqual(poll.count("if IsStaleSessionResult(result) then return"), 2)
        self.assertEqual(poll.count("StartOpen()"), 2)
        heartbeat = receiver[receiver.index('if tag = "heartbeat"'):receiver.index('if tag = "end"')]
        self.assertEqual(heartbeat.count("if IsStaleSessionResult(result) then return"), 1)
        self.assertEqual(heartbeat.count("StartOpen()"), 1)
        # Only one open runs at a time, so a failure that arrives before the new
        # session is stored cannot queue a second open behind the first.
        self.assertIn("function OpenInFlight() as boolean", receiver)
        start_open = receiver[receiver.index("sub StartOpen()"):receiver.index("sub QueueSend")]
        self.assertIn("if OpenInFlight() then return", start_open)
        self.assertEqual(poll.count("if OpenInFlight() then return"), 2)
        self.assertEqual(heartbeat.count("if OpenInFlight() then return"), 1)
        # Sign-in opens with the account token even when guest mode was picked earlier.
        signin = receiver[receiver.index('if tag = "signInPoll"'):receiver.index('if tag = "event"')]
        self.assertIn("m.anonymousOnly = false", signin)

    def test_guest_code_reopens_missing_session_and_reports_failure(self):
        receiver = read("components/connect/ConnectReceiver.brs")
        request = receiver[receiver.index("sub RequestPairCode()"):receiver.index("sub CancelPairing")]
        self.assertIn("if m.session = invalid or Connect_Session() = invalid", request)
        self.assertIn("m.pendingPair = true", request)
        self.assertIn("StartOpen()", request)
        self.assertIn('QueueSend("issueChallenge", {}, "issueChallenge")', request)
        opened = receiver[receiver.index("sub HandleOpenResult"):receiver.index("' ---- Sign-in helpers")]
        self.assertIn("if m.pendingPair", opened)
        self.assertIn('QueueSend("issueChallenge", {}, "issueChallenge")', opened)
        self.assertIn("m.pendingPair = false", opened)
        challenge = receiver[receiver.index('if tag = "issueChallenge"'):receiver.index('if tag = "advance"')]
        self.assertIn('errorCode = "AUTH_REQUIRED" and m.pairReopenAttempts = 0', challenge)
        self.assertIn('m.statusLine = "Can\'t make a code"', challenge)
        self.assertIn('m.bodyText = Connect_Message(result)', challenge)

    def test_connect_requests_preserve_case_sensitive_json_fields(self):
        connect = read("components/Connect.brs")
        self.assertIn("Connect_CanonicalBody(body), timeoutMs", connect)
        canonical = connect[connect.index("function Connect_CanonicalBody"):connect.index("function Connect_Mutate")]
        for field in ["requestId", "receiverId", "installationId", "installationSecret", "buildId", "exactLookupKinds", "streamInfoFields", "waitMs", "sessionId"]:
            self.assertIn(f'"{field}"', canonical)
        self.assertIn("output.SetModeCaseSensitive()", canonical)
        self.assertIn("output[correct] = Connect_CanonicalBody(value[key])", canonical)

    def test_roku_receiver_advertises_device_name(self):
        connect = read("components/Connect.brs")
        name = connect[connect.index("function Connect_ReceiverName"):connect.index("sub Connect_SetTvName")]
        self.assertIn("device.GetFriendlyName()", name)
        self.assertIn("device.GetModelDisplayName()", name)
        self.assertIn('"Roku - " + detail', name)
        self.assertIn("name: Connect_ReceiverName()", connect)

    def test_account_handoff_keeps_scoped_media_headers_and_bounds_opening(self):
        receiver = read("components/connect/ConnectReceiver.brs")
        headers = receiver[receiver.index("function HostHeaders"):receiver.index("function StreamFormat")]
        for name in ["authorization", "referer", "user-agent", "x-"]:
            self.assertIn(name, headers)
        self.assertIn("out.Count() >= 8", headers)
        playback = read("components/Playback.brs")
        stall = playback[playback.index("sub onStallTimer()"):playback.index("sub Watched_Finish()")]
        self.assertIn("m.ctx.launchedAt.TotalMilliseconds() >= 45000", stall)
        self.assertIn('Play_Fail(0, "The TV could not open this stream within 45 seconds.")', stall)
        self.assertIn('hostNotice = { type: "playerError", state: "error", message: text }', playback)
        self.assertIn('message = Str_Of(notice.message)', receiver)

    def test_native_handoff_does_not_wait_for_network_queue_or_old_screen_close(self):
        receiver = read("components/connect/ConnectReceiver.brs")
        tick = receiver[receiver.index("sub onTick()"):receiver.index("' ---- Inbox and commands")]
        self.assertIn("if m.handoff <> invalid and not m.hosted", tick)
        self.assertNotIn("not m.sending and m.sendQueue.Count() = 0", tick.split("m.top.openFullRequested = true")[0])
        main = read("source/main.brs")
        loop = main[main.index("while true"):main.index('sceneName = "ConnectScene"')]
        self.assertIn('port = CreateObject("roMessagePort")', loop)
        self.assertIn("screen.SetMessagePort(port)", loop)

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

    def test_full_product_connect_playback_uses_full_player(self):
        receiver = read("components/connect/ConnectReceiver.brs")
        receiver_xml = read("components/connect/ConnectReceiver.xml")
        scene = read("components/connect/ConnectScene.brs")
        scene_xml = read("components/connect/ConnectScene.xml")
        main = read("source/main.brs")
        main_scene = read("components/MainScene.brs")
        playback = read("components/Playback.brs")
        # Packaged builds hand the authorized stream to RoosterTV PlayerScreen.
        self.assertIn('return HandoffToFull(gen, url, contentType, startMs)', receiver)
        self.assertIn('print "CONNECT_DIAG direct player begin', receiver)
        self.assertIn('if headers.Count() > 0 then content.HttpHeaders = headers', receiver)
        self.assertIn('m.video.control = "play"', receiver)
        connect = read("components/Connect.brs")
        self.assertIn("function Connect_PlayerSceneName() as string", connect)
        self.assertIn('connect_player_scene', connect)
        self.assertIn("function Connect_PlayerFallbackName() as string", connect)
        self.assertIn("function HandoffToFull", receiver)
        self.assertIn("m.top.connectPlayback = pending", receiver)
        self.assertIn("m.top.openFullRequested = true", receiver)
        # The hosted receiver drives the PlayerScreen video node and keeps polling.
        self.assertIn('m.global.hasField("connectHost")', receiver)
        self.assertIn('m.global.hasField("connectHostVideo")', receiver)
        self.assertIn("m.hosted = true", receiver)
        # Node references live in a node field, never inside the assocarray.
        self.assertIn("m.video = m.hostVideo", receiver)
        self.assertIn('addField("connectHostVideo", "node", true)', main_scene)
        self.assertIn("m.global.connectHostVideo = m.playerVideo", main_scene)
        self.assertIn("sub Host_Begin()", receiver)
        self.assertIn("function HostPlay", receiver)
        self.assertIn('m.top.hostCommand = {', receiver)
        self.assertIn("m.top.exitToConnect = true", receiver)
        self.assertIn("sub onHostNotice()", receiver)
        self.assertIn('allowed = key = "authorization" or key = "referer" or key = "user-agent" or Left(key, 2) = "x-"', receiver)
        for field in ["connectPlayback", "hostCommand", "hostNotice", "exitToConnect", "overlayActive"]:
            self.assertIn('id="%s"' % field, receiver_xml)
        self.assertIn('id="fullConnectPlayback"', scene_xml)
        self.assertIn("m.top.fullConnectPlayback = m.receiver.connectPlayback", scene)
        # main.brs passes the authorized descriptor in memory and keeps the session open.
        self.assertIn('addField("connectPlayback", "assocarray", true)', main)
        self.assertIn("scene.fullConnectPlayback", main)
        self.assertIn("Keep the receiver session open", main)
        self.assertNotIn("MainScene", main)
        # MainScene opens the existing Nuvio PlayerScreen for the descriptor.
        self.assertIn("sub Connect_HostStart", main_scene)
        self.assertIn('CreateObject("roSGNode", "ConnectReceiver")', main_scene)
        self.assertIn("Connect_BeginPlayback(host)", main_scene)
        self.assertIn("sub onConnectHostCommand", main_scene)
        self.assertIn("sub onConnectExitToConnect", main_scene)
        self.assertIn('m.global.addField("connectHost", "assocarray", true)', main_scene)
        self.assertIn("sub Connect_BeginPlayback(host as object)", playback)
        self.assertIn("showPlayer(0)", playback)
        self.assertIn("launchAttempt()", playback)
        self.assertIn('type: "playerClosed"', playback)
        # Prompts and the Up Next card stay visible above the hosted player.
        self.assertIn("sub RenderHosted()", receiver)
        self.assertIn("RenderHosted()", receiver)
        self.assertIn("m.top.overlayActive = true", receiver)
        self.assertIn("m.top.overlayActive = false", receiver)
        self.assertIn("return PlayInScene(gen, url, contentType, startMs)", receiver)
        scene = (ROOT / "components/connect/ConnectScene.brs").read_text(encoding="utf-8")
        self.assertIn('CreateObject("roSGNode", "PlayerScreen")', scene)
        self.assertIn("m.receiver.playbackVideo = m.player.video", scene)
        self.assertNotIn("Host_NextAutoAllowed", receiver)
        # The full scene drops player focus and forwards keys while the overlay is shown.
        self.assertIn('recv.observeField("overlayActive", "onConnectOverlayChange")', main_scene)
        self.assertIn("sub onConnectOverlayChange()", main_scene)
        self.assertIn("m.player.setFocus(false)", main_scene)
        self.assertIn("m.player.setFocus(true)", main_scene)
        self.assertIn("sub onConnectOverlayKey(key as string, press as boolean)", main_scene)
        self.assertIn("m.connectReceiver.keyInput = { key: mapped, press: press }", main_scene)
        self.assertIn("m.connectReceiver.overlayActive", main_scene)
        # Connect-only ships the full player but hides the full app UI and entry.
        files = package_connect.connect_only_files()
        self.assertIn("components/MainScene.brs", files)
        self.assertIn("components/Playback.brs", files)
        self.assertIn("components/views/PlayerScreen.brs", files)
        self.assertIn('m.handoff <> invalid and not m.hosted', receiver)
        self.assertIn("function Connect_OnlyBuild() as boolean", main_scene)
        self.assertIn('if Connect_OnlyBuild() and m.connectReq = invalid', main_scene)
        self.assertIn("playerScene", main)
        self.assertIn("connect_player_scene", main)
        self.assertIn('allowSwitch = type(pendingPlayback) = "roAssociativeArray"', main)
        # The hosted receiver leaves the player scene when the session ends.
        end_block = receiver[receiver.index('if tag = "end"'):receiver.index('if tag = "profileSelected"')]
        self.assertIn("m.top.exitToConnect = true", end_block)
        self.assertEqual(receiver.count('if tag = "end"'), 1)


if __name__ == "__main__":
    unittest.main(verbosity=2)
