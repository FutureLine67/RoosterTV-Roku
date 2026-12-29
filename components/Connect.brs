' Rooster TV Connect v1 receiver library for Roku.
'
' This file is shared by the lightweight Connect-only product and the
' Connect + Full product. It must not reference full-app scenes or modules.
' All network calls run inside ConnectTask, never on the UI thread.

function Connect_Manifest() as object
    out = {}
    raw = ReadAsciiFile("pkg:/manifest")
    if type(raw) <> "roString" then return out
    for each line in raw.Split(Chr(10))
        clean = line.Trim()
        if clean <> "" and Left(clean, 1) <> "#" and Instr(1, clean, "=") > 0
            parts = clean.Split("=")
            if parts.Count() >= 2 then out[LCase(parts[0].Trim())] = parts[1].Trim()
        end if
    end for
    return out
end function

function Connect_ManifestValue(key as string) as string
    ' roAppInfo reads the manifest on every Roku OS version and on the simulator.
    info = CreateObject("roAppInfo")
    if info <> invalid
        value = Str_Of(info.GetValue(key)).Trim()
        if value <> "" then return value
    end if
    return Str_Of(Connect_Manifest()[key]).Trim()
end function

function Connect_Product() as string
    value = LCase(Connect_ManifestValue("connect_product"))
    if value = "full" then return "full"
    return "connect"
end function

function Connect_FullSceneName() as string
    if Connect_Product() <> "full" then return ""
    name = Connect_ManifestValue("connect_full_scene")
    if name = "" then return ""
    return name
end function

' Scene that hosts the full Nuvio player for Connect playback. Both products
' include the player, including the Connect-only product that hides the rest
' of the full app UI.
function Connect_PlayerSceneName() as string
    name = Connect_ManifestValue("connect_player_scene")
    if name = "" then name = Connect_ManifestValue("connect_full_scene")
    return name
end function

function Connect_PlayerFallbackName() as string
    name = Connect_ManifestValue("connect_player_fallback")
    if name = "" then name = Connect_ManifestValue("connect_full_fallback")
    return name
end function

function Connect_LanOnly() as boolean
    return LCase(Connect_ManifestValue("connect_lan_only")) = "true"
end function

function Connect_ApiBase() as string
    saved = Connect_RegRead("apiBase")
    if IsStr(saved) and saved.Trim() <> ""
        base = saved.Trim()
        while Right(base, 1) = "/"
            base = Left(base, Len(base) - 1)
        end while
        return base
    end if
    return "https://api.roostertv.app/api/connect/v1"
end function

function Connect_BackendBase() as string
    return "https://api.roostertv.app"
end function

function Connect_AnonKey() as string
    return "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InVxZGp6ZmhpcnZoa3lvaGhneXFmIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY1OTQ4NDYsImV4cCI6MjExMjE3MDg0Nn0.CltQkWAuVsGbXN8M37ugICsv5bDxUxLRJ383I73Dk0M"
end function

function Connect_Reg() as object
    return CreateObject("roRegistrySection", "connect")
end function

function Connect_RegRead(key as string) as dynamic
    sec = Connect_Reg()
    if not sec.Exists(key) then return invalid
    raw = sec.Read(key)
    if raw = "" then return invalid
    return ParseJson(raw)
end function

sub Connect_RegWrite(key as string, value as dynamic)
    sec = Connect_Reg()
    sec.Write(key, FormatJson(value))
    sec.Flush()
end sub

sub Connect_RegDelete(key as string)
    sec = Connect_Reg()
    if sec.Exists(key) then
        sec.Delete(key)
        sec.Flush()
    end if
end sub

function Connect_Uuid() as string
    dev = CreateObject("roDeviceInfo")
    uuid = ""
    if dev <> invalid then uuid = Str_Of(dev.GetRandomUUID())
    if uuid = ""
        uuid = Str_Of(dev.GetChannelClientId()) + "-" + CreateObject("roDateTime").AsMillisecondsLong().ToStr() + "-" + Int(Rnd(999999)).ToStr()
    end if
    return LCase(uuid)
end function

function Connect_RandomHex(chars as integer) as string
    hex = "0123456789abcdef"
    out = ""
    for i = 0 to chars - 1
        out = out + Mid(hex, Int(Rnd(16)) + 1, 1)
    end for
    return out
end function

function Connect_NewId(prefix as string) as string
    raw = Connect_Uuid().Replace("-", "")
    if Len(raw) < 20 then raw = raw + Connect_RandomHex(20)
    return prefix + "_" + Left(raw, 24)
end function

' Stable installation proof. The secret never leaves the TV except as a
' SHA-256-derived installation key on the server.
function Connect_DeviceProof() as object
    proof = Connect_RegRead("installation")
    if type(proof) = "roAssociativeArray" and IsStr(proof.id) and IsStr(proof.secret) and proof.id <> "" and proof.secret <> ""
        return proof
    end if
    proof = {
        id: "roku-" + Connect_Uuid(),
        secret: Connect_Uuid() + Connect_Uuid() + Connect_RandomHex(32)
    }
    Connect_RegWrite("installation", proof)
    return proof
end function

function Connect_TvName() as string
    saved = Connect_RegRead("tvName")
    if IsStr(saved) and saved.Trim() <> "" then return Left(saved.Trim(), 64)
    return "Rooster TV"
end function

function Connect_ReceiverName() as string
    saved = Connect_RegRead("tvName")
    if IsStr(saved) and saved.Trim() <> "" then return Left(saved.Trim(), 64)
    device = CreateObject("roDeviceInfo")
    detail = ""
    if device <> invalid
        detail = Str_Of(device.GetFriendlyName()).Trim()
        if detail = "" then detail = Str_Of(device.GetModelDisplayName()).Trim()
    end if
    if detail = "" then return "Roku"
    if LCase(Left(detail, 4)) = "roku" then return Left(detail, 64)
    return Left("Roku - " + detail, 64)
end function

sub Connect_SetTvName(name as string)
    clean = name.Trim()
    if clean = "" then return
    Connect_RegWrite("tvName", Left(clean, 64))
end sub

function Connect_Session() as dynamic
    saved = Connect_RegRead("session")
    if type(saved) <> "roAssociativeArray" then return invalid
    if not IsStr(saved.receiverId) or not IsStr(saved.generation) or not IsStr(saved.token) then return invalid
    return saved
end function

function Connect_SaveSession(receiverId as string, generation as string, token as string, guestGate as boolean) as object
    session = {
        receiverId: receiverId, generation: generation, token: token,
        guestGate: guestGate = true, savedAtMs: CreateObject("roDateTime").AsMillisecondsLong()
    }
    Connect_RegWrite("session", session)
    return session
end function

function Connect_ForgetSession() as void
    Connect_RegDelete("session")
end function

function Connect_GuestGate() as boolean
    return Connect_RegRead("guestGate") = true
end function

sub Connect_SetGuestGate(flag as boolean)
    Connect_RegWrite("guestGate", flag = true)
    session = Connect_Session()
    if session <> invalid
        session.guestGate = flag = true
        Connect_RegWrite("session", session)
    end if
end sub

' ---- Account sign-in (device code) --------------------------------------

function Connect_AccountAuth() as dynamic
    saved = Connect_RegRead("account")
    if type(saved) = "roAssociativeArray" and IsStr(saved.access) and saved.access <> "" then return saved
    return invalid
end function

function Connect_AccountToken() as string
    auth = Connect_AccountAuth()
    if auth <> invalid then return Str_Of(auth.access)
    return ""
end function

sub Connect_SaveAccount(access as string, refresh as string, email as string)
    Connect_RegWrite("account", { access: access, refresh: refresh, email: email })
end sub

sub Connect_ClearAccount()
    Connect_RegDelete("account")
end sub

function Connect_ApiCall(method as string, path as string, token as string, body as dynamic, timeoutMs as integer) as object
    if Connect_LanOnly()
        return {
            transport: true, status: 410, ok: false, result: invalid,
            error: { code: "LAN_ONLY", message: "Rooster TV Connect uses the local network.", retryable: false, retryAfterMs: 0 },
            serverTimeMs: 0, requestId: invalid
        }
    end if
    headers = { Accept: "application/json" }
    if token <> "" then headers.Authorization = "Bearer " + token
    url = Connect_ApiBase() + "/" + path
    ' BrightScript property-style AA keys may lose their case on some Roku OS
    ' versions. The service validates JSON field names case-sensitively.
    r = Http_Request(method, url, headers, Connect_CanonicalBody(body), timeoutMs)
    envelope = invalid
    if r.json <> invalid then envelope = r.json
    if type(envelope) <> "roAssociativeArray" and IsStr(r.body) and r.body <> ""
        envelope = ParseJson(r.body)
    end if
    if type(envelope) = "roAssociativeArray" and envelope.DoesExist("ok")
        err = { code: "", message: "", retryable: false, retryAfterMs: 0 }
        if type(envelope.error) = "roAssociativeArray" then err = envelope.error
        return {
            transport: true, status: ToInt(r.code, 0), ok: envelope.ok = true,
            result: envelope.result, error: err,
            serverTimeMs: Connect_Num(envelope.serverTimeMs, 0), requestId: envelope.requestId
        }
    end if
    code = ToInt(r.code, 0)
    message = "The service is not available. Check the TV connection and try again."
    if code = 426 then message = "Update Rooster TV to use this TV."
    if code >= 400 and code < 500 then message = "The TV request was not accepted."
    return {
        transport: code > 0, status: code, ok: false, result: invalid,
        error: { code: "UNAVAILABLE", message: message, retryable: true, retryAfterMs: 2000 },
        serverTimeMs: 0, requestId: ""
    }
end function

function Connect_CanonicalBody(value as dynamic) as dynamic
    kind = type(value)
    if kind = "roArray"
        items = []
        for each item in value
            items.Push(Connect_CanonicalBody(item))
        end for
        return items
    end if
    if kind <> "roAssociativeArray" then return value
    canonicalKeys = [
        "requestId", "receiverId", "generation", "installationId", "installationSecret", "buildId", "appVersion",
        "exactLookupKinds", "handoffKinds", "streamInfoFields", "verificationLevel", "controllerId", "challengeId",
        "qrHandle", "profileName", "afterId", "receiptIds", "leaseId", "occupancyRevision", "viewerRef", "profileId",
        "mediaRef", "nextRef", "positionMs", "audioLanguage", "subtitleLanguage", "sessionId", "itemId", "durationMs",
        "audioTrackId", "subtitleTrackId", "trackId", "trackRevision", "qualityId", "screenRevision", "lastRevision",
        "waitMs", "eventSeq", "commandId", "pendingId", "promptNonce", "localConsent", "observedAtMs", "transferRef",
        "mediaAccessId", "contentType", "videoId", "catalogId", "stationId", "programRef", "startUtcMs", "endUtcMs",
        "artworkUrl", "nextOffered", "nextDismissed", "expectedItemId", "expectedSessionId", "stateRevision",
        "targetControllerId", "previewUrl", "startMs", "guestGate", "ownerKind", "sourceMode", "profileIndex"
    ]
    output = CreateObject("roAssociativeArray")
    output.SetModeCaseSensitive()
    for each key in value
        correct = key
        lower = LCase(key)
        for each candidate in canonicalKeys
            if LCase(candidate) = lower
                correct = candidate
                exit for
            end if
        end for
        output[correct] = Connect_CanonicalBody(value[key])
    end for
    return output
end function

function Connect_Mutate(path as string, token as string, fields as object, timeoutMs as integer) as object
    body = { v: 1, requestId: Connect_NewId("rq") }
    if type(fields) = "roAssociativeArray" then body.Append(fields)
    return Connect_ApiCall("POST", path, token, body, timeoutMs)
end function

function Connect_AuthHeaders() as object
    return { apikey: Connect_AnonKey(), "Content-Type": "application/json" }
end function

function Connect_AnonymousToken() as object
    base = Connect_BackendBase()
    r = Http_Request("POST", base + "/auth/v1/signup", Connect_AuthHeaders(), { data: { tv_client: "roku" } }, 15000)
    if r.code <> 200
        r = Http_Request("POST", base + "/auth/v1/token?grant_type=anonymous", Connect_AuthHeaders(), {}, 15000)
    end if
    if r.code <> 200 or type(r.json) <> "roAssociativeArray"
        return { ok: false }
    end if
    access = Str_Of(r.json.access_token)
    if access = "" then
        return { ok: false }
    end if
    return { ok: true, access: access }
end function

function Connect_SignInStart() as object
    base = Connect_BackendBase()
    anon = Connect_AnonymousToken()
    if not anon.ok then return { ok: false, error: "The server did not start a TV sign-in." }
    nonce = Connect_NewId("nonce")
    headers = Connect_AuthHeaders()
    headers.Authorization = "Bearer " + anon.access
    body = { p_device_nonce: nonce, p_redirect_base_url: "https://roostertv.app/link", p_device_type: "tv", p_device_name: "Roku" }
    r = Http_Request("POST", base + "/rest/v1/rpc/start_device_login_session", headers, body, 15000)
    row = invalid
    if type(r.json) = "roArray" and r.json.Count() > 0 then row = r.json[0]
    if type(row) <> "roAssociativeArray"
        body = { p_device_nonce: nonce, p_redirect_base_url: "https://roostertv.app/link", p_device_name: "Roku" }
        r = Http_Request("POST", base + "/rest/v1/rpc/start_tv_login_session", headers, body, 15000)
        if type(r.json) = "roArray" and r.json.Count() > 0 then row = r.json[0]
        if type(r.json) = "roAssociativeArray" then row = r.json
    end if
    if type(row) <> "roAssociativeArray"
        return { ok: false, error: "The server does not support TV sign-in (" + ToInt(r.code, 0).ToStr() + ")." }
    end if
    code = Str_Of(row.device_code)
    if code = "" then code = Str_Of(row.code)
    userCode = Str_Of(row.user_code)
    if userCode = "" then userCode = code
    url = Str_Of(row.verification_uri_complete)
    if url = "" then url = Str_Of(row.qr_content)
    if url = "" then url = Str_Of(row.web_url)
    return { ok: true, code: code, userCode: userCode, url: url, nonce: nonce, anon: anon.access, interval: ToInt(row.poll_interval_seconds, 3) }
end function

function Connect_SignInPoll(code as string, nonce as string, anon as string) as object
    base = Connect_BackendBase()
    headers = Connect_AuthHeaders()
    headers.Authorization = "Bearer " + anon
    r = Http_Request("POST", base + "/rest/v1/rpc/poll_tv_login_session", headers, { p_code: code, p_device_nonce: nonce }, 15000)
    status = ""
    if type(r.json) = "roArray" and r.json.Count() > 0 then status = LCase(Str_Of(r.json[0].status))
    if status = "approved" or status = "completed" or status = "confirmed"
        x = Http_Request("POST", base + "/functions/v1/tv-logins-exchange", headers, { code: code, device_nonce: nonce }, 15000)
        if x.code = 200 and type(x.json) = "roAssociativeArray"
            access = Str_Of(x.json.access_token)
            if access = "" and type(x.json.session) = "roAssociativeArray" then access = Str_Of(x.json.session.access_token)
            refresh = Str_Of(x.json.refresh_token)
            if access <> ""
                email = ""
                if type(x.json.user) = "roAssociativeArray" then email = Str_Of(x.json.user.email)
                if email = "" and type(x.json.session) = "roAssociativeArray" and type(x.json.session.user) = "roAssociativeArray" then email = Str_Of(x.json.session.user.email)
                if email = ""
                    uh = Connect_AuthHeaders()
                    uh.Authorization = "Bearer " + access
                    u = Http_Request("GET", base + "/auth/v1/user", uh, invalid, 10000)
                    if u.code = 200 and type(u.json) = "roAssociativeArray" then email = Str_Of(u.json.email)
                end if
                Connect_SaveAccount(access, refresh, email)
                return { ok: true, status: "approved", email: email }
            end if
        end if
        return { ok: false, status: "failed", error: "The TV sign-in could not be completed." }
    end if
    if status = "expired" or status = "cancelled" or status = "rejected" then return { ok: false, status: "failed", error: "The sign-in code expired." }
    return { ok: true, status: "pending" }
end function

function Connect_RefreshAccount() as boolean
    auth = Connect_AccountAuth()
    if auth = invalid or Str_Of(auth.refresh) = "" then return false
    base = Connect_BackendBase()
    r = Http_Request("POST", base + "/auth/v1/token?grant_type=refresh_token", Connect_AuthHeaders(), { refresh_token: auth.refresh }, 15000)
    if r.code <> 200 or type(r.json) <> "roAssociativeArray" then return false
    access = Str_Of(r.json.access_token)
    if access = "" then return false
    refresh = Str_Of(r.json.refresh_token)
    if refresh = "" then refresh = auth.refresh
    Connect_SaveAccount(access, refresh, Str_Of(auth.email))
    return true
end function

' ---- Receiver protocol wrappers ----------------------------------------

function Connect_Capabilities() as object
    return {
        actions: ["setPlaying", "seekTo", "goLive", "stop", "showInfo", "dismissInfo", "cancelNext"],
        navigation: ["up", "down", "left", "right", "select", "back", "appHome"],
        exactLookupKinds: ["live", "movie", "episode"],
        handoffKinds: ["live", "movie", "episode", "catchup"],
        streamInfoFields: ["state", "positionMs", "durationMs", "audioTrackId", "subtitleTrackId"],
        verificationLevel: "roku-connect-v1"
    }
end function

function Connect_Open(foreground as boolean, anonymousOnly = false as boolean) as object
    proof = Connect_DeviceProof()
    product = Connect_Product()
    edition = "connect"
    if product = "full" then edition = "full"
    body = {
        v: 1, requestId: Connect_NewId("open"),
        installationId: proof.id, installationSecret: proof.secret,
        buildId: "roku-" + Str_Of(Connect_Manifest()["major_version"]) + "." + Str_Of(Connect_Manifest()["minor_version"]) + "." + Str_Of(Connect_Manifest()["build_version"]),
        platform: "roku", product: "roku-" + product, edition: edition,
        name: Connect_ReceiverName(), capabilities: Connect_Capabilities(), foreground: foreground,
        namespace: "roku-" + product
    }
    token = ""
    if not anonymousOnly then token = Connect_AccountToken()
    r = Connect_ApiCall("POST", "receivers/open", token, body, 15000)
    if not r.ok and r.status = 401 and token <> "" and Connect_RefreshAccount()
        r = Connect_ApiCall("POST", "receivers/open", Connect_AccountToken(), body, 15000)
    end if
    if not r.ok then return r
    res = r.result
    session = Connect_SaveSession(Str_Of(res.receiverId), Str_Of(res.generation), Str_Of(res.receiverToken), res.guestGate = true)
    if session.guestGate then Connect_SetGuestGate(true)
    return { transport: r.transport, status: r.status, ok: true, result: res, error: r.error, serverTimeMs: r.serverTimeMs, session: session }
end function

function Connect_ReceiverCall(mode as string, extra as object, timeoutMs as integer) as object
    session = Connect_Session()
    if session = invalid then return { ok: false, status: 0, transport: false, error: { code: "AUTH_REQUIRED", message: "Open the TV app again.", retryable: false, retryAfterMs: 0 }, result: invalid }
    fields = { receiverId: session.receiverId, generation: session.generation }
    if mode = "state/wait" then fields.Delete("generation")
    if type(extra) = "roAssociativeArray" then fields.Append(extra)
    r = Connect_Mutate(mode, session.token, fields, timeoutMs)
    ' Record the receiver session this request used. A late 401 from an older
    ' session (for example a poll sent before sign-in) must not end the current one.
    if type(r) = "roAssociativeArray" then r.sentSession = { receiverId: session.receiverId, generation: session.generation }
    if r.status = 401
        current = Connect_Session()
        if current <> invalid and Str_Of(current.generation) = Str_Of(session.generation) and Str_Of(current.token) = Str_Of(session.token)
            Connect_ForgetSession()
        end if
        r.error = { code: "AUTH_REQUIRED", message: "The TV connection expired. Reconnecting.", retryable: true, retryAfterMs: 1000 }
    end if
    return r
end function

function Connect_TaskEnvelope(r as dynamic, fallbackMessage as string) as object
    if type(r) <> "roAssociativeArray"
        return { ok: false, status: 0, transport: true, result: invalid, error: { code: "UNAVAILABLE", message: fallbackMessage, retryable: true, retryAfterMs: 2000 } }
    end if
    if r.DoesExist("result") or r.DoesExist("transport") then return r
    if r.ok = true
        return { ok: true, status: 0, transport: true, result: r, error: { code: "", message: "", retryable: false, retryAfterMs: 0 } }
    end if
    message = ""
    if IsStr(r.error) then message = r.error
    if message = "" then message = fallbackMessage
    return { ok: false, status: 0, transport: true, result: invalid, error: { code: "UNAVAILABLE", message: message, retryable: true, retryAfterMs: 2000 } }
end function

function Connect_DispatchTask(mode as string, params as object) as object
    if type(params) <> "roAssociativeArray" then params = {}
    timeoutMs = ToInt(params.timeoutMs, 15000)
    if mode = "open" then return Connect_Open(params.foreground <> false, params.anonymous = true)
    if mode = "signInStart" then return Connect_TaskEnvelope(Connect_SignInStart(), "The server did not start a TV sign-in.")
    if mode = "signInPoll" then return Connect_TaskEnvelope(Connect_SignInPoll(Str_Of(params.code), Str_Of(params.nonce), Str_Of(params.anon)), "The TV sign-in failed.")
    if mode = "heartbeat" then
        heartbeat = Connect_ReceiverCall("receivers/heartbeat", { foreground: params.foreground <> false }, 10000)
        if heartbeat.ok = true
            stateResult = Connect_ReceiverCall("state/wait", { lastRevision: 0, waitMs: 0 }, 5000)
            if stateResult.ok = true and type(stateResult.result) = "roAssociativeArray" then heartbeat.result.snapshot = stateResult.result.snapshot
        end if
        return heartbeat
    end if
    if mode = "close" then
        session = Connect_Session()
        if session = invalid then return { ok: true, status: 0, transport: false, result: { closed: true } }
        r = Connect_Mutate("receivers/close", session.token, { receiverId: session.receiverId, generation: session.generation }, 4000)
        Connect_ForgetSession()
        return r
    end if
    if mode = "issueChallenge" then return Connect_ReceiverCall("challenges", {}, timeoutMs)
    if mode = "cancelChallenge" then return Connect_ReceiverCall("challenges/cancel", {}, timeoutMs)
    if mode = "inboxWait" then
        return Connect_ReceiverCall("inbox/wait", { cursor: ToInt(params.cursor, 0), waitMs: ToInt(params.waitMs, 20000) }, ToInt(params.waitMs, 20000) + 5000)
    end if
    if mode = "ack" then
        return Connect_ReceiverCall("inbox/ack", { cursor: ToInt(params.cursor, 0), results: params.results }, 10000)
    end if
    if mode = "decision" then
        return Connect_ReceiverCall("decisions", {
            pendingId: Str_Of(params.pendingId), purpose: Str_Of(params.purpose),
            decision: Str_Of(params.decision), occupancyRevision: ToInt(params.occupancyRevision, 0),
            promptNonce: Str_Of(params.promptNonce)
        }, timeoutMs)
    end if
    if mode = "mediaRedeem" then
        return Connect_ReceiverCall("media/redeem", {
            sessionId: Str_Of(params.sessionId), itemId: Str_Of(params.itemId), transferRef: Str_Of(params.transferRef)
        }, timeoutMs)
    end if
    if mode = "mediaRefresh" then
        return Connect_ReceiverCall("media/refresh", {
            sessionId: Str_Of(params.sessionId), itemId: Str_Of(params.itemId), mediaAccessId: Str_Of(params.mediaAccessId)
        }, timeoutMs)
    end if
    if mode = "event" then
        fields = {
            sessionId: Str_Of(params.sessionId), itemId: Str_Of(params.itemId),
            eventSeq: ToInt(params.eventSeq, 0), state: Str_Of(params.state),
            event: Str_Of(params.event), observedAtMs: Connect_Num(params.observedAtMs, 0),
            positionMs: Connect_Num(params.positionMs, 0)
        }
        if params.DoesExist("durationMs") and params.durationMs <> invalid then fields["durationMs"] = Connect_Num(params.durationMs, 0)
        if params.DoesExist("seekable") then fields["seekable"] = (params.seekable = true)
        if params.DoesExist("appliedCommandId") and Str_Of(params.appliedCommandId) <> "" then fields["appliedCommandId"] = Str_Of(params.appliedCommandId)
        if params.DoesExist("trackRevision") then fields["trackRevision"] = ToInt(params.trackRevision, 0)
        if params.DoesExist("audioTrackId") and params.audioTrackId <> invalid then fields["audioTrackId"] = Str_Of(params.audioTrackId)
        if params.DoesExist("subtitleTrackId") and params.subtitleTrackId <> invalid then fields["subtitleTrackId"] = Str_Of(params.subtitleTrackId)
        if params.DoesExist("profileId") and ToInt(params.profileId, 0) > 0 then fields["profileId"] = ToInt(params.profileId, 0)
        return Connect_ReceiverCall("events", fields, timeoutMs)
    end if
    if mode = "end" then
        fields = { reason: Str_Of(params.reason) }
        if Str_Of(params.sessionId) <> "" then fields["sessionId"] = Str_Of(params.sessionId)
        if Str_Of(params.itemId) <> "" then fields["itemId"] = Str_Of(params.itemId)
        if type(params.final) = "roAssociativeArray" then fields["final"] = params.final
        return Connect_ReceiverCall("sessions/end", fields, timeoutMs)
    end if
    if mode = "advance" then
        consent = false
        if params.localConsent = true then consent = true
        fields = {
            sessionId: Str_Of(params.sessionId), itemId: Str_Of(params.itemId),
            nextRef: Str_Of(params.nextRef), successor: params.successor,
            localConsent: consent
        }
        if not consent
            intent = Connect_ReceiverCall("sessions/advance-intent", { sessionId: fields.sessionId, itemId: fields.itemId, nextRef: fields.nextRef }, 5000)
            if intent.ok <> true then return intent
            confirmed = false
            for attempt = 0 to 12
                stateResult = Connect_ReceiverCall("state/wait", { lastRevision: 0, waitMs: 0 }, 3000)
                if stateResult.ok <> true then return stateResult
                current = stateResult.result.snapshot.current
                if type(current) <> "roAssociativeArray" then exit for
                if current.autoplaySuspended = true or current.itemId <> fields.itemId then exit for
                if type(current.advanceIntent) = "roAssociativeArray"
                    if current.advanceIntent.intentId = intent.result.intentId and current.advanceIntent.confirmed = true
                        confirmed = true
                        fields.intentId = intent.result.intentId
                        exit for
                    end if
                end if
                sleep(250)
            end for
            if not confirmed then return { ok: false, result: invalid, error: { code: "LOCAL_DECISION_REQUIRED", message: "Phone unavailable. Choose Play next on the TV.", retryable: false } }
        end if
        return Connect_ReceiverCall("sessions/advance", fields, timeoutMs)
    end if
    if mode = "revokeGuest" then return Connect_ReceiverCall("access/revoke", { scope: "guest" }, timeoutMs)
    if mode = "revokeReceiver" then return Connect_ReceiverCall("access/revoke", { scope: "receiver" }, timeoutMs)
    return { ok: false, status: 0, transport: false, result: invalid, error: { code: "INVALID_REQUEST", message: "Unknown Connect task.", retryable: false, retryAfterMs: 0 } }
end function

' ---- Local exact lookup for Play using TV --------------------------------
'
' The lightweight receiver never downloads or walks a playlist. It accepts a
' pre-existing indexed mapping stored under the account setup (canonical key to
' one authorized stream) or reports NO_EXACT_MATCH so the phone can offer
' Send this stream without an automatic switch.

function Connect_ContentKey(content as object) as string
    if type(content) <> "roAssociativeArray" then return ""
    kind = LCase(Str_Of(content.kind))
    if kind = "live"
        return "live|" + Str_Of(content.stationId) + "|" + Str_Of(content.region) + "|" + Str_Of(content.feed)
    end if
    if kind = "episode"
        return "episode|" + Str_Of(content.catalogId) + "|" + Str_Of(content.videoId) + "|" + ToInt(content.season, 0).ToStr() + "|" + ToInt(content.episode, 0).ToStr()
    end if
    if kind = "catchup"
        return "catchup|" + Str_Of(content.stationId) + "|" + Str_Of(content.programRef) + "|" + ToInt(content.startUtcMs, 0).ToStr() + "|" + ToInt(content.endUtcMs, 0).ToStr()
    end if
    if kind = "movie"
        return "movie|" + Str_Of(content.catalogId) + "|" + Str_Of(content.videoId)
    end if
    return ""
end function

function Connect_ValidExactId(value as dynamic, maxLen as integer) as boolean
    if not IsStr(value) then return false
    s = Str_Of(value)
    if s = "" or Len(s) > maxLen then return false
    for i = 1 to Len(s)
        code = Asc(Mid(s, i, 1))
        if code < 33 or code = 127 then return false
    end for
    return true
end function

function Connect_ValidContentKey(key as string) as boolean
    parts = key.Split("|")
    if parts.Count() < 3 then return false
    kind = parts[0]
    if kind = "live"
        if parts.Count() <> 4 then return false
        return Connect_ValidExactId(parts[1], 128) and Len(parts[2]) <= 96 and Len(parts[3]) <= 96
    end if
    if kind = "episode"
        if parts.Count() <> 5 then return false
        if not Connect_ValidExactId(parts[1], 200) or not Connect_ValidExactId(parts[2], 200) then return false
        if not IsIntLike(parts[3]) or not IsIntLike(parts[4]) then return false
        return Val(parts[3]) >= 0 and Val(parts[4]) >= 0
    end if
    if kind = "movie"
        if parts.Count() <> 3 then return false
        return Connect_ValidExactId(parts[1], 200) and Connect_ValidExactId(parts[2], 200)
    end if
    if kind = "catchup"
        if parts.Count() <> 5 then return false
        if not Connect_ValidExactId(parts[1], 128) or not Connect_ValidExactId(parts[2], 160) then return false
        if not IsIntLike(parts[3]) or not IsIntLike(parts[4]) then return false
        startMs = Val(parts[3])
        endMs = Val(parts[4])
        return startMs > 0 and endMs > startMs
    end if
    return false
end function

function IsIntLike(value as string) as boolean
    if value = "" or Len(value) > 16 then return false
    for i = 1 to Len(value)
        ch = Mid(value, i, 1)
        if ch < "0" or ch > "9" then return false
    end for
    return true
end function

function Connect_ValidExactUrl(url as string) as boolean
    if Len(url) < 9 or Len(url) > 2048 then return false
    if LCase(Left(url, 8)) <> "https://" then return false
    for i = 1 to Len(url)
        code = Asc(Mid(url, i, 1))
        if code <= 32 or code = 127 then return false
    end for
    at = Instr(1, url, "@")
    slash = Instr(9, url, "/")
    if at > 0 and (slash = 0 or at < slash) then return false
    return true
end function

function Connect_ValidExactContentType(value as string) as string
    ct = LCase(value.Trim())
    allowed = ["", "hls", "file", "mp4", "mkv", "mpegurl", "application/vnd.apple.mpegurl", "application/x-mpegurl", "video/mp4", "video/x-matroska"]
    for each item in allowed
        if ct = item then return ct
    end for
    return invalid
end function

function Connect_CleanTitle(value as dynamic) as string
    if not IsStr(value) then return ""
    raw = Str_Of(value)
    out = ""
    for i = 1 to Len(raw)
        code = Asc(Mid(raw, i, 1))
        if code >= 32 and code <> 127 then out = out + Mid(raw, i, 1)
    end for
    return Left(out.Trim(), 120)
end function

function Connect_ValidateExactMapping(key as string, entry as dynamic, atMs as double) as object
    if not Connect_ValidContentKey(key) or type(entry) <> "roAssociativeArray" then return { ok: false }
    allowed = { url: true, contentType: true, title: true, expiresAtMs: true }
    for each field in entry
        if not allowed.DoesExist(Str_Of(field)) then return { ok: false }
    end for
    if not IsStr(entry.url) then return { ok: false }
    url = entry.url.Trim()
    if not Connect_ValidExactUrl(url) then return { ok: false }
    contentType = "hls"
    if entry.DoesExist("contentType") and entry.contentType <> invalid
        checked = Connect_ValidExactContentType(Str_Of(entry.contentType))
        if checked = invalid then return { ok: false }
        if checked <> "" then contentType = checked
    end if
    if entry.DoesExist("expiresAtMs") and entry.expiresAtMs <> invalid
        expiresAtMs = Connect_Num(entry.expiresAtMs, 0)
        if expiresAtMs <= 0 or expiresAtMs <= atMs then return { ok: false }
    end if
    return { ok: true, url: url, contentType: contentType, title: Connect_CleanTitle(entry.title) }
end function

function Connect_ValidExactTable(raw as dynamic, atMs as double) as object
    table = {}
    count = 0
    if type(raw) = "roAssociativeArray"
        for each key in raw
            if count < 500
                checked = Connect_ValidateExactMapping(Str_Of(key), raw[key], atMs)
                if checked.ok
                    table[Str_Of(key)] = checked
                    count = count + 1
                end if
            end if
        end for
    else if type(raw) = "roArray"
        seen = {}
        allowedItem = { content: true, url: true, contentType: true, title: true, expiresAtMs: true }
        for each item in raw
            if count < 500 and type(item) = "roAssociativeArray" and type(item.content) = "roAssociativeArray"
                validShape = true
                for each field in item
                    if not allowedItem.DoesExist(Str_Of(field)) then validShape = false
                end for
                key = Connect_ContentKey(item.content)
                if validShape and key <> "" and not seen.DoesExist(key)
                    seen[key] = true
                    entry = { url: item.url, contentType: item.contentType, title: item.title }
                    if item.DoesExist("expiresAtMs") then entry.expiresAtMs = item.expiresAtMs
                    checked = Connect_ValidateExactMapping(key, entry, atMs)
                    if checked.ok
                        table[key] = checked
                        count = count + 1
                    end if
                end if
            end if
        end for
    end if
    return table
end function

function Connect_LocalExact(content as object) as object
    key = Connect_ContentKey(content)
    if key = "" or not Connect_ValidContentKey(key) then return { ok: false, code: "NO_EXACT_MATCH" }
    raw = Connect_RegRead("exactMappings")
    if raw = invalid then raw = Connect_RegRead("exactIndex")
    table = Connect_ValidExactTable(raw, Connect_NowMs())
    hit = table[key]
    if type(hit) <> "roAssociativeArray" then return { ok: false, code: "NO_EXACT_MATCH" }
    return { ok: true, url: hit.url, contentType: hit.contentType, title: hit.title }
end function

' ---- Local account/profile selection helpers ------------------------------

function Connect_LocalProfiles() as object
    out = []
    raw = Connect_RegRead("localProfiles")
    if type(raw) <> "roArray" or raw.Count() > 16 then return out
    for each p in raw
        if type(p) = "roAssociativeArray"
            id = Left(Str_Of(p.id).Trim(), 64)
            name = Connect_CleanTitle(p.name)
            if name = "" then name = Left(Str_Of(p.name).Trim(), 64)
            if id <> "" and name <> ""
                rawIndex = invalid
                if p.DoesExist("profileIndex") then rawIndex = p.profileIndex
                if rawIndex = invalid and p.DoesExist("index") then rawIndex = p.index
                if rawIndex = invalid and p.DoesExist("profileId") then rawIndex = p.profileId
                profileIndex = Connect_ParseProfileIndex(rawIndex)
                if profileIndex = 0 and IsStr(p.id) then profileIndex = Connect_ParseProfileIndex(p.id)
                profile = {
                    id: id, name: name, pinEnabled: p.pinEnabled = true,
                    autoplay: p.autoplay = true or LCase(Str_Of(p.autoplay)) = "true",
                    active: p.active = true or LCase(Str_Of(p.active)) = "true",
                    profileIndex: profileIndex
                }
                if IsStr(p.pinHash) and p.pinHash.Trim() <> "" then profile.pinHash = LCase(p.pinHash.Trim())
                if IsStr(p.pin) and p.pin.Trim() <> "" then profile.pin = p.pin.Trim()
                out.Push(profile)
            end if
        end if
    end for
    return out
end function

function Connect_ParseProfileIndex(raw as dynamic) as integer
    if raw = invalid then return 0
    s = Str_Of(raw).Trim()
    if s = "" or Len(s) > 6 then return 0
    for i = 1 to Len(s)
        ch = Mid(s, i, 1)
        if ch < "0" or ch > "9" then return 0
    end for
    value = ToInt(s, 0)
    if value < 1 or value > 100000 then return 0
    return value
end function

function Connect_FindLocalProfile(profileId as dynamic) as dynamic
    target = Str_Of(profileId).Trim()
    if target = "" then return invalid
    for each p in Connect_LocalProfiles()
        if Str_Of(p.id).Trim() = target then return p
    end for
    return invalid
end function

function Connect_ActiveLocalProfile() as dynamic
    ' After a phone disconnects or a guest session ends, the TV stays on the neutral guest
    ' screen and must not keep using any profile until a profile is chosen on the TV.
    if Connect_GuestGate() then return invalid
    profiles = Connect_LocalProfiles()
    if profiles.Count() = 0 then return invalid
    for each p in profiles
        if p.active then return p
    end for
    if profiles.Count() = 1 then return profiles[0]
    return invalid
end function

function Connect_LocalProfileEventId() as dynamic
    profile = Connect_ActiveLocalProfile()
    if profile = invalid then return invalid
    if type(profile) = "roAssociativeArray" and profile.profileIndex > 0 then return profile.profileIndex
    return invalid
end function

function Connect_NextAutoAllowed() as boolean
    profile = Connect_ActiveLocalProfile()
    if profile = invalid then return false
    return profile.autoplay = true
end function

function Connect_HasLocalPin(profile as object) as boolean
    if type(profile) <> "roAssociativeArray" then return false
    return (IsStr(profile.pinHash) and profile.pinHash <> "") or (IsStr(profile.pin) and profile.pin <> "")
end function

function Connect_HashPin(pin as string) as string
    digest = CreateObject("roEVPDigest")
    if digest = invalid then return ""
    digest.Setup("sha256")
    return LCase(Str_Of(digest.Process(pin)))
end function

function Connect_VerifyLocalPin(profile as object, pin as string) as boolean
    if type(profile) <> "roAssociativeArray" then return false
    clean = ""
    for i = 1 to Len(pin)
        ch = Mid(pin, i, 1)
        if ch >= "0" and ch <= "9" then clean = clean + ch
    end for
    if Len(clean) < 4 or Len(clean) > 8 then return false
    if IsStr(profile.pinHash) and profile.pinHash <> ""
        hash = Connect_HashPin(clean)
        return hash <> "" and LCase(profile.pinHash) = hash
    end if
    if IsStr(profile.pin) and profile.pin <> "" then return clean = profile.pin
    return false
end function

' ---- Small shared helpers ----------------------------------------------

function Connect_FormatCode(code as string) as string
    digits = ""
    for i = 1 to Len(code)
        ch = Mid(code, i, 1)
        if ch >= "0" and ch <= "9" then digits = digits + ch
    end for
    if Len(digits) = 8 then return Left(digits, 4) + " " + Mid(digits, 5, 4)
    return digits
end function

function Connect_Seconds(ms as dynamic) as double
    return Connect_Num(ms, 0) / 1000.0#
end function

function Connect_Millis(seconds as dynamic) as double
    if seconds = invalid then return 0
    return seconds * 1000.0# + 0.5
end function

function Connect_Num(v as dynamic, fallback as double) as double
    if v = invalid then return fallback
    if IsStr(v)
        if v.Trim() = "" then return fallback
        return Val(v.Trim())
    end if
    if GetInterface(v, "ifDouble") <> invalid then return v
    if GetInterface(v, "ifFloat") <> invalid then return v * 1.0#
    if IsBool(v) then return fallback
    if GetInterface(v, "ifInt") <> invalid then return v * 1.0#
    if GetInterface(v, "ifLongInt") <> invalid then return v * 1.0#
    return fallback
end function

function Connect_NowMs() as double
    ' 1000.0# is a Double literal. A plain 1000.0 is a 32-bit Float and loses
    ' precision at epoch milliseconds (about 131 s steps at current dates).
    sec = CreateObject("roDateTime").AsSeconds()
    return sec * 1000.0#
end function

function Connect_Message(result as object) as string
    if type(result) <> "roAssociativeArray" then return "Try again."
    err = result.error
    if type(err) = "roAssociativeArray" and Str_Of(err.message) <> "" then return Str_Of(err.message)
    return "Try again."
end function
