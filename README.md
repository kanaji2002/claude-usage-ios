# Claude Usage

Claude Code の `/usage` の値を、Mac のデスクトップに常時表示する Swift 製アプリです（macOS 13 以降）。

- **5時間**: 現在のセッション（5時間枠）の使用率
- **週**: 全モデル合計の週間使用率
- 10分ごとに自動更新（起動時とスリープ復帰時にも更新）
- メニューバーにも `5時間 / 週` の順で表示

`/usage` が返すのはトークン数ではなく、プランの上限に対する割合（%）です。「1日」の枠はなく、短いほうの枠は5時間単位です。

## インストール

必要なもの: Claude Code（Pro / Max などのサブスクでログイン済み）と、Xcode または Command Line Tools（`xcode-select --install`）。

```sh
git clone https://github.com/kanaji2002/claude-usage-ios.git
cd claude-usage-ios
./scripts/build.sh --install
```

`~/Applications/ClaudeUsage.app` に入り、そのまま起動します。

## 使い方

- 移動: パネルをドラッグ（位置は記憶されます）
- メニュー: メニューバーのアイコンをクリック、またはパネルを右クリック
  - 今すぐ更新 / 常に手前に表示 / ログイン時に起動 / claude の場所を選択 / 終了

通常は他のウインドウの後ろ、デスクトップの上に表示されます。

## 仕組み

10分ごとに `claude -p /usage --output-format json` を実行し、結果を読み取ります。モデルは呼ばれないため、トークンは消費しません。認証情報を扱うのは Claude Code だけで、このアプリは読み取りません。

## うまく表示されないとき

| 表示 | 対処 |
| --- | --- |
| claude コマンドが見つかりません | `which claude` で場所を確認し、メニューの「claude の場所を選択…」で指定 |
| サブスクでのログインが必要です | ターミナルで `claude` を起動し、`/login` でサブスクのアカウントにログイン |
| その他 | ターミナルで `claude -p "/usage"` を実行して出力を確認。古い場合は `claude update` |

更新間隔は `Sources/ClaudeUsage/UsageStore.swift` の `interval` で変更できます。

## 開発

```sh
swift test                                        # Xcode が必要
swift run ClaudeUsage --preview preview.png       # サンプル値の表示を画像に書き出す
```
