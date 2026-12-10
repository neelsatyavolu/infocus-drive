"""Role folders: Portal roles → NAS group members, and the userd side that applies them."""

from __future__ import annotations

import importlib.util
import os
import sys
from pathlib import Path
from types import SimpleNamespace

import pytest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "app"))

import fsops  # noqa: E402
import role_groups  # noqa: E402
from config import get_settings  # noqa: E402


def _load_userd():
    spec = importlib.util.spec_from_file_location("userd", ROOT / "scripts" / "userd.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


ENTRIES = [
    {"email": "ep@example.org", "name": "", "role": "EXECUTIVE_PRODUCER"},
    {"email": "boss@example.org", "name": "", "role": "SUPER_ADMIN"},
    {"email": "adv@example.org", "name": "", "role": "ADVISER"},
    {"email": "ap@example.org", "name": "", "role": "ASSOCIATE_PRODUCER"},
    {"email": "student1@example.org", "name": "", "role": ""},
]


def test_wanted_emails_splits_roles():
    wanted = role_groups.wanted_emails(ENTRIES)
    assert wanted == {
        role_groups.EP_GROUP: ["adv@example.org", "boss@example.org", "ep@example.org"],
        role_groups.ALL_GROUP: [
            "adv@example.org", "ap@example.org", "boss@example.org", "ep@example.org",
        ],
    }


def test_wanted_emails_none_without_roles():
    # An older Portal (no role field) or a failed fetch must never empty the groups.
    assert role_groups.wanted_emails([]) is None
    assert role_groups.wanted_emails([{"email": "a@example.org", "name": ""}]) is None


def test_sync_sends_nas_usernames(monkeypatch):
    monkeypatch.setenv("USERD_TOKEN", "t")
    get_settings.cache_clear()
    sent = {}

    class FakeClient:
        def __init__(self, *_a):
            pass

        def set_role_groups(self, groups):
            sent.update(groups)
            return {"status": "ok", "groups": {}}

        def close(self):
            pass

    names = {"ep@example.org": "ep1", "boss@example.org": "boss", "ap@example.org": "ap1"}
    monkeypatch.setattr(role_groups, "fetch_roster_entries", lambda: ENTRIES)
    monkeypatch.setattr(role_groups, "UserdClient", FakeClient)
    monkeypatch.setattr(
        role_groups,
        "resolve_nas_user",
        lambda email, extra_allow_emails=None: SimpleNamespace(username=names[email]) if email in names else None,
    )
    assert role_groups.sync_role_groups()["ok"] is True
    assert sent == {
        role_groups.EP_GROUP: ["boss", "ep1"],
        role_groups.ALL_GROUP: ["ap1", "boss", "ep1"],
    }

    monkeypatch.setenv("PACKAGES_SERVICE_USER", "svc")
    get_settings.cache_clear()
    role_groups.sync_role_groups()
    assert sent[role_groups.EP_GROUP] == ["boss", "ep1", "svc"]


def test_sync_skips_when_roster_has_no_roles(monkeypatch):
    monkeypatch.setenv("USERD_TOKEN", "t")
    get_settings.cache_clear()
    monkeypatch.setattr(role_groups, "fetch_roster_entries", lambda: [])
    monkeypatch.setattr(role_groups, "UserdClient", lambda *_a: pytest.fail("must not call userd"))
    assert role_groups.sync_role_groups()["ok"] is False


def test_userd_sets_only_role_groups(monkeypatch):
    userd = _load_userd()
    calls: list[list[str]] = []
    monkeypatch.setattr(userd, "linux_users", lambda: {"ep1": 1100, "ap1": 1101})
    monkeypatch.setattr(userd, "host_group_gids", lambda: {"infocus-eps": 1003, "infocus-producers": 1004})
    monkeypatch.setattr(userd, "host_ok", lambda args, stdin=None: (calls.append(args) or True, ""))
    monkeypatch.setattr(userd, "host_run", lambda args, stdin=None: calls.append(args))

    result = userd.set_role_groups({
        "infocus-eps": ["ep1", "ghost", "bad name"],
        "infocus-producers": ["ap1", "ep1"],
        "admin": ["ep1"],
    })

    assert set(result["groups"]) == {"infocus-eps", "infocus-producers"}
    gpasswd = [c for c in calls if c[0].endswith("gpasswd")]
    assert ["/usr/bin/gpasswd", "-M", "ep1", "infocus-eps"] in gpasswd
    assert ["/usr/bin/gpasswd", "-M", "ap1,ep1", "infocus-producers"] in gpasswd
    assert all(c[-1] != "admin" for c in gpasswd)
    assert ["/bin/chmod", "2770", "/volume2/InFocus Drive/Executive Producers"] in calls


def test_userd_creates_missing_group_after_last_gid(monkeypatch):
    userd = _load_userd()
    calls: list[list[str]] = []
    monkeypatch.setattr(userd, "host_group_gids", lambda: {"InFocus Members": 1000, "Camp": 1002})
    monkeypatch.setattr(userd, "host_run", lambda args, stdin=None: calls.append(args) or SimpleNamespace(returncode=0, stdout="1002\n"))
    monkeypatch.setattr(userd, "host_ok", lambda args, stdin=None: (calls.append(args) or True, ""))
    assert userd.ensure_group("infocus-producers") == 1003
    assert ["/usr/sbin/groupadd", "-g", "1003", "infocus-producers"] in calls


@pytest.mark.skipif(os.geteuid() == 0, reason="root opens every folder")
def test_list_dir_hides_folders_the_user_cannot_open(tmp_path, monkeypatch):
    root = tmp_path / "drive"
    (root / "Shows").mkdir(parents=True)
    locked = root / "Executive Producers"
    locked.mkdir()
    locked.chmod(0)
    monkeypatch.setenv("DRIVE_ROOT", str(root))
    get_settings.cache_clear()
    try:
        names = [i["name"] for i in fsops.list_dir("", uid=0, gid=0)["items"]]
    finally:
        locked.chmod(0o755)
    assert names == ["Shows"]
