' Task-only broadcast matching shares the bounded, serial category reader.
function SportsDiscovery_New(game as object) as object
    state={rules:[],rows:[],seen:LocalDiscovery_Map(),pick:"",blocked:{},start:Rs_MatchStart(game),words:CreateObject("roRegex","[^a-z0-9]+",""),banner:CreateObject("roRegex","([#=*~_|-])\1{2,}","")}
    id=Str_Of(game.id)
    if id<>""
        state.pick=Str_Of(St_Get("rsSportPick_"+id,""))
        state.blocked=St_Get("rsSportBlock_"+id,{})
        if type(state.blocked)<>"roAssociativeArray" then state.blocked={}
    end if
    if type(game.networks)="roArray"
        for each network in game.networks
            rule=Rs_NetworkRule(Str_Of(network))
            if rule<>invalid and state.rules.Count()<32 then state.rules.Push(rule)
        end for
    end if
    return state
end function

sub SportsDiscovery_Keep(state as object,c as object,category as object)
    key=Str_Of(c.k)
    if state.start=0 or state.seen.DoesExist(key) or state.blocked.DoesExist(key) then return
    raw=Left(Str_Of(c.n),200)
    name=" "+state.words.ReplaceAll(LCase(raw.Replace("+"," plus "))," ").Trim()+" "
    for each word in ["replay","replays","classic","vault","encore","highlights"]
        if Instr(1,name," "+word+" ")>0 then return
    end for
    if state.banner.IsMatch(raw) then return
    letters=Len(state.words.ReplaceAll(LCase(raw),""))
    if Len(raw)>=6 and letters*10<Len(raw)*4 then return
    for each rule in state.rules
        if Rs_NetworkMatches(name,rule)
            row={key:key,name:raw,title:rule.title,a:state.start,b:state.start,score:1,hits:0,evidence:rule.title,state:"plausible",category:category}
            if key=state.pick then row.score=1001 : row.state="picked"
            state.rows.Push(row) : state.seen[key]=true
            Rs_MatchSort(state.rows,state.start)
            if state.rows.Count()>8
                removed=state.rows.Pop() : state.seen.Delete(removed.key)
            end if
            return
        end if
    end for
end sub
