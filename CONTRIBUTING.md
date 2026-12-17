# Developing Clip Babel

## Build

Use Apple silicon, macOS 15 or later, and Xcode Command Line Tools with a macOS 15.4 or newer SDK. From the repository root, run the following commands.

    make build
    open ".build/Clip Babel.app"

Run `make install` to build and install in `~/Applications`. Set `INSTALL_DIR` to choose another directory. Quit Clip Babel before updating.

The first build fetches the pinned llama.cpp XCFramework from GitHub and checks its SHA-256. For an offline build, place the archive named in [Scripts/dependencies.sh](Scripts/dependencies.sh) in .build/ first. Builds are ad hoc signed for local use. Developer ID signing, notarization and distribution are separate steps.

## Icon

Edit **Sources/App/ClipMark.swift** to change the vector artwork used in the menu bar and app icon. Run **make icon** on macOS to regenerate **Resources/ClipBabel.icns** and include it with the source change. Use **make build** to update the app bundle.

## Tests

Run **make test** to exercise setup on macOS. It uses a separate sandbox, a temporary directory, and a local URLProtocol fixture inside an XPC service without network permissions. No model, license acceptance or clipboard access is needed. Tests cover missing consent, cancellation, installation, receipt changes, corruption, recovery, model selection, fallback to 2B and both UI languages.

Run **make test-core** to check input limits, clipboard filtering, native text editing and document splitting with a deterministic tokenizer. This target uses the pinned runtime and an isolated pasteboard. Both test targets run on GitHub Actions without model files.

To check translation with an existing Q4_K_M file whose license you have accepted, run the following command with its absolute path.

    make test-model MODEL="/path/to/plamo-3-translate-2b-Q4_K_M.gguf"

To also test switching between 2B and 8B, pass a second licensed file as `MODEL_8B`.

    make test-model MODEL="/path/to/plamo-3-translate-2b-Q4_K_M.gguf" MODEL_8B="/path/to/plamo-3-translate-8b-Q4_K_M.gguf"

The optional test validates the model digest, translates fixed samples and checks input limits, the 4,000-token boundary and context resets. It also checks rapid copies, automatic and manual translation, skipped clipboard items, draft isolation and native text editing using an isolated pasteboard. It does not install the model or change the app’s license receipt.

## Project layout

- **Sources/App** contains the SwiftUI and AppKit interface, translation worker, consent and model storage. The main app is sandboxed without network permissions.
- **Sources/Downloader** contains the sandboxed XPC service. The app passes a model ID and a write-only handle to a temporary file. The service only requests the corresponding pinned model, following HTTPS redirects within the approved domains.
- **Sources/Shared** defines the XPC interface and each model’s revision, size and hash. Keep the interface independent of source text, clipboard contents and translation results.
- **Resources** contains the property lists, entitlements, icon and Japanese and English string tables. Add new UI keys in Localization.swift and update both languages.
- **Licenses** contains the llama.cpp license. Link to PFN’s current model terms in both languages. Keep the Apache license at the repository root.

## Before submitting changes

Open a pull request against `main`. Run `make test test-core package` locally to reproduce the required macOS check. For UI work, check both languages and the smallest supported window size. Include reproduction steps with synthetic text. Leave model weights, downloaded frameworks, signing credentials and personal data out of commits.

When updating the model, check the Japanese and English license links on PFN’s model card. Verify the filename, byte count and SHA-256, update third-party notices, and test consent with a clean installation. A new weight digest requires consent again. If a change in terms calls for fresh consent, bump the version in `ModelConsent.receipt`. The app never polls the license pages.

## Releases

Run `make package` to check a local ad hoc build in `.build/dist/`. Keep this ZIP for local testing.

For GitHub releases, configure the `apple-release` environment to accept only `v*` tags. Restrict tag creation and updates to trusted maintainers. Anyone who can tag arbitrary workflow code can access the signing credentials. Set the environment variable `APPLE_TEAM_ID` and these environment secrets.

- `APPLE_CERTIFICATE_P12` contains a base64-encoded PKCS#12 file with one Developer ID Application identity, its private key and the Developer ID intermediate certificate.
- `APPLE_CERTIFICATE_PASSWORD` unlocks that file.
- `APPLE_ID` and `APPLE_APP_SPECIFIC_PASSWORD` authenticate with Apple's notary service. Use a dedicated app-specific password.

Update the marketing version and increment the build number in both property lists under `Resources` in a pull request. After it merges and CI passes, tag the current tip of `main` with `v` followed by the marketing version, then push that tag.

CI checks the tag and runs the tests before a separate macOS job builds and signs the framework, XPC service and app. It deletes the temporary keychain before submitting the app to Apple. After acceptance it staples the ticket, packages the app and checks the extracted ZIP with Gatekeeper. Only the publishing job can write a release. It attests the final ZIP and publishes it alongside the SHA-256 checksum. If notarization stalls, check the submission ID in the job log before retrying.
