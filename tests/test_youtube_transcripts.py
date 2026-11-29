import sys
from pathlib import Path

import httpx
import pytest
from fastapi.testclient import TestClient

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "app"))
import main  # noqa: E402
import youtube_transcripts  # noqa: E402

TOKEN = "t" * 40
AUTH = {"Authorization": f"Bearer {TOKEN}"}
JSON3 = {"events": [
    {"tStartMs": 0, "segs": [{"utf8": "Good morning,"}, {"utf8": " Paly."}]},
    {"tStartMs": 1500, "segs": [{"utf8": "\n"}]},
    {"tStartMs": 83250, "segs": [{"utf8": "The council  voted\nyes."}]},
]}


@pytest.fixture
def client(monkeypatch):
    monkeypatch.setenv("PACKAGES_SERVICE_TOKEN", TOKEN)
    return TestClient(main.app)


@pytest.fixture
def youtube(monkeypatch):
    state = {"info": {
        "subtitles": {"es": [{"ext": "json3", "url": "https://captions.example/es"}]},
        "automatic_captions": {"en": [{"ext": "vtt", "url": "x"}, {"ext": "json3", "url": "https://captions.example/auto-en"}]},
    }, "fetched": []}
    monkeypatch.setattr(youtube_transcripts, "_extract_info", lambda video_id: state["info"])

    def handler(request: httpx.Request) -> httpx.Response:
        state["fetched"].append(str(request.url))
        return httpx.Response(200, json=JSON3)

    real_client = httpx.AsyncClient
    monkeypatch.setattr(youtube_transcripts.httpx, "AsyncClient",
                        lambda **kw: real_client(transport=httpx.MockTransport(handler), **kw))
    return state


def test_needs_the_service_token(client, youtube):
    assert client.get("/api/service/youtube/transcript/abcdefghijk").status_code in (401, 403)


def test_rejects_a_bad_video_id(client, youtube):
    assert client.get("/api/service/youtube/transcript/not-an-id!", headers=AUTH).status_code in (400, 404)


def test_returns_timed_segments_from_the_automatic_english_track(client, youtube):
    res = client.get("/api/service/youtube/transcript/abcdefghijk", headers=AUTH)
    assert res.status_code == 200
    assert res.json() == {"videoId": "abcdefghijk", "language": "en", "automatic": True, "segments": [
        {"start": 0.0, "text": "Good morning, Paly."},
        {"start": 83.2, "text": "The council voted yes."},
    ]}
    assert youtube["fetched"] == ["https://captions.example/auto-en"]


def test_prefers_manual_english_captions(client, youtube):
    youtube["info"]["subtitles"]["en-US"] = [{"ext": "json3", "url": "https://captions.example/manual"}]
    res = client.get("/api/service/youtube/transcript/abcdefghijk", headers=AUTH)
    assert res.json()["automatic"] is False and youtube["fetched"] == ["https://captions.example/manual"]


def test_no_english_track_is_an_empty_transcript(client, youtube):
    youtube["info"] = {"subtitles": {}, "automatic_captions": {}}
    res = client.get("/api/service/youtube/transcript/abcdefghijk", headers=AUTH)
    assert res.status_code == 200 and res.json()["segments"] == []


def test_a_refused_lookup_is_a_502(client, monkeypatch):
    def boom(video_id):
        raise RuntimeError("Sign in to confirm you're not a bot")
    monkeypatch.setattr(youtube_transcripts, "_extract_info", boom)
    res = client.get("/api/service/youtube/transcript/abcdefghijk", headers=AUTH)
    assert res.status_code == 502
