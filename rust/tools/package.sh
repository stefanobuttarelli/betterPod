#!/bin/sh
# Package the official Knulli player. Private data is created at runtime.
set -eu
cd "$(dirname "$0")/../.."
[ -x build/rust/betterpod-rust.knulli ] || { echo "Build first: rust/tools/build.sh knulli" >&2; exit 1; }
PKG=build/rust/package
rm -rf "$PKG"
mkdir -p "$PKG/betterpod" dist
cp port/betterPod.sh "$PKG/betterPod.sh"
cp build/rust/betterpod-rust.knulli "$PKG/betterpod/betterpod"
cp -R port/betterpod/assets port/betterpod/libs "$PKG/betterpod/"
for file in port/betterpod/LICENSE* port/betterpod/THIRD_PARTY_LICENSES.md; do
  [ ! -f "$file" ] || cp "$file" "$PKG/betterpod/"
done
cp rust/README.md "$PKG/betterpod/README.md"
cp rust/WIFI_LIBRARY.md "$PKG/betterpod/WIFI_LIBRARY.md"
cp rust/VALIDATION.md "$PKG/betterpod/VALIDATION.md"
cp rust/PARITY.md "$PKG/betterpod/PARITY.md"
cp rust/CONSOLE_QA.md "$PKG/betterpod/CONSOLE_QA.md"
cp rust/BLUETOOTH_QA.md "$PKG/betterpod/BLUETOOTH_QA.md"
cp rust/THIRD_PARTY_NOTICES.txt "$PKG/betterpod/"
cp DESIGN.md "$PKG/betterpod/DESIGN.md"
python3 - "$PKG/betterpod" <<'PY'
import pathlib, sys
root = pathlib.Path(sys.argv[1])
for name in ('README.md', 'PARITY.md', 'VALIDATION.md'):
    path = root / name
    path.write_text(path.read_text().replace('(../DESIGN.md)', '(DESIGN.md)'))
PY
printf '{"application":"betterpod"}\n' > "$PKG/betterpod/.rust-app.json"
cp port/betterpod/port.json "$PKG/betterpod/port.json"
chmod +x "$PKG/betterPod.sh" "$PKG/betterpod/betterpod"
OUT="$PWD/dist/betterpod-knulli.zip"
rm -f "$OUT"
(cd "$PKG" && zip -qr -X "$OUT" betterPod.sh betterpod)
python3 - <<'PY'
import pathlib, zipfile, hashlib
p=pathlib.Path('dist/betterpod-knulli.zip')
with zipfile.ZipFile(p) as z:
 assert z.testzip() is None
 assert z.read('betterPod.sh') == pathlib.Path('port/betterPod.sh').read_bytes()
 assert not any(n.startswith(('betterpod/conf/', 'betterpod/rust-conf/')) for n in z.namelist())
 assert all(x=='betterPod.sh' or x.startswith('betterpod/') for x in z.namelist())
 assert z.read('betterpod/betterpod')==pathlib.Path('build/rust/betterpod-rust.knulli').read_bytes()
 assert z.read('betterpod/DESIGN.md')==pathlib.Path('DESIGN.md').read_bytes()
 for name in ('README.md','PARITY.md','VALIDATION.md'):
  assert '(../DESIGN.md)' not in z.read('betterpod/'+name).decode()
print(p, p.stat().st_size, hashlib.sha256(p.read_bytes()).hexdigest())
PY
