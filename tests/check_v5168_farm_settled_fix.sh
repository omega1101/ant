#!/bin/sh
# v5.1.68 回归：农场失败缓存任务计入“无法自动完成”，收尾判定放宽；切前台补跑能量扫描与聚合调度
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
M="$ROOT/antforest/AntForestManager.m"
chk() { if ! grep -Fq "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }

chk "$M" 'BOOL failedBlocked68 = NO;' '失败缓存命中标记变量'
chk "$M" 'failedBlocked68 = [gDailyFailedTasks containsObject:' '按 sceneCode:taskType 查失败缓存'
chk "$M" 'if (manualWord || failedBlocked68 || (todoLike && !isSafeFarmTask(taskType, title))) manual++;' '失败缓存任务计入无法自动完成'
chk "$M" 'if (afRemain67 < 0) afRemain67 = 0;' '剩余未完成下限保护'
chk "$M" 'BOOL afSettled67 = (tasks.count == 0) && afQueueEmpty67 && (afRemain67 >= 0);' '收尾判定放宽（队列空+无新任务）'
chk "$M" 'sAfLastFgScan68' '切前台补跑能量扫描冷却戳'
chk "$M" '收取 · 切回前台，补跑一轮能量扫描' '切前台补跑能量扫描日志'
chk "$M" 'if (afm.enableAutoTasks) [afm launchAllEnabledTaskPullsFromForestHome];' '切前台同时补跑首页聚合调度'
echo "ALL PASS v5168"
