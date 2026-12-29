#!/usr/bin/env python3
"""Tests of the rules in check.py: python3 security/test_check.py"""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check                                                    # noqa: E402


def cpe(rng, version="*", name="a:b", sw="*"):
    m = {"vulnerable": True, "criteria":
         "cpe:2.3:a:%s:%s:*:*:*:*:%s:*:*" % (name, version, sw)}
    m.update(rng)
    return {"configurations": [{"nodes": [{"cpeMatch": [m]}]}]}


def cna(**ver):
    return {"affected": [{"affectedData": [
        {"product": "b", "versions": [dict(ver, status="affected")]}]}]}


class Rules(unittest.TestCase):
    def test_versions(self):
        for a, b in (("1.9", "1.10"), ("1.0rc1", "1.0"), ("9.2", "9.2p1"),
                     ("1.0.2k", "1.0.2l"), ("3.15.0a6", "3.15.0"),
                     ("2.2.2-alpha", "2.2.2"), ("0.22.0beta", "0.22.0")):
            self.assertEqual(check.cmp(a, b), -1, (a, b))
        self.assertEqual(check.cmp("1.4", "1.4.0"), 0)

    def verdict(self, version, rec, fn=check.nvd_cpe):
        c = check.Component("b", "test", version, {"nvd": ["a:b"]})
        h = check.Hole("x", c)
        r = fn(c, rec)
        if r:
            (h.why if r[0] else h.not_us).append(r[1])
        return h

    def test_nvd(self):
        fix = {"versionEndExcluding": "3.5.6"}
        self.assertTrue(self.verdict("3.5.5", cpe(fix)).why)
        h = self.verdict("3.5.10", cpe(fix))
        self.assertFalse(h.why)
        h.why.append("Debian fixed it in 3.6.4")    # another branch
        self.assertFalse(check.affected(h))
        h = self.verdict("4.19", cpe({}, version="4.20"))
        h.why.append("Debian fixed it in 4.21")     # NVD has one version only
        self.assertTrue(check.affected(h))
        self.assertIsNone(self.verdict("1", cpe({}, name="a:c")) .why or None)
        self.assertFalse(self.verdict("1", cpe({}, sw="windows")).why)

    def test_no_versions(self):
        h = self.verdict("2", cpe({}))
        self.assertTrue(check.affected(h))
        h.not_us.append("Debian fixed it in 1.9-1")
        self.assertFalse(check.affected(h))

    def test_reporter(self):
        f = check.nvd_cna
        self.assertTrue(self.verdict("1.5", cna(version="< 1.6"), f).why)
        self.assertFalse(self.verdict("1.6", cna(version="< 1.6"), f).why)
        self.assertTrue(self.verdict(
            "1.5", cna(version="0", lessThan="1.6"), f).why)
        self.assertFalse(self.verdict("1.5", cna(version="1.4"), f).why)

    def test_debian(self):
        self.assertEqual(check.upstream("1:2.3.4+dfsg1-5"), "2.3.4")
        self.assertEqual(
            check.upstream("2.12.7+dfsg+really2.9.14-2.1"), "2.9.14")

    def test_pkgsrc(self):
        self.assertEqual(sorted(check.braces("a{1,2}<3{,nb*}")),
                         ["a1<3", "a1<3nb*", "a2<3", "a2<3nb*"])

    def test_osv(self):
        aff = {"ranges": [{"type": "SEMVER", "events": [
            {"introduced": "0"}, {"fixed": "1.2.0"},
            {"introduced": "1.3.0"}, {"fixed": "1.3.4"}]}]}
        for v, hit in (("1.1.0", 1), ("1.2.0", 0), ("1.2.9", 0),
                       ("1.3.1", 1), ("1.3.4", 0), ("2.0.0", 0)):
            self.assertEqual(bool(check.osv_hit(v, aff)), bool(hit), v)


if __name__ == "__main__":
    unittest.main()
