<img align="right" src="docs/icon.png" width="96" alt="Clip Babel">

# Clip Babel

[日本語](README.ja.md)

Copy Japanese or English text in any app, then click **あ / A** in the macOS menu bar to read the translation. Clip Babel runs [PLaMo 3 Translate 2B](https://huggingface.co/pfnet/plamo-3-translate-2b-GGUF) on your Mac. Your text and translations stay on the device.

![Copying two passages from a Kyoto itinerary and reading their English translations in the menu bar](docs/clipboard-en.gif)

## Install

You'll need an **Apple silicon Mac running macOS 15 or later**, the Xcode Command Line Tools with the macOS 15 SDK or later, and space for the 1.81 GB model and build files.

1. If you don't have the Command Line Tools, run `xcode-select --install` in Terminal and wait for the installer to finish.
2. In Terminal, go to a folder where you want to keep the source code and run the following commands.

   ```sh
   git clone https://github.com/hoppiece/ClipBabel.git
   cd ClipBabel
   make install
   open "$HOME/Applications/Clip Babel.app"
   ```

   The first build downloads the llama.cpp runtime from GitHub. It builds and signs the app locally and installs it in your user account’s Applications folder.
3. On first launch, choose **Translate on Copy** if you want every new text selection you copy to be translated in the background. This option is off by default.
4. Open the [PLaMo Community License](https://plamo.preferredai.jp/info/plamo-community-license-en) in your browser. If you agree, select the agreement checkbox and click **Download**. Clip Babel downloads the model from PFN on Hugging Face and verifies it. After that, you can translate offline.

## Translate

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

### If text doesn't appear

- Copy plain text. Images, files, and items marked confidential or temporary are skipped. If you copied text before enabling **Translate on Copy**, use the reload button.
- The default **Character Limit** is 30,000. Change it in Settings up to 50,000 or copy a shorter passage. Clipboard text over 2 MiB is skipped regardless of the character limit.
- The first translation may take a moment while the model loads. Press **Esc** to stop a translation in progress.

## Update

Quit Clip Babel. In the `ClipBabel` source folder, run `git pull --ff-only && make install`, then reopen the app. Updating the app leaves the installed model and settings in place.

## Privacy and licenses

Translation runs locally. Clip Babel keeps the current result in memory and saves no translation history. A separate download helper retrieves the model and receives no clipboard text.

Clip Babel is licensed under [Apache 2.0](LICENSE). The model and llama.cpp have [separate terms](THIRD_PARTY_NOTICES.md). See [Contributing](CONTRIBUTING.md) for build and test instructions.

Built with PLaMo
