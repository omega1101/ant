# -*- coding: utf-8 -*-
"""v4.7.58 payload 生成器 — 海洋进度收敛到100% + 兼容动态追加任务

用户反馈：剩下的几个任务都是无法自动完成的，为什么没跳过让进度100%？
  另外海洋有时候会造成一个任务完成后又出现新任务。
三因叠加：
  ① handleOceanTaskListResponse 中 if(!tasksToQueue.count) return 位于分母刷新代码之前，
     当所有任务都被 v4.7.53/57 计入 skip 而不入队时，直接 return → afp_skip_海洋 增加但
     afp_total_海洋 停在旧值，进度永远差一截。
  ② 分母 = done+pending+skip，分子 = done+skip；队列里残留的幽灵 pending 让分母虚高，
     v4.7.56 尾数收敛阈值仅 <=2，覆盖不到 5 个剩余任务。
  ③ 服务端动态追加任务：每轮探测产生新 pending，队列永不归零，进度追不上。
修复（3 条规则）：
  1. 新增独立方法 afRefreshOceanProgressTotalForTasks: 统一分母刷新 + 收敛判定：
     本轮无新可自动完成任务(tasks 空)且当天有 skip → 分母收敛到 done+skip，进度100%；
     服务端又追加新任务时 tasks 非空 → 自动恢复动态分母，不锁死。
  2. 早退分支 if(!tasksToQueue.count) 前调用该方法（传空数组），修复分母不刷新。
  3. 原内联分母块替换为该方法调用（传 tasksToQueue）。
基于 af_payload_v47570.b64（298 条全量）追加。
"""
import base64, gzip, json, sys

BASE = 'af_payload_v47570.b64'
OUT = 'af_payload_v47580.b64'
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

# 规则1：在 recordStage: 之前插入 afRefreshOceanProgressTotalForTasks: 新方法
old1 = '''    [self afUpsertCategoryProgressLine:cat body:[self afProgressLineBody:cat done:done total:total recent:recent]];
}

- (void)recordStage:(NSString *)stage {'''
new1 = '''    [self afUpsertCategoryProgressLine:cat body:[self afProgressLineBody:cat done:done total:total recent:recent]];
}

// v4.7.58：海洋进度分母统一刷新 + 收敛判定。
//   tasks = 本轮刚解析出、可自动入队的海洋任务(tasksToQueue)。
//   ① 本轮无新可自动完成任务(tasks 空) 且 当天已有"无法自动完成"跳过项(skip>0)：
//      剩余 pending 都是反复入队却完不成的幽灵任务，分母直接收敛到 done+skip，进度到 100%，
//      速览区据此判定"今日已完成"。
//   ② 服务端又动态追加新可完成任务(tasks 非空)：自动恢复动态分母 done+pending+skip，
//      继续跟进新任务，不把进度锁死在 100%。
//   统一在"全跳过提前 return"与"正常规划"两处调用，杜绝分母停在旧值。
- (void)afRefreshOceanProgressTotalForTasks:(NSArray *)tasks {
    NSString *day = getCurrentDateString();
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    NSString *doneKey = [NSString stringWithFormat:@"afp_claimcat_海洋_%@", day];
    NSString *skipKey = [NSString stringWithFormat:@"afp_skip_海洋_%@", day];
    NSString *totalKey = [NSString stringWithFormat:@"afp_total_海洋_%@", day];
    NSInteger done = [[d objectForKey:doneKey] integerValue];
    NSInteger skip = [[d objectForKey:skipKey] integerValue];
    NSInteger pending = 0;
    @synchronized (self) {
        for (NSDictionary *q in (vitalityTaskQueue ?: @[])) {
            if ([[q[@"scenePrefix"] description] isEqualToString:@"神奇海洋"]) pending++;
        }
    }
    for (NSDictionary *t in (tasks ?: @[])) {
        if ([[t[@"scenePrefix"] description] isEqualToString:@"神奇海洋"]) pending++;
    }
    NSInteger total;
    if (!tasks.count && skip > 0) {
        total = done + skip;
    } else {
        total = done + pending + skip;
    }
    if (total > 0) [d setInteger:total forKey:totalKey];
    NSString *body = [self afProgressLineBody:@"海洋" done:done total:total recent:@""];
    [self afUpsertCategoryProgressLine:@"海洋" body:body];
}

- (void)recordStage:(NSString *)stage {'''
add('V4758-01-ocean-progress-settle-method', MF, old1, new1)

# 规则2：全跳过提前 return 前调用收敛方法
old2 = '''        if (!self.enableAutoOceanTasks) return;
        if (!tasksToQueue.count) {
            [self recordStage:@"神奇海洋：当前所有有效海洋任务与拼图已全部领取完毕"];
            return;
        }'''
new2 = '''        if (!self.enableAutoOceanTasks) return;
        if (!tasksToQueue.count) {
            // v4.7.58: 本轮所有有效任务都无法自动完成(已计入skip)→ 必须刷新分母并收敛，
            //   否则分母停在上一轮旧值、skip 加了进度却到不了 100%。
            [self afRefreshOceanProgressTotalForTasks:@[]];
            [self recordStage:@"神奇海洋：当前所有有效海洋任务与拼图已全部领取完毕"];
            return;
        }'''
add('V4758-02-ocean-settle-before-early-return', MF, old2, new2)

# 规则3：原内联分母块替换为统一方法调用
old3 = '''        {
            NSString *afODay = getCurrentDateString();
            NSUserDefaults *afOD = NSUserDefaults.standardUserDefaults;
            NSInteger afODone = [[afOD objectForKey:[NSString stringWithFormat:@"afp_claimcat_海洋_%@", afODay]] integerValue];
            NSInteger afOPending = 0;
            @synchronized (self) {
                for (NSDictionary *afOQ in (vitalityTaskQueue ?: @[])) {
                    if ([[afOQ[@"scenePrefix"] description] isEqualToString:@"神奇海洋"]) afOPending++;
                }
            }
            for (NSDictionary *afOT in tasksToQueue) {
                if ([[afOT[@"scenePrefix"] description] isEqualToString:@"神奇海洋"]) afOPending++;
            }
            // v4.7.53：无法自动完成而跳过的任务也算当天已完成，分母要把 skip 计入，
            //   否则分子(done+skip)含它、分母(done+pending)不含，进度永远差一截到不了 100%。
            NSInteger afOSkip = [[afOD objectForKey:[NSString stringWithFormat:@"afp_skip_海洋_%@", afODay]] integerValue];
            NSInteger afOTotal = afODone + afOPending + afOSkip;
            if (afOTotal > 0) [afOD setInteger:afOTotal forKey:[NSString stringWithFormat:@"afp_total_海洋_%@", afODay]];
        }'''
new3 = '''        // v4.7.58: 统一走独立方法——本轮无新可自动完成任务时收敛分母到 100%，
        //   服务端动态追加任务时下一轮自动恢复动态分母，彻底解决"剩余无法完成任务卡进度"。
        [self afRefreshOceanProgressTotalForTasks:tasksToQueue];'''
add('V4758-03-ocean-settle-replace-inline', MF, old3, new3)

# ===== 农场同构处理（用户要求农场同样收敛）=====
# 规则4：在海洋方法之后插入 afRefreshFarmProgressTotalForTasks: 新方法
old4 = '''    NSString *body = [self afProgressLineBody:@"海洋" done:done total:total recent:@""];
    [self afUpsertCategoryProgressLine:@"海洋" body:body];
}

- (void)recordStage:(NSString *)stage {'''
new4 = '''    NSString *body = [self afProgressLineBody:@"海洋" done:done total:total recent:@""];
    [self afUpsertCategoryProgressLine:@"海洋" body:body];
}

// v4.7.58：农场进度分母统一刷新 + 收敛判定（与海洋同构）。
//   tasks = 本轮刚解析出、可自动入队的农场任务(tasksToQueue)。
//   本轮无新可自动完成任务(tasks 空)且当天有 skip → 分母收敛到 done+skip，进度100%；
//   服务端又动态追加新任务(tasks 非空) → 恢复动态分母继续跟进，不锁死。
//   统一在"全跳过 else 分支"与"正常规划"两处调用，杜绝分母停在旧值。
- (void)afRefreshFarmProgressTotalForTasks:(NSArray *)tasks {
    NSString *day = getCurrentDateString();
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    NSString *doneKey = [NSString stringWithFormat:@"afp_claimcat_农场_%@", day];
    NSString *skipKey = [NSString stringWithFormat:@"afp_skip_农场_%@", day];
    NSString *totalKey = [NSString stringWithFormat:@"afp_total_农场_%@", day];
    NSInteger done = [[d objectForKey:doneKey] integerValue];
    NSInteger skip = [[d objectForKey:skipKey] integerValue];
    NSInteger pending = 0;
    @synchronized (self) {
        for (NSDictionary *q in (vitalityTaskQueue ?: @[])) {
            if ([[q[@"scenePrefix"] description] isEqualToString:@"芭芭农场"]) pending++;
        }
    }
    for (NSDictionary *t in (tasks ?: @[])) {
        if ([[t[@"scenePrefix"] description] isEqualToString:@"芭芭农场"]) pending++;
    }
    NSInteger total;
    if (!tasks.count && skip > 0) {
        total = done + skip;
    } else {
        total = done + pending + skip;
    }
    if (total > 0) [d setInteger:total forKey:totalKey];
    NSString *body = [self afProgressLineBody:@"农场" done:done total:total recent:@""];
    [self afUpsertCategoryProgressLine:@"农场" body:body];
}

- (void)recordStage:(NSString *)stage {'''
add('V4758-04-farm-progress-settle-method', MF, old4, new4)

# 规则5：农场全跳过 else 分支调用收敛方法
old5 = '''            } else {
                if (allFoundTasks.count > 0) {
                    NSLog(@"[AntForestPort] 芭芭农场：当前所有任务奖励已全部领取完毕");
                }
            }'''
new5 = '''            } else {
                // v4.7.58: 本轮无新可自动入队农场任务→ 刷新分母并收敛(剩余无法自动完成的已计入skip)，
                //   否则分母停在旧值、进度到不了 100%。
                [self afRefreshFarmProgressTotalForTasks:@[]];
                if (allFoundTasks.count > 0) {
                    NSLog(@"[AntForestPort] 芭芭农场：当前所有任务奖励已全部领取完毕");
                }
            }'''
add('V4758-05-farm-settle-in-else', MF, old5, new5)

# 规则6：农场原内联分母块替换为统一方法调用
old6 = '''                {
                    NSString *afDay = getCurrentDateString();
                    NSUserDefaults *afD = NSUserDefaults.standardUserDefaults;
                    NSInteger afDone = [[afD objectForKey:[NSString stringWithFormat:@"afp_claimcat_农场_%@", afDay]] integerValue];
                    NSInteger afFarmPending = 0;
                    @synchronized (self) {
                        for (NSDictionary *afQ in (vitalityTaskQueue ?: @[])) {
                            NSString *afQScene = afQ[@"scenePrefix"];
                            if ([afQScene isEqualToString:@"芭芭农场"]) afFarmPending++;
                        }
                    }
                    // 尚未入队的本轮任务也要计入待办
                    for (NSDictionary *afT in tasksToQueue) {
                        NSString *afTS = afT[@"scenePrefix"];
                        if ([afTS isEqualToString:@"芭芭农场"]) afFarmPending++;
                    }
                    // v4.7.53：无法自动完成而跳过的任务算当天已完成，分母计入 skip，
                    //   与分子(done+skip)同口径，进度才能到 100%、速览区正确判定完成。
                    NSInteger afSkip = [[afD objectForKey:[NSString stringWithFormat:@"afp_skip_农场_%@", afDay]] integerValue];
                    NSInteger afTotal = afDone + afFarmPending + afSkip;
                    if (afTotal > 0) [afD setInteger:afTotal forKey:[NSString stringWithFormat:@"afp_total_农场_%@", afDay]];
                }'''
new6 = '''                // v4.7.58: 统一走独立方法——本轮无新可自动完成任务时收敛分母到 100%，
                //   服务端动态追加任务时下一轮自动恢复动态分母，彻底解决"剩余无法完成任务卡进度"。
                [self afRefreshFarmProgressTotalForTasks:tasksToQueue];'''
add('V4758-06-farm-settle-replace-inline', MF, old6, new6)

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
# 落盘重放后的源码供验证
open('/tmp/af_final4758/antforest__AntForestManager.m', 'w', encoding='utf-8').write(mem[MF]) if __import__('os').path.isdir('/tmp/af_final4758') else None
