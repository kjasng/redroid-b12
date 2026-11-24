"""Stage the pinned MindTheGapps sigma prebuilts for this Redroid image."""
from pathlib import Path
import shutil
import zipfile
import hashlib

root = Path('/stage/system')
chrome = root / 'product/app/Chrome/Chrome.apk'
if hashlib.sha256(chrome.read_bytes()).hexdigest() != 'e3bd8833e0ed9223ec8ba7917507f2b320b51061c0e872e41987843c7094b0a3':
    raise RuntimeError('Chrome APK checksum does not match the verified artifact')
# Retain core services, Store, sync adapters, support XMLs/framework and feedback.
for name in ('AndroidAutoStub', 'GoogleRestore'):
    shutil.rmtree(root / 'product/priv-app' / name)
# Source-build app imports normally extract JNI libraries; do the same here.
for apk in root.rglob('*.apk'):
    with zipfile.ZipFile(apk) as archive:
        for name in archive.namelist():
            parts = name.split('/')
            if len(parts) == 3 and parts[0] == 'lib' and parts[1] in ('x86', 'x86_64') and parts[2].endswith('.so'):
                target = apk.parent / name
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(archive.read(name))
for path in root.rglob('*'):
    path.chmod(0o755 if path.is_dir() else 0o644)
