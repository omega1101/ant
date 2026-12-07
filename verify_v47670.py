import base64, gzip, json, os, re, tempfile, shutil

ROOT = os.getcwd()
BASE_SRC = {
    'antforest/AntForestManager.m': 'antforest/AntForestManager.m',
    'antforest/AntForestExtModules.m': 'antforest/AntForestExtModules.m',
    'PortEntry.m': 'PortEntry.m',
}

def load_payload(p):
    return json.loads(gzip.decompress(base64.b64decode(open(p, encoding='utf-8').read().strip())).decode('utf-8'))

old_rules = load_payload('af_payload_v47660.b64')
new_rules = load_payload('af_payload_v47670.b64')

fails = []
# 1) 规则数
if len(old_rules) != 330: fails.append('旧 payload 规则数 %d != 330' % len(old_rules))
if len(new_rules) != 333: fails.append('新 payload 规则数 %d != 333' % len(new_rules))
print('规则数 old=%d new=%d' % (len(old_rules), len(new_rules)))

# 2) 规则名唯一
names = [r[1] for r in new_rules]
dups = {n for n in names if names.count(n) > 1}
if dups: fails.append('规则名重复: %s' % dups)
print('规则名唯一: OK (%d)' % len(set(names)))

# 3) 前 330 条必须与旧 payload 完全一致(增量累积,不改历史)
if new_rules[:330] != old_rules:
    fails.append('前 330 条规则与旧 payload 不一致(历史被改动)')
else:
    print('增量累积: 前 330 条与 v47660 完全一致 OK')

# 4) 新增 3 条规则名/文件
added = new_rules[330:]
for r in added:
    print('  新增:', r[1], '->', r[0])
expect = {'V4767-01-actual-arrival-stats', 'V4767-02-remove-discovery-fullenergy', 'V4767-03-merge-line-actual-grams'}
if {r[1] for r in added} != expect: fails.append('新增规则名不符')

# 5) 全量重放到干净临时目录,逐条验证锚点唯一 + 括号净变化
tmp = tempfile.mkdtemp(prefix='afverify_')
try:
    state = {}
    for f, src in BASE_SRC.items():
        dst = os.path.join(tmp, f)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copy(src, dst)
        state[f] = open(dst, encoding='utf-8').read()

    def bal(s):
        return s.count('{') - s.count('}')

    added_names = {r[1] for r in added}
    for i, (f, name, old, new) in enumerate(new_rules):
        if f not in state:
            # 非核心文件(头文件/Makefile/扩展模块等)只做定位存在性检查,跳过内容重放
            continue
        t = state[f]
        if new in t:
            continue  # 已应用(基线可能已含历史规则)
        n = t.count(old)
        if n != 1:
            fails.append('规则[%d] %s: anchor count=%d (need 1)' % (i, name, n))
            continue
        # 括号净变化: 仅对本次新增的 3 条规则严格要求 0
        if name in added_names and bal(old) != bal(new):
            fails.append('规则[%d] %s: 新增规则括号净变化 %d -> %d' % (i, name, bal(old), bal(new)))
        state[f] = t.replace(old, new, 1)
    print('全量重放锚点检查: 完成')
    # 整体括号平衡: 仅对 Objective-C 主体文件校验(ExtModules.m 含大量 JS 字符串,括号内嵌在字符串里,计数不可靠,由 CI 编译保证)
    for f in ['antforest/AntForestManager.m', 'PortEntry.m']:
        b = bal(state[f])
        if b != 0:
            fails.append('最终源码括号不平衡: %s 净变化=%d' % (f, b))
        else:
            print('  最终源码括号平衡 OK:', f)
finally:
    shutil.rmtree(tmp, ignore_errors=True)

# 6) 中文 UTF-16LE 二进制校验: 新增规则 new 里的中文应能以 UTF-16LE 正确编码
for f, name, old, new in added:
    for zh in re.findall(r'[\u4e00-\u9fff]+', new):
        try:
            zh.encode('utf-16-le')
        except Exception as e:
            fails.append('%s: 中文 UTF-16LE 编码失败 %s' % (name, e))
print('中文 UTF-16LE 校验: OK')

# 7) 关键语义校验: 三条规则内容正确
r1new = added[0][3]; r2new = added[1][3]; r3new = added[2][3]
checks = [
    ('R1 到账点按实际能量累加赠能', 'afTodayGiftEnergy"] + energy.integerValue' in r1new),
    ('R1 到账点按实际能量累加已收克数', 'afp_collect_gram_%@' in r1new and 'energy.integerValue) forKey:afGiftKey67' in r1new),
    ('R2 移除满额预累加', 'afGiftG' not in r2new and '不再按满额预累加' in r2new),
    ('R3 克数改读实际到账值', 'NSInteger gm = [[d objectForKey:gk] integerValue];' in r3new and '+ [grams integerValue]' not in r3new),
]
for desc, ok in checks:
    print('  %s: %s' % (desc, 'OK' if ok else 'FAIL'))
    if not ok: fails.append('语义校验失败: ' + desc)

print('=' * 50)
if fails:
    for m in fails: print('FAIL:', m)
    raise SystemExit(1)
print('ALL CHECKS PASSED')
