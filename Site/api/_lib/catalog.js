// What the store sells, by the names the app knows the characters by. The
// app's own list is checked against catalog.json, and catalog.json against
// this, so the three cannot drift apart unnoticed.
export default {
  starters: ['tabby', 'original'],
  paid: [
    'tuxedo', 'siamese', 'corgi', 'fox', 'rabbit', 'panda', 'raccoon',
    'football', 'soccer', 'silk', 'jet', 'astronaut', 'robot', 'knight', 'ninja', 'firefighter',
    'penguin', 'chick', 'mallard', 'owl', 'parrot', 'puffin',
  ],
  offers: { single: { count: 1 }, five: { count: 5 }, all: { count: null } },
};
