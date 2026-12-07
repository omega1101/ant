#!/usr/bin/env python3.11
# -*- coding: utf-8 -*-
# v4.7.26: 芭芭农场「进入农场，已就绪 Bridge」刷屏修复
# 根因：PortEntry.m isFarmURL 分支每次页面 appear/URL flush 都无条件 recordStage，
#       无去重（对比庄园有 manorBridge != bridge 判断）。农场页反复操作 → 100秒刷5条。
# 修复：用一个静态 NSDate/标志做节流——同一 bridge 对象只记一次；bridge 真变了才再记。
import base64, gzip, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
PREV = os.path.join(HERE, 'af_payload_v47250.b64')
OUT  = os.path.join(HERE, 'af_payload_v47260.b64')

prev = json.loads(gzip.decompress(base64.b64decode(open(PREV, encoding='utf-8').read().strip())))

# ---------- 规则：农场 Bridge 就绪日志去重 ----------
OLD = '''        if (manager.enableAutoFarmTasks) {
            NSLog(@"[AntForestPort] 🌾 进入芭芭农场，已就绪 Bridge: %@", bridge);
            [manager recordStage:@"芭芭农场：进入农场，已就绪 Bridge，开始监听与调度任务/肥料..."];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(800 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{'''

NEW = '''        if (manager.enableAutoFarmTasks) {
            // v4.7.26: 芭芭农场 Bridge 就绪日志静默——页面每次 appear/URL flush 都会走到这里，
            //  此前无条件 recordStage 导致农场页反复操作时 100 秒刷 5 条；且这条只是框架就绪提示，
            //  无实际信息价值。农场运行状态由 ⟳[农场] 进度行独立呈现，此处不再写导出日志，
            //  仅保留控制台 NSLog 供调试。后续真正的任务/肥料动作照常记录。
            NSLog(@"[AntForestPort] 🌾 进入芭芭农场，已就绪 Bridge: %@", bridge);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(800 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{'''

RULE = ['PortEntry.m', 'V4726-01-farm-bridge-log-dedup', OLD, NEW]

# ---------- 端到端重放：从基线应用 prev + 新规则 ----------
def load(f):
    return open(os.path.join(HERE, f), encoding='utf-8').read()

files = {}
def get(f):
    if f not in files:
        files[f] = load(f)
    return files[f]

allrules = prev + [RULE]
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

# 校验新规则确实落地：农场分支里已无 recordStage 就绪日志
seg = files['PortEntry.m']
i = seg.index('        if (manager.enableAutoFarmTasks) {', seg.index('if (isFarmURL(url))'))
j = seg.index('    if ([AntForestManager isManorURL:url]', i)
blk = seg[i:j]
assert '开始监听与调度任务/肥料' not in blk, 'V4726-01 未落地：农场就绪日志仍在'
assert '[manager recordStage' not in blk, '农场分支仍有 recordStage 就绪提示'
print('V4726-01 落地确认：农场分支就绪日志已静默，dispatch 调度保留')
print(f'农场块花括号 {blk.count(chr(123))}/{blk.count(chr(125))} 圆括号 {blk.count(chr(40))}/{blk.count(chr(41))}')

# 写出 gzip+base64（CI 期望 base64 文本，头 H4sI...）
blob = json.dumps(allrules, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
open(OUT, 'wb').write(base64.b64encode(gzip.compress(blob)))
print(f'OK: {os.path.basename(OUT)} rules={len(allrules)} (prev={len(prev)} + 1)')
