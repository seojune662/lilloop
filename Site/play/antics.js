// What each character knows how to do with a moment to itself, and how often
// it feels like it. Generated from the app's own lists (LoopCore: Antics).
// seconds, energy and lull are ranges; room and headroom are body lengths.

const table = {
    tabby: {
        eagerness: 0.65, lull: [6,13], answers: 0.8,
        antics: [
            { name: "yarn", seconds: [6.4,7.4], room: 2, headroom: 1.15, energy: [0.3,1] },
            { name: "feast", seconds: [6.4,7.6], room: 1.45, headroom: 1.15, energy: [0,1], weight: 1.3 },
            { name: "knead", seconds: [5.4,6.6], room: 1.2, headroom: 1.15, energy: [0,0.8] },
            { name: "chase", seconds: [5.8,6.6], room: 1.4, headroom: 1.1, energy: [0.5,1] },
            { name: "loaf", seconds: [7,9.5], room: 1.1, headroom: 1.25, energy: [0,0.45], weight: 0.9 },
            { name: "stretch", seconds: [4.8,5.6], room: 1.3, headroom: 1.15, energy: [0,0.5] },
            { name: "wash", seconds: [5.2,6.6], room: 0.9, headroom: 1.1, energy: [0.25,1], weight: 0.7, facesViewer: true },
            { name: "beg", seconds: [3.8,4.6], room: 0.9, headroom: 1.1, energy: [0,1], weight: 1.2, occasion: "poked", facesViewer: true },
            { name: "flop", seconds: [4.2,5.4], room: 1.1, headroom: 1, energy: [0,1], weight: 1.1, occasion: "poked" },
            { name: "puff", seconds: [2.8,3.4], room: 0.9, headroom: 1.45, energy: [0,1], weight: 0.9, occasion: "poked" },
            { name: "snub", seconds: [3.8,4.6], room: 0.9, headroom: 1.2, energy: [0,1], occasion: "poked", cheeky: true },
        ],
    },
    tuxedo: {
        eagerness: 0.65, lull: [6,13], answers: 0.8,
        antics: [
            { name: "box", seconds: [7,8], room: 1.9, headroom: 1.1, energy: [0.15,1] },
            { name: "groom", seconds: [5.8,6.6], room: 0.7, headroom: 1.25, energy: [0.25,1], weight: 1.2, facesViewer: true },
            { name: "nod", seconds: [6.6,7.6], room: 0.8, headroom: 1.15, energy: [0,0.45], weight: 1.6 },
            { name: "zoomies", seconds: [3.7,4.3], room: 1.2, headroom: 1.15, energy: [0.6,1] },
            { name: "chatter", seconds: [4.7,5.4], room: 0.9, headroom: 1.15, energy: [0.25,1] },
            { name: "bow", seconds: [3.9,4.5], room: 1.1, headroom: 1.15, energy: [0.25,1], weight: 1.2 },
            { name: "softshoe", seconds: [4.8,5.4], room: 1, headroom: 1.3, energy: [0.5,1] },
            { name: "startle", seconds: [2.5,2.9], room: 0.9, headroom: 1.6, energy: [0.25,1], occasion: "poked" },
            { name: "huff", seconds: [3.9,4.5], room: 0.9, headroom: 1.15, energy: [0.25,1], occasion: "poked" },
            { name: "crab", seconds: [3.3,3.7], room: 1.3, headroom: 1.4, energy: [0.25,1], occasion: "poked" },
        ],
    },
    siamese: {
        eagerness: 0.7, lull: [6,13], answers: 0.8,
        antics: [
            { name: "serviceBell", seconds: [6,6.8], room: 1.8, headroom: 1.15, energy: [0.1,1] },
            { name: "yowl", seconds: [4.8,4.8], room: 0.9, headroom: 1.25, energy: [0.25,1], weight: 1.3 },
            { name: "stare", seconds: [6,6], room: 0.7, headroom: 1.2, energy: [0,1], facesViewer: true },
            { name: "wash", seconds: [5.7,5.7], room: 0.7, headroom: 1.1, energy: [0,0.8] },
            { name: "stretch", seconds: [4.6,4.6], room: 1, headroom: 1.15, energy: [0,0.45], weight: 1.4 },
            { name: "pounce", seconds: [5.6,5.6], room: 1.7, headroom: 1.5, energy: [0.5,1], weight: 1.4 },
            { name: "feather", seconds: [4.6,4.6], room: 1.6, headroom: 1.85, energy: [0.5,1], weight: 1.2 },
            { name: "shakepaw", seconds: [3,3], room: 0.7, headroom: 1.15, energy: [0,1], occasion: "poked" },
            { name: "backtalk", seconds: [3,3], room: 0.7, headroom: 1.3, energy: [0,1], weight: 1.2, occasion: "poked", facesViewer: true },
        ],
    },
    corgi: {
        eagerness: 0.7, lull: [6,12], answers: 0.8,
        antics: [
            { name: "slipperGuard", seconds: [4.6,5.4], room: 1.5, headroom: 1.05, energy: [0,1], occasion: "poked", facesViewer: true },
            { name: "cheekBrush", seconds: [6,7.2], room: 1.7, headroom: 1.05, energy: [0.1,0.8] },
            { name: "scentTrail", seconds: [6.6,7.6], room: 1.8, headroom: 1.05, energy: [0.25,1] },
            { name: "shakePaw", seconds: [3.8,4.6], room: 1.5, headroom: 1, energy: [0,1], occasion: "poked" },
            { name: "chinRest", seconds: [7,8.2], room: 1.6, headroom: 1, energy: [0,0.45] },
            { name: "tug", seconds: [6,6.8], room: 1.9, headroom: 1, energy: [0.4,1] },
            { name: "herd", seconds: [6.6,7.4], room: 1.9, headroom: 1, energy: [0.3,1] },
        ],
    },
    fox: {
        eagerness: 0.6, lull: [7,15], answers: 0.7,
        antics: [
            { name: "nestle", seconds: [7.2,8.8], room: 1.7, headroom: 1.1, energy: [0,0.45] },
            { name: "cache", seconds: [7,8], room: 1.9, headroom: 1.1, energy: [0.2,1] },
            { name: "sneeze", seconds: [4.4,4.7], room: 1, headroom: 1, energy: [0.25,1] },
            { name: "scratch", seconds: [4.6,5.4], room: 1, headroom: 0.95, energy: [0.25,1] },
            { name: "dig", seconds: [4.4,5.4], room: 2, headroom: 1.05, energy: [0.35,1] },
            { name: "startle", seconds: [2.3,2.7], room: 0.9, headroom: 1.5, energy: [0.25,1], occasion: "poked" },
            { name: "grin", seconds: [3.6,4.2], room: 1.2, headroom: 0.95, energy: [0.25,1], occasion: "poked", facesViewer: true },
        ],
    },
    rabbit: {
        eagerness: 0.65, lull: [6,13], answers: 0.75,
        antics: [
            { name: "grassNest", seconds: [6.8,7.8], room: 1.4, headroom: 1.1, energy: [0.1,0.9] },
            { name: "periscope", seconds: [4.2,5.6], room: 0.7, headroom: 1.1, energy: [0.25,1], weight: 1.2 },
            { name: "binky", seconds: [2.25,2.45], room: 1.1, headroom: 1.5, energy: [0.5,1], weight: 1.1 },
            { name: "wash", seconds: [5.6,7], room: 0.7, headroom: 1, energy: [0.25,1] },
            { name: "carrot", seconds: [6.4,7.6], room: 0.8, headroom: 1, energy: [0.25,1] },
            { name: "yawn", seconds: [7.5,9.5], room: 0.9, headroom: 0.95, energy: [0,0.45], weight: 1.4 },
            { name: "thump", seconds: [2.5,3], room: 0.8, headroom: 1.1, energy: [0.25,1], occasion: "poked" },
            { name: "flop", seconds: [5.2,6.8], room: 1, headroom: 0.95, energy: [0,0.8] },
            { name: "nudge", seconds: [2.6,3.2], room: 0.7, headroom: 1.05, energy: [0.25,1], occasion: "poked", facesViewer: true },
            { name: "flick", seconds: [3.3,3.7], room: 0.9, headroom: 1.1, energy: [0.25,1], weight: 0.8, occasion: "poked", facesViewer: true, cheeky: true },
        ],
    },
    panda: {
        eagerness: 0.7, lull: [6,12], answers: 0.8,
        antics: [
            { name: "basketGuard", seconds: [5.4,6.4], room: 1.6, headroom: 1.15, energy: [0,1], occasion: "poked", facesViewer: true },
            { name: "pawPrint", seconds: [6.6,7.6], room: 1.8, headroom: 1.1, energy: [0.15,1] },
            { name: "bambooFlute", seconds: [7,8.4], room: 1.9, headroom: 1.25, energy: [0.05,0.8] },
            { name: "noseTickle", seconds: [4.8,5.6], room: 1.5, headroom: 1.1, energy: [0,1], occasion: "poked" },
            { name: "leafSort", seconds: [7,8.4], room: 1.6, headroom: 1.15, energy: [0,0.45] },
            { name: "bamboo", seconds: [7.2,8.2], room: 1.7, headroom: 1.1, energy: [0,1] },
            { name: "logroll", seconds: [6,7], room: 1.7, headroom: 1.05, energy: [0.35,1] },
        ],
    },
    raccoon: {
        eagerness: 0.7, lull: [6,12], answers: 0.8,
        antics: [
            { name: "inspectPoke", seconds: [4.8,5.8], room: 1.4, headroom: 1.1, energy: [0,1], occasion: "poked", facesViewer: true },
            { name: "balance", seconds: [7.2,8.4], room: 1.9, headroom: 1.1, energy: [0.15,1] },
            { name: "tailComb", seconds: [6.8,8], room: 1.7, headroom: 1.1, energy: [0.1,0.8] },
            { name: "stash", seconds: [4.8,5.6], room: 1.5, headroom: 1.05, energy: [0,1], occasion: "poked" },
            { name: "treasurePolish", seconds: [6.8,8], room: 1.4, headroom: 1.05, energy: [0,0.45] },
            { name: "rinse", seconds: [7,8], room: 1.8, headroom: 1.05, energy: [0.1,1] },
            { name: "lockbox", seconds: [7.4,8.4], room: 1.8, headroom: 1.1, energy: [0.2,1] },
        ],
    },
    penguin: {
        eagerness: 0.7, lull: [6,12], answers: 0.8,
        antics: [
            { name: "guardEgg", seconds: [4.8,5.6], room: 1, headroom: 1.15, energy: [0,1], occasion: "poked" },
            { name: "warmFeet", seconds: [7,8.4], room: 0.9, headroom: 1.1, energy: [0,0.45] },
            { name: "pebble", seconds: [6.6,7.4], room: 1.5, headroom: 1.1, energy: [0.15,1] },
            { name: "iceSlide", seconds: [5.6,6.4], room: 1.7, headroom: 1.1, energy: [0.5,1] },
            { name: "flipperClap", seconds: [3.8,4.5], room: 1.15, headroom: 1.15, energy: [0,1], occasion: "poked", facesViewer: true },
            { name: "snowStack", seconds: [6.6,7.5], room: 1.3, headroom: 1.15, energy: [0.2,1] },
            { name: "iceBalance", seconds: [4.8,5.5], room: 1, headroom: 1.25, energy: [0.3,1] },
        ],
    },
    chick: {
        eagerness: 0.7, lull: [6,12], answers: 0.8,
        antics: [
            { name: "shellHelmet", seconds: [4.4,5.2], room: 1.1, headroom: 1, energy: [0,1], occasion: "poked" },
            { name: "wormTug", seconds: [6.2,7], room: 1.2, headroom: 1, energy: [0.3,1] },
            { name: "eggshell", seconds: [5.6,6.4], room: 1.1, headroom: 1, energy: [0.15,1] },
            { name: "peck", seconds: [4.5,5.4], room: 0.9, headroom: 0.9, energy: [0.25,1], weight: 1.3 },
            { name: "flap", seconds: [4.3,4.9], room: 0.8, headroom: 1.1, energy: [0.55,1] },
            { name: "cheep", seconds: [3.8,4.2], room: 0.7, headroom: 0.95, energy: [0.25,1], facesViewer: true },
            { name: "dandelion", seconds: [4.8,5.6], room: 1.3, headroom: 1.15, energy: [0,1], occasion: "poked" },
            { name: "leafNest", seconds: [6.5,7.8], room: 0.85, headroom: 0.95, energy: [0,0.45], weight: 1.5 },
        ],
    },
    mallard: {
        eagerness: 0.7, lull: [6,12], answers: 0.8,
        antics: [
            { name: "reedNest", seconds: [7,8], room: 1.5, headroom: 1.15, energy: [0.2,1] },
            { name: "flap", seconds: [3.8,4.6], room: 1.3, headroom: 1.5, energy: [0.55,1] },
            { name: "nap", seconds: [8,11], room: 0.9, headroom: 1, energy: [0,0.45], weight: 1.4 },
            { name: "scold", seconds: [3.1,3.7], room: 1, headroom: 1.3, energy: [0.25,1], occasion: "poked", facesViewer: true },
            { name: "shake", seconds: [3.2,4], room: 0.9, headroom: 1.2, energy: [0.25,1] },
            { name: "march", seconds: [3.7,4.5], room: 0.7, headroom: 1.2, energy: [0.4,1] },
            { name: "bubbleReply", seconds: [4.1,4.8], room: 1.1, headroom: 1.25, energy: [0,1], occasion: "poked", facesViewer: true },
        ],
    },
    owl: {
        eagerness: 0.5, lull: [9,18], answers: 0.8,
        antics: [
            { name: "leafListen", seconds: [7,8], room: 1.4, headroom: 1.1, energy: [0.1,1] },
            { name: "swivel", seconds: [6.7,7.2], room: 0.6, headroom: 1.15, energy: [0.25,1], weight: 1.3 },
            { name: "gauge", seconds: [6.7,7.2], room: 0.6, headroom: 1.15, energy: [0.25,1], facesViewer: true },
            { name: "tilt", seconds: [5.8,6.4], room: 0.6, headroom: 1.15, energy: [0.25,1], weight: 1.2, facesViewer: true },
            { name: "wink", seconds: [4.6,5], room: 0.6, headroom: 1.15, energy: [0.25,1], weight: 0.7, facesViewer: true },
            { name: "fluff", seconds: [5,5.6], room: 0.9, headroom: 1.3, energy: [0.55,1] },
            { name: "hoot", seconds: [4.4,5], room: 0.8, headroom: 1.2, energy: [0.25,1] },
            { name: "pellet", seconds: [5.8,6.2], room: 1.4, headroom: 1.15, energy: [0.25,1], weight: 0.7 },
            { name: "doze", seconds: [7,7.6], room: 0.7, headroom: 1.5, energy: [0,0.45], weight: 1.5 },
            { name: "threat", seconds: [4.4,4.8], room: 1.4, headroom: 1.4, energy: [0.25,1], occasion: "poked", facesViewer: true },
            { name: "branch", seconds: [4.9,5.3], room: 0.6, headroom: 1.35, energy: [0.25,1], occasion: "poked" },
        ],
    },
    parrot: {
        eagerness: 0.7, lull: [6,13], answers: 0.8,
        antics: [
            { name: "perchBell", seconds: [6.2,7], room: 1.5, headroom: 1.05, energy: [0.3,1] },
            { name: "billWipe", seconds: [5.6,6.4], room: 1.5, headroom: 1.05, energy: [0.1,1] },
            { name: "dance", seconds: [4.6,7], room: 0.7, headroom: 1.25, energy: [0.5,1], weight: 1.2 },
            { name: "nut", seconds: [5.4,5.4], room: 0.9, headroom: 0.9, energy: [0.25,1] },
            { name: "squawk", seconds: [2.6,2.6], room: 0.8, headroom: 1.3, energy: [0.25,1], occasion: "poked" },
            { name: "talk", seconds: [3.8,4.4], room: 0.9, headroom: 1.25, energy: [0,1], occasion: "poked", facesViewer: true },
            { name: "doze", seconds: [7.4,8.6], room: 0.85, headroom: 1.05, energy: [0,0.45], weight: 1.4 },
        ],
    },
    puffin: {
        eagerness: 0.7, lull: [6,12], answers: 0.8,
        antics: [
            { name: "fishOffer", seconds: [4.2,5], room: 1.3, headroom: 1.05, energy: [0,1], occasion: "poked" },
            { name: "billClean", seconds: [6.6,7.8], room: 1.2, headroom: 1.05, energy: [0,0.45] },
            { name: "sandEels", seconds: [6.4,7], room: 1.5, headroom: 1.05, energy: [0.3,1] },
            { name: "burrow", seconds: [6.6,7.4], room: 1.5, headroom: 1.05, energy: [0.15,1] },
            { name: "beakDrum", seconds: [4.5,5.2], room: 1.1, headroom: 1.15, energy: [0,1], occasion: "poked" },
            { name: "seaShell", seconds: [5.8,6.6], room: 1.2, headroom: 1.1, energy: [0.15,1] },
            { name: "windTest", seconds: [5.6,6.5], room: 1.3, headroom: 1.2, energy: [0.3,1], facesViewer: true },
        ],
    },
};

const plain = { weight: 1, occasion: "idle", seated: false, facesViewer: false, cheeky: false };

/// The turns of one character, each with every field filled in. A character
/// without a list has none.
export function repertoire(actor) {
    const own = table[actor];
    if (!own) return { antics: [], eagerness: 0.6, lull: [7, 15], answers: 0.7 };
    return { ...own, antics: own.antics.map((a) => ({ ...plain, ...a })) };
}
