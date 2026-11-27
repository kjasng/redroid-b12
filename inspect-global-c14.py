"""Read remote Android properties over a short-lived SSH tunnel."""
import json
import os
from pathlib import Path
import select
import socketserver
import subprocess
import threading
import time
import struct
import sys
import paramiko

root = Path(__file__).parent
adb = r'D:\Android\Sdk\platform-tools\adb.exe'
serial = '127.0.0.1:55872'
client = paramiko.SSHClient()
known = Path.home() / '.ssh' / 'known_hosts'
known.parent.mkdir(exist_ok=True)
if known.exists():
    client.load_host_keys(str(known))
client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
client.connect('192.169.96.34', port=1824, username='s',
               password=os.environ.pop('C14_CONNECTION_KEY'),
               look_for_keys=False, allow_agent=False, timeout=25,
               auth_timeout=30, banner_timeout=30)
client.save_host_keys(str(known))

if '--diagnose' in sys.argv:
    try:
        channel = client.get_transport().open_channel('direct-tcpip', ('localhost', 1), ('127.0.0.1', 65004), timeout=15)
        channel.settimeout(15)
        payload = b'host::\x00'
        command = int.from_bytes(b'CNXN', 'little')
        channel.sendall(struct.pack('<6I', command, 0x01000000, 4096, len(payload), sum(payload), command ^ 0xffffffff) + payload)
        header = b''
        while len(header) < 24:
            block = channel.recv(24 - len(header))
            if not block:
                break
            header += block
        if len(header) == 24:
            fields = struct.unpack('<6I', header)
            print('ADB handshake response:', header[:4].decode('ascii', errors='replace'), 'argument:', fields[1], 'payload bytes:', fields[3])
        else:
            print('Remote closed before a complete ADB header. Received bytes:', len(header))
        channel.close()
    finally:
        client.close()
    sys.exit(0)

class Forward(socketserver.BaseRequestHandler):
    def handle(self):
        channel = client.get_transport().open_channel(
            'direct-tcpip', ('localhost', 1), self.client_address, timeout=20)
        try:
            while True:
                ready, _, _ = select.select([self.request, channel], [], [], 30)
                for source in ready:
                    data = source.recv(65536)
                    if not data:
                        return
                    (channel if source is self.request else self.request).sendall(data)
        except OSError:
            pass
        finally:
            channel.close()

class Server(socketserver.ThreadingTCPServer):
    daemon_threads = True
    allow_reuse_address = False

def run(*args):
    result = subprocess.run([adb, *args], capture_output=True, text=True, timeout=45)
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or result.stdout.strip())
    return result.stdout.strip()

server = Server(('127.0.0.1', 55872), Forward)
threading.Thread(target=server.serve_forever, daemon=True).start()
try:
    subprocess.run([adb, 'disconnect', serial], capture_output=True, timeout=15)
    for attempt in range(3):
        response = run('connect', serial)
        print(response, flush=True)
        if 'connected to' in response:
            break
        time.sleep(2)
    run('-s', serial, 'wait-for-device')
    names = ['ro.build.version.release', 'ro.build.version.sdk', 'ro.build.fingerprint',
             'ro.product.model', 'ro.product.manufacturer', 'ro.product.brand',
             'ro.product.cpu.abi', 'ro.hardware', 'ro.board.platform',
             'ro.product.device', 'ro.product.name', 'ro.build.version.security_patch',
             'ro.product.cpu.abilist', 'ro.dalvik.vm.native.bridge']
    result = {name: run('-s', serial, 'shell', 'getprop', name) for name in names}
    result['wm_size'] = run('-s', serial, 'shell', 'wm', 'size')
    result['wm_density'] = run('-s', serial, 'shell', 'wm', 'density')
    packages = run('-s', serial, 'shell', 'pm', 'list', 'packages').splitlines()
    result['google_packages'] = [p for p in packages if any(s in p for s in ('google', 'gms', 'vending'))]
    output = root / 'global-c14-source.json'
    output.write_text(json.dumps(result, indent=2), encoding='utf-8')
    print(json.dumps(result, indent=2), flush=True)
finally:
    try:
        subprocess.run([adb, 'disconnect', serial], capture_output=True, timeout=15)
    finally:
        server.shutdown()
        server.server_close()
        client.close()
    print('Remote ADB disconnected; SSH tunnel closed.', flush=True)
