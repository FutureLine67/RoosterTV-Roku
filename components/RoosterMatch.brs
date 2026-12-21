' Game to channel matching.
'
' Input: a sports event (teams, league, start), the channels this profile can
' see, and their guide programs. Output: the airings that look like that game,
' best first, with the evidence for each one.
'
' The rules follow the guide: look 75 minutes before and 200 minutes after the
' start, reject studio, replay and highlights programs, and ask for both teams
' before a match is called confirmed. A manual pick always wins, and a channel
' the user marked wrong is never offered again for that game.

function Rs_MatchGame(event as object, channels as object, guide as object) as object
    if type(event) <> "roAssociativeArray" then return { ok: false, matches: [] }
    start = Rs_MatchStart(event)
    if start = 0 then return { ok: false, matches: [] }
    id = Str_Of(event.id)
    pick = ""
    if id <> "" then pick = Str_Of(St_Get("rsSportPick_" + id, ""))
    blocked = invalid
    if id <> "" then blocked = St_Get("rsSportBlock_" + id, invalid)
    if type(blocked) <> "roAssociativeArray" then blocked = {}
    tokens = Rs_MatchTokens(event)
    strong = 0
    for each tk in tokens
        if tk.n = 2 then strong = strong + 1
    end for
    lo = start - 75 * 60
    hi = start + 200 * 60
    best = {}
    order = []
    networkRules = []
    if type(event.networks) = "roArray"
        for each network in event.networks
            rule = Rs_NetworkRule(Str_Of(network))
            if rule <> invalid then networkRules.Push(rule)
        end for
    end if
    if type(channels) = "roArray"
        for each ch in channels
            if type(ch) = "roAssociativeArray" then
                key = Str_Of(ch.key)
                progs = invalid
                if type(guide) = "roAssociativeArray" then progs = guide[key]
                if key <> "" and type(progs) = "roArray" and not blocked.DoesExist(key)
                    for each pr in progs
                        if type(pr) = "roAssociativeArray"
                            if ToInt(pr.b, 0) > lo and ToInt(pr.a, 0) < hi
                                hit = Rs_MatchScore(tokens, Str_Of(pr.t))
                                if hit.score > 0 then
                                    row = { key: key, name: Str_Of(ch.name), title: Str_Of(pr.t), a: ToInt(pr.a, 0), b: ToInt(pr.b, 0), score: hit.score, hits: hit.hits, evidence: hit.evidence }
                                    if key = pick then row.score = row.score + 1000
                                    prev = best[key]
                                    if prev = invalid then
                                        best[key] = row
                                        order.Push(key)
                                    else if row.score > prev.score then
                                        best[key] = row
                                    end if
                                end if
                            end if
                        end if
                    end for
                end if
                if key <> "" and not blocked.DoesExist(key) and not best.DoesExist(key)
                    label = Rs_NetworkChannelName(Str_Of(ch.name))
                    for each rule in networkRules
                        if label <> "" and Rs_NetworkMatches(label, rule)
                            best[key] = { key: key, name: ch.name, title: rule.title, a: start, b: start, score: 1, hits: 0, evidence: rule.title }
                            if key = pick then best[key].score = 1001
                            order.Push(key)
                            exit for
                        end if
                    end for
                end if
            end if
        end for
    end if
    out = []
    for each key in order
        if best[key] <> invalid then out.Push(best[key])
    end for
    Rs_MatchSort(out, start)
    if out.Count() > 8 then out = Rs_MatchFirst(out, 8)
    for each row in out
        if row.hits >= strong and strong >= 2 then
            row.state = "confirmed"
        else
            row.state = "plausible"
        end if
        if row.key = pick then row.state = "picked"
    end for
    return { ok: true, matches: out }
end function

function Rs_NetworkRule(network as string) as dynamic
    if type(m.rsNetworkRules) <> "roAssociativeArray"
        m.rsNetworkRules = ParseJson(ReadAsciiFile("pkg:/assets/sports-networks.json"))
    end if
    if type(m.rsNetworkRules) <> "roAssociativeArray" then return invalid
    key = Rs_MatchClean(network.Replace("+", " plus ")).Trim()
    if key = "" then return invalid
    patterns = m.rsNetworkRules.aliases[key]
    any = type(patterns) = "roArray"
    if not any
        patterns = []
        generic = " sports network tv channel the regional home plus "
        for each word in key.Split(" ")
            if Len(word) >= 3 and Instr(1, generic, " " + word + " ") = 0 then patterns.Push(word)
        end for
        if patterns.Count() = 0 and Len(key) >= 3 then patterns.Push(key)
    end if
    if patterns.Count() = 0 then return invalid
    excluded = m.rsNetworkRules.excluded[key]
    if type(excluded) <> "roArray" then excluded = []
    return {title:network, patterns:patterns, excluded:excluded, any:any}
end function

function Rs_NetworkChannelName(raw as string) as string
    name = Rs_MatchClean(raw.Replace("+", " plus "))
    for each word in ["replay", "replays", "classic", "vault", "encore", "highlights"]
        if Instr(1, name, " " + word + " ") > 0 then return ""
    end for
    if m.rsNetworkBanner = invalid then m.rsNetworkBanner = CreateObject("roRegex", "([#=*~_|-])\1{2,}", "")
    if m.rsNetworkBanner.IsMatch(raw) then return ""
    letters = Len(Rs_MatchClean(raw).Replace(" ", ""))
    if Len(raw) >= 6 and letters * 10 < Len(raw) * 4 then return ""
    return name
end function

function Rs_NetworkMatches(name as string, rule as object) as boolean
    hit = not rule.any
    for each pattern in rule.patterns
        found = Instr(1, name, " " + pattern + " ") > 0
        if rule.any and found then hit = true
        if not rule.any and not found then hit = false
    end for
    if not hit then return false
    for each excluded in rule.excluded
        if Instr(1, name, " " + excluded + " ") > 0 then return false
    end for
    return true
end function

function Rs_MatchStart(event as object) as integer
    iso = Str_Of(event.start)
    ' ESPN team schedules omit seconds. Keep their channel matching available.
    if Len(iso)=17 and Right(iso,1)="Z" then iso=Left(iso,16)+":00Z"
    if Len(iso) < 20 then return 0
    dt = CreateObject("roDateTime")
    dt.FromISO8601String(iso)
    return dt.AsSeconds()
end function

function Rs_MatchClean(text as string) as string
    low = LCase(text)
    out = ""
    for i = 1 to Len(low)
        ch = Mid(low, i, 1)
        if ch >= "a" and ch <= "z" then
            out = out + ch
        else if ch >= "0" and ch <= "9" then
            out = out + ch
        else
            out = out + " "
        end if
    end for
    while Instr(1, out, "  ") > 0
        out = out.Replace("  ", " ")
    end while
    return " " + out.Trim() + " "
end function

function Rs_MatchGeneric(title as string) as boolean
    ' Substring test on purpose: "classics", "highlights" and "replays" must all
    ' drop out, or a repeat of an old game looks like the live one.
    for each word in ["replay", "highlight", "classic", "studio", "pregame", "postgame", "best of", "documentary", "encore", "film", "podcast", "breaking", "talk show"]
        if Instr(1, title, word) > 0 then return true
    end for
    return false
end function

function Rs_MatchWords(text as string) as object
    out = []
    for each word in Rs_MatchClean(text).Split(" ")
        if word <> "" then out.Push(word)
    end for
    return out
end function

function Rs_MatchTokens(event as object) as object
    out = []
    seen = {}
    sides = []
    if type(event.home) = "roAssociativeArray" and Str_Of(event.home.n) <> "" then sides.Push(event.home)
    if type(event.away) = "roAssociativeArray" and Str_Of(event.away.n) <> "" then sides.Push(event.away)
    for each side in sides
        words = Rs_MatchWords(Str_Of(side.n))
        if words.Count() > 0 then
            place = words[words.Count() - 1]
            if Len(place) >= 4 and not seen.DoesExist("w:" + place) then
                seen["w:" + place] = true
                out.Push({ word: " " + place + " ", n: 2 })
            end if
        end if
        abbr = Str_Of(side.a)
        if Len(abbr) = 0 and words.Count() > 0 then abbr = UCase(Left(words[0], 3))
        if Len(abbr) >= 2 then
            low = " " + LCase(abbr) + " "
            if not seen.DoesExist("a:" + low) then
                seen["a:" + low] = true
                out.Push({ word: low, n: 1 })
            end if
        end if
    end for
    ' Events without two teams (racing, fighting, tennis) match on their own name.
    if sides.Count() = 0 then
        for each word in Rs_MatchWords(Str_Of(event.title))
            if Len(word) >= 4 and not seen.DoesExist("t:" + word) then
                seen["t:" + word] = true
                out.Push({ word: " " + word + " ", n: 1 })
            end if
        end for
    end if
    return out
end function

function Rs_MatchScore(tokens as object, rawTitle as string) as object
    title = Rs_MatchClean(rawTitle)
    if Rs_MatchGeneric(title) then return { score: 0, hits: 0, evidence: "" }
    score = 0
    hits = 0
    evidence = []
    for each tk in tokens
        if Instr(1, title, tk.word) > 0 then
            score = score + tk.n
            hits = hits + 1
            evidence.Push(tk.word.Trim())
        end if
    end for
    if hits = 0 then return { score: 0, hits: 0, evidence: "" }
    return { score: score, hits: hits, evidence: evidence.Join(", ") }
end function

sub Rs_MatchSort(list as object, start as integer)
    ' Higher score first, then the airing closest to the start time.
    for i = 1 to list.Count() - 1
        row = list[i]
        j = i - 1
        while j >= 0
            other = list[j]
            swap = false
            if row.score > other.score then
                swap = true
            else if row.score = other.score and Rs_MatchDelta(row, start) < Rs_MatchDelta(other, start) then
                swap = true
            end if
            if not swap then exit while
            list[j + 1] = other
            j = j - 1
        end while
        list[j + 1] = row
    end for
end sub

function Rs_MatchDelta(row as object, start as integer) as integer
    d = ToInt(row.a, 0) - start
    if d < 0 then d = -d
    return d
end function

function Rs_MatchFirst(list as object, count as integer) as object
    out = []
    for i = 0 to list.Count() - 1
        if i >= count then exit for
        out.Push(list[i])
    end for
    return out
end function

function Rs_MatchStateLabel(state as string) as string
    if state = "picked" then return "Tu elección"
    if state = "confirmed" then return "Coincide"
    return "Puede ser"
end function
