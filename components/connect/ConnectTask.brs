sub init()
    m.top.functionName = "execute"
end sub

sub execute()
    mode = m.top.mode
    p = m.top.params
    if type(p) <> "roAssociativeArray" then p = {}
    r = invalid
    try
        r = Connect_DispatchTask(mode, p)
    catch e
        r = { ok: false, status: 0, transport: false, result: invalid, error: { code: "UNAVAILABLE", message: "The TV request failed.", retryable: true, retryAfterMs: 2000 } }
    end try
    if type(r) <> "roAssociativeArray" then r = { ok: false, status: 0, transport: false, result: invalid, error: { code: "UNAVAILABLE", message: "The TV request failed.", retryable: true, retryAfterMs: 2000 } }
    r.mode = mode
    m.top.result = r
end sub
