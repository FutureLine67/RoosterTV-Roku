' Lightweight Connect receiver UI and state machine for Roku.
'
' No full-app module or scene is referenced here. Network work runs in
' ConnectTask nodes. Local remote key events are the only way to approve a
' prompt. The player opens only the item authorized by the Connect contract.

sub init()
    m.hosted = false
    m.host = invalid
    m.handoff = invalid
    m.pendingHeaders = invalid
    if m.global <> invalid and m.global.hasField("connectHost") and m.global.hasField("connectHostVideo")
        hostInfo = m.global.connectHost
        hostVideo = m.global.connectHostVideo
        if type(hostInfo) = "roAssociativeArray" and hostVideo <> invalid
            m.hosted = true
            m.host = hostInfo
            m.hostVideo = hostVideo
        end if
    end if
    if m.hosted
        ' The full product hosts playback in its own player screen.
        m.video = m.hostVideo
    else
        m.video = m.top.findNode("video")
    end if
    m.uiLayer = m.top.findNode("uiLayer")
    m.bg = m.top.findNode("bg")
    m.playerScrim = m.top.findNode("playerScrim")
    m.brandMark = m.top.findNode("brandMark")
    m.brand = m.top.findNode("brand")
    m.tvName = m.top.findNode("tvName")
    m.status = m.top.findNode("status")
    m.body = m.top.findNode("body")
    m.code = m.top.findNode("code")
    m.nowCard = m.top.findNode("nowCard")
    m.nowArtwork = m.top.findNode("nowArtwork")
    m.nowArtworkUrl = ""
    m.nowFallback = m.top.findNode("nowFallback")
    m.nowTitle = m.top.findNode("nowTitle")
    m.nowState = m.top.findNode("nowState")
    m.nowProgress = m.top.findNode("nowProgress")
    m.nowTime = m.top.findNode("nowTime")
    m.handoffIndicator = m.top.findNode("handoffIndicator")
    m.handoffBadge = m.top.findNode("handoffBadge")
    m.handoffText = m.top.findNode("handoffText")
    m.actionList = m.top.findNode("actionList")
    m.actionRows = []
    m.actionRings = []
    m.actionBackgrounds = []
    m.actionTexts = []
    for i = 0 to 4
        suffix = i.ToStr()
        m.actionRows.Push(m.top.findNode("actionRow" + suffix))
        m.actionRings.Push(m.top.findNode("actionRing" + suffix))
        m.actionBackgrounds.Push(m.top.findNode("actionBg" + suffix))
        m.actionTexts.Push(m.top.findNode("actionText" + suffix))
    end for
    m.signInQrPanel = m.top.findNode("signInQrPanel")
    m.signInQr = m.top.findNode("signInQr")
    m.focusLabel = m.top.findNode("focusLabel")
    m.hint = m.top.findNode("hint")
    m.promptPanel = m.top.findNode("promptPanel")
    m.promptLabel = m.top.findNode("promptLabel")
    m.promptChoice = m.top.findNode("promptChoice")
    m.promptHint = m.top.findNode("promptHint")
    m.pollTask = m.top.findNode("pollTask")
    m.sendTask = m.top.findNode("sendTask")
    m.tickTimer = m.top.findNode("tickTimer")
    m.sendPumpTimer = m.top.findNode("sendPumpTimer")
    if m.sendPumpTimer <> invalid then m.sendPumpTimer.observeField("fire", "onSendPump")
    m.pollTask.observeField("result", "onPollResult")
    m.sendTask.observeField("result", "onSendResult")
    m.tickTimer.observeField("fire", "onTick")
    m.tickTimer.control = "start"
    m.video.observeField("state", "onVideoState")
    m.video.observeField("position", "onVideoPosition")

    m.view = "boot"
    m.focusIndex = 0
    m.actions = []
    m.statusLine = "Starting..."
    m.bodyText = ""
    m.hintText = ""
    m.lowMemory = false
    m.shuttingDown = false
    m.anonymousOnly = false
    m.needsGuestChoice = false
    m.autoPairShown = false
    m.polling = false
    m.nextPollAt = 0
    m.pollRetryMs = 1000
    m.cursor = 0
    m.session = Connect_Session()
    m.nextHeartbeatAt = 0
    m.sending = false
    m.sendQueue = []
    m.sendCurrent = invalid
    m.prompts = []
    m.answeredPrompts = {}
    m.promptChoiceIndex = 0
    m.promptArmed = false
    m.promptBusy = false
    m.promptPin = "0000"
    m.promptPinIndex = 0
    m.promptPinPromptId = ""
    m.promptPinMessage = ""
    m.activePromptId = ""
    m.pairCode = ""
    m.pairChallengeId = ""
    m.pairExpiresAt = 0
    m.pendingPair = false
    m.pairReopenAttempts = 0
    m.signIn = invalid
    m.nextSignInPollAt = 0
    m.active = invalid
    m.loadGeneration = 0
    m.overlayVisible = false
    m.infoVisible = false
    m.lastRoutineAt = 0
    m.refreshUrl = ""
    m.upNextPanel = m.top.findNode("upNextPanel")
    m.upNextLabel = m.top.findNode("upNextLabel")
    m.upNextHint = m.top.findNode("upNextHint")
    m.profileIndex = 0
    m.profilePinEntry = false
    m.profilePin = ""
    m.profilePinIndex = 0
    m.pendingProfile = invalid
    if m.hosted
        Host_Begin()
        return
    end if
    Render()
    StartOpen()
end sub

sub onPlaybackVideo()
    if m.hosted then return
    video = m.top.playbackVideo
    if video = invalid then return
    m.video = video
    m.video.observeField("state", "onVideoState")
    m.video.observeField("position", "onVideoPosition")
end sub

sub onPlayerClosed()
    if m.top.playerClosed <> true or m.active = invalid then return
    FinishActive("stopped", "ended")
end sub

' ---- Hosted full-player session ------------------------------------------

sub Host_Begin()
    print "CONNECT_DIAG host receiver started"
    m.uiLayer.visible = false
    m.top.overlayActive = false
    SeedHostedActive()
    m.session = Connect_Session()
    m.view = "player"
    m.pollRetryMs = 1000
    m.nextPollAt = 0
    m.nextHeartbeatAt = NowMs() + 15000
    if m.session = invalid
        StartOpen()
        return
    end if
    if m.active <> invalid
        SendEvent(m.active.generation, "ready", "opening", Connect_Num(m.active.pendingStartMs, 0), false)
    end if
    StartPoll()
end sub

sub SeedHostedActive()
    if m.host = invalid then return
    seed = m.host.active
    if type(seed) <> "roAssociativeArray" then return
    m.active = seed
    m.loadGeneration = ToInt(seed.generation, 1)
    if m.loadGeneration < 1 then m.loadGeneration = 1
    m.active.watchConfirmed = false
    m.active.eventSeq = 0
    m.active.state = "opening"
    m.active.startedAtMs = NowMs()
    m.active.pendingSeekMs = -1
    m.active.startSeekApplied = true
    m.active.refreshRetried = false
    m.active.refreshUrl = ""
    m.active.nextOffered = false
    m.active.nextDismissed = false
    m.active.nextEnded = false
    m.active.waitingAdvance = false
    m.cursor = ToInt(m.host.cursor, 0)
    m.pendingHeaders = m.host.headers
end sub

sub onHostNotice()
    if not m.hosted then return
    notice = m.top.hostNotice
    if type(notice) <> "roAssociativeArray" then return
    if Str_Of(notice.type) = "playerError"
        if m.active = invalid then return
        message = Str_Of(notice.message)
        if message = "" then message = "Playback stopped with a stream error."
        FailMedia(m.active.generation, message)
        return
    end if
    if Str_Of(notice.type) = "playerClosed"
        if m.active = invalid then return
        st = LCase(Str_Of(notice.state))
        if st = "finished"
            FinishActive("ended", "ended", m.active.positionMs)
        else
            FinishActive("stopped", "ended", m.active.positionMs)
        end if
    end if
end sub

' ---- App lifecycle fields ------------------------------------------------

sub onShutdown()
    m.shuttingDown = true
    m.tickTimer.control = "stop"
    if m.pollTask <> invalid and m.polling
        m.pollTask.control = "STOP"
        m.polling = false
    end if
    if m.session <> invalid
        QueueSend("close", { timeoutMs: 3000 }, "close")
    end if
end sub

sub onMemWarning()
    m.lowMemory = true
    m.hintText = "Low memory: optional pairing and device panels were cleared."
    if m.view = "pairing" then CancelPairing(true)
    Render()
end sub

sub onExternalHint()
    m.hintText = "External links do not grant Connect access. A link opens only in the full app after a local choice."
    Render()
end sub

sub onDeepLinkHint()
    m.hintText = "This link opens only in the full app after a local choice."
    Render()
end sub

' ---- Network task plumbing -----------------------------------------------

sub StartOpen()
    ' One open at a time. A second open queued while the first is in flight
    ' replaces the session before its first poll, and the failure from the old
    ' session queues yet another open: the TV then reopens in a loop.
    if OpenInFlight() then return
    m.view = "boot"
    m.statusLine = "Starting..."
    m.bodyText = "Wait while the TV opens its Connect receiver."
    Render()
    QueueSend("open", { foreground: true, anonymous: m.anonymousOnly }, "open")
end sub

sub QueueSend(mode as string, params as object, tag as string)
    m.sendQueue.Push({ mode: mode, params: params, tag: tag })
    if m.sendPumpTimer <> invalid then m.sendPumpTimer.control = "start"
end sub

sub onSendPump()
    PumpSend()
end sub

sub PumpSend()
    if m.sending then return
    if m.sendQueue.Count() = 0 then return
    job = m.sendQueue.Shift()
    m.sendCurrent = job
    m.sending = true
    m.sendTask.mode = job.mode
    m.sendTask.params = job.params
    m.sendTask.control = "RUN"
end sub

sub onSendResult()
    if not m.sending then return
    job = m.sendCurrent
    result = m.sendTask.result
    m.sending = false
    m.sendCurrent = invalid
    if type(job) = "roAssociativeArray"
        HandleSendResult(Str_Of(job.tag), result, job.params)
    end if
    if m.sendQueue.Count() > 0 and m.sendPumpTimer <> invalid then m.sendPumpTimer.control = "start"
end sub

sub StartPoll()
    if m.shuttingDown or m.polling or m.session = invalid or m.view = "boot" then return
    if NowMs() < m.nextPollAt then return
    m.polling = true
    m.pollTask.mode = "inboxWait"
    m.pollTask.params = { cursor: m.cursor, waitMs: 20000 }
    m.pollTask.control = "RUN"
end sub

sub onPollResult()
    if not m.polling then return
    m.polling = false
    result = m.pollTask.result
    if type(result) <> "roAssociativeArray"
        SchedulePollRetry()
        return
    end if
    if result.ok = true and type(result.result) = "roAssociativeArray"
        m.pollRetryMs = 1000
        m.nextPollAt = 0
        HandleInbox(result.result)
        ' Do not restart the same Task from inside its result callback. onTick starts the next poll.
        m.nextPollAt = NowMs()
        return
    end if
    err = result.error
    code = ""
    if type(err) = "roAssociativeArray" then code = Str_Of(err.code)
    if code = "AUTH_REQUIRED"
        if IsStaleSessionResult(result) then return
        if OpenInFlight() then return
        Connect_ForgetSession()
        m.session = invalid
        StartOpen()
        return
    end if
    if code = "STALE_STATE"
        if IsStaleSessionResult(result) then return
        if OpenInFlight() then return
        Connect_ForgetSession()
        m.session = invalid
        StartOpen()
        return
    end if
    SchedulePollRetry()
end sub

function IsStaleSessionResult(result as object) as boolean
    ' True when a failed request used an older receiver session than the one now stored.
    ' After sign-in, in-flight requests from the guest session return 401 with the old
    ' token. The new session stays valid, so these results must not open the TV again.
    if type(result) <> "roAssociativeArray" then return false
    sent = result.sentSession
    if type(sent) <> "roAssociativeArray" then return false
    current = Connect_Session()
    if current = invalid then return false
    if Str_Of(sent.receiverId) <> Str_Of(current.receiverId) then return true
    if Str_Of(sent.generation) <> Str_Of(current.generation) then return true
    return false
end function

function OpenInFlight() as boolean
    ' True while an open request is running or waiting in the send queue.
    if m.sending and type(m.sendCurrent) = "roAssociativeArray" and Str_Of(m.sendCurrent.tag) = "open" then return true
    for each job in m.sendQueue
        if type(job) = "roAssociativeArray" and Str_Of(job.tag) = "open" then return true
    end for
    return false
end function

sub SchedulePollRetry()
    if m.shuttingDown then return
    waitMs = m.pollRetryMs
    if waitMs > 30000 then waitMs = 30000
    m.nextPollAt = NowMs() + waitMs + Int(Rnd(500))
    m.pollRetryMs = m.pollRetryMs * 2
    if m.pollRetryMs > 30000 then m.pollRetryMs = 30000
end sub

sub onTick()
    if m.shuttingDown then return
    if m.handoff <> invalid and not m.hosted
        m.handoff.cursor = m.cursor
        pending = m.handoff
        m.handoff = invalid
        print "CONNECT_DIAG switching to native scene"
        m.top.connectPlayback = pending
        m.top.openFullRequested = true
        return
    end if
    now = NowMs()
    if m.view = "pairing" and m.pairExpiresAt > 0
        if now >= m.pairExpiresAt
            CancelPairing(true)
            return
        end if
        Render()
    end if
    if m.view = "signin" and m.signIn <> invalid and now >= m.nextSignInPollAt
        m.nextSignInPollAt = now + 5000
        QueueSend("signInPoll", { code: m.signIn.code, nonce: m.signIn.nonce, anon: m.signIn.anon }, "signInPoll")
    end if
    if m.session <> invalid and not m.sending and now >= m.nextHeartbeatAt and m.sendQueue.Count() = 0
        m.nextHeartbeatAt = now + 15000
        QueueSend("heartbeat", { foreground: true }, "heartbeat")
    end if
    ' Show a fresh 8-digit code when the TV is ready and nobody is connected, so a phone
    ' or remote that connects for the first time can read the code on the TV.
    if m.view = "idle" and not m.autoPairShown and m.session <> invalid and m.active = invalid and Connect_AccountToken() = "" and not m.needsGuestChoice and not Connect_GuestGate() and m.prompts.Count() = 0
        m.autoPairShown = true
        StartPairing()
    end if
    if m.session <> invalid then StartPoll()
    if m.active <> invalid and not m.hosted and not m.active.watchConfirmed
        if m.active.state = "opening" or m.active.state = "buffering"
            if now - m.active.startedAtMs >= 45000
                FailMedia(m.active.generation, "The stream did not start within 45 seconds.")
            end if
        end if
    end if
    CheckMediaRefresh()
    UpdateNextCountdown()
end sub

' ---- Inbox and commands --------------------------------------------------

sub HandleInbox(payload)
    if type(payload.prompts) = "roArray"
        UpdatePrompts(payload.prompts)
    end if
    commands = payload.commands
    if type(commands) <> "roArray" or commands.Count() = 0
        cursor = ToInt(payload.cursor, m.cursor)
        if cursor > m.cursor then m.cursor = cursor
        Render()
        return
    end if
    results = []
    lastSeq = m.cursor
    for each cmd in commands
        if type(cmd) = "roAssociativeArray"
            receipt = HandleCommand(cmd)
            entry = { commandId: Str_Of(cmd.commandId), status: Str_Of(receipt.status) }
            if receipt.DoesExist("result") then entry.result = receipt.result
            if receipt.DoesExist("error") then entry.error = receipt.error
            results.Push(entry)
            seq = ToInt(cmd.seq, 0)
            if seq > lastSeq then lastSeq = seq
        end if
    end for
    QueueSend("ack", { cursor: lastSeq, results: results }, "ack")
    Render()
end sub

function HandleCommand(cmd as object) as object
    action = Str_Of(cmd.action)
    args = cmd.args
    if type(args) <> "roAssociativeArray" then args = {}
    expectedSession = Str_Of(cmd.expectedSessionId)
    expectedItem = Str_Of(cmd.expectedItemId)
    if action = "openItem" then return CmdOpenItem(cmd, args)
    if action = "select" and m.prompts.Count() > 0
        return { status: "failed", error: { code: "NOT_ALLOWED", message: "The TV must decide this prompt locally." } }
    end if
    if action = "back" and m.prompts.Count() > 0
        return { status: "failed", error: { code: "NOT_ALLOWED", message: "The TV must decide this prompt locally." } }
    end if
    if action = "setPlaying" or action = "seekTo" or action = "goLive" or action = "stop" or action = "showInfo" or action = "dismissInfo" or action = "cancelNext" or action = "setAudioTrack" or action = "setSubtitleTrack"
        if m.active = invalid then return { status: "failed", error: { code: "STALE_STATE", message: "Nothing is playing on the TV." } }
        if expectedSession <> "" and expectedSession <> m.active.sessionId
            return { status: "failed", error: { code: "STALE_STATE", message: "The TV is on another session." } }
        end if
        if expectedItem <> "" and expectedItem <> m.active.itemId
            return { status: "failed", error: { code: "STALE_STATE", message: "The TV is on another item." } }
        end if
    end if
    if action = "setPlaying"
        playing = args.playing = true
        print "CONNECT_DIAG setPlaying requested="; playing; " videoState="; Str_Of(m.video.state)
        if playing
            ResumePlayback()
        else
            m.video.control = "pause"
        end if
        return { status: "applied", result: { playing: playing } }
    end if
    if action = "seekTo"
        if m.active.content.kind = "live" or m.active.seekable = false
            return { status: "failed", error: { code: "INVALID_REQUEST", message: "This stream cannot seek." } }
        end if
        targetMs = Connect_Num(args.positionMs, 0)
        if targetMs < 0 then targetMs = 0
        durationMs = Connect_Millis(m.video.duration)
        if durationMs > 0 and targetMs > durationMs then targetMs = durationMs
        m.active.pendingSeekMs = targetMs
        m.active.seekSentAtMs = NowMs()
        m.active.positionMs = targetMs
        m.video.seek = Connect_Seconds(targetMs)
        return { status: "applied", result: { positionMs: targetMs } }
    end if
    if action = "goLive"
        if m.active.content.kind <> "live" and m.active.content.kind <> "catchup"
            return { status: "failed", error: { code: "INVALID_REQUEST", message: "This item is not live." } }
        end if
        maxSec = m.video.duration
        if maxSec <> invalid and maxSec > 0 then m.video.seek = maxSec
        return { status: "applied", result: { live: true } }
    end if
    if action = "showInfo"
        m.infoVisible = true
        m.overlayVisible = true
        return { status: "applied", result: { visible: true } }
    end if
    if action = "dismissInfo"
        m.infoVisible = false
        m.overlayVisible = false
        return { status: "applied", result: { visible: false } }
    end if
    if action = "cancelNext"
        if m.active <> invalid
            if m.active.nextOffered and not m.active.waitingAdvance
                DismissNext(true)
            else
                m.active.nextDismissed = true
            end if
        end if
        return { status: "applied", result: { cancelled: true } }
    end if
    if action = "setAudioTrack" or action = "setSubtitleTrack"
        return { status: "failed", error: { code: "NOT_ALLOWED", message: "Track changes are not available on this TV build." } }
    end if
    if action = "setRate" or action = "setQuality"
        return { status: "failed", error: { code: "NOT_ALLOWED", message: "This TV player does not support that control." } }
    end if
    if action = "stop"
        FinishActive("stopped", "ended")
        return { status: "applied", result: { stopped: true } }
    end if
    if action = "up" or action = "down" or action = "left" or action = "right" or action = "select" or action = "back" or action = "appHome"
        return CmdNavigation(action)
    end if
    return { status: "failed", error: { code: "INVALID_REQUEST", message: "This TV does not support that action." } }
end function

function CmdNavigation(action as string) as object
    if m.active <> invalid
        ' Playback owns navigation. Remote keys never approve prompts or advance Up Next.
        if m.overlayVisible and action = "back"
            m.overlayVisible = false
            m.infoVisible = false
            Render()
            return { status: "applied", result: { handled: true } }
        end if
        if m.overlayVisible and action = "select" and not m.infoVisible and not m.active.nextOffered
            m.overlayVisible = false
            Render()
            return { status: "applied", result: { handled: true } }
        end if
        if action = "back" or action = "select" or action = "up" or action = "down" or action = "left" or action = "right" or action = "appHome"
            if not m.overlayVisible and not m.infoVisible and not m.active.nextOffered
                m.overlayVisible = true
                Render()
            end if
            return { status: "applied", result: { handled: true } }
        end if
        return { status: "applied", result: { handled: false } }
    end if
    if action = "select" and m.view = "fullConfirm"
        return { status: "failed", error: { code: "NOT_ALLOWED", message: "Use the Roku remote to open the full app." } }
    end if
    if action = "select" and m.prompts.Count() = 0
        ActivateFocusedAction()
        return { status: "applied", result: { handled: true } }
    end if
    if (action = "up" or action = "down" or action = "left" or action = "right") and m.prompts.Count() = 0
        if action = "up" or action = "left" then MoveFocus(-1) else MoveFocus(1)
        return { status: "applied", result: { handled: true } }
    end if
    if action = "back" and m.prompts.Count() = 0
        if m.view = "pairing"
            CancelPairing(false)
        else if m.view = "fullConfirm"
            m.view = "devices"
            m.focusIndex = 0
            Render()
        else if m.view = "devices" or m.view = "signin" or m.view = "profile"
            m.view = "idle"
            m.focusIndex = 0
            Render()
        end if
        return { status: "applied", result: { handled: true } }
    end if
    return { status: "applied", result: { handled: false } }
end function

function CmdOpenItem(cmd as object, args as object) as object
    sessionId = Str_Of(args.sessionId)
    itemId = Str_Of(args.itemId)
    mode = Str_Of(args.mode)
    content = args.content
    if type(content) <> "roAssociativeArray" then return { status: "failed", error: { code: "INVALID_REQUEST", message: "The item is not valid." } }
    if sessionId = "" or itemId = "" then return { status: "failed", error: { code: "INVALID_REQUEST", message: "The item is not valid." } }
    print "CONNECT_DIAG open item mode="; mode; " kind="; Str_Of(content.kind)
    if m.active <> invalid
        if m.active.sessionId = sessionId and m.active.itemId = itemId
            return { status: "applied", result: { sessionId: sessionId, itemId: itemId, duplicate: true } }
        end if
        ClearPlayer()
    end if
    m.loadGeneration = m.loadGeneration + 1
    gen = m.loadGeneration
    m.view = "player"
    m.overlayVisible = false
    m.infoVisible = false
    m.active = {
        generation: gen, sessionId: sessionId, itemId: itemId, mode: mode,
        sourceMode: Str_Of(args.sourceMode), ownerKind: Str_Of(args.ownerKind), content: content, title: "",
        transferRef: Str_Of(args.transferRef), mediaAccessId: "", mediaExpiresAtMs: 0,
        startedAtMs: NowMs(), watchConfirmed: false, eventSeq: 0, state: "opening",
        positionMs: 0, durationMs: 0, seekable: content.kind <> "live",
        pendingStartMs: 0, startSeekApplied: false, pendingSeekMs: -1,
        nextRef: "", nextContent: invalid, nextPreview: invalid,
        nextOffered: false, nextDismissed: false, nextDeadlineMs: 0, nextCountdownSec: 0,
        nextAuto: false, nextEnded: false, waitingAdvance: false,
        refreshUrl: "", refreshRetried: false, streamKind: "", profileId: 0
    }
    if m.active.ownerKind = "member" and (m.active.sourceMode = "tv" or m.active.sourceMode = "local")
        pid = Connect_LocalProfileEventId()
        if pid <> invalid then m.active.profileId = pid
    end if
    m.handoff = invalid
    m.pendingHeaders = invalid
    preview = args.preview
    if type(preview) = "roAssociativeArray" and IsStr(preview.title) then m.active.title = Left(preview.title.Trim(), 120)
    if type(preview) = "roAssociativeArray"
        art = Str_Of(preview.artworkUrl)
        if LCase(Left(art, 8)) = "https://" then m.active.artworkUrl = art
    end if
    if m.active.title = "" then m.active.title = "Rooster TV"
    if args.DoesExist("positionMs") then m.active.pendingStartMs = Connect_Num(args.positionMs, 0)
    nextInfo = args.next
    if type(nextInfo) = "roAssociativeArray"
        m.active.nextRef = Str_Of(nextInfo.ref)
        if type(nextInfo.content) = "roAssociativeArray" then m.active.nextContent = nextInfo.content
        if type(nextInfo.preview) = "roAssociativeArray" then m.active.nextPreview = nextInfo.preview
    else
        if args.DoesExist("nextRef") then m.active.nextRef = Str_Of(args.nextRef)
        if type(args.nextContent) = "roAssociativeArray" then m.active.nextContent = args.nextContent
        if type(args.nextPreview) = "roAssociativeArray" then m.active.nextPreview = args.nextPreview
    end if
    if mode = "local"
        exact = Connect_LocalExact(content)
        if not exact.ok
            m.statusLine = "This TV does not have an exact source match for that item."
            m.bodyText = "Ask your phone to choose Send this stream. The TV did not read a playlist or switch profiles."
            m.hintText = ""
            m.overlayVisible = false
            FinishActive("error", "ended", Connect_Num(args.positionMs, 0))
            Render()
            return { status: "failed", error: { code: "NO_EXACT_MATCH", message: "Offer Send this stream on the phone." } }
        end if
        m.active.title = exact.title
        return OpenMedia(gen, exact.url, exact.contentType, Connect_Num(args.positionMs, 0))
    end if
    if mode <> "handoff"
        m.statusLine = "This TV cannot open that playback request."
        m.bodyText = "Ask your phone to try again."
        m.hintText = ""
        m.overlayVisible = false
        FinishActive("error", "ended", Connect_Num(args.positionMs, 0))
        Render()
        return { status: "failed", error: { code: "INVALID_REQUEST", message: "Unknown playback mode." } }
    end if
    m.active.pendingStartMs = Connect_Num(args.positionMs, 0)
    m.uiLayer.visible = true
    Render()
    QueueSend("mediaRedeem", { sessionId: sessionId, itemId: itemId, transferRef: m.active.transferRef, generation: gen }, "redeem")
    return { status: "applied", result: { sessionId: sessionId, itemId: itemId } }
end function

sub OpenMediaRequest(gen as integer, url as string, contentType as string)
    if m.active = invalid or m.active.generation <> gen then return
    if m.shuttingDown then return
    m.titleText = m.active.title
    OpenMedia(gen, url, contentType, m.active.pendingStartMs)
end sub

function OpenMedia(gen as integer, url as string, contentType as string, startMs as double) as object
    if m.active = invalid or m.active.generation <> gen
        return { status: "failed", error: { code: "STALE_STATE", message: "The item was replaced." } }
    end if
    if LCase(Left(url, 8)) <> "https://"
        return FailMedia(gen, "This stream link is not safe for the TV.")
    end if
    if m.hosted
        return HostPlay(gen, url, contentType, startMs)
    end if
    if m.top.playbackVideo <> invalid
        return PlayInScene(gen, url, contentType, startMs)
    end if
    ' Use RoosterTV's existing PlayerScreen when it is packaged. The exact
    ' redeemed stream is passed through; no local IPTV source is needed.
    if Connect_PlayerSceneName() <> ""
        return HandoffToFull(gen, url, contentType, startMs)
    end if
    ' Fallback for a package without the full player scene.
    print "CONNECT_DIAG direct player begin kind="; contentType; " startMs="; startMs
    content = CreateObject("roSGNode", "ContentNode")
    content.url = url
    content.title = m.active.title
    content.streamFormat = StreamFormat(contentType, url)
    headers = HostHeaders(m.pendingHeaders)
    if headers.Count() > 0 then content.HttpHeaders = headers
    content.HttpSendClientCertificates = true
    content.HttpCertificatesFile = "common:/certs/ca-bundle.crt"
    if startMs > 0 then content.PlayStart = Int(startMs / 1000)
    m.active.streamKind = contentType
    m.video.control = "stop"
    m.video.EnableCookies()
    m.video.SetCertificatesFile("common:/certs/ca-bundle.crt")
    m.video.content = content
    m.active.startedAtMs = NowMs()
    m.active.state = "opening"
    m.active.pendingStartMs = startMs
    m.active.startSeekApplied = false
    m.video.visible = true
    m.uiLayer.visible = false
    m.video.control = "play"
    SendEvent(gen, "ready", "opening", Connect_Num(startMs, 0), false)
    return { status: "applied", result: { sessionId: m.active.sessionId, itemId: m.active.itemId } }
end function

function PlayInScene(gen as integer, url as string, contentType as string, startMs as double) as object
    if m.active = invalid or m.active.generation <> gen
        return { status: "failed", error: { code: "STALE_STATE", message: "The item was replaced." } }
    end if
    print "CONNECT_DIAG PlayerScreen begin kind="; contentType; " startMs="; startMs
    m.active.streamKind = contentType
    m.active.startedAtMs = NowMs()
    m.active.state = "opening"
    m.active.pendingStartMs = startMs
    m.active.startSeekApplied = true
    m.active.positionMs = startMs
    m.uiLayer.visible = false
    m.top.playerCommand = {
        type: "play", url: url, headers: HostHeaders(m.pendingHeaders),
        format: StreamFormat(contentType, url), title: m.active.title,
        artworkUrl: Str_Of(m.active.artworkUrl), startMs: startMs,
        videoId: "connect:" + m.active.sessionId + ":" + m.active.itemId
    }
    SendEvent(gen, "ready", "opening", startMs, false)
    return { status: "applied", result: { sessionId: m.active.sessionId, itemId: m.active.itemId } }
end function

function HandoffToFull(gen as integer, url as string, contentType as string, startMs as double) as object
    ' The combined product continues this Connect session in its Nuvio player.
    if m.active = invalid or m.active.generation <> gen
        return { status: "failed", error: { code: "STALE_STATE", message: "The item was replaced." } }
    end if
    print "CONNECT_DIAG handoff to native player kind="; contentType; " startMs="; startMs
    m.active.streamKind = contentType
    m.active.pendingStartMs = startMs
    m.active.state = "opening"
    m.active.startedAtMs = NowMs()
    m.active.startSeekApplied = true
    m.active.watchConfirmed = false
    m.active.positionMs = startMs
    m.handoff = {
        url: url, headers: HostHeaders(m.pendingHeaders), kind: contentType,
        title: m.active.title, startMs: startMs, active: m.active, cursor: m.cursor
    }
    m.video.visible = false
    m.uiLayer.visible = false
    Render()
    return { status: "applied", result: { sessionId: m.active.sessionId, itemId: m.active.itemId } }
end function

function HostPlay(gen as integer, url as string, contentType as string, startMs as double) as object
    if m.active = invalid or m.active.generation <> gen
        return { status: "failed", error: { code: "STALE_STATE", message: "The item was replaced." } }
    end if
    m.active.streamKind = contentType
    m.active.startedAtMs = NowMs()
    m.active.state = "opening"
    m.active.pendingStartMs = startMs
    m.active.positionMs = startMs
    m.active.startSeekApplied = true
    m.active.watchConfirmed = false
    m.active.refreshRetried = false
    m.active.refreshUrl = ""
    m.active.durationMs = 0
    m.active.pendingSeekMs = -1
    m.top.hostCommand = {
        type: "play", url: url, headers: HostHeaders(m.pendingHeaders), kind: contentType,
        title: m.active.title, startMs: startMs,
        videoId: "connect:" + m.active.sessionId + ":" + m.active.itemId
    }
    SendEvent(gen, "ready", "opening", Connect_Num(startMs, 0), false)
    return { status: "applied", result: { sessionId: m.active.sessionId, itemId: m.active.itemId } }
end function

function HostHeaders(raw as dynamic) as object
    out = []
    if type(raw) <> "roAssociativeArray" then return out
    for each name in raw.Keys()
        key = LCase(Str_Of(name).Trim())
        value = Str_Of(raw[name]).Trim()
        ' The Connect service has already scoped these media headers to this
        ' account handoff. Dropping Authorization or Referer breaks protected
        ' streams that play on the phone.
        allowed = key = "authorization" or key = "referer" or key = "user-agent" or Left(key, 2) = "x-"
        if allowed and value <> "" and Len(key) <= 80 and Len(value) <= 2048
            if Instr(1, key, Chr(10)) = 0 and Instr(1, key, Chr(13)) = 0 and Instr(1, value, Chr(10)) = 0 and Instr(1, value, Chr(13)) = 0
                out.Push(Str_Of(name).Trim() + ": " + value)
                if out.Count() >= 8 then exit for
            end if
        end if
    end for
    return out
end function

function StreamFormat(contentType as string, url as string) as string
    ct = LCase(contentType)
    if Instr(1, ct, "mpegurl") > 0 or Instr(1, ct, "hls") > 0 then return "hls"
    if Instr(1, ct, "dash") > 0 then return "dash"
    if Instr(1, ct, "matroska") > 0 or Instr(1, ct, "mkv") > 0 then return "mkv"
    if Instr(1, ct, "mp4") > 0 then return "mp4"
    path = LCase(url)
    queryAt = Instr(1, path, "?")
    if queryAt > 0 then path = Left(path, queryAt - 1)
    if Right(path, 5) = ".m3u8" then return "hls"
    if Right(path, 4) = ".mpd" then return "dash"
    if Right(path, 4) = ".mkv" then return "mkv"
    return "mp4"
end function

sub FailMedia(gen as integer, message as string)
    if m.active = invalid or m.active.generation <> gen then return
    position = Connect_Millis(m.video.position)
    if position <= 0 then position = m.active.positionMs
    m.statusLine = "The TV could not play this stream."
    m.bodyText = message + " Ask your phone to send another stream or play on the phone."
    m.hintText = ""
    m.overlayVisible = true
    m.infoVisible = false
    SendEvent(gen, "error", "ended", position, true)
    FinishActive("error", "ended", position)
end sub

' ---- Player callbacks ----------------------------------------------------

sub onVideoState()
    if m.active = invalid then return
    gen = m.active.generation
    st = LCase(Str_Of(m.video.state))
    print "CONNECT_DIAG direct video state="; st
    if st = "loading" or st = "buffering"
        if m.active.state <> "buffering" and m.active.state <> "opening"
            m.active.state = "buffering"
            if m.active.watchConfirmed then SendEvent(gen, "buffering", "buffering", Connect_Millis(m.video.position), false)
        else
            m.active.state = "buffering"
        end if
        if not m.active.startSeekApplied
            m.active.startSeekApplied = true
            startMs = m.active.pendingStartMs
            if startMs > 0 then m.video.seek = Connect_Seconds(startMs)
        end if
        return
    end if
    if st = "playing"
        if not m.active.startSeekApplied
            m.active.startSeekApplied = true
            if m.active.pendingStartMs > 0 then m.video.seek = Connect_Seconds(m.active.pendingStartMs)
        end if
        durationMs = Connect_Millis(m.video.duration)
        if durationMs > 0 then m.active.durationMs = durationMs
        positionMs = Connect_Millis(m.video.position)
        if positionMs < 0 then positionMs = 0
        m.active.positionMs = positionMs
        if not m.active.watchConfirmed
            m.active.watchConfirmed = true
            m.active.state = "playing"
            m.lastRoutineAt = NowMs()
            SendEvent(gen, "firstFrame", "playing", positionMs, false)
        else if m.active.state <> "playing"
            m.active.state = "playing"
            SendEvent(gen, "playing", "playing", positionMs, false)
        end if
        if m.overlayVisible then Render()
        return
    end if
    if st = "paused"
        if m.active.state <> "paused"
            m.active.state = "paused"
            m.overlayVisible = true
            SendEvent(gen, "paused", "paused", Connect_Millis(m.video.position), false)
            Render()
        end if
        return
    end if
    if st = "finished"
        positionMs = Connect_Millis(m.video.position)
        durationMs = Connect_Millis(m.video.duration)
        if durationMs > 0 then m.active.durationMs = durationMs
        m.active.positionMs = positionMs
        m.active.state = "ended"
        SendEvent(gen, "ended", "ended", positionMs, false)
        ' Hosted playback (combined product) uses the same Up Next card as
        ' Connect-only: a host-source item waits for OK on this TV.
        if m.active.nextRef <> "" and type(m.active.nextContent) = "roAssociativeArray" and not m.active.nextDismissed
            m.active.nextEnded = true
            if not m.active.nextOffered then OfferNext()
            if m.active.nextAuto and m.active.nextDeadlineMs <= 0
                m.active.nextDeadlineMs = NowMs() + 10000
                m.active.nextCountdownSec = 10
            end if
            return
        end if
        FinishActive("ended", "ended", positionMs)
        return
    end if
    if st = "error"
        if m.active <> invalid and not m.active.refreshRetried and m.refreshUrl <> ""
            m.active.refreshRetried = true
            RetryWithRefreshedUrl(gen)
            return
        end if
        FailMedia(gen, "Playback stopped with a stream error.")
    end if
end sub

sub RetryWithRefreshedUrl(gen as integer)
    if m.active = invalid or m.active.generation <> gen then return
    url = m.refreshUrl
    m.refreshUrl = ""
    positionMs = m.active.positionMs
    if m.hosted
        m.active.state = "opening"
        m.top.hostCommand = {
            type: "play", url: url, headers: HostHeaders(m.pendingHeaders), kind: m.active.streamKind,
            title: m.active.title, startMs: positionMs,
            videoId: "connect:" + m.active.sessionId + ":" + m.active.itemId
        }
        return
    end if
    content = CreateObject("roSGNode", "ContentNode")
    content.url = url
    content.title = m.active.title
    content.streamFormat = StreamFormat(Str_Of(m.active.streamKind), url)
    headers = HostHeaders(m.pendingHeaders)
    if headers.Count() > 0 then content.HttpHeaders = headers
    content.HttpSendClientCertificates = true
    content.HttpCertificatesFile = "common:/certs/ca-bundle.crt"
    m.video.content = content
    m.video.visible = true
    m.video.control = "play"
    if positionMs > 0 then m.video.seek = Connect_Seconds(positionMs)
    m.active.state = "opening"
end sub

sub onVideoPosition()
    if m.active = invalid then return
    posMs = Connect_Millis(m.video.position)
    if posMs < 0 then return
    if m.active.pendingSeekMs < 0 then m.active.positionMs = posMs
    if m.nowCard <> invalid and m.nowCard.visible then RenderNowCard()
    if m.video.state = "playing" and m.active.watchConfirmed
        if m.active.state <> "playing"
            ' Some players resume playback without a state change event.
            m.active.state = "playing"
            m.lastRoutineAt = NowMs()
            SendEvent(m.active.generation, "playing", "playing", posMs, false)
            return
        end if
        if m.active.pendingSeekMs >= 0
            target = m.active.pendingSeekMs
            if Abs(posMs - target) <= 2500 or NowMs() - m.active.seekSentAtMs >= 5000
                m.active.pendingSeekMs = -1
                m.active.positionMs = posMs
                SendEvent(m.active.generation, "seekSettled", "playing", posMs, false)
            end if
        end if
        now = NowMs()
        if now - m.lastRoutineAt >= 5000
            m.lastRoutineAt = now
            SendEvent(m.active.generation, "playing", "playing", posMs, false)
        end if
        MaybeOfferNext()
    end if
end sub

' Roku needs control="resume" to continue after a pause. "play" starts a new stream.
sub ResumePlayback()
    st = LCase(Str_Of(m.video.state))
    if st = "paused" then
        m.video.control = "resume"
    else if st <> "playing" and st <> "buffering" and st <> "loading" and st <> "starting"
        m.video.control = "play"
    end if
end sub

sub SendEvent(gen as integer, eventName as string, state as string, positionMs as double, final as boolean)
    if m.active = invalid or m.active.generation <> gen then return
    if m.active.sessionId = "" or m.active.itemId = "" then return
    m.active.eventSeq = m.active.eventSeq + 1
    observed = NowMs()
    posMs = Int(positionMs)
    if posMs < 0 then posMs = 0
    params = {
        sessionId: m.active.sessionId, itemId: m.active.itemId,
        eventSeq: m.active.eventSeq, state: state, event: eventName,
        observedAtMs: observed, positionMs: posMs,
        seekable: m.active.seekable
    }
    if Str_Of(m.active.ownerKind) = "member" and (Str_Of(m.active.sourceMode) = "tv" or Str_Of(m.active.sourceMode) = "local")
        if m.active.DoesExist("profileId") and m.active.profileId <> invalid and Connect_Num(m.active.profileId, 0) > 0
            params.profileId = ToInt(m.active.profileId, 0)
        end if
    end if
    durationMs = Int(m.active.durationMs)
    if m.video.duration <> invalid and m.video.duration > 0 then durationMs = Int(Connect_Millis(m.video.duration))
    if durationMs > 0 then params["durationMs"] = durationMs
    QueueSend("event", params, "event")
end sub

sub ClearPlayer()
    m.loadGeneration = m.loadGeneration + 1
    if m.hosted
        m.overlayVisible = false
        m.infoVisible = false
        m.refreshUrl = ""
        m.active = invalid
        m.view = "player"
        m.top.hostCommand = { type: "clear" }
        return
    end if
    m.video.control = "stop"
    m.video.visible = false
    m.video.content = invalid
    if m.top.playbackVideo <> invalid then m.top.playerCommand = { type: "clear" }
    m.uiLayer.visible = true
    m.overlayVisible = false
    m.infoVisible = false
    m.refreshUrl = ""
    m.active = invalid
    m.view = "idle"
end sub

sub FinishActive(reason as string, finalState as string, knownPosition = -1 as double)
    if m.active = invalid then return
    active = m.active
    gen = active.generation
    positionMs = knownPosition
    if positionMs < 0
        positionMs = Connect_Millis(m.video.position)
        if positionMs <= 0 then positionMs = active.positionMs
    end if
    if active.watchConfirmed and finalState <> "error"
        if active.eventSeq > 0 then
            ' The last event already carried the final state.
        end if
    end if
    ClearPlayer()
    finalPos = Int(positionMs)
    if finalPos < 0 then finalPos = 0
    finalDur = Int(active.durationMs)
    if m.active <> invalid and m.video.duration <> invalid and m.video.duration > 0 then finalDur = Int(Connect_Millis(m.video.duration))
    if finalDur < 0 then finalDur = 0
    params = {
        reason: reason, sessionId: active.sessionId, itemId: active.itemId,
        final: { positionMs: finalPos, observedAtMs: NowMs(), state: finalState }
    }
    if finalDur > 0 then params.final["durationMs"] = finalDur
    QueueSend("end", params, "end")
end sub

' ---- Local remote keys ---------------------------------------------------

sub onKeyInput()
    info = m.top.keyInput
    if type(info) <> "roAssociativeArray" then return
    key = LCase(Str_Of(info.key))
    press = info.press = true
    if m.prompts.Count() > 0
        if press
            PromptKey(key)
        else
            m.promptArmed = true
            ' Redraw so the "release the remote key first" hint clears on release.
            Render()
        end if
        return
    end if
    if m.view = "profile" and m.profilePinEntry
        if press then ProfilePinKey(key)
        return
    end if
    if not press then return
    if m.active <> invalid and m.view = "player"
        PlayerKey(key)
        return
    end if
    if key = "left" or key = "up" then MoveFocus(-1)
    if key = "right" or key = "down" then MoveFocus(1)
    if key = "select" then ActivateFocusedAction()
    if key = "back"
        if m.view = "pairing"
            CancelPairing(false)
        else if m.view = "fullConfirm"
            m.view = "devices"
            m.focusIndex = 0
            Render()
        else if m.view = "devices" or m.view = "signin" or m.view = "profile"
            m.view = "idle"
            m.focusIndex = 0
            Render()
        end if
    end if
end sub

sub PlayerKey(key as string)
    if m.active <> invalid and m.active.nextOffered
        if m.active.waitingAdvance then return
        if key = "select"
            AdvanceNext(true)
            return
        end if
        if key = "back"
            DismissNext(true)
            return
        end if
        return
    end if
    if m.overlayVisible
        if key = "back"
            if m.infoVisible
                m.infoVisible = false
            else
                m.overlayVisible = false
            end if
            Render()
            return
        end if
        if key = "select"
            if LCase(Str_Of(m.video.state)) = "playing"
                m.video.control = "pause"
            else
                ResumePlayback()
            end if
            Render()
            return
        end if
        if (key = "left" or key = "rewind") and m.active.seekable then SeekBy(-10000)
        if (key = "right" or key = "fastforward") and m.active.seekable then SeekBy(10000)
        if key = "play" then ResumePlayback()
        if key = "pause" then m.video.control = "pause"
        if key = "stop" then FinishActive("stopped", "ended")
        if key = "down" and m.infoVisible
            FinishActive("stopped", "ended")
            return
        end if
        return
    end if
    if key = "select"
        m.overlayVisible = true
        Render()
        return
    end if
    if key = "play"
        ResumePlayback()
        return
    end if
    if key = "pause"
        m.video.control = "pause"
        return
    end if
    if key = "stop"
        FinishActive("stopped", "ended")
        return
    end if
    if key = "info"
        m.overlayVisible = true
        m.infoVisible = true
        Render()
        return
    end if
    if key = "back"
        m.overlayVisible = true
        Render()
        return
    end if
    if (key = "left" or key = "rewind") and m.active.seekable
        SeekBy(-10000)
        return
    end if
    if (key = "right" or key = "fastforward") and m.active.seekable
        SeekBy(10000)
        return
    end if
end sub

sub SeekBy(deltaMs as double)
    if m.active = invalid then return
    target = m.active.positionMs + deltaMs
    if target < 0 then target = 0
    durationMs = Connect_Millis(m.video.duration)
    if durationMs > 0 and target > durationMs then target = durationMs
    m.active.pendingSeekMs = target
    m.active.seekSentAtMs = NowMs()
    m.active.positionMs = target
    m.video.seek = Connect_Seconds(target)
    RenderNowCard()
end sub

sub PromptKey(key as string)
    if m.promptBusy or m.prompts.Count() = 0 then return
    prompt = m.prompts[0]
    if Str_Of(prompt.purpose) = "profileUnlock"
        PromptPinKey(prompt, key)
        return
    end if
    if key = "left" or key = "right" or key = "up" or key = "down"
        m.promptChoiceIndex = 1 - m.promptChoiceIndex
        Render()
        return
    end if
    if key = "back"
        DecidePrompt(false)
        return
    end if
    if key = "select"
        if not m.promptArmed
            m.hintText = "Release the key, then press Select to answer."
            Render()
            return
        end if
        DecidePrompt(m.promptChoiceIndex = 1)
    end if
end sub

sub PromptPinKey(prompt as object, key as string)
    if m.promptBusy then return
    profile = Connect_FindLocalProfile(prompt.profileId)
    if profile = invalid or not profile.pinEnabled or not Connect_HasLocalPin(profile)
        m.promptPinMessage = "This profile is locked and its PIN is not available on this TV build. Only decline is available."
        if key = "back"
            DecidePrompt(false)
            return
        end if
        if key = "select"
            if not m.promptArmed
                m.promptPinMessage = "Release the key, then press Select to decline."
                Render()
                return
            end if
            DecidePrompt(false)
        else
            Render()
        end if
        return
    end if
    if key = "left"
        if m.promptPinIndex > 0 then m.promptPinIndex = m.promptPinIndex - 1
        m.promptPinMessage = ""
        Render()
        return
    end if
    if key = "right"
        if m.promptPinIndex < 3 then m.promptPinIndex = m.promptPinIndex + 1
        m.promptPinMessage = ""
        Render()
        return
    end if
    if key = "up" or key = "down"
        current = Mid(m.promptPin, m.promptPinIndex + 1, 1)
        digit = ToInt(current, 0)
        if key = "up" then digit = (digit + 1) Mod 10
        if key = "down" then digit = (digit + 9) Mod 10
        m.promptPin = Left(m.promptPin, m.promptPinIndex) + digit.ToStr() + Right(m.promptPin, Len(m.promptPin) - m.promptPinIndex - 1)
        m.promptPinMessage = ""
        Render()
        return
    end if
    if key = "back"
        DecidePrompt(false)
        return
    end if
    if key = "select"
        if not m.promptArmed
            m.promptPinMessage = "Release the key, then press Select to confirm."
            Render()
            return
        end if
        if Connect_VerifyLocalPin(profile, m.promptPin)
            DecidePrompt(true)
        else
            m.promptPin = "0000"
            m.promptPinIndex = 0
            m.promptPinMessage = "That PIN is not correct. Try again."
            Render()
        end if
    end if
end sub

sub DecidePrompt(approve as boolean)
    if m.promptBusy or m.prompts.Count() = 0 then return
    prompt = m.prompts[0]
    promptId = Str_Of(prompt.promptId)
    m.prompts.Delete(0)
    m.promptBusy = true
    m.answeredPrompts[promptId] = true
    decisionText = "decline"
    if approve then decisionText = "approve"
    QueueSend("decision", { promptId: promptId, pendingId: Str_Of(prompt.pendingId), purpose: Str_Of(prompt.purpose), decision: decisionText, occupancyRevision: ToInt(prompt.occupancyRevision, 0), promptNonce: Str_Of(prompt.promptNonce) }, "decision")
    m.promptChoiceIndex = 0
    m.promptArmed = false
    m.promptPin = "0000"
    m.promptPinIndex = 0
    m.promptPinPromptId = ""
    m.promptPinMessage = ""
    Render()
end sub

' End of local prompt handling. Remote commands never confirm a prompt.
sub UpdatePrompts(serverPrompts as object)
    fresh = []
    newest = ""
    for each p in serverPrompts
        if type(p) = "roAssociativeArray"
            id = Str_Of(p.promptId)
            if id <> "" and not m.answeredPrompts.DoesExist(id)
                fresh.Push(p)
                if id <> m.activePromptId then newest = id
            end if
        end if
    end for
    if fresh.Count() > 0 and newest <> ""
        m.activePromptId = newest
        m.promptChoiceIndex = 0
        m.promptArmed = false
    end if
    if fresh.Count() = 0
        m.activePromptId = ""
        m.promptPinPromptId = ""
        m.promptPinMessage = ""
    end if
    m.prompts = fresh
end sub

' ---- Pairing and device view actions ------------------------------------

sub StartPairing()
    m.pairReopenAttempts = 0
    m.view = "pairing"
    m.focusIndex = 0
    m.statusLine = "Pair a guest"
    m.bodyText = "Ask the TV to make a new code."
    m.code.text = ""
    Render()
    RequestPairCode()
end sub

sub RequestPairCode()
    if m.session = invalid or Connect_Session() = invalid
        m.pendingPair = true
        StartOpen()
        return
    end if
    QueueSend("issueChallenge", {}, "issueChallenge")
end sub

sub CancelPairing(sendCancel as boolean)
    m.pendingPair = false
    if sendCancel and m.session <> invalid then QueueSend("cancelChallenge", {}, "cancelChallenge")
    m.pairCode = ""
    m.pairChallengeId = ""
    m.pairExpiresAt = 0
    m.view = "idle"
    m.focusIndex = 0
    m.statusLine = "Ready to play"
    m.bodyText = ""
    Render()
end sub

' ---- Up Next countdown and advance ---------------------------------------

sub MaybeOfferNext()
    if m.active = invalid or m.active.nextDismissed or m.active.nextOffered or m.active.waitingAdvance then return
    if m.active.nextRef = "" or type(m.active.nextContent) <> "roAssociativeArray" then return
    if m.active.durationMs <= 0 then return
    remaining = m.active.durationMs - m.active.positionMs
    if remaining > 30000 or remaining < 0 then return
    OfferNext()
end sub

sub OfferNext()
    if m.active = invalid or m.active.nextOffered or m.active.nextDismissed or m.active.waitingAdvance then return
    if m.active.nextRef = "" or type(m.active.nextContent) <> "roAssociativeArray" then return
    m.active.nextOffered = true
    nextAuto = false
    if Str_Of(m.active.sourceMode) <> "host"
        if Connect_NextAutoAllowed() then nextAuto = true
    end if
    m.active.nextAuto = nextAuto
    if m.active.nextAuto and m.active.nextEnded = true
        m.active.nextDeadlineMs = NowMs() + 10000
        m.active.nextCountdownSec = 10
    else
        m.active.nextDeadlineMs = 0
        m.active.nextCountdownSec = 0
    end if
    stateName = Str_Of(m.active.state)
    if stateName = "" then stateName = "playing"
    SendEvent(m.active.generation, "nextOffered", stateName, m.active.positionMs, false)
    Render()
end sub

sub UpdateNextCountdown()
    if m.active = invalid or not m.active.nextOffered or m.active.waitingAdvance then return
    if m.active.nextDeadlineMs <= 0 then return
    remaining = m.active.nextDeadlineMs - NowMs()
    if remaining <= 0
        m.active.nextCountdownSec = 0
        if m.active.nextAuto
            AdvanceNext(false)
        else
            DismissNext(true)
        end if
        return
    end if
    secs = Int(remaining / 1000.0 + 0.999)
    if secs <> m.active.nextCountdownSec
        m.active.nextCountdownSec = secs
        if m.view = "player" then Render()
    end if
end sub

sub AdvanceNext(localConfirm as boolean)
    if m.active = invalid or m.active.waitingAdvance then return
    if not localConfirm and m.active.nextEnded <> true then return
    if m.active.nextRef = "" or type(m.active.nextContent) <> "roAssociativeArray" then return
    m.active.waitingAdvance = true
    successor = { content: m.active.nextContent, positionMs: 0 }
    if type(m.active.nextPreview) = "roAssociativeArray" then successor.preview = m.active.nextPreview
    QueueSend("advance", {
        sessionId: m.active.sessionId, itemId: m.active.itemId,
        nextRef: m.active.nextRef, successor: successor,
        localConsent: localConfirm,
        generation: m.active.generation
    }, "advance")
    Render()
end sub

sub DismissNext(reportEvent as boolean)
    ' Do not name this parameter sendEvent: BrightScript is case-insensitive, so
    ' it would shadow the SendEvent function called below.
    if m.active = invalid then return
    wasOffered = m.active.nextOffered
    m.active.nextOffered = false
    m.active.nextDismissed = true
    m.active.nextDeadlineMs = 0
    m.active.nextCountdownSec = 0
    if reportEvent and wasOffered
        SendEvent(m.active.generation, "nextDismissed", Str_Of(m.active.state), m.active.positionMs, false)
    end if
    if m.active.nextEnded
        FinishActive("ended", "ended", m.active.positionMs)
        return
    end if
    Render()
end sub

sub HandleAdvanceResult(params as object, result as object)
    if m.active = invalid then return
    expectedGen = ToInt(params.generation, -1)
    if m.active.generation <> expectedGen then return
    if Str_Of(params.sessionId) <> m.active.sessionId or Str_Of(params.itemId) <> m.active.itemId then return
    if result.ok = true and type(result.result) = "roAssociativeArray"
        res = result.result
        nextContent = m.active.nextContent
        nextPreview = m.active.nextPreview
        mode = m.active.mode
        sourceMode = m.active.sourceMode
        ownerKind = m.active.ownerKind
        profileId = 0
        if m.active.DoesExist("profileId") and m.active.profileId <> invalid then profileId = ToInt(m.active.profileId, 0)
        sessionId = Str_Of(res.sessionId)
        if sessionId = "" then sessionId = m.active.sessionId
        itemId = Str_Of(res.itemId)
        if itemId = ""
            m.active.waitingAdvance = false
            m.hintText = "The TV did not get the next item."
            DismissNext(true)
            return
        end if
        transferRef = Str_Of(res.transferRef)
        m.loadGeneration = m.loadGeneration + 1
        gen = m.loadGeneration
        if not m.hosted
            m.video.control = "stop"
            m.video.content = invalid
            m.video.visible = false
            m.uiLayer.visible = true
        end if
        m.overlayVisible = false
        m.infoVisible = false
        m.refreshUrl = ""
        m.pendingHeaders = invalid
        title = "Rooster TV"
        if type(nextPreview) = "roAssociativeArray" and IsStr(nextPreview.title) and nextPreview.title.Trim() <> ""
            title = Left(nextPreview.title.Trim(), 120)
        end if
        m.active = {
            generation: gen, sessionId: sessionId, itemId: itemId, mode: mode,
            sourceMode: sourceMode, ownerKind: ownerKind, content: nextContent, title: title,
            transferRef: transferRef, mediaAccessId: "", mediaExpiresAtMs: 0,
            startedAtMs: NowMs(), watchConfirmed: false, eventSeq: 0, state: "opening",
            positionMs: 0, durationMs: 0, seekable: nextContent.kind <> "live",
            pendingStartMs: 0, startSeekApplied: false, pendingSeekMs: -1,
            nextRef: "", nextContent: invalid, nextPreview: invalid,
            nextOffered: false, nextDismissed: false, nextDeadlineMs: 0, nextCountdownSec: 0,
            nextAuto: false, nextEnded: false, waitingAdvance: false,
            refreshUrl: "", refreshRetried: false, streamKind: "", profileId: profileId
        }
        if type(nextPreview) = "roAssociativeArray"
            art = Str_Of(nextPreview.artworkUrl)
            if LCase(Left(art, 8)) = "https://" then m.active.artworkUrl = art
        end if
        m.view = "player"
        if mode = "local"
            exact = Connect_LocalExact(nextContent)
            if exact.ok
                m.active.title = exact.title
                OpenMedia(gen, exact.url, exact.contentType, 0)
            else
                FailMedia(gen, "This TV does not have an exact source match for the next item.")
            end if
            return
        end if
        Render()
        QueueSend("mediaRedeem", { sessionId: sessionId, itemId: itemId, transferRef: transferRef, generation: gen }, "redeem")
        return
    end if
    m.active.waitingAdvance = false
    m.hintText = Connect_Message(result)
    m.active.nextAuto = false
    m.active.nextDeadlineMs = 0
    m.active.nextCountdownSec = 0
    Render()
end sub

sub RenderUpNext()
    if m.upNextPanel = invalid then return
    if m.active = invalid or not m.active.nextOffered
        m.upNextPanel.visible = false
        return
    end if
    title = "Next episode"
    if type(m.active.nextPreview) = "roAssociativeArray" and IsStr(m.active.nextPreview.title) and m.active.nextPreview.title.Trim() <> ""
        title = Left(m.active.nextPreview.title.Trim(), 80)
    end if
    secs = ToInt(m.active.nextCountdownSec, 0)
    m.uiLayer.visible = true
    if m.active.waitingAdvance
        m.upNextLabel.text = "Starting: " + title
        m.upNextHint.text = "Asking the TV to move to the next item..."
    else if m.active.nextAuto and m.active.nextEnded = true
        m.upNextLabel.text = "Up next: " + title + " in " + secs.ToStr() + " s"
        m.upNextHint.text = "OK plays next now. Back dismisses."
    else
        m.upNextLabel.text = "Up next: " + title
        m.upNextHint.text = "Press OK on this TV remote to play next. Back dismisses."
    end if
    m.upNextPanel.visible = true
end sub

' ---- Local profile selection and PIN entry ------------------------------

sub TrySelectProfile()
    profiles = Connect_LocalProfiles()
    if profiles.Count() = 0
        m.hintText = "No profile is configured here. Sign in or finish profile selection in the Rooster TV app."
        Render()
        return
    end if
    profile = profiles[m.profileIndex Mod profiles.Count()]
    if profile.pinEnabled
        if not Connect_HasLocalPin(profile)
            m.hintText = "This profile is locked and its PIN is not available on this TV build. Sign in or finish profile selection in the Rooster TV app."
            Render()
            return
        end if
        m.pendingProfile = profile
        m.profilePinEntry = true
        m.profilePin = "0000"
        m.profilePinIndex = 0
        m.hintText = ""
        Render()
        return
    end if
    CompleteLocalProfile(profile)
end sub

sub CompleteLocalProfile(profile as object)
    m.pendingProfile = profile
    m.profilePinEntry = false
    m.profilePin = ""
    m.profilePinIndex = 0
    m.profileIndex = 0
    m.hintText = ""
    QueueSend("end", { reason: "profileSelected" }, "profileSelected")
end sub

sub ProfilePinKey(key as string)
    if key = "back"
        m.profilePinEntry = false
        m.profilePin = ""
        m.profilePinIndex = 0
        m.pendingProfile = invalid
        m.hintText = "Profile selection cancelled."
        Render()
        return
    end if
    if key = "left"
        if m.profilePinIndex > 0 then m.profilePinIndex = m.profilePinIndex - 1
        Render()
        return
    end if
    if key = "right"
        if m.profilePinIndex < 3 then m.profilePinIndex = m.profilePinIndex + 1
        Render()
        return
    end if
    if key = "up" or key = "down"
        current = Mid(m.profilePin, m.profilePinIndex + 1, 1)
        digit = ToInt(current, 0)
        if key = "up" then digit = (digit + 1) Mod 10
        if key = "down" then digit = (digit + 9) Mod 10
        m.profilePin = Left(m.profilePin, m.profilePinIndex) + digit.ToStr() + Right(m.profilePin, Len(m.profilePin) - m.profilePinIndex - 1)
        Render()
        return
    end if
    if key = "select"
        profile = m.pendingProfile
        pin = m.profilePin
        if Connect_VerifyLocalPin(profile, pin)
            CompleteLocalProfile(profile)
        else
            m.profilePin = "0000"
            m.profilePinIndex = 0
            m.hintText = "That PIN is not correct. Try again."
            Render()
        end if
    end if
end sub

function MaskedProfilePin(pin as string, index as integer) as string
    out = ""
    for i = 0 to Len(pin) - 1
        if i > 0 then out = out + " "
        if i = index
            out = out + "[" + Mid(pin, i + 1, 1) + "]"
        else
            out = out + "*"
        end if
    end for
    return out
end function

sub ProfileText()
    profiles = Connect_LocalProfiles()
    if profiles.Count() = 0
        m.body.text = "No TV profile is configured. Sign in on this TV or finish profile selection in the Rooster TV app. Guest access stays blocked until then."
        return
    end if
    p = profiles[m.profileIndex Mod profiles.Count()]
    lockText = "No PIN is set for this profile."
    if p.pinEnabled and Connect_HasLocalPin(p) then lockText = "This profile needs its local PIN."
    if p.pinEnabled and not Connect_HasLocalPin(p) then lockText = "This profile is locked. Its PIN is not available here. Sign in or finish selection in the Rooster TV app."
    m.body.text = "Guest access ended. Selected profile: " + Str_Of(p.name) + ". " + lockText
end sub

' ---- Render and focus ----------------------------------------------------

sub MoveFocus(delta as integer)
    if m.view = "player" or m.view = "boot" then return
    n = m.actions.Count()
    if n = 0 then return
    m.focusIndex = (m.focusIndex + delta + n) Mod n
    Render()
end sub

sub RebuildActions()
    acts = []
    if m.view = "guest"
        acts.Push({ id: "pair", label: "Pair a guest" })
        acts.Push({ id: "chooseProfile", label: "Choose profile" })
        if Connect_AccountToken() = "" then acts.Push({ id: "signin", label: "Sign in" })
    else if m.view = "idle"
        acts.Push({ id: "pair", label: "Pair a guest" })
        acts.Push({ id: "devices", label: "Connected devices" })
        if Connect_AccountToken() = "" then acts.Push({ id: "signin", label: "Sign in" })
        if m.session = invalid then acts.Push({ id: "reconnect", label: "Reconnect TV" })
        if m.needsGuestChoice then acts.Push({ id: "useGuest", label: "Use TV without account" })
    else if m.view = "pairing"
        acts.Push({ id: "refreshCode", label: "New code" })
        acts.Push({ id: "cancelPair", label: "Cancel" })
    else if m.view = "devices"
        acts.Push({ id: "endGuest", label: "End guest session" })
        acts.Push({ id: "removeTv", label: "Remove this TV" })
        if Connect_FullSceneName() <> "" and not Connect_GuestGate() then acts.Push({ id: "fullInfo", label: "Open full Rooster TV..." })
        acts.Push({ id: "back", label: "Back" })
    else if m.view = "fullConfirm"
        acts.Push({ id: "full", label: "Open full Rooster TV" })
        acts.Push({ id: "backDevices", label: "Stay in Connect" })
    else if m.view = "signin"
        acts.Push({ id: "signinRefresh", label: "New sign-in code" })
        acts.Push({ id: "signinCancel", label: "Back to Connect" })
    else if m.view = "profile"
        profiles = Connect_LocalProfiles()
        if profiles.Count() > 0
            p = profiles[m.profileIndex Mod profiles.Count()]
            acts.Push({ id: "profileNext", label: "Profile: " + Str_Of(p.name) })
        end if
        acts.Push({ id: "profileSelect", label: "Choose this profile" })
        if Connect_AccountToken() = "" then acts.Push({ id: "signin", label: "Sign in" })
        acts.Push({ id: "back", label: "Back" })
    end if
    if m.focusIndex >= acts.Count() then m.focusIndex = 0
    m.actions = acts
end sub

sub ActivateFocusedAction()
    if m.prompts.Count() > 0 then return
    RebuildActions()
    if m.actions.Count() = 0 then return
    id = Str_Of(m.actions[m.focusIndex].id)
    if id = "pair" then
        StartPairing()
    else if id = "fullInfo"
        m.view = "fullConfirm"
        m.focusIndex = 1
        Render()
    else if id = "full"
        if Connect_FullSceneName() <> "" and not Connect_GuestGate()
            m.top.connectPlayback = invalid
            m.top.openFullRequested = true
        end if
    else if id = "devices"
        m.view = "devices"
        m.focusIndex = 0
        Render()
    else if id = "signin"
        StartSignIn()
    else if id = "reconnect"
        StartOpen()
    else if id = "useGuest"
        m.needsGuestChoice = false
        m.anonymousOnly = true
        Connect_ClearAccount()
        StartOpen()
    else if id = "refreshCode"
        m.pairReopenAttempts = 0
        m.code.text = ""
        m.statusLine = "Getting a new code..."
        Render()
        RequestPairCode()
    else if id = "cancelPair"
        CancelPairing(true)
    else if id = "back"
        m.view = "idle"
        m.focusIndex = 0
        Render()
    else if id = "backDevices"
        m.view = "devices"
        m.focusIndex = 0
        Render()
    else if id = "endGuest"
        QueueSend("revokeGuest", {}, "revokeGuest")
    else if id = "removeTv"
        QueueSend("revokeReceiver", {}, "revokeReceiver")
    else if id = "signinCancel"
        CancelSignIn()
    else if id = "signinRefresh"
        StartSignIn()
    else if id = "chooseProfile"
        m.view = "profile"
        m.focusIndex = 0
        m.profileIndex = 0
        m.profilePinEntry = false
        m.profilePin = ""
        m.profilePinIndex = 0
        m.pendingProfile = invalid
        m.hintText = ""
        Render()
    else if id = "profileNext"
        profiles = Connect_LocalProfiles()
        if profiles.Count() > 0 then m.profileIndex = (m.profileIndex + 1) Mod profiles.Count()
        Render()
    else if id = "profileSelect"
        TrySelectProfile()
    end if
end sub

sub Render()
    RenderHandoffIndicator()
    if m.hosted
        RenderHosted()
        return
    end if
    if m.top.playbackVideo <> invalid and m.active <> invalid
        RenderHosted()
        return
    end if
    if m.upNextPanel <> invalid then m.upNextPanel.visible = false
    if m.view = "player"
        m.actionList.visible = false
        m.signInQrPanel.visible = false
        m.uiLayer.visible = m.overlayVisible or m.prompts.Count() > 0 or (m.active <> invalid and m.active.nextOffered)
        if m.active = invalid then return
        m.bg.visible = false
        m.playerScrim.visible = m.uiLayer.visible
        m.brandMark.visible = false
        m.brand.visible = false
        m.tvName.visible = false
        m.status.visible = false
        m.body.visible = false
        m.focusLabel.translation = [850, 810]
        RenderNowCard()
        m.code.visible = false
        m.focusLabel.visible = true
        if LCase(Str_Of(m.video.state)) = "playing" then m.focusLabel.text = "> Pause" else m.focusLabel.text = "> Resume"
        if m.infoVisible
            m.body.visible = true
            m.body.text = InfoText()
        end if
        m.hint.visible = true
        m.hint.translation = [850, 905]
        m.hint.text = "OK: pause/resume     Left/Right: 10 sec     Back: hide     Stop: end"
        m.promptPanel.visible = false
        RenderUpNext()
        if m.prompts.Count() > 0 then RenderPrompt()
        return
    end if
    m.video.visible = m.active <> invalid
    m.playerScrim.visible = false
    m.hint.translation = [120, 944]
    m.nowCard.visible = false
    m.actionList.visible = true
    m.actionList.translation = [1000, 275]
    m.signInQrPanel.visible = false
    m.uiLayer.visible = true
    m.bg.visible = true
    m.brandMark.visible = true
    m.brand.visible = true
    m.brand.text = "Rooster TV Connect"
    m.tvName.visible = true
    m.status.visible = true
    m.body.visible = true
    m.code.visible = false
    m.focusLabel.visible = false
    m.hint.visible = true
    m.promptPanel.visible = false
    RebuildActions()
    if m.view = "guest"
        m.bg.color = "0x000000FF"
        m.brandMark.visible = false
        m.brand.visible = false
        m.tvName.visible = false
        m.status.text = "Guest"
        m.body.text = "No host profile or history is shown. Pair a guest phone or choose a profile on this TV."
    else if m.view = "boot"
        m.tvName.text = Connect_TvName()
        m.status.text = m.statusLine
        m.body.text = m.bodyText
    else if m.view = "pairing"
        m.tvName.text = Connect_TvName()
        m.status.text = "Connect a phone or remote"
        m.code.visible = true
        m.code.text = Connect_FormatCode(m.pairCode)
        remaining = 0
        if m.pairExpiresAt > 0 then remaining = Int((m.pairExpiresAt - NowMs()) / 1000.0 + 0.999)
        if remaining < 0 then remaining = 0
        if m.pairCode = ""
            if m.statusLine = "Can't make a code"
                m.body.text = m.bodyText
            else
                m.body.text = "The TV is making a code. Keep this screen open."
            end if
        else
            m.body.text = "Enter this code on the phone or remote. It works once and expires in " + remaining.ToStr() + " s. Refresh replaces the old code."
        end if
    else if m.view = "devices"
        m.tvName.text = Connect_TvName()
        m.status.text = "Connected devices"
        m.body.text = DeviceText()
    else if m.view = "fullConfirm"
        m.tvName.text = Connect_TvName()
        m.status.text = "Leave Connect?"
        m.body.text = "The full Rooster TV app opens its own home screen and settings. Choose Open full Rooster TV to continue, or stay with Connect."
    else if m.view = "signin"
        m.tvName.text = Connect_TvName()
        m.status.text = "Sign in to Rooster TV"
        m.actionList.translation = [1000, 740]
        if m.signIn <> invalid
            m.code.visible = true
            m.code.text = Str_Of(m.signIn.userCode)
            loginUrl = Str_Of(m.signIn.url)
            if Left(LCase(loginUrl), 22) <> "https://roostertv.app/" then loginUrl = "https://roostertv.app/link"
            m.signInQr.uri = Net_QrUri(loginUrl)
            m.signInQrPanel.visible = true
            m.body.text = "Scan the QR code with your phone, or open roostertv.app/link and enter the code below. Approve access on your phone. This TV will connect automatically."
        else
            m.body.text = m.bodyText
        end if
    else if m.view = "profile"
        m.tvName.text = Connect_TvName()
        m.status.text = "Choose a profile"
        if m.profilePinEntry
            m.code.visible = true
            m.code.text = "PIN: " + MaskedProfilePin(m.profilePin, m.profilePinIndex)
            m.body.text = "Use Up and Down to change a digit. Use Left and Right to move. Press OK to confirm. Back cancels."
        else
            ProfileText()
        end if
    else
        m.tvName.text = Connect_TvName()
        if m.statusLine <> "" then m.status.text = m.statusLine else m.status.text = "Ready to play"
        if m.bodyText <> ""
            m.body.text = IdleText() + Chr(10) + Chr(10) + m.bodyText
        else
            m.body.text = IdleText()
        end if
    end if
    if m.lowMemory then m.body.maxLines = 3
    RenderActionButtons()
    m.hint.text = "Up/Down: choose     OK: select     Back: return"
    if m.hintText <> "" then m.hint.text = m.hintText + "     " + m.hint.text
    if m.prompts.Count() > 0 then RenderPrompt()
end sub

sub RenderActionButtons()
    for i = 0 to 4
        row = m.actionRows[i]
        row.visible = i < m.actions.Count()
        if row.visible
            selected = i = m.focusIndex
            action = m.actions[i]
            m.actionRings[i].visible = selected
            m.actionTexts[i].text = Str_Of(action.label)
            if Str_Of(action.id) = "pair"
                m.actionBackgrounds[i].color = "0xFFD2A3FF"
                m.actionTexts[i].color = "0x241405FF"
            else if Str_Of(action.id) = "signin"
                m.actionBackgrounds[i].color = "0xB35600FF"
                m.actionTexts[i].color = "0xFFFFFFFF"
            else
                m.actionBackgrounds[i].color = "0x191D23FF"
                m.actionTexts[i].color = "0xF2F4F7FF"
            end if
        end if
    end for
end sub

sub RenderHandoffIndicator()
    if m.handoffIndicator = invalid then return
    m.handoffIndicator.visible = m.active <> invalid and not m.shuttingDown and m.top.playbackVideo = invalid
    if not m.handoffIndicator.visible then return
    if m.session = invalid
        m.handoffBadge.color = "0x404650EC"
        m.handoffText.text = "Playback reconnecting"
    else
        m.handoffBadge.color = "0xB35600EC"
        m.handoffText.text = "Phone playback"
    end if
end sub

function Connect_DisplayTime(ms as dynamic) as string
    seconds = Int(Connect_Num(ms, 0) / 1000)
    if seconds < 0 then seconds = 0
    hours = Int(seconds / 3600)
    minutes = Int((seconds Mod 3600) / 60)
    remainder = seconds Mod 60
    minuteText = minutes.ToStr()
    secondText = remainder.ToStr()
    if Len(secondText) < 2 then secondText = "0" + secondText
    if hours > 0
        if Len(minuteText) < 2 then minuteText = "0" + minuteText
        return hours.ToStr() + ":" + minuteText + ":" + secondText
    end if
    return minuteText + ":" + secondText
end function

sub RenderNowCard()
    if m.nowCard = invalid then return
    m.nowCard.visible = m.active <> invalid and m.view = "player" and not m.hosted and m.overlayVisible
    if not m.nowCard.visible then return
    m.nowTitle.text = Str_Of(m.active.title)
    m.nowState.text = "Playing on " + Connect_TvName()
    if Str_Of(m.active.state) = "paused" then m.nowState.text = "Paused on " + Connect_TvName()
    if Str_Of(m.active.state) = "opening" or Str_Of(m.active.state) = "buffering" then m.nowState.text = "Opening on " + Connect_TvName()
    art = Str_Of(m.active.artworkUrl)
    if LCase(Left(art, 8)) <> "https://" then art = ""
    if art <> m.nowArtworkUrl
        m.nowArtworkUrl = art
        m.nowArtwork.uri = art
    end if
    m.nowArtwork.visible = art <> ""
    m.nowFallback.visible = art = ""
    duration = Connect_Num(m.active.durationMs, 0)
    position = Connect_Num(m.active.positionMs, 0)
    if duration > 0
        if position > duration then position = duration
        m.nowProgress.width = Int(385.0 * position / duration)
        m.nowTime.text = Connect_DisplayTime(position) + " / " + Connect_DisplayTime(duration)
    else
        m.nowProgress.width = 0
        if m.active.content.kind = "live" then m.nowTime.text = "LIVE" else m.nowTime.text = Connect_DisplayTime(position)
    end if
end sub

function JoinLines(list as object) as string
    out = ""
    for each item in list
        if out <> "" then out = out + "      "
        out = out + item
    end for
    return out
end function

function IdleText() as string
    account = Connect_AccountAuth()
    if account <> invalid and Str_Of(account.email) <> ""
        return "Signed in as " + Str_Of(account.email) + ". Rooster Connect is online. Phones on this account find this TV automatically."
    end if
    if m.anonymousOnly then return "Guest TV. A phone needs a code from this TV."
    if Connect_AccountToken() <> "" then return "Signed in. Rooster Connect is online. Phones on this account find this TV automatically."
    return "Sign in to make this TV appear on account phones. A different phone needs a guest code."
end function

function DeviceText() as string
    lines = []
    lines.Push("TV: " + Connect_TvName())
    account = Connect_AccountAuth()
    if account <> invalid and Str_Of(account.email) <> "" then lines.Push("Account: " + Str_Of(account.email))
    if Connect_AccountToken() <> ""
        if account = invalid or Str_Of(account.email) = "" then lines.Push("Account: signed in")
    else
        lines.Push("Account: signed out (guest pairing only)")
    end if
    lines.Push("Connection: connected")
    if Connect_GuestGate() then lines.Push("Guest screen: active. Choose a profile on the TV.")
    lines.Push("A guest code allows only temporary control of this TV. It never signs in or shows the account.")
    lines.Push("Removing this TV revokes future access from phones and ends guest access.")
    return JoinLines(lines)
end function

function InfoText() as string
    if m.active = invalid then return ""
    positionMs = Connect_Millis(m.video.position)
    if positionMs < 0 then positionMs = m.active.positionMs
    dur = m.active.durationMs
    lines = []
    lines.Push("Title: " + m.active.title)
    lines.Push("State: " + Str_Of(m.active.state))
    if dur > 0
        lines.Push("Position: " + Int(positionMs / 1000).ToStr() + " s of " + Int(dur / 1000).ToStr() + " s")
    else
        lines.Push("Position: " + Int(positionMs / 1000).ToStr() + " s")
    end if
    if m.active.content.kind = "live" then lines.Push("Live or catch-up stream")
    if m.active.seekable then lines.Push("Paused or seeking works on this TV") else lines.Push("Seeking is disabled for this stream")
    return JoinLines(lines)
end function

' Hosted playback keeps the Nuvio player on screen. Only approval prompts and
' the Up Next card are drawn here, above the player, and the full scene sends
' remote keys to this receiver while overlayActive is true.
sub RenderHosted()
    if m.nowCard <> invalid then m.nowCard.visible = false
    m.playerScrim.visible = false
    m.actionList.visible = false
    m.signInQrPanel.visible = false
    if m.upNextPanel <> invalid then m.upNextPanel.visible = false
    m.promptPanel.visible = false
    showOverlay = m.prompts.Count() > 0 or (m.active <> invalid and m.active.nextOffered)
    if not showOverlay
        m.uiLayer.visible = false
        m.top.overlayActive = false
        return
    end if
    m.uiLayer.visible = true
    m.bg.visible = false
    m.brandMark.visible = false
    m.brand.visible = false
    m.tvName.visible = false
    m.status.visible = false
    m.body.visible = false
    m.code.visible = false
    m.focusLabel.visible = false
    m.hint.visible = false
    if m.prompts.Count() = 0 then RenderUpNext()
    if m.prompts.Count() > 0 then RenderPrompt()
    m.top.overlayActive = true
end sub

sub RenderPrompt()
    if m.prompts.Count() = 0 then
        m.promptPanel.visible = false
        return
    end if
    p = m.prompts[0]
    purpose = Str_Of(p.purpose)
    title = Str_Of(p.title)
    requester = ""
    if type(p.requester) = "roAssociativeArray" then requester = Str_Of(p.requester.label)
    if purpose = "replacePlayback"
        text = "Replace what is playing?"
        choices = ["Keep watching", "Allow"]
    else if purpose = "hostSource"
        text = "Allow this guest to use your TV source for this item?"
        choices = ["Decline", "Allow"]
    else if purpose = "profileUnlock"
        text = "Allow profile access for this request?"
        choices = ["Decline", "Allow"]
    else
        text = "Give control of this TV to this phone?"
        choices = ["Decline", "Allow"]
    end if
    if title <> "" and purpose <> "replacePlayback" then text = text + "  " + Left(title, 80)
    if requester <> "" then text = text + Chr(10) + "From: " + Left(requester, 40)
    if purpose = "hostSource" and Str_Of(p.scope) = "tv_source" then text = text + Chr(10) + "Viewing history stays with the guest."
    if purpose = "profileUnlock"
        text = text + Chr(10) + "Enter this profile's TV PIN to approve. Back declines."
        m.promptLabel.text = text
        profile = Connect_FindLocalProfile(p.profileId)
        if profile = invalid or not profile.pinEnabled or not Connect_HasLocalPin(profile)
            m.promptHint.text = "Local TV remote only. Remote keys cannot approve this prompt."
            m.promptChoice.text = "> Decline   (PIN is not available on this TV build)"
            m.promptPanel.visible = true
            return
        end if
        promptId = Str_Of(p.promptId)
        if m.promptPinPromptId <> promptId
            m.promptPinPromptId = promptId
            m.promptPin = "0000"
            m.promptPinIndex = 0
            m.promptPinMessage = ""
        end if
        line = "PIN: " + MaskedProfilePin(m.promptPin, m.promptPinIndex)
        if m.promptPinMessage <> "" then line = line + "   " + m.promptPinMessage
        if not m.promptArmed then line = line + "   (release the remote key first)"
        m.promptHint.text = "Up/Down changes a digit. Left/Right moves. OK confirms. Back declines. Local remote only."
        m.promptChoice.text = line
        m.promptPanel.visible = true
        return
    end if
    m.promptHint.text = "Local TV remote only. Remote keys cannot approve this prompt."
    m.promptLabel.text = text
    prefix = "> " + choices[m.promptChoiceIndex]
    if not m.promptArmed then prefix = prefix + "   (release the remote key first)"
    m.promptChoice.text = prefix
    m.promptPanel.visible = true
end sub

' ---- Send results --------------------------------------------------------

sub HandleSendResult(tag as string, result as object, params as object)
    if type(result) <> "roAssociativeArray"
        if tag <> "issueChallenge" then return
        result = { ok: false, result: invalid, error: { code: "UNAVAILABLE", message: "The TV did not receive a code from the service." } }
    end if
    ok = result.ok = true
    res = result.result
    if tag = "open"
        HandleOpenResult(result)
        return
    end if
    if tag = "ack"
        if ok and type(res) = "roAssociativeArray"
            m.cursor = ToInt(res.cursor, m.cursor)
        end if
        return
    end if
    if tag = "issueChallenge"
        if ok and type(res) = "roAssociativeArray"
            m.pairCode = Str_Of(res.code)
            m.pairChallengeId = Str_Of(res.challengeId)
            m.pairExpiresAt = Connect_Num(res.expiresAtMs, 0)
            m.view = "pairing"
            m.focusIndex = 0
            m.hintText = ""
        else
            errorCode = ""
            if type(result.error) = "roAssociativeArray" then errorCode = Str_Of(result.error.code)
            if errorCode = "AUTH_REQUIRED" and m.pairReopenAttempts = 0
                m.pairReopenAttempts = 1
                m.pendingPair = true
                m.session = invalid
                Connect_ForgetSession()
                StartOpen()
                return
            end if
            m.view = "pairing"
            m.pairCode = ""
            m.pairExpiresAt = 0
            m.statusLine = "Can't make a code"
            m.bodyText = Connect_Message(result) + " Select New code to retry."
            m.hintText = Connect_Message(result)
        end if
        Render()
        return
    end if
    if tag = "advance"
        HandleAdvanceResult(params, result)
        return
    end if
    if tag = "decision"
        m.promptBusy = false
        if not ok
            m.hintText = Connect_Message(result)
            pid = Str_Of(params.promptId)
            if pid <> "" then m.answeredPrompts.Delete(pid)
            m.activePromptId = ""
        end if
        Render()
        return
    end if
    if tag = "redeem"
        gen = ToInt(params.generation, -1)
        print "CONNECT_DIAG media redeem ok="; ok
        if ok and type(res) = "roAssociativeArray" and type(res.descriptor) = "roAssociativeArray"
            if m.active = invalid or m.active.generation <> gen then return
            m.active.mediaAccessId = Str_Of(res.mediaAccessId)
            m.active.mediaExpiresAtMs = Connect_Num(res.expiresAtMs, 0)
            if res.DoesExist("positionMs") then m.active.pendingStartMs = Connect_Num(res.positionMs, m.active.pendingStartMs)
            m.pendingHeaders = invalid
            if type(res.descriptor.headers) = "roAssociativeArray" then m.pendingHeaders = res.descriptor.headers
            url = Str_Of(res.descriptor.url)
            OpenMediaRequest(gen, url, Str_Of(res.descriptor.kind))
        else if m.active <> invalid and m.active.generation = gen
            msg = Connect_Message(result)
            FailMedia(gen, msg)
        end if
        return
    end if
    if tag = "refresh"
        if ok and type(res) = "roAssociativeArray" and type(res.descriptor) = "roAssociativeArray"
            if m.active <> invalid and m.active.generation = ToInt(params.generation, m.active.generation) and m.active.sessionId = Str_Of(params.sessionId) and m.active.itemId = Str_Of(params.itemId)
                m.active.mediaExpiresAtMs = Connect_Num(res.expiresAtMs, 0)
                m.refreshUrl = Str_Of(res.descriptor.url)
                m.pendingHeaders = invalid
                if type(res.descriptor.headers) = "roAssociativeArray" then m.pendingHeaders = res.descriptor.headers
            end if
        end if
        return
    end if
    if tag = "heartbeat"
        if ok and m.active <> invalid and type(res) = "roAssociativeArray" and type(res.snapshot) = "roAssociativeArray"
            current = res.snapshot.current
            if type(current) = "roAssociativeArray" and current.itemId = m.active.itemId
                if current.autoplaySuspended = true
                    m.active.nextAuto = false
                    m.active.nextDeadlineMs = 0
                    m.active.nextCountdownSec = 0
                end if
                if type(current.next) = "roAssociativeArray" and not m.active.nextDismissed
                    m.active.nextRef = Str_Of(current.next.ref)
                    m.active.nextContent = current.next.content
                    m.active.nextPreview = current.next.preview
                end if
            end if
        end if
        if not ok and m.session <> invalid
            code = ""
            if type(result.error) = "roAssociativeArray" then code = Str_Of(result.error.code)
            if code = "STALE_STATE" or code = "AUTH_REQUIRED"
                if IsStaleSessionResult(result) then return
                if OpenInFlight() then return
                Connect_ForgetSession()
                m.session = invalid
                if m.polling
                    m.pollTask.control = "STOP"
                    m.polling = false
                end if
                StartOpen()
            end if
        end if
        return
    end if
    if tag = "end"
        if ok and type(res) = "roAssociativeArray"
            if res.guestGate = true
                Connect_SetGuestGate(true)
                m.view = "guest"
            else
                m.view = "idle"
            end if
            m.statusLine = "Ready to play"
            m.bodyText = ""
        else
            m.hintText = Connect_Message(result)
        end if
        if m.hosted
            ' The session ended. Leave the player scene and return to Connect.
            m.top.exitToConnect = true
            return
        end if
        Render()
        return
    end if
    if tag = "profileSelected"
        if ok and type(res) = "roAssociativeArray" and res.guestGate <> true
            Connect_SetGuestGate(false)
            m.pendingProfile = invalid
            m.profilePinEntry = false
            m.profilePin = ""
            m.profilePinIndex = 0
            m.view = "idle"
            m.focusIndex = 0
            m.statusLine = "Ready to play"
            m.bodyText = ""
            m.hintText = ""
        else if not ok
            m.hintText = Connect_Message(result)
        end if
        Render()
        return
    end if
    if tag = "revokeGuest"
        if ok
            Connect_SetGuestGate(true)
            m.view = "guest"
            m.focusIndex = 0
        else
            m.hintText = Connect_Message(result)
        end if
        Render()
        return
    end if
    if tag = "revokeReceiver"
        if ok
            Connect_ForgetSession()
            m.session = invalid
            m.view = "idle"
            m.focusIndex = 0
            m.statusLine = "This TV was removed"
            m.bodyText = "Future access from phones was revoked. Sign in or reconnect to use this TV again."
        else
            m.hintText = Connect_Message(result)
        end if
        Render()
        return
    end if
    if tag = "signInStart"
        if ok and type(res) = "roAssociativeArray"
            m.signIn = res
            m.view = "signin"
            m.focusIndex = 0
            m.nextSignInPollAt = NowMs() + 3000
            m.bodyText = ""
        else
            m.signIn = invalid
            m.bodyText = Connect_Message(result)
        end if
        Render()
        return
    end if
    if tag = "signInPoll"
        if ok and type(res) = "roAssociativeArray"
            if Str_Of(res.status) = "approved"
                m.signIn = invalid
                m.anonymousOnly = false
                m.view = "boot"
                m.statusLine = "Signed in"
                m.bodyText = "Connecting this TV to your account..."
                Render()
                StartOpen()
            end if
        else
            m.signIn = invalid
            m.view = "idle"
            m.hintText = Connect_Message(result)
            Render()
        end if
        return
    end if
    if tag = "event"
        if ok
            if Str_Of(params.event) = "firstFrame"
                print "CONNECT_DIAG first frame reported positionMs="; ToInt(params.positionMs, 0)
            end if
        else
            code = "UNAVAILABLE"
            if type(result.error) = "roAssociativeArray" then code = Str_Of(result.error.code)
            print "CONNECT_DIAG position event failed code="; code
        end if
        return
    end if
end sub

sub HandleOpenResult(result as object)
    if result.ok = true and type(result.result) = "roAssociativeArray"
        m.session = Connect_Session()
        if m.session = invalid and type(result.session) = "roAssociativeArray" then m.session = result.session
        m.cursor = 0
        m.disconnected = false
        m.nextHeartbeatAt = NowMs() + 15000
        m.nextPollAt = 0
        m.pollRetryMs = 1000
        m.statusLine = "Ready to play"
        m.bodyText = ""
        m.hintText = ""
        if Connect_GuestGate() or result.result.guestGate = true
            if result.result.guestGate = true then Connect_SetGuestGate(true)
            m.view = "guest"
        else
            m.view = "idle"
        end if
        m.focusIndex = 0
        Render()
        StartPoll()
        if m.pendingPair
            m.pendingPair = false
            m.view = "pairing"
            m.focusIndex = 0
            m.statusLine = "Pair a guest"
            m.bodyText = "Ask the TV to make a new code."
            m.code.text = ""
            Render()
            QueueSend("issueChallenge", {}, "issueChallenge")
        end if
        return
    end if
    m.pendingPair = false
    m.view = "idle"
    m.focusIndex = 0
    m.statusLine = "Can't connect"
    m.bodyText = Connect_Message(result)
    m.session = invalid
    if result.status = 401 and Connect_AccountToken() <> ""
        m.needsGuestChoice = true
        m.hintText = "Choose Use TV without account, or check the TV network and press Select on Reconnect TV."
    else
        m.hintText = "Check the TV network, then press Select on Reconnect TV."
    end if
    Render()
end sub

' ---- Sign-in helpers -----------------------------------------------------

sub StartSignIn()
    m.view = "signin"
    m.signIn = invalid
    m.statusLine = "Sign in on TV"
    m.bodyText = "Contacting the Rooster TV sign-in service..."
    m.focusIndex = 0
    Render()
    QueueSend("signInStart", {}, "signInStart")
end sub

sub CancelSignIn()
    m.signIn = invalid
    m.view = "idle"
    m.focusIndex = 0
    m.bodyText = ""
    Render()
end sub

' ---- Media refresh -------------------------------------------------------

sub CheckMediaRefresh()
    if m.active = invalid or m.session = invalid then return
    if m.active.mediaExpiresAtMs <= 0 then return
    now = NowMs()
    if now + 60000 < m.active.mediaExpiresAtMs then return
    if m.sending or m.sendQueue.Count() > 0 then return
    m.active.mediaExpiresAtMs = now + 60000
    QueueSend("mediaRefresh", {
        sessionId: m.active.sessionId, itemId: m.active.itemId,
        mediaAccessId: m.active.mediaAccessId, generation: m.active.generation
    }, "refresh")
end sub

function NowMs() as double
    return Connect_NowMs()
end function
