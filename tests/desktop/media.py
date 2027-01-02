#!/usr/bin/env python3
# media.py MINIX-DIR PREFIX - what the player showed (PREFIX-1.ppm to -4.ppm:
# twice playing, twice paused; PREFIX-web.ppm: a film in the browser) and played (PREFIX.wav: a tone of 440 Hz).
import sys
sys.dont_write_bytecode = True
minix, prefix = sys.argv[1:]
sys.path.insert(0, minix + '/minix/drivers/audio/hda/test')
from gate import split, heard, is_tone

bad = 0
def check(text, good):
    global bad
    bad += not good
    print('TOOLS: %s %s' % ('ok  ' if good else 'FAIL', text))

def pixels(n):	# without the bar, whose clock goes on
    f = open('%s-%s.ppm' % (prefix, n), 'rb').read().split(b'\n', 3)
    w, h = map(int, f[1].split())
    return f[3][3 * w * 40:]
def same(a, b):
    return sum(a[i:i + 3] == b[i:i + 3] for i in range(0, len(a), 3)) / (len(a) // 3)

p = [pixels(n) for n in (1, 2, 3, 4)]
colors = {p[0][i:i + 3] for i in range(0, len(p[0]), 3 * 97)}
strong = [c for c in colors if max(c) > 200 and min(c) < 60]
check('a picture, %d colors' % len(colors), len(strong) >= 5)
check('it moves: %.1f %% the same' % (100 * same(p[0], p[1])), same(p[0], p[1]) < .999)
check('the Play key pauses: %.3f %% the same' % (100 * same(p[2], p[3])), same(p[2], p[3]) > .9999)
web = pixels('web')
colors = {web[i:i + 3] for i in range(0, len(web), 3 * 97)}
strong = [c for c in colors if max(c) > 200 and min(c) < 60]
check('a film in the browser, %d colors' % len(colors), len(strong) >= 5)
parts = split(heard(prefix + '.wav'))
check('sound, %d times: before and after the pause, the second file, three in the browser' % len(parts),
    len(parts) == 6)
for x in parts:
    check('a clean tone, %.1f s' % (len(x) / 48000), is_tone(x, 440, len(x) / 48000, .125, 'tone', -40))
sys.exit(bad != 0)
