#!/bin/sh
# v5.1.98: 第三方导流/淘宝任务领奖链(对齐 v3.3.2 分支A/B, bridge-only) 完整性检查
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
M="${1:-$ROOT/antforest/AntForestManager.m}"
pass=0; fail=0
ok(){ echo "  [PASS] $1"; pass=$((pass+1)); }
no(){ echo "  [FAIL] $1"; fail=$((fail+1)); }
chk(){ if grep -Fq -- "$2" "$M"; then ok "$1"; else no "$1"; fi; }

echo "===== v5.1.98 第三方导流领奖链检查 ====="
# 静态状态
chk "schema待处理map" "static NSMutableDictionary<NSString *, NSMutableDictionary *> *sPendingTpSchemaMap98 = nil;"
chk "schema待处理queue" "static NSMutableArray<NSMutableDictionary *> *sPendingTpSchemaQueue98 = nil;"
chk "schema时间戳" "static NSTimeInterval sLastTpSchemaAt98 = 0;"
# 辅助函数
chk "token清洗函数" "static NSString *afTrimTpToken98(id s) {"
chk "external_task_param提取" "static NSString *afExtractExtParam98(NSString *url, NSString *key) {"
chk "淘宝自管场景判定" "static BOOL afIsTaobaoSelfScene98(NSString *sceneCode) {"
# bridge-only 方法
chk "lifeFinish bridge上报" "-(void)sendTpLifeFinishMtop98:"
chk "farmNotify bridge上报" "-(void)sendTpFarmNotifyMtop98:"
chk "schema回包处理" "-(void)handleThirdPartyCallAppSchemaResponse98:"
# 5参主体 + 4参wrapper
chk "4参wrapper" "-(void)submitThirdPartyJumpMtopForJumpUrl:(NSString *)jumpUrl sceneCode:(NSString *)sceneCode taskType:(NSString *)taskType bridge:(PSDJsBridge *)bridge {"
chk "5参主体" "-(void)submitThirdPartyJumpMtopForJumpUrl:(NSString *)jumpUrl sceneCode:(NSString *)sceneCode taskType:(NSString *)taskType taskTitle:(NSString *)taskTitle bridge:(PSDJsBridge *)bridge {"
# 分支A/B 关键RPC
chk "分支A queryCallAppSchema" "alipay.antmember.callApp.queryCallAppSchema"
chk "分支A 回包callback前缀" "rpc_tp_schema_"
chk "分支A notifyAlipayTaskFinish" "mtop.tmall.farm.orchard.task.notifyAlipayTaskFinish"
chk "分支B achievement" "achievement.antFinishTask"
chk "分支A 1.6s回落" "1.6 * NSEC_PER_SEC"
chk "回包分发挂接" "handleThirdPartyCallAppSchemaResponse98:dict respId:respId"
# 调用点5参
chk "调用点1带title" "taskType:taskType taskTitle:title bridge:bridge"
chk "调用点2带title" "taskType:taskId taskTitle:title bridge:bridge"
# 低风险: 未引入直连Mtop方法定义(只查OC方法定义签名, 注释里的说明不算)
if grep -Fq -- "invokeTaobaoH5MtopApi:(NSString" "$M"; then no "未引入直连Mtop(实际引入方法定义)"; else ok "未引入直连Mtop方法定义(bridge-only)"; fi

echo "PASS=$pass FAIL=$fail"
[ "$fail" -eq 0 ]
