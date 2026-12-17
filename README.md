# NMT · Neo Meeting Translater

简体中文 · [English](README.en.md) · [日本語](README.ja.md)

NMT 是一款 Apple Silicon Mac 上的本地听译工具。它能把麦克风、其他应用播放的声音或本地文件里的语音转成双语字幕。语音由本机 SenseVoice 识别，译文由你选择的 Magnitude、Ollama 或本机兼容服务生成。

![Neo 的单向听译首页](docs/home.png)

## 先试哪种模式？

| 场景 | 操作 |
| --- | --- |
| 在浏览器、播放器或会议里听外语 | 选「单向听译」，将「麦克风」切换为「系统音频 / 播放器」，再点「开始同传」。在会话右上角打开「字幕浮窗」。 |
| 面对面交替说话 | 选「双向对话」并设置两种语言。每段语音会自动判断方向。用耳机收听自动朗读，减少回声。 |
| 给影片做字幕 | 选「视频字幕」，设置语言，打开本地视频或音频。识别和翻译可与播放并行。点击时间码跳转，按空格播放或暂停。 |
| 只要原文 | 在「本地设置」将推理框架切到「仅转写」。仍需安装识别模型。 |

![用本地测试视频生成的双语字幕和时间轴](docs/playback.png)

使用会话右上角的「双语 / 原文 / 译文」切换字幕轨。点击「导出」可分别保存 SRT、WebVTT 或带时码的 TXT。文件处理结束后导出能得到最完整的字幕。翻译服务中断时，已识别的原文仍会保留。会话结束后，选好可用模型，点「补译缺失字幕」即可继续。

## 安装与构建

目标环境为 **macOS 14 或更新版本，Apple Silicon**。从源码构建需要 Xcode 和 Swift 6、`uv`、Python 3.11。`uv` 负责从固定版本的 wheel 提取原生 SDK，运行应用时无需 Python。首次准备 SDK、模型和许可文件需要联网。请先阅读 [第三方组件和模型授权说明](THIRD_PARTY_NOTICES.md)。

在项目根目录执行以下命令。如果已有兼容的识别模型，可以跳过第一行。

```bash
Scripts/prepare-speech.sh
Scripts/build.sh
open dist/NMT.app
```

构建生成 `dist/NMT.app`、`dist/NMT-0.3.0-macOS-arm64.zip` 和 `dist/SHA256SUMS`。压缩包包含原生运行库和许可文件，不包含权重。应用采用本机临时签名，未做 Developer ID 公证。若同步盘给 `.app` 添加 Finder 元数据影响签名校验，可在本地非同步目录解压 ZIP 后运行。

### 语音识别

安装脚本会下载并校验 SenseVoice 2024-07-17 int8 及 Silero VAD。应用依次检查下面两个目录，也可以按 `⌘,` 选择文件夹。

```text
~/Library/Application Support/NeoMeetingTranslater/Models/SenseVoice
~/Library/Application Support/LocalMeetingInterpreter/models/asr/sensevoice
```

需要 `model.int8.onnx`、`tokens.txt`、`silero_vad.onnx` 三个文件，加载前会核验版本和哈希。安装脚本保留已有目录。想单独安装或修复模型时，可运行 `Scripts/prepare-speech.sh "$HOME/NeoSpeechModels"`，随后选择新目录。

### 本地翻译模型

在模型框架中准备好文字模型，开启本机服务，再到「本地设置」点「刷新」，选模型后点「试译」。第一次启动会优先发现 Magnitude，找不到本地模型时再检查 Ollama。后续沿用保存的选择。

| 服务 | 默认地址 | 接口与配置 |
| --- | --- | --- |
| Magnitude | `http://127.0.0.1:10100/inference/v1` | 使用本地模型列表和聊天补全接口。支持关闭推理的模型会请求关闭推理。 |
| Ollama | `http://127.0.0.1:11434` | 使用 `/api/tags` 和 `/api/chat`。可选择已安装的 `qwen2.5:3b` 等模型。 |
| 独立 Ollama | `http://127.0.0.1:11439` | 在设置里点「项目端口 11439」。模型目录为项目下的 `.local/ollama`。 |
| 本机兼容服务 | `http://127.0.0.1:1234/v1` | 支持 `GET /models` 与 `POST /chat/completions`。可手填模型 ID。当前仅支持无需密钥的本机 HTTP 地址。 |

已经构建的项目可以双击 [启动 Neo.command](启动%20Neo.command)。如果项目目录中存在 Ollama 模型且已安装 `ollama`，脚本会按需启动 `11439` 服务，保留现有端口上的进程。脚本不会下载模型。独立服务在退出 Neo 后仍会继续运行。仅使用 Magnitude 时直接打开 `NMT.app` 即可。

第一次加载大模型可能需要一分钟以上。建议先试译再开始听译。模型切换期间 Magnitude 返回 409 或 503 时，应用最多自动重试两次。实时延迟受语音停顿、机器负载、模型大小和速度影响。

## 权限和数据

- 本地文件直接读取第一条音轨，不需要麦克风或系统音频权限。视频模式支持 AVFoundation 能解码的文件。受保护的媒体可能无法采集。
- 首次使用麦克风或系统音频时，请在「系统设置 → 隐私与安全性」授予相应权限。系统音频会包含其他应用的声音，排除 Neo 自身，不保留屏幕画面。更改权限后可能需要退出再打开应用。
- 默认保存字幕历史，录音默认关闭。可在设置中分别调整。请在获得参与者同意后才录音。字幕和可选的 CAF 录音以普通文件保存在 `~/Library/Application Support/NeoMeetingTranslater/Sessions`，没有应用层加密。删除会话会移除其录音，保留原始媒体。请自行管理导出的文件。
- 原始音频由本机处理。翻译请求包含该句文字和术语表。客户端只连接回环地址并拒绝 HTTP 重定向。请确认所选模型服务没有转发到云端，并按需检查服务端日志、系统备份及文件同步设置。

## 范围和实现

识别支持英语、普通话、日语、韩语和粤语。单向模式还可以输出法语、德语、西班牙语、葡萄牙语、意大利语及俄语。双向对话按语言切换方向，重叠语音、混合语言和专有名词可能影响效果。当前界面为简体中文。0.3 原生版暂未迁移旧版说话人分离或旧历史导入功能。

- `Sources/NMT` 使用 SwiftUI、AVPlayer 和 ScreenCaptureKit 实现桌面界面、播放器、悬浮字幕及本机采集。
- `Sources/SpeechKit` 直接调用 sherpa-onnx C API。`Sources/NeoCore` 负责 PCM 转换、断句、识别、本地推理、历史及导出。识别按语音片段更新，长句会切分。
- 文件分块读取，保留起始偏移和音轨间隙。翻译任务串行运行，跳转后优先处理已识别的当前及未来 12 秒字幕，再回补其余片段。跳到尚未识别的位置需等待识别进度。

### 测试

```bash
Scripts/prepare.sh
Scripts/swift.sh test
# 安装上述识别模型、ffmpeg 和 macOS Samantha 语音后可生成测试视频
Scripts/check-media.sh
# 可选，使用两个已装好的本机模型执行真实翻译
NEO_TEST_MAGNITUDE=Gemma NEO_TEST_OLLAMA=http://127.0.0.1:11439 Scripts/check-media.sh
```

集成用例会按模型名称匹配 Magnitude 中的 Gemma 和 Ollama 中的 `qwen2.5:3b`。未启用时会跳过相应的模型测试。模拟音频用例不请求系统权限。真机验证时，请播放一段有讲话和静音的录音，分别检查麦克风或系统输入的电平、浮窗字幕、暂停恢复和导出时间。

## 授权

这一版独立编写的源码和文档采用 [MIT](LICENSE)。历史版本保留发布时的许可条款，详见 [NOTICE](NOTICE)。模型、推理框架及原生依赖适用各自的许可。项目借鉴了 [Luna Translator](https://github.com/VUILabsAI/Luna-Translator) 的同传使用流程，未引入其代码、美术或示例音频。两个项目独立维护。
