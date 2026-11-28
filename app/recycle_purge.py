"""Daily purge of anything that has sat in the share's `#recycle` for 30 days.

UGOS Samba's recycle module has no expiry, so nothing leaves the bin unless
someone empties it. This removes what was deleted more than 30 days ago.

When something was deleted: moving a file or folder into the bin (a rename)
sets its ctime, but the files inside a recycled folder keep their old ones.
So an entry counts as deleted at the newest ctime of itself and every folder
above it inside the bin. Folders also get a newer ctime whenever something
else lands in them, which only ever keeps things longer, never shorter.

`purge_expired` takes the clock and the time source as arguments so tests can
drive it. `start_worker` runs it once a day at 04:00 server time in a
background thread (main process only).
"""

from __future__ import annotations

import datetime as dt
import logging
import os
import threading
import time
from dataclasses import dataclass, field
from pathlib import Path
from typing import Callable

import fsops
from config import get_settings
from team_cleanup import seconds_until

log = logging.getLogger("infocus.recycle_purge")

DAY_S = 86400
MAX_AGE_S = 30 * DAY_S
RUN_AT_HOUR = 4
# UGOS keeps its own desktop.ini at the bin root; leave it alone.
KEEP_AT_ROOT = frozenset({"desktop.ini"})

DeletedAt = Callable[[os.stat_result], float]


@dataclass
class PurgeReport:
    removed: int = 0
    bytes: int = 0
    errors: list[str] = field(default_factory=list)


def _ctime(st: os.stat_result) -> float:
    return st.st_ctime


def _list(path: Path) -> list[tuple[Path, os.stat_result]]:
    """Snapshot a folder's entries and their stats before anything is removed."""
    with fsops.as_root():
        with os.scandir(path) as it:
            return [(Path(e.path), e.stat(follow_symlinks=False)) for e in it]


def _purge_dir(path: Path, newest: float, cutoff: float, deleted_at: DeletedAt,
               report: PurgeReport, *, at_root: bool = False) -> bool:
    """Purge expired entries under `path`. True when `path` is left empty."""
    try:
        entries = _list(path)
    except OSError as e:
        report.errors.append(f"{path}: {e}")
        return False
    left = 0
    for child, st in entries:
        if at_root and child.name in KEEP_AT_ROOT:
            left += 1
            continue
        when = max(newest, deleted_at(st))
        is_dir = os.path.isdir(child) and not os.path.islink(child)
        if is_dir:
            emptied = _purge_dir(child, when, cutoff, deleted_at, report)
            if not (emptied and when < cutoff and _remove(child, os.rmdir, 0, report)):
                left += 1
        elif not (when < cutoff and _remove(child, os.unlink, st.st_size, report)):
            left += 1
    return left == 0


def _remove(path: Path, op: Callable[[Path], None], size: int, report: PurgeReport) -> bool:
    try:
        with fsops.as_root():
            op(path)
    except OSError as e:
        report.errors.append(f"{path}: {e}")
        return False
    report.removed += 1
    report.bytes += size
    return True


def purge_expired(bin_dir: Path, now: float, max_age_s: float = MAX_AGE_S,
                  deleted_at: DeletedAt = _ctime) -> PurgeReport:
    """Remove every entry in `bin_dir` deleted more than `max_age_s` ago."""
    report = PurgeReport()
    if not bin_dir.is_dir():
        return report
    _purge_dir(bin_dir, 0.0, now - max_age_s, deleted_at, report, at_root=True)
    return report


def run_daily() -> PurgeReport:
    report = purge_expired(fsops.recycle_dir(), time.time())
    log.info("Recycle purge: removed %d entries (%d bytes), %d errors",
             report.removed, report.bytes, len(report.errors))
    for err in report.errors[:20]:
        log.warning("Recycle purge could not remove %s", err)
    return report


# Scheduling ---------------------------------------------------------------------

_stop = threading.Event()
_worker: threading.Thread | None = None


def start_worker() -> bool:
    """Run the purge every day at 04:00 server time. False when disabled."""
    global _worker
    if not get_settings().recycle_purge_enabled:
        return False
    _stop.clear()

    def run() -> None:
        while not _stop.wait(seconds_until(RUN_AT_HOUR, dt.datetime.now())):
            try:
                run_daily()
            except Exception:
                log.exception("Recycle purge failed; will retry tomorrow")

    _worker = threading.Thread(target=run, name="recycle-purge", daemon=True)
    _worker.start()
    return True


def stop_worker() -> None:
    _stop.set()
    if _worker:
        _worker.join(timeout=20)
