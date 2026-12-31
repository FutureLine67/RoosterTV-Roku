sub init()
    m.top.functionName = "advertiseConnectReceiver"
end sub

sub advertiseConnectReceiver()
    ' Discovery is public device metadata only. Pairing and playback use separate authenticated transport.
    device = CreateObject("roDeviceInfo")
    while true
        m.top.status = "unavailable"
        interfaces = device.GetIPAddrs()
        if interfaces <> invalid
            for each name in interfaces
                host = interfaces[name]
                octets = ConnectDiscoveryIPv4(host)
                if octets <> invalid
                    advertiseConnectOnInterface(device, host, octets)
                    exit for
                end if
            end for
        end if
        Sleep(1000)
    end while
end sub

function ConnectDiscoveryIPv4(host as dynamic) as dynamic
    if Type(host) <> "roString" and Type(host) <> "String" then return invalid
    parts = host.Split(".")
    if parts.Count() <> 4 then return invalid
    octets = []
    numeric = CreateObject("roRegex", "^(0|[1-9][0-9]{0,2})$", "")
    for each part in parts
        if not numeric.IsMatch(part) then return invalid
        value = Val(part)
        if value > 255 then return invalid
        octets.Push(value)
    end for
    a = octets[0]
    b = octets[1]
    if a = 10 or (a = 172 and b >= 16 and b <= 31) or (a = 192 and b = 168) or (a = 169 and b = 254) then return octets
    return invalid
end function

sub advertiseConnectOnInterface(device as object, host as string, octets as object)
    events = CreateObject("roMessagePort")
    http = CreateObject("roStreamSocket")
    httpAddress = CreateObject("roSocketAddress")
    if not httpAddress.SetAddress(host + ":47654") then return
    http.SetMessagePort(events)
    if not http.SetAddress(httpAddress) then return
    http.NotifyReadable(true)
    if not http.Listen(2) then return

    multicast = CreateObject("roDatagramSocket")
    multicast.SetReuseAddr(true)
    source = CreateObject("roSocketAddress")
    if not source.SetAddress(host + ":5353") then return
    if not multicast.SetAddress(source) then return
    target = CreateObject("roSocketAddress")
    if not target.SetAddress("224.0.0.251:5353") then return
    multicast.SetSendToAddress(target)
    multicast.SetMulticastTTL(255)
    packet = ConnectDiscoveryPacket(octets)
    query = CreateObject("roDatagramSocket")
    query.SetReuseAddr(true)
    wildcard = CreateObject("roSocketAddress")
    wildcard.SetAddress("0.0.0.0:5353")
    query.SetMessagePort(events)
    respondsToQueries = query.SetAddress(wildcard) and query.JoinGroup(target)
    if respondsToQueries then query.NotifyReadable(true)
    queryData = CreateObject("roByteArray")
    queryData[1499] = 0
    queryName = CreateObject("roByteArray")
    ConnectDiscoveryName(queryName, "_roostertv-connect._tcp.local")
    clock = CreateObject("roTimespan")
    clients = {}
    announcementAt = 0
    lastQueryReplyAt = 0
    m.guest = invalid
    m.top.ObserveField("renewGuestCode", events)
    m.top.status = "advertising"
    while true
        now = clock.TotalMilliseconds()
        if now >= announcementAt
            interfaces = device.GetIPAddrs()
            addressStillAssigned = false
            if interfaces <> invalid
                for each name in interfaces
                    if interfaces[name] = host then addressStillAssigned = true
                end for
            end if
            if not addressStillAssigned then exit while
            multicast.Send(packet, 0, packet.Count())
            if respondsToQueries
                announcementAt = now + 5000
            else
                announcementAt = now + 1500
            end if
        end if
        if m.guest <> invalid and now >= m.guest.expires
            m.guest = invalid
            m.top.guestCode = ""
        end if
        event = Wait(250, events)
        if Type(event) = "roSGNodeEvent"
            if event.GetField() = "renewGuestCode" then ConnectDiscoveryRenewCode(now)
        else if Type(event) = "roSocketEvent"
            id = event.GetSocketID()
            if respondsToQueries and id = query.GetID()
                received = query.Receive(queryData, 0, queryData.Count())
                if now >= lastQueryReplyAt and ConnectDiscoveryIsServiceQuery(queryData, received, queryName)
                    multicast.Send(packet, 0, packet.Count())
                    lastQueryReplyAt = now + 250
                end if
            else if id = http.GetID()
                client = http.Accept()
                if client <> invalid
                    if clients.Count() >= 2
                        client.Close()
                    else
                        client.SetMessagePort(events)
                        client.NotifyReadable(true)
                        clients[Stri(client.GetID())] = { socket: client, expires: now + 2000, input: "" }
                    end if
                end if
            else
                key = Stri(id)
                client = clients[key]
                if client <> invalid
                    segment = client.socket.ReceiveStr(1024)
                    if segment <> "" then client.input = client.input + segment
                    request = ConnectDiscoveryRequest(client.input)
                    if request <> invalid or client.input.Len() >= 4096
                        if request <> invalid then ConnectDiscoveryReply(client.socket, request, now)
                        client.socket.Close()
                        clients.Delete(key)
                    end if
                end if
            end if
        end if
        for each key in clients.Keys()
            if clients[key].expires < now
                clients[key].socket.Close()
                clients.Delete(key)
            end if
        end for
    end while
    m.top.UnobserveField("renewGuestCode")
    for each key in clients.Keys()
        clients[key].socket.Close()
    end for
    multicast.Close()
    query.Close()
    http.Close()
    m.guest = invalid
    m.top.guestCode = ""
end sub

function ConnectDiscoveryIsServiceQuery(packet as object, length as integer, name as object) as boolean
    ' A direct browse places the service PTR question at the start of the DNS payload.
    questionEnd = 12 + name.Count()
    if length < questionEnd + 4 then return false
    if packet[2] >= 128 or (packet[4] = 0 and packet[5] = 0) then return false
    for i = 0 to name.Count() - 1
        value = packet[12 + i]
        if value >= 65 and value <= 90 then value = value + 32
        if value <> name[i] then return false
    end for
    questionType = packet[questionEnd] * 256 + packet[questionEnd + 1]
    return (questionType = 12 or questionType = 255) and packet[questionEnd + 3] = 1
end function

sub ConnectDiscoveryRenewCode(now as integer)
    uuid = LCase(CreateObject("roDeviceInfo").GetRandomUUID()).Replace("-", "")
    keyPattern = CreateObject("roRegex", "^[a-f0-9]{12}4[a-f0-9]{3}[89ab][a-f0-9]{15}$", "")
    if not keyPattern.IsMatch(uuid) then return
    m.guest = { key: uuid, expires: now + 120000 }
    m.top.guestCode = "RR1-" + uuid
end sub

function ConnectDiscoveryRequest(input as string) as dynamic
    crlf = Chr(13) + Chr(10)
    separator = Instr(1, input, crlf + crlf)
    if separator = 0 then return invalid
    headers = Left(input, separator - 1).Split(crlf)
    first = headers[0]
    if first = "GET /lan-connect/identity HTTP/1.1" or first = "GET /lan-connect/identity HTTP/1.0"
        return { type: "identity" }
    end if
    if first <> "POST /lan-connect/guest HTTP/1.1" and first <> "POST /lan-connect/guest HTTP/1.0"
        return { type: "unknown" }
    end if
    length = -1
    for each line in headers
        colon = Instr(1, line, ":")
        if colon > 0
            name = LCase(Left(line, colon - 1))
            if name = "transfer-encoding" then return { type: "unknown" }
            if name = "content-length"
                text = Mid(line, colon + 1).Trim()
                decimal = CreateObject("roRegex", "^[1-9][0-9]{0,3}$", "")
                if length >= 0 or not decimal.IsMatch(text) then return { type: "unknown" }
                length = Val(text)
            end if
        end if
    end for
    if length < 1 or length > 3072 then return { type: "unknown" }
    payload = Mid(input, separator + 4)
    if payload.Len() < length then return invalid
    if payload.Len() <> length then return { type: "unknown" }
    return { type: "guest", json: payload }
end function

sub ConnectDiscoveryReply(socket as object, request as object, now as integer)
    crlf = Chr(13) + Chr(10)
    status = "404 Not Found"
    body = "{}"
    if request.type = "identity"
        status = "200 OK"
        body = FormatJson({ v: 1, name: "RoosterTV Roku", transport: "roku-https-poll", pairing: "guest-code" })
    else if request.type = "guest"
        status = "403 Forbidden"
        if ConnectDiscoveryAcceptGuest(socket, request.json, now)
            status = "200 OK"
            body = "{""ok"":true}"
        end if
    end if
    header = "HTTP/1.1 " + status + crlf + "Content-Type: application/json" + crlf
    header = header + "Content-Length: " + body.Len().ToStr() + crlf + "Cache-Control: no-store" + crlf
    socket.SendStr(header + "Connection: close" + crlf + crlf + body)
end sub

function ConnectDiscoveryAcceptGuest(socket as object, request as string, now as integer) as boolean
    if m.guest = invalid or now >= m.guest.expires then return false
    message = ParseJson(request)
    if Type(message) <> "roAssociativeArray" then return false
    ticket = message.ticket
    proof = message.proof
    if (Type(ticket) <> "roString" and Type(ticket) <> "String") or (Type(proof) <> "roString" and Type(proof) <> "String") then return false
    if ticket.Len() < 1 or ticket.Len() > 2600 or proof.Len() <> 64 then return false
    ticketPattern = CreateObject("roRegex", "^[A-Za-z0-9+/]+={0,2}$", "")
    macPattern = CreateObject("roRegex", "^[0-9a-f]{64}$", "")
    if not ticketPattern.IsMatch(ticket) or not macPattern.IsMatch(proof) then return false
    key = CreateObject("roByteArray")
    key.FromHexString(m.guest.key)
    expected = ConnectDiscoveryMac(key, "roostertv-roku-guest-v1." + ticket)
    if expected = invalid then return false
    supplied = CreateObject("roByteArray")
    supplied.FromHexString(proof)
    different = 0
    for i = 0 to 31
        if expected[i] <> supplied[i] then different = 1
    end for
    if different <> 0 then return false

    bytes = CreateObject("roByteArray")
    bytes.FromBase64String(ticket)
    if bytes.ToBase64String() <> ticket then return false
    details = ParseJson(bytes.ToAsciiString())
    if Type(details) <> "roAssociativeArray" then return false
    if details.v <> 1 or details.port <> 47653 then return false
    if ConnectDiscoveryIPv4(details.host) = invalid then return false
    peer = socket.GetSendToAddress()
    if peer = invalid then return false
    peerAddress = peer.GetAddress().Split(":")
    if peerAddress.Count() <> 2 or details.host <> peerAddress[0] then return false
    if Type(details.certificate) <> "roString" and Type(details.certificate) <> "String" then return false
    if details.certificate.Len() > 1600 then return false
    pem = CreateObject("roRegex", "^-----BEGIN CERTIFICATE-----[\r\n]+[A-Za-z0-9+/=\r\n]+-----END CERTIFICATE-----[\r\n]*$", "")
    if not pem.IsMatch(details.certificate) then return false
    noncePattern = CreateObject("roRegex", "^[A-Za-z0-9_-]{43}$", "")
    if Type(details.nonce) <> "roString" and Type(details.nonce) <> "String" then return false
    if not noncePattern.IsMatch(details.nonce) then return false
    secret = ConnectDiscoveryMac(key, "roostertv-roku-poll-v1." + ticket)
    if secret = invalid then return false
    details.secret = secret.ToBase64String().Replace("+", "-").Replace("/", "_").Replace("=", "")
    m.guest = invalid
    m.top.guestCode = ""
    m.top.verifiedPairing = details
    return true
end function

function ConnectDiscoveryMac(key as object, input as string) as dynamic
    hmac = CreateObject("roHMAC")
    if hmac = invalid or hmac.Setup("sha256", key) <> 0 then return invalid
    bytes = CreateObject("roByteArray")
    bytes.FromAsciiString(input)
    return hmac.Process(bytes)
end function

function ConnectDiscoveryPacket(ip as object) as object
    suffix = ip[0].ToStr() + "-" + ip[1].ToStr() + "-" + ip[2].ToStr() + "-" + ip[3].ToStr()
    service = "_roostertv-connect._tcp.local"
    instance = "RoosterTV Roku " + suffix + "." + service
    host = "roostertv-roku-" + suffix + ".local"
    packet = CreateObject("roByteArray")
    packet.FromHexString("000084000000000400000000")

    target = CreateObject("roByteArray")
    ConnectDiscoveryName(target, instance)
    ConnectDiscoveryRecord(packet, service, 12, 1, target)

    target = CreateObject("roByteArray")
    target.FromHexString("00000000BA26")
    ConnectDiscoveryName(target, host)
    ConnectDiscoveryRecord(packet, instance, 33, 32769, target)

    target = CreateObject("roByteArray")
    for each text in ["v=1", "transport=roku-https-poll", "pairing=guest-code"]
        ConnectDiscoveryText(target, text)
    end for
    ConnectDiscoveryRecord(packet, instance, 16, 32769, target)

    target = CreateObject("roByteArray")
    for each octet in ip
        target.Push(octet)
    end for
    ConnectDiscoveryRecord(packet, host, 1, 32769, target)
    return packet
end function

sub ConnectDiscoveryRecord(packet as object, owner as string, recordType as integer, recordClass as integer, data as object)
    ConnectDiscoveryName(packet, owner)
    ConnectDiscoveryUInt16(packet, recordType)
    ConnectDiscoveryUInt16(packet, recordClass)
    ConnectDiscoveryUInt16(packet, 0)
    ConnectDiscoveryUInt16(packet, 15)
    ConnectDiscoveryUInt16(packet, data.Count())
    packet.Append(data)
end sub

sub ConnectDiscoveryName(packet as object, name as string)
    for each part in name.Split(".")
        ConnectDiscoveryText(packet, part)
    end for
    packet.Push(0)
end sub

sub ConnectDiscoveryText(packet as object, value as string)
    bytes = CreateObject("roByteArray")
    bytes.FromAsciiString(value)
    packet.Push(bytes.Count())
    packet.Append(bytes)
end sub

sub ConnectDiscoveryUInt16(packet as object, number as integer)
    packet.Push(Int(number / 256) and 255)
    packet.Push(number and 255)
end sub
