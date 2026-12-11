function Mask_Mode() as string
    mode = "auto"
    if m.global <> invalid and m.global.hasField("corners") and m.global.corners <> invalid then mode = m.global.corners
    return mode
end function

function Mask_On() as boolean
    mode = Mask_Mode()
    if mode = "off" then return false
    if mode = "full" or mode = "hd" then return true
    return LCase(CreateObject("roDeviceInfo").GetGraphicsPlatform()) <> "directfb"
end function

function Mask_Scale() as float
    mode = Mask_Mode()
    if mode = "full" then return 1.0
    if mode = "hd" then return 1280.0 / 1920.0
    k = 1.0
    res = CreateObject("roDeviceInfo").GetUIResolution()
    if type(res) = "roAssociativeArray" and res.width <> invalid and res.width > 0 and res.width < 1920 then k = res.width / 1920.0
    return k
end function

sub Mask_Apply(node as object, w as dynamic, h as dynamic)
    ' The mask picture is authored in the same design pixels as the node. Do not
    ' scale it to the screen: a scaled mask is smaller than the picture and crops
    ' it to the top-left corner (this is what made avatars look broken).
    node.maskSize = [Int(w + 0.5), Int(h + 0.5)]
end sub

' A poster card with a mask pays for one extra bitmap, and a full home can show
' hundreds of cards. Small or busy Rokus run out of memory that way, so those
' devices draw the cards plainly and keep the rounded edge only where it costs
' little (avatars, the focused card).
function Mask_Heavy() as boolean
    if not Mask_On() then return false
    ' The main scene sets this once: false in Light mode or on a small Roku.
    if m.global <> invalid and m.global.hasField("cardMasks") then return m.global.cardMasks
    try
        dev = CreateObject("roDeviceInfo")
        lvl = dev.GetGeneralMemoryLevel()
        if lvl = "low" or lvl = "critical" then return false
        mon = CreateObject("roAppMemoryMonitor")
        if mon <> invalid
            avail = mon.GetChannelAvailableMemory()
            if avail <> invalid and avail > 0 and avail < 150000 then return false
        end if
    catch e
        return false
    end try
    return true
end function

function Mask_Circle(url as string, size as integer) as string
    if url = "" or Mask_On() or LCase(Left(url, 4)) <> "http" then return url
    if Instr(1, url, "wsrv.nl") > 0 then return url
    return "https://wsrv.nl/?url=" + url.EncodeUriComponent() + "&w=" + size.ToStr() + "&h=" + size.ToStr() + "&fit=cover&mask=circle&output=png"
end function

sub Mask_Caps(parent as object, w as integer, h as integer, radius as integer, color as string, force = false as boolean)
    caps = parent.findNode("maskCaps")
    if not force and Mask_On() and (Mask_Scale() > 0.99 or Mask_Mode() <> "hd")
        if caps <> invalid then caps.visible = false
        return
    end if
    if caps = invalid
        caps = parent.createChild("Group")
        caps.id = "maskCaps"
        for each name in ["tl", "tr", "bl", "br"]
            p = caps.createChild("Poster")
            p.id = "cap_" + name
            p.uri = "pkg:/images/cap_" + name + ".png"
        end for
    end if
    caps.visible = true
    spots = { tl: [0, 0], tr: [w - radius, 0], bl: [0, h - radius], br: [w - radius, h - radius] }
    for each name in spots
        p = caps.findNode("cap_" + name)
        p.width = radius
        p.height = radius
        p.translation = spots[name]
        p.blendColor = color
    end for
end sub

function Mask_NeedCaps() as boolean
    return not Mask_On() or (Mask_Scale() < 0.99 and Mask_Mode() = "hd")
end function
