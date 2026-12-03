# -*- coding: utf-8 -*-
"""v4.7.53 payload 生成器 — 无法完成的任务(小游戏/答题/需端内手动)直接计入完成

用户诉求："海洋或者农场等有些任务本来就是无法完成的 这种也直接当做已完成"。
截图：农场 27/41(65%)跳过2、海洋 57/59(96%)含跳过4，进度卡住。
根因：v4.7.51 只把"需手动交互完成，已自动跳过"(5381)一条路径计入 afp_skip，
  但代码里还有多条"确定无法完成"的跳过路径完全没计入：
   - 海洋互动型/答题/连续签到/外部游戏任务(6144)：纯 NSLog，截图里"玩一玩疯狂水世界/得拼图"就是这类
   - 通用任务连续多次尝试未成功→需端内手动(5795)：只 recordStage 记日志
   - 农场需界面手动完成·重试3次(7979)：只 recordStage 记日志
  这些任务永远领不到，分母(total)却含它们，进度就卡在 9x% 上不去。
修复：新增统一方法 afCountUnfinishableForCat:title: —— 按"类别+规范化标题+日期"去重，
  +1 写入 afp_skip_<cat>_<day>(v4.7.51 已让 skipped 计入完成分子)，并刷新该类进度行。
  在上述 3 处调用。这样这类任务直接当作已完成，进度不再卡住。

基于 af_payload_v47520.b64（280 条全量）追加。
"""
import base64, gzip, json, sys

BASE = 'af_payload_v47520.b64'
OUT = 'af_payload_v47530.b64'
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

# ---------- 规则1：新增统一"无法完成计入完成"方法，插在 afProgressLineBody 之后 ----------
old1 = '''    if (head.length && recent.length) return [NSString stringWithFormat:@"%@ · 最近：%@", head, recent];
    if (head.length) return head;
    return recent.length ? [NSString stringWithFormat:@"最近：%@", recent] : @"进行中";
}

- (void)recordStage:(NSString *)stage {'''
new1 = '''    if (head.length && recent.length) return [NSString stringWithFormat:@"%@ · 最近：%@", head, recent];
    if (head.length) return head;
    return recent.length ? [NSString stringWithFormat:@"最近：%@", recent] : @"进行中";
}

// v4.7.53：确定无法自动完成的任务(小游戏/答题/需端内手动/连续失败)直接计入完成。
//   按"类别+规范化标题+日期"去重，同一任务当天只计一次，避免每轮探测重复 +1。
//   复用 v4.7.51 的 afp_skip_<cat> —— 它已在 afProgressLineBody 里计入完成分子。
- (void)afCountUnfinishableForCat:(NSString *)cat title:(NSString *)title {
    if (!cat.length) return;
    NSString *norm = afManualTaskKey(title);
    if (!norm.length) norm = @"未命名任务";
    NSString *dayKey = getCurrentDateString();
    NSString *markKey = [NSString stringWithFormat:@"afUnfinishable_%@_%@_%@", cat, norm, dayKey];
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    if ([d boolForKey:markKey]) return;  // 已计入过
    [d setBool:YES forKey:markKey];
    NSString *skipKey = [NSString stringWithFormat:@"afp_skip_%@_%@", cat, dayKey];
    NSInteger skipped = [d integerForKey:skipKey] + 1;
    [d setInteger:skipped forKey:skipKey];
    // 同步刷新该类进度行，让速览区立即反映"含跳过"
    NSInteger done = [[d objectForKey:[NSString stringWithFormat:@"afp_claimcat_%@_%@", cat, dayKey]] integerValue];
    NSInteger total = [[d objectForKey:[NSString stringWithFormat:@"afp_total_%@_%@", cat, dayKey]] integerValue];
    NSString *recent = [NSString stringWithFormat:@"%@（无法自动完成·计完成）", norm];
    [self afUpsertCategoryProgressLine:cat body:[self afProgressLineBody:cat done:done total:total recent:recent]];
}

- (void)recordStage:(NSString *)stage {'''
add('V4753-01-unfinishable-counter-method', 'antforest/AntForestManager.m', old1, new1)

# ---------- 规则2：海洋互动型/答题/小游戏任务计入完成 ----------
old2 = '''                    NSLog(@"🌊 [神奇海洋] 任务【%@】属于互动型/答题/连续签到/外部游戏任务，不支持直接RPC完成，已自动跳过", taskTitle);'''
new2 = '''                    // v4.7.53：这类任务本来就无法自动完成，直接计入完成，不让进度卡住。
                    [self afCountUnfinishableForCat:@"海洋" title:taskTitle];
                    NSLog(@"🌊 [神奇海洋] 任务【%@】属于互动型/答题/连续签到/外部游戏任务，不支持直接RPC完成，已自动跳过", taskTitle);'''
add('V4753-02-ocean-unfinishable', 'antforest/AntForestManager.m', old2, new2)

# ---------- 规则3：通用任务连续失败需端内手动，计入完成 ----------
old3 = '''                [self recordStage:[NSString stringWithFormat:@"%@：任务 [%@] 连续多次尝试未成功，判定需端内手动交互，已加入当天黑名单不再尝试", moduleTag, taskTitle]];
                markManualTaskBlockedToday(taskTitle, moduleTag);'''
new3 = '''                // v4.7.53：连续失败判定需端内手动=无法自动完成，计入完成，不让进度卡住。
                NSString *afUnfinCat = [moduleTag isEqualToString:@"神奇海洋"] ? @"海洋" :
                                       ([moduleTag isEqualToString:@"芭芭农场"] ? @"农场" :
                                        ([moduleTag isEqualToString:@"AI摸鱼"] ? @"摸鱼" :
                                         ([moduleTag isEqualToString:@"新版保护地"] ? @"巡护" : @"领奖")));
                [self afCountUnfinishableForCat:afUnfinCat title:taskTitle];
                [self recordStage:[NSString stringWithFormat:@"%@：任务 [%@] 连续多次尝试未成功，判定需端内手动交互，已加入当天黑名单不再尝试", moduleTag, taskTitle]];
                markManualTaskBlockedToday(taskTitle, moduleTag);'''
add('V4753-03-generic-unfinishable', 'antforest/AntForestManager.m', old3, new3)

# ---------- 规则4：农场需界面手动完成(重试3次)计入完成 ----------
old4 = '''                                [self recordStage:[NSString stringWithFormat:@"芭芭农场：“%@”需在界面手动完成（服务端要求真实操作，已跳过）", taskTitle]];'''
new4 = '''                                // v4.7.53：农场需端内手动=无法自动完成，计入完成，不让进度卡住。
                                [self afCountUnfinishableForCat:@"农场" title:taskTitle];
                                [self recordStage:[NSString stringWithFormat:@"芭芭农场：“%@”需在界面手动完成（服务端要求真实操作，已跳过）", taskTitle]];'''
add('V4753-04-farm-unfinishable', 'antforest/AntForestManager.m', old4, new4)

# ---------- 规则5：海洋分母把 skip 计入(与 v4.7.51 分子口径一致) ----------
old5 = '''            NSInteger afOTotal = afODone + afOPending;
            if (afOTotal > 0) [afOD setInteger:afOTotal forKey:[NSString stringWithFormat:@"afp_total_海洋_%@", afODay]];'''
new5 = '''            // v4.7.53：无法自动完成而跳过的任务也算当天已完成，分母要把 skip 计入，
            //   否则分子(done+skip)含它、分母(done+pending)不含，进度永远差一截到不了 100%。
            NSInteger afOSkip = [[afOD objectForKey:[NSString stringWithFormat:@"afp_skip_海洋_%@", afODay]] integerValue];
            NSInteger afOTotal = afODone + afOPending + afOSkip;
            if (afOTotal > 0) [afOD setInteger:afOTotal forKey:[NSString stringWithFormat:@"afp_total_海洋_%@", afODay]];'''
add('V4753-05-ocean-total-include-skip', 'antforest/AntForestManager.m', old5, new5)

# ---------- 规则6：农场分母把 skip 计入 ----------
old6 = '''                    NSInteger afTotal = afDone + afFarmPending;
                    if (afTotal > 0) [afD setInteger:afTotal forKey:[NSString stringWithFormat:@"afp_total_农场_%@", afDay]];'''
new6 = '''                    // v4.7.53：无法自动完成而跳过的任务算当天已完成，分母计入 skip，
                    //   与分子(done+skip)同口径，进度才能到 100%、速览区正确判定完成。
                    NSInteger afSkip = [[afD objectForKey:[NSString stringWithFormat:@"afp_skip_农场_%@", afDay]] integerValue];
                    NSInteger afTotal = afDone + afFarmPending + afSkip;
                    if (afTotal > 0) [afD setInteger:afTotal forKey:[NSString stringWithFormat:@"afp_total_农场_%@", afDay]];'''
add('V4753-06-farm-total-include-skip', 'antforest/AntForestManager.m', old6, new6)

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
