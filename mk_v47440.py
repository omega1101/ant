# -*- coding: utf-8 -*-
"""v4.7.44 payload 生成器
改动：
  1) 修复农场分母 150 bug：探测日志"探测到 N 个任务，正在解析"不再记入分母
     （N 是递归收集上限150，非真实任务数）；只认"规划 N 项待完成"真实可执行数，
     且允许规划数下调覆盖旧值（修正今天残留的150）。
  2) 捐蛋模块 eggsdonate 改为默认开启（用户确认，真实公益不可逆；walkdonate 仍默认关）。
基于 af_payload_v47430.b64（258 条全量）追加。
"""
import base64, gzip, json, sys

BASE = 'af_payload_v47430.b64'
OUT = 'af_payload_v47440.b64'
rules = json.loads(gzip.decompress(base64.b64decode(open(BASE, encoding='utf-8').read().strip())).decode())
NEW = []
def add(name, f, old, new): NEW.append((f, name, old, new))

# 先重放历史规则到内存（新规则锚点基于重放后源码）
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
print('历史 258 条重放到内存完成')

# ---------- 1. 农场分母修复 ----------
# 1a. 去掉"个任务，正在解析"匹配——探测上限不算分母
add('V4744-01-no-probe-total', 'antforest/AntForestManager.m',
'''    NSRange r = [stage rangeOfString:@"项待完成"];
    if (r.location == NSNotFound) r = [stage rangeOfString:@"个任务，正在解析"];
    if (r.location == NSNotFound) return;''',
'''    // v4.7.44: 只认"规划 N 项待完成"（真实可执行数）；"探测到 N 个任务，正在解析"里的 N 是
    //  递归收集上限(150)，不是真实任务数，曾被误记成分母导致"26/150"虚高，故不再匹配。
    NSRange r = [stage rangeOfString:@"项待完成"];
    if (r.location == NSNotFound) return;''')

# 1b-v2. 外层规划日志判断也去掉"个任务，正在解析"，让探测日志正常显示（只是不当分母）
add('V4744-02b-outer-gate', 'antforest/AntForestManager.m',
'''    if ([stage rangeOfString:@"项待完成"].location != NSNotFound ||
        [stage rangeOfString:@"个任务，正在解析"].location != NSNotFound) {
        [self afRecordPlanTotalFromStage:stage];
        return;
    }''',
'''    // v4.7.44: 只拦"项待完成"规划日志；"探测到N个任务，正在解析"是探测提示，
    //  让其正常显示，且不再当分母（N=递归上限150非真实任务数）。
    if ([stage rangeOfString:@"项待完成"].location != NSNotFound) {
        [self afRecordPlanTotalFromStage:stage];
        return;
    }''')

# 1c. 允许规划数下调覆盖旧值（修正今天残留的150）
add('V4744-02-total-overwrite', 'antforest/AntForestManager.m',
'''    NSInteger old = [[d objectForKey:k] integerValue];
    if (total > old) [d setInteger:total forKey:k];  // 取当天最大值作为目标总数''',
'''    // v4.7.44: 规划数是当天真实可执行任务数，直接覆盖旧值（去掉只增不减），
    //  以便修正此前被探测上限150污染的存量分母；每天新键，跨天自然重建。
    [d setInteger:total forKey:k];''')

# ---------- 2. 捐蛋默认开启 ----------
add('V4744-03-eggsdonate-default-on', 'antforest/AntForestExtModules.m',
'''        if ([moduleId isEqualToString:@"eggsdonate"] || [moduleId isEqualToString:@"walkdonate"]) return NO;''',
'''        // v4.7.44: 用户确认捐蛋改为默认开启（真实公益、不可逆、每天最多1颗）；行走捐仍默认关。
        if ([moduleId isEqualToString:@"walkdonate"]) return NO;''')

# ---------- 校验并写出 ----------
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
