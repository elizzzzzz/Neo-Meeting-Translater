# NMT · Neo Meeting Translater

**在 Mac 上全本地识别语音和翻译。** NMT 为现场会议、腾讯会议、Microsoft Teams、网页视频和 MPV 等播放器生成实时双语字幕。模型准备后，识别和翻译可离线进行，音频和字幕无需上传云端。

[下载 NMT v0.2.22](https://github.com/elizzzzzz/Neo-Meeting-Translater/releases/tag/v0.2.22) · [English](README.md) · [日本語](README.ja.md)

## 下载与打开

此版本适用于 **Apple 芯片 Mac（arm64）**，不支持 Intel Mac。系统音频采集要求 macOS 13 或更新版本；Apple SpeechAnalyzer 要求 macOS 26 或更新版本。各模型服务可能有额外的系统要求。

| 下载文件 | 打开方式 |
| --- | --- |
| **NMT-portable.zip**（推荐） | 解压后直接打开 `NMT.app`，无需安装。 |
| **NMT.dmg** | 打开磁盘映像，把 `NMT.app` 拖到「应用程序」，再从那里启动。 |
| **NMT.pkg** | 双击安装器，按提示安装，再从「应用程序」启动。 |

应用和安装器未使用 Apple Developer ID 签名，也未经过 Apple 公证。请从上方官方发布页下载。如果 macOS 提示无法验证开发者，先尝试打开并关闭提示，然后前往 **系统设置 → 隐私与安全性 → 安全性**，点击 NMT 旁的 **仍要打开**。安装器和应用如分别被阻止，需要分别允许。无需关闭系统安全保护。发布页提供 SHA-256 校验文件和三语首次打开说明。

## 第一次使用

1. **准备语音识别。** 打开「本地设置」。如果使用 macOS 26 或更新版本，可选 Apple SpeechAnalyzer 并准备所需语言资源；也可用 MLX Whisper，在界面中准备模型。已有 SenseVoice 模型或支持音频输入的 Ollama／llama.app 服务时，可以在此选择。安装包不含模型权重。
2. **准备文字翻译。** 安装并启动 [Ollama](https://ollama.com/download/mac)，再按下方说明添加一个本地翻译模型。已有 llama.app 或 SGLang 本机服务时，也可以直接选择该服务和模型。
3. **保存设置并选择语言。** 点击「保存并返回」，等识别和翻译显示就绪。选择中日、中英或英日。默认在所选两种语言中自动判断；识别方向不对时，用上方按钮指定源语言。
4. **选择声音来源。** 在主面板右侧「输入来源」选择麦克风或「系统音频 / 播放器」，点击「开启音频输入」。按系统提示授予对应权限，再讲话、加入会议或播放视频。输入电平可用来确认 NMT 是否收到声音。

只想翻译电脑播放的声音时，直接选择 **系统音频 / 播放器**，无需安装 BlackHole 或 Loopback。首次使用请在 macOS 允许「屏幕与系统音频录制」；如果系统要求重开 NMT，请照提示操作。该模式可能收到其他应用的播放声，一次只采集一路输入。需要同时接收麦克风和播放声音时，请选择已混合的输入设备。

## 阅读字幕和记录

- **双栏字幕：** 原文与译文并排显示，语言列固定。向上滚动查看历史，点击「回到最新」继续跟随。
- **字幕浮窗：** 在会议或播放窗口上方显示半透明字幕；可拖动、缩放，也可只显示原文或译文。
- **自动分人（测试）：** 连接本地 [CAMPPlus 声纹模型](https://github.com/k2-fsa/sherpa-onnx/releases/download/speaker-recongition-models/3dspeaker_speech_campplus_sv_zh-cn_16k-common.onnx) 后启用。将文件命名为 `campplus-zh-cn.onnx`，放入 `~/Library/Application Support/LocalMeetingInterpreter/models/speaker/`，再启动 NMT。确认换人后另起一段；同一人短暂停顿可继续原段落。短促插话、相似音色和重叠讲话仍可能分错。匿名标签不对应参会者姓名，也可用「手动换人」标记边界。
- **界面与导出：** 支持中、英、日三语界面，亮色、暗色和跟随系统；需要保留记录时可导出。当前版本提供文字字幕，不提供译文朗读。

## 设置 Ollama

1. 安装并打开 [Ollama for Mac](https://ollama.com/download/mac)，保持服务运行。NMT 的「Ollama 安装与下载」也可检查版本并发起安装或升级。通过 Homebrew 安装的用户可在此尝试升级；也可从 Ollama 官网下载安装最新版。
2. 下载或导入一个**本地**翻译模型。使用应用内的「安装推荐模型」可下载预设的 `translategemma:4b`；也可按下表自行选型。下载模型需要联网，安装完成后可离线使用。
3. 在 NMT 的「文字翻译」中选 **Ollama**，地址用 `http://127.0.0.1:11434`。重新检查服务，选择模型并保存。若列表为空，在终端运行 `ollama list`，确认 Ollama 正在运行且模型已下载。已有模型不必重复下载。

NMT 可自定义本地模型目录，也可填入检测到的 Ollama 目录。Ollama 管理自己的模型仓库；在 NMT 中改路径不会迁移 Ollama 的文件。Apple 语言资源由 macOS 管理。其他配置见[模型与本地服务指南](docs/model-setup.zh-CN.md)。

## 按内存选择翻译模型

以下为两台 Mac 上的**文字翻译**实测节选，每项覆盖 144 道中日、中英、英日双向题目。质量分满分 100；耗时指整句译文返回的中位数，不含语音识别。RSS 是采样到的进程内存峰值，不是整机统一内存用量。不同机器、服务和量化的成绩不宜直接比较。

| 实测机器 | 模型（Q4_K_M）与服务 | 质量 /100 | 中位耗时 | 峰值 RSS |
| --- | --- | ---: | ---: | ---: |
| M3 / 16 GB | Qwen3-4B-Instruct-2507 · Ollama | 92.29 | 1.79 秒 | 3.18 GiB |
| M3 / 16 GB | Hy-MT2 7B · llama.cpp | 95.26 | 3.32 秒 | 6.64 GiB |
| M5 / 32 GB | Qwen3.5 9B · Ollama | 96.25 | 2.32 秒 | 7.94 GiB |
| M5 / 32 GB | Qwen3 30B-A3B · Ollama | 94.58 | 1.03 秒 | 17.67 GiB |

**16 GB：** 优先试 Qwen3-4B-Instruct-2507。它不是 `qwen3:4b`：请从可信来源取得对应的 Q4_K_M GGUF。将 `FROM "/模型的完整路径.gguf"` 写入名为 `Modelfile` 的文件，在同目录运行 `ollama create nmt-qwen3-4b-2507 -f Modelfile`，然后在 NMT 选中该名称。重视质量且能接受较长等待时，可比较 Hy-MT2 7B；表中是 llama.cpp 成绩。

**32 GB：** 重视质量和内存余量，可运行 `ollama pull qwen3.5:9b-q4_K_M`。优先考虑速度且内存余量充足时，可选 `ollama pull qwen3:30b-a3b-q4_K_M`。只下载选用的那一款。30B-A3B 在该测试中占用更多内存，不建议用于 16 GB。

[16 GB 完整实测](docs/model-benchmark-2026-11-09-m3-16gb.md) · [32 GB 完整实测](docs/model-benchmark-2026-11-19-m5-32gb.md)。完整报告含 P95、SGLang MLX 配置和系统交换空间数据。

## 反馈与授权

字幕效果取决于录音条件和模型。遇到问题请[提交 Issue](https://github.com/elizzzzzz/Neo-Meeting-Translater/issues)，注明 NMT 与 macOS 版本、输入来源、模型和界面提示。分享日志前请删除会议内容和个人信息。

NMT 的原创代码和文档采用 [Apache License 2.0](LICENSE)，允许商用、修改和分发。再分发时请按许可保留署名和 [NOTICE](NOTICE)。[第三方组件](THIRD_PARTY_NOTICES.md)及另行下载的模型适用各自的许可。
