' Small outer Scene for Connect. It owns app lifecycle and lazily attaches the
' receiver Group. The full-app Scene is never a child Group; main.brs swaps
' scenes only when the combined product is installed.

sub init()
    m.top.backgroundColor = "0x0C0C0FFF"
    m.top.backgroundUri = ""
    m.pendingDeep = invalid
    m.pendingExternal = invalid
    m.launchDone = false
    m.receiver = CreateObject("roSGNode", "ConnectReceiver")
    if m.receiver <> invalid
        m.receiver.id = "connectReceiver"
        m.top.appendChild(m.receiver)
        m.receiver.observeField("openFullRequested", "onOpenFull")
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
    forward = key
    if forward = "OK" then forward = "select"
    if forward = "options" then forward = "info"
    if forward = "back" or forward = "left" or forward = "right" or forward = "up" or forward = "down" or forward = "select" or forward = "play" or forward = "pause" or forward = "stop" or forward = "info" or forward = "replay" or forward = "fastforward" or forward = "rewind"
        m.receiver.keyInput = { key: forward, press: press }
        return true
    end if
    return false
end function
