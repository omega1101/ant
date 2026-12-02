#!/usr/bin/env python3.11
# -*- coding: utf-8 -*-
# v4.7.33: 同类日志合并，避免刷屏（不改榜单——榜单是支付宝官方渲染，插件不刷首页）
#   1) 收能量球：每个好友连发 6~7 条"收取X的能量球（Ng）" → 归到 ⟳[收取] 一行原地更新
#      （累计当天颗数/克数 + 最近好友），单颗不再单独刷屏。
#   2) 扩展领奖：每轮 15 条"✅ [扩展·今日领奖第N次] 模块（发包/领取）" → 归到 ⟳[扩展领奖] 一行
#      （累计当天次数 + 最近模块），单模块不再单独刷屏。
#   两类都按"同类只占一行、原地实时更新"，与现有 ⟳[海洋]/⟳[庄园] 风格一致。
import base64, gzip, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
PREV = os.path.join(HERE, 'af_payload_v47320.b64')
OUT  = os.path.join(HERE, 'af_payload_v47330.b64')
MGR  = 'antforest/AntForestManager.m'

prev = json.loads(gzip.decompress(base64.b64decode(open(PREV, encoding='utf-8').read().strip())))

rules = []
def add(name, old, new, f=MGR):
    rules.append([f, name, old, new])

# ---------- 1. 收能量球：逐条 → ⟳[收取] 聚合行 ----------
# 1a. 注入聚合方法（复用 afUpsertCategoryProgressLine 的原地更新机制）
add('V4733-01-collect-agg-method',
'''    });
}

// v4.7.14：从海洋清理日志里提取"今日已帮/今日帮 N/20 位"的 N，按当天最大值持久化。''',
'''    });
}

// v4.7.33：收能量球同类合并——当天累计颗数/克数，归到 ⟳[收取] 一行原地更新，不再每颗刷屏。
- (void)afMergeCollectLine:(NSString *)desc grams:(NSString *)grams {
    NSString *dayKey = getCurrentDateString();
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    NSString *ck = [NSString stringWithFormat:@"afp_collect_cnt_%@", dayKey];
    NSString *gk = [NSString stringWithFormat:@"afp_collect_gram_%@", dayKey];
    NSInteger cnt = [[d objectForKey:ck] integerValue] + 1;
    NSInteger gm = [[d objectForKey:gk] integerValue] + [grams integerValue];
    [d setInteger:cnt forKey:ck];
    [d setInteger:gm forKey:gk];
    NSString *body = [NSString stringWithFormat:@"今日已收 %ld 颗 / +%ldg · 最近：%@", (long)cnt, (long)gm, desc];
    [self afUpsertCategoryProgressLine:@"收取" body:body];
}

// v4.7.14：从海洋清理日志里提取"今日已帮/今日帮 N/20 位"的 N，按当天最大值持久化。''')

# 1b. 收取调用改为聚合（重放后文本）
add('V4733-02-collect-call',
'''                        [self recordStage:[NSString stringWithFormat:@"收取%@的能量球（%@g）", targetDesc, remainEnergy]];''',
'''                        [self afMergeCollectLine:targetDesc grams:remainEnergy];''')

# 1c. 帮助收取也聚合（同类）
add('V4733-03-help-collect-call',
'''                        [self recordStage:[NSString stringWithFormat:@"帮助%@收取能量球（%@g）", targetDesc, remainEnergy]];''',
'''                        [self afMergeCollectLine:[NSString stringWithFormat:@"帮助%@", targetDesc] grams:remainEnergy];''')

# ---------- 2. 扩展领奖：逐条 → ⟳[扩展领奖] 聚合行 ----------
# 2a. 注入聚合方法（在 collect 方法之后插桩）
add('V4733-04-extclaim-agg-method',
'''    NSString *body = [NSString stringWithFormat:@"今日已收 %ld 颗 / +%ldg · 最近：%@", (long)cnt, (long)gm, desc];
    [self afUpsertCategoryProgressLine:@"收取" body:body];
}

// v4.7.14：从海洋清理日志里提取"今日已帮/今日帮 N/20 位"的 N，按当天最大值持久化。''',
'''    NSString *body = [NSString stringWithFormat:@"今日已收 %ld 颗 / +%ldg · 最近：%@", (long)cnt, (long)gm, desc];
    [self afUpsertCategoryProgressLine:@"收取" body:body];
}

// v4.7.33：扩展领奖同类合并——当天累计领奖次数，归到 ⟳[扩展领奖] 一行原地更新，不再每个模块刷屏。
- (void)afMergeExtClaimLine:(NSString *)title count:(NSInteger)n {
    NSString *body = [NSString stringWithFormat:@"今日领奖 %ld 次 · 最近：%@", (long)n, title];
    [self afUpsertCategoryProgressLine:@"扩展领奖" body:body];
}

// v4.7.14：从海洋清理日志里提取"今日已帮/今日帮 N/20 位"的 N，按当天最大值持久化。''')

# 2b. 领奖输出改为聚合（重放后文本，V4728-02 已把"第N项"改成"今日领奖第N次"）
add('V4733-05-extclaim-call',
'''        [d setInteger:n forKey:k];
        out = [NSString stringWithFormat:@"✅ [扩展·今日领奖第%ld次] %@", (long)n, body];
    }''',
'''        [d setInteger:n forKey:k];
        [self afMergeExtClaimLine:body count:n];
        return;
    }''')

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

mgr = files[MGR]
# 落地确认
assert 'afMergeCollectLine:targetDesc grams:remainEnergy' in mgr, '收球聚合调用未注入'
assert 'afMergeCollectLine:[NSString stringWithFormat:@"帮助%@", targetDesc]' in mgr, '帮助收球聚合未注入'
assert '- (void)afMergeCollectLine:' in mgr, '收球聚合方法未注入'
assert 'afMergeExtClaimLine:body count:n' in mgr, '领奖聚合调用未注入'
assert '- (void)afMergeExtClaimLine:' in mgr, '领奖聚合方法未注入'
assert '✅ [扩展·今日领奖第%ld次]' not in mgr.split('// ④')[1][:1200] if '// ④' in mgr else True, '旧领奖逐条输出仍在'
print('两类日志合并落地确认 OK')

blob = json.dumps(allrules, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
open(OUT, 'wb').write(base64.b64encode(gzip.compress(blob)))
print(f'OK: {os.path.basename(OUT)} rules={len(allrules)} (prev={len(prev)} + {len(rules)})')
