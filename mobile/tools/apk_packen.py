"""Verkleinert die APK: Texturen komprimiert ablegen. Aufruf: python apk_packen.py ein.apk aus.apk  (danach zipalign und apksigner)"""
import sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as a, zipfile.ZipFile(sys.argv[2], "w") as b:
    for i in a.infolist():
        if i.filename.startswith("META-INF/"): continue  # alte Signatur
        z = i.compress_type == zipfile.ZIP_DEFLATED or i.filename.endswith((".ctex", ".scn", ".fontdata", ".so"))
        n = zipfile.ZipInfo(i.filename, (2026, 1, 1, 0, 0, 0)); n.compress_type = zipfile.ZIP_DEFLATED if z else zipfile.ZIP_STORED; n.external_attr = i.external_attr
        b.writestr(n, a.read(i), compresslevel=9)
