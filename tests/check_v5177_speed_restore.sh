#!/bin/sh
# v5.1.77 恢复速度版: 撤销 v5.1.72/73/74 为防弹窗加的 22 条拖速限速规则,
#   源码回到 v5.1.62 快节奏; 保留软风控降温/指数退避/VPN弹窗自动关/跳过无效包/波次去重。
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
M="$ROOT/antforest/AntForestManager.m"
E="$ROOT/antforest/AntForestExtModules.m"
P="$ROOT/PortEntry.m"

chk() { if ! grep -Fq -- "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }
nochk() { if grep -Fq -- "$2" "$1"; then echo "FAIL(不应存在): $3"; exit 1; fi; echo "ok: $3"; }

echo "--- 拖速限速已撤销（恢复 v5.1.62 快节奏）---"
nochk "$E" 'var Q=[],IDX=0,GAP=1400' '动作链GAP1400已移除'
nochk "$E" 'var Q=[],IDX=0,GAP=1100' '动作链GAP1100已移除'
chk "$E" 'var Q=[],IDX=0,GAP=350,' '动作链GAP恢复350ms'
nochk "$M" 'delaySec = 2.2 + (arc4random_uniform(1400)' '队列2.2拖速已移除'
chk "$M" 'double delaySec = 1.0 + (arc4random_uniform(800)' '队列间隔恢复1.0~1.8s'
nochk "$E" 'gap5116 = 1.2;' '波次错峰1.2已移除'
chk "$E" 'const NSTimeInterval gap5116 = 4.0;' '波次间隔1.5s->4.0s(v5.1.94并入串行链后进一步降密度)'
nochk "$E" 'const NSTimeInterval gap5116 = 0.7;' '0.7s快节奏已被v5.1.81 B方案取代'
nochk "$E" 'sAfExtConcurrent74' '并发闸门已移除'
nochk "$E" 'batchGap74' '批次间隔已移除'
nochk "$E" 'summaryDelay74' '汇总顺延已移除'
chk "$E" '(int64_t)(12.0 * NSEC_PER_SEC)' '读取延时恢复12s'
chk "$E" '(int64_t)(135.0 * NSEC_PER_SEC)' '汇总延时135s(v5.1.94间隔4s后同步拉长)'
slot_count=$(grep -c '\* 4.0 + afJitter()' "$M")
if [ "$slot_count" -lt 10 ]; then echo "FAIL: 首页错峰槽位不足10（实际$slot_count）"; exit 1; fi
echo "ok: 首页错峰槽位4.0s（v5.1.82 T1 降密度，$slot_count 个）"
nochk "$M" '\* 2.5 + afJitter()' '2.5s快节奏已被T1取代'
nochk "$M" '\* 3.5 + afJitter()' '首页3.5s拖速已清除'

echo "--- 保留: 保护项（不拖速）---"
chk "$M" 'static BOOL afSoftRiskCooling72(void)' '软风控降温保留'
chk "$M" 'afSoftRiskStreak74' '指数退避Manager保留'
chk "$E" 'afSoftRiskStreak74' '指数退避Ext保留'
chk "$E" '连续发包无奖励，提前停止' '跳过无效包保留'
chk "$E" '服务端限流降温，已停止后续连发' '限流即停保留'
chk "$E" 'sAfExtWaveLastDispatch74 < 90.0' '波次去重90s保留'
chk "$P" 'rootView73' 'VPN弹窗顶层扫描保留'
chk "$P" 'sVpnNoBtnRetry73' 'VPN无按钮重试保留'

echo "--- 保留: v5.1.75/76 修复 ---"
chk "$E" '? 30 : kAFExtMaxPerDay;' '额度收回10保留'
nochk "$E" '? 48 : kAFExtMaxPerDay' '无48分支'
chk "$M" 'nowS5114 - waitSince5114 < 90.0' '单步90s保留(v5.1.76)'
nochk "$M" 'sAfLastExtWaveSerial63' '扩展波次不进串行(v5.1.76)'
chk "$M" 'queryUsingCreatureInfo' '巡护探测保留'
chk "$M" '已停止重试（进度按已完成计）' 'v5.1.69领奖封顶保留'
chk "$M" '不再用泛化的 userBaseInfo/userEnergy' 'v5.1.71 UID修复保留'
chk "$P" '已从安全备份恢复' 'v5.1.70 Keychain恢复保留'

echo "ALL PASS"
