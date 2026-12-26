# Animals and birds, from Tripo's export to the app's rig

How `Artwork/Media/Cast/{corgi,tuxedo,siamese,fox,rabbit,panda,raccoon}.glb`
(`prep_quad.py`) and `{penguin,chick,mallard,owl,parrot,puffin}.glb`
(`prep_bird.py`) were made, and how to make one for a character that is given
out with a code ([Docs/Codes.md](../../Docs/Codes.md)). Checked on 2026-12-22:
from the exports kept in `.build/tripo/cast/glb` these scripts write all
thirteen again, byte for byte.

People need none of this: Tripo's Mixamo rig is read as it is
(`Artwork/Cast/CastFigure.swift`). Tripo rigs an animal differently each
time, with joints in other places under other names, so the app has its own
bones and these scripts weigh the model on them.

They need Python 3 with numpy and `sips`. Blender's own Python has numpy:

```sh
PY=/Applications/Blender.app/Contents/Resources/5.3/python/bin/python3.13
T=Scripts/PetModel
```

## 1. A plain GLB

An export from Tripo's page is plain. One that came through its MCP server is
compressed, and has to be opened up first:

```sh
npx @gltf-transform/cli@4 copy export.glb copy.glb
npx @gltf-transform/cli@4 dequantize copy.glb choco.glb
```

About 40,000 triangles and a 2K texture, standing on all fours (a bird with
its wings folded), mouth closed. The prompts that worked are at the top of
`.build/tripo/cast/prompts.md`.

## 2. Which joint is what

```sh
$PY -I $T/glbinfo.py $T choco.glb      # each joint, its parent, where it is, the points that follow it
```

An entry of its own says what each is: in `quad_config.json` for an animal,
in `birdcfg.py` (`CFG`, `JOINTS`, `WINGS`; `FEATHERS` and `FOLD` for a wing
made apart) for a bird. Start from a copy of the entry of the animal it is
going to move like, and keep that one's `height`.

For an animal:

| key | what |
| --- | --- |
| `legs` | four joints down each leg, top to toes, `R` and `L` as Tripo has them. A point `[x, y, z]` or `["mix", a, b, 0.7]`, part of the way from one joint to another, does where a joint is missing |
| `head_joints`, `head_pivot` | what turns with the head, and where it turns |
| `ear_joints` | the joints of each ear, or `ear_cut`: how far down from the top the ears reach |
| `tail_joints`, `tail_root` | the tail. `tail_bones: 0` for a stub that does not swing |
| `foot` | the height of the ankle over the sole |
| `plantigrade_hind`, `toes` | for one that walks on its soles |
| `drop` | loose bits to leave out, by where they are |

To see the joints on the model, name the two at the tops of the hind legs and
the two at the tops of the fore legs:

```sh
$PY -I $T/look.py $T choco.glb look.png 1_Right_Limb_0,1_Left_Limb_0 0_Right_Limb_1,0_Left_Limb_0
```

## 3. The model

```sh
$PY -I $T/prep_quad.py $T $T/quad_config.json choco choco.glb choco-app.glb [folder for pictures]
$PY -I $T/prep_bird.py $T choco choco.glb choco-app.glb [report.json]
```

`render.py` draws any of these files from one side, and `quad.py` a bird from
the side with a grid of 0.1 over it, for the corners of its folded wing:

```sh
$PY -I $T/render.py $T choco-app.glb side.png side tex 600
$PY -I $T/quad.py $T choco-app.glb grid.png "0.18,0.30;0.12,0.56;-0.36,0.27;-0.47,0.17"
```

## 4. How it moves

The desk (`Scripts/character-codes.command`) refuses a model that lacks a
joint, but cannot tell whether a leg bends in the right place. The app's own
drawing shows that, without starting the app:

```sh
GUEST_LOOK=/tmp/choco GUEST_LOOK_MODELS="corgi=$PWD/choco-app.glb" \
  swift test --filter GuestLookTests/sheets
```

This writes `/tmp/choco/corgi-choco-app.glb.png`: the model on the corgi's
body standing, walking, sitting, in the air and in the middle of each of the
corgi's turns.
