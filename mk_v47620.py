import base64, gzip, json

BASE = 'af_payload_v47610.b64'
OUT  = 'af_payload_v47620.b64'
MF   = 'antforest/AntForestManager.m'

rules = json.loads(gzip.decompress(base64.b64decode(open(BASE, encoding='utf-8').read().strip())).decode())
mem = {}
def read(f):
    if f not in mem:
        mem[f] = open(f, encoding='utf-8').read()
    return mem[f]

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

# ============ R1: 首次失败拉黑分支补记跳过（领奖/寻宝导流任务卡 0/1 的根因） ============
o1 = '''            if (!alreadyFailed) {
                NSString *displayTitle = (gCurrentExecutingTaskTitle.length && ![gCurrentExecutingTaskTitle containsString:@"#"]) ? [NSString stringWithFormat:@"“%@”", gCurrentExecutingTaskTitle] : @"当前任务";
                [self recordStage:[NSString stringWithFormat:@"%@：%@需手动交互完成，已自动跳过（当天不再尝试，跨天恢复）", moduleTag, displayTitle]];
                markManualTaskBlockedToday(gCurrentExecutingTaskTitle, moduleTag);
            }'''
n1 = '''            if (!alreadyFailed) {
                NSString *displayTitle = (gCurrentExecutingTaskTitle.length && ![gCurrentExecutingTaskTitle containsString:@"#"]) ? [NSString stringWithFormat:@"“%@”", gCurrentExecutingTaskTitle] : @"当前任务";
                [self recordStage:[NSString stringWithFormat:@"%@：%@需手动交互完成，已自动跳过（当天不再尝试，跨天恢复）", moduleTag, displayTitle]];
                markManualTaskBlockedToday(gCurrentExecutingTaskTitle, moduleTag);
                // v4.7.62: 首次失败拉黑路径此前只写黑名单、漏计跳过 → 后续 5889 行直接 continue，
                //   走不到 5912 的计数，导致"去鱼塘得能量"等导流任务分母1/跳过0/完成0 卡在 0/1。
                //   这里与 5912 路径同口径补记：moduleTag→类别，afCountUnfinishableForCat 按标题去重不重复计。
                NSString *afFailCat = [moduleTag isEqualToString:@"神奇海洋"] ? @"海洋" :
                                      ([moduleTag isEqualToString:@"芭芭农场"] ? @"农场" :
                                       ([moduleTag isEqualToString:@"AI摸鱼"] ? @"摸鱼" :
                                        ([moduleTag isEqualToString:@"新版保护地"] ? @"巡护" :
                                         ([moduleTag isEqualToString:@"森林寻宝"] ? @"寻宝" : @"领奖"))));
                [self afCountUnfinishableForCat:afFailCat title:gCurrentExecutingTaskTitle];
            }'''
add('V4762-01-firstfail-count-skip', MF, o1, n1)

# ============ R2: afCountUnfinishableForCat 增加 skip 时同步抬升分母（根治领奖 15/13 倒挂） ============
o2 = '''    // 同步刷新该类进度行，让速览区立即反映"含跳过"
    NSInteger done = [[d objectForKey:[NSString stringWithFormat:@"afp_claimcat_%@_%@", cat, dayKey]] integerValue];
    NSInteger total = [[d objectForKey:[NSString stringWithFormat:@"afp_total_%@_%@", cat, dayKey]] integerValue];
    NSString *recent = [NSString stringWithFormat:@"%@（无法自动完成·计完成）", norm];'''
n2 = '''    // 同步刷新该类进度行，让速览区立即反映"含跳过"
    NSInteger done = [[d objectForKey:[NSString stringWithFormat:@"afp_claimcat_%@_%@", cat, dayKey]] integerValue];
    NSInteger total = [[d objectForKey:[NSString stringWithFormat:@"afp_total_%@_%@", cat, dayKey]] integerValue];
    // v4.7.62: skip 计入完成分子(done+skip)，分母必须同步抬升，否则出现 15/13 这种分子大于分母的倒挂。
    //   海洋/农场有 afRefresh* 方法把 skip 计入分母，但领奖/寻宝/摸鱼等走通用逻辑，此前漏了这一步。
    if (done + skipped > total) {
        total = done + skipped;
        [d setInteger:total forKey:[NSString stringWithFormat:@"afp_total_%@_%@", cat, dayKey]];
    }
    NSString *recent = [NSString stringWithFormat:@"%@（无法自动完成·计完成）", norm];'''
add('V4762-02-skip-raise-total', MF, o2, n2)

# ============ R3: afProgressLineBody 终极兜底——任何类别分子都不大于分母 ============
o3 = '''    NSInteger skipped = [[d objectForKey:[NSString stringWithFormat:@"afp_skip_%@_%@", cat, dayKey]] integerValue];
    NSInteger effectiveDone = done + skipped;
    // v4.7.56 尾数收敛：当天已有无法完成而跳过的任务时，剩余待办若只剩 1~2 个，'''
n3 = '''    NSInteger skipped = [[d objectForKey:[NSString stringWithFormat:@"afp_skip_%@_%@", cat, dayKey]] integerValue];
    NSInteger effectiveDone = done + skipped;
    // v4.7.62: 终极兜底——任何路径下分子(完成+跳过)都不该大于分母，出现则把分母抬到分子，
    //   杜绝 15/13（100%）这种分子倒挂显示（领奖/寻宝/摸鱼等无独立分母刷新方法的类别曾出现）。
    if (effectiveDone > total) total = effectiveDone;
    // v4.7.56 尾数收敛：当天已有无法完成而跳过的任务时，剩余待办若只剩 1~2 个，'''
add('V4762-03-progress-no-invert', MF, o3, n3)

open(OUT, 'w', encoding='utf-8').write(base64.b64encode(gzip.compress(json.dumps(rules, ensure_ascii=False).encode())).decode())
print('TOTAL RULES:', len(rules))
