#!/usr/bin/env python3
"""Download audio from a direct file URL or a streaming link (SoundCloud, YouTube, etc.),
optionally adjusting its volume."""
import argparse
import mimetypes
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from urllib.parse import urlparse

import requests

AUDIO_CONTENT_TYPES = {
    "audio/mpeg": ".mp3",
    "audio/mp4": ".m4a",
    "audio/x-m4a": ".m4a",
    "audio/wav": ".wav",
    "audio/x-wav": ".wav",
    "audio/ogg": ".ogg",
    "audio/flac": ".flac",
    "audio/x-flac": ".flac",
    "audio/aac": ".aac",
    "audio/webm": ".weba",
}


def guess_filename(url: str, content_type: str | None) -> str:
    name = Path(urlparse(url).path).name
    if name and Path(name).suffix:
        return name

    ext = None
    if content_type:
        content_type = content_type.split(";")[0].strip()
        ext = AUDIO_CONTENT_TYPES.get(content_type) or mimetypes.guess_extension(content_type)

    return (name or "audio") + (ext or ".mp3")


def is_direct_audio_url(url: str) -> bool:
    try:
        response = requests.head(url, allow_redirects=True, timeout=10)
        content_type = response.headers.get("Content-Type", "").split(";")[0].strip()
        return content_type.startswith("audio/")
    except requests.RequestException:
        return False


def download_direct(url: str, dest: Path) -> Path:
    with requests.get(url, stream=True, timeout=30) as response:
        response.raise_for_status()

        content_type = response.headers.get("Content-Type", "")
        if content_type and not content_type.split(";")[0].strip().startswith("audio/"):
            print(f"Warning: Content-Type is '{content_type}', not an audio type.", file=sys.stderr)

        dest.parent.mkdir(parents=True, exist_ok=True)
        with open(dest, "wb") as f:
            for chunk in response.iter_content(chunk_size=8192):
                f.write(chunk)

    return dest


def download_via_ytdlp(url: str, dest: Path) -> Path:
    try:
        import yt_dlp
    except ImportError as exc:
        raise RuntimeError(
            "yt-dlp is required to download from streaming links (e.g. SoundCloud, YouTube). "
            "Install it with: pip install yt-dlp"
        ) from exc

    with tempfile.TemporaryDirectory() as tmpdir:
        outtmpl = str(Path(tmpdir) / "audio.%(ext)s")
        ydl_opts = {
            "format": "bestaudio/best",
            "outtmpl": outtmpl,
            "postprocessors": [
                {"key": "FFmpegExtractAudio", "preferredcodec": dest.suffix.lstrip(".") or "mp3"}
            ],
            "quiet": True,
            "no_warnings": True,
        }
        with yt_dlp.YoutubeDL(ydl_opts) as ydl:
            ydl.extract_info(url, download=True)

        produced = list(Path(tmpdir).glob("audio.*"))
        if not produced:
            raise RuntimeError("yt-dlp did not produce an output file")

        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.move(str(produced[0]), dest)

    return dest


def adjust_volume(path: Path, percent: float) -> None:
    factor = 1 + percent / 100
    if factor <= 0:
        raise ValueError("Volume adjustment would result in silence or negative gain")

    with tempfile.NamedTemporaryFile(suffix=path.suffix, delete=False) as tmp:
        tmp_path = Path(tmp.name)

    try:
        result = subprocess.run(
            ["ffmpeg", "-y", "-i", str(path), "-filter:a", f"volume={factor}", str(tmp_path)],
            capture_output=True,
            text=True,
        )
        if result.returncode != 0:
            raise RuntimeError(f"ffmpeg failed to adjust volume: {result.stderr.strip()}")
        shutil.move(str(tmp_path), path)
    finally:
        tmp_path.unlink(missing_ok=True)


def download_audio(url: str, output: str | None = None, volume_percent: float = 0) -> Path:
    direct = is_direct_audio_url(url)
    dest = Path(output) if output else Path(guess_filename(url, "audio/mpeg" if not direct else None))

    if direct:
        dest = download_direct(url, dest)
    else:
        dest = download_via_ytdlp(url, dest)

    if volume_percent:
        adjust_volume(dest, volume_percent)

    return dest


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Download audio from a direct file URL or a streaming link (SoundCloud, YouTube, etc.)."
    )
    parser.add_argument("url", help="URL to the audio file or streaming track page")
    parser.add_argument("-o", "--output", help="Output file path (default: inferred from URL)")
    parser.add_argument(
        "--volume",
        type=float,
        default=0,
        metavar="PERCENT",
        help="Adjust volume by this percentage, e.g. 10 for +10%%, -20 for -20%%",
    )
    args = parser.parse_args()

    try:
        dest = download_audio(args.url, args.output, args.volume)
    except (requests.RequestException, RuntimeError, ValueError) as exc:
        print(f"Error: {exc}", file=sys.stderr)
        sys.exit(1)

    print(f"Saved audio to {dest}")


if __name__ == "__main__":
    main()
