' Applies a LAN command on the SceneGraph thread to the ordinary player.
' The caller supplies the current item identity and keeps it stable until playback changes.
function ConnectLanApplyPlayback(command as object, playback as object, video as object) as object
    if Type(command) <> "roAssociativeArray" then return { status: "invalid_request" }
    if command.type = "state"
        if playback = invalid or video = invalid then return { current: invalid }
        return { current: {
            sessionId: playback.sessionId
            itemId: playback.itemId
            state: video.state
            positionMs: Int(video.position * 1000)
            durationMs: Int(video.duration * 1000)
            firstFrame: video.state = "playing" and video.position > 0
            live: playback.live = true
        } }
    end if
    if playback = invalid or video = invalid then return { status: "stale_item" }
    body = command.body
    if Type(body) <> "roAssociativeArray" then return { status: "invalid_request" }
    if body.sessionId <> playback.sessionId or body.itemId <> playback.itemId
        return { status: "stale_item" }
    end if
    if command.type = "setPaused"
        kind = Type(body.paused)
        if kind <> "roBoolean" and kind <> "Boolean" then return { status: "invalid_request" }
        if body.paused
            if video.state <> "paused" then video.control = "pause"
        else
            if video.state <> "playing" then video.control = "resume"
        end if
    else if command.type = "seekTo"
        if playback.live = true then return { status: "unsupported_command" }
        kind = Type(body.positionMs)
        if kind <> "roInt" and kind <> "Integer" and kind <> "roLongInteger" and kind <> "LongInteger"
            return { status: "invalid_request" }
        end if
        if body.positionMs < 0 then return { status: "invalid_request" }
        target = body.positionMs / 1000
        if video.duration > 0 and target > video.duration then target = video.duration
        video.seek = target
    else if command.type = "stop"
        ' The ordinary player's existing stop handler flushes watch progress.
        video.control = "stop"
    else
        return { status: "unsupported_command" }
    end if
    return { status: "applied" }
end function
