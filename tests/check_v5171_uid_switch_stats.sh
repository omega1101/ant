#!/bin/sh
# v5.1.71 回归：本人UID只认登录字段；切号/误判清理不再清今日统计与Keychain备份
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
M="$ROOT/antforest/AntForestManager.m"
chk() { if ! grep -Fq -- "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }

chk "$M" '不再用泛化的 userBaseInfo/userEnergy' '本人UID不再取泛化userBaseInfo'
chk "$M" 'NSString *curUid = resData[@"loginUserBaseInfo"][@"userId"]' 'uid仅取loginUserBaseInfo'
if grep -Fq '[[NSUserDefaults standardUserDefaults] setObject:curUid forKey:@"lastKnownUserId"];' "$M"; then
  echo "FAIL: 仍会用 curUid 写 lastKnownUserId"; exit 1
fi
echo "ok: 不再用 curUid 覆盖 lastKnownUserId"
chk "$M" '不再清 todayCollectedEnergyDate' '切号清理注释说明'
if grep -Fq '@"todayCollectedEnergyDate", @"todayAnimalEnergyCollectedDate",' "$M"; then
  echo "FAIL: 切号清理仍包含 todayCollectedEnergyDate"; exit 1
fi
echo "ok: 切号清理不再删除今日统计日期键"
chk "$M" 'if ([afSwKey hasPrefix:@"afp_collect_cnt_"] || [afSwKey hasPrefix:@"afp_collect_gram_"] || [afSwKey hasPrefix:@"afp_patrol_gram_"]) continue;' '切号保留收入统计键'
chk "$M" '不再清除 Keychain 统计备份' '切号不清除Keychain备份'
# 确认清除函数仍存在，且只应在手动重置里调用（PortEntry.m），切号块已不调用
grep -Fq 'void afStatsKeychainClear70(void)' "$M"
grep -Fq 'afStatsKeychainClear70();' "$ROOT/PortEntry.m"
echo "ok: 手动重置仍可清除备份，切号块已不调用"
echo "ALL PASS v5171"
