#!/bin/sh
# v5.1.97: 庄园装扮抽抽乐(绘图机)链 + 喂鸡0g节流 完整性检查
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
M="${1:-$ROOT/antforest/AntForestManager.m}"
pass=0; fail=0
ok(){ echo "  [PASS] $1"; pass=$((pass+1)); }
no(){ echo "  [FAIL] $1"; fail=$((fail+1)); }
chk(){ if grep -Fq -- "$2" "$M"; then ok "$1"; else no "$1"; fi; }
cnt(){ c=$(grep -c -- "$2" "$M"); if [ "$c" -ge "$3" ]; then ok "$1 (=$c)"; else no "$1 (=$c <$3)"; fi; }

echo "===== v5.1.97 绘图机链检查 ====="
chk "绘图机5方法定义" "- (void)afRunManorDrawMachineBackground97 {"
chk "任务列表处理器" "- (void)afHandleManorDrawTaskList97:(NSArray *)taskList taskSceneCode:"
chk "活动查询方法" "- (void)afQueryManorDrawMachineActivityForScene97:"
chk "任务列表查询方法" "- (void)afQueryManorDrawTaskListForScene97:"
chk "领奖方法" "- (void)afReceiveManorDrawTaskAward97:"
chk "风控映射函数" "static BOOL afIsManorRiskRestricted97(void)"
chk "安全任务白名单" "static BOOL afIsSafeManorDrawTask97("
cnt "16静态变量声明齐" "static BOOL sManorDrawRunning97 = NO;" 1
chk "绘图机活动RPC" "com.alipay.antfarm.queryDrawMachineActivity"
chk "日常池入口" "ANTFARM_DAILY_DRAW_TASK"
chk "IP池入口" "ANTFARM_IP_DRAW_TASK"
chk "绘图机2参submit签名" "submitMiniGameEnterEventsForJumpUrl:jumpUrl bridge:bridge"
chk "900s去重" "now - sLastManorDrawMachineRunAt97 < 900.0"
chk "140s看门狗" "140.0 * NSEC_PER_SEC"
chk "风控期不发包映射" "isGlobalRiskStoppedToday() || afSoftRiskCooling72()"

echo "===== 挂接点/回包分发 ====="
chk "runManorTasks挂接入口" "[self afRunManorDrawMachineBackground97];"
chk "任务列表回包分发" "[self afHandleManorDrawTaskList97:taskList taskSceneCode:afDrawScene97];"
chk "活动查询回包处理" "afIsDrawActResp97"
chk "回包return隔离" "sManorDrawRunning97 = NO;"

echo "===== 喂鸡0g节流 ====="
chk "0g节流变量" "static NSTimeInterval lastEmptyFoodLogAt97 = 0;"
chk "0g节流30秒" "nowEmpty97 - lastEmptyFoodLogAt97 > 30.0"
chk "0g提示保留" "背包饲料存量为 0g，需先做任务赚饲料"

echo "===== 红线检查 ====="
if grep -Fq "isManorRiskRestricted()" "$M" && grep -Fq "afIsManorRiskRestricted97" "$M"; then
  # 原版符号不应残留(本分支无定义会编译失败)
  orig=$(grep -c "if (isManorRiskRestricted())" "$M")
  if [ "$orig" -gt 0 ]; then no "原版isManorRiskRestricted残留(=${orig})"; else ok "原版风控符号无残留"; fi
else
  ok "原版风控符号无残留"
fi
if grep -Fq "submitMiniGameEnterEventsForJumpUrl:jumpUrl sceneCode:" "$M"; then no "3参submit残留"; else ok "3参submit无残留"; fi

echo "===== 结果: PASS=$pass FAIL=$fail ====="
[ "$fail" -eq 0 ]