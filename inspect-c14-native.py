"""Collect C-14 properties through Windows OpenSSH; close only our tunnel."""
import json
import os
from pathlib import Path
import socket
import subprocess
import tempfile
import time

root = Path(__file__).parent
adb = r'D:\Android\Sdk\platform-tools\adb.exe'
serial = '127.0.0.1:55873'
with tempfile.TemporaryDirectory(prefix='c14-ssh-') as directory:
    askpass = Path(directory) / 'askpass.cmd'
    askpass.write_text('@echo off\r\necho %C14_CONNECTION_KEY%\r\n')
    env = os.environ.copy()
    env.update(SSH_ASKPASS=str(askpass), SSH_ASKPASS_REQUIRE='force', DISPLAY='c14')
    log = open(Path(directory) / 'ssh.log', 'w+')
    ssh = subprocess.Popen(['ssh.exe', '-v', '-oStrictHostKeyChecking=accept-new',
        '-oExitOnForwardFailure=yes', '-oConnectTimeout=20', '-oNumberOfPasswordPrompts=1',
        '-p', '1824', '-L', '127.0.0.1:55873:localhost:1', '-N', 's@192.169.96.34'],
        stdin=subprocess.DEVNULL, stdout=log, stderr=log, env=env,
        creationflags=subprocess.CREATE_NO_WINDOW)
    def run(*args):
        r = subprocess.run([adb, *args], capture_output=True, text=True, timeout=25)
        if r.returncode:
            raise RuntimeError(r.stderr.strip() or r.stdout.strip())
        return r.stdout.strip()
    try:
        for _ in range(25):
            if ssh.poll() is not None:
                raise RuntimeError('Native SSH exited before forwarding was ready.')
            try:
                with socket.create_connection(('127.0.0.1', 55873), timeout=1):
                    break
            except OSError:
                time.sleep(1)
        print(run('connect', serial), flush=True)
        time.sleep(3)
        print('ADB state:', run('-s', serial, 'get-state'), flush=True)
        names = ['ro.build.version.release', 'ro.build.version.sdk', 'ro.build.fingerprint',
                 'ro.product.model', 'ro.product.manufacturer', 'ro.product.brand',
                 'ro.product.cpu.abi', 'ro.hardware', 'ro.board.platform',
                 'ro.product.device', 'ro.product.name', 'ro.build.version.security_patch',
                 'ro.product.cpu.abilist', 'ro.dalvik.vm.native.bridge']
        data = {name: run('-s', serial, 'shell', 'getprop', name) for name in names}
        data['wm_size'] = run('-s', serial, 'shell', 'wm', 'size')
        data['wm_density'] = run('-s', serial, 'shell', 'wm', 'density')
        data['google_packages'] = [p for p in run('-s', serial, 'shell', 'pm', 'list', 'packages').splitlines()
                                   if any(s in p for s in ('google', 'gms', 'vending'))]
        (root / 'global-c14-source.json').write_text(json.dumps(data, indent=2), encoding='utf-8')
        print(json.dumps(data, indent=2), flush=True)
    finally:
        subprocess.run([adb, 'disconnect', serial], capture_output=True, timeout=15)
        ssh.terminate()
        ssh.wait(timeout=10)
        log.seek(0)
        for line in log:
            if any(s in line for s in ('Authenticated to', 'connect failed', 'Permission denied', 'open failed', 'Connection closed')):
                print(line.strip())
        log.close()
        print('Native SSH tunnel closed.', flush=True)
