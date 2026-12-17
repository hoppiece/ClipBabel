<img align="right" src="docs/icon.png" width="88" alt="Clip Babel">

# Clip Babel

[ダウンロード](https://github.com/hoppiece/ClipBabel/releases/latest/download/ClipBabel-macOS-arm64.zip) · [Releases](https://github.com/hoppiece/ClipBabel/releases/latest) · [English](README.md)

クリップボードのテキストを Mac 内で日英翻訳し、メニューバーからそのまま確認できる macOS アプリです。

テキストをコピーしてメニューバーの **あ / A** をクリックすると、外部へ送信せずその場でローカル翻訳が始まり、訳文を確認できます。

![京都の旅程メモから英文を順にコピーして、メニューバーで日本語訳を確認する様子](docs/clipboard-ja.gif)

## 仕組みとプライバシー

- **完全ローカル動作**: Apple シリコン上で `llama.cpp` と [PLaMo 3 Translate](https://huggingface.co/pfnet/plamo-3-translate-2b-GGUF)（`Q4_K_M`）を実行します。モデル取得後はオフラインで動作します。
- **本体にネットワーク権限なし**: アプリ本体は App Sandbox を有効にし、`com.apple.security.network.client` 権限を持っていません。モデルのダウンロードは別の XPC サービスに分離されており、モデル ID と書き込み専用ファイルハンドルのみを受け取るため、クリップボードや原文は渡されません。ダウンロード後のファイルは本体側で SHA-256 を検証します。
- **履歴を保存しない**: 原文・訳文はメモリ上にのみ保持し、ディスクには保存しません。機密・一時データ指定（`ConcealedType` / `TransientType`）のクリップボード項目は読み込みをスキップします。
- **待機時はモデルを解放**: 60 秒間使われない場合や macOS のメモリ逼迫通知を受けると、モデルをメモリから解放します。

## インストール

動作環境: Apple シリコン搭載 Mac、macOS 15 以降

1. [ClipBabel-macOS-arm64.zip](https://github.com/hoppiece/ClipBabel/releases/latest/download/ClipBabel-macOS-arm64.zip) を展開し、**Clip Babel.app** を「アプリケーション」へ移動して開きます。
   アドホック署名版（Apple 未公証）のため、警告が出た場合は「システム設定」→「プライバシーとセキュリティ」→「このまま開く」で許可します（[Apple の案内](https://support.apple.com/ja-jp/102445)）。
2. 初回起動時に [PLaMo コミュニティライセンス](https://plamo.preferredai.jp/info/plamo-community-license-ja)に同意すると、標準の 2B モデル（1.81 GB）をダウンロードします。

<details>
<summary>ダウンロードの検証（SHA-256 / GitHub Attestation）</summary>

[SHA-256 ファイル](https://github.com/hoppiece/ClipBabel/releases/latest/download/ClipBabel-macOS-arm64.zip.sha256)を同じフォルダに置いて検証できます。

```sh
cd ~/Downloads
shasum -a 256 -c ClipBabel-macOS-arm64.zip.sha256
```

[GitHub CLI](https://cli.github.com/manual/gh_attestation_verify)（要 `gh auth login`）でビルド証明も確認できます。`v1.0.3` は対象のタグに置き換えてください。

```sh
gh attestation verify ClipBabel-macOS-arm64.zip --repo hoppiece/ClipBabel \
  --signer-workflow hoppiece/ClipBabel/.github/workflows/ci.yml \
  --source-ref refs/tags/v1.0.3
```

</details>

<details>
<summary>ソースからビルド / アップデート</summary>

macOS 15.4 以降の SDK を含む Xcode Command Line Tools（`xcode-select --install`）と約 1 GB の作業領域が必要です。

```sh
git clone https://github.com/hoppiece/ClipBabel.git
cd ClipBabel
make install
open "$HOME/Applications/Clip Babel.app"
```

アップデート時はアプリを終了し、ZIP 版は **Clip Babel.app** を置き換え、ソース版は `git pull --ff-only && make install` を実行します（モデルと設定は保持されます）。

</details>

## 使い方

- **メニューバー**: テキストをコピーして **あ / A** をクリックすると、日英自動判定で翻訳されます（出力言語の固定も可）。`Return` で訳文をコピーして閉じます。長文は **ウインドウで開く** から確認できます。
- **ウインドウ**: 直接入力・ペーストして `⌘Return` で翻訳、`Esc` で中止できます。編集中の下書きはクリップボードの翻訳とは別に保持されます。
- **設定（`⌘,`）**: 翻訳タイミング（メニューを開いたとき / コピー時に自動 / 手動）、最前面に表示、表示言語（日本語 / English）、文字数上限（初期値 30,000・最大 50,000 字、2 MiB まで）を変更できます。グローバルショートカットは登録しません。

![入力した英文と日本語訳を上下に表示する翻訳ウインドウ](docs/window-ja.png)

## モデル

| モデル（`Q4_K_M`） | 推奨メモリ | 容量 |
| --- | --- | --- |
| [PLaMo 3 Translate 2B](https://huggingface.co/pfnet/plamo-3-translate-2b-GGUF)（標準） | 8 GB 以上 | 1.81 GB |
| [PLaMo 3 Translate 8B](https://huggingface.co/pfnet/plamo-3-translate-8b-GGUF)（試験版・設定から追加） | 16 GB 以上 | 5.28 GB |

8B を追加しても 2B はディスクに残ります（合計 7.09 GB）。メモリには選択中のモデルだけを読み込みます。

## ライセンス

本体コードは [Apache 2.0](LICENSE) です。モデルおよび `llama.cpp` の利用条件は [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)、開発手順は [CONTRIBUTING.md](CONTRIBUTING.md) を参照してください。
