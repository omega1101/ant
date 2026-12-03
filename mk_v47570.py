# -*- coding: utf-8 -*-
"""v4.7.57 payload 生成器 — 海洋多阶段累计型任务(玩一玩/连续签到/得拼图)提前计入跳过

用户：海洋剩 5 个任务都是无法自动完成的(玩一玩疯狂水世界 0/5、玩一玩得拼图 0/3、
  连续3天来海洋 2/3...)，为什么没计数完成后跳过？速览 58/63(92%)含跳过5，差 5 个 pending。
根因：v4.7.13 把"玩游戏/连续签到/答题"放行(isSafeOceanTask 返回 YES)，这类任务入队尝试；
  但它们是多阶段累计型(isMultiIncomplete，标题带 (x/y))，必须真实端内交互多次累计，
  插件 RPC 完不成 → 反复探测反复入队 → 成为幽灵 pending，既没完成也没计入 skip。
  6144 的"不安全→计跳过"分支它们走不到，5829 的"连续失败→计跳过"又因多阶段判定不一定触发。
修复：在海洋探测 TODO 分支、入队前，识别"多阶段累计型 + 玩一玩/小游戏/游戏/连续/拼图"标题，
  直接 afCountUnfinishableForCat:@"海洋" 计入跳过(算完成)并 continue 不入队。
  这样 pending 归零、进度到 100%，不再依赖 v4.7.56 的尾数收敛(阈值<=2 覆盖不到 5 个)。
基于 af_payload_v47560.b64（297 条全量）追加。
"""
import base64, gzip, json, sys

BASE = 'af_payload_v47560.b64'
OUT = 'af_payload_v47570.b64'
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
print('历史', len(rules), '条重放到内存完成')

old1 = '''            if ([taskStatus isEqualToString:@"TODO"]) {
                if (isSafeOceanTask(taskType, taskTitle)) {'''
new1 = '''            if ([taskStatus isEqualToString:@"TODO"]) {
                // v4.7.57：多阶段累计型任务（玩一玩小游戏/连续签到/得拼图，标题带 (x/y)）必须真实
                //   端内交互多次累计，插件 RPC 完不成，反复入队成为幽灵 pending 让进度卡在 9x%。
                //   这里提前计入跳过（算完成）并不入队，pending 归零、进度到 100%。
                NSString *afOceanLow = taskTitle.lowercaseString;
                BOOL afMultiManual = isMultiIncomplete && (
                    [afOceanLow containsString:@"玩一玩"] || [afOceanLow containsString:@"小游戏"] ||
                    [afOceanLow containsString:@"游戏"] || [afOceanLow containsString:@"连续"] ||
                    [afOceanLow containsString:@"拼图"]);
                if (afMultiManual) {
                    [self afCountUnfinishableForCat:@"海洋" title:taskTitle];
                    continue;
                }
                if (isSafeOceanTask(taskType, taskTitle)) {'''
add('V4757-01-ocean-multi-manual-skip', 'antforest/AntForestManager.m', old1, new1)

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
