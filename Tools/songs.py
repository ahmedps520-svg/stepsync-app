#!/usr/bin/env python3
"""Puts songs into the app.

songs.py list.json stepcli StepSync/Music

The list holds a source file, title, artist, world, credit and so on for every
song. Each one is cut, faded, brought to the same loudness, saved as 44.1 kHz
stereo AAC, and gets a file with the beats the game hears in it.
"""
import json, os, re, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor

items, stepcli, out = json.load(open(sys.argv[1])), sys.argv[2], sys.argv[3]
os.makedirs(out, exist_ok=True)
rate = os.environ.get("BITRATE", "128k")


def run(*a):
    return subprocess.run(a, check=True, capture_output=True, text=True)


def one(s):
    with tempfile.TemporaryDirectory() as tmp:
        start, end = s.get("from", 0), s.get("to")
        cut = (["-ss", str(start)] if start else []) + (["-t", str(end - start)] if end else [])
        total = float(run("ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", s["source"]).stdout)
        length = (end or total) - start
        fades = ([f"afade=t=in:d=0.4"] if start else []) + ([f"afade=t=out:st={length - 4:.2f}:d=4"] if end and end < total - 1 else [])
        wav = f"{tmp}/a.wav"
        run("ffmpeg", "-v", "error", "-y", *cut, "-i", s["source"], "-map", "0:a:0", "-af", ",".join(fades + ["aresample=44100"]), "-ac", "2", "-c:a", "pcm_f32le", wav)
        heard = subprocess.run(["ffmpeg", "-i", wav, "-af", "ebur128=peak=true", "-f", "null", "-"], capture_output=True, text=True).stderr
        loud = float(re.findall(r"I:\s+(-?[\d.]+) LUFS", heard)[-1])
        file = f"{out}/{s['id']}.m4a"
        gain = -13 - loud
        run("ffmpeg", "-v", "error", "-y", "-i", wav, "-af", f"volume={gain:.2f}dB,alimiter=limit=0.89:level=false", "-map_metadata", "-1", "-ar", "44100", "-c:a", "aac", "-b:a", rate, "-movflags", "+faststart", file)
        # The analysis listens to the finished file, as the player will.
        raw = f"{tmp}/{s['id']}.f32"
        run("ffmpeg", "-v", "error", "-y", "-i", file, "-ac", "1", "-ar", "22050", "-f", "f32le", raw)
        info = json.loads(run(stepcli, "prepare", raw).stdout)
        if "error" in info:
            return s, info
        os.replace(f"{tmp}/{s['id']}.beats", f"{out}/{s['id']}.beats")
        info["loud"] = loud
        return s, info


with ThreadPoolExecutor(os.cpu_count()) as pool:
    done = list(pool.map(one, items))
songs = []
for s, i in done:
    if "error" in i:
        print("LEFT OUT", s["id"], i["error"])
        continue
    songs.append({"id": s["id"], "title": s["title"], "artist": s["artist"], "origin": "bundled", "file": s["id"] + ".m4a", "world": s["world"],
                  "bpm": round(i["bpm"]), "duration": round(i["duration"], 3), "volume": 1, "hook": round(s.get("hook", i["hook"]), 2), "genre": s["genre"],
                  "credit": s["credit"], "link": s["link"], "licence": s["licence"], "isFree": s.get("free", False)})
    n = i["steps"][1]
    print(f"{s['id']:30} {s['world']:7} {i['bpm']:6.1f} BPM uneven {i['uneven']:.3f} {i['duration']:5.0f} s {i['loud']:6.1f} LUFS  normal {n['rate']:.2f}/s holds {n['holds']} pairs {n['pairs']} zones {n['zones']} {' '.join(i['parts'])[:80]}")
json.dump(songs, open(f"{out}/songs.json", "w"), indent=1, ensure_ascii=False)
print(len(songs), "songs,", sum(os.path.getsize(f"{out}/{f}") for f in os.listdir(out)) // 1000000, "MB")
