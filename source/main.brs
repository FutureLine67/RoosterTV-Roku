sub Main(args as dynamic)
    port = CreateObject("roMessagePort")
    lang = UiLanguage()
    table = {}
    if lang <> "es"
        parsed = ParseJson(ReadAsciiFile("pkg:/locale/" + lang + ".json"))
        if type(parsed) = "roAssociativeArray" then table = parsed
    end if

    manifest = Main_Manifest()
    print "CONNECT_DIAG build="; Main_Meta(manifest, "major_version"); "."; Main_Meta(manifest, "minor_version"); "."; Main_Meta(manifest, "build_version")
    product = LCase(Main_Meta(manifest, "connect_product"))
    lanOnly = product = "full" and LCase(Main_Meta(manifest, "connect_lan_only")) = "true"
    fullScene = ""
    fullFallback = ""
    if product = "full"
        fullScene = Main_Meta(manifest, "connect_full_scene")
        fullFallback = Main_Meta(manifest, "connect_full_fallback")
    end if
    if fullScene = "" then fullFallback = ""
    ' Player scene used for Connect playback. Both products include the full
    ' player; Connect-only hides the rest of the full app UI.
    playerScene = Main_Meta(manifest, "connect_player_scene")
    playerFallback = Main_Meta(manifest, "connect_player_fallback")
    if playerScene = "" then playerScene = fullScene
    if playerFallback = "" then playerFallback = fullFallback
    if playerScene = "" then playerFallback = ""

    pendingArgs = args
    mode = "connect"
    if lanOnly then mode = "full"
    pendingDeep = invalid
    pendingExternal = invalid
    pendingPlayback = invalid

    input = CreateObject("roInput")
    input.SetMessagePort(port)
    memMon = CreateObject("roAppMemoryMonitor")
    if memMon <> invalid
        memMon.SetMessagePort(port)
        memMon.EnableMemoryWarningEvent(true)
    end if
    devInfo = CreateObject("roDeviceInfo")
    devInfo.SetMessagePort(port)
    devInfo.EnableLowGeneralMemoryEvent(true)

    while true
        ' Use a fresh port for each screen. Closing the previous screen posts a
        ' screen-closed event to its old port; that event must not terminate the
        ' newly created native-player scene.
        port = CreateObject("roMessagePort")
        input.SetMessagePort(port)
        if memMon <> invalid then memMon.SetMessagePort(port)
        devInfo.SetMessagePort(port)
        screen = CreateObject("roSGScreen")
        screen.SetMessagePort(port)
        screen.getGlobalNode().addFields({ uiLang: lang, i18n: table })
        if mode = "full" and type(pendingPlayback) = "roAssociativeArray"
            screen.getGlobalNode().addField("connectPlayback", "assocarray", true)
            screen.getGlobalNode().connectPlayback = pendingPlayback
        end if
        sceneName = "ConnectScene"
        if mode = "full" and playerScene <> "" then sceneName = playerScene
        scene = screen.CreateScene(sceneName)
        if scene = invalid and mode = "full" and playerFallback <> ""
            sceneName = playerFallback
            scene = screen.CreateScene(sceneName)
        end if
        if scene = invalid and lanOnly then return
        if scene = invalid
            sceneName = "ConnectScene"
            mode = "connect"
            scene = screen.CreateScene(sceneName)
        end if
        if scene = invalid then return
        scene.observeField("exitApp", port)
        if mode = "connect"
            scene.observeField("openFullRequested", port)
            scene.observeField("fullConnectPlayback", port)
        end if
        if mode = "full" then scene.observeField("returnToConnect", port)
        screen.Show()
        if mode = "connect" then scene.setFocus(true)

        if mode = "full"
            ' Connect-only builds only open the player scene for Connect playback,
            ' never for external links or deep links.
            if product = "full"
                if type(pendingArgs) = "roAssociativeArray" and pendingArgs.addon_url <> invalid
                    scene.externalInput = pendingArgs
                else if type(pendingExternal) = "roAssociativeArray"
                    scene.externalInput = pendingExternal
                end if
                if type(pendingArgs) = "roAssociativeArray" and pendingArgs.contentId <> invalid
                    scene.deepLink = { contentId: pendingArgs.contentId, mediaType: pendingArgs.mediaType }
                else if type(pendingDeep) = "roAssociativeArray"
                    scene.deepLink = pendingDeep
                end if
            end if
        else
            if type(pendingArgs) = "roAssociativeArray" and pendingArgs.contentId <> invalid
                scene.deepLink = { contentId: pendingArgs.contentId, mediaType: pendingArgs.mediaType }
            else if type(pendingDeep) = "roAssociativeArray"
                scene.deepLink = pendingDeep
            end if
            if type(pendingArgs) = "roAssociativeArray" and pendingArgs.addon_url <> invalid
                scene.externalInput = pendingArgs
            else if type(pendingExternal) = "roAssociativeArray"
                scene.externalInput = pendingExternal
            end if
        end if
        pendingArgs = invalid
        pendingDeep = invalid
        pendingExternal = invalid
        pendingPlayback = invalid

        leaving = false
        while not leaving
            msg = wait(250, port)
            msgType = type(msg)
            pendingSwitch = false
            if msg = invalid and mode = "connect" then pendingSwitch = scene.openFullRequested = true
            if msgType = "roSGScreenEvent"
                if msg.IsScreenClosed()
                    if mode = "connect" then scene.shutdown = true
                    return
                end if
            else if msgType = "roSGNodeEvent" or pendingSwitch
                field = "openfullrequested"
                value = true
                if msgType = "roSGNodeEvent"
                    field = LCase(Main_Str(msg.getField()))
                    value = msg.getData()
                end if
                flag = pendingSwitch
                if type(value) = "Boolean" or type(value) = "roBoolean" then flag = value = true
                if mode = "connect" then print "CONNECT_DIAG main node field="; field; " flag="; flag
                if field = "exitapp" and flag
                    if mode = "connect" then scene.shutdown = true
                    screen.Close()
                    return
                else if mode = "connect" and ((field = "openfullrequested" and flag) or field = "fullconnectplayback")
                    print "CONNECT_DIAG main received native switch"
                    pendingDeep = scene.fullDeepLink
                    pendingExternal = scene.fullExternalInput
                    pendingPlayback = invalid
                    if scene.hasField("fullConnectPlayback")
                        candidate = scene.fullConnectPlayback
                        if type(candidate) = "roAssociativeArray" and Main_Str(candidate.url) <> ""
                            pendingPlayback = candidate
                        end if
                    end if
                    allowSwitch = type(pendingPlayback) = "roAssociativeArray" or (product = "full" and field = "openfullrequested")
                    if allowSwitch
                        if type(pendingPlayback) = "roAssociativeArray"
                            ' Keep the receiver session open: the full player continues it.
                        else
                            pendingPlayback = invalid
                            scene.shutdown = true
                        end if
                        mode = "full"
                        leaving = true
                        print "CONNECT_DIAG closing Connect screen for native player"
                        screen.Close()
                    else
                        ' Connect-only builds never switch to the full app without playback.
                        pendingDeep = invalid
                        pendingExternal = invalid
                    end if
                else if field = "returntoconnect" and mode = "full" and flag and not lanOnly
                    pendingPlayback = invalid
                    mode = "connect"
                    leaving = true
                    screen.Close()
                end if
            else if msgType = "roAppMemoryNotificationEvent" or msgType = "roDeviceInfoEvent"
                if scene.hasField("memWarning") then scene.memWarning = true
            else if msgType = "roInputEvent"
                info = msg.GetInfo()
                if info <> invalid and info.contentId <> invalid
                    if mode = "full" then scene.deepLink = { contentId: info.contentId, mediaType: info.mediaType }
                else if info <> invalid
                    if mode = "full"
                        scene.externalInput = info
                    else if scene.hasField("externalInput")
                        scene.externalInput = info
                    end if
                end if
            end if
        end while
    end while
end sub

function Main_Meta(manifest as object, key as string) as string
    value = Main_Str(manifest[key]).Trim()
    if value <> "" then return value
    info = CreateObject("roAppInfo")
    if info <> invalid then return Main_Str(info.GetValue(key)).Trim()
    return ""
end function

function Main_Str(value as dynamic) as string
    if value = invalid then return ""
    if GetInterface(value, "ifString") <> invalid then return value
    return ""
end function

function Main_Manifest() as object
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

function UiLanguage() as string
    choice = "en"
    section = CreateObject("roRegistrySection", "nuviotv")
    if section.Exists("settings")
        saved = ParseJson(section.Read("settings"))
        if type(saved) = "roAssociativeArray"
            value = saved["uiLang"]
            if value <> invalid and GetInterface(value, "ifString") <> invalid and value <> "" then choice = value
        end if
    end if
    codes = ["es", "en", "pt", "fr", "de", "it", "nl", "pl", "tr", "ro", "cs", "hu"]
    ' The RoosterTV build starts in English. "Automático" still follows the
    ' Roku language when a person picks it on purpose.
    if LCase(choice) = "auto"
        locale = LCase(Left(CreateObject("roDeviceInfo").GetCurrentLocale(), 2))
        for each c in codes
            if c = locale then return c
        end for
        return "en"
    end if
    for each c in codes
        if c = choice then return c
    end for
    return "en"
end function
