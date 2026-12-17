<img align="right" src="docs/icon.png" width="88" alt="Clip Babel">

# Clip Babel

**Private, offline Japanese ⇄ English translation from your macOS menu bar.**

[Download for Mac](https://github.com/hoppiece/ClipBabel/releases/latest/download/ClipBabel-macOS-arm64.zip) · [Releases](https://github.com/hoppiece/ClipBabel/releases/latest) · [日本語](README.ja.md)

Copy text anywhere and click **あ / A** in the menu bar—or type directly in the window. Clip Babel runs [PLaMo 3 Translate](https://huggingface.co/pfnet/plamo-3-translate-2b-GGUF) locally on Apple silicon, and the main app runs sandboxed with no network access.

![Copying passages and reading their English translations in the menu bar](docs/clipboard-en.gif)

## Highlights

- **Menu bar & window**: View translations right in the menu bar (`Return` copies and closes), or edit and translate directly in a resizable window (`⌘Return` to translate, optional **Always on Top**).
- **Your choice of trigger**: Translate when opening the menu bar (default), automatically in the background whenever you copy (**Translate on Copy**), or manually on demand.
- **Auto JA ⇄ EN & long text**: Detects Japanese/English direction automatically (or lock the target language) and splits long passages up to 50,000 characters.
- **Strictly local & private**: The main app has no network permission and saves no translation history. Confidential or temporary clipboard items (such as passwords) are automatically skipped.
- **Memory-friendly**: Unloads the model after 60 seconds of inactivity or when macOS reports memory pressure, with live memory and speed readouts.
- **2B & 8B models**: Starts with fast **PLaMo 3 Translate 2B** (~1.8 GB), with an optional **8B (Experimental)** add-on (~5.3 GB) in Settings.

## Install

**Requirements:** Apple silicon Mac, macOS 15 or later. Internet is only required to download the app and model weights.

1. Download [ClipBabel-macOS-arm64.zip](https://github.com/hoppiece/ClipBabel/releases/latest/download/ClipBabel-macOS-arm64.zip), unzip it, and move **Clip Babel.app** to **Applications**.
2. Open the app. Release builds are ad hoc signed (not notarized by Apple). If macOS blocks launch, allow it via **System Settings → Privacy & Security → Open Anyway** ([Apple Support](https://support.apple.com/en-us/102445)).
3. On first launch, review and accept the [PLaMo Community License](https://plamo.preferredai.jp/info/plamo-community-license-en) to download the 2B model (1.81 GB) from Hugging Face.

<details>
<summary>Verify download (SHA-256 & GitHub attestation)</summary>

Download the [SHA-256 checksum](https://github.com/hoppiece/ClipBabel/releases/latest/download/ClipBabel-macOS-arm64.zip.sha256) to the same folder and verify:

```sh
cd ~/Downloads
shasum -a 256 -c ClipBabel-macOS-arm64.zip.sha256
```

You can also verify build provenance with [GitHub CLI](https://cli.github.com/manual/gh_attestation_verify) (run `gh auth login` first, and replace `v1.0.3` with the release tag you downloaded):

```sh
gh attestation verify ClipBabel-macOS-arm64.zip --repo hoppiece/ClipBabel \
  --signer-workflow hoppiece/ClipBabel/.github/workflows/ci.yml \
  --source-ref refs/tags/v1.0.3
```

</details>

<details>
<summary>Build from source / Update</summary>

Requires Xcode Command Line Tools with the macOS 15.4 SDK or later (`xcode-select --install`) and ~1 GB of build space. The first build fetches `llama.cpp` and installs into `~/Applications`:

```sh
git clone https://github.com/hoppiece/ClipBabel.git
cd ClipBabel
make install
open "$HOME/Applications/Clip Babel.app"
```

**Updating:** Quit Clip Babel first; models and settings carry over. Replace **Clip Babel.app** with the latest ZIP, or run `git pull --ff-only && make install` from your clone.

</details>

## Usage

- **Menu bar**: Copy plain text, click **あ / A**, and press `Return` (or click **Copy Translation**) to copy the result and close. Click **Open in Window** for longer text. Right-click the menu bar icon to quit.
- **Window**: Type or paste in **Source**, press `⌘Return` to translate, and `Esc` to stop. Editing creates an in-memory draft that stays intact when you copy other text—use **Back to Draft** to return to it.
- **Settings (`⌘,`)**: Toggle **Translate on Copy** / **Translate When Opening the Menu**, switch **App Language** (System / 日本語 / English), enable **Always on Top**, adjust **Character Limit** (default 30,000; up to 50,000, max 2 MiB), or add the **8B** model. Clip Babel registers no global keyboard shortcuts.

![The translation window with a Japanese draft above its English translation](docs/window-en.png)

## Models

| PLaMo 3 Translate (`Q4_K_M`) | Recommended RAM | Download |
| --- | --- | --- |
| [2B](https://huggingface.co/pfnet/plamo-3-translate-2b-GGUF) (default) | 8 GB+ | 1.81 GB |
| [8B](https://huggingface.co/pfnet/plamo-3-translate-8b-GGUF) (experimental add-on) | 16 GB+ | 5.28 GB |

Add **8B (Experimental)** under **Settings → PLaMo 3 Translate** and switch between 2B and 8B anytime. Adding 8B keeps 2B on disk (7.09 GB total); only the active model is loaded into memory.

## Privacy & License

Translation runs entirely on your Mac. The main app is sandboxed without network permissions and keeps no translation history on disk. Model files are fetched and SHA-256 verified by a separate XPC helper that never receives clipboard or source text.

Clip Babel is licensed under [Apache 2.0](LICENSE). The models and `llama.cpp` have [separate terms](THIRD_PARTY_NOTICES.md). See [CONTRIBUTING.md](CONTRIBUTING.md) for development and testing.

Built with PLaMo
