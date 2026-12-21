function Cal_String(value as dynamic) as string
    if value = invalid then return ""
    if GetInterface(value,"ifString") <> invalid then return value
    return ""
end function

function Cal_Integer(value as dynamic, fallback as integer) as integer
    if value = invalid then return fallback
    if GetInterface(value,"ifString") <> invalid then return value.ToInt()
    if GetInterface(value,"ifInt") <> invalid or GetInterface(value,"ifLongInt") <> invalid or GetInterface(value,"ifFloat") <> invalid or GetInterface(value,"ifDouble") <> invalid then return Int(value)
    return fallback
end function

function Cal_Number(value as dynamic) as string
    text=Cal_String(value)
    if text<>"" then return text
    return Cal_Integer(value,0).ToStr()
end function

function Cal_Pad(value as integer) as string
    if value < 10 then return "0" + value.ToStr()
    return value.ToStr()
end function

function Cal_Key(year as integer, month as integer, day as integer) as string
    return year.ToStr() + "-" + Cal_Pad(month) + "-" + Cal_Pad(day)
end function

function Cal_MonthDays(year as integer, month as integer) as integer
    days = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
    if month = 2 and year mod 4 = 0 and (year mod 100 <> 0 or year mod 400 = 0) then return 29
    return days[month - 1]
end function

function Cal_Civil(year as integer, month as integer, day as integer) as object
    while month < 1
        year--
        month += 12
    end while
    while month > 12
        year++
        month -= 12
    end while
    while day < 1
        month--
        if month = 0 then month = 12 : year--
        day += Cal_MonthDays(year, month)
    end while
    while day > Cal_MonthDays(year, month)
        day -= Cal_MonthDays(year, month)
        month++
        if month = 13 then month = 1 : year++
    end while
    return {year:year, month:month, day:day, key:Cal_Key(year, month, day)}
end function

function Cal_Grid(year as integer, month as integer) as object
    ' Civil date arithmetic keeps the grid independent of daylight-saving shifts.
    y = year
    if month < 3 then y--
    offsets = [0,3,2,5,0,3,5,1,4,6,2,4]
    weekday = (y + Fix(y / 4) - Fix(y / 100) + Fix(y / 400) + offsets[month - 1] + 1) mod 7
    cells = []
    for i = 0 to 41
        cells.Push(Cal_Civil(year, month, 1 - weekday + i))
    end for
    return cells
end function

function Cal_LocalDay(seconds as integer) as string
    dt = CreateObject("roDateTime")
    dt.FromSeconds(seconds)
    dt.ToLocalTime()
    return Cal_Key(dt.GetYear(), dt.GetMonth(), dt.GetDayOfMonth())
end function

function Cal_OffsetDate(seconds as integer, offset as integer) as object
    dt = CreateObject("roDateTime")
    dt.FromSeconds(seconds)
    dt.ToLocalTime()
    return Cal_Civil(dt.GetYear(), dt.GetMonth(), dt.GetDayOfMonth() + offset)
end function

function Cal_Index(entries as object) as object
    days = {}
    for i = 0 to entries.Count() - 1
        entry = entries[i]
        if entry.time > 0
            key = Cal_LocalDay(entry.time)
            if not days.DoesExist(key) then days[key] = []
            days[key].Push(i)
        end if
    end for
    return days
end function

function Cal_Clock(dt as object, twentyFour as boolean) as string
    h = dt.GetHours()
    mm = Cal_Pad(dt.GetMinutes())
    if twentyFour then return Cal_Pad(h) + ":" + mm
    suffix = "AM"
    if h >= 12 then suffix = "PM"
    h = h mod 12
    if h = 0 then h = 12
    return h.ToStr() + ":" + mm + " " + suffix
end function
