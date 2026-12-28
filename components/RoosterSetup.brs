' Live TV setup sync, the same contract the Android TV and mobile apps use.
'
' One saved setup per account (livetv-cloud). Every value is wrapped as
' {t: "s"|"str"|"b"|"i"|"l", v: ...}, and per-profile keys get a "_pN" suffix
' (profile 1 uses the bare key). This file reads and writes the keys the Roku
' app can show, and leaves every other key in the saved copy untouched, so the
' calendar, settings and playlist data written by other apps survive.
'
' Keys this build syncs with a profile scope:
'   favorites          channel keys, as a JSON string (the same as Android)
'   hidden_channels    hidden channel keys, as a string set
'   hidden_groups      hidden group names, as a string set
'
' sports_mine is read from the setup by Rs_SportsTeams and written only by
' Rs_SportsSet (components/Rooster.brs). This file never writes it, so a single
' owner keeps the follow list consistent.

function Rs_SetupName(base as string) as string
    idx = Rs_ProfileIndex()
    if idx > 1 then return base + "_p" + idx.ToStr()
    return base
end function

function Rs_DirtyFlag() as string
    return "rsSetupDirty_" + Rs_ProfileIndex().ToStr()
end function

sub Rs_SetupDirty()
    St_Set(Rs_DirtyFlag(), true)
end sub

function Rs_WrapSet(values as object) as object
    return { t: "s", v: values }
end function

function Rs_WrapStr(text as string) as object
    return { t: "str", v: text }
end function

function Rs_UnwrapArray(value as dynamic) as dynamic
    if type(value) = "roAssociativeArray" and value.DoesExist("v") then value = value.v
    if type(value) = "roArray" then return value
    if IsStr(value) then
        if Str_Of(value) = "" then return []
        parsed = ParseJson(value)
        if type(parsed) = "roArray" then return parsed
        if type(parsed) = "roAssociativeArray" and type(parsed.teams) = "roArray" then return parsed.teams
    end if
    return invalid
end function

function Rs_MapKeys(map as object) as object
    out = []
    if type(map) = "roAssociativeArray" then
        for each key in map
            out.Push(Str_Of(key))
        end for
    else if type(map) = "roArray" then
        for each key in map
            out.Push(Str_Of(key))
        end for
    end if
    return out
end function

function Rs_MapOf(keys as object) as object
    out = {}
    if type(keys) = "roArray" then
        for each key in keys
            out[Str_Of(key)] = true
        end for
    end if
    return out
end function

' This device's values for the synced keys, in the wrapper the setup expects.
function Rs_LocalSyncParts() as object
    pid = Str_Of(St_ActiveProfile().id)
    favs = St_Get("iptvFavs_" + pid, invalid)
    if type(favs) <> "roArray" then favs = []
    parts = {}
    parts[Rs_SetupName("favorites")] = Rs_WrapStr(FormatJson(favs))
    parts[Rs_SetupName("hidden_channels")] = Rs_WrapSet(Rs_MapKeys(Iptv_Store("Hidden")))
    parts[Rs_SetupName("hidden_groups")] = Rs_WrapSet(Rs_MapKeys(Iptv_Store("HiddenGroups")))
    ' sports_mine is NOT written here. Rs_SportsSet owns that key: it is the only
    ' writer, so a follow change and a setup sync can never write it twice.

    ' Always-synced key: the same parental PIN as the Android TV and mobile apps.
    parts["parental_pin"] = Rs_WrapStr(Str_Of(Iptv_Prefs().pin))
    return parts
end function

' The access token subject scopes offline edits. The server still verifies the JWT
' when they are replayed; decoding it here never grants authority.
function Rs_FavoriteOwner() as string
    token = Str_Of(Rs_Integ().nuvioAccess)
    pieces = token.Split(".")
    if pieces.Count() < 2 then return ""
    encoded = pieces[1].Replace("-", "+").Replace("_", "/")
    while Len(encoded) mod 4 <> 0
        encoded = encoded + "="
    end while
    bytes = CreateObject("roByteArray")
    bytes.FromBase64String(encoded)
    payload = ParseJson(bytes.ToAsciiString())
    if type(payload) <> "roAssociativeArray" then return ""
    return Str_Of(payload.sub)
end function

function Rs_FavoriteAccountSource(key as string) as boolean
    separator = Instr(1, key, ":")
    if separator < 2 then return false
    localSource = Left(key, separator - 1)
    for each lst in Iptv_Lists()
        if Str_Of(lst.id) = localSource and Str_Of(lst.acct) <> "" then return true
    end for
    return false
end function

function Rs_FavoriteQueue(key as string, favorite as boolean) as boolean
    owner = Rs_FavoriteOwner()
    if owner = "" or key = "" then return false
    activeProfile = St_ActiveProfile()
    profileUuid = Str_Of(activeProfile.uuid)
    if profileUuid = "" then return false
    if not Rs_FavoriteAccountSource(key) then return false
    list = St_FavoriteQueueRead()
    if type(list) <> "roArray" then return false
    pid = Rs_ProfileIndex()
    localProfileId = Str_Of(activeProfile.id)
    nextList = []
    for each edit in list
        if type(edit) <> "roAssociativeArray" then return false
        if not (Str_Of(edit.owner) = owner and Str_Of(edit.profileUuid) = profileUuid and Str_Of(edit.key) = key) then nextList.Push(edit)
    end for
    if nextList.Count() >= 5000 then return false
    nextList.Push({ owner: owner, profile: pid, profileUuid: profileUuid, localProfileId: localProfileId, key: key, favorite: favorite, operationId: CreateObject("roDeviceInfo").GetRandomUUID() })
    return St_FavoriteQueueWrite(nextList)
end function

' Apply the task's confirmed operations on the screen thread, alongside remote key
' presses, so a new favorite edit cannot be lost by an older background result.
function Rs_FavoriteApply(answer as object) as boolean
    if type(answer) <> "roAssociativeArray" or not Bool_Of(answer.ok, false) then return false
    owner = Rs_FavoriteOwner()
    pid = Rs_ProfileIndex()
    localId = St_ActiveProfile().id
    profileUuid = Str_Of(St_ActiveProfile().uuid)
    if owner = "" or owner <> Str_Of(answer.owner) or pid <> ToInt(answer.profile, 0) or localId <> Str_Of(answer.localProfileId) or profileUuid <> Str_Of(answer.profileUuid) then return false
    remote = answer.remote
    if type(remote) <> "roAssociativeArray" then return false
    if not St_FavoriteMarkSynced(profileUuid) then return false
    queue = St_FavoriteQueueRead()
    if type(queue) <> "roArray" then return false
    acked = {}
    rebased = {}
    if type(answer.ack) = "roArray"
        for each id in answer.ack
            acked[Str_Of(id)] = true
        end for
    end if
    if type(answer.rebase) = "roArray"
        for each id in answer.rebase
            rebased[Str_Of(id)] = true
        end for
    end if
    nextQueue = []
    queueChanged = false
    for each edit in queue
        if type(edit) <> "roAssociativeArray" then return false
        if Str_Of(edit.owner) = owner and Str_Of(edit.profileUuid) = profileUuid
            id = Str_Of(edit.operationId)
            if acked.DoesExist(id)
                queueChanged = true
            else
                if rebased.DoesExist(id)
                    edit.operationId = CreateObject("roDeviceInfo").GetRandomUUID()
                    queueChanged = true
                end if
                nextQueue.Push(edit)
            end if
        else
            nextQueue.Push(edit)
        end if
    end for
    if queueChanged
        if not St_FavoriteQueueWrite(nextQueue) then return false
    end if
    pending = {}
    for each edit in nextQueue
        if Str_Of(edit.owner) = owner and Str_Of(edit.profileUuid) = profileUuid then pending[Str_Of(edit.key)] = Bool_Of(edit.favorite, false)
    end for
    current = St_Get("iptvFavs_" + localId, [])
    if type(current) <> "roArray" then current = []
    if type(answer.legacy) = "roArray"
        for each key in answer.legacy
            key = Str_Of(key)
            if key <> "" and not pending.DoesExist(key) and not remote.DoesExist(key)
                for each saved in current
                    if saved = key
                        if Rs_FavoriteQueue(key, true) then pending[key] = true
                        exit for
                    end if
                end for
            end if
        end for
    end if
    before = FormatJson(current)
    kept = []
    seen = {}
    for each key in current
        keep = true
        if remote.DoesExist(key) then keep = Bool_Of(remote[key], false)
        if pending.DoesExist(key) then keep = Bool_Of(pending[key], false)
        if not seen.DoesExist(key) and keep
            kept.Push(key)
            seen[key] = true
        end if
    end for
    for each key in remote
        keep = Bool_Of(remote[key], false)
        if pending.DoesExist(key) then keep = Bool_Of(pending[key], false)
        if keep and not seen.DoesExist(key)
            kept.Push(key)
            seen[key] = true
        end if
    end for
    for each key in pending
        if Bool_Of(pending[key], false) and not seen.DoesExist(key)
            kept.Push(key)
            seen[key] = true
        end if
    end for
    changed = FormatJson(kept) <> before
    if changed
        St_Set("iptvFavs_" + localId, kept)
        if FormatJson(St_Get("iptvFavs_" + localId, [])) <> FormatJson(kept) then return false
        Rs_SetupDirty()
    end if
    return changed
end function

' Put the saved values into this device's stores.
sub Rs_ApplySyncParts(parts as object)
    pid = Str_Of(St_ActiveProfile().id)
    favKey = Rs_SetupName("favorites")
    if parts.DoesExist(favKey) then
        list = Rs_UnwrapArray(parts[favKey])
        profileUuid = Str_Of(St_ActiveProfile().uuid)
        if list <> invalid and (profileUuid = "" or not St_FavoriteSynced(profileUuid))
            owner = Rs_FavoriteOwner()
            queue = St_FavoriteQueueRead()
            applyFavorites = true
            if owner <> "" and profileUuid <> "" and type(queue) <> "roArray" then applyFavorites = false
            if applyFavorites and owner <> "" and profileUuid <> ""
                for each edit in queue
                    if type(edit) <> "roAssociativeArray"
                        applyFavorites = false
                        exit for
                    end if
                    if Str_Of(edit.owner) = owner and Str_Of(edit.profileUuid) = profileUuid
                        key = Str_Of(edit.key)
                        kept = []
                        for each saved in list
                            if saved <> key then kept.Push(saved)
                        end for
                        if Bool_Of(edit.favorite, false) then kept.Push(key)
                        list = kept
                    end if
                end for
            end if
            if applyFavorites then St_Set("iptvFavs_" + pid, list)
        end if
    end if
    hidKey = Rs_SetupName("hidden_channels")
    if parts.DoesExist(hidKey) then
        list = Rs_UnwrapArray(parts[hidKey])
        if list <> invalid then Iptv_SaveStore("Hidden", Rs_MapOf(list))
    end if
    grpKey = Rs_SetupName("hidden_groups")
    if parts.DoesExist(grpKey) then
        list = Rs_UnwrapArray(parts[grpKey])
        if list <> invalid then Iptv_SaveStore("HiddenGroups", Rs_MapOf(list))
    end if
    if parts.DoesExist("parental_pin") then
        pin = parts["parental_pin"]
        if type(pin) = "roAssociativeArray" and pin.DoesExist("v") then pin = pin.v
        if IsStr(pin) then Iptv_SetPref("pin", Str_Of(pin))
    end if
    m.rsTeamsCache = invalid
    m.rsTeamsAt = invalid
end sub

' Pull the saved setup and combine it with this device.
'
' A device with local edits writes its values, so nothing is lost. A device
' with no local edits takes the saved values. The save is refused when the copy
' changed on another device in between, and the whole step runs again.
function Rs_SetupSync() as object
    if not Rs_SignedIn() then return { ok: false, error: "Sign in to your RoosterTV account." }
    dirty = Bool_Of(St_Get(Rs_DirtyFlag(), false), false)
    for attempt = 1 to 3
        g = Rs_SetupGet()
        if not g.ok then return g
        data = g.data
        if type(data) <> "roAssociativeArray" then data = {}
        plan = Rs_PrefPlan(data)
        if not plan.ok then return plan
        local = Rs_LocalSyncParts()
        write = dirty or data.Count() = 0 or plan.changed
        if dirty or data.Count() = 0 then
            for each key in local
                data[key] = local[key]
            end for
        end if
        if plan.changed then data[plan.slot] = Rs_WrapStr(FormatJson(plan.document))
        if plan.scope <> Rs_PrefScope() then return {ok:false,error:"The active account or profile changed. Sync again."}
        if not write
            Rs_ApplySyncParts(data)
            Rs_PrefApply(plan)
            return {ok:true, revision:g.revision, pushed:false, applied:true}
        end if
        w = Rs_SetupPut(data, ToInt(g.revision, 0))
        if w.ok then
            if plan.scope <> Rs_PrefScope() then return {ok:false,error:"The active account or profile changed. Sync again."}
            if not dirty then Rs_ApplySyncParts(data)
            Rs_PrefApply(plan)
            St_Set(Rs_DirtyFlag(), false)
            return { ok: true, revision: w.revision, pushed: true, applied: not dirty }
        end if
        if ToInt(w.code, 0) <> 409 then return w
    end for
    return { ok: false, error: "The account changed on another device. Try again." }
end function
function Rs_PrefDefaults() as object
    values = Iptv_PrefDefaults()
    values.Delete("pin")
    values.prebuffer = 0
    return values
end function

function Rs_PrefSlot() as string
    idx = Rs_ProfileIndex()
    if idx > 1 then return "roku_settings_" + idx.ToStr()
    return "roku_settings"
end function

function Rs_PrefScope() as string
    token = Str_Of(Rs_Integ().nuvioAccess)
    parts = token.Split(".")
    if parts.Count() <> 3 then return ""
    encoded = parts[1].Replace("-", "+").Replace("_", "/")
    while Len(encoded) mod 4 <> 0
        encoded = encoded + "="
    end while
    bytes = CreateObject("roByteArray")
    bytes.FromBase64String(encoded)
    claims = ParseJson(bytes.ToAsciiString())
    if type(claims) <> "roAssociativeArray" then return ""
    subject = Str_Of(claims.sub)
    if subject = "" then return ""
    digest = CreateObject("roEVPDigest")
    digest.Setup("sha256")
    scopeBase = Rs_Base()
    ' Stable local preference namespace, never a network target.
    if scopeBase = "https://api.roostertv.app" then scopeBase = "https://roostertv-api.nolanslab.cc"
    bytes.FromAsciiString(scopeBase + "|" + subject + "|" + Rs_ProfileIndex().ToStr())
    return digest.Process(bytes)
end function

function Rs_PrefValid(key as string, value as dynamic) as boolean
    defaults = Rs_PrefDefaults()
    if not defaults.DoesExist(key) then return false
    enums = {size:["compact", "normal", "large"], prebuffer:[0,1,2,4,8], barSecs:[3,6,10,15], listHours:[6,12,24,48], epgHours:[3,6,12,24], epgShift:[-180,-120,-90,-60,-30,0,30,60,90,120,180]}
    if enums.DoesExist(key)
        for each choice in enums[key]
            if key = "size"
                if IsStr(value) and choice = value then return true
            else
                kind = type(value)
                numeric = kind = "Integer" or kind = "roInt" or kind = "roInteger" or kind = "Float" or kind = "roFloat" or kind = "Double" or kind = "roDouble" or kind = "LongInteger" or kind = "roLongInteger"
                if numeric and choice = value then return true
            end if
        end for
        return false
    end if
    return type(value) = "Boolean" or type(value) = "roBoolean"
end function

sub Rs_PrefDirty(key as string, value as dynamic)
    if not Rs_SignedIn() or not Rs_PrefValid(key, value) then return
    scope = Rs_PrefScope()
    if scope = "" then return
    dirty = St_Get("rsPrefDirty_" + scope, {})
    if type(dirty) <> "roAssociativeArray" then dirty = {}
    dirty[key] = value
    St_Set("rsPrefDirty_" + scope, dirty)
end sub

function Rs_PrefPlan(data as object) as object
    scope = Rs_PrefScope()
    if scope = "" then return {ok:false, error:"Sign in again before syncing Roku preferences."}
    slot = Rs_PrefSlot()
    defaults = Rs_PrefDefaults()
    remote = invalid
    document = {schemaVersion:1, settings:{}}
    if data.DoesExist(slot)
        wrapped = data[slot]
        if type(wrapped) <> "roAssociativeArray" then return {ok:false, error:"Saved Roku preferences could not load."}
        if wrapped.t <> "str" or not IsStr(wrapped.v) then return {ok:false, error:"Saved Roku preferences could not load."}
        parsed = ParseJson(wrapped.v)
        if type(parsed) <> "roAssociativeArray" then return {ok:false, error:"Saved Roku preferences could not load."}
        if parsed.schemaVersion <> 1 or type(parsed.settings) <> "roAssociativeArray" then return {ok:false, error:"Saved Roku preferences use an unsupported format."}
        document = parsed
        remote = parsed.settings
        for each key in defaults
            if not Rs_PrefValid(key, remote[key]) then return {ok:false, error:"Saved Roku preferences contain an invalid value."}
        end for
    end if
    local = Iptv_Prefs()
    values = {}
    for each key in defaults
        if Rs_PrefValid(key, local[key]) then values[key] = local[key] else values[key] = defaults[key]
    end for
    if remote <> invalid
        for each key in remote
            values[key] = remote[key]
        end for
    end if
    dirty = St_Get("rsPrefDirty_" + scope, {})
    baseline = St_Get("rsPrefBase_" + scope, {})
    if type(dirty) <> "roAssociativeArray" then dirty = {}
    if type(baseline) <> "roAssociativeArray" then baseline = {}
    changed = remote = invalid
    for each key in dirty
        if Rs_PrefValid(key, dirty[key])
            if remote <> invalid and baseline.DoesExist(key)
                if remote[key] <> baseline[key] and remote[key] <> dirty[key] then return {ok:false,error:"Roku preferences changed on another device. Your local edits were kept. Review them before syncing again."}
            end if
            if remote = invalid
                changed = true
            else if remote[key] <> dirty[key]
                changed = true
            end if
            values[key] = dirty[key]
        end if
    end for
    document.settings = values
    return {ok:true, scope:scope, slot:slot, settings:values, document:document, changed:changed}
end function

sub Rs_PrefApply(plan as object)
    key = "iptvPrefs_" + Str_Of(St_ActiveProfile().id)
    prefs = Iptv_Prefs()
    for each name in plan.settings
        if Rs_PrefValid(name, plan.settings[name]) then prefs[name] = plan.settings[name]
    end for
    St_Set(key, prefs)
    St_Set("rsPrefBase_" + plan.scope, plan.settings)
    St_Set("rsPrefDirty_" + plan.scope, {})
end sub
