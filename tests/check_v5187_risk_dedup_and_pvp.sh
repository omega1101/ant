#!/bin/sh
# v5.1.87 回归：
#   1) 软风控退避去重：同一次限流/同一波多模块命中只算一次，降温期内只续期不叠退避等级
#   2) 扩展 wave 与 PK 榜全量 96 包错峰 60s，避免同分钟叠加触发服务端限流
#   3) 1V1 能量挑战：待领检测兜底递归 hasReward；领奖回包留痕；扩展 pvp 任一 hasReward 即领
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
M="$ROOT/antforest/AntForestManager.m"
E="$ROOT/antforest/AntForestExtModules.m"
chk() { if ! grep -Fq -- "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }
nochk(){ if grep -Fq -- "$2" "$1"; then echo "FAIL(不应存在): $3"; exit 1; fi; echo "ok: $3"; }
# 兼容 v5.1.89 把 wave 读端从 afPkLastBulkTs87 统一为 afHeavyBulkTs89(闸门)
chkany(){ for c in "$2" "$3"; do if grep -Fq -- "$c" "$1"; then echo "ok: $4"; return 0; fi; done; echo "FAIL: $4"; exit 1; }

echo "--- 1 软风控退避去重(Manager + Ext) ---"
chk "$M" 'NSTimeInterval prevCool87 = [d doubleForKey:@"afSoftRiskCooldownUntil72"];' 'Manager 降温期内去重'
chk "$M" 'if (now + 180.0 > prevCool87) [d setDouble:(now + 180.0) forKey:@"afSoftRiskCooldownUntil72"];' 'Manager 只保底续期3分钟'
chk "$E" 'NSTimeInterval prevCool87 = [d doubleForKey:@"afSoftRiskCooldownUntil72"];' 'Ext 降温期内去重'
chk "$E" 'if (now + 180.0 > prevCool87) [d setDouble:(now + 180.0) forKey:@"afSoftRiskCooldownUntil72"];' 'Ext 只保底续期3分钟'
chk "$E" 'sAfExtRiskAbort81 = YES;' '急停标志仍在(先置位再判去重)'

echo "--- 2 PK 全量 与 扩展 wave 错峰 ---"
chk "$M" 'setDouble:afPkLaunchNow forKey:@"afPkLastBulkTs87"];' 'PK 全量起点落盘'
chkany "$E" 'doubleForKey:@"afPkLastBulkTs87"];' 'doubleForKey:@"afHeavyBulkTs89"];' '扩展读取闸门起点(PK旧键/统一新键均可)'
chk "$E" 'if (pkBulkTs87 > 0 && nowDispatch74 >= pkBulkTs87 && nowDispatch74 - pkBulkTs87 < 60.0) {' 'PK 后60s内顺延'
chk "$E" 'sAfExtWaveLastDispatch74 = nowDispatch74 + offset87;' '90s去重按顺延后起点计'
chk "$E" 'NSTimeInterval delay5116 = offset87 + (double)idx * gap5116 + jitter5116;' '模块延迟叠加 offset'
chk "$E" 'if (offset87 > 0) {' '汇总延时同步顺延'
nochk "$E" 'gap5116 = 2.' '未改模块间隔(只顺延不减速)'

echo "--- 3 1V1 能量挑战 待领检测/领取增强 ---"
chk "$M" 'NSMutableArray *afStack87 = [NSMutableArray array];' '待领检测递归扫描'
chk "$M" 'if ([afFlag87 isKindOfClass:NSNumber.class] && [afFlag87 boolValue]) { hasReward = YES; break; }' '任一 hasReward 为真即判待领'
chk "$M" 'if (self.enableAutoRewardTasks && [respId containsString:@"af_silent_pvp_claim_"]) {' '领奖回包留痕'
chk "$M" '🔍诊断·1V1领奖回包 code=%@ memo=%@ receivedRewards=%ld' '回包诊断含 code/memo/received'
chk "$M" 'alipay.antforest.forest.h5.receivePvpRewards' '领奖RPC仍在'
chk "$E" "var hs=walk(r,'hasReward',[],0),hr=false;" '扩展pvp扫描全部 hasReward'
chk "$E" "waitToReceiveRewardCount" '扩展pvp补待领计数判定'

echo "ALL PASS v5187 (退避去重 + PK错峰 + 1V1待领增强)"
