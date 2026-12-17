# Components and scope

The MIT license at this revision applies to the newly written Neo source and documentation. Earlier Neo releases and Git revisions keep their respective terms, including Apache-2.0 in v0.2.22. This project uses independent implementations of common interpreting workflows. It does not ship Luna source, trademarks, artwork, recordings or transcripts. It is not affiliated with Luna.

* sherpa-onnx 2.0.1, the sherpa-onnx development team and contributors, including Xiaomi Corporation. Apache-2.0. The native SDK is obtained from the official wheels at build time. The package copies the license to `Resources/sherpa-onnx-LICENSE`. See <https://github.com/k2-fsa/sherpa-onnx>.
* ONNX Runtime 1.28.2, Microsoft Corporation. MIT. The build includes its `ort-LICENSE` and `ort-ThirdPartyNotices.txt` from the corresponding release. See <https://github.com/microsoft/onnxruntime>.
* Apple frameworks and voices are supplied by macOS. Magnitude, Ollama and any compatible server are separate software installed by the user.
* No model weights are licensed under this project's MIT license or included in the app. Check the applicable [SenseVoice](https://github.com/FunAudioLLM/SenseVoice), [Silero VAD](https://github.com/snakers4/silero-vad) and translation model terms before using or redistributing weights.

A local development build is intended for evaluation. Review the complete dependencies and any additional notice obligations of the selected native binaries before public binary distribution.
