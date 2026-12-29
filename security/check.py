#!/usr/bin/env python3
"""check.py - are there reported security holes in what we ship?

    security/check.py [--all] [--offline] [--only NAME] [--cache DIR]

Compares the versions of the programs and libraries in the base system
(minix) and of the packages (minix-ports) with public lists of security
holes.  The lists are downloaded whole and compared here: nothing about our
versions is sent to anybody.

    NVD      the US national vulnerability database, all years
    Debian   Debian's security tracker (often knows more than NVD)
    pkgsrc   NetBSD's list for its packages
    OSV      for Rust crates and Go modules linked into programs
    CISA     holes that are known to be used in attacks

components.toml says where a version is found and what the lists call the
program.  Every port needs an entry there, and so does every directory of
the base system with software of others: one that has none is an error, so
that nothing is left out unnoticed.

reviewed.txt holds the decisions on holes that were looked at.  Only holes
without a decision are reported.

Exit status: 0 nothing new, 1 something new, 2 the check is not complete
(a list could not be read, a component without entry or version, ...).
"""

import argparse
import concurrent.futures as cf
import datetime
import fnmatch
import gzip
import json
import os
import re
import sys
import tomllib
import urllib.request
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
TOP = os.path.dirname(HERE)
NVD = "https://nvd.nist.gov/feeds/json/cve/2.0/nvdcve-2.0-%d"
LISTS = {
    "debian.json": "https://security-tracker.debian.org/tracker/data/json",
    "pkgsrc.gz": "https://cdn.netbsd.org/pub/NetBSD/packages/vulns/"
                 "pkg-vulnerabilities.gz",
    "crates.zip": "https://osv-vulnerabilities.storage.googleapis.com/"
                  "crates.io/all.zip",
    "go.zip": "https://osv-vulnerabilities.storage.googleapis.com/Go/all.zip",
    "kev.json": "https://www.cisa.gov/sites/default/files/feeds/"
                "known_exploited_vulnerabilities.json",
}
problems = []


def problem(text):
    problems.append(text)


# --- versions ------------------------------------------------------------

PRE = {"dev": -4, "alpha": -3, "a": -3, "beta": -2, "b": -2, "pre": -1,
       "rc": -1}


def vkey(v):
    """A version as a list that can be compared; 1.0 equals 1.0.0, and
    1.0rc1 is before 1.0.  A letter after a number counts up (9.2p1, 1.0.2k)
    unless it stands for a test version."""
    out = []
    parts = re.findall(r"\d+|[a-z]+", v.lower())
    for i, p in enumerate(parts):
        if p.isdigit():
            out.append(int(p))
        elif p in PRE and (len(p) > 1 or i + 1 < len(parts)):
            out.append(PRE[p])
        elif p in ("p", "pl", "patch", "stable", "release", "final"):
            out.append(0)
        elif len(p) == 1:
            out.append(ord(p) - 96)
    while out and out[-1] == 0:
        out.pop()
    return out


def cmp(a, b):
    a, b = vkey(a), vkey(b)
    n = max(len(a), len(b))
    a += [0] * (n - len(a))
    b += [0] * (n - len(b))
    return (a > b) - (a < b)


OPS = {"<": lambda c: c < 0, "<=": lambda c: c <= 0, ">": lambda c: c > 0,
       ">=": lambda c: c >= 0, "=": lambda c: c == 0, "==": lambda c: c == 0}


# --- getting the lists -----------------------------------------------------

def fetch(url, path):
    req = urllib.request.Request(url, headers={"User-Agent": "version-check"})
    tmp = path + ".part"
    with urllib.request.urlopen(req, timeout=60) as r, open(tmp, "wb") as f:
        while True:
            b = r.read(1 << 20)
            if not b:
                break
            f.write(b)
    os.replace(tmp, path)


def fetch_nvd(year, cache):
    """A year of NVD, if it changed: the .meta file has a checksum."""
    meta = os.path.join(cache, "nvd-%d.meta" % year)
    data = os.path.join(cache, "nvd-%d.gz" % year)
    old = open(meta).read() if os.path.exists(meta) else None
    fetch(NVD % year + ".meta", meta + ".new")
    if not os.path.exists(data) or open(meta + ".new").read() != old:
        fetch(NVD % year + ".json.gz", data)
    os.replace(meta + ".new", meta)


def update(cache, years):
    jobs = {}
    with cf.ThreadPoolExecutor(6) as ex:
        for y in years:
            jobs[ex.submit(fetch_nvd, y, cache)] = "NVD %d" % y
        for name, url in LISTS.items():
            jobs[ex.submit(fetch, url, os.path.join(cache, name))] = name
        for j in cf.as_completed(jobs):
            if j.exception():
                problem("cannot download %s: %s" % (jobs[j], j.exception()))


# --- what we ship ------------------------------------------------------------

class Component:
    def __init__(self, name, where, version, conf):
        self.name, self.where, self.version = name, where, version
        self.nvd = set(conf.get("nvd", []))
        self.cna = set(conf.get("cna", [])) or \
            {p.split(":")[1].replace("_", " ") for p in self.nvd}
        self.debian = conf.get("debian", [])
        if isinstance(self.debian, str):
            self.debian = [self.debian]
        self.pkgsrc = conf.get("pkgsrc", [])
        self.since = conf.get("since")
        self.words = conf.get("words")
        self.fixed = set()      # named in its release notes

    @property
    def id(self):
        return self.where + "/" + self.name


def source_version(root, name, conf):
    """The version in a source file: what the groups of the regular
    expression match, in all its matches, joined by dots."""
    if "version" in conf:
        return conf["version"]
    path = os.path.join(root, conf["file"])
    try:
        text = open(path, errors="replace").read()
    except OSError as e:
        problem("base/%s: %s" % (name, e))
        return None
    found = re.findall(conf["regex"], text, re.M)
    if not found:
        problem("base/%s: no version in %s" % (name, conf["file"]))
        return None
    parts = [found[0]] if isinstance(found[0], tuple) else found
    if isinstance(parts[0], tuple):
        parts = [p for p in parts[0] if p]
    return ".".join(parts[:conf.get("matches", 1)])


def recipe(path):
    text = open(path).read()
    out = {}
    for var in ("VERSION", "PKGVERSION"):
        m = re.search(r"^%s=[\"']?([^\"'\s]+)" % var, text, re.M)
        if m:
            out[var] = m.group(1)
    return out, text


def components(conf, minix, ports):
    comps, locks = [], []
    known = set()
    for name, c in conf["base"].items():
        for d in c.get("dirs", []):
            if not os.path.isdir(os.path.join(minix, d)):
                problem("base/%s: no directory %s" % (name, d))
            known.add(d)
        if "none" in c:
            continue
        v = source_version(minix, name, c)
        if v:
            comps.append(Component(name, "base", v, c))
    for up in conf["scan"]["dirs"]:
        full = os.path.join(minix, up)
        for d in sorted(os.listdir(full)):
            if os.path.isdir(os.path.join(full, d)) and \
                    up + "/" + d not in known:
                problem("%s/%s has no entry in components.toml" % (up, d))

    pconf = conf["ports"]
    names = sorted(f[:-3] for f in os.listdir(os.path.join(ports, "ports"))
                   if f.endswith(".sh"))
    for name in names:
        if name not in pconf:
            problem("port %s has no entry in components.toml" % name)
            continue
        c = pconf[name]
        r, text = recipe(os.path.join(ports, "ports", name + ".sh"))
        v = c.get("version") or r.get("PKGVERSION") or r.get("VERSION")
        if not v or "$" in v:
            problem("port %s: no version" % name)
            continue
        if "none" not in c:
            comp = Component(name, "ports", v, c)
            comps.append(comp)
            if "news" in c:
                path = os.path.join(ports, c["news"].replace("{version}", v))
                try:
                    comp.fixed = set(re.findall(r"CVE-\d+-\d+", open(
                        path, errors="replace").read()))
                except OSError:
                    problem("port %s: no %s (unpack the source: "
                            "build-port.sh)" % (name, path))
        if re.search(r"^[^#]*\bcargo_build\b", text, re.M) and "lock" not in c:
            problem("port %s: Rust, but no lock file given" % name)
        for f in c.get("lock", []):
            locks.append((name, os.path.join(ports, f.replace(
                "{version}", r.get("VERSION", "")))))
        if "gostd" in c:
            g, _ = recipe(os.path.join(ports, "ports", "go.sh"))
            locks.append((name, "stdlib:" + g["VERSION"]))
        if name == "go":
            locks.append((name, "toolchain:" + r["VERSION"]))
    for name in pconf:
        if name not in names:
            problem("components.toml: there is no port %s" % name)
    return comps, locks


SURE = "sure: "


# --- holes ---------------------------------------------------------------------

class Hole:
    """What the lists say about one hole in one component."""
    def __init__(self, id, comp):
        self.id, self.comp = id, comp
        self.why = []           # lists that say our version has it
        self.not_us = []        # lists that say our version does not
        self.text, self.score, self.date = "", None, ""


def nvd_records(path):
    """The records of a file, one by one (a year has up to 700 MB)."""
    dec = json.JSONDecoder()
    buf, start = "", False
    with gzip.open(path, "rt", encoding="utf-8") as f:
        while True:
            chunk = f.read(1 << 22)
            buf += chunk
            i = 0
            if not start:
                i = buf.index("[", buf.index('"vulnerabilities"')) + 1
                start = True
            while True:
                while i < len(buf) and buf[i] in " \r\n\t,":
                    i += 1
                try:
                    o, i = dec.raw_decode(buf, i)
                except ValueError:
                    break
                yield o["cve"]
            buf = buf[i:]
            if not chunk:
                return


def nvd_score(v):
    best = None
    for k, ms in v.get("metrics", {}).items():
        if k.startswith("cvssMetric"):
            for m in ms:
                s = m["cvssData"].get("baseScore")
                if s is not None and (best is None or s > best):
                    best = s
    return best


CPE = re.compile(r"(?<!\\):")          # the separator; "\\:" is not one


def settles(version, tests):
    """Whether a range of affected versions that ours is not in tells that
    ours is fine: the range starts after it, or ends with a fix on the same
    branch (3.5.6 for our 3.5.10).  A range that only ends before ours on
    another branch, or lists single versions, does not tell: many reporters
    only name the version they tried."""
    for op, v in tests:
        if op in (">=", ">") and cmp(version, v) < 0:
            return True
        if op in ("<", "<=") and cmp(version, v) >= 0 and \
                vkey(version)[:2] == vkey(v)[:2]:
            return True
    return False


def nvd_cpe(comp, v):
    """(True, why), (False, why) or None if NVD does not name the program."""
    named = None
    for cfg in v.get("configurations", []):
        # "program AND system": only on systems that are not ours
        other = [n for n in cfg["nodes"]
                 if not any(m["vulnerable"] for m in n["cpeMatch"])]
        foreign = cfg.get("operator") == "AND" and other and all(
            m["criteria"].split(":")[2] in "oh"
            for n in other for m in n["cpeMatch"])
        for n in cfg["nodes"]:
            for m in n["cpeMatch"]:
                p = CPE.split(m["criteria"])
                if not m["vulnerable"] or p[3] + ":" + p[4] not in comp.nvd:
                    continue
                if foreign:
                    named = named or (False, "other system")
                    continue
                if p[10] not in ("*", "-") and p[10] not in ("linux", "unix"):
                    named = named or (False, "only for " + p[10])
                    continue
                if comp.since:
                    return True, "NVD names it"
                rng, ok = [], True
                for key, op in (("versionStartIncluding", ">="),
                                ("versionStartExcluding", ">"),
                                ("versionEndIncluding", "<="),
                                ("versionEndExcluding", "<")):
                    if key in m:
                        rng.append(op + m[key])
                        ok = ok and OPS[op](cmp(comp.version, m[key]))
                if not rng:
                    if p[5] in ("*", "-"):
                        rng, ok = ["all versions"], True
                    else:
                        upd = p[6] if p[6] not in ("*", "-") else ""
                        ver = p[5].replace("\\", "") + upd
                        rng, ok = ["=" + ver], cmp(comp.version, ver) == 0
                if ok:
                    return True, "NVD " + " ".join(rng)
                if settles(comp.version, [
                        re.match(r"([<>]?=?)(.*)", x).groups() for x in rng]):
                    named = (False, SURE + "NVD " + " ".join(rng))
                named = named or (False, "NVD versions")
    return named


def nvd_cna(comp, v):
    """What the reporter wrote, for records that NVD did not analyse."""
    named = None
    for a in v.get("affected", []):
        for d in a.get("affectedData", []):
            if str(d.get("product")).lower() not in comp.cna:
                continue
            if comp.since:
                return True, "reported for it"
            named = named or (False, "reporter's versions")
            for r in d.get("versions", []):
                if r.get("status") != "affected" or \
                        r.get("versionType") == "git":
                    continue
                ver = str(r.get("version", ""))
                tests = re.findall(r"(<=|>=|<|>|==?)\s*v?(\d[\w.\-]*)", ver)
                if not tests:
                    if re.match(r"v?\d", ver):
                        if "lessThan" in r or "lessThanOrEqual" in r:
                            tests = [(">=", ver)]
                        else:
                            tests = [("=", ver)]
                    for k, op in (("lessThan", "<"), ("lessThanOrEqual", "<=")):
                        if re.match(r"v?\d", str(r.get(k, ""))):
                            tests.append((op, r[k]))
                if not tests:
                    if re.fullmatch(r"[0-9a-f]{12,40}", ver):
                        continue
                    return True, "reporter: version '%s'" % ver[:30]
                if all(OPS[o](cmp(comp.version, x)) for o, x in tests):
                    return True, "reporter " + " ".join(
                        o + x for o, x in tests)
                if settles(comp.version, tests):
                    named = (False, SURE + "reporter " + " ".join(
                        o + x for o, x in tests))
    return named


def nvd_year(path, comps):
    """The holes of a year that name one of our components."""
    out = []
    by_cpe, by_cna = {}, {}
    for c in comps:
        for n in c.nvd:
            by_cpe.setdefault(n, []).append(c)
        for n in c.cna:
            by_cna.setdefault(n, []).append(c)
    for v in nvd_records(path):
        if v.get("vulnStatus") == "Rejected":
            continue
        found = {}
        if v.get("configurations"):
            for cfg in v["configurations"]:
                for n in cfg["nodes"]:
                    for m in n["cpeMatch"]:
                        name = ":".join(CPE.split(m["criteria"], 5)[3:5])
                        for c in by_cpe.get(name, ()):
                            found[c.id] = c
            check = nvd_cpe
        else:
            for a in v.get("affected", []):
                for d in a.get("affectedData", []):
                    for c in by_cna.get(str(d.get("product")).lower(), ()):
                        found[c.id] = c
            check = nvd_cna
        if not found:
            continue
        text = next((d["value"] for d in v["descriptions"]
                     if d["lang"] == "en"), "")
        for c in found.values():
            if c.since and v["published"][:4] < str(c.since):
                continue
            if c.words and not re.search(c.words, text, re.I):
                continue
            r = check(c, v)
            if r:
                out.append((v["id"], c.id, r, nvd_score(v),
                            v["published"][:10], text))
    return out


def upstream(v):
    """1:2.3.4+dfsg1-5 -> 2.3.4"""
    v = v.split(":", 1)[-1]
    if "-" in v:
        v = v.rsplit("-", 1)[0]
    v = re.sub(r"\+really", " ", v).split(" ")[-1]
    return re.split(r"[+~](?!rc|beta|alpha)", v)[0].replace("~", "")


def debian(db, comps, add):
    for c in comps:
        entries = [(cve, d) for name in c.debian
                   for cve, d in db.get(name, {}).items()
                   if "sid" in d["releases"]]
        if c.debian and not entries:
            # renamed, or removed: we would never hear of anything again
            problem("%s: Debian has no %s in its development branch" %
                    (c.id, " or ".join(c.debian)))
        for cve, d in entries:
            rel = d["releases"]["sid"]
            why = None
            if rel["status"] == "resolved":
                fix = rel["fixed_version"]
                if fix == "0":
                    add(cve, c, (False, "Debian never had it"), d)
                    continue
                up = upstream(fix)
                n = cmp(c.version, up)
                if n < 0:
                    why = "Debian fixed it in " + up
                elif n == 0 and not re.search(r"-(0|1|0\.1)$", fix):
                    why = "Debian fixed it in %s (a patch)" % fix
            elif rel["status"] == "open":
                sid = upstream(rel["repositories"].get("sid", "0"))
                if cmp(c.version, sid) <= 0:
                    why = "Debian has no fix yet (%s)" % sid
            if why:
                add(cve, c, (True, why), d)
            elif rel["status"] == "resolved":
                add(cve, c, (False, "Debian fixed it in " + fix), d)


def braces(p):
    m = re.search(r"\{([^{}]*)\}", p)
    if not m:
        return [p]
    return [x for alt in m.group(1).split(",")
            for x in braces(p[:m.start()] + alt + p[m.end():])]


def pkgsrc(path, comps, add):
    names = {}
    for c in comps:
        for n in c.pkgsrc:
            names.setdefault(n, []).append(c)
    n = 0
    for line in gzip.open(path, "rt", errors="replace"):
        f = line.split()
        if len(f) != 3 or line[0] == "#":
            continue
        n += 1
        for p in braces(f[0]):
            m = re.match(r"([^<>=]+?)((?:[<>]=?[^<>]+)+)$", p)
            if m:
                name, tests = m.group(1), re.findall(
                    r"([<>]=?)([^<>]+)", m.group(2))
            else:
                name, tests = p.rsplit("-", 1) if "-" in p else (p, "*"), None
                name, pat = name
            for c in names.get(name, []):
                if tests is None:
                    ok = fnmatch.fnmatch(c.version, pat)
                else:
                    ok = True
                    for op, v in tests:
                        up, _, nb = v.partition("nb")
                        if nb and op == "<":    # fixed by a patch of pkgsrc
                            op = "<="
                        ok = ok and OPS[op](cmp(c.version, up))
                ids = re.findall(r"CVE-\d+-\d+", f[2]) or [f[2]]
                for i in ids:
                    add(i, c, (ok, "pkgsrc " + f[0]) if ok else
                        (False, "pkgsrc " + f[0]), {"description": f[1]})
    if n < 1000:
        problem("pkgsrc list: only %d entries" % n)


# --- Rust and Go -----------------------------------------------------------------

def modules(locks):
    """What is linked in: (kind, name, version) -> ports"""
    out = {}
    for port, path in locks:
        m = re.fullmatch(r"(stdlib|toolchain):(.*)", path)
        if m:
            out.setdefault(("go",) + m.groups(), set()).add(port)
            continue
        try:
            text = open(path).read()
        except OSError:
            problem("port %s: no %s (unpack the source: build-port.sh)" %
                    (port, path))
            continue
        if path.endswith("Cargo.lock"):
            for p in tomllib.loads(text).get("package", []):
                if "source" in p:
                    out.setdefault(("rust", p["name"], p["version"]),
                                   set()).add(port)
        else:
            for m in re.finditer(r"^(?:require\s+|\t)([\w.\-/~]+\.[\w.\-/~]+)"
                                 r"\s+v(\S+)", text, re.M):
                out.setdefault(("go", m.group(1), m.group(2)),
                               set()).add(port)
    return out


def osv_hit(version, aff):
    if version in aff.get("versions", []):
        return "listed"
    for r in aff.get("ranges", []):
        if r["type"] != "SEMVER":
            continue
        hit = None
        for e in sorted(r["events"], key=lambda e: vkey(
                next(iter(e.values())))):
            k, v = next(iter(e.items()))
            if k == "introduced" and (v == "0" or cmp(version, v) >= 0):
                hit = ">=" + v
            elif k == "fixed" and cmp(version, v) >= 0:
                hit = None
            elif k == "fixed" and hit:
                return hit + " <" + v
            elif k == "last_affected" and cmp(version, v) > 0:
                hit = None
        if hit:
            return hit + ", no fix"
    return None


def osv(path, kind, mods, add):
    by = {}
    for (k, name, ver), ports in mods.items():
        if k == kind:
            by.setdefault(name, []).append((ver, ports))
    z = zipfile.ZipFile(path)
    for n in z.namelist():
        o = json.loads(z.read(n))
        if o.get("withdrawn"):
            continue
        for a in o.get("affected", []):
            for ver, ports in by.get(a.get("package", {}).get("name"), []):
                hit = osv_hit(ver, a)
                if not hit:
                    continue
                ids = [i for i in o.get("aliases", [])
                       if i.startswith("CVE")] or [o["id"]]
                info = a.get("database_specific", {}).get("informational")
                c = Component(a["package"]["name"], kind, ver, {})
                add(ids[0], c, (True, "%s %s" % (o["id"], hit)), {
                    "description": "[%s] %s%s" % (
                        ", ".join(sorted(ports)),
                        info + ": " if info else "",
                        o.get("summary") or o.get("details", ""))},
                    o.get("published", "")[:10])


def affected(h):
    """Whether we probably have the hole, when the lists do not agree."""
    if not h.why:
        return False
    if any(w.startswith(SURE) for w in h.not_us):
        return False
    # No versions at all, or no last one, against somebody who knows the fix
    vague = all(w == "NVD all versions" or
                re.fullmatch(r"reporter >=\S+", w) or
                w.startswith("Debian has no fix") for w in h.why)
    return not (vague and h.not_us)


# --- decisions ---------------------------------------------------------------------

STATES = ("fixed", "unaffected", "later")


def reviewed(path):
    """ID  component  state  reason; ID and component may be patterns."""
    out = []
    for n, line in enumerate(open(path), 1):
        line = line.split("#", 1)[0].strip()
        if not line:
            continue
        f = line.split(None, 3)
        if len(f) < 4 or f[2] not in STATES:
            problem("reviewed.txt:%d: not 'ID component state reason'" % n)
            continue
        out.append(f + [n])
    return out


def main():
    ap = argparse.ArgumentParser(
        description="Look for reported security holes in what we ship.")
    ap.add_argument("--cache", default=os.path.join(TOP, "build", "security"))
    ap.add_argument("--offline", action="store_true",
                    help="use the lists downloaded last time")
    ap.add_argument("--all", action="store_true",
                    help="also show the holes that have a decision")
    ap.add_argument("--only", help="only components with this name (pattern)")
    ap.add_argument("--versions", action="store_true",
                    help="show the versions found and stop")
    ap.add_argument("--minix", default=None)
    ap.add_argument("--ports", default=None)
    ap.add_argument("--json", help="also write the result to this file")
    args = ap.parse_args()

    def tree(name, probe):
        for d in (os.path.join(TOP, name), os.path.join(TOP, "..", name)):
            if os.path.exists(os.path.join(d, probe)):
                return os.path.realpath(d)
        sys.exit("check.py: no %s" % name)
    minix = args.minix or tree("minix", "build.sh")
    ports = args.ports or tree("minix-ports", "build-port.sh")

    conf = tomllib.load(open(os.path.join(HERE, "components.toml"), "rb"))
    comps, locks = components(conf, minix, ports)
    mods = modules(locks)
    if args.versions:
        for c in comps:
            print("%-30s %s" % (c.id, c.version))
        for (k, n, v), p in sorted(mods.items()):
            print("%-30s %s  (%s)" % (k + "/" + n, v, ", ".join(sorted(p))))
        for p in problems:
            print("PROBLEM: " + p)
        return 2 if problems else 0

    os.makedirs(args.cache, exist_ok=True)
    years = range(2002, datetime.date.today().year + 1)
    if not args.offline:
        update(args.cache, years)
    cache = lambda n: os.path.join(args.cache, n)

    # Old versions of well-known programs, which must be found: a list that
    # changed its format would otherwise look like good news.
    probes = [Component(n, "probe", v, c) for n, v, c in (
        ("nvd", "2.0.1", {"nvd": ["libexpat_project:libexpat"]}),
        ("debian", "2.0.1", {"debian": "expat"}),
        ("pkgsrc", "2.0.1", {"pkgsrc": ["expat"]}))]
    comps += probes
    mods[("rust", "time", "0.1.42")] = {"probe"}
    mods[("go", "stdlib", "1.20.0")] = \
        mods.get(("go", "stdlib", "1.20.0"), set()) | {"probe"}

    holes, byid = {}, {c.id: c for c in comps}

    def add(cve, comp, verdict, info, date="", score=None):
        h = holes.setdefault((cve, comp.id, comp.version), Hole(cve, comp))
        (h.why if verdict[0] else h.not_us).append(verdict[1])
        if cve in comp.fixed and not h.not_us:
            h.not_us.append(SURE + "named in the release notes")
        h.text = max(h.text, info.get("description", ""), key=len)
        h.date = h.date or date
        h.score = score if score is not None else h.score

    def step(name, fn):
        try:
            fn()
        except Exception as e:
            problem("cannot read %s: %s: %s" % (name, type(e).__name__, e))

    def nvd():
        with cf.ProcessPoolExecutor(6) as ex:
            jobs = {ex.submit(nvd_year, cache("nvd-%d.gz" % y), comps): y
                    for y in reversed(years)}
            for j in cf.as_completed(jobs):
                if j.exception():
                    problem("cannot read NVD %d: %s" % (jobs[j],
                                                        j.exception()))
                    continue
                for cve, cid, r, score, date, text in j.result():
                    add(cve, byid[cid], r, {"description": text}, date, score)
    step("NVD", nvd)
    step("Debian", lambda: debian(json.load(open(cache("debian.json"))),
                                  comps, add))
    step("pkgsrc", lambda: pkgsrc(cache("pkgsrc.gz"), comps, add))
    step("OSV Rust", lambda: osv(cache("crates.zip"), "rust", mods, add))
    step("OSV Go", lambda: osv(cache("go.zip"), "go", mods, add))
    kev = set()
    step("CISA", lambda: kev.update(
        v["cveID"] for v in json.load(open(cache("kev.json")))
        ["vulnerabilities"]))
    if len(kev) < 1000:
        problem("CISA list: only %d entries" % len(kev))

    found = {}
    for (cve, cid, ver), h in holes.items():
        if h.why and cid.startswith("probe/"):
            found[cid] = found.get(cid, 0) + 1
        if h.why and ver == "0.1.42" and cid == "rust/time":
            found["rust"] = 1
        if h.why and ver == "1.20.0" and cid == "go/stdlib":
            found["go"] = found.get("go", 0) + 1
    for k, n in (("probe/nvd", 20), ("probe/debian", 20), ("probe/pkgsrc", 20),
                 ("rust", 1), ("go", 20)):
        if found.get(k, 0) < n:
            problem("%s: only %d holes found in an old version that has more"
                    % (k, found.get(k, 0)))

    decisions = reviewed(os.path.join(HERE, "reviewed.txt"))
    used, new, later, done = set(), [], [], []
    for (cve, cid, ver), h in holes.items():
        if not affected(h) or cid.startswith("probe/") or \
                (cid, ver) in (("rust/time", "0.1.42"),
                               ("go/stdlib", "1.20.0")):
            continue
        if args.only and not fnmatch.fnmatch(h.comp.name, args.only):
            continue
        for d in decisions:
            if fnmatch.fnmatch(cve, d[0]) and fnmatch.fnmatch(cid, d[1]):
                used.add(d[4])
                h.state = d[2], d[3]
                (later if d[2] == "later" else done).append(h)
                break
        else:
            h.state = None
            new.append(h)

    order = lambda h: (h.id not in kev, -(h.score or 5), h.id)
    if args.json:
        json.dump([dict(id=h.id, component=h.comp.id, version=h.comp.version,
                        score=h.score, date=h.date, exploited=h.id in kev,
                        why=h.why, not_us=h.not_us, text=h.text,
                        state=h.state)
                   for h in sorted(new + later + done, key=order)],
                  open(args.json, "w"), indent=1)

    def show(hs):
        groups = {}
        for h in sorted(hs, key=order):
            groups.setdefault((h.comp.id, h.comp.version), []).append(h)
        for (cid, ver), g in groups.items():
            print("\n%s %s" % (cid, ver))
            for h in g:
                print("  %-16s %4s %s%s  %s" % (
                    h.id, h.score if h.score is not None else "-", h.date,
                    "  USED IN ATTACKS" if h.id in kev else "",
                    "; ".join(h.why)))
                if h.not_us:
                    print("      but: " + "; ".join(sorted(set(h.not_us))))
                if h.state:
                    print("      %s: %s" % h.state)
                t = " ".join(h.text.split())
                print("      " + (t[:220] + "..." if len(t) > 220 else t))

    show(new)
    if args.all:
        print("\n--- with a decision")
        show(later + done)
    print("\n%d components, %d Rust and Go modules" %
          (len(comps) - len(probes), len(mods) - 2))
    print("new: %d   to do later: %d   fixed here or not affected: %d" %
          (len(new), len(later), len(done)))
    todo = {}
    for h in later:
        todo.setdefault(h.comp.id, []).append(h)
    if todo:
        print("\nto do later (--all shows the holes):")
        for cid, hs in sorted(todo.items(), key=lambda t: -max(
                h.score or 0 for h in t[1])):
            print("  %-22s %3d  worst %-4s %s" % (
                cid, len(hs), max(h.score or 0 for h in hs) or "?",
                "; ".join(dict.fromkeys(h.state[1] for h in hs))[:150]))
    if not args.only:
        for d in decisions:
            if d[4] not in used:
                print("reviewed.txt:%d: %s %s is not needed any more" %
                      (d[4], d[0], d[1]))
    for p in problems:
        print("PROBLEM: " + p)
    return 2 if problems else 1 if new else 0


if __name__ == "__main__":
    sys.exit(main())
