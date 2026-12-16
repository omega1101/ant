#!/bin/sh
# v5.1.85 回归：删除设置页"海洋每日答题（官方v3.3.0）"独立开关 UI
#   功能保持并入"神奇海洋（自动任务）"开关(enableAutoOceanTasks), 仅移除重复开关与布局约束。
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PE="$ROOT/PortEntry.m"
M="$ROOT/antforest/AntForestManager.m"
chk() { if ! grep -Fq -- "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }
nochk(){ if grep -Fq -- "$2" "$1"; then echo "FAIL(不应存在): $3"; exit 1; fi; echo "ok: $3"; }

echo "--- 设置页独立答题开关已彻底移除 ---"
nochk "$PE" 'oceanAnswer' '设置页不再有 oceanAnswer 行/开关/回调'
nochk "$PE" 'toggleOceanAnswer' 'toggleOceanAnswer 回调已删除'
nochk "$PE" 'enableOceanAnswer' '不再读写 enableOceanAnswer 僵尸键'
nochk "$PE" '海洋每日答题' '设置页与日志 header 不再出现独立答题项'

echo "--- 布局约束正确重接(reward 接 oceanTasks, 无悬空约束) ---"
chk "$PE" '[reward.topAnchor constraintEqualToAnchor:oceanTasks.bottomAnchor constant:12]' 'reward 行上移接在 oceanTasks 之后'
nochk "$PE" 'reward.topAnchor constraintEqualToAnchor:oceanAnswer' '无悬空 reward->oceanAnswer 约束'
nochk "$PE" '[contentView addSubview:oceanAnswer]' '无悬空 addSubview'

echo "--- 功能仍并入神奇海洋自动任务开关 ---"
chk "$PE" 'detail:@"森林首页后台自动完成海洋日常任务与每日答题领奖"' '海洋自动任务开关说明含每日答题'
chk "$M" 'if (self.enableAutoOceanTasks && isWithinTaskActiveHours()) {' '答题门禁跟随 enableAutoOceanTasks'
chk "$M" 'v5.1.84 E: 海洋每日答题并入' '答题并入说明保留'

echo "ALL PASS v5185 (删除答题独立开关 UI)"
