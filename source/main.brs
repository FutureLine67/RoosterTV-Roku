sub Main(args as dynamic)
    port = CreateObject("roMessagePort")
    lang = UiLanguage()
    table = {}
    if lang <> "es"
        parsed = ParseJson(ReadAsciiFile("pkg:/locale/" + lang + ".json"))
        if type(parsed) = "roAssociativeArray" then table = parsed
    end if

    manifest = Main_Manifest()
    product = LCase(Str_Of(manifest["connect_product"]))
    fullScene = ""
    fullFallback = ""
    if product = "full"
        fullScene = Str_Of(manifest["connect_full_scene"])
        fullFallback = Str_Of(manifest["connect_full_fallback"])
    end if
    if fullScene = "" then fullFallback = ""

    pendingArgs = args
    mode = "connect"
    pendingDeep = invalid
    pendingExternal = invalid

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
        screen = CreateObject("roSGScreen")
        screen.SetMessagePort(port)
        screen.getGlobalNode().addFields({ uiLang: lang, i18n: table })
        sceneName = "ConnectScene"
        if mode = "full" and fullScene <> "" then sceneName = fullScene
        scene = screen.CreateScene(sceneName)
        if scene = invalid and mode = "full" and fullFallback <> ""
            sceneName = fullFallback
            scene = screen.CreateScene(sceneName)
        end if
        if scene = invalid
            sceneName = "ConnectScene"
            mode = "connect"
            scene = screen.CreateScene(sceneName)
        end if
        if scene = invalid then return
        scene.observeField("exitApp", port)
        if mode = "full" then scene.observeField("returnToConnect", port)
        screen.Show()

        if mode = "full"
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

        leaving = false
        while not leaving
            msg = wait(0, port)
            msgType = type(msg)
            if msgType = "roSGScreenEvent"
                if msg.IsScreenClosed()
                    if mode = "connect" then scene.shutdown = true
                    return
                end if
            else if msgType = "roSGNodeEvent"
                field = msg.getField()
                if field = "exitApp" and msg.getData() = true
                    if mode = "connect" then scene.shutdown = true
                    screen.Close()
                    return
                else if field = "openFullRequested" and mode = "connect" and msg.getData() = true
                    pendingDeep = scene.fullDeepLink
                    pendingExternal = scene.fullExternalInput
                    scene.shutdown = true
                    mode = "full"
                    leaving = true
                    screen.Close()
                else if field = "returnToConnect" and mode = "full" and msg.getData() = true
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
                    if mode = "full" then scene.externalInput = info
                    else if scene.hasField("externalInput") then scene.externalInput = info
                end if
            end if
        end while
    end while
end sub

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
