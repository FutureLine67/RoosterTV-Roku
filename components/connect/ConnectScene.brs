' Small outer Scene for Connect. It owns app lifecycle and lazily attaches the
' receiver Group. The full-app Scene is never a child Group; main.brs swaps
' scenes only when the combined product is installed.

sub init()
    m.top.backgroundColor = "0x0C0C0FFF"
    m.top.backgroundUri = ""
    if not m.global.hasField("uiAct") then m.global.addField("uiAct", "string", true)
    if not m.global.hasField("accent") then m.global.addField("accent", "string", true)
    m.global.accent = "0xFF8A00FF"
    m.pendingDeep = invalid
    m.pendingExternal = invalid
    m.launchDone = false
    m.player = CreateObject("roSGNode", "PlayerScreen")
    if m.player <> invalid
        m.player.id = "connectPlayer"
        m.player.visible = false
        m.top.appendChild(m.player)
        m.player.observeField("event", "onPlayerEvent")
    end if
    m.receiver = CreateObject("roSGNode", "ConnectReceiver")
    if m.receiver <> invalid
        m.receiver.id = "connectReceiver"
        m.top.appendChild(m.receiver)
        m.receiver.observeField("openFullRequested", "onOpenFull")
        m.receiver.observeField("playerCommand", "onPlayerCommand")
        if m.player <> invalid then m.receiver.playbackVideo = m.player.video
        m.top.setFocus(true)
    else
        errorLabel = m.top.findNode("startupError")
        if errorLabel <> invalid then errorLabel.visible = true
    end if
    m.launchTimer = m.top.createChild("Timer")
    m.launchTimer.duration = 0.25
    m.launchTimer.repeat = false
    m.launchTimer.observeField("fire", "onLaunchTimer")
    m.launchTimer.control = "start"
end sub

sub onPlayerCommand()
    if m.receiver = invalid or m.player = invalid then return
    cmd = m.receiver.playerCommand
    if type(cmd) <> "roAssociativeArray" then return
    if Str_Of(cmd.type) = "clear"
        m.player.active = false
        m.player.visible = false
        m.top.setFocus(true)
        return
    end if
    if Str_Of(cmd.type) <> "play" then return
    url = Str_Of(cmd.url)
    if LCase(Left(url, 8)) <> "https://" then return
    print "CONNECT_DIAG same-screen PlayerScreen start"
    m.player.connectMode = true
    m.player.loadDetails = false
    m.player.partyEnabled = false
    m.player.accent = "0xFF8A00FF"
    m.player.info = {
        title: Str_Of(cmd.title), background: Str_Of(cmd.artworkUrl),
        videoId: Str_Of(cmd.videoId), resumeAt: 0,
        uiLang: "en", clock: true, pauseOverlay: true, skip: false,
        onlyPreferred: false, stripSdh: false, customSubs: true,
        autoSkip: [], isSeries: false
    }
    m.player.visible = true
    m.player.active = true
    m.player.setFocus(true)
    content = CreateObject("roSGNode", "ContentNode")
    content.url = url
    content.title = Str_Of(cmd.title)
    content.streamFormat = Str_Of(cmd.format)
    if type(cmd.headers) = "roArray" and cmd.headers.Count() > 0 then content.HttpHeaders = cmd.headers
    content.HttpSendClientCertificates = true
    content.HttpCertificatesFile = "common:/certs/ca-bundle.crt"
    startSec = Int(ToInt(cmd.startMs, 0) / 1000)
    if startSec > 0 then content.PlayStart = startSec
    video = m.player.video
    video.visible = true
    video.EnableCookies()
    video.SetCertificatesFile("common:/certs/ca-bundle.crt")
    video.content = content
    video.control = "play"
end sub

sub onPlayerEvent()
    if m.player = invalid or m.receiver = invalid then return
    ev = m.player.event
    if type(ev) <> "roAssociativeArray" then return
    kind = Str_Of(ev.type)
    if kind = "close" or kind = "error" or kind = "crash"
        print "CONNECT_DIAG same-screen PlayerScreen closed kind="; kind
        m.receiver.playerClosed = true
    end if
end sub

sub onLaunchTimer()
    if m.launchDone then return
    m.launchDone = true
    m.top.signalBeacon("AppLaunchComplete")
end sub

sub onOpenFull()
    if m.receiver = invalid then return
    if m.receiver.openFullRequested = true
        print "CONNECT_DIAG scene received native switch"
        m.top.fullDeepLink = m.pendingDeep
        m.top.fullExternalInput = m.pendingExternal
        m.top.fullConnectPlayback = m.receiver.connectPlayback
        m.top.openFullRequested = true
    end if
end sub

sub onExternalInput()
    info = m.top.externalInput
    if type(info) <> "roAssociativeArray" then return
    ' An external add-on URL is never a Connect grant. Keep it only so the
    ' combined product can hand it to the full app after a local choice.
    m.pendingExternal = info
    if m.receiver <> invalid then m.receiver.externalHint = true
end sub

sub onDeepLink()
    info = m.top.deepLink
    if type(info) <> "roAssociativeArray" then return
    m.pendingDeep = info
    if m.receiver <> invalid then m.receiver.deepLinkHint = true
end sub

sub onMemWarning()
    if m.receiver <> invalid then m.receiver.memWarning = true
end sub

sub onShutdown()
    if m.receiver <> invalid then m.receiver.shutdown = true
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if m.receiver = invalid then return false
    if m.player <> invalid and m.player.visible and not m.receiver.overlayActive then return false
    forward = key
    if forward = "OK" then forward = "select"
    if forward = "options" then forward = "info"
    if forward = "back" or forward = "left" or forward = "right" or forward = "up" or forward = "down" or forward = "select" or forward = "play" or forward = "pause" or forward = "stop" or forward = "info" or forward = "replay" or forward = "fastforward" or forward = "rewind"
        m.receiver.keyInput = { key: forward, press: press }
        return true
    end if
    return false
end function

function Str_Of(value as dynamic) as string
    if type(value) = "roString" or type(value) = "String" then return value
    return ""
end function

function ToInt(value as dynamic, fallback as integer) as integer
    if type(value) = "roInteger" or type(value) = "Integer" then return value
    if type(value) = "roFloat" or type(value) = "Float" or type(value) = "roDouble" or type(value) = "Double" then return Int(value)
    return fallback
end function
