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

    screen = CreateObject("roSGScreen")
    screen.SetMessagePort(port)
    screen.getGlobalNode().addFields({ uiLang: lang, i18n: table })
    scene = screen.CreateScene("MainScene")
    if scene = invalid then scene = screen.CreateScene("MainSceneBase")
    if scene = invalid then return
    scene.observeField("exitApp", port)
    screen.Show()

    if type(args) = "roAssociativeArray"
        if args.addon_url <> invalid then scene.externalInput = args
        if args.contentId <> invalid then scene.deepLink = { contentId: args.contentId, mediaType: args.mediaType }
    end if

    while true
        msg = Wait(0, port)
        msgType = type(msg)
        if msgType = "roSGScreenEvent"
            if msg.IsScreenClosed() then return
        else if msgType = "roSGNodeEvent"
            if msg.GetField() = "exitApp" and msg.GetData() = true
                screen.Close()
                return
            end if
        else if msgType = "roAppMemoryNotificationEvent" or msgType = "roDeviceInfoEvent"
            if scene.HasField("memWarning") then scene.memWarning = true
        else if msgType = "roInputEvent"
            info = msg.GetInfo()
            if info <> invalid and info.contentId <> invalid
                scene.deepLink = { contentId: info.contentId, mediaType: info.mediaType }
            else if info <> invalid
                scene.externalInput = info
            end if
        end if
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
