#!/usr/bin/env python3
"""Download an audio file from a direct URL."""
import argparse
import mimetypes
import sys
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


def download_audio(url: str, output: str | None = None) -> Path:
    with requests.get(url, stream=True, timeout=30) as response:
        response.raise_for_status()

        content_type = response.headers.get("Content-Type", "")
        if content_type and not content_type.split(";")[0].strip().startswith("audio/"):
            print(f"Warning: Content-Type is '{content_type}', not an audio type.", file=sys.stderr)

        dest = Path(output) if output else Path(guess_filename(url, content_type))
        dest.parent.mkdir(parents=True, exist_ok=True)

        with open(dest, "wb") as f:
            for chunk in response.iter_content(chunk_size=8192):
                f.write(chunk)

    return dest


def main() -> None:
    parser = argparse.ArgumentParser(description="Download an audio file from a direct URL.")
    parser.add_argument("url", help="Direct URL to the audio file")
    parser.add_argument("-o", "--output", help="Output file path (default: inferred from URL)")
    args = parser.parse_args()

    try:
        dest = download_audio(args.url, args.output)
    except requests.RequestException as exc:
        print(f"Error: failed to download audio: {exc}", file=sys.stderr)
        sys.exit(1)

    print(f"Saved audio to {dest}")


if __name__ == "__main__":
    main()
