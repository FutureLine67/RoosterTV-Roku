sub init()
    m.top.visible = false
end sub

sub onActive()
    m.top.visible = m.top.active
    if m.top.active then m.top.setFocus(true)
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not m.top.active then return false
    if press then m.top.closed = true
    return true
end function
