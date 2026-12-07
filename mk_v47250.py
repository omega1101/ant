#!/usr/bin/env python3.11
# v4.7.25: ①芝麻幽灵失败计数真修复(局部变量fails未同步) ②日志增强四类
#   参照 Sesame-GR/Sesame-BM/sesame-m-gr 的日志设定：
#     分类 + 每轮汇总 + 成功明细 + 错误独立通道 + 关键节点骨架
import base64, gzip, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
PREV = os.path.join(HERE, 'af_payload_v47240.b64')
OUT  = os.path.join(HERE, 'af_payload_v47250.b64')

prev = json.loads(gzip.decompress(base64.b64decode(open(PREV, encoding='utf-8').read().strip())))
MGR  = 'antforest/AntForestManager.m'
EXT  = 'antforest/AntForestExtModules.m'

# 从已应用 v47240 的完整源码取锚点（工作副本是基线，必须用 /tmp/afsrc47240）
mgr = open('/tmp/afsrc47240/antforest/AntForestManager.m', encoding='utf-8').read()
ext = open('/tmp/afsrc47240/antforest/AntForestExtModules.m', encoding='utf-8').read()

rules = []

# ---------- V4725-01: 芝麻幽灵失败计数真修复 ----------
old1 = ('        if (!broken && fails > 0 && fails < kAFExtFailThreshold) {\n'
        '            self.failCount[mid] = @(0);\n'
        '            [self saveCounter:mid prefix:kAFExtFailPrefix value:0];\n'
        '        }\n'
        '        if (broken || fails > 0) {')
new1 = ('        if (!broken && fails > 0 && fails < kAFExtFailThreshold) {\n'
        '            self.failCount[mid] = @(0);\n'
        '            [self saveCounter:mid prefix:kAFExtFailPrefix value:0];\n'
        '            fails = 0;  // v4.7.25: 同步局部变量——v4.7.24漏改此处，导致下面仍用旧值误报\n'
        '        }\n'
        '        if (broken || fails > 0) {')
assert ext.count(old1) == 1, ('A-ext-ghost', ext.count(old1))
rules.append([EXT, 'V4725-01-ghost-failcount-localvar', old1, new1])

# ---------- V4725-02a: 每轮战果-静态计数变量 ----------
old2a = 'static NSInteger afShieldSkipRoundCount = 0;  // v4.7.9：本轮保护罩跳过好友数（刷屏合并）'
new2a = ('static NSInteger afShieldSkipRoundCount = 0;  // v4.7.9：本轮保护罩跳过好友数（刷屏合并）\n'
         'static NSInteger afRoundCollectBalls = 0;  // v4.7.25: 本轮收取能量球数（汇总用）\n'
         'static NSInteger afRoundCollectGrams = 0;  // v4.7.25: 本轮收取能量克数（汇总用）')
assert mgr.count(old2a) == 1, ('A-static', mgr.count(old2a))
rules.append([MGR, 'V4725-02a-round-summary-static', old2a, new2a])

# ---------- V4725-02b: 每轮战果-recordStage开头解析累加 ----------
old2b = ('    NSString *out = stage;\n'
         '    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;\n'
         '    NSString *dayKey = getCurrentDateString();')
new2b = ('    NSString *out = stage;\n'
         '    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;\n'
         '    NSString *dayKey = getCurrentDateString();\n'
         '\n'
         '    // v4.7.25 每轮战果：在单一入口解析\"成功收取…能量：X g\"，累计本轮球数/克数。\n'
         '    //  扫描开始时清零；扫描完成时由 V4725-02c 输出汇总行。\n'
         '    if ([stage hasPrefix:@"本轮扫描开始"] || [stage hasPrefix:@"⚡️ 早间黄金时段"]) {\n'
         '        afRoundCollectBalls = 0;\n'
         '        afRoundCollectGrams = 0;\n'
         '    } else if ([stage rangeOfString:@"成功收取"].location != NSNotFound &&\n'
         '               [stage rangeOfString:@"能量："].location != NSNotFound) {\n'
         '        afRoundCollectBalls++;\n'
         '        NSRange afG = [stage rangeOfString:@"能量："];\n'
         '        NSRange afSpace = [stage rangeOfString:@" g" options:0 range:NSMakeRange(afG.location, stage.length - afG.location)];\n'
         '        if (afSpace.location != NSNotFound) {\n'
         '            NSString *afNum = [stage substringWithRange:NSMakeRange(afG.location + afG.length, afSpace.location - afG.location - afG.length)];\n'
         '            afRoundCollectGrams += [afNum integerValue];\n'
         '        }\n'
         '    }')
assert mgr.count(old2b) == 1, ('A-record-head', mgr.count(old2b))
rules.append([MGR, 'V4725-02b-round-summary-accumulate', old2b, new2b])

# ---------- V4725-02c: 每轮战果-扫描完成输出汇总 ----------
old2c = ('    if ([stage isEqualToString:@"本轮扫描完成"] || [stage hasPrefix:@"本轮扫描结束"]) {\n'
         '        if (afShieldSkipRoundCount > 0) {\n'
         '            out = [NSString stringWithFormat:@"🛡️ 本轮保护罩跳过 %ld 位好友（不可收）", (long)afShieldSkipRoundCount];\n'
         '        }\n'
         '        afShieldSkipRoundCount = 0;\n'
         '    }')
new2c = ('    if ([stage isEqualToString:@"本轮扫描完成"] || [stage hasPrefix:@"本轮扫描结束"]) {\n'
         '        // v4.7.25 每轮战果汇总：参照 Sesame-GR 的 record 日志，一轮一条战果数字。\n'
         '        NSMutableArray *afParts = [NSMutableArray array];\n'
         '        if (afRoundCollectBalls > 0) [afParts addObject:[NSString stringWithFormat:@"收 %ld 球 / %ld g", (long)afRoundCollectBalls, (long)afRoundCollectGrams]];\n'
         '        if (afShieldSkipRoundCount > 0) [afParts addObject:[NSString stringWithFormat:@"🛡️跳过 %ld 位", (long)afShieldSkipRoundCount]];\n'
         '        [afParts addObject:[NSString stringWithFormat:@"累计 %ld g", (long)self.todayCollectedEnergy]];\n'
         '        out = [NSString stringWithFormat:@"📊 本轮战果 · %@", [afParts componentsJoinedByString:@" · "]];\n'
         '        afShieldSkipRoundCount = 0;\n'
         '        afRoundCollectBalls = 0;\n'
         '        afRoundCollectGrams = 0;\n'
         '    }')
assert mgr.count(old2c) == 1, ('A-round-done', mgr.count(old2c))
rules.append([MGR, 'V4725-02c-round-summary-output', old2c, new2c])

# ---------- V4725-03: 成功领奖明细（首次领取输出一条，seenStarts去重）----------
old3 = ('        // v4.7.11：同类只占一行，原地实时更新进度。\n'
        '        NSString *body = [self afProgressLineBody:cat done:done total:total recent:title];\n'
        '        [self afUpsertCategoryProgressLine:cat body:body];\n'
        '        return;')
new3 = ('        // v4.7.11：同类只占一行，原地实时更新进度。\n'
        '        NSString *body = [self afProgressLineBody:cat done:done total:total recent:title];\n'
        '        [self afUpsertCategoryProgressLine:cat body:body];\n'
        '        // v4.7.25 成功领奖明细：每个任务当天首次领到时给一条明确反馈（参照 Sesame-GR record 日志），\n'
        '        //  用 seenStarts 去重避免重复刷屏；进度行仍原地更新。\n'
        '        NSString *afDetailKey = [NSString stringWithFormat:@"DETAIL|%@|%@", cat, title ?: @""];\n'
        '        if (![seenStarts containsObject:afDetailKey]) {\n'
        '            [seenStarts addObject:afDetailKey];\n'
        '            if (self.logRecord) [self addLog:[NSString stringWithFormat:@"%@\\n🎁 已领·[%@] %@", getCurrentDateTimeString(), cat, title.length ? title : @"任务奖励"]];\n'
        '        }\n'
        '        return;')
assert mgr.count(old3) == 1, ('A-result-detail', mgr.count(old3))
rules.append([MGR, 'V4725-03-reward-detail', old3, new3])

# ---------- V4725-04: 扩展模块心跳（全绿时输出各模块发包/有效计数）----------
old4 = ('    if (problem == 0) {\n'
        '        return [NSString stringWithFormat:@"扩展模块自检：%ld/%ld 项全部正常，无异常", (long)total, (long)total];\n'
        '    }')
new4 = ('    if (problem == 0) {\n'
        '        // v4.7.25 扩展心跳：全绿时给出各模块累计发包/有效回包计数，便于判断模块是否仍在干活。\n'
        '        NSInteger afTotalDispatch = 0, afTotalEffect = 0;\n'
        '        for (NSString *mid in AFExtModuleIds()) {\n'
        '            if (![self enabledForModule:mid]) continue;\n'
        '            afTotalDispatch += [self.dayCount[mid] integerValue];\n'
        '            afTotalEffect += [self.successCount[mid] integerValue];\n'
        '        }\n'
        '        return [NSString stringWithFormat:@"扩展模块自检：%ld/%ld 全部正常 · 发包 %ld / 有效 %ld", (long)total, (long)total, (long)afTotalDispatch, (long)afTotalEffect];\n'
        '    }')
assert ext.count(old4) == 1, ('A-ext-heartbeat', ext.count(old4))
rules.append([EXT, 'V4725-04-ext-heartbeat', old4, new4])

# ---------- V4725-05: 关键节点恢复（静默清单移除骨架节点）----------
old5 = ('            afSilentMarks = @[@"本轮扫描开始", @"早间黄金时段", @"H5 Bridge 已就绪",\n'
        '                              @"聚合调度：森林首页就绪", @"请求本人首页", @"请求全量好友排行榜",\n'
        '                              @"请求神奇海洋好友列表", @"本人优先完成，开始好友扫描", @"本人账户已识别",\n'
        '                              @"后台循环已启动", @"步数模拟",')
new5 = ('            afSilentMarks = @[@"请求本人首页", @"请求全量好友排行榜",\n'
        '                              @"请求神奇海洋好友列表", @"本人优先完成，开始好友扫描", @"本人账户已识别",\n'
        '                              @"后台循环已启动", @"步数模拟",')
assert mgr.count(old5) == 1, ('A-silent-restore', mgr.count(old5))
rules.append([MGR, 'V4725-05-keynode-restore', old5, new5])

# ---------- 端到端重放验证 ----------
files = {}
def get(f):
    if f not in files:
        files[f] = open(os.path.join(HERE, f), encoding='utf-8').read()
    return files[f]
applied = skipped = 0
for f, name, old, new in prev:
    txt = get(f)
    if new in txt:
        skipped += 1; continue
    c = txt.count(old)
    if c != 1:
        print(f'PREV ANCHOR FAIL {name}: count={c}', file=sys.stderr); sys.exit(1)
    files[f] = txt.replace(old, new, 1); applied += 1
for f, name, old, new in rules:
    txt = get(f)
    if new in txt:
        print(f'WARN already present: {name}'); continue
    c = txt.count(old)
    if c != 1:
        print(f'NEW ANCHOR FAIL {name}: count={c}', file=sys.stderr); sys.exit(1)
    files[f] = txt.replace(old, new, 1); applied += 1

payload = prev + rules
blob = json.dumps(payload, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
open(OUT, 'wb').write(base64.b64encode(gzip.compress(blob)))
print(f'OK: {OUT} rules={len(payload)} (prev={len(prev)} + {len(rules)})')
print(f'  replay: applied={applied} skipped={skipped}')
print('  rules:', ', '.join(r[1] for r in rules))

# 验证编码格式（CI 期望 base64 文本）
d = open(OUT, encoding='utf-8').read().strip()
assert d.startswith('H4sI'), 'payload not base64(gzip)!'
raw = gzip.decompress(base64.b64decode(d))
assert len(json.loads(raw.decode('utf-8'))) == len(payload)
print('  format: base64(gzip) head=H4sI OK')
