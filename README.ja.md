<img align="right" src="docs/icon.png" width="88" alt="Clip Babel">

# Clip Babel

**Mac のメニューバーから使える、完全ローカルの日英翻訳アプリ。**

[Mac 版をダウンロード](https://github.com/hoppiece/ClipBabel/releases/latest/download/ClipBabel-macOS-arm64.zip) · [Releases](https://github.com/hoppiece/ClipBabel/releases/latest) · [English](README.md)

文章をコピーしてメニューバーの **あ / A** をクリックするだけ。ウインドウへの直接入力にも対応します。Apple シリコン上で [PLaMo 3 Translate](https://huggingface.co/pfnet/plamo-3-translate-2b-GGUF) をローカル実行し、本体アプリはネットワーク権限を持たないため、原文も訳文も Mac の外へ一切送信されません。

![京都の旅程メモから英文を順にコピーして、メニューバーで日本語訳を確認する様子](docs/clipboard-ja.gif)

## 特長

- **メニューバー＆ウインドウ**: コピーした文章をメニューバーですぐ確認（`Return` で訳文をコピーして閉じる）。長文や編集はウインドウで直接入力できます（`⌘Return` で翻訳、**最前面に表示**にも対応）。
- **選べる翻訳タイミング**: メニューを開いたときに翻訳（初期設定）、コピーするたびに自動翻訳（**コピー時に翻訳**）、手動トリガーの 3 通りから選べます。
- **日英自動判定＆長文対応**: 日本語・英語の翻訳方向を自動判定（言語の固定も可）。最大 50,000 文字の長文も自動分割して翻訳します。
- **徹底したプライバシー設計**: 本体アプリはネットワーク権限なしのサンドボックスで動作し、翻訳履歴を保存しません。パスワード管理アプリなどの機密・一時項目も自動で除外します。
- **省メモリ設計**: 60 秒間操作がないときやメモリ不足時にモデルを自動解放。常駐メモリと生成速度もリアルタイム表示します。
- **2B / 8B モデルを切り替え**: 標準の高速な **PLaMo 3 Translate 2B**（約 1.8 GB）に加え、設定から **8B（試験版）**（約 5.3 GB）を追加できます。

## インストール

**動作環境:** Apple シリコン搭載 Mac、macOS 15 以降（アプリとモデルの初回ダウンロード時のみインターネット接続が必要）

1. [ClipBabel-macOS-arm64.zip](https://github.com/hoppiece/ClipBabel/releases/latest/download/ClipBabel-macOS-arm64.zip) をダウンロードして展開し、**Clip Babel.app** を「アプリケーション」へ移動します。
2. アプリを開きます。配布版はアドホック署名（Apple 未公証）のため、警告が出た場合は「システム設定」→「プライバシーとセキュリティ」→「このまま開く」から許可してください（[Apple の案内](https://support.apple.com/ja-jp/102445)）。
3. 初回起動時に [PLaMo コミュニティライセンス](https://plamo.preferredai.jp/info/plamo-community-license-ja)を確認・同意して、2B モデル（1.81 GB）をダウンロードします。

<details>
<summary>ダウンロードの検証（SHA-256 / GitHub Attestation）</summary>

[SHA-256 ファイル](https://github.com/hoppiece/ClipBabel/releases/latest/download/ClipBabel-macOS-arm64.zip.sha256)を同じフォルダに保存して検証できます。

```sh
cd ~/Downloads
shasum -a 256 -c ClipBabel-macOS-arm64.zip.sha256
```

[GitHub CLI](https://cli.github.com/manual/gh_attestation_verify) で GitHub Actions によるビルド証明も確認できます（未ログインの場合は先に `gh auth login` を実行し、`v1.0.3` をダウンロードしたタグに置き換えてください）。

```sh
gh attestation verify ClipBabel-macOS-arm64.zip --repo hoppiece/ClipBabel \
  --signer-workflow hoppiece/ClipBabel/.github/workflows/ci.yml \
  --source-ref refs/tags/v1.0.3
```

</details>

<details>
<summary>ソースからビルド / アップデート</summary>

macOS 15.4 以降の SDK を含む Xcode Command Line Tools（`xcode-select --install`）と約 1 GB の作業領域が必要です。初回ビルド時に `llama.cpp` を取得し、`~/Applications` にインストールします。

```sh
git clone https://github.com/hoppiece/ClipBabel.git
cd ClipBabel
make install
open "$HOME/Applications/Clip Babel.app"
```

**アップデート:** Clip Babel を終了してから更新してください（モデルと設定は引き継がれます）。ZIP 版は最新の **Clip Babel.app** で上書き、ソース版は `git pull --ff-only && make install` を実行します。

</details>

## 使い方

- **メニューバー**: テキストをコピーして **あ / A** をクリックし、`Return`（または **訳文をコピー**）で訳文をコピーして閉じます。長文は **ウインドウで開く** で確認できます。終了はアイコンを右クリックします。
- **ウインドウ**: **原文**に入力・ペーストして `⌘Return` で翻訳、`Esc` で中止できます。編集中の下書きはコピー操作で上書きされず、**下書きに戻る**から再開できます。
- **設定（`⌘,`）**: **コピー時に翻訳**／**メニューを開いたときに翻訳**、**表示言語**（システム／日本語／English）、**最前面に表示**、**文字数の上限**（初期値 30,000・最大 50,000 字／2 MiB 上限）、**8B** モデルの追加を設定できます。グローバルショートカットは登録しません。

![入力した英文と日本語訳を上下に表示する翻訳ウインドウ](docs/window-ja.png)

## モデル

| PLaMo 3 Translate（`Q4_K_M`） | 推奨メモリ | ダウンロード容量 |
| --- | --- | --- |
| [2B](https://huggingface.co/pfnet/plamo-3-translate-2b-GGUF)（標準） | 8 GB 以上 | 1.81 GB |
| [8B](https://huggingface.co/pfnet/plamo-3-translate-8b-GGUF)（試験版・追加） | 16 GB 以上 | 5.28 GB |

**設定 → PLaMo 3 Translate** から **8B（試験版）** を追加でき、いつでも 2B と切り替えられます。8B を追加しても 2B はディスクに残り（合計 7.09 GB）、メモリには選択中のモデルのみ読み込みます。

## プライバシーとライセンス

翻訳はすべて Mac 内で完結します。本体アプリはネットワーク権限のないサンドボックスで動作し、翻訳履歴をディスクに保存しません。モデルの取得と SHA-256 検証は独立した XPC ヘルパーが行い、クリップボードや原文のデータは一切渡されません。

Clip Babel 本体のライセンスは [Apache 2.0](LICENSE) です。モデルと `llama.cpp` には[別の利用条件](THIRD_PARTY_NOTICES.md)が適用されます。開発・テスト手順は [CONTRIBUTING.md](CONTRIBUTING.md) をご覧ください。

Built with PLaMo
