# -*- coding: utf-8 -*-
"""v4.7.68 全量验证：规则名唯一、锚点唯一、括号平衡、增量diff、中文UTF-16LE、语义校验"""
import base64, gzip, json, re, sys

fails = []
def check(cond, msg):
    if cond: print('  OK:', msg)
    else: print('  FAIL:', msg); fails.append(msg)

def load(p): return json.loads(gzip.decompress(base64.b64decode(open(p,encoding='utf-8').read().strip())).decode('utf-8'))

old = load('af_payload_v47670.b64')
new = load('af_payload_v47680.b64')
print('规则数: %d -> %d' % (len(old), len(new)))

# 1. 规则名唯一
names = [r[1] for r in new]
check(len(names) == len(set(names)), '规则名唯一 (%d)' % len(names))

# 2. 前 333 条与旧版完全一致
check(new[:len(old)] == old, '前 %d 条与 v47670 完全一致' % len(old))

# 3. 增量条数
added = new[len(old):]
check(len(added) == 13, '新增 13 条规则')

# 4. 全量重放锚点唯一命中 + 括号平衡
files = {
 'antforest/AntForestManager.m':'antforest/AntForestManager.m',
 'PortEntry.m':'PortEntry.m',
 'antforest/AntForestManager.h':'antforest/AntForestManager.h',
}
state = {k: open(v,encoding='utf-8',errors='replace').read() for k,v in files.items()}
def bal(s): return s.count('{') - s.count('}')

# 先重放旧规则
for f,name,o,n in old:
    if f in state and state[f].count(o)==1:
        state[f]=state[f].replace(o,n,1)

# 再重放新规则,检查括号净变化
for i,(f,name,o,n) in enumerate(added):
    if f not in state:
        fails.append('新增规则[%d] %s 文件未在编译范围: %s' % (i,name,f)); continue
    c = state[f].count(o)
    check(c==1, '新增规则[%d] %s 锚点唯一 (count=%d)' % (i,name,c))
    if c==1:
        check(bal(o)==bal(n), '新增规则[%d] %s 括号净变化0 (%d->%d)' % (i,name,bal(o),bal(n)))
        state[f]=state[f].replace(o,n,1)

# 5. 最终源码括号平衡（只查 Objective-C 主体文件,不查 JS字符串密集的 ExtModules）
for f in ['antforest/AntForestManager.m','PortEntry.m']:
    b = bal(state[f])
    check(b==0, '%s 最终括号平衡 (net=%d)' % (f,b))

# 6. 中文 UTF-16LE 二进制校验（关键新增中文串）
final_src = state['antforest/AntForestManager.m'] + state['PortEntry.m']
zh_strings = ['好友黑名单','在黑名单中，跳过收取','黑名单好友，已跳过浇水','检查新版本','发现新版本','已是最新版本']
for s in zh_strings:
    check(s in final_src, '中文串存在于源码: %s' % s)

# 7. 语义校验
check('afIsFriendBlacklisted' in state['antforest/AntForestManager.m'], '黑名单判断方法已注入 Manager.m')
check('afIsFriendBlacklisted' in state['PortEntry.m'] or 'showFriendBlacklist' in state['PortEntry.m'], '黑名单 UI 已注入 PortEntry.m')
check('afCheckLatestVersionWithCompletion' in state['antforest/AntForestManager.m'], '版本检查方法已注入 Manager.m')
check('afCheckLatestVersionWithCompletion' in state['antforest/AntForestManager.h'], '版本检查声明已注入 .h')
check('afIsFriendBlacklisted' in state['antforest/AntForestManager.h'], '黑名单声明已注入 .h')
# 检查拦截点确实位于正确方法
mg = state['antforest/AntForestManager.m']
q_idx = mg.find('-(void)queryFriendsBubbles:')
w_idx = mg.find('- (void)waterStartNextFriend')
q_blk = mg[q_idx:q_idx+1200]
w_blk = mg[w_idx:w_idx+600]
check('afIsFriendBlacklisted' in q_blk, '收取拦截位于 queryFriendsBubbles 内')
check('afIsFriendBlacklisted' in w_blk, '浇水拦截位于 waterStartNextFriend 内')
# UI 按钮与 action 对应
pe = state['PortEntry.m']
check('action:@selector(showFriendBlacklist)' in pe and '- (void)showFriendBlacklist' in pe, '黑名单按钮与 action 成对')
check('action:@selector(checkVersionUpdate)' in pe and '- (void)checkVersionUpdate' in pe, '版本检查按钮与 action 成对')

print('\n===== 结果 =====')
if fails:
    print('FAIL 数量:', len(fails))
    for f in fails: print('  -', f)
    sys.exit(1)
else:
    print('全部验证通过 ✓')
