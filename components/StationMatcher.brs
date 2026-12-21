' Android TV com.roostertv.local.StationMatcher, without retaining a channel index.
function Stn_Normalize(value as string, words as object) as string
    return " " + words.ReplaceAll(UCase(value)," ").Trim().Replace("SAINT ","ST ") + " "
end function

function Stn_Escape(value as string) as string
    out=""
    for i=1 to Len(value)
        c=Mid(value,i,1)
        if Instr(1,"\.^$|?*+()[]{}",c)>0 then out+="\"
        out+=c
    end for
    return out
end function

function Stn_Rule(station as object) as object
    words=CreateObject("roRegex","[^A-Z0-9]+","")
    suffix=CreateObject("roRegex","[- ]?(TV|DT|LP|LD|CD)$","")
    call=suffix.Replace(UCase(Str_Of(station.callsign)),"").Trim()
    network=Stn_Normalize(Str_Of(station.network),words).Trim()
    if Left(network,4)="THE " then network=Mid(network,5)
    city=Stn_Normalize(Str_Of(station.city).Split(",")[0],words).Trim()
    number=Str_Of(station.number)
    if number="" then number=Str_Of(station.channel)
    parts=number.Split(".") : major=parts[0] : minor=""
    if parts.Count()>1 then minor=parts[1]
    callRegex=invalid : networkRegex=invalid
    if Len(call)>=3 then callRegex=CreateObject("roRegex"," "+Stn_Escape(call)+"(?: ?(?:DT|TV|HD|LD|LP|CD))?(?: ?([0-9]{1,2}))? ","")
    generic=network="" or network="INDEPENDENT" or network="LOCAL STATION" or network="RELIGIOUS" or network="UNKNOWN"
    if not generic then networkRegex=CreateObject("roRegex"," "+Stn_Escape(network)+"(?:[0-9]{1,2})? ","")
    return {call:call,network:network,city:city,major:major,minor:minor,sub:Bool_Of(station.sub,false),callRegex:callRegex,networkRegex:networkRegex,words:words}
end function

function Stn_Score(rule as object, label as string) as integer
    return Stn_ScoreWords(rule,Stn_Normalize(label,rule.words))
end function

function Stn_ScoreWords(rule as object, text as string) as integer
    hasCity=Len(rule.city)>=3 and Instr(1,text," "+rule.city+" ")>0
    if not hasCity and (rule.callRegex=invalid or Instr(1,text," "+rule.call)=0) then return 0
    match=[]
    if rule.callRegex<>invalid then match=rule.callRegex.Match(text)
    hasCall=match.Count()>0 : hasNetwork=false
    if rule.networkRegex<>invalid then hasNetwork=rule.networkRegex.IsMatch(text)
    hasNumber=rule.major<>"" and (Instr(1,text," "+rule.major+" ")>0 or Instr(1,text," "+rule.network+rule.major+" ")>0)
    exactSub=rule.minor<>"" and (Instr(1,text," "+rule.major+" "+rule.minor+" ")>0 or Instr(1,text," "+rule.call+"DT"+rule.minor+" ")>0 or Instr(1,text," "+rule.call+" DT"+rule.minor+" ")>0)
    suffix=""
    if match.Count()>1 then suffix=match[1]
    if rule.sub and not exactSub and not hasNetwork then return 0
    if not rule.sub and not hasNetwork and suffix<>"" and suffix<>"1" and suffix<>rule.major then return 0
    score=0
    if hasCall and exactSub
        score=150
    else if hasCall and (hasNetwork or not rule.sub)
        score=110
    else if hasCity and hasNetwork
        score=70
    end if
    if score=0 then return 0
    if hasNetwork then score+=10
    if hasNumber then score+=6
    if hasCity then score+=4
    return score
end function
