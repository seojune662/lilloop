// Decides whether the page's cat is out, and gives it one switch. The
// stage, the body and its files are fetched only when it is called.

const english = document.documentElement.lang.toLowerCase().startsWith("en");
const words = english
    ? { rest: "Rest the cat", call: "Call the cat" }
    : { rest: "고양이 쉬게 하기", call: "고양이 부르기" };
const button = document.querySelector("[data-cat-switch]");
const notes = document.querySelectorAll("[data-cat-note]");
const calm = matchMedia("(prefers-reduced-motion: reduce)");
const KEY = "lilloop.cat";

// The choice lasts as long as this tab, so a rested cat stays rested on the
// next page. It is kept in the browser and never sent.
const recall = () => {
    try {
        return sessionStorage.getItem(KEY);
    } catch {
        return null;
    }
};
const remember = (value) => {
    try {
        sessionStorage.setItem(KEY, value);
    } catch {
        // Without storage the choice lasts for this page.
    }
};

let stage = null, opening = null, out = false;

function show() {
    if (button) button.textContent = out ? words.rest : words.call;
    for (const note of notes) note.hidden = !out;
}

async function call() {
    out = true;
    show();
    try {
        opening ??= import("./stage.js").then((module) => module.Stage.open());
        stage = await opening;
        if (out) stage.start();
    } catch {
        // No WebGL 2, or a file did not arrive: the page stays as written.
        out = false;
        opening = null;
        show();
        if (button) button.hidden = true;
    }
}

function rest() {
    out = false;
    stage?.stop();
    show();
}

if (button && typeof WebGL2RenderingContext === "function") {
    button.hidden = false;
    button.addEventListener("click", () => {
        if (out) {
            rest();
            remember("off");
        } else {
            call();
            remember("on");
        }
    });
    // People who asked their system for less motion call the cat themselves.
    calm.addEventListener("change", () => {
        if (calm.matches && out && recall() !== "on") rest();
    });
    show();
    const choice = recall();
    if (choice === "on" || (choice !== "off" && !calm.matches)) {
        if (document.readyState === "complete") call();
        else window.addEventListener("load", call, { once: true });
    }
}
