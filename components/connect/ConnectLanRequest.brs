sub init()
    m.top.functionName = "runLanRequest"
end sub

function isLocalLanAddress(address as string) as boolean
    parts = address.Tokenize(".")
    if parts.Count() <> 4 then return false
    if parts[0] + "." + parts[1] + "." + parts[2] + "." + parts[3] <> address then return false
    octets = []
    for each part in parts
        if part.Len() < 1 or part.Len() > 3 then return false
        for index = 0 to part.Len() - 1
            code = Asc(part.Mid(index, 1))
            if code < 48 or code > 57 then return false
        end for
        octet = Val(part)
        if octet < 0 or octet > 255 then return false
        octets.Push(octet)
    end for
    a = octets[0]
    b = octets[1]
    return a = 10 or (a = 172 and b >= 16 and b <= 31) or (a = 192 and b = 168) or (a = 169 and b = 254)
end function

sub runLanRequest()
    request = m.top.request
    if request = invalid or not isValidLanRequest(request)
        m.top.response = { ok: false, code: "INVALID_LOCAL_REQUEST" }
        return
    end if
    payload = FormatJson(request.body)
    if payload.Len() > 16384
        m.top.response = { ok: false, code: "INVALID_LOCAL_REQUEST" }
        return
    end if

    ' This CA must be installed from a user-approved out-of-band pairing exchange.
    caPath = "tmp:/rooster-connect-controller.pem"
    if request.action = "pair"
        pem = request.certificate
        if (Type(pem) <> "roString" and Type(pem) <> "String") or not isSingleLanCertificate(pem)
            m.top.response = { ok: false, code: "INVALID_LOCAL_CERTIFICATE" }
            return
        end if
        if not WriteAsciiFile(caPath, pem)
            m.top.response = { ok: false, code: "INVALID_LOCAL_CERTIFICATE" }
            return
        end if
    end if
    fs = CreateObject("roFileSystem")
    if not fs.Exists(caPath)
        m.top.response = { ok: false, code: "PAIRING_REQUIRED" }
        return
    end if
    transport = CreateObject("roUrlTransfer")
    events = CreateObject("roMessagePort")
    transport.SetMessagePort(events)
    transport.SetCertificatesFile(caPath)
    transport.EnablePeerVerification(true)
    transport.EnableHostVerification(true)
    transport.SetUrl("https://" + request.host + ":47653/lan-connect/" + request.action)
    transport.AddHeader("Content-Type", "application/json")
    if not transport.AsyncPostFromString(payload)
        m.top.response = { ok: false, code: "LOCAL_UNAVAILABLE" }
        return
    end if

    event = Wait(16000, events)
    if Type(event) <> "roUrlEvent"
        transport.AsyncCancel()
        m.top.response = { ok: false, code: "LOCAL_TIMEOUT" }
        return
    end if
    status = event.GetResponseCode()
    if status <= 0
        m.top.response = { ok: false, code: "LOCAL_NETWORK_ERROR" }
        return
    end if
    if status <> 200
        m.top.response = { ok: false, code: "LOCAL_REQUEST_REJECTED" }
        return
    end if
    text = event.GetString()
    if text.Len() > 16384
        m.top.response = { ok: false, code: "INVALID_LOCAL_RESPONSE" }
        return
    end if
    response = ParseJson(text)
    if Type(response) <> "roAssociativeArray"
        m.top.response = { ok: false, code: "INVALID_LOCAL_RESPONSE" }
        return
    end if
    m.top.response = { ok: true, body: response }
end sub

function isSingleLanCertificate(value as dynamic) as boolean
    if Type(value) <> "roString" and Type(value) <> "String" then return false
    if value.Len() > 1600 then return false
    pattern = CreateObject("roRegex", "^-----BEGIN CERTIFICATE-----[\r\n]+[A-Za-z0-9+/=\r\n]+-----END CERTIFICATE-----[\r\n]*$", "")
    return pattern.IsMatch(value)
end function

function isValidLanRequest(request as object) as boolean
    if Type(request.host) <> "roString" and Type(request.host) <> "String" then return false
    if not isLocalLanAddress(request.host) then return false
    if request.action <> "pair" and request.action <> "poll" and request.action <> "reply" then return false
    return Type(request.body) = "roAssociativeArray"
end function
