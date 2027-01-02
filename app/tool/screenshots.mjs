// Captures the app's screens from a real build.
//
// Not mock-ups: this drives the web build of `lib/main_demo.dart`, which is the
// shipping app with its outside-world dependencies overridden. The wardrobe
// list, the item detail and the scan flow rendered here are the real widgets
// reading real domain objects.
//
//   flutter build web -t lib/main_demo.dart --no-web-resources-cdn \
//     --dart-define=DEMO_BANNER=false --output=build/shots
//   npx http-server build/shots -p 8910 --silent &
//   node tool/screenshots.mjs
//
// `ONLY=light`, `dark` or `more` takes one part of the set. The three do not
// depend on each other, so they can be run at the same time.
//
// Chromium comes from the image; `playwright install` is neither needed nor
// wanted here.

import { mkdir } from 'node:fs/promises';
import { createRequire } from 'node:module';

// Resolved through `require` rather than a bare `import`, so a globally
// installed Playwright on NODE_PATH is found. ESM import specifiers ignore
// NODE_PATH, and this script is meant to run without adding a package.json to
// a Flutter project purely to hold one dev tool.
const require = createRequire(import.meta.url);
const { chromium } = require('playwright');

const BASE = process.env.DEMO_URL ?? 'http://127.0.0.1:8910';
const OUT = process.env.OUT ?? 'docs/screenshots';
// `SHOT_DATE=2026-12-22T10:00:00` is the day the app believes it is. The demo
// counts back from today, so in the first days of a month the calendar is empty.
const SHOT_DATE = process.env.SHOT_DATE;

// A phone-shaped viewport: these are the pictures of the phone app.
const VIEWPORT = { width: 420, height: 900 };

await mkdir(OUT, { recursive: true });

const browser = await chromium.launch({
  executablePath: process.env.CHROMIUM_PATH ?? '/opt/pw-browsers/chromium',
  args: ['--no-sandbox'],
});

/** Waits for Flutter to have painted something other than the loading screen. */
async function ready(page) {
  await page.waitForSelector('flt-glass-pane, flutter-view', { timeout: 60_000 });
  // Flutter renders to a canvas, so there is no DOM node to wait on for a
  // specific screen. A short settle is the honest way to do this.
  await page.waitForTimeout(2500);
}

async function shot(page, name) {
  // Park the pointer on the empty top edge first: a button the last tap landed on
  // would otherwise be captured in its hover shade, and a toggle's tooltip
  // would still be showing.
  await page.mouse.move(VIEWPORT.width / 2, 2);
  await page.waitForTimeout(500);
  await page.screenshot({ path: `${OUT}/${name}.png` });
  console.log(`captured ${name}.png`);
}

/** Clicks by on-screen text, which Flutter exposes through the a11y tree.
 *
 * Two lookups, because Flutter is not consistent about which it uses: a plain
 * label lands in the node's text, while a chip or a button with its own
 * semantics lands in `aria-label` and is invisible to `getByText`.
 */
async function tapText(page, text) {
  const byText = page.getByText(text, { exact: false }).first();
  const target = (await byText.count()) > 0
    ? byText
    : page.getByLabel(text, { exact: false }).first();
  await target.click();
  await page.waitForTimeout(1200);
}

/** Fails unless the bottom bar's five places are on screen.
 *
 * The bar replaced a drawer, and every other step here navigates by address,
 * which would carry on happily with no bar at all. This is the one place the
 * script looks at the navigation itself, so a build that lost it fails the run
 * instead of producing a full set of screenshots of a screen with no way
 * between them. Same two lookups as `tapText`, for the same reason.
 */
async function expectBar(page) {
  for (const label of ['Wardrobe', 'Today', 'Laundry', 'Outfits', 'More']) {
    // The destination as the bar exposes it: a tab or a button whose name
    // *starts with* the label as a whole word (Flutter appends "Tab 2 of 5"),
    // so neither a screen title that happens to say "Sell" nor a longer label
    // such as "More options" can stand in for a destination that is missing.
    const name = new RegExp(`^${label}(\\s|$)`);
    const found =
      (await page.getByRole('tab', { name }).count()) > 0 ||
      (await page.getByRole('button', { name }).count()) > 0;
    if (!found) throw new Error(`The bottom bar has no "${label}"`);
  }
}

/** Taps the wardrobe's grid/list toggle and fails unless the view changed.
 *
 * `from` is the label of the button to press, which names what pressing it
 * does; `to` is the label it must show afterwards. Throws, rather than carrying
 * on, if either is missing: a screenshot taken after a tap that did nothing is
 * a wrong picture with a right-looking name.
 */
async function toggleView(page, { from, to }) {
  // By role and name, not by label: Flutter puts a tooltip in the node's text
  // rather than its `aria-label`, so `getByLabel` never matched and the old
  // `.catch(() => {})` hid that the tap had never happened.
  await page.getByRole('button', { name: from }).first().click({ timeout: 10_000 });
  await page.getByRole('button', { name: to }).first().waitFor({ timeout: 10_000 });
  await page.waitForTimeout(1200);
}

/** A fresh phone on the wardrobe, with its text made clickable. */
async function openApp(theme) {
  const context = await browser.newContext({
    // The pictures are of a phone, so say so: on a desktop browser the app
    // says "computer" where these should say "phone".
    userAgent:
      'Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 ' +
      '(KHTML, like Gecko) Chrome/140.0.0.0 Mobile Safari/537.36',
    viewport: VIEWPORT,
    deviceScaleFactor: 2,
    colorScheme: theme,
    // Flutter's semantics tree is off until something asks for it. Without it
    // there are no nodes to click and the flow cannot be driven at all.
    forcedColors: 'none',
  });
  if (SHOT_DATE) await context.clock.setFixedTime(new Date(SHOT_DATE));
  const page = await context.newPage();

  page.on('console', (message) => {
    if (message.type() === 'error') console.error(`[browser] ${message.text()}`);
  });

  await page.goto(`${BASE}/`, { waitUntil: 'load' });
  await ready(page);

  await makeClickable(page);
  return { context, page };
}

/** Turns on the accessibility tree, which is what makes text clickable. */
async function makeClickable(page) {
  await page.evaluate(() => {
    const button = document.querySelector('flt-semantics-placeholder');
    if (!button) return;
    // On a phone Flutter only takes a tap on the exact middle, which is where
    // a screen reader puts one.
    const box = button.getBoundingClientRect();
    button.dispatchEvent(
      new MouseEvent('click', {
        bubbles: true,
        clientX: box.left + box.width / 2,
        clientY: box.top + box.height / 2,
      }),
    );
  });
  await page.waitForTimeout(800);
}

const wants = (part) => !process.env.ONLY || process.env.ONLY === part;

for (const theme of ['light', 'dark'].filter(wants)) {
  const { context, page } = await openApp(theme);

  await expectBar(page);
  // The demo puts off the reminder to back up by itself. Behind it comes the
  // offer to redo old cutouts, put off here the way anyone would, so the picture
  // is of the wardrobe and not mostly of a notice.
  if ((await page.getByText('No thanks').count()) > 0) await tapText(page, 'No thanks');
  await shot(page, `wardrobe-${theme}`);

  // The list view, reached through the toggle. Both are worth showing: the
  // grid is for finding a garment, the list for comparing several.
  if (theme === 'light') {
    // Each tap is checked by the toggle's own tooltip flipping, which it only
    // does once the view has changed. A tap that landed nowhere used to be
    // swallowed here and the "list" screenshot was a second copy of the grid.
    await toggleView(page, { from: 'Show as a list', to: 'Show as a grid' });
    await shot(page, 'wardrobe-list');
    await toggleView(page, { from: 'Show as a grid', to: 'Show as a list' });
  }

  await page.goto(`${BASE}/#/item/demo-jumper`, { waitUntil: 'load' });
  await ready(page);
  await shot(page, `item-detail-${theme}`);

  if (theme === 'light') {
    // The cutout editor, with a stroke actually drawn on it. An empty editor
    // would show the chrome and none of the point, and the drag is also the
    // only check that CanvasKit composites the mask the way the pixel tests
    // say it does.
    await page.goto(`${BASE}/#/item/demo-jumper/mask`, { waitUntil: 'load' });
    await ready(page);
    const { width, height } = VIEWPORT;
    const mid = { x: width / 2, y: height * 0.42 };
    await page.mouse.move(mid.x - 70, mid.y);
    await page.mouse.down();
    for (let dx = -70; dx <= 70; dx += 10) {
      await page.mouse.move(mid.x + dx, mid.y + Math.sin(dx / 20) * 12);
      await page.waitForTimeout(16);
    }
    await page.mouse.up();
    await page.waitForTimeout(800);
    await shot(page, 'cutout-editor');

    await page.goto(`${BASE}/#/scan`, { waitUntil: 'load' });
    await ready(page);
    await shot(page, 'scan-capture');

    // Front, then back — the shirt with a print across it is the case this
    // exists for, and one frame of it says more than the prose does.
    await tapText(page, 'Take a photo');
    await page.waitForTimeout(1200);
    await tapText(page, 'Add another photo');
    await page.waitForTimeout(1200);
    await shot(page, 'scan-collected');

    await tapText(page, 'Identify');
    await page.waitForTimeout(2500);
    await shot(page, 'scan-review');

    // The care-label flow. A capture now collects rather than reading, so
    // there are two screens worth showing: the shots taken so far, and the
    // review with what the reading changed.
    await page.goto(`${BASE}/#/item/demo-jumper/care-label`, {
      waitUntil: 'load',
    });
    await ready(page);
    await tapText(page, 'Take a photo');
    await page.waitForTimeout(1200);
    // A second side, which is the whole reason this screen exists.
    await tapText(page, 'Add another side');
    await page.waitForTimeout(1200);
    await shot(page, 'care-label-collected');

    await tapText(page, 'Read these');
    await page.waitForTimeout(2500);
    await shot(page, 'care-label-review');

    await page.goto(`${BASE}/#/item/demo-jumper/edit`, { waitUntil: 'load' });
    await ready(page);
    await shot(page, 'edit-item');


    // The pile scan, driven to its plan — the screen everything else serves.
    await page.goto(`${BASE}/#/pile`, { waitUntil: 'load' });
    await ready(page);
    await tapText(page, 'Take a photo');
    await page.waitForTimeout(3000);
    await shot(page, 'laundry-plan');

    // Adding clothes from a photo of the person wearing them: the start, then
    // the review with its three kinds of tile (one already owned and unticked,
    // one with a real outline, one that is a plain crop and says so).
    await page.goto(`${BASE}/#/scan/worn`, { waitUntil: 'load' });
    await ready(page);
    await shot(page, 'scan-worn-start');
    await tapText(page, 'Take a photo');
    await page.waitForTimeout(3500);
    await shot(page, 'scan-worn-review');

    // Worn today from a mirror photo: what it matched, ticked, and what it
    // did not recognise, offered as something to add.
    await page.goto(`${BASE}/#/laundry/worn/photo`, { waitUntil: 'load' });
    await ready(page);
    await tapText(page, 'Take a photo');
    await page.waitForTimeout(3500);
    await shot(page, 'worn-today-photo');

    // The three stages (basket, washing, drying). `laundry-piles` predates the
    // way back out of one, so the stages are shot from the current build.
    await page.goto(`${BASE}/#/laundry`, { waitUntil: 'load' });
    await ready(page);
    await shot(page, 'laundry-piles');

    // Treating a spill, driven to the vetted plan. The wool jumper is the
    // right subject: the canned advice includes a chlorine soak, and what the
    // screen shows is that soak refused with its reason.
    await page.goto(`${BASE}/#/item/demo-jumper/stain`, { waitUntil: 'load' });
    await ready(page);
    // Typed rather than tapping a chip. Flutter puts a real <input> behind the
    // focused field, and a chip's tap does not always reach the framework
    // through the accessibility node — whereas keystrokes always do, and the
    // button stays disabled until the field has something in it.
    await page.keyboard.type('Red wine', { delay: 40 });
    await page.waitForTimeout(600);
    await tapText(page, 'How do I get it out?');
    await page.waitForTimeout(3500);
    await shot(page, 'stain-advice');

    await page.goto(`${BASE}/#/outfits`, { waitUntil: 'load' });
    await ready(page);
    // Ideas, with the demo's canned London forecast: the weather line, the
    // note about what the wardrobe lacks for rain, and each card's weather
    // reason. The source is a fake in the demo build, so nothing is fetched.
    await page.waitForTimeout(800);
    await shot(page, 'outfits');

    // The Saved tab, reached by its own address rather than by tapping — a
    // Flutter TabBar label is not reliably in the accessibility tree, and the
    // route exists precisely so screens are drivable without one. Ideas, the
    // other tab, is `/outfits`, shot just above.
    await page.goto(`${BASE}/#/outfits/saved`, { waitUntil: 'load' });
    await ready(page);
    await shot(page, 'outfits-saved');

    await page.goto(`${BASE}/#/packing`, { waitUntil: 'load' });
    await ready(page);
    await shot(page, 'packing');

    // The outfit calendar: the month grid, then a day. The demo seeds about two
    // months of wears back from today, so the current month is never empty. The
    // day is yesterday, which the seed always logs, built from this machine's
    // own calendar day because that is the one the app will read it by.
    await page.goto(`${BASE}/#/calendar`, { waitUntil: 'load' });
    await ready(page);
    await shot(page, 'calendar');

    const yesterday = SHOT_DATE ? new Date(SHOT_DATE) : new Date();
    yesterday.setDate(yesterday.getDate() - 1);
    const pad = (n) => String(n).padStart(2, '0');
    const day = `${yesterday.getFullYear()}-${pad(yesterday.getMonth() + 1)}-${pad(yesterday.getDate())}`;
    await page.goto(`${BASE}/#/calendar/${day}`, { waitUntil: 'load' });
    await ready(page);
    await shot(page, 'calendar-day');

    // Selling, by address as the screens above are. The demo seeds three
    // listings, one in each state, so the tab shows a draft with its price and
    // what Depop's fee leaves, one that has sat long enough to be nudged, and a
    // sale with the running total. The bar is checked because this is a place
    // on it. Then the draft's editor, which carries the evidence for its price.
    await page.goto(`${BASE}/#/sell`, { waitUntil: 'load' });
    await ready(page);
    await expectBar(page);
    await shot(page, 'sell');

    await page.goto(`${BASE}/#/listing/demo-listing-1`, { waitUntil: 'load' });
    await ready(page);
    await shot(page, 'listing-editor');

    // Settings the way a person gets there now: through More. Failing to find
    // either word means the list or the bar has lost its way in.
    await page.goto(`${BASE}/#/more`, { waitUntil: 'load' });
    await ready(page);
    await expectBar(page);
    await tapText(page, 'Settings');
    await page.waitForTimeout(1200);
    await shot(page, 'settings');
  }

  await page.goto(`${BASE}/#/insights`, { waitUntil: 'load' });
  await ready(page);
  await shot(page, `insights-${theme}`);

  await context.close();
}

// What lives under More, and the screens that only show something once you have
// used them. A session of its own, because it starts a load, plans two days and
// changes the app's colour, and none of that may leak into the pictures above.
if (wants('more')) {
  const { context, page } = await openApp('light');
  const open = async (route) => {
    await page.goto(`${BASE}/#${route}`, { waitUntil: 'load' });
    await ready(page);
  };

  await open('/more');
  await shot(page, 'more');

  await open('/today');
  await shot(page, 'today');

  // Two garments that go different ways once logged: one to the basket, one
  // good for another wear.
  await open('/laundry/worn');
  // The trainers first: the rest are lower down until what they are worn with
  // brings them up.
  for (const garment of ['White trainers', 'Black tailored trousers', 'Cream silk blouse']) {
    await tapText(page, garment);
  }
  await shot(page, 'worn-today');

  // Picking several: held, because that is how it is started. On a page of its
  // own, since a press is only seen as held until the text is made clickable.
  const several = await context.newPage();
  await several.goto(`${BASE}/`, { waitUntil: 'load' });
  await ready(several);
  await several.waitForTimeout(1500);
  await several.mouse.move(100, 480);
  await several.mouse.down();
  await several.waitForTimeout(1000);
  await several.mouse.up();
  await several.waitForTimeout(500);
  await makeClickable(several);
  await tapText(several, 'Cream silk blouse');
  await tapText(several, 'Edit');
  await shot(several, 'edit-several');
  await several.close();

  await open('/buy');
  await tapText(page, 'Take a photo');
  await page.waitForTimeout(2500);
  await shot(page, 'should-i-buy');

  // Two days given an outfit, so the week shows one planned and one still open.
  await open('/plan');
  for (const outfit of ['Office', 'Weekend']) {
    await page.getByRole('button', { name: 'Choose' }).first().click();
    await page.waitForTimeout(1200);
    await tapText(page, outfit);
  }
  await shot(page, 'plan-the-week');

  await open('/repairs');
  await tapText(page, 'How to fix it');
  await shot(page, 'repairs');

  await open('/year');
  await shot(page, 'year-in-review');

  // A load started from the Basket, then the stage it went to, with its timer.
  await open('/laundry');
  // Below the fold, and a list builds a row only once it is nearly on screen.
  await page.mouse.move(VIEWPORT.width / 2, VIEWPORT.height / 2);
  for (let i = 0; i < 6; i++) {
    if ((await page.getByRole('button', { name: 'Start this load' }).count()) > 0) break;
    await page.mouse.wheel(0, 300);
    await page.waitForTimeout(500);
  }
  await tapText(page, 'Start this load');
  await page.waitForTimeout(1200);
  await tapText(page, 'Washing');
  await shot(page, 'wash-timer');

  await open('/laundry');
  await tapText(page, 'Drying');
  await tapText(page, 'Put away');
  await page.waitForTimeout(800);
  await shot(page, 'put-away');

  // The same wardrobe in another colour. Last, because it is remembered.
  await open('/settings');
  await tapText(page, 'Purple');
  await tapText(page, 'Square');
  await shot(page, 'your-own-look');

  await context.close();
}

await browser.close();
console.log('done');
