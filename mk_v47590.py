# -*- coding: utf-8 -*-
"""v4.7.59 payload 生成器 — 修复海洋3个多阶段任务(玩一玩/连续)被失败黑名单提前拦截、进度卡93%

用户截图：任务速览 ⟳[海洋] 任务 59/63（93%）· 含跳过6，剩3个任务无法自动完成：
  随机任务：玩一玩疯狂水世界 (0/5)、随机任务：玩一玩得拼图 (0/3)、每日任务：连续3天来海洋 (2/3)。
根因（v4.7.58 重放源码实查）：
  这3个任务此前被 v4.7.53 判"需手动"加入 gDailyFailedTasks 失败黑名单。
  每轮探测时 6206 行 `if ([gDailyFailedTasks containsObject:taskKey]) continue;` 在
  v4.7.57 的多阶段 skip 判定（6213 TODO 分支内）之前就拦截了 → 走不到 afCountUnfinishableForCat，
  既没入队(不是pending)也没计 skip，但分母 63 里仍残留它们的历史 pending → 59/63 卡住。
  且 v4.7.57 判定要求 isMultiIncomplete && 标题带进度(x/y)，"玩一玩疯狂水世界"标题本体无(x/y)
  时 isMultiIncomplete 也可能为 NO，双重漏判。
修复（2 条规则）：
  1. 在 isMultiIncomplete 计算后、canClaim 之前，插入"多阶段/玩一玩类任务提前识别"：
     标题命中 玩一玩/小游戏/游戏/连续/拼图/签到 关键词 且 带(x/y)进度 → 直接
     afCountUnfinishableForCat 计入跳过并 continue（去重key保证不重复+1），不受失败黑名单/状态拦截。
  2. 农场同构位置加固：农场 retries>=3 分支已有 afCountUnfinishable，但被失败黑名单提前 continue 的
     多阶段任务同样走不到；在农场 isMulti 计算后插入同样的提前识别。
基于 af_payload_v47580.b64（304 条全量）追加。
"""
import base64, gzip, json, sys

BASE = 'af_payload_v47580.b64'
OUT = 'af_payload_v47590.b64'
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

MF = 'antforest/AntForestManager.m'

# 规则1：海洋——在 isMultiIncomplete 计算后插入"多阶段任务提前识别"，赶在失败黑名单拦截之前
old1 = '''            NSString *taskKey = [NSString stringWithFormat:@"%@:%@", sceneCode, taskType];
            BOOL isMultiIncomplete = isMultiStageIncompleteTask(taskTitle, 0, 0) || isMultiStageTaskFromDict(t, nil, bizInfo);
            
            BOOL canClaim = [taskStatus isEqualToString:@"FINISHED"] ||'''
new1 = '''            NSString *taskKey = [NSString stringWithFormat:@"%@:%@", sceneCode, taskType];
            BOOL isMultiIncomplete = isMultiStageIncompleteTask(taskTitle, 0, 0) || isMultiStageTaskFromDict(t, nil, bizInfo);
            
            // v4.7.59：多阶段累计型任务(玩一玩疯狂水世界 0/5、玩一玩得拼图 0/3、连续3天来海洋 2/3)
            //   此前被判"需手动"加入 gDailyFailedTasks 黑名单，每轮在失败黑名单处提前 continue，
            //   走不到 v4.7.57 的 skip 判定 → 没入队也没计 skip，分母残留 pending 卡在 93%。
            //   这里前置识别：标题命中互动关键词 且 (带(x/y)进度 或 命中明确玩一玩/连续)，
            //   直接计入跳过(算完成)并不入队，不受黑名单/状态拦截。afCountUnfinishableForCat 按标题去重不会重复计。
            NSString *afOcnLow = taskTitle.lowercaseString;
            BOOL afOcnManualWord = [afOcnLow containsString:@"玩一玩"] || [afOcnLow containsString:@"小游戏"] ||
                                   [afOcnLow containsString:@"游戏"] || [afOcnLow containsString:@"连续"] ||
                                   [afOcnLow containsString:@"拼图"] || [afOcnLow containsString:@"签到"];
            if (afOcnManualWord && (isMultiIncomplete || [afOcnLow containsString:@"/"])) {
                [self afCountUnfinishableForCat:@"海洋" title:taskTitle];
                continue;
            }
            
            BOOL canClaim = [taskStatus isEqualToString:@"FINISHED"] ||'''
add('V4759-01-ocean-multi-skip-before-blacklist', MF, old1, new1)

# 规则2：农场——在 isMulti 计算后插入同样的提前识别（赶在失败黑名单 before）
old2 = '''                BOOL isMulti = [actionType isEqualToString:@"MULTI_STAGE"] || (rLimit > 1 && rTimes < rLimit) || isMultiStageIncompleteTask(taskTitle, 0, 0) || isMultiStageTaskFromDict(t, nil, bizInfo ?: displayConfig);
'''
new2 = '''                BOOL isMulti = [actionType isEqualToString:@"MULTI_STAGE"] || (rLimit > 1 && rTimes < rLimit) || isMultiStageIncompleteTask(taskTitle, 0, 0) || isMultiStageTaskFromDict(t, nil, bizInfo ?: displayConfig);
                // v4.7.59：农场同构——多阶段/需端内交互任务若已被失败黑名单拦截会走不到计入跳过，
                //   这里前置识别，标题命中互动关键词且带(x/y)进度即计入完成并不入队。
                NSString *afFarmLow = taskTitle.lowercaseString;
                BOOL afFarmManualWord = [afFarmLow containsString:@"玩一玩"] || [afFarmLow containsString:@"小游戏"] ||
                                        [afFarmLow containsString:@"游戏"] || [afFarmLow containsString:@"连续"] ||
                                        [afFarmLow containsString:@"签到"] || [afFarmLow containsString:@"拼图"];
                if (afFarmManualWord && (isMulti || [afFarmLow containsString:@"/"])) {
                    [self afCountUnfinishableForCat:@"农场" title:taskTitle];
                    continue;
                }
'''
add('V4759-02-farm-multi-skip-before-blacklist', MF, old2, new2)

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
