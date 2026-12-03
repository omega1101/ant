# -*- coding: utf-8 -*-
"""v4.7.45 payload 生成器
改动：
  1) 彻底修复农场分母 150：根因是唯一更新分母的"规划N项待完成"日志只在 shouldStart
     （队列空→启动）那一轮发，后台循环常驻时永远走 else"已追加N项"，分母此后从不更新，
     卡在很早以前误记的探测上限150。改为在队列处理后无论 shouldStart 与否，
     都用"当天已完成农场数 + 当前队列农场待办数"动态写入分母。
  2) 首页任务速览只显示未完成任务，已完成（含100%）不再占用速览区域。
基于 af_payload_v47440.b64（262 条全量）追加。
"""
import base64, gzip, json, sys

BASE = 'af_payload_v47440.b64'
OUT = 'af_payload_v47450.b64'
rules = json.loads(gzip.decompress(base64.b64decode(open(BASE, encoding='utf-8').read().strip())).decode())
NEW = []
def add(name, f, old, new): NEW.append((f, name, old, new))

# 先重放历史规则到内存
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
print('历史 262 条重放到内存完成')

# ---------- 1. 农场分母：每轮动态写入 ----------
add('V4745-01-farm-total-dynamic', 'antforest/AntForestManager.m',
'''                if (shouldStart) {
                    [self recordStage:[NSString stringWithFormat:@"芭芭农场：规划 %lu 项待完成与领肥料操作", (unsigned long)tasksToQueue.count]];''',
'''                // v4.7.45: 每轮（含常驻循环走 else 分支时）都用"当天已完成 + 当前队列农场待办"
                //  动态写入分母。旧逻辑只在 shouldStart 那一轮发"规划N项待完成"才更新分母，
                //  后台循环常驻时 vitalityTaskRunning 一直 YES，分母永远卡在很早误记的探测上限150。
                {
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
                    NSInteger afTotal = afDone + afFarmPending;
                    if (afTotal > 0) [afD setInteger:afTotal forKey:[NSString stringWithFormat:@"afp_total_农场_%@", afDay]];
                }
                if (shouldStart) {
                    [self recordStage:[NSString stringWithFormat:@"芭芭农场：规划 %lu 项待完成与领肥料操作", (unsigned long)tasksToQueue.count]];''')

# ---------- 2. 首页速览只显示未完成 ----------
# 2a. refresh：移除已完成部分的渲染
add('V4745-02-overview-pending-only', 'PortEntry.m',
'''        if (!afOvPending.count && !afOvDone.count) {
            self.afOverviewLabel.text = @"暂无进行中的任务";
        } else {
            NSMutableString *afOvText = [NSMutableString string];
            for (NSString *afOvLine in afOvPending) [afOvText appendFormat:@"%@\\n", afOvLine];
            if (afOvPending.count && afOvDone.count) [afOvText appendString:@"—— 已完成 ——\\n"];
            for (NSString *afOvLine in afOvDone) [afOvText appendFormat:@"%@\\n", afOvLine];
            self.afOverviewLabel.text = [afOvText stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]];
        }''',
'''        // v4.7.45: 速览只显示未完成任务；已完成的不在本区域展示（导出日志里仍保留完成分组）。
        if (!afOvPending.count) {
            self.afOverviewLabel.text = afOvDone.count ? @"✅ 今日任务已全部完成" : @"暂无进行中的任务";
        } else {
            NSMutableString *afOvText = [NSMutableString string];
            for (NSString *afOvLine in afOvPending) [afOvText appendFormat:@"%@\\n", afOvLine];
            self.afOverviewLabel.text = [afOvText stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]];
        }''')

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
