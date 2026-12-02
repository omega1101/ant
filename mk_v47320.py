#!/usr/bin/env python3.11
# -*- coding: utf-8 -*-
# v4.7.32: 修复农场进度行"最近"串台到寻宝任务的问题（用户 00:25 日志）
#   根因：回包分发里 isFarmOpOrBridge 的 farmBridge!=jsBridge 兜底过宽，
#   寻宝/领奖页独立 bridge 时，com.alipay.antieptask.receiveTaskAwardopengreen
#   这类不含 farm 字样的回包被误当农场回包 → handleFarmResponse 把寻宝任务
#   "【限时】玩游戏得2次机会"当农场任务入队，农场进度行分母被写成递归上限 150。
#   修复：无农场显式数据时，通用任务中心/寻宝/领奖 opType 不走 farmBridge 兜底。
#   真实农场回包（opType 含 farm/orchard/baba 或带 manureFactory 等）通道保持不变。
import base64, gzip, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
PREV = os.path.join(HERE, 'af_payload_v47310.b64')
OUT  = os.path.join(HERE, 'af_payload_v47320.b64')
MGR  = 'antforest/AntForestManager.m'

prev = json.loads(gzip.decompress(base64.b64decode(open(PREV, encoding='utf-8').read().strip())))

rules = []
def add(name, old, new):
    rules.append([MGR, name, old, new])

add('V4732-01-farm-bridge-gate',
'''                BOOL isForestOp = [opType containsString:@"forest"] || [opType containsString:@"antmember.forest"];
                BOOL isFarmOpOrBridge = [opType containsString:@"farm"] || [opType containsString:@"orchard"] || [opType containsString:@"baba"] ||
                                        (self.farmBridge && self.farmBridge != self.jsBridge);
                BOOL hasFarmExplicitData = resData[@"manureFactory"] || dict[@"manureFactory"] ||
                                           resData[@"balloonCooper"] || dict[@"balloonCooper"] ||
                                           resData[@"helpFarmChannelConfig"] || dict[@"helpFarmChannelConfig"];
                if (self.enableAutoFarmTasks && !isForestOp && (isFarmOpOrBridge || hasFarmExplicitData)) {
                    [self handleFarmResponse:dict ?: resData];
                }''',
'''                BOOL isForestOp = [opType containsString:@"forest"] || [opType containsString:@"antmember.forest"];
                // v4.7.32 串台修复：寻宝/领奖/任务中心的通用 opengreen 回包（com.alipay.antieptask.*、
                // draw、exchangeVitality 等）不含 farm 字样，却会被 farmBridge!=jsBridge 兜底误吞，
                // 把寻宝任务当农场任务入队、农场进度行"最近"串成寻宝任务。无农场显式数据时排除这类回包。
                BOOL isNonFarmTaskResp = [opType containsString:@"antieptask"] || [opType containsString:@"draw"] ||
                                         [opType containsString:@"exchangeVitality"] || [opType containsString:@"receiveTaskAward"] ||
                                         [opType containsString:@"finishTask"] || [opType containsString:@"queryCommonSign"] ||
                                         [opType containsString:@"queryTaskList"] || [opType containsString:@"antiep.sign"];
                BOOL isFarmOpOrBridge = [opType containsString:@"farm"] || [opType containsString:@"orchard"] || [opType containsString:@"baba"] ||
                                        ((self.farmBridge && self.farmBridge != self.jsBridge) && !isNonFarmTaskResp);
                BOOL hasFarmExplicitData = resData[@"manureFactory"] || dict[@"manureFactory"] ||
                                           resData[@"balloonCooper"] || dict[@"balloonCooper"] ||
                                           resData[@"helpFarmChannelConfig"] || dict[@"helpFarmChannelConfig"];
                if (self.enableAutoFarmTasks && !isForestOp && (isFarmOpOrBridge || hasFarmExplicitData)) {
                    [self handleFarmResponse:dict ?: resData];
                }''')

# ---------- 端到端重放 ----------
allrules = prev + rules
files = {}
def get(f):
    if f not in files:
        files[f] = open(os.path.join(HERE, f), encoding='utf-8').read()
    return files[f]

applied = skipped = 0
for f, name, old, new in allrules:
    txt = get(f)
    if new in txt:
        skipped += 1
        continue
    c = txt.count(old)
    if c != 1:
        print(f'ANCHOR FAIL {name} count={c}', file=sys.stderr)
        sys.exit(1)
    files[f] = txt.replace(old, new, 1)
    applied += 1
print(f'端到端重放 OK: applied={applied} skipped={skipped} total={len(allrules)}')

src = files[MGR]
assert 'v4.7.32 串台修复' in src, '新规则未注入'
assert 'isNonFarmTaskResp' in src, 'isNonFarmTaskResp 未注入'
print('v4.7.32 农场串台修复注入确认')

blob = json.dumps(allrules, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
open(OUT, 'wb').write(base64.b64encode(gzip.compress(blob)))
print(f'OK: {os.path.basename(OUT)} rules={len(allrules)} (prev={len(prev)} + {len(rules)})')
