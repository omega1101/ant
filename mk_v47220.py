#!/usr/bin/env python3.11
# -*- coding: utf-8 -*-
"""v4.7.22: ①蚂蚁庄园零散日志按海洋方式并入进度行 ②芝麻会员"页面上下文不可用"误报修复。"""
import base64, gzip, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))

prev = json.loads(gzip.decompress(base64.b64decode(open(os.path.join(HERE,'af_payload_v47210.b64'),encoding='utf-8').read().strip())))
assert len(prev) == 160, len(prev)

# ---------- 规则1: 庄园日志并入进度行（补齐 eventMarks）----------
OLD_MARKS = '                          @"本轮已成功帮助", @"已帮满 20 位好友清理", @"今日帮 "];'
NEW_MARKS = ('                          @"本轮已成功帮助", @"已帮满 20 位好友清理", @"今日帮 ",'
             '\n                          // v4.7.22: 蚂蚁庄园零散过程日志并入[庄园]进度行，不再逐条刷屏（对齐海洋/农场）。'
             '\n                          @"已提交领取", @"发现已完成任务", @"饲料背包已满", @"待小鸡进食后再领",'
             '\n                          @"今日已连续签到", @"小鸡正在进食中", @"暂无需喂食", @"正在执行日常自动化体检",'
             '\n                          @"正在投喂小鸡", @"检测到小鸡饭盆空闲", @"正在自动投喂"];')

# ---------- 规则2: 芝麻会员误报——页面上下文不可达不计失败 ----------
OLD_DETECT = (
'                // v4.7.5：成功静默（不再逐条刷"回包成功✓"），只在失败时给明确异常提示\n'
'                [weakSelf observeOperationType:op success:ok];\n'
'                if (!ok) {\n'
'                    [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:\n'
'                        @"⚠️ 扩展异常·%@ · 检测回包失败✗（%@）", AFExtTitle(mid),\n'
'                        memo.length ? memo : @"无有效回包"]];\n'
'                }\n')
NEW_DETECT = (
'                // v4.7.22: 页面上下文不可用（回调未触发/无Bridge/JS异常）不算模块失败——\n'
'                // 检测包发出时用户可能不在该模块对应页面，回包自然拿不到。静默跳过，\n'
'                // 不计 failCount、不刷异常日志，避免"不在对应页面"被误报成"连续N次回包失败"。\n'
'                // 只有真正拿到 JSON 回包（hasPrefix "{"，即前端 callback 已写入结果）才参与成败判定。\n'
'                BOOL ctxUnavailable = ![raw hasPrefix:@"{"];\n'
'                // v4.7.5：成功静默（不再逐条刷"回包成功✓"），只在失败时给明确异常提示\n'
'                if (!ctxUnavailable) {\n'
'                    [weakSelf observeOperationType:op success:ok];\n'
'                    if (!ok) {\n'
'                        [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:\n'
'                            @"⚠️ 扩展异常·%@ · 检测回包失败✗（%@）", AFExtTitle(mid),\n'
'                            memo.length ? memo : @"无有效回包"]];\n'
'                    }\n'
'                }\n')

new_rules = [
    ['antforest/AntForestManager.m', 'V4722-01-manor-log-merge', OLD_MARKS, NEW_MARKS],
    ['antforest/AntForestExtModules.m', 'V4722-02-sesame-false-alarm', OLD_DETECT, NEW_DETECT],
]
payload = prev + new_rules

# ---------- 端到端重放 ----------
files = {}
def get(f):
    if f not in files:
        files[f] = open(os.path.join(HERE,f),encoding='utf-8').read()
    return files[f]

applied = skipped = 0
for f, name, old, new in payload:
    txt = get(f)
    if new in txt:
        skipped += 1; continue
    c = txt.count(old)
    if c != 1:
        print(f'REPLAY FAIL {name}: anchor count={c}', file=sys.stderr); sys.exit(1)
    files[f] = txt.replace(old, new, 1); applied += 1
print(f'REPLAY OK: applied={applied} skipped={skipped} total={len(payload)}')

mgr = files['antforest/AntForestManager.m']
ext = files['antforest/AntForestExtModules.m']
assert '饲料背包已满' in mgr and '检测到小鸡饭盆空闲' in mgr, 'manor marks not added'
assert 'ctxUnavailable' in ext and 'BOOL ctxUnavailable = ![raw hasPrefix:@"{"];' in ext, 'sesame fix not applied'
print('VERIFY OK: manor marks added + sesame ctxUnavailable guard present')

out_b64 = os.path.join(HERE,'af_payload_v47220.b64')
raw = json.dumps(payload, ensure_ascii=False, separators=(',',':')).encode('utf-8')
open(out_b64,'w',encoding='utf-8').write(base64.b64encode(gzip.compress(raw)).decode())
print('wrote', out_b64, 'rules =', len(payload), 'bytes =', os.path.getsize(out_b64))
