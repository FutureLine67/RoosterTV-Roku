"""Exercise production sports matching with Android broadcaster fixtures."""
from pathlib import Path
import json
import re
import shutil
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
data = json.loads((root / "assets/sports-networks.json").read_text())
assert len(data["aliases"]) == 80 and len(data["excluded"]) == 14
cases = [
    (["ESPN+"], ["ESPN", "ESPN+", "ESPN Plus", "ESPN 2"], ["ESPN+", "ESPN Plus"]),
    (["ESPN"], ["ESPN", "ESPN+", "ESPN 2", "ESPN U", "ESPN News", "ESPN Deportes"], ["ESPN"]),
    (["ESPN2"], ["ESPN", "ESPN 2"], ["ESPN 2"]),
    (["FOX"], ["FOX News", "FOX Business", "FOX Sports 1", "KTVI FOX HD"], ["KTVI FOX HD"]),
    (["FS1"], ["FOX News", "FOX Sports 1", "FOX Sports 2"], ["FOX Sports 1"]),
    (["CBS"], ["KCBS CBS", "CBS News", "CBS Sports Network"], ["KCBS CBS"]),
    (["CBSSN"], ["CBS", "CBS Sports Network"], ["CBS Sports Network"]),
    (["FanDuel Sports Network - Detroit"], ["FanDuel Detroit HD", "FanDuel Midwest", "Detroit Local"], ["FanDuel Detroit HD"]),
    (["NFL Network"], ["NFLN HD", "NFL Network Replay", "NFL Network Highlights", "##### NFL Network #####"], ["NFLN HD"]),
    (["Sky Sports Main Event"], ["Sky Sports 1 HD", "Sky Sports Football"], ["Sky Sports 1 HD"]),
    (["NESN"], ["NESN HD", "NESNplus"], ["NESN HD"]),
]


def literal(value):
    return 'ParseJson("' + json.dumps(value).replace('"', '""') + '")'


lines = [
    "sub Main()",
    'event = {id:"fixture",start:"2026-12-18T18:00:00Z",home:{n:"Home Team"},away:{n:"Away Team"}}',
]
for i, (networks, names, expected) in enumerate(cases):
    lines += [
        "event.networks = " + literal(networks),
        "channels = " + literal([{"key": name, "name": name} for name in names]),
        "result = Rs_MatchGame(event,channels,{})",
        "actual = []",
        "for each row in result.matches",
        "actual.Push(row.name)",
        "end for",
        f'if actual.Join("|") <> "{"|".join(expected)}" then print "FAIL networks {i}: ";actual.Join("|")',
    ]
lines += [
    'for each stamp in ["2026-12-18T18:00Z","2026-12-18T12:00-06:00","2026-12-18T18:00:00.123Z"]',
    'event.start = stamp',
    'if Rs_MatchStart(event) <> 1797616800 then print "FAIL timestamp ";stamp',
    'event.networks = ["FOX"]',
    'result = Rs_MatchGame(event,[{key:"KTVI FOX",name:"KTVI FOX"}],{})',
    'if result.matches.Count() <> 1 then print "FAIL minute date channel handoff"',
    'end for',
    'event.start = "2026-12-18T18:00:00Z"',
    'event.networks = ["FOX"]',
    'm.blocked = {"KTVI FOX":true}',
    'result = Rs_MatchGame(event,[{key:"KTVI FOX",name:"KTVI FOX"}],{})',
    'if result.matches.Count() <> 0 then print "FAIL blocked network offered"',
    'm.blocked = {}',
    'result = Rs_MatchGame(event,[{key:"guide",name:"Local Station"}],{guide:[{a:1797616500,b:1797620400,t:"Away Team at Home Team"}]})',
    'if result.matches.Count() <> 1 then print "FAIL guide match lost"',
    'tournament = {id:"golf",start:"2026-12-18T18:00:00Z",title:"Masters Tournament",home:{},away:{},networks:[]}',
    'result = Rs_MatchGame(tournament,[{key:"golf",name:"Local Golf"}],{golf:[{a:1797616500,b:1797620400,t:"Masters Tournament"}]})',
    'if result.matches.Count() <> 1 then print "FAIL tournament guide title"',
    'print "Sports broadcaster matching passed"',
    'end sub',
    'function St_Get(key, fallback)',
    'if Left(key,13) = "rsSportBlock_" then return m.blocked',
    'return fallback',
    'end function',
]
with tempfile.TemporaryDirectory(prefix="rooster-sports-networks-") as folder:
    runner = Path(folder, "runner.brs")
    util = (root / "components/Util.brs").read_text(encoding="utf8")
    helpers = "\n".join(re.search(r"(?ms)^function " + name + r"\(.*?^end function", util).group() for name in ["IsStr", "Str_Of", "ToInt"])
    runner.write_text("\n".join(lines) + "\n" + helpers, encoding="utf8")
    result = subprocess.run([shutil.which("brs") or "brs", "--root", str(root),
                             str(root / "components/RoosterMatch.brs"), str(runner)], capture_output=True, text=True)
    output = result.stdout + result.stderr
    print(output)
    if result.returncode or "FAIL" in output or "Sports broadcaster matching passed" not in output:
        raise SystemExit("Sports broadcaster checks failed")

