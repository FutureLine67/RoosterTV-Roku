"""Run the production civil-calendar model in the BrightScript interpreter."""
from pathlib import Path
import calendar
import subprocess
import shutil
import re
from datetime import datetime, timezone, timedelta
import tempfile

root = Path(__file__).resolve().parents[1]
scenarios = []
for year, month in [(2026, 3), (2026, 11), (2028, 2), (2100, 2), (2000, 2), (2026, 12)]:
    # Python's independent Gregorian calendar is Monday based.
    weekday, days = calendar.monthrange(year, month)
    weekday = (weekday + 1) % 7
    scenarios += [
        f'cells = Cal_Grid({year},{month})',
        f'if cells.Count() <> 42 then print "FAIL grid length {year}-{month}"',
        f'if cells[{weekday}].key <> "{year}-{month:02}-01" then print "FAIL weekday {year}-{month}"',
        f'if Cal_MonthDays({year},{month}) <> {days} then print "FAIL leap year {year}-{month}"',
    ]
scenarios += [
    'if Cal_Civil(2026, 13, 1).key <> "2027-01-01" then print "FAIL next year"',
    'if Cal_Civil(2026, 0, 1).key <> "2025-12-01" then print "FAIL previous year"',
    'if Cal_Civil(2028, 3, 0).key <> "2028-02-29" then print "FAIL leap day boundary"',
    'if CalendarSeconds(1797613200000#) <> 1797613200 then print "FAIL numeric cloud milliseconds"',
    'if CalendarSeconds(1797613200999#) <> 1797613200 then print "FAIL fractional cloud second"',
    'if CalendarSeconds("1797613200000") <> 1797613200 then print "FAIL string cloud milliseconds"',
    'if CalendarSeconds("bad") <> 0 then print "FAIL invalid cloud date"',
    'clock = CreateObject("roDateTime")',
    'clock.FromISO8601String("2026-12-18T00:04:00Z")',
    'if Cal_Clock(clock, false) <> "12:04 AM" then print "FAIL midnight 12-hour clock"',
    'if Cal_Clock(clock, true) <> "00:04" then print "FAIL midnight 24-hour clock"',
    'm.calendar = {visible:true, entries:["private"], profile:"old"}',
    'm.calendarEntries = ["private"]',
    'm.calendarReturn = true',
    'm.calendarPlayed = true',
    'ProgrammeCalendarReset("new")',
    'if m.calendar.visible or m.calendar.entries.Count() <> 0 or m.calendarEntries.Count() <> 0 then print "FAIL old profile calendar retained"',
    'if m.calendar.profile <> "new" or m.calendarReturn or m.calendarPlayed then print "FAIL profile playback return retained"',
    'print "Calendar dates passed"',
]
for iso, offset in [("2027-01-01T18:00:00", 0), ("2026-03-08T05:30:00", 1), ("2026-11-01T05:30:00", 1), ("2026-12-31T18:00:00", 1)]:
    seconds = int(datetime.fromisoformat(iso).replace(tzinfo=timezone.utc).timestamp())
    expected = datetime.fromtimestamp(seconds).date() + timedelta(days=offset)
    scenarios.insert(-1, f'if Cal_OffsetDate({seconds},{offset}).key <> "{expected.isoformat()}" then print "FAIL civil sports day {iso}"')
scenarios.insert(-1, 'result = Rs_EventDay({id:"football/nfl"},0,1798826400)')
scenarios.insert(-1, 'if m.requestedTail <> "scoreboard?dates=20270101&limit=50" then print "FAIL single digit sports request"')
with tempfile.TemporaryDirectory(prefix="rooster-calendar-dates-") as folder:
    runner = Path(folder, "runner.brs")
    worker = (root / "components/tasks/IptvTask.brs").read_text(encoding="utf8")
    conversion = re.search(r"(?ms)^function CalendarSeconds\(.*?^end function", worker).group()
    ui = (root / "components/LiveUi.brs").read_text(encoding="utf8")
    reset = re.search(r"(?ms)^sub ProgrammeCalendarReset\(.*?^end sub", ui).group()
    sports = (root / "components/Rooster.brs").read_text(encoding="utf8")
    event_day = re.search(r"(?ms)^function Rs_EventDay\(.*?^end function", sports).group()
    stub = '\nfunction Rs_Espn(league, tail)\nm.requestedTail=tail\nreturn {events:[]}\nend function\n'
    runner.write_text("sub Main()\n" + "\n".join(scenarios) + "\nend sub\n" + conversion + "\n" + reset + "\n" + event_day + stub, encoding="utf8")
    result = subprocess.run([shutil.which("brs") or "brs", str(root / "components/CalendarDates.brs"), str(root / "components/CalendarSeen.brs"), str(root / "components/CalendarFeedUi.brs"), str(root / "components/CalendarPreferenceUi.brs"), str(root / "components/GuideCalendarUi.brs"), str(runner)], capture_output=True, text=True)
    output = result.stdout + result.stderr
    print(output)
    if result.returncode or "FAIL" in output or "Calendar dates passed" not in output:
        raise SystemExit("Calendar date scenarios failed")
