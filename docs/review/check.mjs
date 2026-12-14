import { chromium } from 'playwright';
import assert from 'node:assert/strict';
import { pathToFileURL } from 'node:url';

const browser = await chromium.launch({ executablePath: process.env.CHROMIUM_PATH || undefined });
const errors = [];
try {
  const page = await browser.newPage({
    hasTouch: true,
    reducedMotion: 'reduce',
    viewport: { width: 390, height: 844 },
  });
  page.setDefaultTimeout(3500);
  page.on('pageerror', (e) => errors.push(e.message));
  page.on('requestfailed', (r) => {
    if (r.failure().errorText !== 'net::ERR_ABORTED') errors.push(r.url().slice(0, 120));
  });
  await page.goto(
    process.argv[2]
      ? pathToFileURL(process.argv[2]).href
      : new URL('../ui/index.html', import.meta.url).href,
  );
  const ids = await page
    .locator('#links button')
    .evaluateAll((bs) => bs.map((b) => b.dataset.do.split(':')[1]));
  assert.equal(ids.length, 52);
  const go = (id) => page.evaluate((k) => jump(k), id);
  const click = (act) =>
    page
      .locator('#screen [data-do="' + act + '"]')
      .first()
      .click();
  const view = async (key) => assert.equal(await page.evaluate(() => location.hash), '#' + key);
  for (const [width, height] of [
    [320, 568],
    [390, 844],
    [430, 932],
    [1440, 960],
  ]) {
    await page.setViewportSize({ width, height });
    for (const id of ids) {
      await go(id);
      const problems = await page.evaluate(async () => {
        const screen = document.getElementById('screen');
        let problems = [];
        await Promise.all(
          [...screen.querySelectorAll('img')].map((img) =>
            img.decode().catch(() => problems.push('image: ' + img.src.slice(-32))),
          ),
        );
        if (screen.scrollWidth > screen.clientWidth + 1) problems.push('horizontal overflow');
        if (!screen.childElementCount) problems.push('empty');
        if (screen.querySelector('[d="undefined"]')) problems.push('unknown icon');
        if (screen.querySelector('.tabs') && screen.querySelectorAll('.tabs .tab').length !== 5)
          problems.push('tabs');
        return problems;
      });
      if (problems.length) errors.push({ width, id, problems });
    }
  }
  console.log('Checked all 52 screens at 4 viewport sizes.');
  await page.setViewportSize({ width: 390, height: 844 });
  const session = await page.context().newCDPSession(page);
  async function swipe(x, y, endX, endY) {
    for (let i = 0; i <= 5; i++)
      await session.send('Input.dispatchTouchEvent', {
        type: i ? 'touchMove' : 'touchStart',
        touchPoints: [{ x: x + ((endX - x) * i) / 5, y: y + ((endY - y) * i) / 5 }],
      });
    await session.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
    await page.waitForTimeout(60);
  }
  await go('empty');
  assert.equal(await page.locator('.journalCTA').count(), 1);
  await click('encounters');
  await view('encounters');
  assert.equal(await page.locator('[data-do="near"]').count(), 1);
  await click('friendsTab');
  await view('friends');
  await click('search');
  await view('search');
  await swipe(18, 300, 45, 170);
  await view('search');
  await swipe(8, 340, 155, 340);
  await view('friends');
  await click('take');
  await view('camera');
  await swipe(306, 340, 100, 335);
  await view('camera');
  await swipe(9, 301, 150, 304);
  await view('friends');
  await click('me');
  await view('me');
  await click('home');
  await click('take');
  await click('snap');
  await click('editLook');
  await view('looks');
  const results = await page.evaluate(() => {
    const presets = new Set();
    for (let n = 0; n < 10; n++) {
      act('group:' + n);
      for (const option of document.querySelectorAll('.tiles [data-do]:not([data-do="choose:-1"])')) {
        act(option.dataset.do);
        presets.add(document.querySelector('.compare .paint img').style.filter);
      }
    }
    return presets.size;
  });
  assert.equal(results, 60);
  await click('group:2');
  await click('choose:13');
  await page.locator('#strength').fill('37');
  await page.locator('.compare').hover();
  await page.mouse.down();
  assert.equal(await page.locator('.compare .paint').isVisible(), false);
  await page.mouse.up();
  assert.equal(await page.locator('.compare .paint').isVisible(), true);
  await click('applyLook');
  await view('review');
  assert.match(await page.locator('.editLook').innerText(), /桜色.*37%/s);
  await click('editLook');
  await click('choose:-1');
  await swipe(9, 253, 154, 251);
  await view('review');
  assert.match(await page.locator('.editLook').innerText(), /桜色.*37%/s);
  await click('confirm');
  await click('publish');
  await view('home');
  assert.equal(await page.locator('.myPhoto .paint').evaluate((b) => b.style.opacity), '0.37');
  await click('take');
  await view('camera');
  await click('snap');
  await click('editLook');
  await click('choose:2');
  await click('applyLook');
  await click('confirm');
  await click('publish');
  await view('home');
  await click('openMine');
  await view('record');
  assert.equal(await page.locator('.ownRecord .album .edited .paint').count(), 1);
  assert.equal(await page.locator('.fraction').innerText(), '2 / 2');
  await swipe(92, 360, 300, 360);
  assert.equal(await page.locator('.fraction').innerText(), '1 / 2');
  assert.equal(await page.locator('.album .paint').evaluate((b) => b.style.opacity), '0.37');
  await click('removePhoto');
  await click('deleteDone');
  assert.equal(await page.locator('.fraction').count(), 0);
  await go('home');
  const top = page.locator('.post').first();
  assert.equal(await top.locator('.fraction').innerText(), '3 / 4');
  await swipe(265, 375, 60, 375);
  assert.equal(await top.locator('.fraction').innerText(), '4 / 4');
  assert.equal(await top.locator('.unread').count(), 0);
  await click('like:3');
  await swipe(82, 375, 290, 375);
  assert.equal(await top.locator('[data-do="like:2"].red').count(), 0);
  await swipe(265, 375, 60, 375);
  assert.equal(await top.locator('[data-do="like:3"].red').count(), 1);
  // Both portrait scopes stay selectable, including before capture and after a retake.
  const scope = page.locator('#screen [data-do="scope"]');
  await go('face');
  assert.equal(await scope.innerText(), 'みんな');
  await click('scope');
  assert.equal(await scope.innerText(), '友達だけ');
  await click('scope');
  await click('confirm');
  assert.match(await page.locator('#modal').innerText(), /今日すれ違った人と友達/);
  await click('publish');
  await view('record');
  assert.match(await page.locator('.recordTools').innerText(), /みんな/);
  await click('camera');
  await click('scope');
  await click('flip');
  await click('snap');
  assert.equal(await scope.innerText(), '友達だけ');
  await click('retake');
  await click('snap');
  assert.equal(await scope.innerText(), '友達だけ');
  await click('confirm');
  assert.match(await page.locator('#modal').innerText(), /友達だけに届きます/);
  await click('publish');
  assert.match(await page.locator('.recordTools').innerText(), /友達だけ/);
  await click('slide:mine-0');
  assert.match(await page.locator('.recordTools').innerText(), /みんな/);
  await go('camera');
  await click('flip');
  await click('snap');
  assert.equal(await scope.innerText(), 'みんな');
  await go('friendPost');
  await click('me');
  await click('home');
  assert.equal(await page.locator('.post').count(), 1);
  assert.equal(await page.locator('.journal').count(), 0);
  await go('encounters');
  assert.equal(await page.locator('[data-do^="watch:"]').count(), 5);
  assert.equal(await page.locator('[data-do="watch:3"]').count(), 0);
  assert.deepEqual(errors, []);
  console.log(
    'Tabs, edge/vertical/album swipes, 60 looks, compare, cancel, append, delete, per-photo reaction, portrait scope and visibility passed.',
  );
} finally {
  await browser.close();
}
