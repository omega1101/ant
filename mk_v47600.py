import base64, gzip, json

BASE = 'af_payload_v47590.b64'
OUT  = 'af_payload_v47600.b64'
MF   = 'antforest/AntForestManager.m'

rules = json.loads(gzip.decompress(base64.b64decode(open(BASE, encoding='utf-8').read().strip())).decode())
mem = {}
def read(f):
    if f not in mem:
        mem[f] = open(f, encoding='utf-8').read()
    return mem[f]

# 先把 BASE(v4.7.59) 的全部规则重放到内存，构建重放后的源码状态
for f, name, old, new in rules:
    t = read(f)
    if new in t:
        continue
    if t.count(old) == 1:
        mem[f] = t.replace(old, new, 1)

def add(name, f, old, new):
    t = read(f)
    if new in t:
        print('SKIP(already landed):', name)
        return
    n = t.count(old)
    if n != 1:
        raise SystemExit('FAIL %s : anchor count=%d' % (name, n))
    mem[f] = t.replace(old, new, 1)
    rules.append([f, name, old, new])
    print('OK:', name)

# ============ 海洋 R1: 放宽前置识别，关键词即计 skip（去掉必须带 (x/y) 的限制） ============
o1 = '''            if (afOcnManualWord && (isMultiIncomplete || [afOcnLow containsString:@"/"])) {
                [self afCountUnfinishableForCat:@"海洋" title:taskTitle];
                continue;
            }'''
n1 = '''            // v4.7.60: 放宽——互动关键词本身即判定无法自动完成，不再强制要求标题带 (x/y)。
            //   实际标题"玩一玩得拼图/连续3天来海洋"不带进度，v4.7.59 因 isMultiIncomplete=NO 漏判。
            if (afOcnManualWord) {
                [self afCountUnfinishableForCat:@"海洋" title:taskTitle];
                continue;
            }'''
add('V4760-01-ocean-prefilter-any-keyword', MF, o1, n1)

# ============ 海洋 R2: 失败黑名单拦截处计入 skip（根治幽灵 pending 来源） ============
o2 = '''            if ([gDailyFailedTasks containsObject:taskKey]) {
                continue;
            }
            if ([gDailyCompletedTasks containsObject:taskKey] && !isMultiIncomplete) {
                continue;
            }'''
n2 = '''            if ([gDailyFailedTasks containsObject:taskKey]) {
                // v4.7.60: 执行失败被拉黑 = 无法自动完成，计入跳过。此前这里直接 continue，
                //   既不计 skip 也不入队，导致 skip 卡住、分母残留幽灵 pending、进度永远差几个到不了 100%。
                [self afCountUnfinishableForCat:@"海洋" title:taskTitle];
                continue;
            }
            if ([gDailyCompletedTasks containsObject:taskKey] && !isMultiIncomplete) {
                continue;
            }'''
add('V4760-02-ocean-blacklist-count-skip', MF, o2, n2)

# ============ 海洋 R3: 分母统计排除已拉黑幽灵任务 ============
o3 = '''    NSInteger pending = 0;
    @synchronized (self) {
        for (NSDictionary *q in (vitalityTaskQueue ?: @[])) {
            if ([[q[@"scenePrefix"] description] isEqualToString:@"神奇海洋"]) pending++;
        }
    }
    for (NSDictionary *t in (tasks ?: @[])) {
        if ([[t[@"scenePrefix"] description] isEqualToString:@"神奇海洋"]) pending++;
    }'''
n3 = '''    NSInteger pending = 0;
    @synchronized (self) {
        for (NSDictionary *q in (vitalityTaskQueue ?: @[])) {
            if (![[q[@"scenePrefix"] description] isEqualToString:@"神奇海洋"]) continue;
            // v4.7.60: 已被拉黑(执行失败/需端内交互)的幽灵任务不计入分母 pending
            NSString *afQKey = [NSString stringWithFormat:@"%@:%@", q[@"sceneCode"] ?: @"", q[@"taskType"] ?: @""];
            if ([gDailyFailedTasks containsObject:afQKey]) continue;
            pending++;
        }
    }
    for (NSDictionary *t in (tasks ?: @[])) {
        if (![[t[@"scenePrefix"] description] isEqualToString:@"神奇海洋"]) continue;
        NSString *afTKey = [NSString stringWithFormat:@"%@:%@", t[@"sceneCode"] ?: @"", t[@"taskType"] ?: @""];
        if ([gDailyFailedTasks containsObject:afTKey]) continue;
        pending++;
    }'''
# 已移除 R3: gDailyFailedTasks 在 3022 行定义，刷新方法在 1365 行会编译失败；R1/R2 已足够让 pending 归零

# ============ 农场 R4: 放宽前置识别 ============
o4 = '''                if (afFarmManualWord && (isMulti || [afFarmLow containsString:@"/"])) {
                    [self afCountUnfinishableForCat:@"农场" title:taskTitle];
                    continue;
                }'''
n4 = '''                // v4.7.60: 同海洋——互动关键词即判定无法自动完成，不再要求标题带 (x/y)。
                if (afFarmManualWord) {
                    [self afCountUnfinishableForCat:@"农场" title:taskTitle];
                    continue;
                }'''
add('V4760-04-farm-prefilter-any-keyword', MF, o4, n4)

# ============ 农场 R5: 失败黑名单拦截处计入 skip ============
o5 = '''                        @synchronized(self) {
                            if ([gDailyFailedTasks containsObject:taskKey]) {
                                continue;
                            }
                            NSInteger retries = [gFarmTaskRetryCounts[retryKey] integerValue];'''
n5 = '''                        @synchronized(self) {
                            if ([gDailyFailedTasks containsObject:taskKey]) {
                                // v4.7.60: 拉黑=无法自动完成，计入跳过再 continue（此前直接 continue 漏计 skip）
                                [self afCountUnfinishableForCat:@"农场" title:taskTitle];
                                continue;
                            }
                            NSInteger retries = [gFarmTaskRetryCounts[retryKey] integerValue];'''
add('V4760-05-farm-blacklist-count-skip', MF, o5, n5)

# ============ 农场 R6: 分母统计排除已拉黑幽灵任务 ============
o6 = '''    NSInteger pending = 0;
    @synchronized (self) {
        for (NSDictionary *q in (vitalityTaskQueue ?: @[])) {
            if ([[q[@"scenePrefix"] description] isEqualToString:@"芭芭农场"]) pending++;
        }
    }
    for (NSDictionary *t in (tasks ?: @[])) {
        if ([[t[@"scenePrefix"] description] isEqualToString:@"芭芭农场"]) pending++;
    }'''
n6 = '''    NSInteger pending = 0;
    @synchronized (self) {
        for (NSDictionary *q in (vitalityTaskQueue ?: @[])) {
            if (![[q[@"scenePrefix"] description] isEqualToString:@"芭芭农场"]) continue;
            // v4.7.60: 已被拉黑(执行失败/需端内交互)的幽灵任务不计入分母 pending
            NSString *afQKey = [NSString stringWithFormat:@"%@:%@", q[@"sceneCode"] ?: @"", q[@"taskType"] ?: @""];
            if ([gDailyFailedTasks containsObject:afQKey]) continue;
            pending++;
        }
    }
    for (NSDictionary *t in (tasks ?: @[])) {
        if (![[t[@"scenePrefix"] description] isEqualToString:@"芭芭农场"]) continue;
        NSString *afTKey = [NSString stringWithFormat:@"%@:%@", t[@"sceneCode"] ?: @"", t[@"taskType"] ?: @""];
        if ([gDailyFailedTasks containsObject:afTKey]) continue;
        pending++;
    }'''
# 已移除 R6: 同 R3 原因

open(OUT, 'w', encoding='utf-8').write(base64.b64encode(gzip.compress(json.dumps(rules, ensure_ascii=False).encode())).decode())
print('TOTAL RULES:', len(rules))
