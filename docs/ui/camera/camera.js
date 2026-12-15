'use strict';
// Photos are local sample files. There is no camera, upload or social API.
const samples = ['sky', 'smile', 'coffee', 'tail', 'night', 'street'].map((n) => '../assets/' + n + '.webp');
const $ = (id) => document.getElementById(id);
const phone = $('phone'),
  header = phone.querySelector('header'),
  footer = phone.querySelector('footer'),
  sheet = phone.querySelector('section');
const paths = {
  cross: 'M5 5L19 19M19 5L5 19',
  back: 'M15 4L7 12L15 20',
  next: 'M3 12H21M14 5L21 12L14 19',
  down: 'M5 9L12 16L19 9',
  undo: 'M9 5L3 11L9 17M3 11H14Q21 11 21 19',
  redo: 'M15 5L21 11L15 17M21 11H10Q3 11 3 19',
  flip: 'M2.5 10A10 10 0 0 1 20 6L21.5 8M21.5 3V8H16.5M21.5 14A10 10 0 0 1 4 18L2.5 16M2.5 21V16H7.5M12 9a3 3 0 1 0 .01 0',
  people: 'M12 8a4 4 0 1 0 -8 0a4 4 0 1 0 8 0M1 20Q1 14 8 14T15 20M16 4Q22 8 16 12M18 14Q23 15 23 20',
  eye: 'M1 12Q12 -4 23 12Q12 28 1 12ZM12 8.5a3.5 3.5 0 1 0 .01 0',
  filter: 'M12 2a5.8 5.8 0 1 0 .01 0M7.5 10a5.8 5.8 0 1 0 .01 0M16.5 10a5.8 5.8 0 1 0 .01 0',
  text: 'M1 20L7 4L13 20M3 14H11M22 20V11M22 15.5a3.6 4.5 0 1 0 0 .01',
  stamp:
    'M20.5 14H16Q14 14 14 16V21M14 21H8Q3 21 3 16V8Q3 3 8 3H16Q21 3 21 8V14L14 21M8 9H8.3M15 9H15.3M8 13Q10.5 16 13 13',
  pen: 'M3 21L4 16L17 3Q18 2 19 3L21 5Q22 6 21 7L8 20Z M14 6L18 10',
  mask: 'M3 3H21V21H3ZM9 3V21M15 3V21M3 9H21M3 15H21M5 6H7M11 12H13M17 18H19M17 6H19M5 18H7',
  poll: 'M4 20V10H8V20ZM10 20V4H14V20ZM16 20V14H20V20Z',
  timer: 'M12 5a8.5 8.5 0 1 0 .01 0M12 9V14L16 16M9 2H15M18 7L20 5',
  flash: 'M14 2L4 14H11L10 22L20 10H13Z',
  off: 'M13 6L14 2L10 7M7 10L4 14H11L10 22L15 16M17 13L20 10H15M3 3L21 21',
  trash: 'M3 6H21M9 6V3H15V6M5 6L6 21H18L19 6M10 10V17M14 10V17',
  frame: 'M6 2H18Q20 2 20 4V20Q20 22 18 22H6Q4 22 4 20V4Q4 2 6 2M4 7H20M4 17H20',
  save: 'M12 2V16M6 10L12 16L18 10M3 16V21H21V16',
};
const icon = (k) =>
  '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round" stroke-linecap="round" aria-hidden="true"><path d="' +
  paths[k] +
  '"/></svg>';
const b = (op, label, cls = '', html = label, disabled = false) =>
  '<button data-op="' +
  op +
  '" aria-label="' +
  label +
  '" class="' +
  cls +
  '" ' +
  (disabled ? 'disabled' : '') +
  '>' +
  html +
  '</button>';
const ib = (op, label, k, cls = 'glass', disabled = false) => b(op, label, cls, icon(k), disabled);
const row = (html) => '<div class="row">' + html + '</div>';
const strip = (html, cls = '') => '<div class="strip ' + cls + '">' + html + '</div>';
const hint = (msg) => '<div class="hint">' + msg + '</div>';
const names = {
  filter: 'フィルター',
  text: '文字',
  stamp: 'スタンプ',
  pen: 'ペン',
  mask: 'モザイク',
  poll: '投票',
};
const groups = [...new Set(looks.map((x) => x.group))];
const colors = ['#ffffff', '#18181b', '#ff7992', '#ffc959', '#52e49a', '#80cbff', '#c49afa', '#eeaa73'];
const colorsJP = ['白', '黒', 'ピンク', '黄', '緑', '水色', '紫', 'オレンジ'];
const fonts = [
  'sans-serif',
  '"Hiragino Mincho ProN","Yu Mincho","Noto Serif CJK JP",serif',
  '"Hiragino Maru Gothic ProN",ui-rounded,"Arial Rounded MT Bold",sans-serif',
  '"Klee","YuKyokasho","YuKyokasho Yoko",cursive',
];
const fontNames = ['ゴシック', '明朝', '丸文字', '手書き'];
const clone = (x) => JSON.parse(JSON.stringify(x)),
  clamp = (n, min, max) => Math.max(min, Math.min(n, max));
const blank = () => ({ index: -1, amount: 80, tune: [0, 0, 0, 0, 0, 0], layers: [], lines: [], poll: [] });
let s = blank(),
  old,
  past = [],
  future = [],
  mode = 'camera',
  sel = -1,
  group = 0,
  pen = 12,
  mask = 100,
  color = 0,
  penKind = 0,
  solid = false;
let manual = false,
  control = 0;
const sliders = ['明るさ', 'コントラスト', '彩度', '色温度', 'フェード', '粒子'];
let zoom = 1,
  selfie = false,
  restricted = false,
  timer = 0,
  light = false,
  locked = false,
  total = 0,
  loaded = false,
  preview = false;
let photo = new Image(),
  fileURL,
  noticeTimer,
  focusTimer;
const W = 864,
  H = Math.round((W * phone.clientHeight) / phone.clientWidth);
function canvas(w = W, h = H) {
  let c = document.createElement('canvas');
  c.width = w;
  c.height = h;
  return c;
}
const image = $('image'),
  decor = $('decor'),
  raw = canvas(),
  small = canvas(26, Math.ceil((H * 26) / W)),
  sample = canvas(106, 124);
for (let c of [image, decor]) {
  c.width = W;
  c.height = H;
}
const g = decor.getContext('2d');
const modalShowing = () => !$('scrim').hidden;
const title = () => (restricted ? '友達だけ' : 'みんな');
const chosen = (i) => (i ? ' chosen' : '');
function notify(msg) {
  clearTimeout(noticeTimer);
  $('notice').textContent = msg;
  $('notice').hidden = false;
  noticeTimer = setTimeout(() => ($('notice').hidden = true), 1800);
}
function hideNotice() {
  clearTimeout(noticeTimer);
  $('notice').hidden = true;
}
function load(src) {
  const next = new Image();
  loaded = false;
  next.onload = () => {
    photo = next;
    loaded = true;
    crop();
    ui();
  };
  next.onerror = () => {
    loaded = !!photo.naturalWidth;
    mode = 'camera';
    ui();
    notify('別の画像を選んでください');
  };
  next.src = src;
}
function cover(c, source, factor = 1) {
  const ctx = c.getContext('2d'),
    r = Math.max(c.width / source.width, c.height / source.height) * factor;
  const w = source.width * r,
    h = source.height * r;
  ctx.fillStyle = '#101113';
  ctx.fillRect(0, 0, c.width, c.height);
  ctx.drawImage(source, (c.width - w) / 2, (c.height - h) / 2, w, h);
}
function crop() {
  if (!loaded) return;
  cover(raw, photo, [1, 1.12, 1.95][zoom]);
  cover(sample, raw);
  processImage();
}
function processImage() {
  filterCanvas(raw, image, s.index, s.amount);
  if (s.tune.some(Boolean)) {
    const ctx = image.getContext('2d'),
      frame = ctx.getImageData(0, 0, W, H),
      a = frame.data;
    const [light, contrast, sat, warmth, fade, grain] = s.tune;
    for (let i = 0; i < a.length; i += 4) {
      const l = a[i] * 0.299 + a[i + 1] * 0.587 + a[i + 2] * 0.114;
      const d = (1 + contrast / 120) * (1 - fade * 0.006);
      const v =
        (l - 128) * d +
        128 +
        light * 0.98 +
        fade * 0.24 +
        grain * 0.4 * (((Math.imul(i + 37, 12344321) ^ (Math.imul(i, 15017009) >>> 17)) & 65535) / 32767 - 1);
      const k = d * (1 + sat / 100);
      a[i] = v + (a[i] - l) * k + warmth * 0.54;
      a[i + 1] = v + (a[i + 1] - l) * k;
      a[i + 2] = v + (a[i + 2] - l) * k - warmth * 0.68;
    }
    ctx.putImageData(frame, 0, 0);
  }
  if (compare) image.getContext('2d').drawImage(raw, 0, 0);
  small.getContext('2d').drawImage(image, 0, 0, small.width, small.height);
  draw();
}
// Local RGB approximations of the photo presets, including the effects for the six special looks.
function filterCanvas(src, dst, index, strength) {
  const ctx = dst.getContext('2d');
  ctx.drawImage(src, 0, 0);
  if (index < 0 || !strength) return;
  const {
    light = 0,
    contrast = 1,
    saturation = 1,
    warmth = 0,
    tint = 0,
    vignette = 0,
    glow = 0,
    lift = 0,
    effect = '',
  } = looks[index];
  const w = src.width,
    h = src.height,
    mix = strength / 100;
  const frame = ctx.getImageData(0, 0, w, h),
    a = frame.data;
  const [sat, con, sep, bias] = {
    chrome: [1.25, 1.1, 0, 0],
    fade: [0.8, 0.86, 0, 15],
    instant: [1, 0.94, 0.35, 10],
    process: [1.15, 1, 0, 3],
    transfer: [1, 1.08, 0.42, 0],
    noir: [0, 1.36, 0, 0],
    tonal: [0, 0.91, 0, 0],
    mono: [0, 1, 0, 0],
    sepia: [1, 1, 1, 0],
    comic: [1.6, 1.5, 0, 0],
  }[effect] || [1, 1, 0, 0];
  const pixels = effect === 'edges' ? a.slice() : null;
  if (effect === 'pixel' || effect === 'blur') {
    const k = effect === 'pixel' ? 21 : 38,
      mini = canvas(k, Math.round((k * h) / w));
    mini.getContext('2d').drawImage(src, 0, 0, mini.width, mini.height);
    ctx.imageSmoothingEnabled = effect === 'blur';
    ctx.globalAlpha = mix;
    ctx.drawImage(mini, 0, 0, w, h);
    ctx.imageSmoothingEnabled = true;
    ctx.globalAlpha = 1;
    return;
  }
  const lum = (light + glow * 0.11) * 255 + bias,
    cs = contrast * con,
    ss = saturation * sat;
  for (let y = 0, i = 0; y < h; y++) {
    const dy = (y / h - 0.5) ** 2;
    for (let x = 0; x < w; x++, i += 4) {
      const R = a[i],
        G = a[i + 1],
        B = a[i + 2],
        l = 0.299 * R + 0.587 * G + 0.114 * B;
      let r = l + (R - l) * ss,
        g = l + (G - l) * ss,
        b = l + (B - l) * ss;
      const value = 128 + lum + lift * 165 - vignette * 235 * ((x / w - 0.5) ** 2 + dy) ** 2;
      r = (r - 128) * cs + value + warmth * 120 + tint * 40;
      g = (g - 128) * cs + value - tint * 100;
      b = (b - 128) * cs + value - warmth * 160 + tint * 25;
      if (sep) {
        const tone = (l - 128) * cs + value;
        r += (tone * 1.22 - r) * sep;
        g += (tone * 1.07 - g) * sep;
        b += (tone * 0.84 - b) * sep;
      }
      if (effect === 'invert') {
        r = 255 - r;
        g = 255 - g;
        b = 255 - b;
      } else if (effect === 'process') {
        r += 0.16 * (G - B);
        b += 0.12 * (R - G);
      } else if (effect === 'comic' || effect === 'poster') {
        r = Math.round(r / 48) * 48;
        g = Math.round(g / 48) * 48;
        b = Math.round(b / 48) * 48;
      } else if (effect === 'edges') {
        r = g = b = x && y ? 4 * (Math.abs(G - pixels[i - 3]) + Math.abs(G - pixels[i + 1 - 4 * w])) : 0;
      }
      a[i] = R + (r - R) * mix;
      a[i + 1] = G + (g - G) * mix;
      a[i + 2] = B + (b - B) * mix;
    }
  }
  ctx.putImageData(frame, 0, 0);
}
function typeStyle(o) {
  g.font =
    (o.font === 0 ? '700 ' : o.font === 2 ? '900 ' : o.font === 3 ? 'italic 500 ' : '500 ') +
    o.size +
    'px ' +
    fonts[o.font];
  g.textBaseline = 'middle';
  g.textAlign = 'center';
  g.lineJoin = 'round';
  const lines = (o.msg || '文字を入力').split('\n'),
    step = o.size * 1.32;
  const max = Math.max(1, ...lines.map((t) => g.measureText(t).width)),
    factor = Math.min(1, (W - 96) / max, (H * 0.53) / (step * lines.length));
  return { w: max * factor + 36, h: step * factor * lines.length + 14, lines, step, factor };
}
function keepInside(o) {
  const a = (o.angle * Math.PI) / 180,
    { w, h } = typeStyle(o);
  const pad = Math.min(W / 2, (Math.abs(Math.cos(a)) * w) / 2 + (Math.abs(Math.sin(a)) * h) / 2 + 6);
  o.x = clamp(o.x, pad, W - pad);
}
function draw() {
  g.clearRect(0, 0, W, H);
  $('mark').hidden = true;
  for (const l of s.lines) {
    g.save();
    g.beginPath();
    g.lineCap = g.lineJoin = 'round';
    g.lineWidth = l.width;
    if (l.kind === 'pixel') {
      for (const [x, y] of l.points) {
        g.moveTo(x + l.width / 2, y);
        g.arc(x, y, l.width / 2, 0, Math.PI * 2);
      }
      g.clip();
      g.imageSmoothingEnabled = false;
      g.drawImage(small, 0, 0, W, H);
    } else {
      g.strokeStyle = l.color;
      if (l.kind === 'marker') g.globalAlpha = 0.55;
      if (l.kind === 'neon') {
        g.shadowColor = l.color;
        g.shadowBlur = 24;
        g.strokeStyle = 'white';
      }
      for (const [x, y] of l.points) g.lineTo(x, y);
      g.stroke();
      if (l.kind === 'neon') g.stroke();
    }
    g.restore();
  }
  s.layers.forEach((o, i) => {
    keepInside(o);
    g.save();
    g.translate(o.x, o.y);
    g.rotate((o.angle * Math.PI) / 180);
    const { w, h, lines, step, factor } = typeStyle(o),
      dark = o.color === 1;
    if (o.bg === 1 || o.bg === 3) {
      g.fillStyle = o.bg === 3 ? '#cbffdc' : dark ? '#fffffff5' : '#0e1011d9';
      g.beginPath();
      g.roundRect(-w / 2, -h / 2, w, h, o.bg === 3 ? h / 2 : 13);
      g.fill();
    }
    g.scale(factor, factor);
    g.fillStyle = colors[o.color];
    if (!o.bg) {
      g.shadowColor = '#0007';
      g.shadowBlur = 9;
      g.shadowOffsetY = 2;
    }
    if (!o.msg) g.globalAlpha = 0.65;
    lines.forEach((line, j) => {
      const y = (j - (lines.length - 1) / 2) * step;
      if (o.bg === 2) {
        g.strokeStyle = dark ? 'white' : '#16161a';
        g.lineWidth = o.size * 0.105;
        g.strokeText(line, 0, y);
      }
      g.fillText(line, 0, y);
    });
    g.restore();
    if (sel === i && !preview) {
      $('mark').hidden = false;
      Object.assign($('mark').style, {
        left: (100 * o.x) / W + '%',
        top: (100 * o.y) / H + '%',
        width: (100 * (w + 16)) / W + '%',
        height: (100 * (h + 16)) / H + '%',
        transform: 'translate(-50%,-50%) rotate(' + o.angle + 'deg)',
      });
    }
  });
}
function snapshot(feed = false) {
  const h = feed ? Math.min(H, W * 1.25) : H,
    c = canvas(W, h),
    ctx = c.getContext('2d');
  for (const l of [image, decor]) ctx.drawImage(l, 0, (h - H) / 2);
  return c;
}
function remember(prev) {
  if (JSON.stringify(prev) === JSON.stringify(s)) return;
  past.push(prev);
  if (past.length > 35) past.shift();
  future = [];
}
function undo(from, to) {
  if (from.length) {
    to.push(s);
    s = from.pop();
    processImage();
    ui();
  }
}
function add(msg = '', props = {}) {
  s.layers.push({ msg, x: W * 0.5, y: H * 0.42, font: 1, color: 0, bg: 0, size: 84, angle: 0, ...props });
  sel = s.layers.length - 1;
}
function edit(k, i = -1) {
  old = clone(s);
  mode = k;
  sel = i;
  preview = false;
  hideNotice();
  if (mode === 'text' && sel < 0) add();
  if (mode === 'poll' && !s.poll.length) s.poll = ['', ''];
  if (mode === 'filter') {
    manual = false;
    group = Math.max(0, groups.indexOf(looks[s.index]?.group));
  }
  ui();
  if (mode === 'text' && i < 0) $('words').focus();
}
function closeTool(ok) {
  if (ok && mode === 'text' && sel >= 0 && !s.layers[sel].msg.trim()) return notify('文字を入力してください');
  if (ok && mode === 'poll' && s.poll.length) {
    s.poll = s.poll.map((t) => t.trim());
    if (!s.poll.every(Boolean) || s.poll[0] === s.poll[1]) return notify('異なる選択肢を2つ入力してください');
  }
  hideNotice();
  if (ok) remember(old);
  else s = old;
  mode = 'edit';
  sel = -1;
  preview = false;
  processImage();
  ui();
}
function reset() {
  hideNotice();
  closeSheet();
  s = blank();
  past = [];
  future = [];
  mode = 'camera';
  sel = -1;
  preview = false;
  zoom = 1;
  crop();
  ui();
}
function example() {
  if (mode !== 'camera') return notify('撮影画面に戻ってから試せます');
  closeSheet();
  zoom = 1;
  selfie = false;
  mode = 'edit';
  s = blank();
  past = [blank()];
  future = [];
  add('帰り道', { size: 95, y: H * 0.351 });
  add('D E C   1 5', { size: 25, font: 0, y: H * 0.407 });
  add('✧', { size: 63, x: W * 0.713, y: H * 0.306, angle: 11, font: 0 });
  sel = -1;
  load(samples[0]);
  ui();
}
function range(id, label, value, min, max, unit = '') {
  return row(
    '<label for="' +
      id +
      '">' +
      label +
      '</label><input type="range" id="' +
      id +
      '" min="' +
      min +
      '" max="' +
      max +
      '" value="' +
      value +
      '"><span class="muted" id="' +
      id +
      'Out">' +
      value +
      unit +
      '</span>',
  );
}
function palette(index) {
  return strip(
    colors
      .map((v, i) =>
        b('color:' + i, colorsJP[i], index === i ? 'sel' : '', '<i style="background:' + v + '"></i>'),
      )
      .join(''),
    'swatches',
  );
}
function chips(labels, op, index) {
  return strip(labels.map((v, i) => b(op + ':' + i, v, 'chip' + chosen(i === index))).join(''), op);
}
function lookTiles() {
  let out = '';
  for (let i = -1; i < looks.length; i++)
    if (i === -1 || looks[i].group === groups[group]) {
      const name = looks[i]?.name || 'なし';
      out += b(
        'look:' + i,
        name,
        'tile' + (s.index === i ? ' sel' : ''),
        '<canvas data-look="' + i + '"></canvas>' + name,
      );
    }
  return strip(out, 'tiles');
}
const stickers = [
  '帰り道',
  'OFF DUTY',
  '✧',
  'きょうの空',
  'ひとやすみ',
  '♡',
  '寄り道',
  '月 / 日',
  '☼',
  'また明日',
  '散歩中',
  '☾',
];
function badge(i) {
  const date = new Intl.DateTimeFormat('ja-JP', {
    timeZone: 'Asia/Tokyo',
    month: '2-digit',
    day: '2-digit',
  }).format(new Date());
  if (sel >= 0) s.layers.splice(sel, 1);
  add(i === 7 ? date : stickers[i], {
    size: [69, 42, 110][i % 3],
    font: [1, 0, 0][i % 3],
    bg: [0, 3, 0][i % 3],
    color: i % 3 === 1 ? 1 : 0,
    angle: i % 3 === 1 ? -7 : 0,
  });
  ui();
}
function ui() {
  const scroll = {};
  for (const el of footer.querySelectorAll('.strip')) scroll[el.className] = el.scrollLeft;
  const cam = mode === 'camera',
    editMode = mode === 'edit';
  phone.className = cam ? 'camera' : editMode ? 'edit' : 'tool';
  $('guides').hidden = !preview;
  const aud = b('aud', title(), 'aud glass', icon(restricted ? 'people' : 'eye') + title() + icon('down'));
  if (cam) {
    header.innerHTML =
      ib('help', '閉じる', 'cross') +
      '<div class="duo">' +
      ib('flash', light ? 'フラッシュ オン' : 'フラッシュ オフ', light ? 'flash' : 'off', '') +
      b(
        'timer',
        'タイマー ' + timer + '秒',
        '',
        icon('timer') + (timer ? '<small>' + timer + '</small>' : ''),
      ) +
      '</div>' +
      aud;
    footer.innerHTML =
      '<div class="lens">' +
      ['0.5', '1', '2']
        .map((n, i) => b('zoom:' + i, n + '倍', chosen(zoom === i), n + (zoom === i ? '×' : '')))
        .join('') +
      '</div>' +
      '<div class="bar">' +
      b('library', '写真を選ぶ', 'thumb', '<img src="' + samples[2] + '" alt="">') +
      b('shoot', '撮影', 'shot', '') +
      ib('flip', 'カメラを切り替え', 'flip', 'flip') +
      '</div>' +
      '<div class="record">今日の記録</div>';
  } else if (editMode) {
    header.innerHTML =
      ib('back', '撮り直す', 'back') +
      '<div class="duo">' +
      ib('undo', '元に戻す', 'undo', '', !past.length) +
      ib('redo', 'やり直す', 'redo', '', !future.length) +
      '</div>' +
      aud;
    const tools = Object.entries(names)
      .map(([k, v]) =>
        b(
          k,
          v,
          (k === 'poll' && s.poll.length) || (k === 'filter' && (s.index >= 0 || s.tune.some(Boolean)))
            ? 'active'
            : '',
          icon(k) + v,
        ),
      )
      .join('');
    const label = total ? '追加する' : '投稿する';
    footer.innerHTML =
      b(
        'preview',
        preview ? '全体に戻す' : 'ホームでの見え方',
        'preview glass',
        icon('frame') + (preview ? '全体に戻す' : 'ホーム表示'),
      ) +
      '<div class="tools">' +
      tools +
      '</div><div class="actions"><div><b class="live">今日の記録</b><small>今日の23:59まで</small></div>' +
      b('confirm', label, 'cta', label + icon('next')) +
      '</div>';
  } else {
    header.innerHTML =
      ib('cancel', 'キャンセル', 'cross') +
      '<b>' +
      (mode === 'filter' ? (manual ? '調整' : looks[s.index]?.name || 'フィルター') : names[mode]) +
      '</b>' +
      b('done', '完了', 'done');
    const o = s.layers[sel];
    if (mode === 'text') {
      footer.innerHTML =
        row(
          '<textarea id="words" aria-label="文字を入力" rows="1" maxlength="80" placeholder="文字を入力"></textarea>' +
            b('bg', '文字の装飾', 'chip', ['標準', '背景', '縁取り', 'ラベル'][o.bg]) +
            ib('remove', '文字を削除', 'trash', ''),
        ) +
        chips(fontNames, 'font', o.font) +
        palette(o.color) +
        '<div class="row"><label for="size">サイズ</label><input id="size" type="range" min="20" max="175" value="' +
        o.size +
        '"><label for="angle">傾き</label><input id="angle" type="range" min="-180" max="180" value="' +
        o.angle +
        '"></div>';
      $('words').value = o.msg;
      Array.from(document.querySelectorAll('.font button')).forEach((el, i) => {
        el.style.fontFamily = fonts[i];
        if (i === 3) el.style.fontStyle = 'italic';
      });
    } else if (mode === 'filter') {
      const tabs =
        '<div class="switch">' +
        ['フィルター', '調整'].map((v, i) => b('manual:' + i, v, manual === !!i ? 'selected' : '')).join('') +
        '</div>';
      footer.innerHTML =
        tabs +
        (manual
          ? range('tuning', sliders[control], s.tune[control], control < 4 ? -100 : 0, 100) +
            chips(sliders, 'control', control) +
            b('clearTune', '調整をリセット', 'chip')
          : range('strength', '強さ', s.amount, 0, 100, '%') + chips(groups, 'group', group) + lookTiles()) +
        hint('写真を長押しして元の色と比較');
      if (!manual) $('strength').disabled = s.index < 0;
      footer.querySelectorAll('[data-look]').forEach((c) => {
        c.width = sample.width;
        c.height = sample.height;
        filterCanvas(sample, c, +c.dataset.look, 100);
      });
    } else if (mode === 'stamp') {
      footer.innerHTML =
        '<div class="badges">' +
        stickers.map((v, i) => b('badge:' + i, v)).join('') +
        '</div>' +
        hint('置いたスタンプは、タップでもう一度編集できます');
    } else if (mode === 'pen' || mode === 'mask') {
      const isPen = mode === 'pen';
      footer.innerHTML =
        row(
          '<div>' +
            (isPen ? ['ペン', 'マーカー', 'ネオン'] : ['モザイク', '塗りつぶし'])
              .map((t, i) => b('brush:' + i, t, 'chip' + chosen(i === (isPen ? penKind : +solid))))
              .join(' ') +
            '</div>' +
            ib('erase', '一筆戻す', 'undo', '', s.lines.length <= old.lines.length),
        ) +
        (isPen ? palette(color) : hint('隠したい部分を指でなぞってください')) +
        range('width', '太さ', isPen ? pen : mask, isPen ? 4 : 45, isPen ? 75 : 260);
    } else if (mode === 'poll') {
      footer.innerHTML =
        hint('この写真に二択の投票を付ける') +
        [0, 1]
          .map((i) =>
            row(
              '<label for="pick' +
                i +
                '">' +
                (i ? 'B' : 'A') +
                '</label><input type="text" maxlength="18" placeholder="選択肢を入力" id="pick' +
                i +
                '">',
            ),
          )
          .join('') +
        b('unpoll', '投票を外す', 'chip');
      s.poll.forEach((t, i) => ($('pick' + i).value = t));
    }
  }
  for (const el of footer.querySelectorAll('.strip')) {
    el.scrollLeft = scroll[el.className] || 0;
    const a = el.querySelector('.chosen,.sel');
    if (a) {
      const p = a.getBoundingClientRect(),
        v = el.getBoundingClientRect();
      if (p.left < v.left + 5 || p.right > v.right - 5)
        el.scrollLeft += p.left - v.left - v.width / 2 + p.width / 2;
    }
  }
  fitScene();
  draw();
}
function fitScene() {
  const scene = $('scene');
  scene.style.cssText = '';
  if (mode === 'mask' || mode === 'pen') {
    const h = Math.min(phone.clientHeight, footer.offsetTop - header.offsetTop - header.offsetHeight - 22);
    scene.style.cssText =
      'height:' +
      h +
      'px;width:' +
      Math.min(phone.clientWidth, (h * W) / H) +
      'px;top:' +
      (header.offsetTop + header.offsetHeight + 10) +
      'px;left:50%;transform:translateX(-50%);border-radius:12px';
  }
}
window.addEventListener('resize', fitScene);
function closeSheet() {
  $('scrim').hidden = true;
  header.inert = false;
  footer.inert = false;
  sheet.innerHTML = '';
}
function modal(title, body, actions, closeLabel = '閉じる') {
  hideNotice();
  sheet.innerHTML = '<h2 id="heading">' + title + '</h2>' + body + actions + b('close', closeLabel);
  $('scrim').hidden = false;
  header.inert = true;
  footer.inert = true;
  sheet.focus({ preventScroll: true });
}
function help() {
  if (mode !== 'camera') {
    modal(
      '写真を編集',
      '<p>文字やスタンプをタップすると書き換えられます。ドラッグで移動、2本指で拡大縮小や回転もできます。ホーム表示で切り取られる範囲を確認できます。</p><p>「投稿する」または「追加する」から写真だけを保存できます。デモのため実際には送信されません。</p>',
      '',
    );
    return;
  }
  modal(
    'カメラの操作デモ',
    '<p>中央のシャッターで編集へ。左下から別の写真を選べます。撮影と投稿はデモで、写真は送信されません。</p><p>文字はタップで再編集。指で動かしたり、2本指で大きさや角度を変えたりできます。</p>',
    b('demo', '編集例を見る', 'cta') + b('library', '写真を選ぶ'),
    '撮影に戻る',
  );
}
function audience() {
  modal(
    'この写真を見せる人',
    '<p>「みんな」は友達と、今日すれ違った人。投稿のあとにすれ違った人にも、今日の23:59まで見えます。</p>',
    ['みんな', '友達だけ']
      .map((v, i) => b('scope:' + i, v, i === +restricted ? 'cta' : '', v + (i === +restricted ? '　✓' : '')))
      .join(''),
  );
}
function library() {
  modal(
    '写真を選ぶ',
    '<p>サンプル写真か、端末にある写真で編集を試せます。</p><div class="samples">' +
      samples
        .map((src, i) =>
          b(
            'sample:' + i,
            ['夕暮れ', '人物', 'カフェ', '猫', '雨', '木漏れ日'][i],
            '',
            '<img src="' + src + '" alt="">',
          ),
        )
        .join('') +
      '</div>',
    b('file', '端末から選ぶ', 'cta'),
  );
}
function back() {
  if (modalShowing()) closeSheet();
  else if (mode === 'camera') help();
  else if (mode === 'edit') {
    if (preview) {
      preview = false;
      ui();
      return;
    }
    modal(
      '撮り直しますか？',
      '<p>この写真の編集内容は消えます。</p>',
      b('retake', '撮り直す', 'cta'),
      '編集に戻る',
    );
  } else closeTool(false);
}
function review() {
  modal(
    total ? '今日の記録に追加' : '今日の記録を投稿',
    '<div class="receipt"><div><b>' +
      (restricted ? '友達だけ' : '今日すれ違った人と友達') +
      '</b><p>今日の23:59まで（日本時間）</p><div class="poll"></div></div></div><p>名前や住所の写り込みも確認してください。このデモでは投稿されません。</p>',
    b('finish', 'デモを完了', 'cta') +
      b('aud', '公開範囲を変更') +
      b('save', '編集した写真を保存', '', icon('save') + '編集した写真を保存'),
    '編集に戻る',
  );
  sheet.querySelector('.receipt').prepend(snapshot());
  sheet.querySelector('.poll').textContent = s.poll.length ? '投票　' + s.poll.join(' ／ ') : '';
}
async function shoot() {
  if (!loaded || locked) return;
  locked = true;
  hideNotice();
  $('focus').hidden = true;
  for (let n = timer; n > 0; n--) {
    $('count').hidden = false;
    $('count').textContent = n;
    await new Promise((resolve) => setTimeout(resolve, 1000));
  }
  $('count').hidden = true;
  if (!matchMedia('(prefers-reduced-motion: reduce)').matches) {
    $('blink').hidden = false;
    $('blink').animate([{ opacity: light ? 1 : 0.32 }, { opacity: 0 }], {
      duration: light ? 300 : 145,
      fill: 'forwards',
    }).onfinish = () => ($('blink').hidden = true);
  }
  mode = 'edit';
  locked = false;
  ui();
  if (selfie) notify('公開範囲は右上から選べます');
}
function savePhoto() {
  const a = document.createElement('a');
  a.download = 'walkshake-photo.jpg';
  a.href = snapshot().toDataURL('image/jpeg', 0.94);
  a.click();
}
let wasReview = false;
const ops = {
  help,
  back,
  library,
  shoot,
  demo: example,
  close: closeSheet,
  save: savePhoto,
  confirm: review,
  retake: reset,
  aud() {
    wasReview = !!sheet.querySelector('.receipt');
    audience();
  },
  scope(i) {
    restricted = !!i;
    closeSheet();
    ui();
    if (wasReview) review();
  },
  finish() {
    total++;
    reset();
    notify('デモ完了 · 写真は送信されていません');
  },
  flip() {
    selfie = !selfie;
    zoom = 1;
    load(samples[+selfie]);
  },
  flash() {
    light = !light;
    ui();
    notify('フラッシュ ' + (light ? 'オン' : 'オフ') + '（デモ）');
  },
  timer() {
    timer = timer === 0 ? 3 : timer === 3 ? 10 : 0;
    ui();
    notify(timer ? timer + '秒後に撮影' : 'タイマー オフ');
  },
  zoom(i) {
    zoom = i;
    crop();
    ui();
  },
  sample(i) {
    closeSheet();
    selfie = i === 1;
    zoom = 0;
    mode = 'edit';
    load(samples[i]);
  },
  file() {
    $('picker').click();
  },
  preview() {
    preview = !preview;
    ui();
  },
  undo() {
    undo(past, future);
  },
  redo() {
    undo(future, past);
  },
  done() {
    closeTool(true);
  },
  cancel() {
    closeTool(false);
  },
  manual(i) {
    manual = !!i;
    ui();
  },
  control(i) {
    control = i;
    ui();
  },
  clearTune() {
    s.tune.fill(0);
    processImage();
    ui();
  },
  group(i) {
    group = i;
    ui();
    footer.querySelector('.tiles').scrollLeft = 0;
  },
  look(i) {
    s.index = i;
    processImage();
    ui();
  },
  bg() {
    let o = s.layers[sel];
    o.bg = (o.bg + 1) % 3;
    ui();
  },
  remove() {
    s.layers.splice(sel, 1);
    sel = -1;
    closeTool(true);
  },
  font(i) {
    s.layers[sel].font = i;
    ui();
  },
  color(i) {
    if (mode === 'text') {
      const o = s.layers[sel];
      o.color = i;
      if (o.bg === 3 && i !== 1) o.bg = 1;
    } else color = i;
    ui();
  },
  brush(i) {
    if (mode === 'pen') penKind = i;
    else solid = !!i;
    ui();
  },
  erase() {
    if (s.lines.length > old.lines.length) s.lines.pop();
    ui();
  },
  unpoll() {
    s.poll = [];
    closeTool(true);
  },
  badge,
};
document.addEventListener('click', (ev) => {
  const el = ev.target.closest('[data-op]');
  if (locked || !loaded) return;
  if (ev.target === $('scrim')) return closeSheet();
  if (!el) return;
  const [op, n] = el.dataset.op.split(':');
  if (op in names) return edit(op);
  ops[op](+n);
});
let raf;
footer.addEventListener('input', (ev) => {
  const { id, value } = ev.target;
  if (id === 'words') {
    s.layers[sel].msg = value;
    draw();
  }
  if (id === 'pick0' || id === 'pick1') s.poll[+id[4]] = value;
  if (id === 'width') {
    if (mode === 'pen') pen = +value;
    else mask = +value;
    $('widthOut').textContent = value;
  }
  if (id === 'size' || id === 'angle') {
    s.layers[sel][id] = +value;
    draw();
  }
  if (id === 'tuning') {
    s.tune[control] = +value;
    $('tuningOut').textContent = value;
    cancelAnimationFrame(raf);
    raf = requestAnimationFrame(processImage);
  }
  if (id === 'strength') {
    s.amount = +value;
    $('strengthOut').textContent = value + '%';
    cancelAnimationFrame(raf);
    raf = requestAnimationFrame(processImage);
  }
});
$('picker').onchange = (ev) => {
  const f = ev.target.files[0];
  if (!f) return;
  closeSheet();
  if (fileURL) URL.revokeObjectURL(fileURL);
  fileURL = URL.createObjectURL(f);
  selfie = false;
  zoom = 0;
  mode = 'edit';
  load(fileURL);
  ev.target.value = '';
};
document.addEventListener('keydown', (ev) => {
  if (ev.key === 'Escape' && !locked) back();
});
const points = new Map();
let drag,
  gesture,
  compare = false;
function pos(ev) {
  const r = decor.getBoundingClientRect();
  return [((ev.clientX - r.left) * W) / r.width, ((ev.clientY - r.top) * H) / r.height];
}
function hit(x, y) {
  for (let i = s.layers.length - 1; i >= 0; i--) {
    const o = s.layers[i],
      a = (-o.angle * Math.PI) / 180,
      { w, h } = typeStyle(o);
    const dx = x - o.x,
      dy = y - o.y;
    if (
      Math.abs(dx * Math.cos(a) - dy * Math.sin(a)) <= w / 2 + 25 &&
      Math.abs(dx * Math.sin(a) + dy * Math.cos(a)) <= h / 2 + 19
    )
      return i;
  }
  return -1;
}
function pinch() {
  const [[x, y], [a, b]] = Array.from(points.values());
  return {
    d: Math.hypot(a - x, b - y),
    r: (Math.atan2(b - y, a - x) * 180) / Math.PI,
    x: (x + a) / 2,
    y: (y + b) / 2,
  };
}
function stroke(x, y) {
  const l = s.lines[s.lines.length - 1],
    [a, b] = l.points.at(-1),
    n = l.kind === 'pixel' ? Math.ceil(Math.hypot(x - a, y - b) / (l.width / 5)) : 1;
  for (let i = 1; i <= n; i++) l.points.push([a + ((x - a) * i) / n, b + ((y - b) * i) / n]);
  draw();
}
decor.onpointerdown = (ev) => {
  if (locked || !loaded || modalShowing() || points.size >= 2) return;
  const [x, y] = pos(ev);
  decor.setPointerCapture(ev.pointerId);
  points.set(ev.pointerId, [x, y]);
  if (points.size === 2) {
    if (sel >= 0 && drag?.item) gesture = { ...pinch(), o: clone(s.layers[sel]) };
    return;
  }
  drag = { x, y, id: ev.pointerId };
  if (x < W * 0.05 && (mode === 'camera' || (mode === 'edit' && hit(x, y) < 0))) {
    drag.edge = true;
    return;
  }
  if (mode === 'filter') {
    compare = true;
    image.getContext('2d').drawImage(raw, 0, 0);
    return;
  }
  if (mode === 'pen' || mode === 'mask') {
    let kind = mode === 'mask' ? (solid ? 'cover' : 'pixel') : ['ink', 'marker', 'neon'][penKind];
    s.lines.push({
      kind,
      width: mode === 'mask' ? mask : pen,
      color: mode === 'mask' ? '#131418' : colors[color],
      points: [
        [x, y],
        [x + 0.1, y],
      ],
    });
    draw();
    return;
  }
  if (mode === 'edit' || mode === 'text' || mode === 'stamp') {
    const i = hit(x, y);
    if (i < 0 || (mode !== 'edit' && i !== sel)) return;
    sel = i;
    drag.item = clone(s.layers[i]);
    drag.start = clone(s);
    draw();
  }
};
decor.onpointermove = (ev) => {
  if (!points.has(ev.pointerId) || !drag) return;
  const [x, y] = pos(ev);
  points.set(ev.pointerId, [x, y]);
  const o = s.layers[sel];
  if (gesture && o && points.size === 2) {
    const z = pinch(),
      a = gesture.o;
    o.size = clamp(Math.round((a.size * z.d) / Math.max(1, gesture.d)), 20, 175);
    o.angle = Math.round(((a.angle + z.r - gesture.r + 540) % 360) - 180);
    o.x = clamp(a.x + z.x - gesture.x, 35, W - 35);
    o.y = clamp(a.y + z.y - gesture.y, 65, H - 65);
    drag.moved = true;
    if (mode === 'text') {
      $('size').value = o.size;
      $('angle').value = o.angle;
    }
    draw();
    return;
  }
  if (ev.pointerId !== drag.id) return;
  if (mode === 'pen' || mode === 'mask') {
    stroke(x, y);
    return;
  }
  if (!drag.item || !o || Math.hypot(x - drag.x, y - drag.y) < 6) return;
  drag.moved = true;
  o.x = clamp(drag.item.x + x - drag.x, 35, W - 35);
  o.y = clamp(drag.item.y + y - drag.y, 65, H - 65);
  if (Math.abs(o.x - W / 2) < 9) o.x = W / 2;
  o.y = clamp(
    o.y,
    ((header.offsetTop + header.offsetHeight + 14) * H) / phone.clientHeight,
    ((footer.offsetTop - 10) * H) / phone.clientHeight,
  );
  draw();
};
function endPointer(ev) {
  if (!points.has(ev.pointerId)) return;
  points.delete(ev.pointerId);
  if (gesture && points.size === 1) {
    gesture = null;
    const [id, [x, y]] = [...points][0];
    Object.assign(drag, { id, x, y, item: clone(s.layers[sel]) });
    return;
  }
  if (points.size || !drag) return;
  const d = drag,
    [x, y] = pos(ev);
  gesture = drag = null;
  if (compare) {
    compare = false;
    processImage();
    return;
  }
  if (d.edge && x - d.x > W * 0.22 && Math.abs(y - d.y) < (x - d.x) * 0.7 && ev.type !== 'pointercancel') {
    back();
    return;
  }
  if (mode === 'camera') {
    const el = $('focus');
    el.style.left = (100 * x) / W + '%';
    el.style.top = (100 * y) / H + '%';
    el.hidden = false;
    clearTimeout(focusTimer);
    focusTimer = setTimeout(() => (el.hidden = true), 900);
  } else if (mode === 'edit' && d.item) {
    if (d.moved || ev.type === 'pointercancel') {
      remember(d.start);
      sel = -1;
      ui();
    } else edit('text', sel);
  } else if (mode === 'pen' || mode === 'mask') ui();
}
decor.onpointerup = decor.onpointercancel = endPointer;
if (window.visualViewport) {
  const adjust = () => {
    if (phone.clientWidth > 540 || !matchMedia('(max-width:800px)').matches) return;
    const v = window.visualViewport;
    if (v.height < phone.clientHeight - 80) {
      footer.style.bottom = phone.clientHeight - v.height - v.offsetTop + 'px';
      footer.style.maxHeight = Math.max(105, v.height - 85) + 'px';
    } else {
      footer.style.bottom = footer.style.maxHeight = '';
    }
  };
  window.visualViewport.addEventListener('resize', adjust);
}
load(samples[0]);
