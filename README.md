# NEON STRIKE（ネオン・ストライク）

夜のネオン街で戦う、5対5のチームFPS。PC（Windows）とAndroidで遊べます。

**ダウンロードサイト：https://futari-voice.github.io/neon-strike/**

- 武器：アサルト・ショットガン・スナイパー・ナイフ（武器ごとにスキンをえらべる・10種類）
- オフライン：ロボット兵と対戦（てきの強さ3段階）
- オンライン：野良マッチ（クイックマッチ）・フレンド（フレンドコードで追加・招待・参加）
- パーティ：フレンドを最大5人のパーティに招待。リーダーが PLAY を押すと、全員同じチームで対戦

## ファイルの置き場所

| フォルダ | 中身 |
| --- | --- |
| `game/` | ゲーム本体（Godot 4.5） |
| `server/` | オンライン用サーバー（Cloudflare Workers・無料プランで動く） |
| `tools/` | 武器・マップ・音を作るスクリプト（Blender / Python） |
| `.github/workflows/build.yml` | EXE と APK を自動で作るしくみ |

## EXE と APK のダウンロード・自動アップデート

GitHub の **Actions** が自動で作って、**Releases** と **ダウンロードサイト** に置きます。
`main` にファイルを置く（push する）たびに、次のことが自動で起きます。

1. 版の番号が 1つ ふえる（`v1.0.<ビルド番号>`）
2. Windows の `.exe` と Android の `.apk` ができて、Releases に置かれる
3. ダウンロードサイト（`site/` フォルダ）が さいしんの版に かわる
4. ゲームを ひらくと、新しい版が あるか しらべて ロビーで おしらせ
   - Windows：「いますぐ アップデート」で 自動ダウンロード → 入れかえ → 再起動
   - Android：新しい apk のダウンロードが はじまる

いくつかの ファイルを 続けて置くときは、さいご以外の コミットの名前に `[skip ci]` をつけると、むだなビルドを とばせます。

### サイトを 公開する（はじめの1回だけ）

このリポジトリの **Settings → Pages → Build and deployment → Source** を **GitHub Actions** にします。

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
- 効果音：CC0 の録音（Freesound / Kenney）を `tools/make_sfx.py` で加工
- BGM：オリジナル曲を GeneralUser GS 音源で演奏（`tools/make_music.py`）。くわしくは `game/audio/CREDITS.md`
