import { chromium } from 'playwright';
import { fileURLToPath } from 'node:url';
const browser = await chromium.launch({ executablePath: process.env.CHROMIUM_PATH || undefined });
const output = (name) => fileURLToPath(new URL('../ui/' + name, import.meta.url));
try {
  const page = await browser.newPage({
    viewport: { width: 1500, height: 960 },
    reducedMotion: 'reduce',
    deviceScaleFactor: 1.2,
  });
  await page.goto(new URL('../ui/index.html', import.meta.url).href);
  await page.addStyleTag({
    content: '#phone{transform:none!important;box-shadow:none!important;border-radius:0}',
  });
  const screens = [];
  for (const [id, caption] of [
    ['empty', '最初のすれ違いの前'],
    ['looks', 'フィルター'],
    ['journal', '自分の今日の1枚'],
    ['home', 'すれ違った人の写真'],
  ]) {
    await page.evaluate((id) => {
      jump(id);
      if (id === 'looks') {
        act('group:1');
        act('choose:6');
      }
    }, id);
    await page.evaluate(() => Promise.all([...document.images].map((i) => i.decode())));
    const png = await page.locator('#phone').screenshot({ animations: 'disabled' });
    screens.push({ img: png.toString('base64'), caption });
  }
  await page.setViewportSize({ width: 1580, height: 1080 });
  await page.evaluate((screens) => {
    document.querySelector('main').remove();
    document.body.innerHTML = `<section style="width:1580px;height:1080px;padding:62px 78px;background:radial-gradient(white,#eeeee9);color:#151615">
    <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:58px"><img src="brand/walkshake-ink.svg" width="300"><b style="font-size:30px">すれ違いから、はじまるSNS。</b></div>
    <div style="display:flex;justify-content:space-between;">${screens.map(({ img, caption }) => `<div style="text-align:center"><img style="display:block;border-radius:40px;box-shadow:0 0 0 6px #151515,0 20px 38px #15181330;margin-bottom:40px" width="326" src="data:image/png;base64,${img}"><b style="font-size:22px">${caption}</b></div>`).join('')}</div>
    <div style="margin-top:61px;display:flex;justify-content:space-between;font-size:16px;letter-spacing:1px;color:#555a55"><span><i style="display:inline-block;width:12px;height:12px;background:#2be36f;border-radius:50%"></i>　iOS　 画面構成案　 ／　 52の画面と状態</span><span>WALKSHAKE　　PRODUCT DESIGN</span></div></section>`;
  }, screens);
  await page.evaluate(() => Promise.all([...document.images].map((i) => i.decode())));
  await page.screenshot({ path: output('overview.jpg'), quality: 87 });
  await page.setViewportSize({ width: 1170, height: 1950 });
  await page.reload();
  await page.evaluate(() => {
    document.querySelector('main').remove();
    document.body.insertAdjacentHTML(
      'beforeend',
      `<section style="background:#101012;color:#fafafa;padding:44px 46px;height:1950px">
    <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:34px"><img src="brand/walkshake.svg" width="236"><b style="font-size:24px">フィルター　／　60 種類</b></div>
    ${families
      .map(
        (
          family,
        ) => `<div style="display:flex;height:178px;justify-content:space-between;align-items:center;border-top:1px solid #353538">
      <b style="width:112px;font-size:21px">${family}</b>
      ${looks.map((item, index) => (item.group === family ? `<div style="text-align:center;width:146px;font-size:17px"><div class="edited" style="height:118px;border-radius:13px;margin-bottom:8px">${painted('street', { index, amount: 100 })}</div>${item.name}</div>` : '')).join('')}
      </div>`,
      )
      .join('')}
    <div style="font-size:16px;color:#abadb1;margin-top:9px">ブラウザでのプレビュー　／　強さ 100%　　　iPhone での仕上がりとは異なります。</div></section>`,
    );
  });
  await page.evaluate(() => Promise.all([...document.images].map((i) => i.decode())));
  await page.screenshot({ path: output('filters.jpg'), quality: 82 });
} finally {
  await browser.close();
}
