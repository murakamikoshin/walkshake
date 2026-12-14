# Walkshake

すれ違い通信の懐かしさを、iPhoneのSNSに。

画面の正本は Claude のアーティファクト「Walkshake 画面試作」、仕様の正本は Claude Doc「すれ違いアプリ（仮）企画仕様書」。

[紹介動画に合わせたUI案とロゴ](docs/ui/README.md) には、ブラウザで試せる52の画面・状態と、白文字・黒文字のロゴ素材をまとめています。[フィルター60種類の比較](docs/ui/filters.jpg) と [開発用プレビュー・テスト](docs/review/README.md) もあります。

## 0.1（実機テスト版）でやること

一番確かめたいのは「本当にすれ違いが起きるか」。画面は試作どおりのホームと「近くの人と」と、確認用のログだけ。

すれ違いの判定は3つ（サーバーが両方の側に記録する）：

| 判定 | 仕組み | 確かめたいこと |
|---|---|---|
| Bluetooth | 合図を出し続け、まわりの合図を見つけたら一瞬つないで相手の合言葉（15分ごとに変わる）を読む | アプリが裏・画面オフ・ポケットの中で、どのくらい拾えるか |
| 同じ場所 | 位置を約150m四方のマス目にして送り、前後5分で同じかとなりのマス目にいた人どうしを照合 | 省電力（大きく動いたときだけ）と高精度（50mごと）で、拾える数と電池の差 |
| 近くの人と | 画面を開いている間、MultipeerConnectivity で近くの人を探して即すれ違う | 見つかるまで何秒か |

## テストのしかた

1. 2台の iPhone（別々の Apple ID）に TestFlight で入れる。位置情報は「常に」にする。
2. 2台を別々のポケットに入れて、すれ違う・同じ電車に乗る・同じ店に入る、などをする。
3. 「自分」タブのログで、いつ・何で拾えたかを見る。ログは右上の共有ボタンで送れる。

## 中身

- `App/Walkshake/` — SwiftUI のアプリ（XcodeGen の `project.yml` から作る）
  - `Engine/BLEEngine.swift` Bluetooth / `LocationEngine.swift` 位置 / `NearbyEngine.swift` 近くの人と / `API.swift` サーバー
  - `Model/AppModel.swift` 全体の状態
  - `Views/` 画面
- `server/` — Cloudflare Worker + D1（`schema.sql` / `src/index.js`）。位置そのものは持たず、マス目と時刻だけを1日で消す
- `.github/workflows/`
  - `build.yml` 鍵なしでビルドが通るか確かめる（main に push）
  - `testflight.yml` TestFlight へ送る（手動、または testflight ブランチに push）。Secrets: `ASC_KEY_ID` / `ASC_ISSUER_ID` / `ASC_KEY_P8_BASE64`
  - `server.yml` サーバーを出す。Secrets: `CLOUDFLARE_API_TOKEN` / `CLOUDFLARE_ACCOUNT_ID`

## サーバーの API

- `POST /v1/register {uid, name}`
- `POST /v1/token {uid, token}` — Bluetoothで読ませる合言葉を登録
- `POST /v1/seen {uid, token, t, rssi}` — Bluetoothで読めた合言葉
- `POST /v1/area {uid, cell, t}` — マス目（geohash 7桁）
- `POST /v1/met {uid, other, t}` — 近くの人とで見つけた相手
- `GET /v1/encounters?uid=&day=YYYY-MM-DD` — 今日すれ違った人（日付は日本時間の午前0時で区切る）

## 今日の記録

- [画面と操作](docs/ui/README.md) · [プレビューとテスト](docs/review/README.md)
- すれ違いと写真の対象日は日本時間の午前0時から次の午前0時の直前まで。すれ違いの前後を問わず当日分を表示し、友達にはすれ違いがなくても当日分を表示します。公開範囲は写真ごとに判定します。翌日も本人は自分の記録を振り返れます。
- 新版のアプリは `GET /v1/home?albums=1`、`GET /v1/me?albums=1` と `POST /v1/album/photo` を使います。先にサーバーを更新してください。新しい写真の取得にはユーザーIDと認証ヘッダーが必要です。投稿は撮影ごとのIDで重複を防ぎます。日付変更時は投稿先を再確認します。
- 保存済みの旧投稿とすれ違いの日付は書き換えません。旧版の1枚は同日の記録に含め、旧ストーリーは新版の一覧には含めません。旧版のアプリには追加した写真が表示されません。
