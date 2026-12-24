"""MOV decoding regression tests. Run with unittest or pytest."""

import copy
import hashlib
import json
import os
import shutil
import subprocess
import tempfile
import unittest
import wave
from pathlib import Path
from types import SimpleNamespace
from typing import Any, cast
from unittest.mock import patch

from zp_speech import media
from zp_speech.media import find_media_ffmpeg, transcribe_media
from zp_speech.providers import ProviderError

FIXTURE = Path(__file__).parent / "fixtures/transcript_with_words.json"


class Provider:
    def __init__(self, fail=False):
        self.fail = fail
        self.source: Path = Path()
        self.frames = 0
        self.options: dict[str, Any] = {}

    def transcribe(self, source, **options):
        self.source = source
        self.options = options
        if source.suffix == ".wav":
            with wave.open(str(source), "rb") as wav:
                self.frames = wav.getnframes()
                assert wav.getframerate() == 16000
                assert wav.getnchannels() == 1
                assert wav.getsampwidth() == 2
        if self.fail:
            raise ProviderError("transcription_failed", "test failure")
        return copy.deepcopy(json.loads(FIXTURE.read_text()))


@unittest.skipUnless(shutil.which("ffmpeg"), "FFmpeg required for MOV integration tests")
class MovTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory(prefix="zp-mov-tests-")
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.source = self.root / "Film d’été.MOV"
        subprocess.run(
            [
                "ffmpeg",
                "-v",
                "error",
                "-f",
                "lavfi",
                "-i",
                "color=size=32x32:rate=10:duration=1.5",
                "-itsoffset",
                "0.5",
                "-f",
                "lavfi",
                "-i",
                "sine=frequency=440:duration=1",
                "-map",
                "0:v:0",
                "-map",
                "1:a:0",
                "-c:v",
                "mpeg4",
                "-c:a",
                "pcm_s16le",
                str(self.source),
            ],
            check=True,
            capture_output=True,
        )

    def test_mov_identity_offset_and_cleanup(self):
        before = self.source.read_bytes()
        provider = Provider()
        result = transcribe_media(
            provider, self.source, language="it", model=None, speakers=False, timeout=30
        )
        self.assertEqual(self.source.read_bytes(), before)
        self.assertEqual(result["source_id"], "sha256:" + hashlib.sha256(before).hexdigest())
        self.assertEqual(result["source"]["display_name"], self.source.name)
        self.assertEqual(result["capabilities"]["input_formats"], ["mov"])
        self.assertAlmostEqual(provider.frames / 16000, 1.5, delta=0.03)
        self.assertFalse(provider.source.exists())
        self.assertLess(provider.options["timeout"], 30)
        self.assertEqual(provider.options["language"], "it")

    def test_provider_failure_removes_wav(self):
        provider = Provider(fail=True)
        with self.assertRaises(ProviderError):
            transcribe_media(provider, self.source, timeout=30)
        self.assertFalse(provider.source.exists())
        self.assertTrue(self.source.exists())

    def test_video_without_audio(self):
        silent = self.root / "no_audio.mov"
        subprocess.run(
            ["ffmpeg", "-v", "error", "-i", str(self.source), "-an", "-c:v", "copy", str(silent)],
            check=True,
        )
        provider = Provider()
        with self.assertRaisesRegex(ProviderError, "extract MOV audio"):
            transcribe_media(provider, silent, timeout=30)
        self.assertEqual(provider.source, Path())

    def test_missing_ffmpeg(self):
        with (
            patch(
                "zp_speech.media.find_media_ffmpeg",
                side_effect=ProviderError("provider_unavailable", "FFmpeg missing"),
            ),
            self.assertRaisesRegex(ProviderError, "FFmpeg missing"),
        ):
            transcribe_media(Provider(), self.source)

    def test_timeout(self):
        with (
            patch(
                "zp_speech.media.subprocess.run", side_effect=subprocess.TimeoutExpired("ffmpeg", 1)
            ),
            self.assertRaisesRegex(ProviderError, "timed out"),
        ):
            transcribe_media(Provider(), self.source, timeout=1)

    def test_service_entry_point(self):
        from zp_speech.service import SpeechService

        provider = Provider()
        service = SpeechService(provider=provider)
        try:
            job = service.submit({"source": str(self.source.resolve()), "timeout": 30})
            assert job.future is not None
            job.future.result(timeout=35)
            self.assertEqual(job.status, "succeeded")
            assert job.result is not None
            self.assertEqual(job.result["source"]["display_name"], self.source.name)
            self.assertFalse(provider.source.exists())
        finally:
            service.close()

    def test_cli_entry_point(self):
        from zp_speech.cli import main

        output = self.root / "out.srt"
        provider = Provider()
        code = main(
            [
                "transcribe",
                str(self.source),
                "--format",
                "srt",
                "--output",
                str(output),
                "--timeout",
                "30",
            ],
            provider_factory=lambda: cast(Any, provider),
        )
        self.assertEqual(code, 0)
        self.assertIn("-->", output.read_text())
        self.assertFalse(provider.source.exists())

    def test_windows_subprocess_arguments(self):
        native_os = SimpleNamespace(name="nt", environ=os.environ, access=os.access, X_OK=os.X_OK)
        seen = {}

        def decode(command, **kwargs):
            seen.update(kwargs)
            seen["command"] = command
            with wave.open(command[-1], "wb") as wav:
                wav.setnchannels(1)
                wav.setsampwidth(2)
                wav.setframerate(16000)
                wav.writeframes(b"\0\0" * 16000)
            return subprocess.CompletedProcess(command, 0, "", "")

        runner = SimpleNamespace(
            run=decode, CREATE_NO_WINDOW=0x08000000, TimeoutExpired=subprocess.TimeoutExpired
        )
        with patch.object(media, "os", native_os), patch.object(media, "subprocess", runner):
            transcribe_media(Provider(), self.source, timeout=30)
        self.assertEqual(seen["creationflags"], 0x08000000)
        self.assertEqual(seen["encoding"], "utf-8")
        self.assertEqual(seen["errors"], "replace")
        self.assertIn(str(self.source.resolve()), seen["command"])
        self.assertNotIn("shell", seen)
        self.assertEqual(seen["command"][seen["command"].index("-map") + 1], "0:a:0")

    def test_windows_private_ffmpeg(self):
        private = self.root / "ZP/ffmpeg/bin/ffmpeg.exe"
        private.parent.mkdir(parents=True)
        private.write_text("fake executable")
        private.chmod(0o755)
        native_os = SimpleNamespace(
            name="nt", environ={"LOCALAPPDATA": str(self.root)}, access=os.access, X_OK=os.X_OK
        )
        with (
            patch.object(media, "os", native_os),
            patch("zp_speech.media.shutil.which", return_value=None),
        ):
            self.assertEqual(find_media_ffmpeg(), private)

    def test_linux_private_ffmpeg(self):
        private = self.root / "ZP/ffmpeg/bin/ffmpeg"
        private.parent.mkdir(parents=True)
        private.write_text("fake executable")
        private.chmod(0o755)
        native_os = SimpleNamespace(
            name="posix", environ={"XDG_DATA_HOME": str(self.root)}, access=os.access, X_OK=os.X_OK
        )
        with (
            patch.object(media, "os", native_os),
            patch("zp_speech.media.sys.platform", "linux"),
            patch("zp_speech.media.shutil.which", return_value=None),
        ):
            self.assertEqual(find_media_ffmpeg(), private)

    def test_audio_passthrough(self):
        provider = Provider()
        source = self.root / "original.flac"
        result = transcribe_media(provider, source, timeout=30)
        self.assertEqual(provider.source, source)
        self.assertEqual(provider.options["timeout"], 30)
        self.assertEqual(result["kind"], "transcript")


if __name__ == "__main__":
    unittest.main()
