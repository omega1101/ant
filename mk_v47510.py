# -*- coding: utf-8 -*-
"""v4.7.51 payload 生成器 — 跳过任务计入完成数
用户要求："需要交互等跳过的任务也算做已完成"。
背景：进度行 afProgressLineBody 里，跳过数 afp_skip_<cat>（需手动交互/当天拉黑·需手动的任务）
  只作为"跳过N"附加显示，不计入百分比分子。导致如"农场 27/33 跳过2"这类进度卡住、
  速览区（只显示非100%的类别）一直挂着这些实际当天不会再做的任务。
修复：在 afProgressLineBody 内把 skipped 提前读取，定义 effectiveDone = done + skipped，
  用它替换 X/N 显示与百分比计算。这些任务本来"当天不再尝试、跨天恢复"，算作当天已处理完成合理。
  跳过文案改为"含跳过N"说明分子已包含，避免 X/N 与百分比对不上的困惑。
  跨天 skipped 键随日期重建，不影响次日统计。
基于 af_payload_v47500.b64（277 条全量）追加。
"""
import base64, gzip, json, sys

BASE = 'af_payload_v47500.b64'
OUT = 'af_payload_v47510.b64'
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
print('历史 277 条重放到内存完成')

# ---------- 跳过任务计入完成数 ----------
add('V4751-01-skipped-counts-as-done', 'antforest/AntForestManager.m',
'''- (NSString *)afProgressLineBody:(NSString *)cat done:(NSInteger)done total:(NSInteger)total recent:(NSString *)recent {
    NSString *dayKey = getCurrentDateString();
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    NSString *head = nil;
    // v4.7.17: 海洋进度行同时显示"任务 X/N"与"清理 M/20位"两个维度。
    // 旧版只要有清理数 head 就被"清理 M/20位"占满，把做任务进度完全盖住，无法判断任务完成还是卡住。
    if ([cat isEqualToString:@"海洋"]) {
        NSString *taskHead = nil;
        if (total > 0) {
            taskHead = [NSString stringWithFormat:@"任务 %ld/%ld（%ld%%）", (long)done, (long)total, (long)MIN(100, done * 100 / total)];
        } else if (done > 0) {
            taskHead = [NSString stringWithFormat:@"任务已完成 %ld 项", (long)done];
        } else {
            taskHead = @"任务 0/0（待拉取）";
        }
        NSInteger cleaned = [[d objectForKey:[NSString stringWithFormat:@"afp_ocean_clean_%@", dayKey]] integerValue];
        head = cleaned > 0 ? [NSString stringWithFormat:@"%@ · 清理 %ld/20位", taskHead, (long)cleaned] : taskHead;
    }
    if (!head.length) {
        if (total > 0) {
            head = [NSString stringWithFormat:@"%ld/%ld（%ld%%）", (long)done, (long)total, (long)MIN(100, done * 100 / total)];
        } else if (done > 0) {
            head = [NSString stringWithFormat:@"已完成 %ld 项", (long)done];
        }
    }
    NSInteger skipped = [[d objectForKey:[NSString stringWithFormat:@"afp_skip_%@_%@", cat, dayKey]] integerValue];
    if (skipped > 0) head = head.length ? [NSString stringWithFormat:@"%@ · 跳过%ld", head, (long)skipped] : [NSString stringWithFormat:@"跳过%ld", (long)skipped];''',
'''- (NSString *)afProgressLineBody:(NSString *)cat done:(NSInteger)done total:(NSInteger)total recent:(NSString *)recent {
    NSString *dayKey = getCurrentDateString();
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    // v4.7.51: 需手动交互/当天拉黑而跳过的任务算作当天已完成（它们"当天不再尝试、跨天恢复"）。
    //   把跳过数计入完成分子，避免进度卡住、速览区一直挂着这些当天不会再做的任务。
    NSInteger skipped = [[d objectForKey:[NSString stringWithFormat:@"afp_skip_%@_%@", cat, dayKey]] integerValue];
    NSInteger effectiveDone = done + skipped;
    NSString *head = nil;
    // v4.7.17: 海洋进度行同时显示"任务 X/N"与"清理 M/20位"两个维度。
    // 旧版只要有清理数 head 就被"清理 M/20位"占满，把做任务进度完全盖住，无法判断任务完成还是卡住。
    if ([cat isEqualToString:@"海洋"]) {
        NSString *taskHead = nil;
        if (total > 0) {
            taskHead = [NSString stringWithFormat:@"任务 %ld/%ld（%ld%%）", (long)effectiveDone, (long)total, (long)MIN(100, effectiveDone * 100 / total)];
        } else if (effectiveDone > 0) {
            taskHead = [NSString stringWithFormat:@"任务已完成 %ld 项", (long)effectiveDone];
        } else {
            taskHead = @"任务 0/0（待拉取）";
        }
        NSInteger cleaned = [[d objectForKey:[NSString stringWithFormat:@"afp_ocean_clean_%@", dayKey]] integerValue];
        head = cleaned > 0 ? [NSString stringWithFormat:@"%@ · 清理 %ld/20位", taskHead, (long)cleaned] : taskHead;
    }
    if (!head.length) {
        if (total > 0) {
            head = [NSString stringWithFormat:@"%ld/%ld（%ld%%）", (long)effectiveDone, (long)total, (long)MIN(100, effectiveDone * 100 / total)];
        } else if (effectiveDone > 0) {
            head = [NSString stringWithFormat:@"已完成 %ld 项", (long)effectiveDone];
        }
    }
    if (skipped > 0) head = head.length ? [NSString stringWithFormat:@"%@ · 含跳过%ld", head, (long)skipped] : [NSString stringWithFormat:@"含跳过%ld", (long)skipped];''')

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
