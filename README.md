<img align="right" src="docs/icon.png" width="88" alt="Clip Babel">

# Clip Babel

[Download for Mac](https://github.com/hoppiece/ClipBabel/releases/latest/download/ClipBabel-macOS-arm64.zip) · [Releases](https://github.com/hoppiece/ClipBabel/releases/latest) · [日本語](README.ja.md)

A macOS app that translates clipboard text between Japanese and English locally on your Mac, directly in the menu bar.

Copy text and click **あ / A** in the menu bar to translate it immediately on-device without sending anything over the network.

![Copying passages and reading their English translations in the menu bar](docs/clipboard-en.gif)

## How it works

- **Fully local inference**: Runs [PLaMo 3 Translate](https://huggingface.co/pfnet/plamo-3-translate-2b-GGUF) (`Q4_K_M`) on Apple silicon via `llama.cpp`. Works offline once the model is downloaded.
- **No network access in the main app**: The main app enables App Sandbox without the `com.apple.security.network.client` entitlement. Model downloads are isolated in a separate XPC service that receives only a model ID and a write-only file handle—never clipboard or input text—and the main app verifies the downloaded file's SHA-256.
- **No saved history**: Source text and translations stay in memory only. Clipboard items marked confidential or temporary (`ConcealedType` / `TransientType`) are skipped.
- **Idle memory release**: Unloads the model after 60 seconds of inactivity or under macOS memory pressure.

## Install

Requirements: Apple silicon Mac, macOS 15 or later.

1. Download and unzip [ClipBabel-macOS-arm64.zip](https://github.com/hoppiece/ClipBabel/releases/latest/download/ClipBabel-macOS-arm64.zip), move **Clip Babel.app** to **Applications**, and open it.
   Release builds are ad hoc signed (not notarized by Apple). If macOS blocks launch, allow it in **System Settings → Privacy & Security → Open Anyway** ([Apple Support](https://support.apple.com/en-us/102445)).
2. On first launch, accept the [PLaMo Community License](https://plamo.preferredai.jp/info/plamo-community-license-en) to download the default 2B model (1.81 GB).

<details>
<summary>Verify download (SHA-256 / GitHub attestation)</summary>

Save the [SHA-256 checksum](https://github.com/hoppiece/ClipBabel/releases/latest/download/ClipBabel-macOS-arm64.zip.sha256) in the same folder and verify:

```sh
cd ~/Downloads
shasum -a 256 -c ClipBabel-macOS-arm64.zip.sha256
```

You can also verify build provenance with [GitHub CLI](https://cli.github.com/manual/gh_attestation_verify) (after `gh auth login`; replace `v1.0.3` with your release tag):

```sh
gh attestation verify ClipBabel-macOS-arm64.zip --repo hoppiece/ClipBabel \
  --signer-workflow hoppiece/ClipBabel/.github/workflows/ci.yml \
  --source-ref refs/tags/v1.0.3
```

</details>

<details>
<summary>Build from source / Update</summary>

Requires Xcode Command Line Tools with the macOS 15.4 SDK or later (`xcode-select --install`) and ~1 GB of working space.

```sh
git clone https://github.com/hoppiece/ClipBabel.git
cd ClipBabel
make install
open "$HOME/Applications/Clip Babel.app"
```

To update, quit Clip Babel first; models and settings carry over. Replace **Clip Babel.app** from the latest ZIP, or run `git pull --ff-only && make install`.

</details>

## Usage

- **Menu bar**: Copy plain text and click **あ / A** to translate automatically between Japanese and English (or pick a fixed output language). Press `Return` to copy the translation and close, or click **Open in Window** for longer text.
- **Window**: Type or paste directly, press `⌘Return` to translate, and `Esc` to stop. Your draft is kept separately from clipboard translations.
- **Settings (`⌘,`)**: Configure trigger behavior (on menu open, on copy, or manual), **Always on Top**, **App Language** (日本語 / English), and **Character Limit** (default 30,000; up to 50,000, max 2 MiB). No global shortcuts are registered.

![The translation window with a Japanese draft above its English translation](docs/window-en.png)

## Models

| Model (`Q4_K_M`) | Recommended RAM | Size |
| --- | --- | --- |
| [PLaMo 3 Translate 2B](https://huggingface.co/pfnet/plamo-3-translate-2b-GGUF) (default) | 8 GB+ | 1.81 GB |
| [PLaMo 3 Translate 8B](https://huggingface.co/pfnet/plamo-3-translate-8b-GGUF) (experimental, add in Settings) | 16 GB+ | 5.28 GB |

Adding 8B keeps 2B on disk (7.09 GB total); only the selected model is loaded into memory.

## License

Application code is licensed under [Apache 2.0](LICENSE). See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for model and `llama.cpp` terms, and [CONTRIBUTING.md](CONTRIBUTING.md) for development instructions.
