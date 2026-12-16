#!/bin/sh
# v5.1.86 回归：
#   1) 风控弹窗扫描不再误判插件自有面板(设置/日志/榜单) → 消除假3分钟软降温
#   2) 取消 v5.1.84 串行覆盖 20min 整轮跳过, 恢复 15min 节流节奏 → 串行独有步骤不再被饿死
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PE="$ROOT/PortEntry.m"
M="$ROOT/antforest/AntForestManager.m"
chk() { if ! grep -Fq -- "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }
nochk(){ if grep -Fq -- "$2" "$1"; then echo "FAIL(不应存在): $3"; exit 1; fi; echo "ok: $3"; }

echo "--- 1 风控扫描排除插件自有界面 ---"
chk "$PE" 'static BOOL afIsPluginOwnedView493(UIView *v) {' '自有界面判定helper存在'
chk "$PE" 'if (afIsPluginOwnedView493(root)) return;' 'afVpnScan493 入口按归属跳过'
chk "$PE" 'if (afIsPluginOwnedView493(view)) return;' '窗口addSubview 入口按归属跳过'
chk "$PE" 'hasPrefix:@"AntForest"' '按 AntForest* VC/View 类名前缀判定'
chk "$PE" '[txt containsString:@"收取日志"]' '日志面板特征串列入文案排除'
chk "$PE" '[txt containsString:@"日志筛选"]' '日志筛选特征串列入文案排除'
chk "$PE" '[txt containsString:@"切换日志详略"]' '详略切换特征串列入文案排除'

echo "--- 2 串行覆盖恢复15min节奏 ---"
nochk "$M" 'now5114 - sLastHomeAggregate < 1200.0' '20min整轮跳过已移除'
chk "$M" 'if (afRunMode90 == 0 && !isNewDay5114 && now5114 - sAfSerialCovLastDoneAt5114 < 900.0) return;' '15min节流保留'
chk "$M" 'v5.1.86: 取消 v5.1.84' '恢复15min说明保留'
chk "$M" '[self afChickenSleepTick522];' '串行独有步骤(小鸡睡觉)仍在steps里'
chk "$M" '[self cleanMyOceanThoroughly];' '串行独有步骤(海洋彻底清理)仍在steps里'
chk "$M" 'if (isGlobalRiskStoppedToday()) return;' '全局熔断门禁保留'

echo "ALL PASS v5186 (弹窗误判修复 + 串行恢复15min节奏)"
