"""Exercise the patched HTTP worker with disposable credentials and no SDK."""
import http.client
import json
import os
from pathlib import Path
import secrets
import socket
import subprocess
import sys
import tempfile
import time


worker, installer = sys.argv[1:]
with tempfile.TemporaryDirectory() as root:
    home = Path(root)
    data = home / '.simlock'
    data.mkdir(mode=0o700)
    agent = data / 't3-agent.token'
    t3 = home / '.t3/userdata/secrets/simlock-device-host-c2ltbG9jay10ZXN0-YWdlbnRUb2tlbg.bin'
    env = dict(HOME=root, SIMLOCK_HOME=str(data), SIMLOCK_AGENT_TOKEN_FILE=str(agent),
               PATH=os.environ['PATH'])
    with socket.socket() as sock:
        sock.bind(('127.0.0.1', 0))
        port = sock.getsockname()[1]
    (data / 'config.json').write_text(json.dumps({
        'http': {'port': port}, 'downloads': {'policy': 'never'}, 'update': {'check': False},
    }))

    def provision():
        token = 'slk_' + secrets.token_urlsafe(32)
        subprocess.run([sys.executable, installer, 'simlock-test'], env=env,
                       input=token.encode(), check=True)
        for path in (t3, agent):
            assert path.stat().st_mode & 0o777 == 0o600
            assert path.read_text() == token
        return t3.read_text()

    def identity(token):
        conn = http.client.HTTPConnection('127.0.0.1', port, timeout=3)
        try:
            conn.request('GET', '/v1/identity', headers={'Authorization': 'Bearer ' + token})
            response = conn.getresponse()
            if response.status == 401:
                return None
            assert response.status == 200, response.status
            return json.load(response)['role']
        finally:
            conn.close()

    with subprocess.Popen(['node', worker], env=env, stdout=subprocess.DEVNULL) as daemon:
        try:
            deadline = time.monotonic() + 25
            while True:
                try:
                    assert identity('slk_' + 'a' * 43) is None
                    break
                except ConnectionRefusedError:
                    if daemon.poll() is not None or time.monotonic() >= deadline:
                        raise
                    time.sleep(0.1)
            old = provision()
            assert identity(old) == 'agent'
            new = provision()
            assert identity(old) is None
            assert identity(new) == 'agent'
            agent.unlink()
            assert identity(new) is None
        finally:
            daemon.terminate()
            daemon.wait(timeout=15)
