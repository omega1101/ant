#!/bin/sh
# v5.1.90 三态调度语义移植 (v3.3.2 runMode 0/1/2)
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${1:-$ROOT/antforest}"
M="$SRC/AntForestManager.m"
chk()  { if ! grep -Fq -- "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }
nochk(){ if grep -Fq -- "$2" "$1"; then echo "FAIL(不应存在): $3"; exit 1; fi; echo "ok: $3"; }

echo "--- 三态状态变量声明 ---"
chk "$M" 'static NSString *sAfCovCompletedDay90 = nil;' '首轮完成日变量'
chk "$M" 'static NSTimeInterval sAfCovLastDoneAt90 = 0;' '统一间隔锚点变量'
chk "$M" 'static BOOL sAfCovGapFillPending90 = NO;' '补漏标记变量'
chk "$M" 'static NSInteger gAfCovRunMode90 = 0;' '运行模式变量已声明(防未定义编译错)'

echo "--- 三态判定逻辑 ---"
chk "$M" 'NSInteger afRunMode90 = 0;' 'runMode局部变量'
chk "$M" 'if ([sAfCovCompletedDay90 isEqualToString:today5114]) {' '封板判定'
chk "$M" 'if (sAfCovGapFillPending90 && sAfCovGapFillCount90 < 2) {' '补漏条件(最多2次)'
chk "$M" 'if (now5114 - sAfCovLastDoneAt90 < 1500.0) return; // 补漏间隔25min' '补漏间隔25min'
chk "$M" 'sAfCovScoutCount90 < 2 && (now5114 - sAfCovLastDoneAt90 >= 14400.0)' '侦察间隔4h每天<=2次'
chk "$M" 'afRunMode90 = 1;' 'runMode1补漏'
chk "$M" 'afRunMode90 = 2;' 'runMode2侦察'

echo "--- 轮末持久化标记 ---"
chk "$M" 'sAfCovCompletedDay90 = [today90 copy];' '首轮封板写完成日'
chk "$M" 'sAfCovGapFillPending90 = sAfCovRoundHadWork90;' '按实际执行决定补漏'
chk "$M" 'sAfCovLastDoneAt90 = nowS5114; // 统一锚点' '轮末刷新统一锚点'
chk "$M" '[ud90 synchronize];' '持久化落地'

echo "--- 工作标记 ---"
chk "$M" 'if (step5114) { sAfCovRoundHadWork90 = YES; step5114(); }' 'step执行标记有工作'

echo "--- 复用现有方法名(未引入v3.3.2缺失方法) ---"
chk "$M" '[steps5114 addObject:^{ [self afRunRain509:YES]; }];' '复用能量雨现有方法'
nochk "$M" 'runBackgroundEnergyRainWithForce' '未引入原版缺失方法'

echo "ALL PASS v5.1.90 tri-state schedule"
