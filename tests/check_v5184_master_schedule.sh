#!/bin/sh
# v5.1.84 回归：调度治理（串行覆盖改真兜底 / 软信号全局收手 / 前台去重错峰）
#   + 蚂蚁新村&新村摆摊合二为一 + 海洋答题并入海洋任务开关
#   全部为局部锚点改动, 动作链/字典保留, 可逆。
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
M="$ROOT/antforest/AntForestManager.m"
E="$ROOT/antforest/AntForestExtModules.m"
chk() { if ! grep -Fq -- "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }
nochk(){ if grep -Fq -- "$2" "$1"; then echo "FAIL(不应存在): $3"; exit 1; fi; echo "ok: $3"; }

echo "--- A 串行覆盖改真兜底(治本: 消除与聚合调度重复铺开) ---"
nochk "$M" 'if (sLastHomeAggregate > 0 && now5114 - sLastHomeAggregate < 1200.0) return;' 'v5.1.86 已取消20min整轮跳过(恢复15min节奏)'
chk "$M" 'v5.1.86: 取消 v5.1.84' 'v5.1.86 恢复串行15min节奏说明'
chk "$M" 'if (afRunMode90 == 0 && !isNewDay5114 && now5114 - sAfSerialCovLastDoneAt5114 < 900.0) return;' '原15min节流保留(兜底节奏)'

echo "--- B 软信号全局收手(降温期批量发包线停手) ---"
chk "$M" 'if (afSoftRiskCooling72()) { recordTaskDecision(@"能量雨后台RPC", @"降温跳过"' '能量雨后台降温跳过'
chk "$M" 'if (afSoftRiskCooling72()) { recordTaskDecision(@"打地鼠后台RPC", @"降温跳过"' '打地鼠后台降温跳过'
chk "$M" 'if (afSoftRiskCooling72()) { recordTaskDecision(@"庄园后台RPC", @"降温跳过"' '庄园后台降温跳过'
chk "$M" 'if (afSoftRiskCooling72()) return; // v5.1.84 B: 软风控降温期不发起PK榜' 'PK榜降温跳过'

echo "--- C 前台去重+错峰(扫描1.2s / 聚合6s；force 6->3条) ---"
chk "$M" '(int64_t)(1200 * NSEC_PER_MSEC)' '能量扫描1200ms'
chk "$M" '(int64_t)(6000 * NSEC_PER_MSEC)' '聚合调度6000ms'
chk "$M" 'if (afm.enableAutoTasks) [afm launchAllEnabledTaskPullsFromForestHome];' '聚合调度调用保留'
FG=$(sed -n '/UIApplicationDidBecomeActiveNotification/,/^        }];/p' "$M")
for op in queryMonopolyTaskListWithForce queryAIFishTaskListWithForce queryOceanTaskListWithForce queryFarmTaskListWithForce; do
  if printf '%s' "$FG" | grep -Fq "$op"; then echo "FAIL: 前台仍重复 $op"; exit 1; fi
  echo "ok: 前台已去重 $op"
done
for keep in queryDodoTaskListWithForce queryVitalityTaskListWithForce queryUsingCreatureInfo; do
  printf '%s' "$FG" | grep -Fq "$keep" || { echo "FAIL: 前台应保留 $keep"; exit 1; }
  echo "ok: 前台保留 $keep"
done

echo "--- D 蚂蚁新村 + 新村摆摊合二为一 ---"
REG=$(sed -n '/AFExtModuleIds(void)/,/^}/p' "$E")
if printf '%s' "$REG" | grep -Fq '"antstallshop"'; then echo "FAIL: antstallshop 仍在注册数组"; exit 1; fi
echo "ok: antstallshop 已从注册数组移除(面板不再单列)"
printf '%s' "$REG" | grep -Fq '"antstall"' || { echo "FAIL: antstall 应保留"; exit 1; }
echo "ok: antstall 保留"
chk "$E" 'if ([mid isEqualToString:@"antstall"] && [self enabledForModule:@"antstallshop"]) [self runModule:@"antstallshop"];' 'wave里antstall顺带触发摆摊'
chk "$E" 'if ([mid isEqualToString:@"antstallshop"]) {' '摆摊动作链保留(可逆)'
chk "$E" '自动收摊并到好友空摊位重摆' '摆摊说明文案保留'

echo "--- E 海洋答题并入海洋任务开关 ---"
nochk "$M" 'if (self.enableAutoOceanTasks && afAnswerOn519' '独立答题门禁已移除'
chk "$M" 'if (self.enableAutoOceanTasks && isWithinTaskActiveHours()) {' '答题跟随海洋任务开关'
chk "$M" 'v5.1.84 E: 海洋每日答题并入' '答题并入说明'

echo "ALL PASS v5184 (调度治理 + 两项功能合并)"
