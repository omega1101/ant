#!/usr/bin/env python3.11
# -*- coding: utf-8 -*-
# v4.7.37: 补一次性自愈 —— 让"已经坏掉的当前状态"也能立刻恢复
#   背景: v4.7.36 修了 initializeManager 跨天分支漏清榜单键，但只对"下一次跨天"有效。
#         用户当前 todayCollectedEnergyDate 已被写成今天(12-03)、榜单却残留昨天(1788g)，
#         此状态下跨天分支与 checkAndReset 都不会再触发清理 → 换 v4.7.36 仍显示旧数据。
#   修复: 首次启动本版时，用一次性迁移标记 afRankResetMigrated4737 强制清一次两个榜单键；
#         之后标记置位，交回正常跨天逻辑，不再重复清。
import base64, gzip, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
PREV = os.path.join(HERE, 'af_payload_v47360.b64')
OUT  = os.path.join(HERE, 'af_payload_v47370.b64')
PE   = 'PortEntry.m'

prev = json.loads(gzip.decompress(base64.b64decode(open(PREV, encoding='utf-8').read().strip())))

rules = []
def add(name, old, new, f=PE):
    rules.append([f, name, old, new])

# initializeManager 跨天分支之后，加一次性自愈（针对已损坏的存量状态）
add('V4737-01-one-time-selfheal',
'''        [defaults removeObjectForKey:@"afFriendCollectRankToday"];
        [defaults removeObjectForKey:@"afPkFriendCollectRankToday"];
        [defaults synchronize];
    }
    manager.enableAutoCollect = [defaults boolForKey:@"enableAutoCollect"];''',
'''        [defaults removeObjectForKey:@"afFriendCollectRankToday"];
        [defaults removeObjectForKey:@"afPkFriendCollectRankToday"];
        [defaults synchronize];
    }
    // v4.7.37: 一次性自愈——升级前日期开关已被写成今天、榜单却残留昨天数据（跨天分支不再触发），
    //  首次启动本版强制清一次并置标记；今天是哪天都归零重算，之后交回正常跨天逻辑。
    if (![defaults boolForKey:@"afRankResetMigrated4737"]) {
        [defaults removeObjectForKey:@"afFriendCollectRankToday"];
        [defaults removeObjectForKey:@"afPkFriendCollectRankToday"];
        [defaults setBool:YES forKey:@"afRankResetMigrated4737"];
        [defaults synchronize];
    }
    manager.enableAutoCollect = [defaults boolForKey:@"enableAutoCollect"];''')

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

pe = files[PE]
assert 'afRankResetMigrated4737' in pe, 'V4737-01 未落地'
assert pe.count('afRankResetMigrated4737') == 2, '一次性标记读写不全'
for ln in pe.splitlines():
    if 'v4.7.37' in ln or 'afRankResetMigrated4737' in ln:
        if ln.count('[') != ln.count(']'):
            print(f'BRACKET FAIL: {ln}', file=sys.stderr); sys.exit(1)
print('V4737-01 落地确认 OK，方括号平衡 OK')

blob = json.dumps(allrules, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
open(OUT, 'wb').write(base64.b64encode(gzip.compress(blob)))
print(f'OK: {os.path.basename(OUT)} rules={len(allrules)} (prev={len(prev)} + {len(rules)})')
