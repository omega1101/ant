#!/usr/bin/env python3.11
# -*- coding: utf-8 -*-
"""v4.7.21: 彻底移除海洋答题自动化（用户：不能免界面完成就清除）。"""
import base64, gzip, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))

prev = json.loads(gzip.decompress(base64.b64decode(open(os.path.join(HERE,'af_payload_v47200.b64'),encoding='utf-8').read().strip())))
assert len(prev) == 158, len(prev)

# V4721-01: 移除脉冲里的答题调用
OLD_PULSE = ('            [weakSelf checkScanDeadlockWatchdog];\n'
             '            [weakSelf checkAndAnswerOceanQuiz];  // v4.7.18: \u79d1\u666e\u95ee\u7b54\u81ea\u52a8\u7b54\u9898')
NEW_PULSE = ('            [weakSelf checkScanDeadlockWatchdog];\n'
             '            // v4.7.21: \u5df2\u79fb\u9664\u79d1\u666e\u95ee\u7b54\u81ea\u52a8\u7b54\u9898'
             '\uff08RPC 400000040 \u4e0d\u652f\u6301 + iOS \u540e\u53f0\u6302\u8d77 WKWebView JS\uff0c\u65e0\u6cd5\u514d\u754c\u9762\u5b8c\u6210\uff09')

# V4721-02: 方法本体短路（双保险，永不注入脚本/刷日志）
OLD_METHOD = '- (void)checkAndAnswerOceanQuiz {\n    if (!self.enableAutoOceanTasks) return;'
NEW_METHOD = ('- (void)checkAndAnswerOceanQuiz {\n'
              '    // v4.7.21: \u7b54\u9898\u81ea\u52a8\u5316\u5df2\u5f7b\u5e95\u79fb\u9664\u2014\u2014\u4e0d\u518d\u6ce8\u5165\u811a\u672c\u3001\u4e0d\u518d\u5237\u7b54\u9898\u65e5\u5fd7\u3002\u4ee5\u4e0b\u4e3a\u4fdd\u7559\u6b7b\u4ee3\u7801\uff0c\u6c38\u4e0d\u6267\u884c\u3002\n'
              '    return;\n'
              '    if (!self.enableAutoOceanTasks) return;')

new_rules = [
    ['antforest/AntForestManager.m', 'V4721-01-remove-quiz-pulse', OLD_PULSE, NEW_PULSE],
    ['antforest/AntForestManager.m', 'V4721-02-shortcircuit-quiz-method', OLD_METHOD, NEW_METHOD],
]
payload = prev + new_rules

# 端到端重放：从基线应用全部规则
files = {}
def get(f):
    if f not in files: files[f] = open(os.path.join(HERE,f),encoding='utf-8').read()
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

m = files['antforest/AntForestManager.m']
assert OLD_PULSE not in m and NEW_PULSE in m, 'pulse not removed'
assert OLD_METHOD not in m and NEW_METHOD in m, 'method not short-circuited'
assert 'checkAndAnswerOceanQuiz' not in m.split('\n\n')[0]  # noqa
# 确认脉冲区已无调用（定义处保留）
assert '[weakSelf checkAndAnswerOceanQuiz];' not in m, 'still has pulse call'
print('VERIFY OK: pulse call removed, method short-circuited')

out_b64 = os.path.join(HERE,'af_payload_v47210.b64')
raw = json.dumps(payload, ensure_ascii=False, separators=(',',':')).encode('utf-8')
open(out_b64,'w',encoding='utf-8').write(base64.b64encode(gzip.compress(raw)).decode())
print('wrote', out_b64, 'rules =', len(payload), 'bytes =', os.path.getsize(out_b64))
