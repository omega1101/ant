#!/bin/sh
# v5.1.78: 1v1 能量挑战领奖触发点修复
# 根因：v5.1.34 移植把 runBackgroundPvpRewardCheckWithForce 从原版 v3.3.1 的
#       queryLeyuanTaskListWithForce（首页后台高频）挪进串行覆盖 steps5114（15min 低频兜底），
#       导致 1v1 几乎不被触发。本版补回高频触发点，保留串行兜底。
M="antforest/AntForestManager.m"
P="PortEntry.m"
chk() { if ! grep -Fq -- "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }
nochk() { if grep -Fq -- "$2" "$1"; then echo "FAIL(不应存在): $3"; exit 1; fi; echo "ok: $3"; }

echo "=== v5.1.78 1v1能量挑战领奖触发修复 ==="

echo "[1] 高频触发点已补回（对齐原版 v3.3.1）"
chk "$M" '[self triggerGameCenterExtras5146ForScene:@"ANTFOREST"];' '乐园末尾游戏中心触发仍在'
chk "$M" '// v5.1.78: 对齐原作者 v3.3.1' 'v5.1.78 修复标记存在'
chk "$M" '[self runBackgroundPvpRewardCheckWithForce:NO];' '高频路径调用1v1领奖(force:NO, 600s节流)'

echo "[2] 低频串行兜底仍保留（双保险）"
chk "$M" '[self runBackgroundPvpRewardCheckWithForce:YES];' '串行覆盖兜底调用仍在(force:YES)'

echo "[3] 领奖链完整"
chk "$M" '- (void)runBackgroundPvpRewardCheckWithForce:(BOOL)force' '1v1领奖方法存在'
chk "$M" '[self handlePvpRewardResponse:resData];' '回包分发存在'
chk "$M" 'alipay.antforest.forest.h5.receivePvpRewards' '领奖RPC存在'
chk "$M" 'alipay.antforest.forest.h5.queryPvpHomeInfo' '查询RPC存在'

echo "[4] 防卡死隔离保护未破坏（不能因修领奖把首页死锁bug带回来）"
chk "$P" 'isPkOrChallengeURL(ctrlUrl)' 'PVP页面隔离保护仍在'

echo "ALL PASS check_v5178_pvp_reward"
