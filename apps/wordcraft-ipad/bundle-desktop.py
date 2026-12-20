"""Bundle the official local WordCraft editor, never fetch code at app runtime."""
import hashlib
import os
from pathlib import Path
import re
import subprocess
import zipfile

VERSION = "0.21.0"
HASH = "56bb1f196094694004d5439115df44375d40f852d810f1506e2b443fa4451b3f"
stem = "wordcraft-web-" + VERSION
url = f"https://github.com/storytold/wordcraft/releases/download/v{VERSION}/{stem}.zip"
out = Path(os.environ["TARGET_BUILD_DIR"]) / os.environ["UNLOCALIZED_RESOURCES_FOLDER_PATH"] / "Desktop"
archive = Path(os.environ["DERIVED_FILE_DIR"]) / (stem + ".zip")

def verified():
    return archive.is_file() and hashlib.sha256(archive.read_bytes()).hexdigest() == HASH

if not verified():
    subprocess.run(["curl", "--fail", "--location", "--proto", "=https", "--proto-redir", "=https",
                    "--retry", "3", "--max-time", "180", "--output", str(archive), url], check=True)
if not verified():
    raise SystemExit("WordCraft release checksum mismatch")

with zipfile.ZipFile(archive) as package:
    for entry in package.infolist():
        if entry.is_dir():
            continue
        key = Path(entry.filename).relative_to(stem)
        if ".." in key.parts or key.name in (".htaccess", "_headers"):
            continue
        target = out / key
        target.parent.mkdir(parents=True, exist_ok=True)
        if key.name == "index.html":
            html = package.read(entry).decode()
            assert '<canvas id="wordcraft_canvas"' in html
            html = html.replace('lang="en"', 'lang="de"').replace("Loading WordCraft", "WordCraft wird geladen")
            html = html.replace('<canvas ', '<canvas data-host="page" ')
            # No network hints on the private URL scheme. The archive is verified above.
            html = re.sub(r"<link [^>]+>", "", html)
            target.write_text(html, encoding="utf-8")
        else:
            target.write_bytes(package.read(entry))
