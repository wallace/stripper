#!/usr/bin/env bash
# Turns build/preview/raw.mov into the Mac App Store app preview:
# 1920×1080, 30 fps, H.264 High, 15–30 s, captions, silent stereo AAC track.
#
# Usage: make-preview.sh [edit.txt] [captions.txt]
#   edit.txt     segments to keep (default Tools/Preview/edit.txt)
#   captions.txt timed captions (default Tools/Preview/captions.txt)
# Output: docs/preview/link-stripper-preview.mp4
set -euo pipefail
cd "$(dirname "$0")/../.."
edit=${1:-Tools/Preview/edit.txt}
captions=${2:-Tools/Preview/captions.txt}
raw=build/preview/raw.mov
work=build/preview/work
mkdir -p "$work" docs/preview
swiftc -O -o "$work/caption" Tools/Preview/caption.swift

python3 - "$raw" "$edit" "$captions" "$work" <<'PY'
import subprocess, sys
raw, edit, captions, work = sys.argv[1:]
XF = 0.3
probe = subprocess.check_output(["ffprobe", "-v", "error", "-select_streams", "v:0",
    "-show_entries", "stream=width,height", "-of", "csv=p=0", raw], text=True).strip()
W, H = map(int, probe.split(","))

segs = [l.split() for l in open(edit) if l.strip() and not l.startswith("#")]
caps = []
for l in open(captions):
    if l.strip() and not l.startswith("#"):
        a, b, text = l.split(None, 2)
        caps.append((float(a), float(b), text.strip()))

inputs, chain = [], []
for i, (s, e, framing) in enumerate(segs):
    inputs += ["-ss", s, "-t", f"{float(e) - float(s):.3f}", "-i", raw]
    crop = "" if framing == "full" else f"crop={W // 2}:{H // 2}:{W // 2}:0,"
    chain.append(f"[{i}:v]{crop}scale=1920:1080:flags=lanczos,fps=30,setsar=1,format=yuv420p,settb=AVTB[s{i}]")

lengths = [float(e) - float(s) for s, e, _ in segs]
total = sum(lengths) - XF * (len(segs) - 1)
if not 15 <= total <= 30:
    sys.exit(f"Finished length must be 15–30 s (got {total:.1f})")

last, t = "s0", lengths[0]
for i in range(1, len(segs)):
    chain.append(f"[{last}][s{i}]xfade=transition=fade:duration={XF}:offset={t - XF:.3f}[x{i}]")
    last, t = f"x{i}", t - XF + lengths[i]

n = len(segs)
for k, (a, b, text) in enumerate(caps):
    png = f"{work}/cap{k}.png"
    subprocess.check_call([f"{work}/caption", text, png])
    inputs += ["-loop", "1", "-t", f"{total:.3f}", "-i", png]
    chain.append(f"[{last}][{n + k}:v]overlay=0:0:enable='between(t,{a},{b})'[c{k}]")
    last = f"c{k}"

inputs += ["-f", "lavfi", "-t", f"{total:.3f}", "-i", "anullsrc=channel_layout=stereo:sample_rate=48000"]
audio = n + len(caps)
cmd = ["ffmpeg", "-y", "-loglevel", "error", *inputs, "-filter_complex", ";".join(chain),
       "-map", f"[{last}]", "-map", f"{audio}:a",
       "-c:v", "libx264", "-profile:v", "high", "-pix_fmt", "yuv420p", "-preset", "slow",
       "-b:v", "12M", "-maxrate", "14M", "-bufsize", "20M", "-r", "30",
       "-c:a", "aac", "-b:a", "256k", "-ar", "48000", "-ac", "2",
       "-t", f"{total:.3f}", "-movflags", "+faststart", "docs/preview/link-stripper-preview.mp4"]
subprocess.check_call(cmd)
print(f"{total:.1f} s, {len(segs)} segments, {len(caps)} captions")
PY
ffprobe -v error -show_entries stream=codec_name,profile,width,height,r_frame_rate,channels,sample_rate \
  -show_entries format=duration,size -of compact docs/preview/link-stripper-preview.mp4
