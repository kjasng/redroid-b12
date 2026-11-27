"""Stage Android 14 Google packages, retaining the Redroid setup flow."""
from pathlib import Path
import hashlib
import shutil
import zipfile

root = Path('/stage/system')
chrome = root / 'product/app/Chrome/Chrome.apk'
assert hashlib.sha256(chrome.read_bytes()).hexdigest() == 'e3bd8833e0ed9223ec8ba7917507f2b320b51061c0e872e41987843c7094b0a3'
for name in ('AndroidAutoStub', 'GoogleRestore', 'SetupWizard'):
    shutil.rmtree(root / 'product/priv-app' / name, ignore_errors=True)
shutil.rmtree(root / 'system_ext/priv-app/SetupWizard', ignore_errors=True)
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
