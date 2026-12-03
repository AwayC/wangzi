#!/usr/bin/env bash
# 本机双开联机：左边窗口建房（玩家 1 · 王子），右边窗口加入（玩家 2 · 小赤佬），两人到齐后自动进入场景。
# 用法: tools/dual.sh [额外的游戏参数，如 --level=scenes/dev/net_sandbox --debug --time-scale=10]
# 关掉任意一个窗口，或在终端按 Ctrl+C，两个都会退出。端口用环境变量 PORT 改（默认 7777）。
set -uo pipefail
cd "$(dirname "$0")/.."
G="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
PORT="${PORT:-7777}"
W="${WIN_W:-960}"
H="${WIN_H:-540}"

level=""
for arg in "$@"; do
  case "$arg" in --level=*) level="${arg#--level=}" ;; esac
done

scene_args=()
game_args=()
if [[ "$level" == "scenes/levels/demo/demo_level" ]]; then
  scene_args=("res://$level.tscn")
  game_args=(--direct-level)
fi

"$G" --path . --position 40,80 --resolution "${W}x${H}" ${scene_args[@]+"${scene_args[@]}"} -- --host --port="$PORT" ${game_args[@]+"${game_args[@]}"} "$@" &
host_pid=$!
sleep 1.5
"$G" --path . --position "$((60 + W)),80" --resolution "${W}x${H}" ${scene_args[@]+"${scene_args[@]}"} -- --join=127.0.0.1 --port="$PORT" ${game_args[@]+"${game_args[@]}"} "$@" &
join_pid=$!

cleanup() { kill "$host_pid" "$join_pid" 2>/dev/null; }
trap cleanup INT TERM EXIT
# 任意一个窗口退出就结束另一个
while kill -0 "$host_pid" 2>/dev/null && kill -0 "$join_pid" 2>/dev/null; do sleep 0.5; done
