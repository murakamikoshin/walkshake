# Walkshake の画面確認

開発用の画面カタログです。普段の確認には [オフライン版](../ui/) だけで十分です。このディレクトリとビルド出力はアプリに含めません。

## 実行

Node.js 24 と Python 3 を使います。このディレクトリで実行します。

```sh
npm ci --ignore-scripts
npx playwright install chromium
npm run check
npm run dev
```

- Storybook の Walkshake からホーム、今日の記録、カメラ、すれ違いを選べます。画面一覧には実際のデモから取得した画面数とグループを表示します。プレビュー内での操作はサンプル状態だけを変更します。
- 確認順はつまみのドラッグか、スペースキー、上下矢印、スペースキーで変更できます。保存や外部への送信は行いません。
- `npm run build` はローカルでの確認用です。`npm run check` はブラウザの表示、画面遷移、加工、投稿のデモを検証します。`CHROMIUM_PATH` で使用するChromiumを指定できます。
- `python3 export.py` はSwiftの配色からPenpot用の [tokens.json](tokens.json) を出力し、加工設定から [looks.js](../ui/looks.js) を更新します。Penpotへの接続は不要です。`npm run boards` は画面とフィルターの比較画像を更新します。
- 単一HTMLの確認には `python3 ../ui/pack.py /tmp/walkshake.html` の実行後に `npm run check -- /tmp/walkshake.html` を使います。

## 採用範囲

- iOS は既存のSwiftUI、Core Image、Visionと既存のロゴ・アイコンで実装しています。撮影後の編集はオリジナルを保持し、確定したプレビューだけを投稿処理に渡します。
- 開発用画面はReact、Storybook、Tailwind CSS、Radix Dialog、Floating UI、Lucide、Motion、Sonner、dnd kit、Rechartsを使います。Playwrightは画面テストに使います。依存バージョンは [package-lock.json](package-lock.json) に固定しています。
- shadcn/uiのボタン、Magic UIの数値表示を参考にした部品とアイコンのライセンスは [NOTICE.md](NOTICE.md) にあります。有料テンプレートは含みません。開発用の依存物をまとめて再配布する場合は個々のライセンス表記を同梱してください。

## iPhoneでの確認項目

- 最初の1枚と2枚目以降の両方で、色、範囲、投稿後の向き、公開範囲を確認。人物や文字の確認が終わるまで投稿できないこと、人物の検出前後で選んだ公開範囲が維持されることを確認。
- 長押し、連続選択、スライダー、キャンセル、撮り直し、投稿失敗からの再送。特殊効果や夜景の処理時間とメモリ使用量を実機で確認。
- 左端操作と、縦スクロール、ズーム、写真のページ送り、加工の横スクロールが干渉しないこと。VoiceOver、文字サイズ、視差効果を減らす設定でも主要操作を確認。
