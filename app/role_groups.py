"""Role folders at the share root, opened only by the Portal roles they are for.

"Executive Producers" is for Portal executive producers, the super admin and the
adviser; "All Producers" adds associate producers. Each folder belongs to a NAS
group (scripts/userd.py ROLE_FOLDERS), and this module keeps each group's members
equal to the NAS accounts of the people who hold those roles in the Portal: every
few minutes, and at once when the Portal calls POST /api/service/sync-role-groups.
"""

from __future__ import annotations

import logging
import threading
from typing import Any

import httpx

from config import get_settings
from user_sync import UserdClient, UserdError, fetch_roster_entries
from users import resolve_nas_user

log = logging.getLogger("role_groups")

EP_GROUP = "infocus-eps"
ALL_GROUP = "infocus-producers"
EP_ROLES = frozenset({"EXECUTIVE_PRODUCER", "SUPER_ADMIN", "ADVISER"})
ALL_ROLES = EP_ROLES | {"ASSOCIATE_PRODUCER"}
INTERVAL_S = 300

_lock = threading.Lock()
_stop = threading.Event()
_worker: threading.Thread | None = None


def wanted_emails(entries: list[dict[str, str]]) -> dict[str, list[str]] | None:
    """Emails per role group, or None when the roster carries no roles (never empty the groups then)."""
    if not entries or not any("role" in e for e in entries):
        return None
    ep = sorted(e["email"] for e in entries if e.get("role") in EP_ROLES)
    every = sorted(e["email"] for e in entries if e.get("role") in ALL_ROLES)
    return {EP_GROUP: ep, ALL_GROUP: every}


def usernames_for(emails: list[str], roster: set[str]) -> list[str]:
    names: set[str] = set()
    for email in emails:
        nas = resolve_nas_user(email, extra_allow_emails=roster)
        if nas is not None:
            names.add(nas.username)
    return sorted(names)


def sync_role_groups() -> dict[str, Any]:
    s = get_settings()
    if not (s.userd_token or "").strip():
        return {"ok": False, "detail": "userd token not configured"}
    entries = fetch_roster_entries()
    wanted = wanted_emails(entries)
    if wanted is None:
        return {"ok": False, "detail": "Portal roster unavailable or has no roles"}
    roster = {e["email"] for e in entries}
    # The Portal's own Drive account (the super admin's NAS login) opens both folders too.
    service = (s.packages_service_user or "").strip().lower()
    groups = {
        group: sorted(set(usernames_for(emails, roster)) | ({service} if service else set()))
        for group, emails in wanted.items()
    }
    with _lock:
        client = UserdClient(s.userd_url, s.userd_token)
        try:
            result = client.set_role_groups(groups)
        finally:
            client.close()
    return {"ok": True, "groups": result.get("groups", {})}


def start_worker() -> None:
    global _worker
    if not (get_settings().userd_token or "").strip():
        return
    _stop.clear()

    def run() -> None:
        while not _stop.is_set():
            try:
                result = sync_role_groups()
                if not result.get("ok"):
                    log.warning("Role folder sync skipped: %s", result.get("detail"))
            except (UserdError, httpx.HTTPError, ValueError):
                log.warning("Role folder sync failed; will retry")
            _stop.wait(INTERVAL_S)

    _worker = threading.Thread(target=run, name="role-groups", daemon=True)
    _worker.start()


def stop_worker() -> None:
    _stop.set()
    if _worker:
        _worker.join(timeout=20)
