# Neo Meeting Translater for Mac

[简体中文](README.md) · [English](README.en.md) · 日本語

NMT はマイク、Mac で再生中の音声、ローカルの動画や音声ファイルから二言語字幕を作成します。画面表示は簡体字中国語です。

![動画と二言語字幕](docs/playback.png)

## ビルドと起動

Apple Silicon 搭載の Mac、macOS 14 以降、Xcode、Swift 6、`uv`、Python 3.11 が必要です。プロジェクトのルートで実行します。旧版の対応モデルがある場合は 1 行目を省略できます。

```bash
Scripts/prepare-speech.sh
Scripts/build.sh
open dist/NMT.app
```

ビルド時にネイティブライブラリを取得して検証します。実行時に Python は不要です。アプリはローカル用のアドホック署名で、Apple の公証は受けていません。モデルは別途取得します。既定の音声認識モデルの保存先は `~/Library/Application Support/NeoMeetingTranslater/Models/SenseVoice` です。

## 使い方

1. Magnitude（`http://127.0.0.1:10100/inference/v1`）または Ollama（`http://127.0.0.1:11434`）でローカルモデルを用意します。`⌘,` で設定を開き、「刷新」でモデルを選んで「试译」で確認します。文字起こしだけなら「仅转写」を選びます。
2. マイクやシステム音声には「单向听译」、交互に話す場合は「双向对话」、動画には「视频字幕」を選びます。音声入力は英語、標準中国語、日本語、韓国語、広東語に対応します。マイクとシステム音声は初回の使用時に許可が必要です。
3. 重なったウインドウのアイコンで字幕を最前面に表示できます。時刻をクリックするとその位置から再生します。「导出」で SRT、WebVTT、テキストを書き出せます。翻訳が途中で止まった場合は、終了後に「补译缺失字幕」で再試行できます。

字幕履歴は初期設定で有効、録音は無効です。録音前に参加者の同意を得てください。履歴は `~/Library/Application Support/NeoMeetingTranslater/Sessions` に暗号化せずに保存します。アプリから翻訳先への接続はループバックアドレスに制限されます。推論サービス側の設定もご確認ください。

新しいネイティブ版は [MIT ライセンス](LICENSE) です。旧版、依存ライブラリ、各モデルには個別の利用条件があります。[第三者のライセンス情報](THIRD_PARTY_NOTICES.md) をご確認ください。
