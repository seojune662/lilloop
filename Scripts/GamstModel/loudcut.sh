#!/bin/zsh
# loudcut.sh SRC SEEK DUR FILTERS OUT : two-pass linear loudness (-16 LUFS, peak <= -1.5 dBTP), no compression.
set -e
FF=/opt/homebrew/bin/ffmpeg
src=$1 ss=$2 dur=$3 flt=$4 out=$5
m=$($FF -hide_banner -nostats -ss $ss -t $dur -i $src -af "$flt,loudnorm=I=-16:TP=-1.5:LRA=11:print_format=json" -f null - 2>&1 | sed -n '/^{/,/^}/p')
I=$(print -r -- $m | sed -n 's/.*"input_i" : "\(.*\)".*/\1/p')
TP=$(print -r -- $m | sed -n 's/.*"input_tp" : "\(.*\)".*/\1/p')
gain=$(/usr/bin/python3 -c "i,tp=float('$I'),float('$TP'); print(round(min(-16-i, -1.5-tp),2))")
echo "$out: measured I=$I LUFS TP=$TP dBTP -> gain $gain dB"
$FF -hide_banner -loglevel error -y -ss $ss -t $dur -i $src -af "$flt,volume=${gain}dB" -ar 48000 -ac 1 -c:a aac -b:a 96k $out
