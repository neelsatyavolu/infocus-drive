"""Captions of a public YouTube video, for the Portal's Coverage Map political-lean check.

The Portal runs on Cloudflare Workers, which can't run yt-dlp, and the YouTube Data API only
lets a channel download its own captions at a small daily quota. So the Portal asks here, with
the packages service token, and Drive reads the captions with yt-dlp from the NAS. Manual English
captions win over YouTube's automatic ones. Nothing is stored.
"""

from __future__ import annotations

import asyncio
import logging
import re
from typing import Any

import httpx
from fastapi import APIRouter, Depends, HTTPException
from starlette.concurrency import run_in_threadpool

from service_auth import require_service_token

log = logging.getLogger("infocus.transcripts")

VIDEO_ID = re.compile(r"^[A-Za-z0-9_-]{11}$")
CAPTION_TIMEOUT = httpx.Timeout(30.0, connect=10.0)
# YouTube rate-limits bursts from one address; the Portal asks one at a time anyway.
_slots = asyncio.Semaphore(2)

router = APIRouter(prefix="/api/service/youtube", dependencies=[Depends(require_service_token)])


def _extract_info(video_id: str) -> dict[str, Any]:
    import yt_dlp  # imported here so the rest of Drive starts even if it is missing

    options = {"skip_download": True, "quiet": True, "no_warnings": True, "noplaylist": True}
    with yt_dlp.YoutubeDL(options) as ydl:
        return ydl.extract_info(f"https://www.youtube.com/watch?v={video_id}", download=False)


def pick_track(info: dict[str, Any]) -> tuple[str, str, bool] | None:
    """(json3 url, language, automatic) for the best English track, or None."""
    for automatic, tracks in ((False, info.get("subtitles") or {}), (True, info.get("automatic_captions") or {})):
        languages = sorted((lang for lang in tracks if lang == "en" or lang.startswith("en-")), key=lambda lang: lang != "en")
        for lang in languages:
            for fmt in tracks[lang]:
                if fmt.get("ext") == "json3" and fmt.get("url"):
                    return fmt["url"], lang, automatic
    return None


def segments_from_json3(data: dict[str, Any]) -> list[dict[str, Any]]:
    """[{start: seconds, text}] with empty and newline-only events dropped."""
    segments = []
    for event in data.get("events") or []:
        text = "".join(seg.get("utf8", "") for seg in event.get("segs") or []).replace("\n", " ").strip()
        if text:
            segments.append({"start": round((event.get("tStartMs") or 0) / 1000, 1), "text": re.sub(r"\s+", " ", text)})
    return segments


@router.get("/transcript/{video_id}")
async def transcript(video_id: str) -> dict[str, Any]:
    if not VIDEO_ID.match(video_id):
        raise HTTPException(status_code=400, detail="Invalid video id")
    async with _slots:
        try:
            info = await run_in_threadpool(_extract_info, video_id)
        except Exception as e:  # yt-dlp raises its own DownloadError for private, removed or blocked videos
            log.warning("transcript lookup failed for a video: %s", type(e).__name__)
            raise HTTPException(status_code=502, detail="YouTube refused the lookup") from e
        track = pick_track(info or {})
        if not track:
            return {"videoId": video_id, "language": None, "automatic": None, "segments": []}
        url, language, automatic = track
        try:
            async with httpx.AsyncClient(timeout=CAPTION_TIMEOUT) as client:
                resp = await client.get(url)
                resp.raise_for_status()
                data = resp.json()
        except (httpx.HTTPError, ValueError) as e:
            log.warning("caption download failed: %s", type(e).__name__)
            raise HTTPException(status_code=502, detail="Caption download failed") from e
    return {"videoId": video_id, "language": language, "automatic": automatic, "segments": segments_from_json3(data)}
