// The not-found page is one file for both languages. Under /en/ it answers
// in English only. The cat that walks about the first page is separate, in
// /play/.
const root = document.documentElement;
if (root.dataset.page === "missing" && /^\/en(\/|$)/.test(location.pathname)) {
  root.lang = "en";
  document.title = "Page not found · LIL LOOP";
  for (const part of document.querySelectorAll('[data-lang="ko"]')) part.hidden = true;
  for (const home of document.querySelectorAll(".menubar-app")) home.setAttribute("href", "/en/");
  document.querySelector('.lang a[lang="en"]')?.setAttribute("aria-current", "true");
}
