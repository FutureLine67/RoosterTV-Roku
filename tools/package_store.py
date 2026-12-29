"""Build Roku store candidates with add-on operations removed from packaged code.

Default (no arguments) behavior is unchanged: it transforms the legacy
iptv-lite ZIP into dist/roostertv-roku-store-candidate.zip.

Product mode:
    python tools/package_store.py --product connect
    python tools/package_store.py --product full
transform the isolated Connect-only and Connect+Full ZIPs into separate store
candidates. Product mode removes web/setup pages, adds public_store=1 and
strips any matching add-on operations that are present, without requiring
full-app symbols to exist in the Connect-only build.
"""
import argparse
from pathlib import Path
import re
import zipfile

ROOT = Path(__file__).resolve().parents[1]
RETURNS = {
    "St_Addons": "return []",
    "St_SaveAddons": "",
    "St_AddAddon": "return false",
    "St_RemoveAddon": "return false",
    "St_MoveAddon": "return -1",
    "Addon_RequiresExtra": "return false",
    "Addon_Supports": "return false",
    "Addon_ResourceUrl": 'return ""',
    "Addon_Url": 'return ""',
    "Addon_SearchCatalogs": "return []",
    "Col_ExtractUrls": "return []",
    "Col_Import": "return 0",
    "Nuvio_PullAddons": "return []",
    "Nuvio_PushAddons": "return true",
    "Nuvio_PullCollections": "",
    "Home_ReadCache": "return invalid",
    "Vod_CinemetaSearch": "return []",
    "NextUp_Fresh": "return []",
    "menuAddons": 'return menuOf("Sources", "Manage IPTV playlists and media servers in Settings.")',
    "menuAddon": 'return menuOf("Sources", "Manage IPTV playlists and media servers in Settings.")',
}
seen = set()
pattern = re.compile(r"(?im)^(function|sub) ([a-z_0-9]+)\([^\n]*\)[^\n]*\n.*?^end \1[^\n]*", re.S)

PRODUCTS = {
    "legacy": ("dist/roostertv-roku-iptv-lite.zip", "dist/roostertv-roku-store-candidate.zip", True),
    "connect": ("dist/roostertv-roku-connect.zip", "dist/roostertv-roku-connect-store.zip", False),
    "full": ("dist/roostertv-roku-connect-full.zip", "dist/roostertv-roku-connect-full-store.zip", False),
}


def strip_operations(text):
    def replace(match):
        kind, name = match.group(1), match.group(2)
        if name not in RETURNS:
            return match.group()
        seen.add(name)
        header = match.group().splitlines()[0]
        return header + "\n    " + RETURNS[name] + "\nend " + kind
    return pattern.sub(replace, text)


def transform(source, output, strict):
    seen.clear()
    with zipfile.ZipFile(source) as original, zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED) as target:
        for name in original.namelist():
            if name.startswith("web/"):
                continue
            data = original.read(name)
            if name.endswith(".brs") and strict:
                text = strip_operations(data.decode("utf-8-sig"))
                if name == "components/tasks/ServerTask.brs":
                    text = pattern.sub(lambda m: 'sub serve()\n    m.top.status = "disabled"\nend sub'
                                       if m.group(2) == "serve" else m.group(), text)
                if name == "components/tasks/SubtitleTask.brs":
                    text = pattern.sub(lambda m: 'sub execute()\n    m.top.subs = []\nend sub'
                                       if m.group(2) == "execute" else m.group(), text)
                if name == "components/Menus.brs":
                    text = text.replace('L("Crea perfiles y elige si los addons se comparten entre ellos.")', '"Manage profiles."')
                    text = text.replace('L("Vuelve a pedir los catálogos a todos tus addons.")', '"Refresh your sources."')
                    text = "\n".join(line for line in text.splitlines()
                        if not ("addEntry(" in line and any(token in line for token in
                            ['"kbAddon"', '"kbCollection"', 'go: "addons"', 'go: "phone"', 'addon', 'Addon'])))
                if name == "components/Settings.brs":
                    text = text.replace("Vuelve a traer perfiles, addons, biblioteca, progreso y ajustes.", "Sync profiles, library, progress and settings.")
                    text = "\n".join(line for line in text.splitlines()
                        if not (".rows.Push(" in line and any(token in line.lower() for token in
                            ['addon', '"collection"', '"phone"', '"nuvioemailhelp"', '"checkupdates"'])))
                if name == "components/MainScene.brs":
                    text = text.replace('m.emptyTitle.text = L("Aún no tienes addons")', 'm.emptyTitle.text = "Add a source"')
                    text = text.replace('body = L("Conecta tu celular al mismo wifi que el Roku, abre el navegador y entra a:") + chr(10) + url + chr(10) + chr(10)',
                                        'body = "Open Settings to add an M3U playlist, Xtream account, or media server."')
                    text = text.replace('body = body + L("Desde ahí puedes agregar addons, importar colecciones y configurar todo.")', '')
                if name == "components/Auth.brs":
                    text = "\n".join(line for line in text.splitlines() if 'hint = L("Sin cuenta' not in line)
                data = text.encode("utf-8")
            elif name.startswith("web/") and name.endswith(".html"):
                data = b'<!doctype html><title>RoosterTV</title><p>Manage your sources in TV Settings.</p>'
            elif name == "manifest":
                data = re.sub(br"(?m)^public_store=[^\r\n]*", b"public_store=1", data)
                if b"public_store=" not in data:
                    data += b"\npublic_store=1\n"
            target.writestr(name, data)
    if strict:
        missing = set(RETURNS) - seen
        if missing:
            Path(output).unlink()
            raise RuntimeError("Store operations missing from package: " + ", ".join(sorted(missing)))
    with zipfile.ZipFile(output) as package:
        assert package.testzip() is None
        for name in package.namelist():
            if name.endswith(".brs"):
                text = package.read(name).decode("utf8")
                for match in (pattern.finditer(text) if strict else []):
                    key = match.group(2)
                    if key in RETURNS:
                        assert match.group().splitlines()[1].strip() == RETURNS[key], (name, key)
        manifest = package.read("manifest").decode("utf8", "replace")
        assert "public_store=1" in manifest
        if "connect_product=" in manifest:
            product = [line.split("=", 1)[1].strip() for line in manifest.splitlines() if line.startswith("connect_product=")][0]
            assert "connect_full_scene" not in manifest or product == "full"
    print(output)


def build(product="legacy"):
    if product not in PRODUCTS:
        raise SystemExit("Unknown product: " + product)
    source_rel, output_rel, strict = PRODUCTS[product]
    source = ROOT / source_rel
    output = ROOT / output_rel
    if not source.exists():
        raise SystemExit("Missing input package: " + str(source))
    transform(source, output, strict)


def main():
    parser = argparse.ArgumentParser(description="Build Roku store candidates.")
    parser.add_argument("--product", choices=sorted(PRODUCTS), default="legacy")
    args = parser.parse_args()
    build(args.product)


if __name__ == "__main__":
    main()
