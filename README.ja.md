<img align="right" src="docs/icon.png" width="96" alt="Clip Babel">

# Clip Babel

[Mac 版をダウンロード](https://github.com/hoppiece/ClipBabel/releases/latest/download/ClipBabel-macOS-arm64.zip) · [GitHub Releases](https://github.com/hoppiece/ClipBabel/releases/latest) · [English](README.md)

Clip Babel は、Mac 上で日本語と英語を翻訳するアプリです。文章をコピーしてメニューバーの **あ / A** をクリックするか、ウインドウに直接入力して翻訳できます。原文や訳文を外部に送信しません。

![京都の旅程メモから英文を順にコピーして、メニューバーで日本語訳を確認する様子](docs/clipboard-ja.gif)

## システム要件

- Apple シリコン搭載の Mac、macOS 15 以降
- アプリやモデルのダウンロードにはインターネット接続が必要です。取得後はオフラインで翻訳できます。

| PLaMo 3 Translate | 推奨メモリ | ダウンロード容量 | モデルの合計容量 |
| --- | --- | --- | --- |
| [2B](https://huggingface.co/pfnet/plamo-3-translate-2b-GGUF)（標準） | 8 GB 以上 | 1.81 GB | 1.81 GB |
| [8B](https://huggingface.co/pfnet/plamo-3-translate-8b-GGUF)（試験版・追加） | 16 GB 以上 | 5.28 GB | 7.09 GB |

どちらも Q4_K_M 版です。8B を追加しても 2B はディスクに残り、推論時は選択中のモデルだけを読み込みます。メモリの推奨値は目安です。長い文章やほかのアプリの使用状況によって必要量は変わります。

## インストール

### ZIP からインストール

1. [ClipBabel-macOS-arm64.zip](https://github.com/hoppiece/ClipBabel/releases/latest/download/ClipBabel-macOS-arm64.zip) と [SHA-256 ファイル](https://github.com/hoppiece/ClipBabel/releases/latest/download/ClipBabel-macOS-arm64.zip.sha256)を同じフォルダにダウンロードします。Xcode は不要です。
2. 「ターミナル」で次のコマンドを実行します。保存先が異なる場合はフォルダ名を変更してください。結果が `OK` の場合のみ次に進みます。

   ```sh
   cd ~/Downloads
   shasum -a 256 -c ClipBabel-macOS-arm64.zip.sha256
   ```

3. v1.0.1 以降は [GitHub CLI](https://cli.github.com/manual/gh_attestation_verify) で、指定したタグの ZIP が Clip Babel の GitHub Actions ワークフローで作成されたことも確認できます。GitHub CLI にログインしていない場合は、先に `gh auth login` を実行してください。`v1.0.3` をダウンロードしたリリースのタグに置き換えてください。

   ```sh
   gh attestation verify ClipBabel-macOS-arm64.zip --repo hoppiece/ClipBabel \
     --signer-workflow hoppiece/ClipBabel/.github/workflows/ci.yml \
     --source-ref refs/tags/v1.0.3
   ```

4. ZIP をダブルクリックして展開し、**Clip Babel.app** を「アプリケーション」に移して開きます。

配布版はアドホック署名で、Apple の公証を受けていません。開発元を確認できないという警告が出た場合は、配布元を信頼できる場合に限り、[Apple の案内](https://support.apple.com/ja-jp/102445)に沿って「システム設定」→「プライバシーとセキュリティ」→「このまま開く」を選びます。

### ソースからビルド

macOS 15.4 以降の SDK を含む Xcode Command Line Tools と、モデルとは別に約 1 GB の作業用空き容量が必要です。

1. Command Line Tools が未インストールの場合は、「ターミナル」で `xcode-select --install` を実行し、画面の案内に従ってインストールします。
2. 「ターミナル」でソースコードを保存したいフォルダに移動し、次のコマンドを順番に実行します。

   ```sh
   git clone https://github.com/hoppiece/ClipBabel.git
   cd ClipBabel
   make install
   open "$HOME/Applications/Clip Babel.app"
   ```

   初回のビルドでは GitHub から llama.cpp を取得します。アプリはお使いの Mac でビルド・署名され、ホームフォルダ内の「アプリケーション」に入ります。

### 初回起動

1. コピーするたびにバックグラウンドで翻訳したい場合は **「コピー時に翻訳」** をオンにします。初期設定ではオフです。
2. [PLaMo コミュニティライセンス](https://plamo.preferredai.jp/info/plamo-community-license-ja)をブラウザで確認し、同意する場合は「モデルの利用条件に同意します」にチェックを入れて **「ダウンロード」** をクリックします。PFN が Hugging Face で配布する 2B モデルをダウンロードして検証します。

通信切断やアプリ終了後にダウンロードを再試行すると、サーバーが対応していれば続きから再開します。ダウンロード中に「キャンセル」を押すと、途中まで取得したファイルは削除されます。

## ウインドウで入力して翻訳する

**「原文」** に文章を入力するか、⌘V でペーストします。改行には Return が使えます。入力が終わったら **「翻訳」** をクリックするか、**⌘Return** を押します。原文を編集すると、新しい訳文が表示され始めるまで前の訳文が薄く表示されます。

原文を編集すると、別の文章をコピーしても下書きは残ります。メニューの **「ウインドウで開く」** でコピーした文章を表示したあと、**「下書きに戻る」** で編集を再開できます。下書きは 1 件だけ保持され、別の原文を編集するか、アプリを終了すると消えます。

![入力した英文と日本語訳を上下に表示する翻訳ウインドウ](docs/window-ja.png)

## メニューバーで翻訳する

1. ほかのアプリで文章を選択してコピーします。試しに **Let’s meet at the station tomorrow morning.** をコピーしてみてください。
2. メニューバーの **あ / A** をクリックします。翻訳中はアイコンの周りのリングが回ります。**「日英自動」** では英語を日本語に、日本語を英語に訳します。翻訳先を固定するには「日本語」か「英語」を選びます。
3. 訳文を使うには **「訳文をコピー」** をクリックするか、メニュー内で **Return** を押し、使いたい場所にペーストします。訳文を読むだけなら、クリップボードには原文が残ります。

長文を読むときは **「ウインドウで開く」** を選びます。メニューと同じ訳文が表示されます。資料と見比べる場合は、設定で **「最前面に表示」** をオンにすると便利です。ウインドウを閉じてもアプリは動作します。終了するには、メニューバーのアイコンを右クリックして「Clip Babel を終了」を選びます。

### 翻訳のタイミングを選ぶ

メニューまたはウインドウの歯車アイコンから **「設定」** を開きます。

| 使い方 | 設定 |
| --- | --- |
| 必要なときだけメニューを開いて訳す | 「メニューを開いたときに翻訳」をオン、「コピー時に翻訳」をオフにします。初期設定はこの組み合わせです。 |
| 文章を次々にコピーして訳す | 「コピー時に翻訳」をオンにします。翻訳中に次の文章をコピーすると、新しい文章に切り替わります。Clip Babel でコピーした訳文は自動で再翻訳されません。 |
| ボタンを押したときだけ訳す | 両方をオフにします。「クリップボードを翻訳」または再読み込みボタンを押すと、その時点の内容を翻訳します。 |

「表示言語」でアプリの表示を日本語・英語に切り替えられます。翻訳先の言語は変わりません。ほかのアプリで使うキーと競合するグローバルショートカットは登録しません。

## 8B を追加して切り替える

1. 2B のセットアップ後、**「設定」→「PLaMo 3 Translate」** で **「8B（試験版）」** の **「追加…」** をクリックします。
2. モデルの利用条件を確認し、同意する場合はチェックを入れて **「ダウンロード」** をクリックします。ダウンロード中も 2B で翻訳できます。
3. 検証が終わったら **「翻訳モデル」** で **「8B（試験版）」** を選びます。同じメニューからいつでも 2B に戻せます。選択は次回起動時にも反映されます。

8B の検証に失敗した場合は 2B で翻訳できます。設定から 8B のダウンロードを再試行してください。

## 訳文が表示されないとき

- 画像やファイル、機密・一時データとして指定された項目は対象外です。文章を選択してコピーしてください。「コピー時に翻訳」をオンにする前のコピー内容は、再読み込みボタンで翻訳できます。
- 「文字数の上限」は初期設定で 30,000 字です。設定で最大 50,000 字まで増やすか、文章を分けてコピーしてください。文字数にかかわらず、2 MiB を超えるテキストは読み込みません。
- 60 秒間翻訳しないときや Mac のメモリが不足したときは、モデルをメモリから解放します。次の翻訳では、モデルの再読み込みに少し時間がかかることがあります。翻訳中に **Esc** を押すと中止できます。

## アップデート

Clip Babel を終了してから、インストール方法に合わせて更新します。取得済みのモデルと設定は引き継がれます。

- **ZIP 版** は [最新版](https://github.com/hoppiece/ClipBabel/releases/latest/download/ClipBabel-macOS-arm64.zip) と [SHA-256 ファイル](https://github.com/hoppiece/ClipBabel/releases/latest/download/ClipBabel-macOS-arm64.zip.sha256) をダウンロードして検証し、展開したアプリで以前のアプリを置き換えます。
- **ソース版** は `ClipBabel` フォルダで `git pull --ff-only && make install` を実行します。

## プライバシーとライセンス

翻訳は Mac 内で行います。下書きと現在の訳文はメモリ上に保持し、翻訳履歴は保存しません。モデルの取得は別のプロセスが担当し、クリップボードの内容は渡されません。

Clip Babel の実装には [Apache 2.0](LICENSE) が適用されます。モデルと llama.cpp の[利用条件](THIRD_PARTY_NOTICES.md)は別です。開発者向けの手順は [CONTRIBUTING.md](CONTRIBUTING.md) をご覧ください。

Built with PLaMo
