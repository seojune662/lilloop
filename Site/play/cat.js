// Decides whether the page's character is out, and gives it one menu in the
// bar along the top: who it is, how big, and whether it is resting. The
// stage, the body and its files are fetched only when it is called.

const english = document.documentElement.lang.toLowerCase().startsWith("en");
const words = english
    ? {
        menu: "Character", who: "Character", size: "Size", rest: "Rest", call: "Call",
        hint: "Drag to move it. Let go mid-swing to throw it.",
        names: { tabby: "Ginger cat", corgi: "Corgi", panda: "Panda", raccoon: "Raccoon" },
    }
    : {
        menu: "캐릭터", who: "캐릭터", size: "크기", rest: "쉬게 하기", call: "부르기",
        hint: "끌어서 옮길 수 있습니다. 움직이던 중에 놓으면 던져집니다.",
        names: { tabby: "치즈 고양이", corgi: "웰시 코기", panda: "판다", raccoon: "라쿤" },
    };
const ACTORS = ["tabby", "corgi", "panda", "raccoon"];
const SIZES = { least: 48, most: 240, step: 4 };
const button = document.querySelector("[data-cat-switch]");
const calm = matchMedia("(prefers-reduced-motion: reduce)");
const KEY = "lilloop.cat", WHO = "lilloop.cat.actor", SIZE = "lilloop.cat.size";

// The choices last as long as this tab, so a rested character stays rested
// on the next page and is the same one at the same size. They are kept in
// the browser and never sent.
const recall = (key) => {
    try {
        return sessionStorage.getItem(key);
    } catch {
        return null;
    }
};
const remember = (key, value) => {
    try {
        sessionStorage.setItem(key, value);
    } catch {
        // Without storage the choice lasts for this page.
    }
};
const fit = () => Math.min(112, Math.max(68, Math.round(document.documentElement.clientWidth * 0.08 / 4) * 4));

let stage = null, opening = null, out = false;
let actor = ACTORS.includes(recall(WHO)) ? recall(WHO) : ACTORS[0];
let size = Number(recall(SIZE));
if (!(size >= SIZES.least && size <= SIZES.most)) size = null;

const make = (tag, className, text) => {
    const el = document.createElement(tag);
    if (className) el.className = className;
    if (text != null) el.textContent = text;
    return el;
};

/// The panel let down from the bar. Its parts are ordinary form controls.
function build() {
    const panel = make("div", "cat-panel");
    panel.id = "cat-panel";
    panel.hidden = true;
    panel.setAttribute("role", "group");
    panel.setAttribute("aria-label", words.menu);
    panel.setAttribute("data-stage-cover", "");

    const who = make("fieldset", "cat-who");
    who.append(make("legend", null, words.who));
    const picks = new Map();
    for (const name of ACTORS) {
        const label = make("label", "cat-pick");
        const input = make("input");
        input.type = "radio";
        input.name = "cat-actor";
        input.value = name;
        input.checked = name === actor;
        label.append(input, make("span", null, words.names[name]));
        who.append(label);
        picks.set(name, input);
    }

    const row = make("label", "cat-size");
    const slider = make("input");
    slider.type = "range";
    slider.min = String(SIZES.least);
    slider.max = String(SIZES.most);
    slider.step = String(SIZES.step);
    slider.value = String(size ?? fit());
    const number = make("output", null, slider.value);
    row.append(make("span", null, words.size), slider, number);

    const toggle = make("button", "cat-rest", words.rest);
    toggle.type = "button";
    const hint = make("p", "cat-hint", words.hint);
    panel.append(who, row, toggle, hint);
    return { panel, who, picks, slider, number, toggle, hint };
}

if (button && typeof WebGL2RenderingContext === "function") {
    const parts = build();
    const { panel, picks, slider, number, toggle, hint } = parts;
    button.textContent = words.menu;
    button.setAttribute("aria-expanded", "false");
    button.setAttribute("aria-controls", panel.id);
    button.after(panel);
    button.hidden = false;

    const show = () => {
        toggle.textContent = out ? words.rest : words.call;
        hint.hidden = !out;
        for (const [name, input] of picks) input.checked = name === actor;
    };

    const close = (refocus) => {
        if (panel.hidden) return;
        panel.hidden = true;
        button.setAttribute("aria-expanded", "false");
        if (refocus) button.focus();
    };
    const open = () => {
        // Until a size is chosen the slider shows the one that suits the
        // window as it is now.
        if (size == null) slider.value = number.textContent = String(stage ? stage.size : fit());
        panel.hidden = false;
        button.setAttribute("aria-expanded", "true");
    };

    const call = async () => {
        out = true;
        show();
        try {
            opening ??= import("./stage.js").then((module) => module.Stage.open({ actor, size }));
            stage = await opening;
            if (stage.actor !== actor) await stage.choose(actor);
            stage.resize(size);
            if (out) stage.start();
        } catch {
            // No WebGL 2, or a file did not arrive: the page stays as written.
            out = false;
            opening = null;
            stage = null;
            close(false);
            button.hidden = true;
        }
    };
    const rest = () => {
        out = false;
        stage?.stop();
        show();
    };

    button.addEventListener("click", () => (panel.hidden ? open() : close(false)));
    document.addEventListener("keydown", (event) => {
        if (event.key === "Escape" && !panel.hidden) close(panel.contains(document.activeElement));
    });
    // A press or a move of the focus to anywhere else puts the panel away.
    document.addEventListener("pointerdown", (event) => {
        if (!panel.hidden && event.target instanceof Node && !panel.contains(event.target) &&
            !button.contains(event.target)) {
            close(false);
        }
    });
    document.addEventListener("focusin", (event) => {
        if (!panel.hidden && event.target instanceof Node && !panel.contains(event.target) &&
            !button.contains(event.target)) {
            close(false);
        }
    });

    toggle.addEventListener("click", () => {
        if (out) {
            rest();
            remember(KEY, "off");
        } else {
            call();
            remember(KEY, "on");
        }
    });

    for (const [name, input] of picks) {
        input.addEventListener("change", async () => {
            if (!input.checked) return;
            const before = actor;
            actor = name;
            remember(WHO, name);
            if (!stage) return;
            try {
                await stage.choose(name);
            } catch {
                // Its files did not arrive: the one already here stays.
                if (actor === name) {
                    actor = before;
                    remember(WHO, before);
                    show();
                }
            }
        });
    }

    slider.addEventListener("input", () => {
        size = Number(slider.value);
        number.textContent = slider.value;
        remember(SIZE, slider.value);
        stage?.resize(size);
    });

    // People who asked their system for less motion call it themselves.
    calm.addEventListener("change", () => {
        if (calm.matches && out && recall(KEY) !== "on") rest();
    });
    show();
    const choice = recall(KEY);
    if (choice === "on" || (choice !== "off" && !calm.matches)) {
        if (document.readyState === "complete") call();
        else window.addEventListener("load", call, { once: true });
    }
}
