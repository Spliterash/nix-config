"""nix-obtainium connector for Discord's own update server.

URL: file+https://nix-obtainium.invalid/discord/<distribution>
     ?channel=<channel>&platform=<platform>&arch=<arch>
"""
import json
import sys
import urllib.parse
import urllib.request

req = json.load(sys.stdin)
if len(req["path"]) != 1:
    sys.exit("expected discord/<distribution>?channel=&platform=&arch=")
query = urllib.parse.urlencode(
    {k: req["query"][k] for k in ("channel", "platform", "arch")}
)
url = (
    "https://discord.com/api/updates/distributions/"
    f"{urllib.parse.quote(req['path'][0])}/manifests/latest?{query}"
)
headers = {"User-Agent": "nix-obtainium"}
with urllib.request.urlopen(urllib.request.Request(url, headers=headers)) as r:
    full = json.load(r)["full"]
version = ".".join(map(str, full["host_version"]))
json.dump({"version": version, "url": full["url"]}, sys.stdout)
