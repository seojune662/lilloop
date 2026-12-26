#!/bin/zsh
# cut <iso.caf> <start> <end> <out.m4a>: latency-compensated cut of the
# isolated voice, 80 Hz high-pass, short fades, loudness to -16 LUFS, AAC.
set -e
in=$1; a=$2; b=$3; out=$4
lat=0.0564
s=$(python3 -c "print(max(0, $a - 0.06 + $lat))"); d=$(python3 -c "print($b - $a + 0.18)")
fo=$(python3 -c "print(max(0, $b - $a + 0.18 - 0.09))")
ffmpeg -hide_banner -loglevel error -y -ss $s -t $d -i $in -af "highpass=f=80,afade=t=in:st=0:d=0.03,afade=t=out:st=$fo:d=0.09,loudnorm=I=-16:TP=-1.5:LRA=11" -ar 48000 -ac 1 -c:a aac -b:a 96k $out
