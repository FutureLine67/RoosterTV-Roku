' Profile-owned channel favorites. Runs in IptvTask, never on the screen thread.

function Rs_FavoriteHash(value as string) as string
    digest = CreateObject("roEVPDigest")
    digest.Setup("sha256")
    bytes = CreateObject("roByteArray")
    bytes.FromAsciiString(value)
    return LCase(Str_Of(digest.Process(bytes)))
end function

function Rs_FavoriteSourceId(owner as string, localId as string) as string
    raw = Rs_FavoriteHash("roostertv-source-v1" + Chr(10) + owner + Chr(10) + localId)
    if Len(raw) < 32 then return ""
    return Left(raw, 8) + "-" + Mid(raw, 9, 4) + "-5" + Mid(raw, 14, 3) + "-8" + Mid(raw, 18, 3) + "-" + Mid(raw, 21, 12)
end function

function Rs_FavoriteIdentity(value as string) as string
    clean = CreateObject("roRegex", "\s+", "").ReplaceAll(LCase(value.Trim()), " ")
    return clean
end function

function Rs_FavoriteBindings(owner as string) as object
    out = {}
    valid = CreateObject("roRegex", "^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$", "")
    for each lst in Iptv_Lists()
        acct = Str_Of(lst.acct)
        if acct <> "" and Bool_Of(lst.on, true)
            fallback = Rs_FavoriteSourceId(owner, acct)
            candidate = Str_Of(lst.favoriteSourceId)
            if not valid.IsMatch(candidate) then candidate = fallback
            for each id in [candidate, fallback]
                if id <> "" and out[Str_Of(lst.id)] = invalid
                    reply = Rs_Call("POST", "/functions/v1/livetv-cloud/v1/favorite-sources", { sourceId: id, displayName: Left(Str_Of(lst.name), 120) })
                    if reply.code = 200 then out[Str_Of(lst.id)] = id
                end if
            end for
        end if
    end for
    return out
end function

function Rs_FavoriteChannelMap(rows as string, bindings as object) as object
    candidates = []
    counts = {}
    for each line in rows.Split(Chr(10))
        if line <> ""
            fields = line.Split(Chr(9))
            if fields.Count() >= 8
                key = Str_Of(fields[0])
                separator = Instr(1, key, ":")
                if separator > 1
                    source = bindings[Left(key, separator - 1)]
                    if IsStr(source) and source <> ""
                        guide = Rs_FavoriteIdentity(Str_Of(fields[7]))
                        name = Rs_FavoriteIdentity(Str_Of(fields[1]))
                        identity = ""
                        if guide <> ""
                            identity = "guide:" + guide
                        else if name <> ""
                            identity = "name:" + name
                        end if
                        if identity <> ""
                            countKey = source + "|" + identity
                            counts[countKey] = ToInt(counts[countKey], 0) + 1
                            candidates.Push({ key: key, source: source, identity: identity, countKey: countKey })
                        end if
                    end if
                end if
            end if
        end if
    end for
    byKey = {}
    byWire = {}
    for each row in candidates
        if ToInt(counts[row.countKey], 0) = 1
            digest = Rs_FavoriteHash("roostertv-channel-v1" + Chr(10) + row.identity)
            if Len(digest) = 64
                wire = row.source + "|" + digest
                byKey[row.key] = { source: row.source, digest: digest, wire: wire }
                byWire[wire] = row.key
            end if
        end if
    end for
    return { byKey: byKey, byWire: byWire }
end function

function Rs_FavoriteSync(rows = "" as string) as object
    if not Rs_SignedIn() then return { ok: false, changed: false }
    owner = Rs_FavoriteOwner()
    if owner = "" then return { ok: false, changed: false }
    pid = Rs_ProfileIndex()
    localProfileId = St_ActiveProfile().id
    localProfileUuid = Str_Of(St_ActiveProfile().uuid)
    if localProfileUuid = "" then return { ok: false, changed: false }
    if rows = "" then rows = ReadAsciiFile("cachefs:/iptv_rows_" + localProfileId + ".txt")
    if rows = "" then return { ok: false, changed: false }
    profile = Rs_Call("GET", "/functions/v1/livetv-cloud/v1/favorite-profile?index=" + pid.ToStr(), invalid)
    data = Rs_Json(profile)
    if profile.code <> 200 or type(data) <> "roAssociativeArray" then return { ok: false, changed: false }
    profileId = Str_Of(data.profileId)
    if profileId = "" or profileId <> localProfileUuid or Rs_FavoriteOwner() <> owner then return { ok: false, changed: false }
    bindings = Rs_FavoriteBindings(owner)
    mapped = Rs_FavoriteChannelMap(rows, bindings)
    queue = St_FavoriteQueueRead()
    if type(queue) <> "roArray" then return { ok: false, changed: false }
    ack = []
    rebase = []
    for each edit in queue
        if Str_Of(edit.owner) = owner and Str_Of(edit.profileUuid) = profileId and Str_Of(edit.localProfileId) = localProfileId
            channel = mapped.byKey[Str_Of(edit.key)]
            if type(channel) = "roAssociativeArray"
                query = "?profileId=" + profileId + "&sourceId=" + channel.source + "&channelDigest=" + channel.digest
                current = Rs_Call("GET", "/functions/v1/livetv-cloud/v1/favorite-state/item" + query, invalid)
                item = Rs_Json(current)
                if current.code = 200 and type(item) = "roAssociativeArray"
                    desired = Bool_Of(edit.favorite, false)
                    saved = Bool_Of(item.favorite, false) = desired
                    if not saved
                        write = Rs_Call("POST", "/functions/v1/livetv-cloud/v1/favorite-operations", { profileId: profileId, operationId: Str_Of(edit.operationId), sourceId: channel.source, channelDigest: channel.digest, favorite: desired, expectedRevision: ToInt(item.revision, 0) })
                        saved = write.code = 200
                        if write.code = 409 then rebase.Push(Str_Of(edit.operationId))
                    end if
                    if saved then ack.Push(Str_Of(edit.operationId))
                end if
            end if
        end if
    end for
    if Rs_FavoriteOwner() <> owner then return { ok: false, changed: false }
    remote = {}
    cursor = 0
    for pageNumber = 1 to 100
        reply = Rs_Call("GET", "/functions/v1/livetv-cloud/v1/favorite-state?profileId=" + profileId + "&since=" + cursor.ToStr(), invalid)
        page = Rs_Json(reply)
        if reply.code <> 200 or type(page) <> "roAssociativeArray" then return { ok: false, changed: false }
        if type(page.items) = "roArray"
            for each item in page.items
                wire = Str_Of(item.source_id) + "|" + Str_Of(item.channel_digest)
                key = mapped.byWire[wire]
                if IsStr(key) and key <> "" then remote[key] = Bool_Of(item.favorite, false)
            end for
        end if
        if not Bool_Of(page.hasMore, false) then exit for
        nextCursor = ToInt(page.nextCursor, cursor)
        if nextCursor <= cursor then return { ok: false, changed: false }
        cursor = nextCursor
    end for
    if Bool_Of(page.hasMore, false) then return { ok: false, changed: false }
    stored = St_Get("iptvFavs_" + localProfileId, [])
    if type(stored) <> "roArray" then stored = []
    legacy = []
    for each key in stored
        if mapped.byKey[key] <> invalid and not remote.DoesExist(key) then legacy.Push(key)
    end for
    if Rs_FavoriteOwner() <> owner or Rs_ProfileIndex() <> pid or St_ActiveProfile().id <> localProfileId or Str_Of(St_ActiveProfile().uuid) <> profileId then return { ok: false, changed: false }
    return { ok: true, owner: owner, profile: pid, profileUuid: profileId, localProfileId: localProfileId, remote: remote, ack: ack, rebase: rebase, legacy: legacy }
end function
