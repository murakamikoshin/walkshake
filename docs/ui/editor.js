// Browser approximation for the demo. The app renders with Core Image on the device.
const families = [...new Set(looks.map((item) => item.group))];
const defaults = () => ({ index: -1, amount: 100 });
const baseStyles = {
  chrome: 'saturate(1.25) contrast(1.1)',
  fade: 'saturate(.8) contrast(.86) brightness(1.1)',
  instant: 'sepia(.35) contrast(.94) brightness(1.06)',
  process: 'hue-rotate(-15deg) saturate(1.15)',
  transfer: 'sepia(.42) contrast(1.08)',
  noir: 'grayscale(1) contrast(1.36)',
  tonal: 'grayscale(1) contrast(.91)',
  mono: 'grayscale(1)',
  sepia: 'sepia(1)',
  blur: 'blur(7px)',
  invert: 'invert(1)',
  comic: 'contrast(1.5) saturate(1.6) url(#poster)',
  poster: 'url(#poster)',
  edges: 'url(#edges)',
  pixel: 'url(#mosaic)',
};
document.body.insertAdjacentHTML(
  'beforeend',
  `<svg width="0" height="0" style="position:absolute" aria-hidden="true">
<defs id="colorFilters">
<filter id="poster"><feComponentTransfer>${['R', 'G', 'B'].map((c) => `<feFunc${c} type="discrete" tableValues="0 .16 .4 .7 1"/>`).join('')}</feComponentTransfer></filter>
<filter id="edges"><feConvolveMatrix order="3" kernelMatrix="-1 -1 -1 -1 8 -1 -1 -1 -1" preserveAlpha="true"/></filter>
<filter id="mosaic" x="0" y="0" width="100%" height="100%" primitiveUnits="objectBoundingBox">
<feFlood x="0" y="0" width=".012" height=".012" flood-color="white" result="dot"/>
<feComposite in="dot" in2="dot" operator="in" x="0" y="0" width=".06" height=".06"/>
<feTile result="grid"/>
<feComposite in="SourceGraphic" in2="grid" operator="in"/>
<feMorphology operator="dilate" radius=".032"/></filter>
</defs></svg>`,
);
function lookFilter(index) {
  const {
    light = 0,
    saturation = 1,
    contrast = 1,
    warmth: w = 0,
    tint: t = 0,
    lift: l = 0,
    glow = 0,
    effect,
  } = looks[index];
  const key = 'recipe' + index;
  if (!document.getElementById(key)) {
    const offset = l + light + glow * 0.1;
    const matrix = [
      1 - l + w * 0.62 + t * 0.28,
      0,
      0,
      0,
      offset + w * 0.19,
      0,
      1 - l - t * 0.55,
      0,
      0,
      offset - t * 0.16,
      0,
      0,
      1 - l - w * 0.72 + t * 0.24,
      0,
      offset - w * 0.19,
      0,
      0,
      0,
      1,
      0,
    ];
    document
      .getElementById('colorFilters')
      .insertAdjacentHTML(
        'beforeend',
        `<filter id="${key}" color-interpolation-filters="sRGB"><feColorMatrix values="${matrix.join(' ')}"/></filter>`,
      );
  }
  return `${baseStyles[effect] || ''} saturate(${saturation}) contrast(${contrast}) url(#${key})`;
}
function painted(src, edit) {
  if (!edit || edit.index < 0) return photo(src);
  const { index, amount } = edit;
  const shade = looks[index].vignette || 0;
  return (
    photo(src) +
    `<span class="paint" style="opacity:${amount / 100}"><img alt="" style="filter:${lookFilter(index)}" src="${imageURL(src)}"><i style="opacity:${shade * 0.46}"></i></span>`
  );
}
function editor() {
  const { index, amount } = state.draft;
  const preview = (item, i) =>
    btn(
      'choose:' + i,
      '<span>' + painted(state.picture, { index: i, amount: 100 }) + '</span>' + (item?.name || 'なし'),
      i === index ? 'picked' : '',
    );
  return `<section class="editor">
  <header class="row">${ib('back', 'close', '加工をキャンセル')}<b>${looks[index]?.name || 'フィルター'}</b>${btn('applyLook', '完了', 'hit')}</header>
  <button class="compare" aria-label="長押しで原画と比較">${painted(state.picture, state.draft)}<small></small></button>
  <label class="intensity">強さ<input id="strength" type="range" min="0" max="100" value="${amount}" ${index < 0 ? 'disabled' : ''}><output>${index < 0 ? '—' : amount + '%'}</output></label>
  <div class="families">${families.map((group, i) => btn('group:' + i, group, state.group === group ? 'picked' : '')).join('')}</div>
  <div class="tiles">${preview(null, -1) + looks.map((item, i) => (item.group === state.group ? preview(item, i) : '')).join('')}</div></section>`;
}
function openEditor() {
  state.draft = { ...state.edit };
  state.group = looks[state.edit.index]?.group || families[0];
}
function applyLook() {
  state.edit = state.draft.amount ? { ...state.draft } : defaults();
  back();
}
document.addEventListener('input', (e) => {
  if (e.target.id !== 'strength') return;
  state.draft.amount = Number(e.target.value);
  document.querySelector('.compare .paint').style.opacity = state.draft.amount / 100;
  document.querySelector('.intensity output').value = state.draft.amount + '%';
});
