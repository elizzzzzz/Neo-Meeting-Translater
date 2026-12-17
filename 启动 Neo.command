#!/bin/bash
# Finder launcher for a built checkout. No model downloads or service replacement.
set -eu
cd "$(dirname "$0")"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
if [[ ! -x dist/NMT.app/Contents/MacOS/NMT ]]; then
  echo '请先在项目目录运行 Scripts/build.sh 生成 dist/NMT.app。'
  exit 1
fi

host=127.0.0.1:11439
models="$PWD/.local/ollama"
ollama_ready() {
  curl -q --noproxy '*' -fs --max-time 1 "http://$host/api/tags" | grep -q '"models"'
}
if [[ -d "$models/manifests" ]] && command -v ollama >/dev/null; then
  if ollama_ready; then
    echo '项目端口 11439 上已有 Ollama 服务，保留现有配置。'
  elif /usr/bin/nc -z -w 1 127.0.0.1 11439; then
    echo '端口 11439 已被占用，未改动该服务。可在设置中选择 Magnitude。'
  else
    echo '启动本地 Ollama，模型目录 .local/ollama …'
    OLLAMA_HOST="$host" OLLAMA_MODELS="$models" OLLAMA_NO_CLOUD=1 \
      nohup ollama serve </dev/null >>.local/ollama-launch.log 2>&1 &
    pid=$!
    for ((i=0; i<40; i++)); do
      if ollama_ready || ! kill -0 "$pid" 2>/dev/null; then break; fi
      sleep 0.25
    done
    if ollama_ready; then
      echo "本地 Ollama 已启动，进程号 $pid。退出 Neo 后服务仍会运行。"
    else
      echo '未检测到项目 Ollama 服务，请查看 .local/ollama-launch.log。你仍可使用 Magnitude 或仅转写。'
    fi
  fi
fi
open "$PWD/dist/NMT.app"
