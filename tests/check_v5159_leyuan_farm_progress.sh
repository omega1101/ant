#!/bin/sh
set -eu

source_file="$(dirname "$0")/../antforest/AntForestManager.m"
entry_file="$(dirname "$0")/../PortEntry.m"

chk() {
  if ! grep -Fq -- "$2" "$3"; then
    echo "FAIL: $1 (missing: $2 in $3)"
    exit 1
  fi
}

echo "[1/5] Checking v5.1.59 shared task identity/dedupe + farm truth helpers..."
chk "任务身份 helper" 'static NSString *afTaskIdentity59(id task)' "$source_file"
chk "任务行去重 helper" 'static NSArray<NSDictionary *> *afDedupeTaskRows59(NSArray *rows)' "$source_file"
chk "农场真值统计 helper" 'static void afFarmTruthForRows59(NSArray *rows, NSInteger *outTotal, NSInteger *outDone, NSInteger *outManual)' "$source_file"
chk "农场真值落盘 helper" 'static void afStoreFarmServerTruth59(NSInteger total, NSInteger done, NSInteger manual)' "$source_file"
chk "农场真值键 total" 'afp_farm_srv_total_%@' "$source_file"
chk "农场真值键 done" 'afp_farm_srv_done_%@' "$source_file"
chk "农场真值键 manual" 'afp_farm_srv_manual_%@' "$source_file"

echo "[2/5] Checking leyuan dedupe + playInfo + manual truth counting..."
chk "乐园列表按身份去重" '[allTaskList setArray:afLyDeduped59];' "$source_file"
chk "乐园并入 taskTriggerPlayInfo" 'afLyPlayInfo59[@"taskList"]' "$source_file"
chk "乐园手动类单列统计" 'afLyManual59++' "$source_file"
chk "乐园手动类不再算完成" 'if (afLyUnfin4867) {' "$source_file"
chk "乐园进度行服务端真值文案" '任务 %lu/%lu（%lu%%）' "$source_file"
chk "乐园进度行无法自动完成" '无法自动完成 %lu 项' "$source_file"
if grep -Fq '已完成 %lu/%lu 项（%lu%%）· 待办 %lu' "$source_file"; then
  echo "FAIL: 乐园旧版“已完成 X/Y · 待办 N”文案仍在"
  exit 1
fi

echo "[3/5] Checking farm progress truth line + RECEIVED-before-manual fix..."
chk "农场服务端真值分支" 'BOOL afFarmSrvMode59 = NO;' "$source_file"
chk "农场进度行不再追加含跳过" 'if (skipped > 0 && !afOceanSrvMode58 && !afFarmSrvMode59) {' "$source_file"
chk "农场进度优先服务端真值" 'NSInteger afSrvT59 = [[d objectForKey:[NSString stringWithFormat:@"afp_farm_srv_total_%@", day]] integerValue];' "$source_file"
chk "农场兜底 pending 去重" 'afPendingKeys59' "$source_file"
chk "农场回包解析先行去重" 'allFoundTasks = [afDedupeTaskRows59(allFoundTasks) mutableCopy];' "$source_file"
chk "农场 RECEIVED 先于手动词" 'if (![taskStatus isEqualToString:@"RECEIVED"] && afFarmManualWord) {' "$source_file"
chk "农场回包写服务端真值" 'afStoreFarmServerTruth59(afFarmTruthTotal59, afFarmTruthDone59, afFarmTruthManual59);' "$source_file"

echo "[4/5] Checking forest-home background farm + manor execution..."
chk "农场主列表接口 orchardListTask" 'com.alipay.antfarm.orchardListTask' "$source_file"
chk "抽抽乐次数接口 listTaskantorchard" 'com.alipay.antieptask.listTaskantorchard' "$source_file"
chk "农场发包走 safeFlushBridge" '[self safeFlushBridge:bridge message:argFarmList59 url:urlFarm];' "$source_file"
chk "通用网关回包刷新农场真值" 'afFarmTruthForRows59(afFarmRows59, &afFT59, &afFD59, &afFM59);' "$source_file"
if grep -Fq 'if (!self.enableAutoFarmTasks || !self.farmBridge) continue;' "$source_file"; then
  echo "FAIL: 农场分支仍硬依赖 farmBridge"
  exit 1
fi
chk "农场分支专属回包防双入队" 'if ([opType containsString:@"farm"] || [opType containsString:@"orchard"] || [opType containsString:@"baba"]) continue;' "$source_file"
farm_fallback_count=$(grep -Fc 'bridge = self.farmBridge ?: self.rewardTaskBridge ?: self.jsBridge;' "$source_file")
if [ "$farm_fallback_count" -lt 2 ]; then
  echo "FAIL: finish/receive 农场桥兜底缺失 (count=$farm_fallback_count)"
  exit 1
fi
chk "庄园桥兜底 finish/receive" 'bridge = self.manorBridge ?: self.jsBridge ?: self.rewardTaskBridge;' "$source_file"
if grep -Fq 'PSDJsBridge *bridge = (self.manorBridge && self.manorBridge != self.jsBridge) ? self.manorBridge : nil;' "$source_file"; then
  echo "FAIL: 仍有庄园函数硬依赖独立 manorBridge"
  exit 1
fi
chk "庄园首页槽位取消 manorBridge 门禁" 'if (weakSelf.enableAutoTasks && weakSelf.enableAutoManor) {' "$source_file"
chk "投喂无桥明确提示" '本轮跳过投喂' "$source_file"

echo "[5/5] Checking overview parser still understands manual count..."
chk "速览解析无法自动完成" '无法自动完成 ' "$entry_file"

echo "✅ v5.1.59 leyuan/farm progress + home background checks passed!"
