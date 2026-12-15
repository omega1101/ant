#!/bin/sh
# v5.1.69 回归：农场 FINISHED/CAN_RECEIVE 计入已完成；待领任务重试上限 2 次并停止循环
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
M="$ROOT/antforest/AntForestManager.m"
chk() { if ! grep -Fq "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }

chk "$M" 'if ([status isEqualToString:@"RECEIVED"] || [status isEqualToString:@"FINISHED"] || [status isEqualToString:@"CAN_RECEIVE"]) { done++; continue; }' '待领状态计入已完成'
chk "$M" 'BOOL afClaimBlocked69 = NO;' '待领重试上限变量'
chk "$M" 'afClaimTries69 = [gFarmTaskRetryCounts[taskKey] integerValue] + 1;' '待领重试计数'
chk "$M" 'if (afClaimTries69 >= 2 && taskKey.length) {' '达到 2 次写入当天失败缓存'
chk "$M" 'if (afClaimBlocked69) {' '已拦截待领任务直接跳过'
chk "$M" '已完成但多次领奖未成功，已停止重试（进度按已完成计）' '停止重试日志'
chk "$M" '不再每轮清除失败缓存/重试计数' 'canClaim 不再清失败缓存'
if grep -Fq 'if ([gDailyFailedTasks containsObject:taskKey]) [gDailyFailedTasks removeObject:taskKey];' "$M"; then
  echo "FAIL: 仍存在 canClaim 清失败缓存"; exit 1
fi
echo "ok: canClaim 不再清失败缓存"
echo "ALL PASS v5169"
