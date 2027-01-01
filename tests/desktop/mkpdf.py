"""mkpdf.py OUT - for "pdf" of test-desktop-tools.sh: OUT/drei.pdf, three pages
in red, green and blue with a word on each, in a font that the file only
names; OUT/kaputt.pdf, half of it; OUT/emoji.html, one big emoji."""
import sys
out = sys.argv[1]
pages = [("1 0 0", "erste"), ("0 1 0", "zweite"), ("0 0 1", "dritte")]
objs = ["<</Type/Catalog/Pages 2 0 R>>",
        "<</Type/Pages/Count 3/Kids[%s]>>" % " ".join(f"{4 + 2 * i} 0 R" for i in range(3)),
        "<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>"]
for i, (color, word) in enumerate(pages):
    s = f"{color} rg 0 0 600 800 re f 1 g BT /F 40 Tf 60 730 Td (Hamburg, {word} Seite) Tj ET"
    objs += [f"<</Type/Page/Parent 2 0 R/MediaBox[0 0 600 800]/Contents {5 + 2 * i} 0 R/Resources<</Font<</F 3 0 R>>>>>>",
             f"<</Length {len(s)}>>stream\n{s}\nendstream"]
b, at = "%PDF-1.4\n", []
for i, o in enumerate(objs, 1):
    at.append(len(b))
    b += f"{i} 0 obj\n{o}\nendobj\n"
x = len(b)
b += f"xref\n0 {len(at) + 1}\n0000000000 65535 f \n" + "".join(f"{a:010d} 00000 n \n" for a in at)
b += f"trailer<</Size {len(at) + 1}/Root 1 0 R>>\nstartxref\n{x}\n%%EOF\n"
open(out + "/drei.pdf", "w").write(b)
open(out + "/kaputt.pdf", "w").write(b[:len(b) // 2])
open(out + "/emoji.html", "w").write('<!DOCTYPE html><meta charset="utf-8"><title>Smile %s</title><body style="margin:0;background:#123">'
    '<div style="font:500px/700px sans-serif;text-align:center">\U0001f600</div>' % ("\u00f6" * 9000))
