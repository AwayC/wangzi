#!/usr/bin/env bash
# 联机冒烟测试（headless，不开窗口）：本机起一个房主、一个客户端，进联机沙盒，
# 检查两端都看到 2 名玩家、房主开的灯两端一致、客户端走动后房主看到它的位置变化；
# 第二阶段进 demo 关卡，检查门的开关（含天文社钥匙规则）两端一致。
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
# 第二阶段：demo 关卡里的门和抽屉（房主权威）。王子开天文社门被拒，小赤佬开天文社门、办公室门和抽屉成功，两端一致
if [ $ok -eq 1 ]; then
  LEVEL=scenes/levels/demo/demo_level
  "$G" --headless --path . -- --host --port="$PORT" --smoke --level="$LEVEL" --exit-after=22 >"$dir/host2.log" 2>&1 &
  hp=$!
  sleep 1
  "$G" --headless --path . -- --join=127.0.0.1 --port="$PORT" --smoke --level="$LEVEL" --exit-after=21 >"$dir/join2.log" 2>&1 &
  jp=$!
  wait "$hp" "$jp"
  h2=$(grep '^SMOKE_DOORS' "$dir/host2.log" | tail -1)
  j2=$(grep '^SMOKE_DOORS' "$dir/join2.log" | tail -1)
  echo "房主（门）:   ${h2:-（没有输出）}"
  echo "客户端（门）: ${j2:-（没有输出）}"
  for line in "$h2" "$j2"; do
    [[ "$line" == *"astronomy=true"* && "$line" == *"office=true"* && "$line" == *"drawer=true"* && "$line" == *"desk=true"* && "$line" == *"guard=true"* && "$line" != *"doors=0"* ]] || ok=0
  done
  [ "${h2#* doors=}" == "${j2#* doors=}" ] || ok=0
fi
if [ $ok -eq 1 ]; then
  echo "联机冒烟测试通过"
  rm -rf "$dir"
  exit 0
fi
echo "联机冒烟测试失败，日志在 $dir"
grep -E "ERROR|SCRIPT ERROR|\[Net\]" "$dir"/*.log | head -30
exit 1
