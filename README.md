# NEON STRIKE（ネオン・ストライク）

夜のネオン街で戦う、5対5のチームFPS。PC（Windows）とAndroidで遊べます。

- 武器：アサルト・ショットガン・スナイパー・ナイフ（武器ごとにスキンをえらべる・10種類）
- オフライン：ロボット兵と対戦（てきの強さ3段階）
- オンライン：野良マッチ（クイックマッチ）・フレンド（フレンドコードで追加・招待・参加）

## ファイルの置き場所

| フォルダ | 中身 |
| --- | --- |
| `game/` | ゲーム本体（Godot 4.5） |
| `server/` | オンライン用サーバー（Cloudflare Workers・無料プランで動く） |
| `tools/` | 武器・マップ・音を作るスクリプト（Blender / Python） |
| `.github/workflows/build.yml` | EXE と APK を自動で作るしくみ |

## EXE と APK のダウンロード

GitHub の **Actions** が自動で作って、**Releases** に置きます。
`main` にファイルを置く（push する）たびに、新しいビルドができます。

## オンラインを使えるようにする（はじめの1回だけ）

1. Cloudflare（クラウドフレア）の無料アカウントを作る
2. Cloudflare で API トークンを作る（「Edit Cloudflare Workers」のテンプレート）
3. GitHub のこのリポジトリの **Settings → Secrets and variables → Actions** に、次の2つを登録する
   - `CLOUDFLARE_API_TOKEN` … 作ったトークン
   - `CLOUDFLARE_ACCOUNT_ID` … Cloudflare のアカウントID
4. Actions をもう一度動かすと、サーバーが置かれて、ゲームに自動でつながります

## スマホのアップデートを上書きできるようにする（あとでOK）

署名キーを登録すると、新しいAPKを上書きインストールできます。
`ANDROID_KEYSTORE_B64`（キーをbase64にしたもの）と `ANDROID_KEYSTORE_PASS` を Secrets に登録します。

## フォント・音

- フォント：Orbitron / Dela Gothic One / M PLUS 1p（SIL Open Font License）
- BGM・効果音：`tools/gen_audio.py` でプログラム合成したオリジナル
