# NMT v0.2.22

NMT 在 Apple 芯片 Mac 上提供本地语音识别与实时双语字幕，支持中日、中英和英日互译。

- **播放声音直接转字幕。** 从主界面右侧选择「系统音频 / 播放器」，即可采集 MPV、腾讯会议、Microsoft Teams 和网页视频等应用的播放声音。需要 macOS 13 或更新版本及系统录制权限，无需安装虚拟声卡。
- **改善连续对白分段。** 启用本地声纹模型后，NMT 能更快判断紧接着说话的发言人，并在确认换人后另起一段。同一人短暂停顿可保留在原段落。自动分人仍是试验功能，短促插话和重叠语音可能分错。
- **换人后更新对应译文。** 确认边界后，上一段不会继续保留混入下一位发言内容的旧译文。

| 文件 | 用途 |
| --- | --- |
| **NMT-portable.zip** | 推荐。解压后直接打开 NMT.app。 |
| **NMT.dmg** | 打开后将 NMT.app 拖入「应用程序」。 |
| **NMT.pkg** | 按 macOS 安装器提示安装。 |
| **NMT-0.2.22.sha256** | 核对上述三个软件包。 |
| **NMT-first-open.txt** | 三语首次打开说明。 |

应用与安装器未使用 Apple Developer ID 签名，也未经过 Apple 公证。若 macOS 无法验证开发者，请按首次打开说明在「隐私与安全性」中单独允许 NMT。安装包不含模型权重。

---

**English.** Capture playback audio from MPV, meeting apps, and browsers directly with macOS system audio. The source selector is now available on the main screen. Optional local speaker separation better handles back-to-back dialogue and clears translations that no longer match the speaker's paragraph. System audio requires macOS 13 or later. Apple silicon only.

**日本語。** MPV、会議アプリ、ブラウザなどの再生音を macOS のシステム音声から直接取り込めます。入力元はメイン画面で変更できます。ローカル話者モデルを使う場合は、短い間隔で交代する発話の段落分けが改善され、話者の区切りを修正したときに古い訳文が残りにくくなりました。システム音声には macOS 13 以降が必要です。Apple シリコン搭載 Mac 用です。

[简体中文](https://github.com/elizzzzzz/Neo-Meeting-Translater/blob/v0.2.22/README.zh-CN.md) · [English](https://github.com/elizzzzzz/Neo-Meeting-Translater/blob/v0.2.22/README.md) · [日本語](https://github.com/elizzzzzz/Neo-Meeting-Translater/blob/v0.2.22/README.ja.md)
