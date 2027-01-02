"""softrepo.py PORTS_DIR OUT NEW UP WALLPAPER - for "soft" of
test-desktop-tools.sh: OUT/repo, a signed repository with the packages NEW,
what they need, and the next nb<N> of UP; their names and the version in OUT/new, up and
upv; OUT/www/w, a small website with a picture; OUT/sys, the description of
a release of the system (HyprMinix 99.0), signed with a key made here."""
import glob, os, shutil, subprocess, sys
ports, out, new, up, picture = sys.argv[1:]
sys.path.insert(0, ports + "/tests/mpkg")
import mkrepos
def find(n):
    return glob.glob(f"{ports}/build/amd64/packages/All/{n}-[0-9]*.tgz")[0]
for d in ("repo", "www", "sys"):
    shutil.rmtree(f"{out}/{d}", ignore_errors=True)
os.makedirs(out + "/repo"); os.makedirs(out + "/www/w")
for f in mkrepos.closure(ports + "/build/amd64/packages/All", new.split() + [up]):
    if not f.startswith(up + "-"):
        shutil.copy(f"{ports}/build/amd64/packages/All/{f}", out + "/repo")
v = mkrepos.next_rev(os.path.basename(find(up)))
mkrepos.bump(find(up), f"{out}/repo/{v}.tgz", v)
mkrepos.index(out + "/repo")
for f, t in ("new", new), ("up", up), ("upv", v[len(up) + 1:]):
    open(f"{out}/{f}", "w").write(t + "\n")
shutil.copy(picture, out + "/www/w/icon.png")
# A page that wants curl to read a file of its visitor.
os.makedirs(out + "/www/b")
open(out + "/www/b/index.html", "w").write(
    '<link rel="icon" href="http://localhost:8080/w/icon.png -K/tmp/evil">')
open(out + "/www/w/index.html", "w").write("""<!DOCTYPE html>
<html><head><meta charset="utf-8"><title>Mein Wiki</title>
<link rel="icon" href="tiny.svg"><link sizes="64x64" rel='icon'
 href='icon.png'>
<script>document.cookie = "wikilogin=1; max-age=99999"</script></head>
<body style="background:#123;color:#eee;font:24px sans-serif">
<h1>Mein Wiki \U0001f680 \U0001f600</h1>A web app.</body></html>
""")
os.makedirs(out + "/sys")
key, desc = out + "/test.pem", out + "/sys/system-amd64"
blob = "%s 1 " + "0" * 64 + "\n"
open(desc, "w").write("mpkg system 1\nid hyprminix\nname HyprMinix\nversion 99.0\narch amd64\n"
    "from 1.0\npackages /nowhere\nindex " + blob % "i.gz" + "archive " + blob % "a.tgz")
def openssl(*a):
    return subprocess.run(("openssl",) + a, check=True, capture_output=True).stdout
openssl("genpkey", "-algorithm", "ed25519", "-out", key)
open(out + "/test.pub", "w").write(openssl("pkey", "-in", key, "-pubout", "-outform", "DER")[-32:].hex() + "\n")
open(desc + ".sig", "w").write(openssl("pkeyutl", "-sign", "-inkey", key, "-rawin", "-in", desc).hex() + "\n")
os.unlink(key)
