# Per-bird configuration for prep_bird.py: how Tripo's avian auto-rig names
# the parts of each model. Joint names without the 'tripo::' prefix.
# 'turn': degrees about +y that bring the bird to face +x (app axes).
# Labels: head, neck, trunk, tail, wingN (near, +z after turning), wingF,
# legN/legF chains [thigh, shank, foot...] (Tripo order, top to toes).
CFG = {
    'owl': dict(
        turn=0, height=0.752,
        head=['Head_1', 'Head_2'], neck=['Head_0'],
        trunk=['Root', 'Spine_0', 'Spine_1', 'Spine_2', 'Spine_3'], tail=['bone_12'],
        wingN=['bone_9', 'bone_10', 'bone_11'], wingF=['Spine_4'],
        legN=['0_Right_Limb_0', '0_Right_Limb_1', '0_Right_Limb_2', '0_Right_Limb_3', '0_Right_Limb_4', 'bone_22', 'bone_24'],
        legF=['0_Left_Limb_0', '0_Left_Limb_1', '0_Left_Limb_2', '0_Left_Limb_3', '0_Left_Limb_4'],
    ),
    'penguin': dict(
        turn=0, height=0.84,
        head=['Head_1'], neck=['Head_0', 'Spine_1'],
        trunk=['Root', 'Spine_0', 'bone_32', 'bone_33'],
        tail=['bone_24', 'bone_25', 'Tail_0', 'Tail_1', 'bone_28', 'bone_29', 'bone_30', 'bone_31'],
        wingN=['bone_9', 'bone_10', 'bone_11', 'bone_12'], wingF=['bone_5', 'bone_6', 'bone_7', 'bone_8'],
        legN=['bone_18', '0_Right_Limb_0', '0_Right_Limb_1', 'bone_21', 'bone_22', '0_Right_Limb_2'],
        legF=['bone_13', '0_Left_Limb_0', '0_Left_Limb_1', 'bone_16', '0_Left_Limb_2'],
    ),
    'chick': dict(
        turn=0, height=0.58,
        head=['Head_0', 'bone_16', 'Head_1'], neck=[],
        trunk=['Root', 'Spine_0', 'Spine_1', 'Spine_2', 'bone_18'], tail=['bone_20'],
        wingN=['bone_12', 'bone_13', 'bone_14'], wingF=['bone_9', 'bone_10', 'bone_11'],
        legN=['0_Right_Limb_0', '0_Right_Limb_1', '0_Right_Limb_2'],
        legF=['bone_2', '0_Left_Limb_0', '0_Left_Limb_1'],
    ),
    'mallard': dict(
        turn=-90, height=0.678,
        head=['Head_1', 'Head_2', 'bone_16', 'Head_3'], neck=['bone_12', 'Head_0'],
        trunk=['Root', 'Spine_0', 'bone_18', 'bone_20', 'bone_21'], tail=['bone_7', 'bone_19'],
        wingN=['bone_5', 'bone_6'], wingF=[],
        legN=['0_Right_Limb_0', '0_Right_Limb_1', '0_Right_Limb_2', '0_Right_Limb_3'],
        legF=['0_Left_Limb_0', '0_Left_Limb_1', '0_Left_Limb_2', '0_Left_Limb_3'],
    ),
    'parrot': dict(
        turn=0, height=0.60,
        head=['Head_0', 'Head_1', 'Head_2', 'bone_5'], neck=['bone_2'],
        trunk=['Root', 'Spine_0', 'Spine_1', 'Spine_2', 'bone_33', 'bone_34', 'bone_35', 'bone_36', 'bone_37', 'bone_38', 'bone_39'],
        tail=['Tail_0', 'Tail_1', 'Tail_2', 'bone_28', 'bone_29', 'bone_30'],
        wingN=['bone_16', 'bone_17'], wingF=['bone_7', 'bone_8'],
        legN=['0_Right_Limb_0', '0_Right_Limb_1', 'bone_20', '0_Right_Limb_2', '0_Right_Limb_3', 'bone_23', 'bone_24'],
        legF=['0_Left_Limb_0', '0_Left_Limb_1', 'bone_11', '0_Left_Limb_2', '0_Left_Limb_3', 'bone_14', 'bone_15'],
    ),
    'puffin': dict(
        turn=0, height=0.66,
        head=['Head_0', 'Head_1', 'Head_2'], neck=['Spine_2'],
        trunk=['Root', 'Spine_0', 'Spine_1', 'Spine_3', 'bone_19', 'bone_20', 'bone_2', 'bone_7'],
        tail=['bone_21', 'bone_22', 'bone_23', 'bone_1'],
        wingN=[], wingF=[],
        legN=['0_Right_Limb_0', '0_Right_Limb_1', '0_Right_Limb_2', '0_Right_Limb_3'],
        legF=['0_Left_Limb_0', '0_Left_Limb_1', '0_Left_Limb_2', '0_Left_Limb_3'],
    ),
}
LABELS = ['trunk', 'neck', 'head', 'tail', 'wingN', 'wingF', 'legN', 'legF']
COLORS = {'trunk': (0.6, 0.6, 0.6), 'neck': (1.0, 0.6, 0.1), 'head': (0.9, 0.15, 0.1), 'tail': (0.6, 0.2, 0.8),
          'wingN': (0.15, 0.3, 1.0), 'wingF': (0.1, 0.85, 0.9), 'legN': (0.1, 0.7, 0.1), 'legF': (0.7, 1.0, 0.2)}
def labels_of(cfg, names):
    lab = {}
    for key in LABELS:
        for n in cfg.get(key, []):
            lab[n] = key
    return [lab.get(n.replace('tripo::', ''), 'trunk') for n in names]

# Landmark joints: the base of the neck, the head's pivot, and on each leg
# the heel (top of the bare shank) and the ankle (where the toes begin).
JOINTS = {
    'owl': dict(headBall=0.13, neckR=0.11, nape=(0.05, 0.40), shoulder='Head_0', head='Head_1', kneeN='0_Right_Limb_2', ankleN='0_Right_Limb_3',
                kneeF='0_Left_Limb_2', ankleF='0_Left_Limb_3'),
    'penguin': dict(neckR=0.10, shoulder='Spine_1', head='Head_0', kneeN='0_Right_Limb_0', ankleN='0_Right_Limb_1',
                    kneeF='0_Left_Limb_0', ankleF='0_Left_Limb_1', kneeLift=0.06),
    'chick': dict(neckR=0.12, shoulder='Spine_1', head='Head_0', kneeN='0_Right_Limb_1', ankleN='0_Right_Limb_2',
                  kneeF='0_Left_Limb_0', ankleF='0_Left_Limb_1'),
    'mallard': dict(neckR=0.065, neckFrom=(0.1, 0.4), shoulder='bone_12', head='Head_1', kneeN='0_Right_Limb_1', ankleN='0_Right_Limb_2',
                    kneeF='0_Left_Limb_1', ankleF='0_Left_Limb_2'),
    'parrot': dict(neckR=0.07, shoulder='bone_2', head='Head_0', kneeN='0_Right_Limb_0', ankleN='0_Right_Limb_1',
                   kneeF='0_Left_Limb_0', ankleF='0_Left_Limb_1'),
    'puffin': dict(neckR=0.08, shoulder='Spine_2', head='Head_0', kneeN='0_Right_Limb_1', ankleN='0_Right_Limb_2',
                   kneeF='0_Left_Limb_1', ankleF='0_Left_Limb_2'),
}

# Wings. 'sheet': the folded wing is part of the body, so a spread wing is
# made apart, feather by feather (featherwing.py, FEATHERS below), growing
# from the shoulder under the folded wing's front. 'quad' = the folded
# wing's front-bottom, front-top, back-top and tip corners (x, y in the
# prepared model); the root is put by its front-top corner. span: root to
# tip; chord: at the root; wrist: where the hand begins (fraction of span).
# FOLD below is the folded wing's whole place, for the cover laid over it
# while the wing is spread (cover.py). 'limb': Tripo parted the wing (a
# flipper, a chick's stub): those points follow one bone hinged at 'root'.
WINGS = {
    'owl': dict(kind='sheet', quad=[(0.18, 0.30), (0.12, 0.56), (-0.36, 0.27), (-0.47, 0.17)],
                span=0.84, chord=0.42, wrist=0.42, tip=0.55, sweep=0.10, taper=1.0, round=0.2, belly=(0.08, 0.2), under=0.45),
    'mallard': dict(kind='sheet', quad=[(0.0, 0.30), (-0.02, 0.46), (-0.33, 0.395), (-0.35, 0.37)], flip=True,
                    span=0.66, chord=0.28, wrist=0.40, tip=0.22, sweep=0.20, taper=1.1, round=0.12, belly=(0.05, 0.17), under=0.6),
    'parrot': dict(kind='sheet', bottom=[(0, 0.08, 0.20), (0.5, -0.15, 0.155), (1, -0.45, 0.13)],
                   top=[(0, 0.02, 0.40), (0.35, -0.12, 0.30), (0.55, -0.20, 0.215), (1, -0.42, 0.165)],
                   span=0.78, chord=0.25, wrist=0.40, tip=0.25, sweep=0.18, taper=1.1, round=0.14, belly=(0.06, 0.11), under=0.5),
    'puffin': dict(kind='sheet', quad=[(0.04, 0.29), (0.03, 0.41), (-0.33, 0.215), (-0.44, 0.175)],
                   span=0.52, chord=0.17, wrist=0.38, tip=0.25, sweep=0.20, taper=1.1, round=0.12, belly=(0.1, 0.2), under=0.1),
    'penguin': dict(kind='limb', root={'N': 'bone_9', 'F': 'bone_5'}),
    'chick': dict(kind='limb', root={'N': 'bone_12', 'F': 'bone_9'}, plug=True),
}

# Feathering of the spread wings made apart (featherwing.py). nS/nP:
# secondaries and primaries; th_in/th_out: the innermost and outermost
# primary's angle back from straight out (degrees); prof: primary lengths,
# innermost first; ptip/pointFrom: pointed primaries from that one out;
# fingers/emarg/emt: how many outer primaries narrow (emarginate), by how
# much and where along them; pov/sov: overlap of neighbours; cov/pcov: how
# far the coverts reach down the secondaries and primaries; psi/hand: the
# hand's sweep and length (part of the hand's span).
FEATHERS = {
    'owl': dict(nS=12, nP=10, th_in=90, th_out=15, gamma=1.0,
                prof=[0.62, 0.66, 0.71, 0.77, 0.84, 0.91, 0.97, 1.0, 0.97, 0.84],
                ptip='round', ptipR=0.9, stip='round', stipR=1.1, fingers=5, emarg=0.64, emt=0.56,
                pov=1.45, sov=1.6, lean=14, cov=0.40, pcov=0.30, psi=4, hand=0.40, bone=0.12, tilt=0.07),
    'mallard': dict(nS=10, nP=10, th_in=96, th_out=6, gamma=0.85,
                    prof=[0.50, 0.55, 0.61, 0.68, 0.75, 0.83, 0.90, 0.96, 1.0, 0.99],
                    ptip='point', pointFrom=5, ppointR=0.45, ptipR=0.6, stip='round', stipR=0.45,
                    pov=1.75, sov=1.55, lean=10, cov=0.45, pcov=0.36, psi=14, hand=0.45, bone=0.12, tilt=0.06,
                    pwmax=0.17),
    'parrot': dict(nS=10, nP=10, th_in=94, th_out=10, gamma=0.9,
                   prof=[0.50, 0.55, 0.61, 0.68, 0.76, 0.84, 0.92, 0.98, 1.0, 0.93],
                   ptip='round', ptipR=1.0, stip='round', stipR=0.9, fingers=4, emarg=0.30, emt=0.66,
                   pov=1.45, sov=1.55, lean=12, cov=0.40, pcov=0.28, psi=10, hand=0.42, bone=0.12, tilt=0.06,
                   pwmax=0.15),
    'puffin': dict(nS=9, nP=10, th_in=96, th_out=5, gamma=0.8,
                   prof=[0.55, 0.60, 0.66, 0.72, 0.79, 0.86, 0.92, 0.97, 1.0, 0.98],
                   ptip='point', pointFrom=4, ppointR=0.42, ptipR=0.6, stip='round', stipR=0.6,
                   pov=1.75, sov=1.5, lean=10, cov=0.45, pcov=0.36, psi=16, hand=0.45, bone=0.12, tilt=0.06,
                   pwmax=0.18),
}
for _k, _v in FEATHERS.items():
    WINGS[_k]['feathers'] = _v

# The folded wing's whole place on the flank, seen from the near side
# (x, y), for the cover laid over it while the wing is spread.
FOLD = {
    'owl': [(0.19, 0.30), (0.13, 0.57), (-0.05, 0.47), (-0.36, 0.29), (-0.49, 0.165), (-0.30, 0.145), (-0.05, 0.165), (0.10, 0.22)],
    'mallard': [(0.01, 0.285), (-0.12, 0.272), (-0.24, 0.30), (-0.36, 0.36), (-0.33, 0.395), (-0.02, 0.462)],
    'parrot': [(0.10, 0.19), (0.0, 0.16), (-0.15, 0.13), (-0.45, 0.11), (-0.45, 0.20), (-0.25, 0.285), (-0.10, 0.335), (0.03, 0.41)],
    'puffin': [(0.06, 0.27), (0.03, 0.41), (-0.33, 0.215), (-0.45, 0.17), (-0.30, 0.17), (-0.10, 0.22)],
}
for _k, _v in FOLD.items():
    WINGS[_k]['fold'] = _v

WINGS['mallard']['grain'] = 0.5
