#!/bin/sh
# v5.1.61: 芭芭农场拉取/解析/执行/领奖全面对齐官方 v3.3.0
set -u
source_file="${1:-antforest/AntForestManager.m}"
if [ ! -f "$source_file" ]; then
    echo "❌ source file not found: $source_file"
    exit 1
fi
pass=0
fail=0
chk() {
    desc="$1"
    needle="$2"
    if grep -Fq -- "$needle" "$source_file"; then
        echo "  ✅ $desc"
        pass=$((pass + 1))
    else
        echo "  ❌ $desc"
        fail=$((fail + 1))
    fi
}

echo "[1/5] Checking official farm query / scene filter..."
chk "农场首包走 safeFlushBridge" '[self safeFlushBridge:bridge message:argFarm1 url:urlFarm];'
chk "原始提取数组变量" 'NSMutableArray *rawFoundTasks = [NSMutableArray array];'
chk "过滤 ANTFOREST 场景回包" 'if ([upperScene hasPrefix:@"ANTFOREST"] ||'
chk "过滤 MONOPOLY/LEYUAN 场景回包" '[upperScene containsString:@"MONOPOLY"] ||'

echo "[2/5] Checking official farm finish channel..."
chk "抽抽乐完成走 finishTaskantorchard" 'com.alipay.antieptask.finishTaskantorchard'
chk "常规农场完成走 finishTask NORMAL" 'requestType\":\"NORMAL\",\"sceneCode\":\"%@\",\"source\":\"ANTFARM_ORCHARD\"'
chk "农场完成使用 uid+ts outBizNo" 'NSString *farmOutBiz = [NSString stringWithFormat:@"%@%@", effectiveUid, timeStamp];'

echo "[3/5] Checking official farm receive channel..."
chk "抽抽乐领奖走 receiveTaskAwardantorchard" 'com.alipay.antieptask.receiveTaskAwardantorchard'
chk "常规农场领奖 requestType NORMAL" 'ignoreLimit\":false,\"requestType\":\"NORMAL\"'

echo "[4/5] Checking farm entry isolation..."
chk "通用入口农场任务直接 continue" 'v5.1.61: 对齐官方 v3.3.0 —— 芭芭农场任务统一交由 handleFarmResponse: 专属解析'
chk "农场专属解析注释" '杜绝与 handleVitalityTaskListResponse: 双重入队和原始 ID 噪声'

echo "[5/5] Checking orchardListTask triggerTbTask claim..."
chk "orchardListTask 专属领奖 triggerTbTask" 'operationType\":\"com.alipay.antfarm.triggerTbTask\"'
chk "triggerTbTask 提示日志" '领取已完成任务“%@”肥料（triggerTbTask）'

if [ "$fail" -gt 0 ]; then
    echo "❌ v5.1.61 farm official v3.3.0 checks failed: $fail failed / $pass passed"
    exit 1
fi
echo "✅ v5.1.61 farm official v3.3.0 alignment checks passed ($pass checks)!"
exit 0
