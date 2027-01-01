#!/usr/bin/env python3
"""mkemoji.py EMOJI-TEST ANNOTATIONS DERIVED > emoji.txt - the list of the
emoji picker (hyprminix emoji), from Unicode's data:
https://unicode.org/Public/emoji/latest/emoji-test.txt and CLDR's
common/annotations/en.xml and common/annotationsDerived/en.xml.
One a line: emoji|name|words to find it with.  Without the variants of skin
color, and up to the emoji version of the font (noto-color-emoji)."""
import re, sys
import xml.etree.ElementTree as ET
MAX = 17.0
words = {}
for f in sys.argv[2:4]:
    for a in ET.parse(f).iter('annotation'):
        if a.get('type') is None:
            words[a.get('cp').replace('\ufe0f', '')] = a.text.replace(' | ', ' ')
lines = []
for l in open(sys.argv[1], encoding='utf-8'):
    m = re.match(r'[0-9A-F ]+; fully-qualified +# (\S+) E([0-9.]+) (.*)', l)
    if m and float(m[2]) <= MAX and 'skin tone' not in m[3]:
        lines.append((m[1], m[3]))
# A word that is the name of one emoji finds that one, not the astronaut too.
names = {n for _, n in lines}
# The menu shows what fits in this order: common ones, then the shortest names.
COMMON = "😀 😂 ❤️ 👍 🙏 🎉 😊 🔥 😭 🤔 👀 🚀".split()
lines.sort(key=lambda l: (COMMON.index(l[0]) if l[0] in COMMON else 99, len(l[1])))
print("# Made by mkemoji.py from Unicode's emoji-test.txt and CLDR (emoji-LICENSE.txt).")
for emoji, name in lines:
    have = set(re.findall(r'\w+', name.lower())) | names
    w = []
    for x in words.get(emoji.replace('\ufe0f', ''), '').lower().split():
        if x not in have and x not in w:
            w.append(x)
    print(f"{emoji}|{name}|{' '.join(w)}".replace('\t', ' '))
