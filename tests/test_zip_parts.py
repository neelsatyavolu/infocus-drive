"""Selections over the per-zip caps download as several part zips."""

import io
import sys
import zipfile
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "app"))
import fsops  # noqa: E402
import main  # noqa: E402
from test_team_members import team  # noqa: E402,F401
from test_team_projects import as_, client, create, drive  # noqa: E402,F401


def test_plan_keeps_every_part_under_both_caps():
    entries = [(f"f{i}", 4) for i in range(7)]
    parts = fsops.plan_zip_parts(entries, max_bytes=10, max_files=10)
    assert [p["files"] for p in parts] == [2, 2, 2, 1]
    assert parts[0]["after"] is None and parts[-1]["through"] is None
    # Ranges chain: each part starts after the previous part's last member.
    for prev, nxt in zip(parts, parts[1:]):
        assert nxt["after"] == prev["through"]

    by_count = fsops.plan_zip_parts(entries, max_bytes=10**9, max_files=3)
    assert [p["files"] for p in by_count] == [3, 3, 1]


def test_plan_gives_an_oversized_file_its_own_part():
    parts = fsops.plan_zip_parts([("a", 1), ("b", 50), ("c", 1)], max_bytes=10, max_files=10)
    assert [(p["files"], p["size"]) for p in parts] == [(1, 1), (1, 50), (1, 1)]


def test_one_part_when_under_the_caps():
    parts = fsops.plan_zip_parts([("b", 1), ("a", 1)], max_bytes=10, max_files=10)
    assert parts == [{"after": None, "through": None, "size": 2, "files": 2}]


def test_part_entries_cover_every_member_once():
    entries = [(f"d/f{i}", Path(f"/x/{i}")) for i in range(9)]
    parts = fsops.plan_zip_parts([(arc, 1) for arc, _ in entries], max_bytes=4, max_files=100)
    seen = []
    for p in parts:
        seen += [arc for arc, _ in fsops.zip_part_entries(entries, after=p["after"], through=p["through"])]
    assert seen == sorted(arc for arc, _ in entries)


@pytest.fixture
def web(team, monkeypatch):
    monkeypatch.setattr(main, "_active_share", lambda request, user: "drive")
    monkeypatch.setattr(main, "share_path", lambda share: team.drive)
    monkeypatch.setattr(main, "_ZIP_MAX_TOTAL", 10)
    shoot = team.drive / "Shoot"
    shoot.mkdir()
    for i in range(5):
        (shoot / f"clip{i}.mov").write_bytes(b"x" * 4)
    (team.drive / "notes.txt").write_bytes(b"hello")
    return team


def test_too_big_for_one_zip_still_fails_without_a_part(web):
    r = web.get("/api/download/zip", params={"path": ["Shoot"]}, headers=as_("student1"))
    assert r.status_code == 413


def test_parts_download_the_whole_selection(web):
    h = as_("student1")
    params = {"path": ["Shoot", "notes.txt"]}
    r = web.get("/api/download/zip/parts", params=params, headers=h)
    assert r.status_code == 200, r.text
    parts = r.json()["parts"]
    assert len(parts) == 3

    names: list[str] = []
    for n, p in enumerate(parts, start=1):
        q = {**params, "part": n, "parts": len(parts)}
        q.update({k: p[k] for k in ("after", "through") if p[k] is not None})
        r = web.get("/api/download/zip", params=q, headers=h)
        assert r.status_code == 200, r.text
        assert f"InFocus-Drive-2-items-part-{n}-of-3.zip" in r.headers["content-disposition"]
        with zipfile.ZipFile(io.BytesIO(r.content)) as zf:
            assert sum(i.file_size for i in zf.infolist()) <= 10 or len(zf.infolist()) == 1
            names += zf.namelist()
    assert sorted(names) == sorted([f"Shoot/clip{i}.mov" for i in range(5)] + ["notes.txt"])


def test_parts_need_a_signed_in_user(web):
    r = web.get("/api/download/zip/parts", params={"path": ["Shoot"]})
    assert r.status_code in (401, 403)
