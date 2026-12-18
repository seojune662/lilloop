// The checkout page. The app opens it with a transaction the server made
// (?_ptxn=txn_…); Paddle's checkout is laid over it. Nothing here grants a
// character: when the payment is done Paddle tells the server, and the app
// asks the server. This page only says what is happening and offers the way
// back to the app.

const root = document.documentElement;
const environment = root.dataset.environment === 'sandbox' ? 'sandbox' : 'live';
const given = new URLSearchParams(location.search).get('_ptxn') ?? '';
const transaction = /^txn_[a-z0-9]{26}$/.test(given) ? given : null;

function speak(language) {
  root.lang = language;
  for (const part of document.querySelectorAll('[data-lang]')) part.hidden = part.dataset.lang !== language;
  for (const link of document.querySelectorAll('[data-language]')) {
    if (link.dataset.language === language) link.setAttribute('aria-current', 'true');
    else link.removeAttribute('aria-current');
  }
}
const language = /^ko\b/i.test(navigator.language ?? '') ? 'ko' : 'en';
speak(language);
for (const link of document.querySelectorAll('[data-language]')) {
  link.addEventListener('click', (event) => {
    event.preventDefault();
    speak(link.dataset.language);
  });
}

let state = 'loading';
function show(next) {
  // Once paid, nothing that happens to the window afterwards changes that.
  if (state === 'done') return;
  state = next;
  root.dataset.state = next;
  for (const part of document.querySelectorAll('[data-when]')) part.hidden = part.dataset.when !== next;
}

function script(source) {
  return new Promise((resolve, reject) => {
    const tag = document.createElement('script');
    tag.src = source;
    tag.onload = resolve;
    tag.onerror = reject;
    document.head.append(tag);
  });
}

async function begin() {
  if (!transaction) return show('missing');
  const answer = await fetch(`/api/${environment}/config`, { cache: 'no-store' });
  const config = await answer.json();
  if (!config.enabled || !config.clientToken) return show('closed');

  await script('https://cdn.paddle.com/paddle/v2/paddle.js');
  const paddle = window.Paddle;
  if (environment === 'sandbox') paddle.Environment.set('sandbox');

  for (const link of document.querySelectorAll('[data-return]')) link.href = `lilloop://purchase?t=${transaction}`;
  const open = () => paddle.Checkout.open({ transactionId: transaction });
  for (const button of document.querySelectorAll('[data-reopen]')) button.addEventListener('click', open);

  let loaded = false;
  paddle.Initialize({
    token: config.clientToken,
    checkout: { settings: { displayMode: 'overlay', locale: language } },
    eventCallback(event) {
      if (event?.name === 'checkout.loaded') {
        loaded = true;
        show('open');
      } else if (event?.name === 'checkout.completed') {
        show('done');
      } else if (event?.name === 'checkout.closed') {
        show('left');
      } else if (event?.name === 'checkout.error' && !loaded) {
        show('failed');
      }
    },
  });
  // Paddle.js opens the transaction named in the address by itself. If it
  // has not after a while, ask for it.
  setTimeout(() => {
    if (!loaded && state === 'loading') open();
  }, 6000);
  setTimeout(() => {
    if (!loaded && state === 'loading') show('failed');
  }, 25000);
}

begin().catch(() => show('failed'));
