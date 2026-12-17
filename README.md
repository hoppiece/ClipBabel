<img align="right" src="docs/icon.png" width="96" alt="Clip Babel">

# Clip Babel

[Download for Mac](https://github.com/hoppiece/ClipBabel/releases/latest/download/ClipBabel-macOS-arm64.zip) · [GitHub Releases](https://github.com/hoppiece/ClipBabel/releases/latest) · [日本語](README.ja.md)

Translate Japanese and English on your Mac. Copy text and click **あ / A** in the menu bar, or type directly in the Clip Babel window. Your text and translations stay on the device.

![Copying two passages from a Kyoto itinerary and reading their English translations in the menu bar](docs/clipboard-en.gif)

## System requirements

- A Mac with Apple silicon running macOS 15 or later.
- An internet connection to download the app and models. Translation works offline.

| PLaMo 3 Translate | Recommended memory | Download size | Total model storage |
| --- | --- | --- | --- |
| [2B](https://huggingface.co/pfnet/plamo-3-translate-2b-GGUF) (default) | 8 GB or more | 1.81 GB | 1.81 GB |
| [8B](https://huggingface.co/pfnet/plamo-3-translate-8b-GGUF) (experimental add-on) | 16 GB or more | 5.28 GB | 7.09 GB |

Both models use Q4_K_M quantization. Installing 8B keeps 2B on disk. Clip Babel loads only the selected model for translation. Memory recommendations are estimates and depend on the length of your text and other open apps.

## Install

### Install from the ZIP

1. Download [ClipBabel-macOS-arm64.zip](https://github.com/hoppiece/ClipBabel/releases/latest/download/ClipBabel-macOS-arm64.zip) and its [SHA-256 checksum](https://github.com/hoppiece/ClipBabel/releases/latest/download/ClipBabel-macOS-arm64.zip.sha256) to the same folder. You can use this build without Xcode.
2. Verify the ZIP in Terminal. Adjust the folder if you saved the files elsewhere. Continue only if the result is `OK`.

   ```sh
   cd ~/Downloads
   shasum -a 256 -c ClipBabel-macOS-arm64.zip.sha256
   ```

3. For v1.0.1 and later, you can also check the ZIP’s build provenance with [GitHub CLI](https://cli.github.com/manual/gh_attestation_verify). This verifies that Clip Babel’s GitHub Actions workflow produced the ZIP for the specified tag. If you haven’t signed in to GitHub CLI, run `gh auth login` first. Replace `v1.0.3` with the tag of your download.

   ```sh
   gh attestation verify ClipBabel-macOS-arm64.zip --repo hoppiece/ClipBabel \
     --signer-workflow hoppiece/ClipBabel/.github/workflows/ci.yml \
     --source-ref refs/tags/v1.0.3
   ```

4. Double-click the ZIP, move **Clip Babel.app** to Applications and open it.

The download is ad hoc signed and has not been notarized by Apple. If macOS cannot verify the developer, follow [Apple’s instructions](https://support.apple.com/en-us/102445) to select **System Settings → Privacy & Security → Open Anyway** only if you trust the source.

### Build from source

You’ll need Xcode Command Line Tools with the macOS 15.4 SDK or later and about 1 GB of working space for build files in addition to the models.

1. If you don't have the Command Line Tools, run `xcode-select --install` in Terminal and wait for the installer to finish.
2. In Terminal, go to a folder where you want to keep the source code and run the following commands.

   ```sh
   git clone https://github.com/hoppiece/ClipBabel.git
   cd ClipBabel
   make install
   open "$HOME/Applications/Clip Babel.app"
   ```

   The first build downloads the llama.cpp runtime from GitHub. It builds and signs the app locally and installs it in your user account’s Applications folder.

### First launch

1. Choose **Translate on Copy** if you want every new text selection you copy to be translated in the background. This option is off by default.
2. Open the [PLaMo Community License](https://plamo.preferredai.jp/info/plamo-community-license-en) in your browser. If you agree, select the agreement checkbox and click **Download**. Clip Babel downloads the 2B model from PFN on Hugging Face and verifies it.

After losing your connection or quitting the app, retry the download. It resumes where you left off if the server supports it. Clicking **Cancel** during download discards the partial file.

## Type in the window

Type in **Source** or paste with ⌘V. Press Return to insert a new line. Click **Translate** or press **⌘Return** when you’re ready. As you edit, the previous translation stays dimmed until the new translation starts to appear.

Once you edit the source, copying other text leaves your draft intact. Use **Open in Window** in the menu bar panel to view a copied passage, then **Back to Draft** to resume editing. Clip Babel keeps one draft in memory until you edit another passage or quit.

![The translation window with a Japanese draft above its English translation](docs/window-en.png)

## Translate from the menu bar

1. Select text and copy it as usual. Try copying **明日の朝、駅で会いましょう。**
2. Click **あ / A** in the menu bar. The ring spins while the translation is in progress. **Auto** translates Japanese into English and English into Japanese. Choose **Japanese** or **English** to set the output language yourself.
3. Click **Copy Translation** or press **Return** in the panel, then paste wherever you need it. Reading the translation alone leaves the clipboard unchanged.

For a longer passage, choose **Open in Window**. The panel and the window show the same result. Turn on **Always on Top** in Settings to keep the window beside your document. Closing the window leaves Clip Babel running. To quit, right-click the menu bar icon and choose **Quit Clip Babel**.

### Choose when to translate

Click the gear in the panel or window to open **Settings**.

| To translate… | Settings |
| --- | --- |
| When you click the menu bar icon | Leave **Translate When Opening the Menu** on and **Translate on Copy** off. This is the default. |
| Whenever you copy text | Enable **Translate on Copy**. A new copy replaces the previous translation, even while it is running. Copying a result from Clip Babel does not start another translation. |
| Only on request | Turn off both options. Click **Translate Clipboard** or use the reload button to read the current clipboard. |

Use **App Language** to switch the interface between English and Japanese. This is independent of the translation direction. Clip Babel registers no global keyboard shortcuts.

## Add and switch to 8B

1. After setting up 2B, open **Settings**. Under **PLaMo 3 Translate**, click **Add…** next to **8B (Experimental)**.
2. Review the model license. If you agree, select the checkbox and click **Download**. You can keep translating with 2B during the download.
3. After verification, choose **8B (Experimental)** under **Translation Model**. Use the same menu to return to 2B. Clip Babel remembers your choice when you reopen the app.

If 8B fails verification, you can keep using 2B and retry the 8B download in Settings.

## If text doesn't appear

- Copy plain text. Images, files, and items marked confidential or temporary are skipped. If you copied text before enabling **Translate on Copy**, use the reload button.
- The default **Character Limit** is 30,000. Change it in Settings up to 50,000 or copy a shorter passage. Clipboard text over 2 MiB is skipped regardless of the character limit.
- Clip Babel unloads the model after 60 seconds of inactivity or when macOS reports memory pressure. The next translation may take a moment while the model reloads. Press **Esc** to stop a translation in progress.

## Update

Quit Clip Babel before updating. Your models and settings carry over.

- **ZIP** — Download the [latest ZIP](https://github.com/hoppiece/ClipBabel/releases/latest/download/ClipBabel-macOS-arm64.zip) and [checksum](https://github.com/hoppiece/ClipBabel/releases/latest/download/ClipBabel-macOS-arm64.zip.sha256), verify the archive, then replace the previous app with the extracted copy.
- **Source** — Run `git pull --ff-only && make install` in the `ClipBabel` source folder.

## Privacy and licenses

Translation runs locally. Clip Babel keeps the draft and current result in memory and saves no translation history. A separate download helper retrieves the model and receives no input text or translations.

Clip Babel is licensed under [Apache 2.0](LICENSE). The model and llama.cpp have [separate terms](THIRD_PARTY_NOTICES.md). See [Contributing](CONTRIBUTING.md) for build and test instructions.

Built with PLaMo
