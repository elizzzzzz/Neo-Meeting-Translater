<p align="center">
  <strong>Neo Meeting Translater</strong>
</p>

<p align="center">
  <strong>本地模型驱动的 macOS 实时同声传译与视频双语字幕</strong>
</p>

<p align="center">
  不注册账号 · 不需要 API Key · 准备好模型后可完全断网运行 · Apple Silicon 原生支持
</p>

<p align="center">
  简体中文 · <a href="README.en.md">English</a> · <a href="README.ja.md">日本語</a>
</p>

NMT 是一款面向 Mac 的本地语音翻译工具。它把麦克风、浏览器、播放器、会议软件和本地视频中的语音，转换成可搜索、可跳转、可导出的双语字幕。语音识别和文字翻译都可以在本机完成，翻译后端支持 **Magnitude、Ollama 和本机兼容服务**。

![Neo 的单向听译首页](docs/home.png)

## Neo 适合谁

- 想在会议、网课、直播和在线视频中看到实时双语字幕
- 想使用自己的本地模型，不把音频和字幕发送到第三方云服务
- 想在没有账号、没有订阅、没有 API Key 的情况下开始使用
- 使用 Apple Silicon Mac，希望 16GB 统一内存也能运行轻量本地模型
- 想把本地视频自动识别、翻译并导出为 SRT 或 WebVTT

## 先看重点

| 能力 | NMT 的做法 |
| --- | --- |
| 本地模型翻译 | Magnitude、Ollama 和兼容 OpenAI Chat Completions 的本机服务都可以接入 |
| 免联网使用 | 完成应用、语音模型和翻译模型的首次准备后，运行时只访问 `127.0.0.1`，可在断网环境继续工作 |
| 免注册 | 不创建 NMT 账号，不填写云端密钥，不依赖远程账户 |
| 16GB 统一内存 | 推荐 Ollama Qwen2.5 3B Q4_K_M 作为轻量配置。SenseVoice INT8 负责本地识别，适合日常 Mac 使用 |
| 视频字幕 | 播放本地视频或音频，字幕和译文带时间轴。点击时间码即可跳转 |
| 实时听译 | 支持麦克风和系统音频。可把浏览器、播放器或会议软件的声音转成字幕 |
| 双向对话 | 两种语言轮流说话，自动按识别语言切换翻译方向 |
| 字幕浮窗 | 独立的置顶双语字幕窗口，可放在视频或会议窗口上方 |
| 开源 | 新版原生重写代码采用 MIT 协议，第三方依赖和模型保留各自授权 |

> 断网使用的前提是本地资源已经准备好。首次下载应用、语音模型、翻译框架或模型权重仍需要网络。NMT 会拒绝把本机翻译请求重定向到外部地址。

## 三种主要工作流

### 实时同声传译

选择「单向听译」，输入可以是麦克风，也可以是「系统音频 / 播放器」。适用于浏览器视频、直播、网课、会议和演讲。开始会话后，可打开字幕浮窗，把原文和译文放在其他窗口上方。

### 双向对话

选择「双向对话」并设置两种语言。每段语音会自动判断方向，适合面对面交流。需要自动朗读译文时，建议佩戴耳机减少回声。

### 视频字幕翻译

选择「视频字幕」，打开本地视频或音频文件。识别和翻译可以与播放并行。字幕记录支持搜索、点击时间码跳转、播放暂停、静音、双语切换和导出。

![用本地测试视频生成的双语字幕和时间轴](docs/playback.png)

## 16GB 统一内存配置

NMT 的本地识别链路使用 SenseVoice INT8 和 Silero VAD。翻译模型由 Magnitude 或 Ollama 管理，NMT 本身不会把模型加载到云端。

对于 **16GB 统一内存** 的 Mac，推荐从以下配置开始。

| 部件 | 推荐配置 | 用途 |
| --- | --- | --- |
| 语音识别 | SenseVoice INT8 | 本地语音转文字 |
| 轻量翻译 | Ollama · Qwen2.5 3B · Q4_K_M | 日常实时翻译和视频字幕 |
| 更高质量翻译 | Magnitude · 7B 到 12B 量化模型 | 根据剩余内存选择 |
| 超大模型 | 35B 及以上 | 需要更多内存，不属于 16GB 最低配置 |

16GB 是轻量本地工作流的起步配置。实际可用性取决于模型量化方式、上下文长度、同时运行的应用和系统内存压力。Gemma 4 12B Q4 QAT 的完整测试是在 Apple M5 32GB 统一内存环境完成的，因此这里把它列为更高质量配置参考，不把它表述为 16GB 的保证。

## 已验证的本地模型结果

以下结果来自项目原有的本地模型测试和原生窗口复测，没有使用云端翻译接口。测试媒体是一段 **6.42 秒** 的本地合成 MP4，包含两句英文和一段静音。

### 识别结果

| 片段 | 时间范围 | 识别文本 |
| --- | ---: | --- |
| 1 | 00:00:00.684 – 00:00:02.528 | The doors will open in 10 minutes. |
| 2 | 00:00:03.468 – 00:00:05.408 | Please take your seat near the window. |

### 翻译结果

| 本地后端 | 实测模型 | 示例译文 | 结果 |
| --- | --- | --- | --- |
| Magnitude | Gemma 4 12B Q4 QAT | `门将在10分钟内开启。` | 模型发现、试译、两句 MP4 字幕翻译通过 |
| Ollama | Qwen2.5 3B Q4_K_M | `10分钟后门将打开。` | 本机接口、视频字幕和原生窗口复测通过 |
| Ollama | Qwen2.5 3B Q4_K_M | `请坐在窗户旁边的位置。` | 第二句字幕翻译通过 |

同一段媒体的原文和双语字幕也已在原生界面中检查。跳转到两句台词、静音段清空字幕、模型断开后保留原文、恢复连接后补译均已通过。

自动化验证包含 **13 项 Swift Testing 用例**，覆盖字幕边界、SRT/VTT/TXT 导出、本机地址限制、双向语言路由、历史记录安全删除、静音、模拟实时采集、44.1/48 kHz 输入转换、MP4 识别、翻译队列跳转优先级和 Magnitude 本地翻译。

Magnitude 的首次冷启动测试约 **73.105 秒**。模型已加载后的后续完整测试约 **11.090 秒**。这两个时间都包含测试流程本身，实际翻译延迟会受模型加载状态和机器负载影响。

## 本地翻译后端

在本地模型框架中启动服务，再打开 NMT 的「本地设置」并点「刷新」。选择模型后可点「试译」。NMT 会保存本机设置，后续启动可以继续使用上次选择。

| 后端 | 默认地址 | 适用场景 |
| --- | --- | --- |
| **Magnitude** | `http://127.0.0.1:10100/inference/v1` | 本机模型管理、较高质量翻译、支持本地模型列表和 Chat Completions |
| **Ollama** | `http://127.0.0.1:11434` | 轻量模型、低门槛本地部署、适合 16GB 统一内存 |
| **项目 Ollama** | `http://127.0.0.1:11439` | 使用项目下 `.local/ollama` 的独立模型目录 |
| **本机兼容服务** | `http://127.0.0.1:1234/v1` | 其他提供 `/models` 和 `/chat/completions` 的本地服务 |
| **仅转写** | 不需要翻译服务 | 只生成原文字幕 |

已经构建的项目可以双击 [启动 Neo.command](启动%20Neo.command)。当项目下存在 `.local/ollama` 模型且系统安装了 `ollama` 时，脚本会按需启动 11439 端口。它不会下载模型，也不会覆盖已经运行的服务。Magnitude 可以独立使用，不依赖 Ollama。

## 30 秒开始使用

### 直接使用已构建应用

1. 从 [NMT v0.3.0 Release](https://github.com/elizzzzzz/Neo-Meeting-Translater/releases/tag/v0.3.0) 下载 `NMT-0.3.0-macOS-arm64.zip`。
2. 解压并打开 `NMT.app`。如果 macOS 提示应用来自未验证的开发者，请在「系统设置 → 隐私与安全性」中允许打开。
3. 准备 SenseVoice 和 Silero VAD 文件，在设置中选择模型文件夹。
4. 启动 Magnitude 或 Ollama，回到 NMT 刷新模型并点击试译。
5. 选择「单向听译」「双向对话」或「视频字幕」，开始使用。

应用包不包含语音和翻译模型权重。这样可以避免安装包过大，也让你选择适合自己设备的本地模型。

### 从源码安装语音模型

目标环境是 **macOS 14 或更新版本，Apple Silicon**。从源码构建需要 Xcode、Swift 6、`uv` 和 Python 3.11。运行应用不需要 Python。

```bash
Scripts/prepare-speech.sh
Scripts/build.sh
open dist/NMT.app
```

`Scripts/prepare-speech.sh` 会下载并校验 SenseVoice 2024-07-17 INT8 和 Silero VAD。应用会检查下面两个位置，也可以在设置中手动选择其他目录。

```text
~/Library/Application Support/NeoMeetingTranslater/Models/SenseVoice
~/Library/Application Support/LocalMeetingInterpreter/models/asr/sensevoice
```

需要以下三个文件。

```text
model.int8.onnx
tokens.txt
silero_vad.onnx
```

构建会生成 `dist/NMT.app`、`dist/NMT-0.3.0-macOS-arm64.zip` 和 `dist/SHA256SUMS`。压缩包包含原生运行库和许可文件，不包含模型权重。应用为本机临时签名版本，尚未进行 Developer ID 公证。

## 权限、隐私和数据

- 本地文件模式直接读取第一条音轨，不需要麦克风或系统音频权限。
- 麦克风和系统音频模式首次使用时需要 macOS 授权。系统音频采集会排除 Neo 自身，不保留屏幕画面。
- 运行时的模型请求只发往本机回环地址。NMT 不提供云端回退，也不要求注册账号。
- 字幕历史默认保存，录音默认关闭。请在获得参与者同意后才录音。
- 字幕和可选 CAF 录音保存在 `~/Library/Application Support/NeoMeetingTranslater/Sessions`。文件没有应用层加密，请自行管理备份和导出文件。
- 翻译请求包含当前字幕和术语表。请确认本地推理框架没有自行开启云端转发。

## 支持范围和已知限制

识别支持英语、普通话、日语、韩语和粤语。单向模式还可以输出法语、德语、西班牙语、葡萄牙语、意大利语及俄语。重叠语音、混合语言、专有名词和非常短的发言可能影响结果。

当前版本聚焦 macOS 本地同传体验，暂未迁移旧版说话人分离、旧历史导入、多语言界面和其他平台客户端。实际麦克风和系统音频权限需要在目标机器上手动允许后验证。受保护的媒体可能无法读取。

## 实现方式

- `Sources/NMT` 使用 SwiftUI、AVPlayer 和 ScreenCaptureKit 实现桌面界面、视频播放、字幕浮窗及本机采集。
- `Sources/SpeechKit` 直接调用 sherpa-onnx C API，`Sources/NeoCore` 负责 PCM 转换、断句、识别、本地推理、历史和字幕导出。
- 文件按块读取，保留音轨时间偏移和静音间隙。翻译队列会优先处理当前播放位置和未来 12 秒的字幕，再补译其他片段。
- 新版实现借鉴了 Luna Translator 的同传产品流程和场景组织方式，未引入其源码、美术、商标、录音或字幕文件。两个项目独立维护。

## 测试命令

```bash
Scripts/prepare.sh
Scripts/swift.sh test
Scripts/check-media.sh

# 可选。使用已准备好的本地服务进行真实翻译测试
NEO_TEST_MAGNITUDE=Gemma \
NEO_TEST_OLLAMA=http://127.0.0.1:11439 \
Scripts/check-media.sh
```

测试媒体会使用 macOS Samantha 语音和 FFmpeg 生成。未准备相应模型或服务时，对应的集成测试会跳过。模拟实时采集用例不会请求系统权限。

## 授权

这一版独立编写的源码和文档采用 [MIT](LICENSE)。历史版本保留发布时的许可条款，详见 [NOTICE](NOTICE)。sherpa-onnx、ONNX Runtime、SenseVoice、Silero VAD、Magnitude、Ollama 和各翻译模型适用各自的授权。完整说明见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
