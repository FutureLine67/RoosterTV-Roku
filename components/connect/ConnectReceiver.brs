' Lightweight Connect receiver UI and state machine for Roku.
'
' No full-app module or scene is referenced here. Network work runs in
' ConnectTask nodes. Local remote key events are the only way to approve a
' prompt. The player opens only the item authorized by the Connect contract.

sub init()
    m.video = m.top.findNode("video")
    m.uiLayer = m.top.findNode("uiLayer")
    m.bg = m.top.findNode("bg")
    m.brand = m.top.findNode("brand")
    m.tvName = m.top.findNode("tvName")
    m.status = m.top.findNode("status")
    m.body = m.top.findNode("body")
    m.code = m.top.findNode("code")
    m.focusLabel = m.top.findNode("focusLabel")
    m.hint = m.top.findNode("hint")
    m.promptPanel = m.top.findNode("promptPanel")
    m.promptLabel = m.top.findNode("promptLabel")
    m.promptChoice = m.top.findNode("promptChoice")
    m.promptHint = m.top.findNode("promptHint")
    m.pollTask = m.top.findNode("pollTask")
    m.sendTask = m.top.findNode("sendTask")
    m.tickTimer = m.top.findNode("tickTimer")
    m.pollTask.observeField("result", "onPollResult")
    m.sendTask.observeField("result", "onSendResult")
    m.tickTimer.observeField("fire", "onTick")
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
    m.promptChoice = 0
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
    Render()
    StartOpen()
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
    m.view = "boot"
    m.statusLine = "Starting..."
    m.bodyText = "Wait while the TV opens its Connect receiver."
    Render()
    QueueSend("open", { foreground: true, anonymous: m.anonymousOnly }, "open")
end sub

sub QueueSend(mode as string, params as object, tag as string)
    m.sendQueue.Push({ mode: mode, params: params, tag: tag })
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
    if type(job) = "roAssociativeArray" then HandleSendResult(Str_Of(job.tag), result, job.params)
    PumpSend()
end sub

sub StartPoll()
    if m.shuttingDown or m.polling or m.session = invalid then return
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
        if not m.shuttingDown then StartPoll()
        return
    end if
    err = result.error
    code = ""
    if type(err) = "roAssociativeArray" then code = Str_Of(err.code)
    if code = "AUTH_REQUIRED"
        m.session = invalid
        StartOpen()
        return
    end if
    if code = "STALE_STATE"
        Connect_ForgetSession()
        m.session = invalid
        StartOpen()
        return
    end if
    SchedulePollRetry()
end sub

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
    if m.session <> invalid then StartPoll()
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
        if playing
            m.video.control = "play"
            m.active.state = "playing"
        else
            m.video.control = "pause"
            m.active.state = "paused"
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
    if action = "select" and m.prompts.Count() = 0
        ActivateFocusedAction()
        return { status: "applied", result: { handled: true } }
    end if
    if (action = "up" or action = "down" or action = "left" or action = "right") and m.prompts.Count() = 0
        MoveFocus(action)
        return { status: "applied", result: { handled: true } }
    end if
    if action = "back" and m.prompts.Count() = 0
        if m.view = "pairing"
            CancelPairing(false)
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
    preview = args.preview
    if type(preview) = "roAssociativeArray" and IsStr(preview.title) then m.active.title = Left(preview.title.Trim(), 120)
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
    content = CreateObject("roSGNode", "ContentNode")
    content.url = url
    content.title = m.active.title
    content.streamFormat = StreamFormat(contentType)
    m.active.streamKind = contentType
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

function StreamFormat(contentType as string) as string
    ct = LCase(contentType)
    if Instr(1, ct, "mpegurl") > 0 or Instr(1, ct, "hls") > 0 then return "hls"
    if Instr(1, ct, "mp4") > 0 or ct = "file" then return "mp4"
    if Instr(1, ct, "matroska") > 0 or Instr(1, ct, "mkv") > 0 then return "mkv"
    return "hls"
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
        return
    end if
    if st = "paused"
        if m.active.state <> "paused"
            m.active.state = "paused"
            SendEvent(gen, "paused", "paused", Connect_Millis(m.video.position), false)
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
        if m.active.nextRef <> "" and type(m.active.nextContent) = "roAssociativeArray" and not m.active.nextDismissed
            m.active.nextEnded = true
            if not m.active.nextOffered then OfferNext()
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
    pos = m.active.positionMs
    content = CreateObject("roSGNode", "ContentNode")
    content.url = url
    content.title = m.active.title
    content.streamFormat = StreamFormat(Str_Of(m.active.streamKind))
    m.video.content = content
    m.video.visible = true
    m.video.control = "play"
    if pos > 0 then m.video.seek = Connect_Seconds(pos)
    m.active.state = "opening"
end sub

sub onVideoPosition()
    if m.active = invalid then return
    posMs = Connect_Millis(m.video.position)
    if posMs < 0 then return
    m.active.positionMs = posMs
    if m.video.state = "playing" and m.active.watchConfirmed
        if m.active.pendingSeekMs >= 0
            target = m.active.pendingSeekMs
            m.active.pendingSeekMs = -1
            SendEvent(m.active.generation, "seekSettled", "playing", posMs, false)
        end if
        now = NowMs()
        if now - m.lastRoutineAt >= 30000
            m.lastRoutineAt = now
            SendEvent(m.active.generation, "playing", "playing", posMs, false)
        end if
        MaybeOfferNext()
    end if
end sub

sub SendEvent(gen as integer, eventName as string, state as string, positionMs as double, final as boolean)
    if m.active = invalid or m.active.generation <> gen then return
    if m.active.sessionId = "" or m.active.itemId = "" then return
    m.active.eventSeq = m.active.eventSeq + 1
    observed = NowMs()
    params = {
        sessionId: m.active.sessionId, itemId: m.active.itemId,
        eventSeq: m.active.eventSeq, state: state, event: eventName,
        observedAtMs: observed, positionMs: positionMs,
        seekable: m.active.seekable
    }
    if Str_Of(m.active.ownerKind) = "member" and (Str_Of(m.active.sourceMode) = "tv" or Str_Of(m.active.sourceMode) = "local")
        if m.active.DoesExist("profileId") and m.active.profileId <> invalid and Connect_Num(m.active.profileId, 0) > 0
            params.profileId = ToInt(m.active.profileId, 0)
        end if
    end if
    durationMs = m.active.durationMs
    if m.video.duration <> invalid and m.video.duration > 0 then durationMs = Connect_Millis(m.video.duration)
    if durationMs > 0 then params.durationMs = durationMs
    QueueSend("event", params, "event")
end sub

sub ClearPlayer()
    m.loadGeneration = m.loadGeneration + 1
    m.video.control = "stop"
    m.video.visible = false
    m.video.content = invalid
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
    pos = knownPosition
    if pos < 0
        pos = Connect_Millis(m.video.position)
        if pos <= 0 then pos = active.positionMs
    end if
    if active.watchConfirmed and finalState <> "error"
        if active.eventSeq > 0 then
            ' The last event already carried the final state.
        end if
    end if
    ClearPlayer()
    params = {
        reason: reason, sessionId: active.sessionId, itemId: active.itemId,
        final: { positionMs: pos, observedAtMs: NowMs(), state: finalState }
    }
    if active.durationMs > 0 then params.final.durationMs = active.durationMs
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
            ' Resume from the overlay.
            m.overlayVisible = false
            m.infoVisible = false
            Render()
            return
        end if
        if key = "down" and m.infoVisible
            FinishActive("stopped", "ended")
            return
        end if
        return
    end if
    if key = "select"
        state = LCase(Str_Of(m.video.state))
        if state = "playing"
            m.video.control = "pause"
            m.overlayVisible = false
        else
            m.video.control = "play"
            m.overlayVisible = false
        end if
        return
    end if
    if key = "play"
        m.video.control = "play"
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
    m.video.seek = Connect_Seconds(target)
end sub

sub PromptKey(key as string)
    if m.promptBusy or m.prompts.Count() = 0 then return
    prompt = m.prompts[0]
    if Str_Of(prompt.purpose) = "profileUnlock"
        PromptPinKey(prompt, key)
        return
    end if
    if key = "left" or key = "right" or key = "up" or key = "down"
        m.promptChoice = 1 - m.promptChoice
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
        DecidePrompt(m.promptChoice = 1)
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
    QueueSend("decision", {
        promptId: promptId, pendingId: Str_Of(prompt.pendingId), purpose: Str_Of(prompt.purpose),
        decision: approve ? "approve" : "decline",
        occupancyRevision: ToInt(prompt.occupancyRevision, 0),
        promptNonce: Str_Of(prompt.promptNonce)
    }, "decision")
    m.promptChoice = 0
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
        m.promptChoice = 0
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
    m.view = "pairing"
    m.focusIndex = 0
    m.statusLine = "Pair a guest"
    m.bodyText = "Ask the TV to make a new code."
    m.code.text = ""
    Render()
    QueueSend("issueChallenge", {}, "issueChallenge")
end sub

sub CancelPairing(sendCancel as boolean)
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
    if Str_Of(m.active.ownerKind) <> "guest" and Str_Of(m.active.sourceMode) <> "host"
        if Connect_NextAutoAllowed() then nextAuto = true
    end if
    m.active.nextAuto = nextAuto
    if m.active.nextAuto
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

sub DismissNext(sendEvent as boolean)
    if m.active = invalid then return
    wasOffered = m.active.nextOffered
    m.active.nextOffered = false
    m.active.nextDismissed = true
    m.active.nextDeadlineMs = 0
    m.active.nextCountdownSec = 0
    if sendEvent and wasOffered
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
        m.video.control = "stop"
        m.video.content = invalid
        m.video.visible = false
        m.uiLayer.visible = true
        m.overlayVisible = false
        m.infoVisible = false
        m.refreshUrl = ""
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
    DismissNext(true)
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
    else if m.active.nextAuto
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
        fullLabel = Str_Of(Connect_Manifest()["connect_full_label"])
        if Connect_FullSceneName() <> "" and fullLabel <> ""
            acts.Push({ id: "full", label: fullLabel })
        end if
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
        acts.Push({ id: "back", label: "Back" })
    else if m.view = "signin"
        acts.Push({ id: "signinCancel", label: "Cancel" })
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
    else if id = "full"
        if Connect_FullSceneName() <> "" and not Connect_GuestGate()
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
        m.code.text = ""
        m.statusLine = "Getting a new code..."
        Render()
        QueueSend("issueChallenge", {}, "issueChallenge")
    else if id = "cancelPair"
        CancelPairing(true)
    else if id = "back"
        m.view = "idle"
        m.focusIndex = 0
        Render()
    else if id = "endGuest"
        QueueSend("revokeGuest", {}, "revokeGuest")
    else if id = "removeTv"
        QueueSend("revokeReceiver", {}, "revokeReceiver")
    else if id = "signinCancel"
        CancelSignIn()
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
    if m.upNextPanel <> invalid then m.upNextPanel.visible = false
    if m.view = "player"
        m.uiLayer.visible = m.overlayVisible or m.prompts.Count() > 0 or (m.active <> invalid and m.active.nextOffered)
        if m.active = invalid then return
        m.bg.visible = false
        m.brand.visible = true
        m.brand.text = "Rooster TV Connect"
        m.tvName.visible = true
        m.tvName.text = Str_Of(m.active.title)
        m.status.visible = true
        if m.active.state = "paused" then m.status.text = "Paused on TV"
        if m.active.state = "playing" then m.status.text = "Playing on TV"
        if m.active.state = "opening" or m.active.state = "buffering" then m.status.text = "Opening stream..."
        m.body.visible = true
        m.body.text = "Back closes this overlay. Select resumes. Stop ends playback."
        m.code.visible = false
        m.focusLabel.visible = true
        m.focusLabel.text = "> Resume"
        if m.infoVisible
            m.body.text = InfoText()
        end if
        m.hint.visible = true
        m.hint.text = m.hintText
        m.promptPanel.visible = false
        RenderUpNext()
        if m.prompts.Count() > 0 then RenderPrompt()
        return
    end if
    m.video.visible = m.active <> invalid
    m.uiLayer.visible = true
    m.bg.visible = true
    m.brand.visible = true
    m.brand.text = "Rooster TV Connect"
    m.tvName.visible = true
    m.status.visible = true
    m.body.visible = true
    m.code.visible = false
    m.focusLabel.visible = true
    m.hint.visible = true
    m.promptPanel.visible = false
    RebuildActions()
    if m.view = "guest"
        m.bg.color = "0x000000FF"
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
        m.status.text = "Pair a guest"
        m.code.visible = true
        m.code.text = Connect_FormatCode(m.pairCode)
        remaining = 0
        if m.pairExpiresAt > 0 then remaining = Int((m.pairExpiresAt - NowMs()) / 1000.0 + 0.999)
        if remaining < 0 then remaining = 0
        if m.pairCode = ""
            m.body.text = "The TV is making a code. Keep this screen open."
        else
            m.body.text = "Enter this code on the guest phone. It works once and expires in " + remaining.ToStr() + " s. Refresh replaces the old code."
        end if
    else if m.view = "devices"
        m.tvName.text = Connect_TvName()
        m.status.text = "Connected devices"
        m.body.text = DeviceText()
    else if m.view = "signin"
        m.tvName.text = Connect_TvName()
        m.status.text = "Sign in on TV"
        if m.signIn <> invalid
            m.code.visible = true
            m.code.text = Str_Of(m.signIn.userCode)
            m.body.text = "Open " + Str_Of(m.signIn.url) + " on your phone and enter the code. Signing in makes this TV appear on account phones. A guest code never signs in."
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
    if m.actions.Count() > 0
        labels = []
        for i = 0 to m.actions.Count() - 1
            prefix = "   "
            if i = m.focusIndex then prefix = ">  "
            labels.Push(prefix + Str_Of(m.actions[i].label))
        end for
        m.focusLabel.text = JoinLines(labels)
    else
        m.focusLabel.text = ""
    end if
    m.hint.text = m.hintText
    if m.prompts.Count() > 0 then RenderPrompt()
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
        return "Signed in as " + Str_Of(account.email) + ". Phones on this account find this TV automatically."
    end if
    if m.anonymousOnly then return "Guest TV. A phone needs a code from this TV."
    if Connect_AccountToken() <> "" then return "Account connection needs attention."
    return "Sign in to make this TV appear on account phones. A different phone needs a guest code."
end function

function DeviceText() as string
    lines = []
    lines.Push("TV: " + Connect_TvName())
    account = Connect_AccountAuth()
    if account <> invalid and Str_Of(account.email) <> "" then lines.Push("Account: " + Str_Of(account.email))
    if Connect_AccountToken() = "" then lines.Push("Account: signed out (guest pairing only)")
    if Connect_GuestGate() then lines.Push("Guest screen: active. Choose a profile on the TV.")
    lines.Push("A guest code allows only temporary control of this TV. It never signs in or shows the account.")
    lines.Push("Removing this TV revokes future access from phones and ends guest access.")
    return JoinLines(lines)
end function

function InfoText() as string
    if m.active = invalid then return ""
    pos = Connect_Millis(m.video.position)
    if pos < 0 then pos = m.active.positionMs
    dur = m.active.durationMs
    lines = []
    lines.Push("Title: " + m.active.title)
    lines.Push("State: " + Str_Of(m.active.state))
    if dur > 0
        lines.Push("Position: " + Int(pos / 1000).ToStr() + " s of " + Int(dur / 1000).ToStr() + " s")
    else
        lines.Push("Position: " + Int(pos / 1000).ToStr() + " s")
    end if
    if m.active.content.kind = "live" then lines.Push("Live or catch-up stream")
    if m.active.seekable then lines.Push("Paused or seeking works on this TV") else lines.Push("Seeking is disabled for this stream")
    return JoinLines(lines)
end function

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
    prefix = "> " + choices[m.promptChoice]
    if not m.promptArmed then prefix = prefix + "   (release the remote key first)"
    m.promptChoice.text = prefix
    m.promptPanel.visible = true
end sub

' ---- Send results --------------------------------------------------------

sub HandleSendResult(tag as string, result as object, params as object)
    if type(result) <> "roAssociativeArray" then return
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
            m.view = "pairing"
            m.pairCode = ""
            m.pairExpiresAt = 0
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
        if ok and type(res) = "roAssociativeArray" and type(res.descriptor) = "roAssociativeArray"
            if m.active = invalid or m.active.generation <> gen then return
            m.active.mediaAccessId = Str_Of(res.mediaAccessId)
            m.active.mediaExpiresAtMs = Connect_Num(res.expiresAtMs, 0)
            if res.DoesExist("positionMs") then m.active.pendingStartMs = Connect_Num(res.positionMs, m.active.pendingStartMs)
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
            end if
        end if
        return
    end if
    if tag = "heartbeat"
        if not ok and m.session <> invalid
            code = ""
            if type(result.error) = "roAssociativeArray" then code = Str_Of(result.error.code)
            if code = "STALE_STATE" or code = "AUTH_REQUIRED"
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
    if tag = "end"
        Render()
        return
    end if
    if tag = "event"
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
        return
    end if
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
