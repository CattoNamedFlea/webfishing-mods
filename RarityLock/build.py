import hashlib
import json
import pathlib
import re
import struct
import zipfile

ROOT = pathlib.Path(__file__).parent
REPO = "https://github.com/CattoNamedFlea/webfishing-mods"
DEPENDENCIES = ["NotNet-GDWeave-2.0.14", "PuppyGirl-TackleBox-0.5.2"]


def pack(files):
    paths = {}
    for name, data in files.items():
        raw = name.encode()
        paths[raw + b"\0" * (-len(raw) % 4)] = data
    offset = 88 + sum(36 + len(path) for path in paths)
    index = b"GDPC" + struct.pack("<4I", 1, 3, 5, 0) + b"\0" * 64 + struct.pack("<I", len(paths))
    body = b""
    for path, data in paths.items():
        index += struct.pack("<I", len(path)) + path
        index += struct.pack("<QQ", offset + len(body), len(data)) + hashlib.md5(data).digest()
        body += data
    return index + body


def build():
    manifest = (ROOT / "manifest.json").read_bytes()
    meta = json.loads(manifest)["Metadata"]
    name = meta["Name"]
    package = {
        "name": name,
        "author": meta["Author"],
        "version_number": meta["Version"],
        "website_url": f"{REPO}/tree/HEAD/{name}" if REPO else "",
        "description": meta["Description"],
        "dependencies": DEPENDENCIES,
    }
    icon = (ROOT / "icon.png").read_bytes()
    readme = (ROOT / "README.md").read_text(encoding="utf-8")
    if REPO:
        images = REPO.replace("github.com", "raw.githubusercontent.com") + f"/HEAD/{name}/images/"
        readme = readme.replace("](images/", "](" + images)
    else:
        readme = re.sub(r"!\[.*?\]\(images/.*?\)\n\n", "", readme)
    readme = readme.encode()
    script = (ROOT / "src" / "main.gd").read_bytes().replace(b"\r\n", b"\n")
    mod = f"GDWeave/mods/{name}/"
    files = {
        "icon.png": icon,
        "manifest.json": json.dumps(package, indent=2).encode(),
        "README.md": readme,
        mod + "manifest.json": manifest,
        mod + "icon.png": icon,
        mod + "README.md": readme,
        mod + f"{name}.pck": pack({f"res://mods/{name}/main.gd": script}),
    }
    out = ROOT / "dist" / f"{meta['Author']}-{name}-{meta['Version']}.zip"
    out.parent.mkdir(exist_ok=True)
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as archive:
        for path, data in files.items():
            archive.writestr(path, data)
    print("Built", out)


if __name__ == "__main__":
    build()
