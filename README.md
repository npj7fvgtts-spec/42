# 42

## download_audio.py

Download audio from a direct file URL or a streaming link (SoundCloud, YouTube, etc.), optionally adjusting its volume.

```
pip install -r requirements.txt
python3 download_audio.py <url> [-o OUTPUT] [--volume PERCENT]
```

- `--volume 10` boosts volume by 10%; `--volume -20` cuts it by 20%.
- Streaming links and `--volume` require `ffmpeg` to be installed on the system (`apt install ffmpeg` / `brew install ffmpeg`).
