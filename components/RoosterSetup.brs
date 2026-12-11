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

' Put the saved values into this device's stores.
sub Rs_ApplySyncParts(parts as object)
    pid = Str_Of(St_ActiveProfile().id)
    favKey = Rs_SetupName("favorites")
    if parts.DoesExist(favKey) then
        list = Rs_UnwrapArray(parts[favKey])
        if list <> invalid then St_Set("iptvFavs_" + pid, list)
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
        local = Rs_LocalSyncParts()
        if dirty or data.Count() = 0 then
            for each key in local
                data[key] = local[key]
            end for
        else
            Rs_ApplySyncParts(data)
        end if
        w = Rs_SetupPut(data, ToInt(g.revision, 0))
        if w.ok then
            St_Set(Rs_DirtyFlag(), false)
            return { ok: true, revision: w.revision, pushed: dirty, applied: not dirty }
        end if
        if ToInt(w.code, 0) <> 409 then return w
    end for
    return { ok: false, error: "The account changed on another device. Try again." }
end function
