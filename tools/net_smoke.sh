#!/usr/bin/env bash
# 联机冒烟测试（headless，不开窗口）：本机起一个房主、一个客户端，进联机沙盒，
# 检查两端都看到 2 名玩家、房主开的灯两端一致、客户端走动后房主看到它的位置变化。
# 用法: tools/net_smoke.sh      成功退出码 0，失败 1
set -uo pipefail
cd "$(dirname "$0")/.."
G="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
PORT="${PORT:-7791}"
dir=$(mktemp -d)

"$G" --headless --path . -- --host --port="$PORT" --smoke --exit-after=9 >"$dir/host.log" 2>&1 &
hp=$!
sleep 1
"$G" --headless --path . -- --join=127.0.0.1 --port="$PORT" --smoke --exit-after=8 >"$dir/join.log" 2>&1 &
jp=$!
wait "$hp" "$jp"

host_line=$(grep '^SMOKE' "$dir/host.log" | tail -1)
join_line=$(grep '^SMOKE' "$dir/join.log" | tail -1)
echo "房主:   ${host_line:-（没有输出）}"
echo "客户端: ${join_line:-（没有输出）}"
ok=1
for line in "$host_line" "$join_line"; do
  [[ "$line" == *"players=2"* && "$line" == *"lamp=true"* ]] || ok=0
done
# 房主看到的小赤佬位置：出生在 z=0，自动往前（-z）走了一段
z=$(echo "$host_line" | sed -n 's/.*other_pos=[^,]*,\([-0-9.]*\).*/\1/p')
awk -v z="${z:-0}" 'BEGIN { exit !(z < -1.0) }' || ok=0
if [ $ok -eq 1 ]; then
  echo "联机冒烟测试通过"
  rm -rf "$dir"
  exit 0
fi
echo "联机冒烟测试失败，日志在 $dir"
grep -E "ERROR|SCRIPT ERROR|\[Net\]" "$dir/host.log" "$dir/join.log" | head -30
exit 1
