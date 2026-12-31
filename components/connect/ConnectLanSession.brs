sub init()
    m.timer = m.top.FindNode("pollTimer")
    m.timer.ObserveField("fire", "pollController")
    m.top.status = "disconnected"
    m.task = invalid
    m.credential = invalid
    m.accountRef = ""
    m.sequence = 0
    m.pollFailures = 0
    m.awaitingPlaybackCommand = false
    m.discovery = CreateObject("roSGNode", "ConnectLanDiscovery")
    if m.discovery <> invalid
        m.top.AppendChild(m.discovery)
        m.discovery.ObserveField("guestCode", "onDiscoveryGuestCode")
        m.discovery.ObserveField("verifiedPairing", "onDiscoveryVerifiedPairing")
        m.discovery.control = "RUN"
    end if
end sub

sub requestGuestCode()
    if m.discovery <> invalid then m.discovery.renewGuestCode = true
end sub

sub disconnectController()
    disconnect()
    if m.discovery <> invalid then m.discovery.pairingRevision = m.discovery.pairingRevision + 1
end sub

sub onDiscoveryGuestCode(event as object)
    m.top.guestCode = event.GetData()
end sub

sub onDiscoveryVerifiedPairing(event as object)
    details = event.GetData()
    if Type(details) = "roAssociativeArray" and details.pairingRevision = m.discovery.pairingRevision then m.top.pairing = details
end sub

sub disconnect()
    m.timer.control = "stop"
    if m.task <> invalid
        m.task.UnobserveField("response")
        m.task.control = "stop"
        m.task = invalid
    end if
    m.credential = invalid
    m.accountRef = ""
    m.pollFailures = 0
    m.awaitingPlaybackCommand = false
    m.top.status = "disconnected"
end sub

sub onPairing()
    details = m.top.pairing
    if details = invalid then return
    disconnect()
    m.top.pairing = invalid
    m.controller = details.host
    if details.accountRef <> invalid
        m.accountRef = details.accountRef
        m.accountExpiresAt = details.accountExpiresAt
    end if
    m.sequence = 0
    m.top.status = "pairing"
    sendLanRequest("pair", { secret: details.secret }, details.certificate)
end sub

sub pollController()
    if m.accountRef <> "" and (m.discovery.accountRef <> m.accountRef or CreateObject("roDateTime").AsSeconds() >= m.accountExpiresAt)
        disconnect()
        return
    end if
    if m.credential <> invalid then sendLanRequest("poll", m.credential)
end sub

sub sendLanRequest(action as string, body as object, certificate = invalid as dynamic)
    if m.task <> invalid then return
    m.action = action
    m.task = CreateObject("roSGNode", "ConnectLanRequest")
    m.task.request = { host: m.controller, action: action, body: body, certificate: certificate }
    m.task.ObserveField("response", "onLanResponse")
    m.task.control = "run"
end sub

sub onLanResponse(event as object)
    response = event.GetData()
    if m.task = invalid then return
    m.task.UnobserveField("response")
    m.task = invalid
    if response = invalid or response.ok <> true
        if response <> invalid and m.action = "poll" and m.pollFailures < 2
            if response.code = "LOCAL_TIMEOUT" or response.code = "LOCAL_NETWORK_ERROR"
                m.pollFailures = m.pollFailures + 1
                m.timer.control = "start"
                return
            end if
        end if
        disconnect()
        m.top.status = "unavailable"
        return
    end if
    m.pollFailures = 0
    body = response.body
    if m.action = "pair"
        if body.controllerId = invalid or body.token = invalid
            disconnect()
            return
        end if
        m.credential = { controllerId: body.controllerId, token: body.token }
        m.top.status = "connected"
    else if m.action = "poll" and body.command <> invalid
        if body.seq = invalid or body.seq <= m.sequence
            disconnect()
            return
        end if
        m.sequence = body.seq
        if body.command.type = "openItem"
            m.awaitingPlaybackCommand = true
            m.top.openRequest = body.command.body
            return
        else if body.command.type = "armNext" or body.command.type = "cancelNext" or body.command.type = "stop"
            m.awaitingPlaybackCommand = true
            m.top.playerControlRequest = body.command
            return
        end if
        result = ConnectLanApplyPlayback(body.command, m.top.playback, m.top.video)
        replyLanCommand(result)
        return
    end if
    m.timer.control = "start"
end sub

sub onOpenResult()
    if not m.awaitingPlaybackCommand or m.credential = invalid then return
    m.awaitingPlaybackCommand = false
    replyLanCommand(m.top.openResult)
end sub

sub replyLanCommand(result as object)
    sendLanRequest("reply", { controllerId: m.credential.controllerId, token: m.credential.token, seq: m.sequence, result: result })
end sub
