"""Проверки на хосте и в песочнице. Запуск через check.sh."""

import json
import os
import socket
import subprocess
import sys
import tempfile
import time
from pathlib import Path

import dbus

APP_ID = "nix.bwrapper.probe"
NETWORK = f"sandbox-net@{APP_ID}.service"
PASTA = f"sandbox-pasta@{APP_ID}.service"


def check(ok, name):
    if not ok:
        sys.exit(f"FAIL {name}")
    print(f"PASS {name}", flush=True)


def systemctl(*args):
    subprocess.run(["systemctl", "--user", *args], check=True, timeout=30)


def isolation(probe):
    # Достаточно слушать порт. Раздавать файлы по HTTP не нужно.
    with socket.create_server(("", 0)) as tcp, socket.socket(socket.AF_UNIX) as unix:
        unix.bind("\0sandbox-probe-host")
        unix.listen()
        devices = json.loads(subprocess.check_output(["ip", "-j", "-4", "addr"]))
        addresses = {addr["local"] for dev in devices for addr in dev["addr_info"]}
        env = dict(
            os.environ,
            SANDBOX_PROBE_UID=str(os.getuid()),
            SANDBOX_PROBE_PORT=str(tcp.getsockname()[1]),
            SANDBOX_PROBE_ADDRS=" ".join(sorted(addresses)),
            SANDBOX_PROBE_DRI="1" if Path("/dev/dri").is_dir() else "0",
        )
        subprocess.run([probe], env=env, check=True, timeout=90)

    owner = Path.home() / ".bwrapper/probe/local/share/probe-owner"
    check(owner.stat().st_uid == os.getuid(), "владелец файла на хосте")


def peer():
    with socket.create_server(("127.0.0.1", 0)) as tcp, socket.socket(socket.AF_UNIX) as unix:
        unix.bind("\0sandbox-probe-peer")
        unix.listen()
        print(tcp.getsockname()[1], flush=True)
        for listener in (unix, tcp, unix):
            with listener.accept()[0] as client:
                client.sendall(os.readlink("/proc/self/ns/net").encode())

    subprocess.run(["busctl", "--user", "list"], stdout=subprocess.DEVNULL, check=True)
    subprocess.run(["curl", "-fsS", "-m10", "-o", "/dev/null", "https://example.com"], check=True)


def concurrent_launches(probe):
    def run(*args):
        return subprocess.check_output(
            [probe, *args], stdin=subprocess.DEVNULL, text=True, timeout=30
        ).strip()

    # Исходники на хосте скрыты. Передаём код проверки через stdin.
    with open(__file__) as script:
        first = subprocess.Popen(
            ["timeout", "90", probe, "python3", "-", "peer"], stdin=script, stdout=subprocess.PIPE, text=True
        )
    namespace = run("readlink", "/proc/self/ns/net")
    port = first.stdout.readline().strip()
    check(port.isdecimal() and namespace, "два параллельных запуска")
    abstract = "ABSTRACT-CONNECT:sandbox-probe-peer"
    check(run("socat", "-", abstract) == namespace, "общий netns и абстрактный сокет")
    check(run("socat", "-", f"TCP4:127.0.0.1:{port}") == namespace, "общий loopback")

    # После switch службы и первая копия могут работать без каталога нового поколения.
    runtime = Path(os.environ["XDG_RUNTIME_DIR"]) / f"sandbox-{APP_ID}"
    with tempfile.TemporaryDirectory(dir=runtime.parent) as previous:
        runtime.rename(Path(previous) / runtime.name)
        check(run("readlink", "/proc/self/ns/net") == namespace, "повторное подключение к работающей сети")

    systemctl("kill", "--signal=KILL", PASTA)
    time.sleep(1)  # Проверяем восстановление за секунду до следующего systemctl start.
    systemctl("is-active", "--quiet", PASTA)
    check(run("socat", "-", abstract) == namespace, "тот же netns после перезапуска pasta")
    check(first.wait(timeout=20) == 0, "D-Bus и интернет первой копии после выхода второй")


def portal():
    bus = dbus.SessionBus()
    documents = bus.get_object("org.freedesktop.portal.Documents", "/org/freedesktop/portal/documents")
    return dbus.Interface(documents, "org.freedesktop.portal.FileTransfer")


def receive(key, original):
    check(not Path(original).exists(), "исходный файл скрыт")
    (path,) = portal().RetrieveFiles(key, {})
    check(Path(path).read_bytes() == b"transfer-ok", "файл получен через FileTransfer")


def file_transfer(probe):
    transfer = portal()
    with tempfile.NamedTemporaryFile(dir=Path.home()) as file, open(__file__) as script:
        file.write(b"transfer-ok")
        file.flush()
        key = transfer.StartTransfer({"writable": False})
        transfer.AddFiles(key, [dbus.types.UnixFd(file.fileno())], {})
        subprocess.run(
            [probe, "python3", "-", "receive", key, file.name], stdin=script, check=True, timeout=30
        )


def main(probe):
    systemctl("stop", PASTA, NETWORK)
    try:
        isolation(probe)
        concurrent_launches(probe)
        file_transfer(probe)
    finally:
        systemctl("stop", f"app-flatpak-{APP_ID}-*.scope", NETWORK)


if __name__ == "__main__":
    match sys.argv[1:]:
        case ["peer"]:
            peer()
        case ["receive", key, original]:
            receive(key, original)
        case [probe]:
            main(probe)
