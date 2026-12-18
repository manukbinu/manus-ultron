"""The desktop launcher starts OmniRoute only when Ultron is configured to use it."""

from __future__ import annotations

import pytest

ultron_desktop = pytest.importorskip("ultron.ultron_desktop")


@pytest.mark.parametrize(
    ("url", "expected"),
    [
        (None, True),
        ("http://127.0.0.1:20128", True),
        ("http://localhost:20128/", True),
        ("http://127.0.0.1:4000", False),
        ("http://router.example:20128", False),
        ("https://api.example.com/201280", False),
    ],
)
def test_uses_local_omniroute(monkeypatch, url, expected):
    if url is None:
        monkeypatch.delenv("OMNIROUTE_URL", raising=False)
    else:
        monkeypatch.setenv("OMNIROUTE_URL", url)
    assert ultron_desktop._uses_local_omniroute() is expected


def test_ensure_services_skips_router_wait_with_direct_provider(monkeypatch, tmp_path):
    """With ULTRON_PROVIDER set, startup must not wait for OmniRoute's port."""
    monkeypatch.setenv("ULTRON_PROVIDER", "nvidia")
    monkeypatch.setattr(ultron_desktop, "HOME_DIR", tmp_path)
    monkeypatch.setattr(ultron_desktop, "_port_open", lambda port: port != 20128)
    monkeypatch.setattr(ultron_desktop, "_is_ultron", lambda port: True)
    monkeypatch.setattr(ultron_desktop, "_is_hud", lambda port: True)
    sleeps: list[float] = []
    monkeypatch.setattr(ultron_desktop.time, "sleep", sleeps.append)
    ultron_desktop.ensure_services()
    assert sleeps == []


class _Proc:
    def __init__(self, code):
        self.returncode = code

    def poll(self):
        return self.returncode


def _run_watch(monkeypatch, proc, healthy, checks):
    """Run _keep_alive for `checks` rounds; return the restarts it made."""
    started: list[_Proc] = []
    stop = ultron_desktop.threading.Event()
    monkeypatch.setattr(ultron_desktop, "_STOPPING", stop)
    rounds = iter([False] * checks + [True])
    delays: list[float] = []
    monkeypatch.setattr(stop, "wait", lambda t: delays.append(t) or next(rounds))
    monkeypatch.setattr(ultron_desktop, "_CHILDREN", [proc])

    def start():
        new = _Proc(1)  # keeps failing, like a server started while offline
        started.append(new)
        return new

    ultron_desktop._keep_alive("server", proc, start, healthy)
    return started, delays


def test_watch_restarts_exited_process_with_backoff(monkeypatch):
    """A server that exited (no internet at login) is started again, ever slower."""
    first = _Proc(1)
    started, delays = _run_watch(monkeypatch, first, lambda: False, checks=6)
    assert len(started) == 6
    assert delays == [15, 30, 60, 120, 240, 300, 300]
    assert first not in ultron_desktop._CHILDREN  # dead PIDs are forgotten


def test_watch_leaves_running_or_healthy_alone(monkeypatch):
    started, _ = _run_watch(monkeypatch, _Proc(None), lambda: False, checks=3)
    assert started == []  # still running
    started, _ = _run_watch(monkeypatch, _Proc(1), lambda: True, checks=3)
    assert started == []  # another copy of ours already serves


def test_watch_never_restarts_once_quitting(monkeypatch):
    stop = ultron_desktop.threading.Event()
    monkeypatch.setattr(ultron_desktop, "_STOPPING", stop)

    def wait(_t):
        stop.set()  # quitting starts during this check
        return False

    monkeypatch.setattr(stop, "wait", wait)
    started: list[int] = []
    ultron_desktop._keep_alive(
        "server", _Proc(1), lambda: started.append(1), lambda: False
    )
    assert started == []
