# NMT · Neo Meeting Translater

**Speech recognition and translation run entirely on your Mac.** NMT provides live bilingual captions for in-person meetings, Tencent Meeting, Microsoft Teams, browser videos, and players such as MPV. Once your local models are ready, NMT can transcribe and translate offline without uploading audio or captions.

[Download NMT v0.2.22](https://github.com/elizzzzzz/Neo-Meeting-Translater/releases/tag/v0.2.22) · [简体中文](README.zh-CN.md) · [日本語](README.ja.md)

## Download and open

This release is for **Apple silicon Macs (arm64)**. Intel Macs are not supported. System audio capture requires macOS 13 or later. Apple SpeechAnalyzer requires macOS 26 or later. Model services may have additional requirements.

| Download | How to open |
| --- | --- |
| **NMT-portable.zip** (recommended) | Unzip and open `NMT.app` directly. No installation is required. |
| **NMT.dmg** | Open the disk image, drag `NMT.app` to Applications, and open it from there. |
| **NMT.pkg** | Open the installer, follow its prompts, and launch NMT from Applications. |

The app and installer do not have Apple Developer ID signatures or Apple notarization. Download only from the official release page above. If macOS cannot verify the developer, try opening the file, dismiss the alert, then go to **System Settings → Privacy & Security → Security** and choose **Open Anyway** for NMT. If macOS blocks the installer and the app separately, allow each one separately. Leave system security enabled. The release page includes SHA-256 checksums and first-opening instructions in three languages.

## Get started

1. **Set up speech recognition.** Open **Local settings**. On macOS 26 or later, you can choose Apple SpeechAnalyzer and prepare the required language resources. You can also prepare an MLX Whisper model in the app or configure an existing SenseVoice model. Ollama and llama.app can be used with compatible models that accept audio input. Model weights are separate downloads.
2. **Set up translation.** Install and start [Ollama](https://ollama.com/download/mac), then add a local translation model using the instructions below. If you already run llama.app or SGLang, select that local service and its model instead.
3. **Save and choose a language pair.** Choose **Save and return** and wait for the speech and translation models to show that they are ready. Select Chinese–Japanese, Chinese–English, or English–Japanese. NMT detects the source within that pair. Use the source-language buttons to override detection when needed.
4. **Choose an audio source.** Use **Input source** on the right of the main window to choose a microphone or **System audio / player**. Select **Start audio input** and grant the requested permission. Speak, join a call, or play a video. The input meter shows whether NMT is receiving audio.

To caption audio already playing on your Mac, use **System audio / player**. No virtual audio driver is required. On first use, allow **Screen & System Audio Recording** in macOS and reopen NMT if prompted. This mode may include sound from other apps. NMT captures one input at a time; choose a pre-mixed device to include both microphone and playback audio.

## Read and manage captions

- **Bilingual transcript:** Read the original and translation side by side in fixed language columns. Scroll back through the transcript and use **Back to latest** to resume following live speech.
- **Floating captions:** Move or resize a translucent window over a call or video. Show both texts, the original only, or the translation only.
- **Automatic speaker separation (experimental):** Download the local [CAMPPlus speaker model](https://github.com/k2-fsa/sherpa-onnx/releases/download/speaker-recongition-models/3dspeaker_speech_campplus_sv_zh-cn_16k-common.onnx), save it as `campplus-zh-cn.onnx` in `~/Library/Application Support/LocalMeetingInterpreter/models/speaker/`, and reopen NMT. Once enabled, a confirmed change of speaker starts a new paragraph; short pauses can stay in the same paragraph. Brief interjections, similar voices, and overlapping speech can be misclassified. Labels are anonymous. Use the manual speaker change control when needed.
- **Interface and export:** Choose Chinese, English, or Japanese and light, dark, or system appearance. Export the transcript if you need to keep a copy. This release provides text captions; translated speech playback is not available.

## Set up Ollama

1. Install and open [Ollama for Mac](https://ollama.com/download/mac), then leave it running. The Ollama tools in NMT show the installed version and provide install and upgrade actions. Homebrew users can try upgrading from NMT; the official Ollama download is also available.
2. Download or import a **local** translation model. **Install recommended model** downloads the app preset, `translategemma:4b`. To choose by memory and measured performance, see the table below. Model downloads require internet access; local translation can run offline once the model is ready.
3. In NMT's translation settings, select **Ollama**, use `http://127.0.0.1:11434`, recheck the service, and select the model. If the list is empty, run `ollama list` in Terminal to confirm Ollama is running and the model is present. You can reuse a model you already have.

NMT can use a custom folder for local models or fill in Ollama's detected folder. Ollama manages its own model store: changing the folder in NMT does not move Ollama's files. macOS manages Apple speech resources. See the [model and local-service guide](docs/model-setup.zh-CN.md) (Chinese) for additional options.

## Choose a translation model by memory

These **text translation** results are from two Macs. Each configuration completed 144 prompts across all six translation directions. Quality is scored out of 100. Median time is measured to the complete translation and excludes speech recognition. Peak RSS is sampled process memory, not total unified memory. Results vary with the chip, service, and quantization.

| Test Mac | Model (Q4_K_M) and service | Quality /100 | Median time | Peak RSS |
| --- | --- | ---: | ---: | ---: |
| M3 / 16 GB | Qwen3-4B-Instruct-2507 · Ollama | 92.29 | 1.79 s | 3.18 GiB |
| M3 / 16 GB | Hy-MT2 7B · llama.cpp | 95.26 | 3.32 s | 6.64 GiB |
| M5 / 32 GB | Qwen3.5 9B · Ollama | 96.25 | 2.32 s | 7.94 GiB |
| M5 / 32 GB | Qwen3 30B-A3B · Ollama | 94.58 | 1.03 s | 17.67 GiB |

**16 GB:** Start with Qwen3-4B-Instruct-2507. It is a different checkpoint from `qwen3:4b`. Obtain its Q4_K_M GGUF from a trusted distributor. Put `FROM "/full/path/to/model.gguf"` in a file named `Modelfile`, run `ollama create nmt-qwen3-4b-2507 -f Modelfile` in that folder, then select the model in NMT. Consider Hy-MT2 7B if you prefer higher quality and can accept more delay; the result shown is for llama.cpp.

**32 GB:** For quality with more memory to spare, run `ollama pull qwen3.5:9b-q4_K_M`. For faster translation when you have enough free memory, consider `ollama pull qwen3:30b-a3b-q4_K_M`. Download only the model you plan to use. The 30B-A3B configuration used considerably more memory and is not recommended for 16 GB.

[Full 16 GB results](docs/model-benchmark-2026-11-09-m3-16gb.md) · [Full 32 GB results](docs/model-benchmark-2026-11-19-m5-32gb.md). The reports include P95 latency, SGLang MLX configurations, and system swap measurements.

## Support and license

Caption accuracy and latency depend on the audio and the selected models. [Report an issue](https://github.com/elizzzzzz/Neo-Meeting-Translater/issues) with the NMT version, macOS version, input source, models, and status message. Remove meeting content and personal information before sharing logs.

NMT's original code and documentation are licensed under the [Apache License 2.0](LICENSE), which permits commercial use, modification, and redistribution. Retain attribution and [NOTICE](NOTICE) as required by the license. [Third-party components](THIRD_PARTY_NOTICES.md) and separately downloaded models have their own licenses.
