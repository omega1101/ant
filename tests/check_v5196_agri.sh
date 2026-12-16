#!/bin/sh
# v5.1.96 助农刮刮乐自动连刮链测试
# 对齐原版 v3.3.2 的 orchardLazyIndex -> 领助农证书 -> 刮刮乐连刮 -> 刷新领肥料链
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
M="${1:-$ROOT/antforest/AntForestManager.m}"
pass=0; fail=0
chk() {
  if grep -Fq -- "$2" "$M"; then echo "  PASS $1"; pass=$((pass+1));
  else echo "  FAIL $1  (missing: $2)"; fail=$((fail+1)); fi
}
echo "=== v5.1.96 助农刮刮乐链 ==="
# 方法定义
chk "发起探测方法定义" '- (void)afAgriSupportCheck96 {'
chk "回包处理方法定义" '- (void)afHandleAgriSupportResponse96:(NSDictionary *)dict {'
# 静态状态
chk "刮刮乐活动ID状态" 'sAgriDrawActId96'
chk "刮卡步数状态" 'sAgriDrawSteps96'
# 入口探测RPC
chk "orchardLazyIndex探测" 'com.alipay.antorchard.orchardLazyIndex'
chk "600s节流守红线" 'now - sLastAgriCheck96 < 600.0'
# 领证书
chk "领助农证书RPC" 'com.alipay.antorchard.claimSupportAgriReward'
# 进场
chk "刮刮乐进场RPC" 'com.alipay.antiepdrawprod.enterDrawActivityantorchard'
# 连刮+单刮
chk "连刮RPC(>=5次)" 'com.alipay.antiepdrawprod.batchDrawantorchard'
chk "单刮RPC" 'com.alipay.antiepdrawprod.drawantorchard'
chk "刮卡步数上限20" 'sAgriDrawSteps96 < 20'
# 刮完刷新领肥料
chk "刮完刷新农场任务领肥料" '[self queryFarmTaskListWithForce:YES];'
# 触发点(复用600s兜底, 不新增定时器)
chk "挂接现有600s兜底调度" '[self afAgriSupportCheck96];'
# 回包分发
chk "回包并行分发给助农处理" '[self afHandleAgriSupportResponse96:dict ?: resData];'
# 回包特征识别(本分支无respId)
chk "payload特征识别刮卡回包" 'resData[@"drawAsset"] != nil || resData[@"drawResultList"] != nil'
# 依赖复用本分支已有符号
chk "复用已有RPC成功判定" 'afIsOrchardRpcOk(resData, dict)'

echo "--- v5.1.96: PASS=$pass FAIL=$fail ---"
[ "$fail" -eq 0 ]
