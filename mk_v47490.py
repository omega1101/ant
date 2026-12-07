# -*- coding: utf-8 -*-
"""v4.7.49 payload 生成器 — 捐蛋检测阶段诊断日志
背景：用户反馈 v4.7.4 自动捐蛋成功、现在（v4.7.46+）仍不成功。
  逐字对比确认：eggsdonate 动作链、公共JS框架(SAVE/next/ABORT)、检测判定JS、runModule门控、配置
  与 v4.7.4 成功版完全一致，v4.7.46 开关迁移也在。代码没被改坏。
  关键盲点：v4.7.46 加的"🔍 捐蛋诊断"放在 readActionResultForModule 里，而该函数只在
  if(ok)（检测回包判定成功）才调用。若检测包 listActivityInfo 在 iOS 回包无效/未触发 → ok=NO →
  动作链不注入 → 诊断日志也不输出 → 用户日志完全看不到捐蛋痕迹，只见"40/40全绿"
  （回包未触发被 v4.7.22 ctxUnavailable 静默跳过，不计失败）。
修复：在检测回包判定处（ctxUnavailable 计算后、静默判定前）加针对 eggsdonate 的无条件诊断日志，
  无论回包成功/失败/未触发/无Bridge，都输出一条 🔍 捐蛋诊断·检测，带 raw 摘要+ok+回包memo，
  这样下次日志能直接定位卡在哪一步。每模块每轮至多一条，不刷屏。
  保留 readActionResult 里的结果诊断（发包/领奖数），两者互补。
基于 af_payload_v47480.b64（273 条全量）追加。
"""
import base64, gzip, json, sys

BASE = 'af_payload_v47480.b64'
OUT = 'af_payload_v47490.b64'
rules = json.loads(gzip.decompress(base64.b64decode(open(BASE, encoding='utf-8').read().strip())).decode())
NEW = []
def add(name, f, old, new): NEW.append((f, name, old, new))

mem = {}
def read(f):
    if f not in mem: mem[f] = open(f, encoding='utf-8').read()
    return mem[f]
hf = []
for f, name, old, new in rules:
    t = read(f)
    if new in t: continue
    n = t.count(old)
    if n != 1: hf.append(name + ': count=' + str(n)); continue
    mem[f] = t.replace(old, new, 1)
if hf:
    print('历史规则重放异常:', hf[:10]); sys.exit(1)
print('历史 273 条重放到内存完成')

# ---------- 1. 检测阶段无条件诊断日志（eggsdonate）----------
add('V4749-01-eggs-detect-diagnostic', 'antforest/AntForestExtModules.m',
'''                BOOL ctxUnavailable = ![raw hasPrefix:@"{"];
                // v4.7.5：成功静默（不再逐条刷"回包成功✓"），只在失败时给明确异常提示
                if (!ctxUnavailable) {''',
'''                BOOL ctxUnavailable = ![raw hasPrefix:@"{"];
                // v4.7.49 捐蛋检测诊断：无条件输出一条（无论回包成功/失败/未触发），每轮至多一条不刷屏。
                //   旧版诊断只在 readActionResult(动作链跑完后)输出，若检测回包 ok=NO 则动作链根本不注入、
                //   诊断也不输出，用户只见"全绿"却不知捐蛋卡在检测阶段。这里前移到判定处，直接暴露回包状态。
                if ([mid isEqualToString:@"eggsdonate"]) {
                    NSString *egRaw = raw.length > 60 ? [raw substringToIndex:60] : raw;
                    [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
                        @"🔍 捐蛋诊断·检测 · 回包%@ · ok=%@ · 摘要=%@",
                        ctxUnavailable ? @"未触发" : (ok ? @"有效" : @"业务失败"),
                        ok ? @"是" : @"否",
                        egRaw.length ? egRaw : @"(空)"]];
                }
                // v4.7.5：成功静默（不再逐条刷"回包成功✓"），只在失败时给明确异常提示
                if (!ctxUnavailable) {''')

fail = []
for f, name, old, new in NEW:
    t = read(f)
    if new in t:
        print(name + ': new 已存在'); continue
    n = t.count(old)
    if n != 1:
        fail.append(name + ': anchor count=' + str(n)); continue
    mem[f] = t.replace(old, new, 1)
if fail:
    for m in fail: print('::ERROR::' + m)
    sys.exit(1)

all_rules = rules + NEW
payload = base64.b64encode(gzip.compress(json.dumps(all_rules, ensure_ascii=False).encode('utf-8'))).decode('utf-8')
open(OUT, 'w', encoding='utf-8').write(payload)
print('规则总数:', len(all_rules), '(历史', len(rules), '+ 新增', len(NEW), ')')
print('已写出', OUT, '字节数', len(payload))
