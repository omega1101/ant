#!/bin/sh
# v5.1.65 回归：新版保护地任务按区域码拉取 + 完成通道 H5 + 首页桥兜底 + 清单诊断
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
M="$ROOT/antforest/AntForestManager.m"
chk() { if ! grep -Fq "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }
cnt() { n=$(grep -Fc "$2" "$1" || true); if [ "$n" -lt "$3" ]; then echo "FAIL: $4 (count=$n < $3)"; exit 1; fi; echo "ok: $4 (count=$n)"; }

chk "$M" 'lastMonopolyRegionCode' '保存/读取保护地区域码'
chk "$M" '\"extend\":{\"regionCode\"' '拉任务带 extend.regionCode'
chk "$M" '\"zoneId\":\"Asia/Shanghai\"' '拉任务带 zoneId'
chk "$M" 'yushudongzhongbaohudi' '默认区域：于树洞中'
chk "$M" 'hongshandongwuyuan' '默认区域：红山动物园'
chk "$M" 'rpc_mono_region_' '按区域请求 callbackId 标记'
chk "$M" '按区域拉任务 regions=' '区域拉取诊断日志'
chk "$M" 'NSString *ogReqType5165 = isMonopolyScene ? @"H5" : @"RPC";' '保护地 finishTaskopengreen requestType=H5'
chk "$M" 'setObject:afMonoReg5165 forKey:@"lastMonopolyRegionCode"' '回包记住当前区域码'
cnt "$M" 'bridge = self.monopolyBridge ?: self.rewardTaskBridge ?: self.jsBridge;' 2 '保护地申请/队列桥兜底'
cnt "$M" 'if (isMonopolyScene && !bridge) bridge = self.rewardTaskBridge ?: self.jsBridge;' 2 '保护地完成/领奖桥兜底'
chk "$M" '🔍诊断·保护地清单' '保护地清单诊断'
chk "$M" '🔍诊断·保护地解析' '保护地解析诊断'
chk "$M" 'afUpsertCategoryProgressLine:@"保护地"' '保护地进度行'
echo "ALL PASS v5165"
