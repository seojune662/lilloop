# 감스트 and his scooter

How `Artwork/Media/Cast/gamst.glb`, `Artwork/Media/Cast/scooter.glb` and
`Artwork/Media/Gamst/*.m4a` were made. He is in every copy of the app and
appears once his code is typed (`DesktopActor.code`, Docs/Codes.md).

Blender 5.3 (`/Applications/Blender.app`, run in the background) and its own
Python 3.13 with numpy (`…/Contents/Resources/5.3/python/bin/python3.13 -I`),
`sips` and `ffmpeg`. Nothing else is installed.

## Models

The two Tripo models the user made (`gamst.glb`,
`scooter.glb`, 4K textures, about 5M triangles each, no rig).

1. `decimate.py`: merge the seam-split points, decimate (him to 50,000
   triangles, the scooter to 36,000), keep the images.

   `Blender -b --factory-startup --python decimate.py -- in.glb out.glb 50000`
2. `rig.py` (him): in the cast's frame (facing +x, one body height tall, his
   right at +z), **welded into one surface first** (without it bone heat
   weighs the two sides of every texture seam apart and the shirt tears when
   posed), 65 Mixamo-named bones on measured landmarks (hips 0.375, shoulders
   0.745 of his height), bone-heat weights, at most 4 per point.

   `Blender -b --factory-startup --python rig.py -- gamst-dec.glb gamst-rigged.glb report.json`
3. `reencode.py` (him): the texture as a 1024 JPEG, one mesh, one skin, as
   `CastFigure` reads them.

   `python3.13 -I reencode.py gamst-rigged.glb gamst.glb tmpdir`
4. `scooter_asset.py` (the scooter): in its own frame (front +x, ground at 0,
   one unit long), handlebar turned straight, wheels split off as joints 1
   (front) and 2 (rear) about their axles. `axles.py` fitted the axles and
   tread radii to the lower half of each tyre's outer edge on the decimated
   model; the values are written into `scooter_asset.py` and
   `GamstScooter` (Artwork/Cast/Gamst.swift).

   `python3.13 -I scooter_asset.py scooter-dec.glb scooter.glb tmpdir`

## Lines

From the two clips the user gave (`gamst-sangdong-directions.mov`,
`gamst-thanks-riding.mov`, from
https://www.youtube.com/watch?v=o-nMYZaeAnc around 4:08–4:19 and 4:38).

1. `isolate.swift`: Apple's Voice Isolation, offline (wind, traffic and
   music out).
2. `speaker.py`: which voiced stretches are him rather than the passer-by
   (a voice model of the rest of the broadcast against the clips).
3. `cut.sh <iso.caf> <start> <end> <out.m4a>`: latency-compensated cut,
   80 Hz high-pass, short fades, −16 LUFS, AAC 96k mono.

| file | from | seconds |
| --- | --- | --- |
| ask.m4a | directions | 1.28–2.97 |
| ye-thanks.m4a | directions | 5.72–6.64 |
| okay-thanks.m4a | thanks-riding | 0.05–1.99 |
| ride-1.m4a | thanks-riding | 4.91–6.32 |
| ride-2.m4a | thanks-riding | 7.25–8.14 |
| ride-3.m4a | thanks-riding | 8.49–11.66 |
| ride-4.m4a | thanks-riding | 11.88–14.38 |

The words in each have not been checked by ear.

## His other two shirts, the chair and the fork (2026-12-21)

From the user's lighter copies of their Tripo models:
`gamst-shotgun-80k.glb` (the red Korea shirt),
`gamst-peach-80k.glb` (the blue Barcelona shirt and glasses),
`gamst-shotgun-chair-50k.glb` and
`gamst-peach-fork-50k.glb`. Mixamo's auto-rigger failed on both
shirts ("Unknown error", cause unknown), so they are rigged here, as he was.

1. `outfit_prep.py`: keep the UV map the colour texture uses, merge the
   seam-split points, decimate to 45,000 triangles.
2. `features.py`: the outfit's own arm height, thinnest wrist and neck.
3. `rig2.py`: `rig.py` with those three moved to the outfit's own
   (`'{"arm_dy": …, "wrist_dz": …, "neck_dy": …}'` after the paths).
4. `reencode.py`, as for him: `Artwork/Media/Cast/gamst-shotgun.glb`,
   `gamst-peach.glb`.
5. `chair3.py` and `fork3.py` (with `propkit.py` and `meshio.py`), from the
   welded, decimated props: `gamst-chair.glb` cut level through the gas
   column at 0.185 (joint 0 the base on the ground, joint 1 the seat, its
   child, swivelling on it), `gamst-fork.glb` split by colour (joint 0 the
   fork about its grip, joint 1 the peach half about the tips of the tines,
   which are grown on into it).

In the app (`Artwork/Cast/GamstWardrobe.swift`) both shirts are bound to his
rig on spare bones and swapped in a puff of smoke. The chair is drawn wider
than Tripo made it, its column cut down to put the cushion at his knees,
its back drawn up to his ears and its arms raised from the cushion to the
bottom of his belly, where his fists come down on them in "shotgun" as in
the broadcast (`chairPoint`, `armLift`); the fork at 0.16 and the peach at
0.095 of a body height to a unit of the file.

## Lines of his turns off the scooter (2026-12-21)

`loudcut.sh`: two-pass loudness to −16 LUFS (peaks under −1.5 dBTP), no
compression. `thumps.py`: where the fists land in the shotgun clip.

| file | from | seconds | said |
| --- | --- | --- | --- |
| shotgun.m4a | `gamst-shotgun-audio.mov` (uX_Et5er1Ck, about 22:31) | 9.040–15.062 | at 3.3 s of "shotgun"; thumps at 2.584 2.879 3.166 3.454 3.744 4.036 4.324 4.623 4.916 5.223 5.536 5.841 s of the file, each under a fist |
| ppotto.m4a | `gamst-ppotto-official-clip.mov` | 0.370–1.875 | at 8.85 s of "peach" (another broadcast: the peach clip's own sound has text-to-speech over it) |
| fall-ayu.m4a | `gamst-taxi-reaction.mov` | 4.403–4.978 | at 1.0 s of "crash" |
| fall-swear.m4a | `gamst-taxi-reaction.mov` | 4.403–5.613 | at 3.75 s of "crash", only with 거친 장난 허용 on |

The fall lines are his reaction to a question in a taxi, not to a fall.
When each is said is `GamstCues` (Sources/LoopCore/Antics/Gamst.swift) and
`GamstTalk` (Artwork/Cast/GamstTalk.swift). The app's only player of his
lines is `GamstVoice` (Artwork/Cast/GamstVoice.swift); the tests and the
film run that same player on free play's own simulation and frames, with
players that count instead of speakers (Tests/LoopCoreTests/GamstStage.swift).
