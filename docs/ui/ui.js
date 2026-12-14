'use strict';
// 画面をまたぐサンプル状態。ネットワーク・端末権限・永続化を使わない。
const $ = (id) => document.getElementById(id);
const escapeText = (value) =>
  String(value).replace(
    /[&<>"']/g,
    (ch) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[ch],
  );
const groups = [
  [
    '今日のすれ違い',
    [
      [
        'home',
        'ホーム',
        '1人1枠。写真を横にスワイプして、すれ違う前と後の記録を見られます。日本時間の0時に切り替わります。',
        'record,camera,me,empty',
      ],
      [
        'reveal',
        'すれ違いのまとめ',
        '新しくすれ違った人だけを一度に表示。音は鳴らさず、タップで数え終わります。',
        'home,share',
      ],
      [
        'record',
        '今日の記録',
        '1日に何枚でも追加できます。横にスワイプするか、下の写真を押すと切り替わります。',
        'home,poll,comment',
      ],
      [
        'near',
        '近くの人と',
        '同じ画面を開いた相手が見つかる演出。自動で友達にはなりません。',
        'home,nearDenied',
      ],
      [
        'notice',
        'お知らせ',
        '申請と、お互いのいいねを分けて表示。申請は相手を確認してから承認します。',
        'friends,settings',
      ],
      [
        'tomorrow',
        '翌朝のホーム',
        '日付が変わると、前日の写真はホームから消えます。自分の記録は「自分」に残ります。',
        'home,empty,friendPost',
      ],
      [
        'friendPost',
        '友達の投稿',
        '友達の今日の記録は、すれ違わなくても届きます。コメントは本人にだけ届きます。',
        'comment,menu',
      ],
    ],
  ],
  [
    '撮影と投稿',
    [
      [
        'camera',
        '今日の記録',
        '画面いっぱいに写真を表示し、操作は写真に重ねます。左下のサムネイルでサンプルを切り替えられます。',
        'review,addPhoto,denied',
      ],
      [
        'review',
        '撮影後の確認',
        '「フィルター」から60種類の加工と強さを選べます。今日の記録は確定前に一度確認します。',
        'looks,confirm,face,textWarn',
      ],
      [
        'confirm',
        '投稿の確定',
        '写真ごとに公開範囲を確かめます。日本時間の今日の24時まで見られます。',
        'posted,failed',
      ],
      [
        'posted',
        '投稿済み',
        '「撮る」から次の写真を追加できます。自分の記録は日ごとにまとまります。',
        'addPhoto,me',
      ],
      [
        'addPhoto',
        '写真を追加',
        '2枚目以降は同じ日の記録に追加。写真ごとに公開範囲と投票を設定できます。',
        'poll,record',
      ],
      ['poll', '投票の編集', '短い選択肢を2つ設定。投票後は割合が表示されます。', 'record,addPhoto'],
      [
        'face',
        '人物の写り込み',
        '人物検出時の例。公開先は友達だけで開始し、すれ違った人には見せません。',
        'review,textWarn',
      ],
      [
        'textWarn',
        '文字の写り込み',
        '名札や住所が写っていないか確認。撮り直しは一操作です。',
        'camera,review',
      ],
    ],
  ],
  [
    '自分と友達',
    [
      [
        'me',
        '自分',
        '日付ごとに写真をまとめています。記録を開いて写真ごとの反応を確認できます。',
        'activity,edit,places,share',
      ],
      [
        'edit',
        'プロフィール編集',
        '名前・ID・都道府県・写真を変更。ID変更には30日間の制限があります。',
        'me,friends',
      ],
      [
        'activity',
        '投稿への反応',
        'いいねは合計を表示。名前が出るのはお互いにいいねした人です。',
        'me,notice',
      ],
      [
        'places',
        '都道府県の図鑑',
        'すれ違った相手が登録した都道府県の集計。実際の位置や訪問履歴は表示しません。',
        'me,share',
      ],
      [
        'share',
        'シェアカード',
        'ほかの人の名前や写真を出さず、自分の写真と人数だけで構成。共有前に非公開情報を確認します。',
        'reveal,me',
      ],
      [
        'friends',
        '友達',
        '申請を確認してつながる。招待とID検索は、すれ違った相手の投稿メニューと分離しています。',
        'qr,scan,search',
      ],
      [
        'search',
        'IDで探す',
        '検索を許可したアカウントだけが対象。デモ用IDは ren と natsu です。',
        'friends,qr',
      ],
      ['qr', '自分のQR', 'この見本はデモ専用で招待先にはつながりません。', 'scan,friends'],
      ['scan', 'QRを読む', 'サンプルを読み取ると、相手を確認してから申請できます。', 'qr,friends'],
    ],
  ],
  [
    '反応と安全',
    [
      [
        'comment',
        '友達へのコメント',
        '投稿者にだけ届くコメント。試した内容はページを閉じると消えます。',
        'friendPost,activity',
      ],
      ['menu', '投稿メニュー', '非表示、ブロック、通報の影響をそれぞれ明示。', 'report,block'],
      [
        'block',
        'ブロックの確認',
        '相手とのこれからのすれ違いを止めます。操作はこのデモ内だけです。',
        'menu,home',
      ],
      [
        'report',
        '通報の確認',
        '何が保存されるかと、同時にブロックされることを完了前に伝えます。',
        'menu,home',
      ],
      [
        'settings',
        '設定',
        'すれ違いの停止・通知の時間・検索の許可を変更できます。',
        'paused,permission,link',
      ],
      [
        'link',
        'ログイン方法の追加',
        '機種変更に備えて既存のアカウントにログイン手段を足します。',
        'settings,email',
      ],
    ],
  ],
  [
    '初回体験',
    [
      [
        'welcome',
        'はじめる',
        '動画と同じロゴと言葉で始まります。ログインはシミュレーションです。',
        'email,identity',
      ],
      [
        'email',
        'メール認証',
        '個人情報は入力不要。用意した架空のメールと確認コードで手順を試します。',
        'code,identity',
      ],
      [
        'code',
        '確認コード',
        '入力の誤りと再送を確認できます。デモ用コードは 246810 です。',
        'identity,email',
      ],
      ['identity', '名前とID', '画面に出る名前と検索用IDを設定します。', 'age,edit'],
      [
        'age',
        '地域と年齢',
        '生年は非公開。16歳未満は利用できず、18歳未満と成人のすれ違いは分かれます。',
        'location,welcome',
      ],
      [
        'location',
        '位置情報',
        '利用中の許可とバックグラウンドの許可を別々の段階で案内。',
        'always,bluetooth',
      ],
      [
        'always',
        '閉じている間',
        '「常に」のメリットと「使用中のみ」を同じ画面で比較できます。',
        'bluetooth,permission',
      ],
      [
        'bluetooth',
        'Bluetooth',
        'すぐ近くの人とすれ違う仕組みを説明。後から変更できます。',
        'notifications,near',
      ],
      ['notifications', '通知', '夜のまとめと友達申請の通知を案内します。', 'empty,settings'],
    ],
  ],
  [
    '例外と復帰',
    [
      [
        'empty',
        '最初のすれ違いの前',
        '夕方のホームです。今日の記録を撮って投稿すると、同じ位置に自分の写真が表示されます。',
        'journal,tomorrow,daytime,evening',
      ],
      ['offline', 'オフライン', '再読み込みでフィードに戻れます。', 'home,failed'],
      [
        'paused',
        'すれ違いを停止中',
        '停止中であることを常に表示し、本人の操作で再開します。',
        'settings,home',
      ],
      ['permission', '権限の確認', '端末の設定から戻った場合の状態を切り替えます。', 'home,settings'],
      [
        'denied',
        'カメラの許可',
        '許可しない場合にも戻れます。実機のカメラは起動しません。',
        'camera,home',
      ],
      [
        'nearDenied',
        '近くの人の検出不可',
        'ローカルネットワークの権限がない場合の復帰先。',
        'near,home',
      ],
      [
        'failed',
        '投稿に失敗',
        '撮影した写真を保持し、再送か確認画面への復帰を選べます。',
        'review,posted',
      ],
      ['ad', 'スポンサー枠', '投稿との区別を明示。実広告の配信や計測は行いません。', 'home,record'],
    ],
  ],
  [
    'すれ違いと自分の写真',
    [
      [
        'encounters',
        '今日すれ違った人',
        '写真がある人は記録を開けます。緑の枠は未確認の追加分です。',
        'empty,home,friends',
      ],
      [
        'journal',
        '自分の今日の記録',
        '撮影後のホームです。自分の写真をタップして拡大できます。振り返りは本人にだけ表示します。',
        'empty,daytime,tomorrow,evening',
      ],
      [
        'daytime',
        '昼のホーム',
        'すれ違いも友達の投稿もない日に表示します。撮影後はここに自分の写真が入ります。',
        'tomorrow,empty,evening,journal',
      ],
      [
        'evening',
        '夜のホーム',
        '夜は街の灯りを背景に。下の3つのボタンから自分の記録、近くの人の検出、招待へ進めます。',
        'tomorrow,daytime,empty,journal',
      ],
      [
        'looks',
        'フィルター',
        '10系統から選んで強さを調整。写真を長押しすると原画に戻ります。色味はブラウザでの近似です。',
        'review,addPhoto,journal',
      ],
    ],
  ],
];
const catalog = Object.fromEntries(
  groups.flatMap(([group, items]) =>
    items.map(([key, title, note, next]) => [key, { group, title, note, next: next.split(',') }]),
  ),
);
const names = Object.keys(catalog);
const photos = [
  'cat',
  'coffee',
  'street',
  'sky',
  'tail',
  'morning',
  'step',
  'rain',
  'night',
  'cross',
  'eye',
  'walk',
];
const people = [
  ['haru', 'ハル', 'cat', '2回目 · 12分前'],
  ['natsu', 'なつ', 'coffee', '友達 · 28分前'],
  ['ren', '蓮', 'sky', '1時間前'],
  ['street', 'ソラ', 'night', '3回目 · 2時間前'],
  ['step', 'ヒナ', 'rain', '4時間前'],
  ['morning', '光', 'tail', '5時間前'],
];
const prefectures =
  '北海道 青森 岩手 宮城 秋田 山形 福島 茨城 栃木 群馬 埼玉 千葉 東京 神奈川 新潟 富山 石川 福井 山梨 長野 岐阜 静岡 愛知 三重 滋賀 京都 大阪 兵庫 奈良 和歌山 鳥取 島根 岡山 広島 山口 徳島 香川 愛媛 高知 福岡 佐賀 長崎 熊本 大分 宮崎 鹿児島 沖縄'.split(
    ' ',
  );
function initial() {
  return {
    name: 'あおい',
    id: 'aoi_23',
    pref: '東京',
    avatar: 'aoi',
    selected: 0,
    picture: 'tail',
    edit: defaults(),
    scope: false,
    post: null,
    removed: [],
    mine: [],
    positions: {},
    albumOwner: 'mine',
    meta: {},
    serial: 0,
    poll: ['朝の散歩', '夕方の散歩'],
    vote: -1,
    likes: {},
    react: {},
    seen: {},
    hide: {},
    friends: [1],
    requested: [2],
    out: [],
    pause: false,
    motion: true,
    energy: false,
    searchable: false,
    anniversary: true,
    hour: 21,
    comment: '',
    read: false,
    found: false,
    notification: true,
    loc: true,
    bluetooth: true,
  };
}
let state = initial(),
  activeView = 'home',
  historyStack = [],
  timer,
  loop,
  toastTimer;
const paths = {
  home: 'M3 10 12 2l9 8v11h-6v-7H9v7H3Z',
  plus: 'M12 5v14M5 12h14',
  add: 'M8 2H16Q22 2 22 8V16Q22 22 16 22H8Q2 22 2 16V8Q2 2 8 2Z M7 12H17M12 7V17',
  me: 'M12 22a10 10 0 1 1 .01 0 M12 13a3.4 3.4 0 1 1 .01 0 M5 19q7-9 14 0',
  bell: 'M3 18c5-5-1-14 9-15 10 1 4 10 9 15Z M10 21q2 2 4 0 M12 2v1',
  heart: 'M12 21C-7 9 5-3 12 6 19-3 31 9 12 21Z',
  dots: 'M5 12v.1M12 12v.1M19 12v.1',
  reaction: 'M12 22a10 10 0 1 1 .01 0 M8.5 9v.5M15.5 9v.5M8 14q4 6 8 0',
  chat: 'M4 16Q-2 3 12 2C26 2 25 23 10 21L3 22Z',
  close: 'M5 5l14 14M5 19 19 5',
  back: 'M15 4 7 12l8 8',
  right: 'M9 4l8 8-8 8',
  go: 'M3 12H21M14 5l7 7-7 7',
  menu: 'M3 6h18M3 12h18M3 18h18',
  share: 'M5 9H3v13h18V9h-2M12 16V2M7 7l5-5 5 5',
  camera: 'M3 6h4l2-3h6l2 3h4q1 0 1 2v11q0 2-2 2H4q-2 0-2-2V8q0-2 1-2ZM12 17a4.5 4.5 0 1 1 .01 0',
  near: 'M5 4q-8 8 0 16M19 4q8 8 0 16M8 7q-5 5 0 10M16 7q5 5 0 10M12 14a2 2 0 1 1 .1 0',
  moon: 'M21 14A9 9 0 0 1 10 3 9.5 9.5 0 1 0 21 14Z',
  sun: 'M12 17a5 5 0 1 1 .01 0M12 1v2M1 12h2M12 21v2M21 12h2M4 4l1.5 1.5M18.5 18.5 20 20M5.5 18.5 4 20M20 4l-1.5 1.5',
  map: 'M12 22Q-4 6 12 2 28 6 12 22ZM12 13a3 3 0 1 1 .01 0',
  mail: 'M2 5h20v14H2ZM2 6l10 8L22 6',
  check: 'M4 13l5 5L20 6',
  search: 'M10 18a8 8 0 1 1 .01 0M16 16l6 6',
  qr: 'M3 3h7v7H3ZM14 3h7v7h-7ZM3 14h7v7H3ZM14 14h2v2h-2ZM20 14v5h-4v2',
  scan: 'M3 9V3h6M15 3h6v6M3 15v6h6M15 21h6v-6M3 12h18',
  group: 'M9 12a4 4 0 1 1 .01 0M2 20q7-13 14 0M16 5q7 4 0 7M17 15q4 1 5 5',
  eye: 'M1 12Q12-3 23 12 12 27 1 12ZM12 16a4 4 0 1 1 .01 0',
  lock: 'M5 10h14v12H5ZM8 10V6a4 4 0 0 1 8 0v4M12 15v2',
  stop: 'M12 22a10 10 0 1 1 .01 0M5 5l14 14',
  flag: 'M4 22V3q4-2 8 0t8 0v11q-4 2-8 0t-8 0',
  poll: 'M4 20V9M12 20V4M20 20v-6',
  swap: 'M5 11a7.5 7.5 0 0 1 13-4l2 2V4m0 5h-5M19 13a7.5 7.5 0 0 1-13 4l-2-2v5m0-5h5',
  grid: 'M3 3h7v7H3ZM14 3h7v7h-7ZM3 14h7v7H3ZM14 14h7v7h-7Z',
  filters:
    'M18 8a6 6 0 1 1-12 0 6 6 0 0 1 12 0M13 15a6 6 0 1 1-12 0 6 6 0 0 1 12 0M23 15a6 6 0 1 1-12 0 6 6 0 0 1 12 0',
  clock: 'M12 22a10 10 0 1 1 .01 0M12 6v6l4 2',
};
const icon = (n, w = 23, fill = false) =>
  `<svg width="${w}" height="${w}" viewBox="0 0 24 24" fill="${fill ? 'currentColor' : 'none'}" stroke="currentColor" stroke-width="${n === 'dots' ? 3.5 : 1.75}" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${paths[n]}"/></svg>`;
const imageURL = (id) => `assets/${id}.webp`;
const photo = (id, cls = '', alt = '') => {
  const saved = state.edits?.[id];
  if (saved)
    return `<span class="edited ${cls}" role="img" aria-label="${alt || '投稿した写真'}">${painted(saved.src, saved.edit)}</span>`;
  return `<img class="${cls}" alt="${alt}" src="${imageURL(id)}">`;
};
const avatar = (id, w = 38) =>
  id
    ? `<img class="avatar" width="${w}" height="${w}" src="${imageURL(state.edits?.[id]?.src || id)}" alt="">`
    : `<span style="display:grid;place-items:center;width:${w}px;height:${w}px;background:#424853" class="avatar">${escapeText([...state.name][0])}</span>`;
const btn = (a, s, c = 'btn', label = '') =>
  `<button type="button" data-do="${a}" class="${c}" ${label ? 'aria-label="' + label + '"' : ''}>${s}</button>`;
const ib = (a, n, l, w = 23, fill = false) => btn(a, icon(n, w, fill), 'icon', l);
const logo = '<img class="brand" alt="walkshake." src="brand/walkshake.svg">';
const gap = '<div class="gap"></div>';
const flex = '<div class="grow"></div>';
const item = (a, s, n, h = '') =>
  btn(
    a,
    `${n ? icon(n, 21) : ''}<span class="grow">${s}${h ? '<span class="small">' + h + '</span>' : ''}</span>${icon('right', 16)}`,
    'row item',
  );
const head = (s, r = '') =>
  `<div class="navline">${ib('back', 'back', '戻る')}<strong>${s}</strong>${r}</div>`;
const page = (s, t, r = '') => head(s, r) + '<div class="scroll wrap">' + t + '</div>';
const body = (s, t) => head(s) + '<div class="column page scroll">' + t + '</div>';
const art = (file, n) => `<div class="art">${photo(file)}<div class="mark">${icon(n, 56)}</div></div>`;
const field = (label, key, val, max = 20) =>
  `<label><span>${label}</span><input id="${key}" maxlength="${max}" autocomplete="off" value="${escapeText(val)}"></label>`;
const picker = (s, key, values, current) =>
  `<label><span>${s}</span><select id="${key}">${values.map((v) => '<option ' + (current === v ? 'selected' : '') + '>' + v + '</option>').join('')}</select></label>`;
function topBar(me = false) {
  return `<div class="navline">${logo}${flex}${state.pause ? btn('resume', '停止中', 'small hit') : ''}${btn('notice', icon('bell') + (!state.read ? '<small></small>' : ''), 'icon', 'お知らせ')}${me ? ib('settings', 'menu', '設定') : ''}</div>`;
}
function tabs(active = 'home') {
  const tab = (target, title, symbol, badge = false) =>
    btn(
      target,
      '<span>' + symbol + (badge ? '<i></i>' : '') + '</span>' + title,
      'tab' + (active === target ? ' selected' : ''),
      title,
    );
  return (
    '<nav class="tabs" aria-label="メイン">' +
    tab('home', 'ホーム', icon('home', 24, active === 'home')) +
    tab('encounters', 'すれ違い', icon('near', 24)) +
    tab('take', '撮る', icon('camera', 22)) +
    tab('friendsTab', '友達', icon('group', 24), state.requested.length > 0) +
    tab('me', '自分', active === 'me' ? avatar(state.avatar, 25) : icon('me', 24)) +
    '</nav>'
  );
}
const tabPage = (key, title, content) =>
  '<h3 class="rootTitle">' + title + '</h3><div class="scroll wrap">' + content + '</div>' + tabs(key);

const covers = {
  tomorrow: ['morning', '07:11'],
  daytime: ['street', '13:10'],
  empty: ['sky', '18:24'],
  evening: ['rain', '21:16'],
  journal: ['sky', '18:24'],
};
function journal() {
  const cover = covers[state.cover || 'empty'][0];
  const shortcut = (action, n, label) => btn(action, '<span>' + icon(n, 22) + '</span>' + label, '');
  const today = state.post
    ? btn('openMine', photo(state.post), 'myPhoto', '今日の記録を開く') +
      '<div class="journalCaption"><b>今日の記録</b>' +
      flex +
      btn('camera', '写真を追加' + icon('right', 16), 'row hit') +
      '</div>'
    : photo(cover, 'scenery') +
      '<div class="journalCTA"><h2>今日は、どこへ行こう。</h2>' +
      btn('camera', icon('camera', 21) + '最初の1枚を撮る') +
      '</div>';
  const memory = state.memories
    ? '<section class="memories"><h3>あの日の写真</h3><div>' +
      [
        ['coffee', '1週間前'],
        ['cross', '1か月前'],
        ['eye', '1年前'],
      ]
        .filter(([_, title]) => !state.removed.includes(title))
        .map(([src, title]) =>
          btn('past:' + src + ',' + title, photo(src) + title, '', title + 'の記録を開く'),
        )
        .join('') +
      '</div></section>'
    : '';
  return (
    '<section class="journal"><div class="row journalDate"><b>12月15日（火）</b>' +
    flex +
    btn('encounters', 'すれ違い 0人' + icon('right', 15), 'small row hit') +
    '</div>' +
    '<div class="journalHero">' +
    today +
    '</div><div class="shortcuts">' +
    shortcut('me', 'grid', '自分の記録') +
    shortcut('near', 'near', '近くの人と') +
    shortcut('invite', 'share', '友達を誘う') +
    '</div>' +
    memory +
    '</section>'
  );
}
function encounters() {
  const ids = state.noEncounters ? [] : metOrder();
  const rows = ids
    .map((i) => {
      const n = albums[i].length;
      const label = (friend(i) ? '友達 · ' : '') + (i === 0 ? '2回目' : '初めて');
      if (!n) return person(i, label, '');
      return btn(
        'watch:' + i,
        '<span class="encounterRing ' +
          (unread(i) ? 'friend' : '') +
          '">' +
          avatar(people[i][0], 38) +
          '</span><span class="grow">' +
          people[i][1] +
          '<small>' +
          label +
          '</small></span><small>' +
          n +
          '枚</small>' +
          icon('right', 16),
        'row item',
      );
    })
    .join('');
  return tabPage(
    'encounters',
    '今日すれ違った人',
    '<h3>' +
      ids.length +
      '人</h3>' +
      gap +
      (ids.length
        ? '<div class="block">' + rows + '</div>'
        : art('cross', 'near') +
          '<p class="hint">今日すれ違った人がここに並びます。近くに友達がいたら、二人で試せます。</p>' +
          gap +
          btn('near', '近くの人と')),
  );
}
function zoom(file) {
  $('screen').insertAdjacentHTML(
    'beforeend',
    '<div id="modal" role="dialog" aria-modal="true" class="zoomPhoto">' +
      photo(file, '', '写真の拡大表示') +
      ib('dismiss', 'close', '閉じる') +
      '</div>',
  );
  $('modal').querySelector('button').focus({ preventScroll: true });
}
const friend = (i) => state.friends.includes(i);
const love = (i) =>
  btn(
    'like:' + i,
    icon('heart', 25, state.likes[i]),
    'icon ' + (state.likes[i] ? 'red' : ''),
    state.likes[i] ? 'いいねを外す' : 'いいね',
  );
const react = (i) => btn('react:' + i, state.react[i] || icon('reaction', 24), 'icon', 'リアクション');
const albums = [
  ['morning', 'street', 'cat', 'sky'],
  ['coffee'],
  ['sky', 'cross'],
  [],
  ['rain', 'night'],
  ['tail'],
];
const unread = (i) => albums[i].length > 1 && !state.seen[i];
const pos = (who) => state.positions[who] ?? 0;
function gallery(who, files) {
  const j = pos(who),
    src = files[j];
  const start = Math.max(0, Math.min(j - 3, files.length - 7));
  const pager =
    files.length > 1
      ? `<span class="fraction">${j + 1} / ${files.length}</span><div class="pips">${files
          .slice(start, start + 7)
          .map((_, n) =>
            btn(
              'slide:' + who + '-' + (start + n),
              '',
              n + start === j ? 'on' : '',
              n + start + 1 + '枚目',
            ),
          )
          .join('')}</div>`
      : '';
  const a =
    who === 'mine' || who === 'past'
      ? 'data-do="zoom:' + src + '"'
      : 'data-picture="' + (Number(who) * 10 + j) + '"';
  return `<div class="album" data-album="${who}"><button ${a} data-src="${src}" aria-label="写真を拡大">${photo(src)}</button>${pager}</div>`;
}
function slide(who, n) {
  const list = who === 'mine' ? state.mine : who === 'past' ? state.past : albums[who];
  if (n < 0 || n >= list.length) return;
  state.positions[who] = n;
  if (n === list.length - 1) state.seen[who] = true;
  show(activeView, false, true);
}
function post(i) {
  const [av, name] = people[i],
    f = friend(i),
    j = pos(i),
    photoKey = 10 * i + j;
  const info = f ? '友達' : i === 0 ? '2回目のすれ違い' : '初めてのすれ違い';
  const poll =
    i === 1
      ? `<div class="poll recordPoll">${['ラテ', 'ブラック'].map((text, k) => btn('vote:' + k, `<i style="width:${state.vote < 0 ? 0 : k ? 36 : 64}%"></i>${text}${state.vote === k ? ' ✓' : ''}<span>${state.vote < 0 ? '' : (k ? 36 : 64) + '%'}</span>`, '')).join('')}</div>`
      : '';
  return `<article class="post"><div class="row author"><span class="outlineFace ${unread(i) ? 'unread' : ''}">${avatar(av, 36)}</span><div class="grow"><b>${name}</b><span class="small">${info}</span></div>${ib('options:' + i, 'dots', 'この写真のメニュー')}</div>
 ${gallery(i, albums[i])}${poll}
 <div class="action">${love(photoKey)}${react(photoKey)}${f ? ib('reply:' + i, 'chat', 'コメント') : ''}${flex}${btn('limit', icon(f ? 'group' : 'moon', 15) + '今日の24時まで', 'time')}</div></article>`;
}
function feed(key) {
  const offline = key === 'offline';
  const ids = (
    offline
      ? []
      : ['friendPost', 'comment'].includes(key) || state.hasFriendPost
        ? [1]
        : state.noEncounters
          ? []
          : state.onlySora
            ? [3]
            : [0, 1, 2, 3, 4, 5]
  ).filter((i) => !state.hide[i] && albums[i].length);
  const met = state.noEncounters || offline ? [] : metOrder();
  const empty = !offline && !ids.length && !met.length;
  const list = offline
    ? '<div class="nothing">' +
      icon('swap', 42) +
      '<h3>接続できません</h3><p class="hint">通信環境を確認してください。</p>' +
      btn('home', '再読み込み') +
      '</div>'
    : empty
      ? journal()
      : !ids.length
        ? '<div class="nothing"><h3>みんなの写真を待っています</h3><p class="hint">今日すれ違った人がこのあと追加する写真も、ここに届きます。</p>' +
          btn('camera', '写真を撮る') +
          '</div>'
        : ids.map((i, k) => post(i) + (k === 4 && ids.length > 5 ? ad() : '')).join('');
  const rail =
    '<div class="recordTitle"><h2>今日の記録</h2>' +
    flex +
    btn(
      'encounters',
      met
        .slice(0, 3)
        .map((i) => avatar(people[i][0], 24))
        .join('') +
        met.length +
        '人とすれ違った' +
        icon('right', 14),
      'peopleCount',
    ) +
    '</div>';
  return (
    topBar() +
    '<div class="scroll">' +
    (!state.loc && !state.pause
      ? '<div class="notice">位置情報がオフです。' + btn('permission', '設定を確認', 'push') + '</div>'
      : '') +
    (empty || offline ? '' : rail) +
    list +
    '</div>' +
    tabs()
  );
}
function ad() {
  return (
    '<div class="wrap"><div class="small">スポンサー</div><div class="art" style="margin:12px 0">' +
    photo('street') +
    '</div><div class="row"><b>週末の街歩き</b>' +
    btn('adInfo', '広告について', 'small push hit') +
    '</div></div>'
  );
}
function summary() {
  const faces = people
    .slice(0, 4)
    .map((p) => avatar(p[0], 60))
    .join('');
  return `<div class="column page scroll">${flex}<div class="people">${faces}</div><h2>新しいすれ違い</h2><div><b class="big" id="count">4</b>　人</div><p class="dim">これまで 428人</p>${flex}<div class="btns">${btn('share', 'シェア', 'minor')}${btn('home', '写真を見る')}</div></div>`;
}
function metOrder() {
  return (state.onlySora ? [3] : people.map((_, i) => i))
    .filter((i) => !state.hide[i])
    .sort((a, b) => Number(friend(b)) - Number(friend(a)));
}
function record() {
  const who = state.albumOwner;
  if (who !== 'mine' && who !== 'past')
    return head('今日の記録') + '<div class="scroll">' + post(Number(who)) + '</div>';
  const own = who === 'mine',
    items = own ? state.mine : state.past;
  if (!items.length) return page('今日の記録', btn('camera', '最初の1枚を撮る'));
  const j = pos(who),
    file = items[j],
    meta = state.meta[file];
  const strip = items
    .map((src, k) => btn('slide:' + who + '-' + k, photo(src), k === j ? 'chosen' : '', k + 1 + '枚目'))
    .join('');
  return (
    head(own ? '今日の記録' : 'あの日の記録', ib('removePhoto', 'dots', '写真のメニュー')) +
    `<div class="scroll ownRecord"><div class="recordTitle"><h2>${own ? '12月15日 <small>火曜日</small>' : state.pastDate}</h2>${flex}${own ? btn('camera', icon('camera', 17) + '写真を追加', 'addPhoto') : ''}</div>
 ${gallery(who, items)}
 <div class="photoStrip">${strip}${own ? ib('camera', 'plus', '写真を追加') : ''}</div>
 <div class="recordTools">${icon(meta?.limited ? 'group' : 'eye', 17)}${meta?.limited ? '友達だけ' : 'みんな'}${flex}${btn('detail:' + file, '反応を見る' + icon('right', 16), 'row hit')}</div></div>`
  );
}
function camera(review = false) {
  const person = state.picture === 'smile',
    n = state.mine.length;
  const sticker = person
    ? '人が写っています。すれ違った人には表示されません。'
    : state.warning
      ? '名札や住所などの文字を確認してください。'
      : '';
  const edit = looks[state.edit.index];
  const thumbs =
    state.mine
      .slice(-2)
      .map((x) => photo(x))
      .join('') || icon('camera', 22);
  const reviewTools = `<div class="editTools">${btn('editLook', icon('filters', 18) + (edit ? edit.name + ' ' + state.edit.amount + '%' : 'フィルター'), 'scope editLook')}${btn('poll', icon('poll', 18) + (state.addPoll ? '投票を編集' : '投票'), 'scope')}</div>
 <div class="recordCommit"><div class="pair">${thumbs}</div><div><b>今日の記録</b><small>${n ? n + 1 + '枚目を追加' : '最初の1枚'}</small></div>${flex}${btn('confirm', n ? '追加する' : '投稿する', 'addPhoto')}</div>`;
  const capture =
    '<b class="shootTitle">' +
    (n ? '今日の記録に追加' : '今日の記録') +
    '</b><div class="tools">' +
    btn('sample', avatar(state.picture === 'tail' ? 'coffee' : 'tail', 39), 'hit', '作例を変える') +
    btn('snap', '', 'shutter', 'シャッター') +
    ib('flip', 'swap', 'カメラ切り替え', 27) +
    '</div>';
  return `<section class="camera">${painted(state.picture, state.edit)}
 <header class="row">${btn(review ? 'retake' : 'closeCam', icon('close'), 'round', review ? '撮り直す' : '閉じる')}${flex}${btn('scope', icon(state.scope ? 'group' : 'eye', 18) + (state.scope ? '友達だけ' : 'みんな'), 'scope')}</header>
 ${flex}${review && sticker ? '<span class="sticker">' + sticker + '</span>' : ''}
 <div class="capturebar">${review ? reviewTools : capture}</div></section>`;
}
function profile() {
  const pics = state.post
    ? [state.post, ...photos.filter((x) => x !== state.post)]
    : photos.filter((x) => x !== 'tail');
  return (
    topBar(true) +
    `<div class="scroll"><div class="inset profile"><div class="row stats">${avatar(state.avatar, 78)}${[
      ['428', 'すれ違い'],
      ['6', '都道府県'],
      ['1', '国・地域'],
    ]
      .map(([k, l]) => btn('places', `<b>${k}</b><span>${l}</span>`, ''))
      .join('')}</div>
 <div style="margin:13px 0 9px"><b>${escapeText(state.name)}</b><div class="small">@${escapeText(state.id)} · ${state.pref}</div></div>
 <div class="row"><div class="slim"><b style="width:85.6%"></b></div><span class="small">500人まで あと72人</span></div>
 <div class="btns" style="margin:14px 0 10px">${btn('edit', 'プロフィールを編集', 'minor grow')}${btn('friendsTab', '友達 ' + state.friends.length, 'minor', '友達').replace('class="minor"', 'class="minor" style="width:84px"')}${ib('share', 'share', 'シェア', 21)}</div></div>
 <div class="row inset" style="margin-bottom:13px"><b>今日</b><span class="small">${state.noEncounters ? 0 : metOrder().length}人とすれ違った</span>${btn('camera', icon('camera', 17) + (state.post ? '写真を追加' : '写真を撮る'), 'row push hit small')}</div>
 <div class="grid">${pics
   .map((p, i) => {
     const mine = i === 0 && state.post,
       day = 14 - i + (state.post ? 1 : 0),
       label = '12月' + day + '日';
     if (!mine && state.removed.includes(label)) return '';
     return btn(
       mine ? 'openMine' : 'past:' + p + ',' + label,
       photo(p) +
         (mine && state.mine.length > 1
           ? '<span class="total">' + state.mine.length + '枚</span>'
           : '') +
         '<em>' +
         (mine ? '今日' : '12 / ' + day) +
         '</em>',
       '',
       '記録を開く',
     );
   })
   .join('')}</div></div>` +
    tabs('me')
  );
}
function activity() {
  const poll = state.meta[state.detail || state.post]?.poll;
  return page(
    '投稿への反応',
    `<div style="width:72%;margin:0 auto 20px;border-radius:18px;overflow:hidden">${photo(state.detail || state.post || 'tail', 'hero')}</div>
 <div class="row">${icon('heart', 21, true)}<b>いいね 8件</b>${flex}<span class="small">リアクション 3件</span></div>${gap}
 ${poll ? '<div class="block">' + poll.map((t) => '<div class="item">' + escapeText(t) + '　0票</div>').join('') + '</div>' : ''}
 <strong>お互いにいいね</strong><div class="block"><div class="item row">${avatar('haru')}ハル${flex}<span class="small">2回目</span></div></div>
 <b>コメント</b><div class="block"><div class="item row">${avatar('natsu')}<div><b>なつ</b><p>光がきれい！</p></div></div></div>`,
  );
}
const person = (i, sub, action = '') =>
  `<div class="row item">${avatar(people[i][0], 42)}<div class="grow"><b>${people[i][1]}</b><p class="small">${sub}</p></div>${action}</div>`;
function friends() {
  const section = (title, arr, a, l, h) =>
    arr.length
      ? '<b>' +
        title +
        '</b><div class="block">' +
        arr.map((i) => person(i, h, btn(a + ':' + i, l, 'hit small'))).join('') +
        '</div>'
      : '';
  const frame = historyStack.length ? page : (title, content) => tabPage('friendsTab', title, content);
  return frame(
    '友達',
    '<div class="block">' +
      item('search', 'IDで探す', 'search') +
      item('qr', '自分のQR', 'qr') +
      item('scan', 'QRを読む', 'scan') +
      item('invite', '友達を誘う', 'share') +
      '</div>' +
      section('届いた申請', state.requested, 'accept', '確認', '友達申請') +
      section('友達 ' + state.friends.length + '人', state.friends, 'remove', '管理', '友達') +
      section('申請中', state.out, 'withdraw', '取り消す', '返事を待っています'),
  );
}
function settings() {
  const sw = (t, k) =>
    `<button class="setting row" role="switch" aria-checked="${!!state[k]}" data-do="toggle:${k}">${t}${flex}<i class="toggle"></i></button>`;
  return page(
    '設定',
    '<b>すれ違い</b><div class="block">' +
      sw('すれ違う', 'enabled') +
      sw('電車・車では記録しない', 'motion') +
      sw('省電力', 'energy') +
      '</div><b>通知</b><div class="block"><label class="setting row">まとめの通知' +
      flex +
      '<select id="hour">' +
      [7, 12, 18, 19, 20, 21, 22, 23]
        .map(
          (h) =>
            '<option value="' +
            h +
            '" ' +
            (h === state.hour ? 'selected' : '') +
            '>' +
            h +
            '時</option>',
        )
        .join('') +
      '</select></label>' +
      sw('1年前の今日', 'anniversary') +
      '</div><b>アカウント</b><div class="block">' +
      item('link', 'ログイン方法を追加', 'lock', state.linked ? '追加済み' : 'Apple') +
      sw('IDで検索できる', 'searchable') +
      item('permission', '端末の許可', 'map') +
      '</div>' +
      btn('debug', 'Walkshake　0.2', 'small hit'),
  );
}
const onboarding = {
  location: [
    '位置情報',
    '同じ時間に、同じ場所で。',
    '近くにいた人とすれ違うために、おおよその範囲を使います。正確な場所は相手に表示されません。',
    'cross',
    'map',
    '使用中の許可へ',
    'always',
    'bluetooth',
    'loc',
  ],
  always: [
    'バックグラウンド',
    'ポケットに入れたまま。',
    'アプリを閉じている間にもすれ違うには、位置情報を「常に」にします。',
    'walk',
    'moon',
    '常に許可する',
    'bluetooth',
    'bluetooth',
    'always',
  ],
  bluetooth: [
    'Bluetooth',
    'すぐそばの人を見つける。',
    '近くの端末と一時的な合図を交換します。合図は15分ごとに変わります。',
    'pass',
    'near',
    'Bluetoothの許可へ',
    'notifications',
    'notifications',
    'bluetooth',
  ],
  notifications: [
    'お知らせ',
    '今日のすれ違いを、夜に。',
    '毎日のまとめ、友達の申請、お互いにいいねした時に通知します。時刻は後から選べます。',
    'night',
    'bell',
    '通知を許可する',
    'empty',
    'empty',
    'notification',
  ],
};
function permissions(k) {
  const [s, title, n, im, ic, ok] = onboarding[k];
  return body(
    s,
    art(im, ic) +
      '<h2>' +
      title +
      '</h2><p class="hint">' +
      n +
      '</p>' +
      flex +
      btn('allow', ok) +
      btn('skip', k === 'always' ? '使用中のみで続ける' : '今はしない', 'bare'),
  );
}
function card() {
  return `<div class="poster">${photo(state.post || 'street', 'back')}<img width="126" src="brand/walkshake.svg" alt="walkshake."><span class="small" style="margin-top:12px">12月15日</span>${flex}<span class="small">今日</span><b><span class="big">${state.noEncounters ? 0 : metOrder().length}</span> 人とすれ違った</b><div style="margin-top:15px" class="small">これまで 428人</div></div>`;
}
const actions = (id, caption) => '<div class="end">' + btn(id, caption) + '</div>';
function render(k) {
  const S = state;
  if (onboarding[k]) return permissions(k);
  switch (k) {
    case 'welcome':
    case 'link':
      return (
        (k === 'link' ? head('ログイン方法を追加') : '') +
        '<div class="scroll column"><div class="welcome"><img src="brand/walkshake.svg" alt="walkshake."><p>' +
        (k === 'link' ? '今のアカウントに追加' : 'すれ違いから、はじまるSNS。') +
        '</p>' +
        btn('provider', 'Appleで続ける') +
        btn('provider', 'Googleで続ける', 'outline') +
        btn('email', icon('mail', 19) + 'メールで続ける', 'minor') +
        '<small class="center">デモ用の画面です。実際の認証は行いません。</small></div></div>'
      );
    case 'email':
      return body(
        'メールで続ける',
        '<h2>確認コードを送る</h2><p class="hint">サンプルのアドレスでお試しください。メールは送信されません。</p><input readonly value="aoi@example.com" aria-label="デモ用メールアドレス">' +
          actions('code', 'コードを送る'),
      );
    case 'code':
      return body(
        '確認コード',
        '<h2>6桁のコードを入力</h2><p class="hint">aoi@example.com 宛ての確認画面です。<br>デモ用コードは 246810 です。</p><input id="code" class="center" inputmode="numeric" maxlength="6" placeholder="000000" aria-label="確認コード">' +
          btn('resend', '送り直す', 'bare') +
          actions('verify', '確かめる'),
      );
    case 'identity':
      return body(
        'プロフィール',
        '<h2>なんと呼びましょう？</h2>' +
          field('名前', 'name', S.name) +
          field('ID', 'handle', S.id) +
          '<p class="small">IDは英小文字・数字・ピリオド・下線で3〜20文字。友達があなたを探すときに使います。</p>' +
          actions('saveId', '次へ'),
      );
    case 'age':
      return body(
        '地域と年齢',
        '<h2>住んでいる都道府県と生年</h2>' +
          picker('都道府県', 'pref', prefectures, S.pref) +
          picker(
            '生まれた年',
            'year',
            Array.from({ length: 100 }, (_, i) => 2026 - i),
            2001,
          ) +
          '<p class="hint">生年は非公開です。16歳から利用でき、18歳未満と成人はすれ違いません。都道府県はプロフィールと図鑑に表示されます。</p>' +
          actions('saveAge', '次へ'),
      );
    case 'reveal':
      return summary();
    case 'near':
      return body(
        '近くの人と',
        '<div class="center"><h2>' +
          (S.found ? 'すれ違いました' : '近くの人を探しています') +
          '</h2><div class="radar">' +
          avatar(S.avatar, 77) +
          (S.found ? '<div class="found">' + avatar('street', 59) + '</div>' : '') +
          '</div><h3>' +
          (S.found ? 'ソラ' : 'Wi-Fi と Bluetooth') +
          '</h3><p class="hint">同じ画面を開いている人とすれ違います。自動で友達になることはありません。</p></div>' +
          actions(S.found ? 'home' : 'back', S.found ? 'ホームへ' : 'やめる'),
      );
    case 'record':
      return record();
    case 'notice':
      return page(
        'お知らせ',
        '<b>今日</b><div class="block">' +
          (S.requested.length ? person(2, '友達申請が届きました', btn('friends', '見る', 'hit')) : '') +
          person(0, 'お互いにいいねしました', ib('options:0', 'dots', 'メニュー')) +
          person(1, 'あなたの写真にコメントしました', ib('activity', 'right', 'コメントを見る')) +
          '</div><b>昨日</b><div class="block">' +
          item('reveal', 'すれ違いのまとめ', 'near', '4人とすれ違いました') +
          '</div>',
      );
    case 'camera':
      return camera();
    case 'addPhoto':
      return camera(true);
    case 'looks':
      return editor();
    case 'review':
    case 'face':
    case 'textWarn':
    case 'confirm':
    case 'failed':
      return camera(true);
    case 'poll':
      return body(
        '二択の投票',
        art(S.picture, 'poll') +
          field('選択肢 1', 'first', S.poll[0], 18) +
          field('選択肢 2', 'second', S.poll[1], 18) +
          flex +
          btn('savePoll', '写真にのせる') +
          btn('noPoll', '投票をやめる', 'bare'),
      );
    case 'me':
      return profile();
    case 'activity':
      return activity();
    case 'edit':
      return body(
        'プロフィールを編集',
        '<div class="center">' +
          avatar(S.avatar, 84) +
          btn('chooseAv', '写真を変更', 'bare') +
          '</div>' +
          field('名前', 'name', S.name) +
          field('ID', 'handle', S.id) +
          '<p class="small">' +
          (S.locked
            ? '次回のID変更は30日後です。'
            : 'IDの変更は30日に1回です。変更前の招待リンクとQRは使えなくなります。') +
          '</p>' +
          picker('都道府県', 'pref', prefectures, S.pref) +
          actions('saveEdit', '保存'),
      );
    case 'places':
      return page(
        '都道府県の図鑑',
        '<div class="big">6 <span style="font-size:25px;letter-spacing:0" class="dim">/ 47</span></div><p class="hint">すれ違った相手の登録地域</p><div style="display:grid;grid-template-columns:repeat(6,1fr);gap:4px;margin:18px 0 26px">' +
          prefectures
            .map(
              (p, i) =>
                '<div style="font-size:12px;border-radius:7px;text-align:center;padding:10px 0;background:' +
                ([10, 11, 12, 13, 21, 26].includes(i) ? '#e2f4e8;color:black' : '#19191b;color:#aaa') +
                '">' +
                p +
                '</div>',
            )
            .join('') +
          '</div><h3>多い順</h3><div class="block">' +
          ['東京　212人', '神奈川　93人', '埼玉　56人', '千葉　42人', '大阪　17人', '静岡　8人']
            .map((p) => '<div class="item">' + p + '</div>')
            .join('') +
          '</div>',
      );
    case 'share':
      return body('シェアカード', card() + btn('shareMock', icon('share', 20) + 'シェアする'));
    case 'encounters':
      return encounters();
    case 'friends':
      return friends();
    case 'search':
      return page(
        'IDで探す',
        '<div class="row"><input class="field" id="query" autocapitalize="none" aria-label="ID" placeholder="ren / natsu">' +
          btn('find', '検索', 'hit') +
          '</div><div id="result" style="margin-top:20px"></div>',
      );
    case 'qr':
      return body(
        '自分のQR',
        flex +
          '<div class="center">' +
          avatar(S.avatar, 66) +
          '<h3>' +
          escapeText(S.name) +
          '</h3><img width="264" style="border-radius:20px;margin:18px auto" src="assets/sample.svg" alt="見本のQR"><p>@' +
          escapeText(S.id) +
          '</p><p class="small">デモ用のQRです</p></div>' +
          flex +
          btn('scan', 'QRを読む'),
      );
    case 'scan':
      return body(
        'QRを読む',
        art('street', 'scan') +
          '<h2>友達のQRを枠に合わせる</h2><p class="hint">デモではカメラを使わずに、サンプルを読み取ります。</p>' +
          actions('request:3', 'サンプルを読み取る'),
      );
    case 'settings':
      return settings();
    case 'permission':
      return page(
        '端末の許可',
        '<div class="block">' +
          [
            ['loc', '位置情報'],
            ['bluetooth', 'Bluetooth'],
            ['notification', '通知'],
          ]
            .map(([id, title]) =>
              item('toggle:' + id, title, S[id] ? 'check' : 'stop', S[id] ? '許可' : 'オフ'),
            )
            .join('') +
          '</div><p class="hint">デモではタップで状態を変更できます。実機での変更はiPhoneの設定から行います。</p>' +
          gap +
          btn('home', 'ホームに戻る'),
      );
    case 'denied':
    case 'nearDenied':
      return body(
        '許可が必要です',
        flex +
          art('cross', 'lock') +
          '<h2>' +
          (k === 'denied' ? 'カメラが使えません' : '近くの人が見つかりません') +
          '</h2><p class="hint">設定で' +
          (k === 'denied' ? 'カメラ' : 'ローカルネットワークとBluetooth') +
          'を許可してください。</p>' +
          flex +
          btn(k === 'denied' ? 'camera' : 'near', '許可して戻る（デモ）') +
          btn('back', '閉じる', 'bare'),
      );
    case 'ad':
      return page('スポンサー', ad());
    default:
      return feed(k);
  }
}
function toast(msg) {
  clearTimeout(toastTimer);
  $('flash').textContent = msg;
  toastTimer = setTimeout(() => ($('flash').textContent = ''), 2300);
}
let sheetWas = null;
function dismiss() {
  $('modal')?.remove();
  if (sheetWas?.isConnected) sheetWas.focus({ preventScroll: true });
}
function sheet(title, html) {
  $('modal')?.remove();
  sheetWas = document.activeElement;
  $('screen').insertAdjacentHTML(
    'beforeend',
    '<div id="modal" class="scrim"><div class="sheet" role="dialog" aria-modal="true" aria-label="' +
      title +
      '"><div class="row"><h3 class="grow">' +
      title +
      '</h3>' +
      ib('dismiss', 'close', '閉じる') +
      '</div>' +
      html +
      '</div></div>',
  );
  $('modal').querySelector('button')?.focus({ preventScroll: true });
}
function openMenu(i) {
  state.selected = i;
  sheet(
    people[i][1] + 'の投稿',
    item('hide', 'この人の投稿を非表示', 'eye') +
      item('block', 'ブロック', 'stop') +
      item('report', '通報', 'flag'),
  );
}
function openComment(i) {
  if (!friend(i)) return toast('コメントできるのは友達だけです');
  state.selected = i;
  sheet(
    people[i][1] + 'にコメント',
    '<p class="hint">本人にだけ届きます。</p>' +
      gap +
      '<input autocomplete="off" id="comment" class="field" maxlength="100" placeholder="コメントを書く" aria-label="コメントを書く">' +
      btn('sendComment', '送る'),
  );
}
function confirmShot(failed = false) {
  const n = state.mine.length;
  sheet(
    failed ? '投稿できませんでした' : n ? '今日の記録に追加しますか？' : '今日の記録を始めますか？',
    '<p class="hint">' +
      (failed
        ? '写真はこのままです。通信を確認して、もう一度お試しください。'
        : state.scope
          ? 'この写真は友達だけに届きます。'
          : '今日すれ違った人と友達が、日本時間の今日の24時まで見られます。') +
      '</p>' +
      btn('publish', failed ? '再送する' : n ? '追加する' : '投稿する') +
      btn('dismiss', '写真に戻る', 'bare'),
  );
}
function safety(k) {
  let report = k === 'report';
  sheet(
    report ? '通報の理由' : 'ブロックしますか？',
    report
      ? '<select class="field" aria-label="通報理由">' +
          ['人が写っている', 'いやがらせ', '不快', '連絡先', '出会いの誘い', 'なりすまし', 'その他']
            .map((x) => '<option>' + x + '</option>')
            .join('') +
          '</select><p class="hint">写真とすれ違った日時を保存し、相手をブロックします。相手には通知されません。</p>' +
          btn('reportDone', '通報してブロック', 'minor red')
      : '<p class="hint">この人と今後すれ違わなくなります。相手には通知されません。</p>' +
          btn('blocked', 'ブロックする', 'minor red'),
  );
}
function show(k, save = true, keep = false) {
  if (!Object.hasOwn(catalog, k)) k = 'home';
  clearInterval(loop);
  clearTimeout(timer);

  const old = $('screen').querySelector('.scroll')?.scrollTop || 0;
  if (save && activeView !== k) historyStack.push(activeView);
  activeView = k;
  if (k === 'notice') state.read = true;
  document.querySelector('.status b').textContent = covers[state.cover]?.[1] || '18:24';
  if (k === 'settings') state.enabled = !state.pause;
  const row = catalog[k];
  $('screen').innerHTML = render(k);
  document.querySelector('.photoStrip .chosen')?.scrollIntoView({ block: 'nearest', inline: 'center' });
  if (k === 'looks') {
    document
      .querySelectorAll('.editor .picked')
      .forEach((el) => el.scrollIntoView({ block: 'nearest', inline: 'center' }));
  }
  if (keep && $('screen').querySelector('.scroll')) $('screen').querySelector('.scroll').scrollTop = old;
  $('title').textContent = $('now').textContent = row.title;
  $('note').textContent = row.note;
  $('num').textContent = row.group + '　／　' + String(names.indexOf(k) + 1).padStart(2, '0');
  $('related').innerHTML = row.next
    .map((n) => btn('jump:' + n, catalog[n].title + icon('go', 17), ''))
    .join('');
  document
    .querySelectorAll('#links button')
    .forEach((x) => x.classList.toggle('on', x.dataset.do === 'jump:' + k));
  let el = document.querySelector('#links .on');
  if (el) el.scrollIntoView({ block: 'nearest' });
  try {
    history.replaceState(null, '', '#' + k);
  } catch {}
  if (k === 'near' && !state.found)
    timer = setTimeout(() => {
      state.onlySora = state.noEncounters;
      state.found = true;
      state.noEncounters = false;
      show(k, false);
    }, 1700);
  if (k === 'reveal' && !matchMedia('(prefers-reduced-motion: reduce)').matches) {
    let i = 0;
    $('count').textContent = '0';
    loop = setInterval(() => {
      $('count').textContent = ++i;
      if (i === 4) clearInterval(loop);
    }, 185);
    $('screen').firstElementChild.addEventListener(
      'click',
      () => {
        if (activeView !== 'reveal') return;
        clearInterval(loop);
        $('count').textContent = '4';
      },
      { once: true },
    );
  }
  if (k === 'confirm' || k === 'failed') confirmShot(k === 'failed');
  if (k === 'menu') openMenu(state.selected);
  if (k === 'block' || k === 'report') safety(k);
  if (k === 'comment') openComment(1);
}
function jump(k) {
  clearTimeout(toastTimer);
  $('flash').textContent = '';
  state = initial();

  historyStack = [];
  if (['posted', 'me', 'record', 'share', 'activity', 'addPhoto', 'journal'].includes(k)) {
    state.mine = ['morning', 'coffee', 'street', 'sky'];
    state.post = state.mine.at(-1);
    state.positions.mine = 3;
    state.meta.coffee = { limited: true };
  }
  if (k === 'addPhoto') {
    state.origin = 'record';
    historyStack = ['record'];
  }
  if (k === 'paused') state.pause = true;
  if (k === 'poll') state.picture = 'coffee';
  if (k === 'home') state.positions[0] = 2;
  if (k === 'face') {
    state.scope = true;
    state.picture = 'smile';
  }
  if (k === 'textWarn') {
    state.warning = true;
    state.picture = 'street';
  }
  if (k === 'permission') state.loc = false;
  if (k === 'comment' || k === 'friendPost') state.selected = 1;
  if (Object.hasOwn(covers, k)) {
    state.cover = k;
    state.noEncounters = true;
    state.memories = k !== 'empty';

    if (k === 'empty') {
      state.requested = [];
      state.read = true;
    }
  }
  if (k === 'friendPost') state.hasFriendPost = state.noEncounters = true;
  if (k === 'looks') {
    state.picture = 'street';
    openEditor();
    historyStack = ['review'];
  }
  $('directory').classList.remove('shown');
  show(k, false);
}
function back() {
  if (!historyStack.length) return show('home', false);
  show(historyStack.pop(), false);
}
function saveIdentity(edit) {
  const name = $('name').value.trim(),
    id = $('handle').value.trim();
  if (!name) return toast('名前を入力してください');
  if (!/^[a-z0-9_.]{3,20}$/.test(id)) return toast('IDの長さと使える文字を確認してください');
  if (people.some((x) => x[0] === id)) return toast('このIDは使用済みです');
  if (edit && state.locked && state.id !== id) return toast('IDは30日後に変更できます');
  if (edit && state.id !== id) state.locked = true;
  state.id = id;
  state.name = name;
  if (edit) {
    state.pref = $('pref').value;
    back();
    toast('プロフィールを保存しました');
  } else show('age');
}
function publish() {
  const shot = 'shot-' + ++state.serial;
  state.edits ??= {};
  state.edits[shot] = { src: state.picture, edit: state.edit };
  state.meta[shot] = {
    limited: state.scope || state.picture === 'smile',
    poll: state.addPoll ? state.poll.slice() : null,
  };
  state.mine.push(shot);
  state.detail = state.post = shot;
  state.positions.mine = state.mine.length - 1;
  state.albumOwner = 'mine';
  const home =
    state.noEncounters &&
    !state.hasFriendPost &&
    !['friends', 'me', 'encounters', 'record'].includes(state.origin);
  historyStack = home ? [] : [state.origin === 'record' ? 'me' : state.origin || 'home'];
  show(home ? 'home' : 'record', false);
  toast(state.mine.length === 1 ? '今日の記録を始めました' : '今日の記録に追加しました');
}
function friendAction(a, i) {
  if (friend(i) && a !== 'remove') return toast('すでに友達です');
  if (state.out.includes(i)) return toast('申請中です');
  const accept = a === 'accept' || state.requested.includes(i),
    remove = a === 'remove';
  sheet(
    remove ? '友達をやめますか？' : accept ? '申請を承認しますか？' : '友達申請を送りますか？',
    person(i, '@' + people[i][0]) +
      '<p class="hint">' +
      (remove
        ? '相手には通知されません。'
        : '友達になると、お互いの毎日の投稿や顔の写った写真が見えるようになります。') +
      '</p>' +
      btn(
        (remove ? 'unfriend:' : accept ? 'approve:' : 'apply:') + i,
        remove ? '友達をやめる' : accept ? '友達になる' : '申請する',
      ),
  );
}
function act(raw) {
  const [a, b] = raw.split(':'),
    i = Number(b),
    s = state;
  switch (a) {
    case 'jump':
      return jump(b);
    case 'reset':
      return jump('home');
    case 'catalog':
      return $('directory').classList.toggle('shown');
    case 'dismiss':
      return dismiss();
    case 'back':
      return back();
    case 'zoom':
      return zoom(b);
    case 'friendsTab':
      historyStack = [];
      return show('friends', false);
    case 'encounters':
    case 'home':
    case 'me':
      historyStack = [];

      return show(a, false);

    case 'limit':
      return sheet(
        '写真はいつまで見られる？',
        '<p class="hint">今日すれ違った人の写真は、すれ違う前の分も、その後の追加分も、今日の24時まで見られます。日本時間の午前0時に切り替わります。</p>' +
          gap +
          '<p>友達の写真は、すれ違わない日も届きます。</p>' +
          btn('dismiss', '閉じる'),
      );
    case 'like':
      s.likes[i] = !s.likes[i];
      document.querySelectorAll('[data-do="like:' + i + '"]').forEach((el) => (el.outerHTML = love(i)));
      return;
    case 'react':
      s.selected = i;
      return sheet(
        'リアクション',
        '<div class="emoji">' +
          ['👏', '😍', '😂', '🥹', '🔥', '😮'].map((x, j) => btn('emoji:' + j, x, '')).join('') +
          '</div>',
      );
    case 'emoji':
      s.react[s.selected] = ['👏', '😍', '😂', '🥹', '🔥', '😮'][i];
      dismiss();
      document
        .querySelectorAll('[data-do="react:' + s.selected + '"]')
        .forEach((el) => (el.outerHTML = react(s.selected)));
      return;
    case 'reply':
      return openComment(i);
    case 'sendComment':
      if (!$('comment').value.trim()) return toast('コメントを入力してください');
      s.comment = $('comment').value;
      dismiss();
      return toast('コメントを送りました（デモ）');
    case 'options':
      return openMenu(i);
    case 'block':
    case 'report':
      return safety(a);
    case 'hide':
    case 'blocked':
    case 'reportDone':
      s.hide[s.selected] = true;
      historyStack = [];
      show('home', false);
      return toast(
        a === 'hide'
          ? '非表示にしました'
          : a === 'blocked'
            ? 'ブロックしました'
            : '通報とブロックが完了しました（デモ）',
      );
    case 'watch':
      s.albumOwner = b;
      return show('record');
    case 'openMine':
      s.albumOwner = 'mine';
      return show('record');
    case 'past':
      s.albumOwner = 'past';
      s.positions.past = 0;
      s.past = [b.split(',')[0]];
      s.pastDate = b.split(',')[1];
      return show('record');
    case 'slide': {
      const [who, n] = b.split('-');
      return slide(who, Number(n));
    }
    case 'removePhoto':
      return sheet(
        '選んだ写真だけを削除しますか？',
        btn('deleteDone', 'この写真を削除', 'minor red') + btn('dismiss', 'キャンセル', 'bare'),
      );
    case 'deleteDone': {
      const who = s.albumOwner,
        list = who === 'mine' ? s.mine : s.past;
      if (who === 'past') s.removed.push(s.pastDate);
      list.splice(pos(who), 1);
      s.positions[who] = Math.max(0, list.length - 1);
      s.post = s.mine.at(-1) || null;
      dismiss();
      return list.length ? show('record', false) : back();
    }
    case 'vote':
      if (s.vote < 0) s.vote = i;
      return show(activeView, false, true);
    case 'editLook':
      openEditor();
      return show('looks');
    case 'applyLook':
      return applyLook();
    case 'group':
      s.group = families[i];
      return show('looks', false);
    case 'choose':
      s.draft = { index: i, amount: i < 0 || !s.draft.amount ? 100 : s.draft.amount };
      return show('looks', false);
    case 'take':
    case 'camera':
      s.edit = defaults();
      s.origin = activeView;
      s.scope = false;
      s.warning = false;
      s.addPoll = false;
      s.picture = 'tail';
      return show('camera');
    case 'closeCam':
      return back();
    case 'retake':
      s.edit = defaults();
      return show('camera', false);
    case 'snap':
      if (s.picture === 'smile') s.scope = true;
      return show('review', false);
    case 'sample':
      s.picture = s.picture === 'tail' ? 'coffee' : 'tail';
      return show(activeView, false);
    case 'flip':
      s.picture = s.picture === 'smile' ? 'tail' : 'smile';
      return show(activeView, false);
    case 'scope':
      if (s.picture === 'smile' && s.scope) return toast('人物の写った写真は友達だけです');
      s.scope = !s.scope;
      return show(activeView, false);
    case 'poll':
      return show('poll');
    case 'savePoll': {
      let pair = [$('first').value.trim(), $('second').value.trim()];
      if (!pair[0] || !pair[1] || pair[0] === pair[1]) return toast('違う選択肢を2つ入力してください');
      s.addPoll = true;
      s.poll = pair;
      if (['review', 'addPhoto', 'face', 'textWarn'].includes(historyStack.at(-1))) historyStack.pop();
      return show('review', false);
    }
    case 'noPoll':
      s.addPoll = false;
      if (['review', 'addPhoto', 'face', 'textWarn'].includes(historyStack.at(-1))) historyStack.pop();
      return show('review', false);
    case 'confirm':
      return confirmShot();
    case 'publish':
      return publish();
    case 'detail':
      s.detail = b;
      return show('activity');
    case 'saveEdit':
    case 'saveId':
      return saveIdentity(a === 'saveEdit');
    case 'chooseAv':
      return sheet(
        'プロフィール写真',
        '<div class="btns">' +
          ['aoi', 'morning', 'cat']
            .map((v) => btn('av:' + v, avatar(v, 70), 'icon', 'この画像を使う'))
            .join('') +
          '</div>' +
          btn('av:', '外す', 'bare'),
      );
    case 'av':
      s.avatar = b;
      dismiss();
      $('screen').querySelector('.center .avatar').outerHTML = avatar(b, 84);
      return;
    case 'shareMock':
    case 'invite':
      return sheet(
        a === 'invite' ? '友達を招待' : 'シェアの確認',
        '<p class="hint">デモでは外部に送信しません。実機では共有先を選べます。</p>' +
          btn('dismiss', '完了'),
      );
    case 'find': {
      const who = people.findIndex(
        (p) => p[0] === $('query').value.toLowerCase().trim().replace(/^@/, ''),
      );
      $('result').innerHTML = [1, 2].includes(who)
        ? person(who, '@' + people[who][0], btn('request:' + who, friend(who) ? '友達' : '確認', 'hit'))
        : '<p class="hint">見つかりません。IDでの検索を許可した人だけが表示されます。</p>';
      return;
    }
    case 'accept':
    case 'remove':
    case 'request':
      return friendAction(a, i);
    case 'apply':
    case 'approve':
    case 'unfriend':
    case 'withdraw':
      s.out = s.out.filter((x) => x !== i);
      s.requested = s.requested.filter((x) => x !== i);
      s.friends = s.friends.filter((x) => x !== i);
      if (a === 'approve') s.friends.push(i);
      if (a === 'apply') s.out.push(i);
      return show('friends', false);
    case 'toggle':
      s[b] = !s[b];
      if (b === 'enabled') s.pause = !s.enabled;
      return show(activeView, false, true);
    case 'resume':
      s.pause = false;
      return show('home', false);
    case 'saveAge':
      if (2026 - Number($('year').value) < 16) return toast('16歳から利用できます');
      s.pref = $('pref').value;
      return show('location');
    case 'skip':
    case 'allow': {
      const list = onboarding[activeView];
      s[list[8]] = a === 'allow';
      if (activeView === 'notifications') {
        s.noEncounters = true;
        historyStack = [];
        return show('empty', false);
      }
      return show(list[a === 'allow' ? 6 : 7]);
    }
    case 'resend':
      return toast('デモ用コードは 246810 です');
    case 'verify':
      if ($('code').value !== '246810') return toast('コードが違います');
    case 'provider':
      if (activeView === 'link' || historyStack.includes('link')) {
        s.linked = true;
        historyStack = historyStack.slice(0, Math.max(0, historyStack.lastIndexOf('settings')));
        show('settings', false);
        return toast('ログイン方法を追加しました（デモ）');
      }
      return show('identity');
    case 'debug':
      return sheet(
        'テスト用',
        '<p class="hint">すれ違いの記録や端末のログは、このデモでは取得しません。</p>' +
          btn('dismiss', '閉じる'),
      );
    case 'adInfo':
      return sheet('広告について', '<p class="hint">表示位置を確認するための見本です。</p>');
    default:
      if (catalog[a]) show(a);
  }
}
let swipeX, swipeY;
document.addEventListener(
  'touchstart',
  (ev) => {
    swipeX = null;
    if (
      ev.target.closest('.tiles,.families,.intensity') ||
      ev.target.closest('.photoStrip') ||
      !ev.target.closest('#screen') ||
      ev.touches.length !== 1
    )
      return;
    swipeX = ev.touches[0].clientX;
    swipeY = ev.touches[0].clientY;
  },
  { passive: true },
);
document.addEventListener(
  'touchend',
  (ev) => {
    if (swipeX == null) return;
    const dx = ev.changedTouches[0].clientX - swipeX,
      dy = ev.changedTouches[0].clientY - swipeY;
    const edge = swipeX - $('screen').getBoundingClientRect().left <= 36;
    swipeX = null;
    if (edge && dx >= 72 && dx > 1.6 * Math.abs(dy)) {
      if ($('modal')) return dismiss();
      if ($('screen').querySelector('[data-do="back"],[data-do="closeCam"]')) return back();
    }
    const who = ev.target.closest('[data-album]')?.dataset.album;
    if (who && Math.abs(dx) > 45 && Math.abs(dx) > 1.5 * Math.abs(dy))
      slide(who, pos(who) + (dx < 0 ? 1 : -1));
  },
  { passive: true },
);
let tap,
  previousTap = 0;
document.addEventListener('click', (event) => {
  const p = event.target.closest('[data-picture]');
  if (p) {
    const i = +p.dataset.picture;
    if (tap && previousTap === i) {
      clearTimeout(tap);
      tap = null;
      if (!state.likes[i]) act('like:' + i);
      p.insertAdjacentHTML('beforeend', '<span class="burst">' + icon('heart', 92, true) + '</span>');
      setTimeout(() => p.querySelector('.burst')?.remove(), 860);
    } else {
      previousTap = i;
      clearTimeout(tap);
      tap = setTimeout(() => {
        tap = null;
        if (p.isConnected) zoom(p.dataset.src);
      }, 270);
    }
    return;
  }
  if (event.target.id === 'modal') return dismiss();
  const el = event.target.closest('[data-do]');
  if (el) {
    act(el.dataset.do);
  }
});
document.addEventListener('change', (e) => {
  if (e.target.id === 'hour') state.hour = Number(e.target.value);
});
document.addEventListener('keydown', (ev) => {
  const who = ev.target.closest?.('[data-album]')?.dataset.album;
  if (who && ['ArrowLeft', 'ArrowRight'].includes(ev.key)) {
    ev.preventDefault();
    slide(who, pos(who) + (ev.key === 'ArrowLeft' ? -1 : 1));
    document.querySelector('[data-album="' + who + '"] button')?.focus({ preventScroll: true });
    return;
  }
  if (ev.key === 'Escape') {
    if ($('directory').classList.contains('shown')) return act('catalog');
    return $('modal') ? dismiss() : back();
  }
  if (ev.key === 'Enter' && ev.target.id === 'query') return act('find');
  if (ev.key === 'Tab' && $('modal')) {
    let list = [...$('modal').querySelectorAll('button,select,input')],
      last = list.at(-1);
    if (ev.shiftKey && document.activeElement === list[0]) {
      ev.preventDefault();
      last.focus();
    } else if (!ev.shiftKey && document.activeElement === last) {
      ev.preventDefault();
      list[0].focus();
    }
  }
});
let counter = 0;
$('links').innerHTML = groups
  .map(
    ([h, ls]) =>
      '<b>' +
      h +
      '</b>' +
      ls
        .map(([key, title]) =>
          btn('jump:' + key, '<span>' + String(++counter).padStart(2, '0') + '</span>' + title, ''),
        )
        .join(''),
  )
  .join('');
function fit() {
  const stage = $('stage');
  $('phone').style.transform =
    'scale(' + Math.min(1.06, (stage.clientHeight - 58) / 844, (stage.clientWidth - 55) / 390) + ')';
}
window.addEventListener('resize', fit);
window.addEventListener('hashchange', () => {
  if (location.hash.slice(1) !== activeView) jump(location.hash.slice(1));
});
fit();
jump(location.hash.slice(1));
