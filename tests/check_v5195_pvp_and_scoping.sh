#!/bin/sh
# v5.1.95: 1V1领奖三步修复 + 多开串号修复
#   1V1: 恢复原版高频触发 + 补后台豁免判定 + 加回包字段诊断
#   串号: Keychain账户按uid隔离 + 统计key按uid作用域(大小号/分身隔离)
#   红线合规：不提额/不缩等待/不加并发/不新增后台自动跑
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
M="$ROOT/antforest/AntForestManager.m"
chk()  { if ! grep -Fq -- "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }
nochk(){ if grep -Fq -- "$2" "$1"; then echo "FAIL(不应存在): $3"; exit 1; fi; echo "ok: $3"; }

echo "--- 1V1 三步修复 ---"
# 1. 高频触发: 进首页聚合路径补挂 PVP 检查
chk "$M" 'v5.1.95: 1V1 领奖恢复原版高频触发' '高频触发注释存在'
chk "$M" 'runBackgroundPvpRewardCheckWithForce:NO];' '前台路径调用PVP检查(force:NO 600s节流)'
# 2. 后台豁免判定: 补回 isOurBackgroundPvpOrRobFlag95, 且不再引用不存在的 sReviveRobFlagScanActiveAt
chk "$M" 'isOurBackgroundPvpOrRobFlag95' '后台PVP回包豁免判定存在'
nochk "$M" 'sReviveRobFlagScanActiveAt < 20.0' '未引用本分支不存在的复活扫描时间戳'
# 3. 回包字段诊断
chk "$M" '🔍诊断·1V1回包判定' '回包字段诊断存在'
chk "$M" 'hasR=%@/%@/%@ waitCnt=%@' '诊断记录hasReward各原值'

echo "--- 核心领奖方法保持(未被破坏) ---"
chk "$M" 'handlePvpRewardResponse:(NSDictionary *)resData' '领奖主方法存在'
chk "$M" 'rpc_af_silent_pvp_claim_' '领奖请求callbackId存在'
chk "$M" 'receivePvpRewards' '领奖RPC存在'

echo "--- 多开串号修复 ---"
# 1. Keychain账户按uid隔离
chk "$M" 'v5.1.95: 统计备份按账号隔离' 'Keychain账户隔离注释'
chk "$M" 'afScopedKey(kAFStatsKeychainAccount70)' 'Keychain账户按uid作用域'
# 2. Keychain旧daily迁移兜底
chk "$M" '老用户迁移 —— scoped 账户无记录' 'Keychain旧账户迁移兜底'
# 3. 统计主key按uid作用域 + 旧key迁移
chk "$M" 'v5.1.95: 统计 key 按账号作用域' '统计key作用域注释'
chk "$M" 'forKey:kTotal95' '累计能量scoped写入'
chk "$M" 'forKey:kToday95' '今日能量scoped写入'
chk "$M" 'forKey:kDate95' '日期scoped写入'
chk "$M" 'afScopedKey(@"totalCollectedEnergy")' '各处统计按uid作用域'
# 4. afp_* 按uid作用域(收球/巡护/赠能)
chk "$M" 'afScopedKey([NSString stringWithFormat:@"afp_collect_cnt_' '收球计数scoped'
chk "$M" 'afScopedKey([NSString stringWithFormat:@"afp_collect_gram_' '收球克数scoped'
chk "$M" 'afScopedKey([NSString stringWithFormat:@"afp_patrol_gram_' '巡护克数scoped'
# 5. 无uid裸key主统计残留应为0(写法: forKey:@"totalCollectedEnergy")
nochk "$M" 'forKey:@"totalCollectedEnergy"' '无uid累计主key已全部scoped'
nochk "$M" 'forKey:@"todayCollectedEnergy"' '无uid今日主key已全部scoped'

echo "ALL PASS: v5.1.95"
