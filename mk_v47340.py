#!/usr/bin/env python3.11
# -*- coding: utf-8 -*-
# v4.7.34: 全量体检后的最优优化（代码/日志/UI/账号隔离）
#   A1 浇水"诊断"日志穿透面板 -> 改"诊断 ·"前缀走现有静默（浇水×好友会刷屏）
#   A2 "成功收取X能量"逐条 addLog 与 v4.7.33 的 ⟳[收取] 重复 -> 静默日志，保留排行榜统计与战果
#   A3 "检测到每日能量签到"漏网 -> 加入签到静默词
#   A4 (/19 vs /20) 核验为误报：/19 文案已注明"留1次手动"，是刻意口径，不改
#   A5 扩展模块入口写死"14项" -> 动态 allModuleIds.count（实际36项）
#   B1 扩展模块 cell 用默认样式注册，detailTextLabel 为 nil 导致状态行不显示 -> 改 Subtitle 样式
#   B2 afAccountScope/afScopedKey 定义在使用之后且头文件无声明 -> 顶部补前置声明消除隐式声明
#   B3 切号清理补 friendsBubbles 过期气泡 -> 避免旧账号蹲点气泡被新账号误用（展示类键不动）
import base64, gzip, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
PREV = os.path.join(HERE, 'af_payload_v47330.b64')
OUT  = os.path.join(HERE, 'af_payload_v47340.b64')
MGR  = 'antforest/AntForestManager.m'
PE   = 'PortEntry.m'
EXT  = 'antforest/AntForestExtModules.m'

prev = json.loads(gzip.decompress(base64.b64decode(open(PREV, encoding='utf-8').read().strip())))

rules = []
def add(name, old, new, f=MGR):
    rules.append([f, name, old, new])

# ---------- A1. 浇水诊断日志静默（两条） ----------
add('V4734-01-water-diag-1',
'''    [self recordStage:[NSString stringWithFormat:@"浇水 · 诊断：请求第 %lu/%lu 次浇水（提醒=%@）", (unsigned long)(waterSucceededCount + 1), (unsigned long)waterTargetCount, self.waterReminderEnabled ? @"开" : @"关"]];''',
'''    [self recordStage:[NSString stringWithFormat:@"诊断 · 浇水请求第 %lu/%lu 次（提醒=%@）", (unsigned long)(waterSucceededCount + 1), (unsigned long)waterTargetCount, self.waterReminderEnabled ? @"开" : @"关"]];''')

add('V4734-02-water-diag-2',
'''    [self recordStage:[NSString stringWithFormat:@"浇水 · 诊断：收取回包 %@", waterResponseSummary(args)]];''',
'''    [self recordStage:[NSString stringWithFormat:@"诊断 · 浇水回包 %@", waterResponseSummary(args)]];''')

# ---------- A2. 成功收能量日志静默（保留排行榜统计） ----------
add('V4734-03-collect-result-silence',
'''        [self recordStage:message];

        // v3.2.51: 按好友维度统计今日实际收取能量''',
'''        // v4.7.34: 该条与 ⟳[收取] 合并行重复，且战果行已汇总；纯静默，保留下方排行榜统计与双击卡复查。
        // [self recordStage:message];

        // v3.2.51: 按好友维度统计今日实际收取能量''')

# ---------- A3. 每日能量签到静默词 ----------
add('V4734-04-sign-daily-silence',
'''        [stage rangeOfString:@"检测到今日已完成能量签到"].location != NSNotFound ||''',
'''        [stage rangeOfString:@"检测到今日已完成能量签到"].location != NSNotFound ||
        [stage rangeOfString:@"检测到每日能量签到"].location != NSNotFound ||''')

# ---------- A5. 扩展入口项数动态 ----------
add('V4734-05-ext-entry-dynamic',
'''    UIButton *extEntry = [self settingsButtonWithTitle:@"扩展模块（14 项）"''',
'''    UIButton *extEntry = [self settingsButtonWithTitle:[NSString stringWithFormat:@"扩展模块（%lu 项）", (unsigned long)[AntForestExtModules sharedInstance].allModuleIds.count]''',
f=PE)

# ---------- B1. cell 改 Subtitle 样式（状态行可见） ----------
add('V4734-06-cell-subtitle',
'''    [tv registerClass:[UITableViewCell class] forCellReuseIdentifier:@"afextcell"];''',
'''    // v4.7.34: 默认样式 detailTextLabel 为 nil，状态行赋值静默失效；
    //  改为 cellForRow 里手动 initWithStyle:Subtitle 创建，此处不再注册默认样式。''',
f=EXT)

# 上面 registerClass 无法指定 style，改用在 cellForRow 里手动 initWithStyle 创建。
add('V4734-07-cell-create-subtitle',
'''    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"afextcell" forIndexPath:indexPath];''',
'''    // v4.7.34: 默认样式 detailTextLabel 为 nil，改 Subtitle 样式创建，状态行才可见。
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"afextcellSubtitle"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"afextcellSubtitle"];''',
f=EXT)

# ---------- B2. 前置声明消除隐式声明 ----------
add('V4734-08-forward-decl',
'''static AntForestManager *afm = nil;''',
'''static NSString *afAccountScope(void);
static NSString *afScopedKey(NSString *baseKey);
static void afResetAllDailyCachesOnAccountSwitch(void);

static AntForestManager *afm = nil;''')

# ---------- B3. 切号清理补 friendsBubbles（旧账号蹲点气泡） ----------
add('V4734-09-switch-clear-bubbles',
'''        sScenesDoneToday = nil;
    }
    NSLog(@"[AntForestPort] 账号切换：已清空全部任务/场景去重缓存，任务以新账号重新调度");''',
'''        sScenesDoneToday = nil;
    }
    // v4.7.34: 切号时清掉旧账号的等待蹲点气泡，避免被新账号扫描误用（昵称/日志为展示数据，保留跨号历史）。
    @synchronized (AntForestManager.class) {
        NSMutableDictionary *fb = [AntForestManager sharedInstance].friendsBubbles;
        if ([fb isKindOfClass:NSMutableDictionary.class]) [fb removeAllObjects];
    }
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"friendsBubbles"];
    NSLog(@"[AntForestPort] 账号切换：已清空任务/场景去重缓存与旧账号蹲点气泡，任务以新账号重新调度");''')

# ---------- 端到端重放 ----------
allrules = prev + rules
files = {}
def get(f):
    if f not in files:
        files[f] = open(os.path.join(HERE, f), encoding='utf-8').read()
    return files[f]

applied = skipped = 0
for f, name, old, new in allrules:
    txt = get(f)
    if new in txt:
        skipped += 1
        continue
    c = txt.count(old)
    if c != 1:
        print(f'ANCHOR FAIL {name} count={c}', file=sys.stderr)
        sys.exit(1)
    files[f] = txt.replace(old, new, 1)
    applied += 1
print(f'端到端重放 OK: applied={applied} skipped={skipped} total={len(allrules)}')

mgr, pe, ext = files[MGR], files[PE], files[EXT]
assert '诊断 · 浇水请求第' in mgr and '诊断 · 浇水回包' in mgr, 'A1 未落地'
assert '// [self recordStage:message];' in mgr, 'A2 未落地'
assert '@"检测到每日能量签到"' in mgr, 'A3 未落地'
assert '扩展模块（%lu 项）' in pe and '@"扩展模块（14 项）"' not in pe, 'A5 未落地'
assert 'afextcellSubtitle' in ext and 'UITableViewCellStyleSubtitle' in ext, 'B1 未落地'
assert 'static NSString *afAccountScope(void);' in mgr, 'B2 未落地'
assert 'removeObjectForKey:@"friendsBubbles"' in mgr, 'B3 未落地'
print('A1/A2/A3/A5/B1/B2/B3 落地确认 OK（A4 核验为误报未改）')

blob = json.dumps(allrules, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
open(OUT, 'wb').write(base64.b64encode(gzip.compress(blob)))
print(f'OK: {os.path.basename(OUT)} rules={len(allrules)} (prev={len(prev)} + {len(rules)})')
