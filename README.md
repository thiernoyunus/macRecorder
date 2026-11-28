# macRecorder

macRecorder records video from a Mac camera, an external camera, or an iPhone available through Continuity Camera. Choose a microphone, portrait or landscape framing, and a resolution your camera supports. Recordings are saved as MP4 files in `Movies/macRecorder`.

## Install

Download `macRecorder-1.0.0-macOS.zip` from [Releases](https://github.com/thiernoyunus/macRecorder/releases), unzip it, and move `macRecorder.app` to Applications. On first use, allow access to the camera and microphone when macOS asks.

Requires macOS 13 or later. The download includes builds for Apple silicon and Intel Macs.

## Build from source

With Xcode installed, run `./script/build_and_run.sh` to build and open the app. Run `swift test` to check the capture settings.

To build a download, use your Developer ID Application certificate and Apple notarization profile:

```sh
CODESIGN_IDENTITY="Developer ID Application: …" \
NOTARY_PROFILE="your-notary-profile" \
  ./script/build_and_run.sh --package
```

The ZIP is written to `dist/`. For a local signed ZIP, omit `NOTARY_PROFILE`. For distribution, set it so the script submits the app to Apple and verifies the approval before producing the ZIP.
