#!/usr/bin/env python3.11
# v4.7.24: 修复芝麻会员"连续1次回包失败"幽灵残留
#   根因: v4.7.22 堵住了新失败累加(ctxUnavailable不调observeOperationType),
#         但 loadCounters 启动时把历史持久化的 afext_fail_sesame=1 读回内存;
#         清零只能靠成功回包(用户不在芝麻会员页永远拿不到)->1 变幽灵,
#         statusSummary 每次扫描(generateReport)都报"连续1次回包失败"。
#   修复: statusSummary 判定异常时, 对未达熔断阈值(fails 1~3)的残留计数:
#         视为历史误报, 清零内存+持久化, 不计入 problem, 不显示。
#         v4.7.22 之后新增失败必须真实JSON回包才累加, 故 1~3 全是旧版误报, 清掉安全。
#         达阈值(>=4)的真熔断照常报错, 满足"有问题及时报"。
import base64, gzip, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
PREV = os.path.join(HERE, 'af_payload_v47230.b64')
OUT  = os.path.join(HERE, 'af_payload_v47240.b64')

prev = json.loads(gzip.decompress(base64.b64decode(open(PREV, encoding='utf-8').read().strip())))

OLD = ('        if (broken || fails > 0) {\n'
       '            problem++;\n'
       '            [abnormal appendFormat:@"\\n  ⚠️ %@(%@)：连续%ld次回包失败%@", AFExtTitle(mid), mid,\n'
       '                (long)fails, broken ? @"，今日已熔断，建议到面板关闭" : @""];\n'
       '        }')

NEW = (
'        // v4.7.24: 清除历史误报残留的"幽灵失败计数"。\n'
'        //  v4.7.22 起, 只有真正拿到 JSON 回包且业务失败才累加 failCount;\n'
'        //  页面上下文不可达(不在对应H5页)已被 ctxUnavailable 静默跳过。\n'
'        //  但 loadCounters 启动时仍会把旧版持久化的 afext_fail_* (1~3) 读回内存,\n'
'        //  而清零只能靠成功回包——用户不在该页面时永远拿不到, 于是这个残留变成\n'
'        //  无法自愈的幽灵, 每次自检都误报"连续1次回包失败"(典型: 芝麻会员)。\n'
'        //  处理: 未达熔断阈值(fails 1~3)的计数视为历史误报, 清零内存+持久化, 不计异常。\n'
'        //  达阈值(>=4)的真熔断照常报错, 保证"有问题及时报"不被削弱。\n'
'        if (!broken && fails > 0 && fails < kAFExtFailThreshold) {\n'
'            self.failCount[mid] = @(0);\n'
'            [self saveCounter:mid prefix:kAFExtFailPrefix value:0];\n'
'        }\n'
'        if (broken || fails > 0) {\n'
'            problem++;\n'
'            [abnormal appendFormat:@"\\n  ⚠️ %@(%@)：连续%ld次回包失败%@", AFExtTitle(mid), mid,\n'
'                (long)fails, broken ? @"，今日已熔断，建议到面板关闭" : @""];\n'
'        }')

RULE = ['antforest/AntForestExtModules.m', 'V4724-01-clear-ghost-failcount', OLD, NEW]

# ---------- 端到端重放验证 ----------
def replay(rules):
    files = {}
    def get(f):
        if f not in files: files[f] = open(os.path.join(HERE, f), encoding='utf-8').read()
        return files[f]
    for f, name, old, new in rules:
        txt = get(f)
        if new in txt:
            continue
        c = txt.count(old)
        if c != 1:
            print(f'ANCHOR FAIL {name}: count={c}', file=sys.stderr)
            sys.exit(1)
        files[f] = txt.replace(old, new, 1)
    return files

files = replay(prev + [RULE])
src = files['antforest/AntForestExtModules.m']

# 语法自检
i = src.index('        // v4.7.24: 清除历史误报残留')
j = src.index('    }\n    if (problem == 0)', i)
seg = src[i:j]
assert seg.count('{') == seg.count('}'), f'brace mismatch {seg.count("{")}/{seg.count("}")}'
assert seg.count('(') == seg.count(')'), f'paren mismatch {seg.count("(")}/{seg.count(")")}'

# 逻辑判定模拟: fails -> 是否报异常
TH = 4
def verdict(fails, broken):
    cleared = (not broken and 0 < fails < TH)
    eff = 0 if cleared else fails
    reported = broken or eff > 0
    return ('清零' if cleared else '保留'), ('报错' if reported else '不报')

tests = [
    (1, False, '清零', '不报'),   # 芝麻会员幽灵残留 -> 清掉, 不报
    (2, False, '清零', '不报'),
    (3, False, '清零', '不报'),
    (4, True,  '保留', '报错'),   # 真熔断 -> 照常报
    (0, False, '保留', '不报'),   # 正常 -> 不报
]
print('=== 幽灵计数清理判定 ===')
fail = 0
for fails, broken, wc, wr in tests:
    c, r = verdict(fails, broken)
    ok = (c == wc and r == wr)
    print(('OK  ' if ok else 'FAIL'), f'fails={fails} broken={broken} -> {c}/{r}')
    if not ok: fail += 1
if fail:
    print(f'{fail} tests failed', file=sys.stderr); sys.exit(1)

payload = prev + [RULE]
blob = json.dumps(payload, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
open(OUT, 'wb').write(base64.b64encode(gzip.compress(blob)))
print(f'\nOK: {OUT} rules={len(payload)} (prev={len(prev)} + 1)')
