#!/bin/sh
# v5.1.82 T1 回归：首页聚合调度错峰基准 2.5s -> 4.0s
#   针对 2026-12-16 09:22 多线并发弹窗（能量雨/庄园/打地鼠/领奖/PKP 全挤在首页就绪后17秒）
#   只拉长时间轴降密度，不提额/不加并发/不缩等待/不后台自动跑。
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
M="$ROOT/antforest/AntForestManager.m"

chk() { if ! grep -Fq -- "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }
nochk() { if grep -Fq -- "$2" "$1"; then echo "FAIL(不应存在): $3"; exit 1; fi; echo "ok: $3"; }

echo "--- T1: 错峰基准 2.5s -> 4.0s ---"
slot4=$(grep -c '\* 4.0 + afJitter()' "$M")
if [ "$slot4" -lt 10 ]; then echo "FAIL: 4.0s槽位不足10（实际$slot4）"; exit 1; fi
echo "ok: 4.0s错峰槽位 $slot4 个"
nochk "$M" '\* 2.5 + afJitter()' '旧2.5s快节奏已全部替换'
chk   "$M" 'v5.1.82 T1: 错峰基准 2.5s→4.0s' 'T1注释就位'
# 抖动上限仍是2s（4.0 > 2 保证顺序递增）
chk "$M" 'arc4random_uniform(2001) / 1000.0' '抖动上限仍2s(顺序递增不受影响)'

echo "--- 关键槽位仍在（未删功能）---"
chk "$M" 'afRunRain509:NO' '能量雨槽位保留'
chk "$M" 'afRunMole510:NO' '打地鼠槽位保留'
chk "$M" 'checkAndRunManorAutomations' '庄园槽位保留'
chk "$M" 'queryOceanTaskListWithForce:YES' '海洋任务槽位保留'
chk "$M" 'runAllRegisteredModules' '扩展模块槽位保留'

echo "--- 红线未触碰 ---"
chk "$M" 'double delaySec = 1.0 + (arc4random_uniform(800)' '领奖队列间隔仍1.0~1.8s(未拖慢)'
nochk "$M" 'delaySec = 2.2 + (arc4random_uniform(1400)' '未加队列拖速'
nochk "$M" '\* 3.5 + afJitter()' '未用3.5s极端拖速'

echo "ALL PASS v5182 (T1 错峰降密度方案)"
