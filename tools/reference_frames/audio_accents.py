#!/usr/bin/env python3
"""List short audio accents in a reference recording, to pair sounds with on-screen events.

An accent is a 50 ms window at least 6 dB above the 3 s rolling median of either the broadband
level or a transient (first-difference) band. Many accents are music beats; pair one with a
visual event only when the frames show that event within ~0.15 s.

    uv run --with imageio-ffmpeg --with numpy python -I tools/reference_frames/audio_accents.py GameReferenceFresh.mp4 D:/Roblox/SuperheroPets/feedback-sweep/onsets-GameReferenceFresh.txt

Accents right after near-silence (for example the first minute of Fresh) read far above their
true loudness because the rolling median is close to zero there. Use them for timing only.
"""
import sys, subprocess, numpy as np, imageio_ffmpeg
ff = imageio_ffmpeg.get_ffmpeg_exe()
src, out = sys.argv[1], sys.argv[2]
sr = 16000
raw = subprocess.run([ff,'-v','error','-i',src,'-vn','-ac','1','-ar',str(sr),'-f','s16le','-'],capture_output=True).stdout
x = np.frombuffer(raw, np.int16).astype(np.float32)/32768
win = sr//20  # 50 ms
n = len(x)//win
rms = np.sqrt((x[:n*win].reshape(n,win)**2).mean(1))+1e-6
db = 20*np.log10(rms)
# high-band energy (transients) via first difference
d = np.diff(x, prepend=0)
hr = np.sqrt((d[:n*win].reshape(n,win)**2).mean(1))+1e-6
hdb = 20*np.log10(hr)
k = 60  # 3 s rolling median
pad = np.pad(db,(k//2,k//2),mode='edge'); base = np.array([np.median(pad[i:i+k]) for i in range(n)])
padh = np.pad(hdb,(k//2,k//2),mode='edge'); baseh = np.array([np.median(padh[i:i+k]) for i in range(n)])
ex = np.maximum(db-base, hdb-baseh)
lines=[]; last=-9
for i in range(1,n-1):
    if ex[i]>=6 and ex[i]>=ex[i-1] and ex[i]>=ex[i+1] and (i-last)*0.05>=0.25:
        t=i*0.05; lines.append(f"{int(t//60):02d}:{t%60:05.2f}  +{ex[i]:.1f} dB  (level {db[i]:.1f} dBFS)"); last=i
open(out,'w').write("# accents >= 6 dB above 3 s rolling median (broadband or transient band), 50 ms windows\n"+"\n".join(lines))
print(out, len(lines))
