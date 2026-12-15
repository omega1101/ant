#!/bin/sh
# v5.1.74 防弹窗均衡优化回归测试
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
M="$ROOT/antforest/AntForestManager.m"
E="$ROOT/antforest/AntForestExtModules.m"

chk() {
  if ! grep -Fq -- "$2" "$1"; then
    echo "FAIL: $3"
    exit 1
  fi
  echo "ok: $3"
}

echo "=== v5.1.74 防弹窗优化 ==="

# ① 全局并发闸门
chk "$E" 'sAfExtConcurrent74 >= 3' '并发闸门上限3（兜底）'
chk "$E" 'const NSUInteger batchSize74 = 3;' '分批大小3'
chk "$E" 'const NSTimeInterval batchGap74 = 32.0;' '批次间隔32s'
chk "$E" 'batch74 = idx / batchSize74' '按批次派发'
chk "$E" 'sAfExtConcurrent74++' '占用并发名额'
chk "$E" 'sAfExtConcurrent74--' '释放并发名额'

# ② 波次去重
# v5.1.76 更保守版已把 v5.1.63 的「扩展波次纳入串行」回退到 5.1.62 行为,
# 故 sAfLastExtWaveSerial63 应不存在; v5.1.74 的 ExtModules 90s 共享去重仍保留。
nochk() { if grep -Fq -- "$2" "$1"; then echo "FAIL(不应存在): $3"; exit 1; fi; echo "ok: $3"; }
nochk "$M" 'sAfLastExtWaveSerial63' '串行覆盖扩展波次节流已移除(v5.1.76回退)'
chk "$E" 'sAfExtWaveLastDispatch74 < 90.0' '扩展波次90s共享去重'

# ③ 指数退避（Manager + Ext 两处）
chk "$M" 'afSoftRiskDayNum74' 'Manager退避天数键'
chk "$M" 'step74 == 1) coolSec74 = 360.0' 'Manager 6分钟档'
chk "$M" 'step74 >= 3) coolSec74 = 1800.0' 'Manager 30分钟封顶'
chk "$E" 'afSoftRiskStreak74' 'Ext退避命中计数'
chk "$E" '连续%ld次命中，降速%.0f分钟' 'Ext退避日志文案'
if grep -Fq 'pow(' "$M"; then echo "FAIL: Manager 仍用 pow"; exit 1; fi
if grep -Fq 'pow(' "$E"; then echo "FAIL: Ext 仍用 pow"; exit 1; fi
echo "ok: 无 pow 依赖（避免 libm 链接问题）"

# ④ 跳过无效包
chk "$E" 'IDX>=8&&CLAIM===0' '动作链8包0奖励提前停'
chk "$E" '连续发包无奖励，提前停止' '空转停止文案'

# ⑤ 间隔微调
chk "$E" 'GAP=1400' '动作链GAP 1400ms'
chk "$M" 'delaySec = 2.2 + (arc4random_uniform(1400)' '任务队列间隔2.2~3.6s'
chk "$M" 'delaySec = 3.6 + (arc4random_uniform(1000)' 'finish间隔3.6~4.6s'

# ⑥ 首页错峰基准 2.5→3.5
slot_count=$(grep -c '\* 3.5 + afJitter()' "$M")
if [ "$slot_count" -lt 10 ]; then echo "FAIL: 首页错峰槽位不足10个（实际$slot_count）"; exit 1; fi
echo "ok: 首页错峰槽位 3.5s 基准（$slot_count 个）"
if grep -Fq '* 2.5 + afJitter()' "$M"; then echo "FAIL: 仍有旧 2.5s 槽位"; exit 1; fi
echo "ok: 旧 2.5s 槽位已清除"

echo "ALL PASS check_v5174_antirisk_pacing"
