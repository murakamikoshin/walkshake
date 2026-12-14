# Walkshake　画面構成案

**すれ違いから、はじまるSNS。**　最初に見せるのは、今日すれ違った人が撮った写真。日付が変わる仕組みは、投稿の「今日だけ」と翌朝の画面で伝えます。

![すれ違い前のホーム、フィルター、投稿後のホーム、フィード](overview.jpg)

「ホーム・すれ違い・撮る・友達・自分」の5つを下に配置。中央の「撮る」はどこから開いても、閉じると元のタブへ戻ります。詳細画面は左端から右へのスワイプにも対応しています。

[フィルターの比較画像](filters.jpg) では、同じ写真に全60種類を強さ100%でかけた例を確認できます。ブラウザ版は色や特殊効果を近似しています。実際の投稿にはiPhone上でCore Imageを使って現像した写真を使います。

## 手元で試す

[index.html](index.html) を含むこのフォルダをダウンロードし、`index.html` をブラウザで開きます。インストールは不要です。GitHub のファイル表示ではソースが開きます。

- スマホでは上部の「画面一覧」、PC では左の一覧から開始場面を選びます。PC の右側には画面の意図と関連する場面を表示します。
- アプリの中をタップすると、入力や投稿が次の画面にも引き継がれます。一覧や関連画面から選び直すと、その場面のサンプル状態に戻ります。
- URL の末尾に `#welcome` や `#tomorrow` を付けると、目的の場面から始まります。メールの確認コードは `246810`、ID検索の例は `ren` です。
- 写真・人物は紹介動画用に生成した素材です。名前・時刻・数値は表示例です。ログイン、カメラ、位置情報、付近の検出、通報、共有はすべて画面内のシミュレーションです。QRはデモ専用で、友達申請は発生しません。

単一のHTMLファイルにまとめる場合は、リポジトリのルートから実行します。Python 3の標準ライブラリのみを使います。

```sh
python3 docs/ui/pack.py /tmp/Walkshake_UI.html
```

## まず試したい操作

| 入口 | 操作 | 確認点 |
|---|---|---|
| 01 ホーム | 写真の右下「今日だけ」を押す。06 翌朝と07 友達の投稿を見比べる | 友達以外の「今日の1枚」はすれ違った日だけ。日付の境目は日本時間の朝4時。友達の写真はすれ違わない日も届く |
| 01 ホーム | 写真をダブルタップ。上の「なつ」を開いて投票する | いいねと投票の結果がその場で分かる。ストーリーは長押しで一時停止 |
| 08 今日の1枚 | シャッター → 次へ → 投稿する → 下の「撮る」 | 1日1回の確定後は自分の記録へ。次の撮影はストーリーに切り替わる |
| 12 ストーリー撮影 | 撮影 → 投票を追加 → 写真にのせる → シェアする | 「今日の1枚」とは別枠。すれ違った時点までに投稿された、投稿後24時間以内の対象を表示 |
| 14 人物の写り込み | 右上の公開範囲を押す | 人物が写った作例は友達に限定。15 文字の写り込みでは名札や住所を確認して撮り直せる |
| 21 友達 | IDで探す → ren → 確認 | すれ違っただけで友達にはならない。申請前に相手の名前とIDを確認する |
| 26 投稿メニュー | 非表示、ブロック、通報を比較する | 通報の際は保存対象と同時ブロックを実行前に示す |
| 31 はじめる | メールで続ける → 認証 → 名前 → 地域と年齢 → 許可の説明 | 「今はしない」を選んでも次へ進める。許可の再確認は設定から |
| 46 投稿に失敗 | 再送する、または写真に戻る | 通信に失敗しても撮り直さずに復帰できる |
| 40 最初のすれ違いの前 | 今日の1枚を撮る → フィルター → 完了 → 次へ → 投稿する | ホームに自分の写真が入る。友達の投稿がある日は投稿を優先 |
| 48 今日すれ違った人 | 枠のある人をタップ。左端から右にスワイプ | 投稿していない人も人数に含む。ストーリーがある人だけ開ける |
| 52 フィルター | 系統と加工を選ぶ → 強さを動かす → 写真を長押し | 「完了」で反映。「×」かプレビューの左端スワイプで編集前に戻る |

## 画面一覧とSwiftUIの対応

番号はプロトタイプの画面一覧に対応します。状態の違い、確認シート、エラーも個別に開けます。

| 範囲 | 画面と状態 | 主な対応先 |
|---|---|---|
| 01–07 今日のすれ違い | ホーム、すれ違いのまとめ、ストーリー、近くの人と、お知らせ、翌朝のホーム、友達の投稿 | [HomeView](../../App/Walkshake/Views/HomeView.swift) · [StoryViewer](../../App/Walkshake/Views/StoryViewer.swift) · [NearbyView](../../App/Walkshake/Views/NearbyView.swift) · [ShareAndReveal](../../App/Walkshake/Views/ShareAndReveal.swift) |
| 08–15 撮影と投稿 | 今日の1枚、撮影後の確認、投稿の確定、投稿済み、ストーリー撮影、投票の編集、人物の写り込み、文字の写り込み | [CameraView](../../App/Walkshake/Views/CameraView.swift) |
| 16–24 自分と友達 | 自分、プロフィール編集、投稿への反応、都道府県の図鑑、シェアカード、友達、IDで探す、自分のQR、QRを読む | [MeView](../../App/Walkshake/Views/MeView.swift) · [FriendsView](../../App/Walkshake/Views/FriendsView.swift) · [ShareAndReveal](../../App/Walkshake/Views/ShareAndReveal.swift) |
| 25–30 反応と安全 | 友達へのコメント、投稿メニュー、ブロックの確認、通報の確認、設定、ログイン方法の追加 | [Components](../../App/Walkshake/Views/Components.swift) · [SettingsView](../../App/Walkshake/Views/SettingsView.swift) · [LoginViews](../../App/Walkshake/Views/LoginViews.swift) |
| 31–39 初回体験 | はじめる、メール認証、確認コード、名前とID、地域と年齢、位置情報、閉じている間、Bluetooth、通知 | [OnboardingView](../../App/Walkshake/Views/OnboardingView.swift) · [LoginViews](../../App/Walkshake/Views/LoginViews.swift) · [PermissionViews](../../App/Walkshake/Views/PermissionViews.swift) |
| 40–47 例外と復帰 | 最初のすれ違いの前、オフライン、すれ違いを停止中、権限の確認、カメラの許可、近くの人の検出不可、投稿に失敗、スポンサー枠 | [HomeView](../../App/Walkshake/Views/HomeView.swift) · [CameraView](../../App/Walkshake/Views/CameraView.swift) · [NearbyView](../../App/Walkshake/Views/NearbyView.swift) · [PermissionViews](../../App/Walkshake/Views/PermissionViews.swift) |
| 48–52 すれ違いと自分の写真 | 今日すれ違った人、自分の今日の1枚、昼と夜のホーム、フィルター | [HomeView](../../App/Walkshake/Views/HomeView.swift) · [JournalView](../../App/Walkshake/Views/JournalView.swift) · [PhotoEditor](../../App/Walkshake/Views/PhotoEditor.swift) |

## 表示と操作の方針

- **ホーム**　黒地に4対5の写真を大きく配置。フィードがあり未投稿のときだけカメラの丸いボタンを重ねます。すれ違いと友達の投稿がともにゼロなら時間帯の表紙か自分の写真を表示します。残り時間の常時表示は省き、必要なときに「今日だけ」で境目を確認できます。
- **友達と安全**　友達の未読ストーリーは緑の枠。投稿には友達のラベルとコメント操作を表示し、色だけに頼りません。コメントは投稿者宛てです。他人の位置や移動経路は表示しません。図鑑は登録地域の集計です。
- **共有**　本人の写真と集計値を中心に構成します。すれ違った人の顔や名前、場所は共有カードに載せません。
- **操作と復帰**　主なタップ領域は44pt以上を目安にします。確認シートは閉じるボタンとEscapeに対応。動きを減らす設定では、ストーリーの自動送りと人数のカウント演出を止めます。演出音はありません。
- **基本色**　背景は `#000000`、補助面は `#18181A`、補足文は `#ABADB1`。ロゴの点と友達の枠は `#2BE36F`、いいねと注意操作は `#FF5768`。本文は端末のシステム書体を使います。

## 動画と共通のロゴ

| 用途 | ベクター | 透過PNG（1944 × 336） |
|---|---|---|
| 黒や暗い背景に白文字 | [walkshake.svg](brand/walkshake.svg) | [walkshake.png](brand/walkshake.png) |
| 白や明るい背景に黒文字 | [walkshake-ink.svg](brand/walkshake-ink.svg) | [walkshake-ink.png](brand/walkshake-ink.png) |

ロゴ全体の縦横比は486対84。文字間と緑の点の位置を保ち、外側には点の直径以上の余白をとります。SVGの文字はパスに変換済みです。文字色は白が `#FAFAFA`、黒が `#090A0B`。読み上げは「Walkshake」です。

書体は Nunito Bold（Copyright 2014 The Nunito Project Authors）です。[SIL Open Font License 1.1](https://github.com/googlefonts/nunito/blob/main/OFL.txt) と [公式FAQ 1.1〜1.1.2](https://openfontlicense.org/ofl-faq/) で、ロゴや広告での使用と、生成した図版にクレジットが不要であることを確認できます。フォントファイル自体は含めていません。名称・図形の商標確認は別途必要です。

## アプリに反映した範囲

アプリでは共通部品、下部ナビゲーション、すれ違い前のホーム、撮影後の編集、スワイプ操作をSwiftUIで実装しています。認証やすれ違いの判定は従来どおりです。

- ホームの表紙4枚は既存の紹介動画用の風景素材です。人物の作例をユーザーの投稿やアイコンとして表示することはありません。
- 「あの日の写真」は本人の今日の1枚から1週間前、1か月前、1年前を探し、該当がない場合だけ昨日を使います。日本時間朝4時が日付の境目です。サーバー更新前は直近のカレンダーだけが候補になります。
- 「今日の1枚」とストーリーは共通の[加工設定](../../App/Walkshake/Engine/PhotoLooks.swift)を使います。人物と文字の確認には加工前の画像を使います。加工は写り込みを確実に隠す機能ではありません。
- デモの画面順は [ui.js](ui.js) の `groups`、スタイルは [style.css](style.css) で管理します。設定の同期や自動テストは [開発用プレビュー](../review/README.md) を参照してください。
- iOS向けの白文字SVGは [WalkshakeWordmark.imageset](../../App/Walkshake/Assets.xcassets/WalkshakeWordmark.imageset/) に収録しています。
