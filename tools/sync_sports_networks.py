"""Export broadcaster name rules from the owned Android TV matcher."""
from pathlib import Path
import json
import re

root = Path(__file__).resolve().parents[1]
source = (root.parent / "AndroidTV/app/src/main/java/com/nuvio/tv/livetv/sports/SportsMatcher.kt").read_text(encoding="utf8")


def rules(name):
    block = source.split("private val " + name + ":", 1)[1].split("\n        )", 1)[0]
    result = {}
    for key, values in re.findall(r'"([^"\n]+)" to listOf\(([^)]+)\)', block):
        result[key] = re.findall(r'"([^"\n]+)"', values)
    if not result:
        raise ValueError("No Android broadcaster rules found: " + name)
    return result


data = {"aliases": rules("NETWORKS"), "excluded": rules("NETWORK_NOT")}
output = root / "assets/sports-networks.json"
output.write_text(json.dumps(data, separators=(",", ":")) + "\n", encoding="utf8")
print(f"Exported {len(data['aliases'])} broadcaster aliases and {len(data['excluded'])} exclusion rules")
