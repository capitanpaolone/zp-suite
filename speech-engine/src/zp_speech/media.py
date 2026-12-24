"""Decode MOV audio for ASR while retaining the original media identity."""

from __future__ import annotations

import hashlib
import os
import shutil
import subprocess
import sys
import tempfile
import time
import wave
from pathlib import Path
from typing import Any

from zp_speech.providers import ProviderError
from zp_speech.validation import validate_document


def find_media_ffmpeg() -> Path:
    candidates = [os.environ.get("ZP_FFMPEG_BIN"), shutil.which("ffmpeg")]
    data = os.environ.get("ZP_DATA_DIR")
    if not data:
        if os.name == "nt":
            data = str(Path(os.environ.get("LOCALAPPDATA", str(Path.home()))) / "ZP")
        elif sys.platform == "darwin":
            data = str(Path.home() / "Library" / "Application Support" / "ZP")
        else:
            data = str(
                Path(os.environ.get("XDG_DATA_HOME", str(Path.home() / ".local/share"))) / "ZP"
            )
    if data:
        candidates.append(
            str(Path(data) / "ffmpeg" / "bin" / ("ffmpeg.exe" if os.name == "nt" else "ffmpeg"))
        )
    candidates.extend(["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/usr/bin/ffmpeg"])
    for value in candidates:
        if value and Path(value).is_file() and os.access(value, os.X_OK):
            return Path(value)
    raise ProviderError(
        "provider_unavailable",
        "MOV audio extraction requires FFmpeg / Per estrarre l’audio MOV serve FFmpeg.",
    )


def transcribe_media(provider: Any, source: Path, **options: Any) -> dict[str, Any]:
    source = Path(source)
    if source.suffix.lower() != ".mov":
        return provider.transcribe(source, **options)
    source = source.expanduser().resolve()
    if not source.is_file():
        raise ProviderError("invalid_source", "MOV source file does not exist")
    started = time.monotonic()
    timeout = float(options.get("timeout", 120))
    ffmpeg = find_media_ffmpeg()
    with tempfile.TemporaryDirectory(prefix="zp-speech-mov-") as directory:
        wav_path = Path(directory) / "audio.wav"
        # Default demux timestamps are relative to the container start. Pad a delayed
        # first audio stream to t=0 so Gobbo timestamps retain the video offset.
        command = [
            str(ffmpeg),
            "-nostdin",
            "-hide_banner",
            "-loglevel",
            "error",
            "-i",
            str(source),
            "-map",
            "0:a:0",
            "-vn",
            "-af",
            "aresample=async=1:first_pts=0",
            "-ac",
            "1",
            "-ar",
            "16000",
            "-c:a",
            "pcm_s16le",
            "-y",
            str(wav_path),
        ]
        try:
            completed = subprocess.run(
                command,
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=timeout,
                creationflags=subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0,
            )
        except subprocess.TimeoutExpired as error:
            raise ProviderError(
                "timeout", "MOV audio extraction timed out / Estrazione audio MOV scaduta."
            ) from error
        except OSError as error:
            raise ProviderError(
                "transcription_failed", "Cannot start FFmpeg for MOV audio extraction"
            ) from error
        if completed.returncode:
            detail = completed.stderr[-1500:]
            raise ProviderError(
                "invalid_source",
                "Cannot extract MOV audio (first audio track) / "
                "Impossibile estrarre l’audio MOV (prima traccia audio): " + detail,
            )
        try:
            with wave.open(str(wav_path), "rb") as wav:
                duration_ms = round(wav.getnframes() * 1000 / wav.getframerate())
                if wav.getnframes() == 0:
                    raise ValueError("empty audio")
        except (OSError, wave.Error, ValueError) as error:
            raise ProviderError("invalid_source", "MOV contains no decodable audio") from error
        remaining = timeout - (time.monotonic() - started)
        if remaining <= 0:
            raise ProviderError("timeout", "MOV extraction exhausted the transcription timeout")
        options["timeout"] = remaining
        result = provider.transcribe(wav_path, **options)
        digest = hashlib.sha256()
        size = 0
        with source.open("rb") as media:
            while block := media.read(1024 * 1024):
                digest.update(block)
                size += len(block)
        source_id = "sha256:" + digest.hexdigest()
        result["source_id"] = source_id
        result["source"] = {
            "source_id": source_id,
            "kind": "file",
            "display_name": source.name,
            "size_bytes": size,
            "content_hash": {"algorithm": "sha256", "digest": digest.hexdigest()},
            "duration_ms": duration_ms,
        }
        result["capabilities"]["input_formats"] = ["mov"]
        validate_document(result)
        return result
