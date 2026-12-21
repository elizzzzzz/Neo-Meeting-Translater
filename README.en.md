# Neo Meeting Translater for Mac

[简体中文](README.md) · English · [日本語](README.ja.md)

NMT creates bilingual captions from a microphone, system playback or a local media file. The macOS app uses SwiftUI, AVFoundation, ScreenCaptureKit and a native speech recognition pipeline. Its interface is in Simplified Chinese.

![Bilingual playback in Neo](docs/playback.png)

## Build and run

Use an Apple Silicon Mac running macOS 14 or later with Xcode, Swift 6, `uv` and Python 3.11. Run the following from the project root. The first command is optional if you already have the matching speech models from an earlier installation.

```bash
Scripts/prepare-speech.sh
Scripts/build.sh
open dist/NMT.app
```

The build extracts and verifies native libraries from pinned wheels. The resulting app runs without Python. It is ad hoc signed for local use and has no Developer ID notarization. Model weights are downloaded separately. The default speech directory is `~/Library/Application Support/NeoMeetingTranslater/Models/SenseVoice`. To choose another directory containing the matching `model.int8.onnx`, `silero_vad.onnx` and `tokens.txt`, press `⌘,`.

## Translate

1. Start a local text model server. In settings, choose Magnitude (`http://127.0.0.1:10100/inference/v1`), Ollama (`http://127.0.0.1:11434`), or a compatible local chat server. Select **刷新** to discover models and **试译** to translate a sample. **仅转写** provides transcription alone.
2. Choose **单向听译** for microphone or system audio, **双向对话** for alternating speakers, or **视频字幕** for a local file or the player that is already playing. In video subtitle mode, **当前播放器** listens to system playback audio without reopening or taking control of the video. Speech input supports English, Mandarin, Japanese, Korean and Cantonese. Allow microphone or system audio access when prompted. File processing needs neither permission.
3. Open floating captions with the overlapping windows icon. Click a timestamp to seek. **导出** saves SRT, WebVTT or text. After a model failure, reconnect and choose **补译缺失字幕** when the session ends.

In v0.3.1, open **本地设置 → 字幕浮窗** to preview the borderless overlay and adjust its width, height, font, font size, text color, background color and transparency. Set transparency to 100% for text alone. Move the pointer over the captions to reveal controls. They disappear on exit or after two seconds of inactivity. Changes are saved on this Mac.

The optional `启动 Neo.command` launcher starts a dedicated Ollama service on port 11439 when a model store already exists under `.local/ollama`. It leaves the service running after the app exits.

## Storage and tests

Captions and paths are saved locally by default. Audio recording is opt-in. Obtain consent before recording. Sessions are plain files in `~/Library/Application Support/NeoMeetingTranslater/Sessions`. The app sends caption text and glossary entries only to a loopback endpoint. Check the inference server's own privacy settings.

Run `Scripts/swift.sh test` after preparing the native SDK. `Scripts/check-media.sh` adds a synthetic MP4 test with FFmpeg, the Samantha system voice and the speech models installed. See the [full guide](README.md) for optional local inference tests and limitations.

This native implementation uses the [MIT License](LICENSE). Earlier revisions, dependencies and models retain their own terms. See [third-party notices](THIRD_PARTY_NOTICES.md).
