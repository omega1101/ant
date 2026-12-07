# -*- coding: utf-8 -*-
import base64, gzip, json, re

def load(p):
    return json.loads(gzip.decompress(base64.b64decode(open(p, encoding='utf-8').read().strip())).decode('utf-8'))

objs = load('af_payload_v47690.b64')
prev = load('af_payload_v47680.b64')
fails = []

# 1) 规则名唯一
names = [r[1] for r in objs]
dup = {n for n in names if names.count(n) > 1}
if dup:
    fails.append('规则名重复: %s' % dup)
else:
    print('规则名唯一: OK (%d 条)' % len(names))

# 2) 前 346 条与旧版完全一致
if objs[:len(prev)] != prev:
    fails.append('前 %d 条与 v47680 不一致' % len(prev))
else:
    print('前 346 条与 v47680 完全一致: OK')

# 3) 全量重放到基线
files = {'antforest/AntForestManager.m':'antforest/AntForestManager.m',
         'PortEntry.m':'PortEntry.m',
         'antforest/AntForestManager.h':'antforest/AntForestManager.h'}
state = {k: open(v, encoding='utf-8', errors='replace').read() for k, v in files.items()}
for i,(f,name,o,n) in enumerate(objs):
    if f not in state:
        continue
    c = state[f].count(o)
    if c != 1:
        fails.append('全量重放 rule[%d] %s anchor count=%d' % (i,name,c))
        continue
    state[f] = state[f].replace(o,n,1)
print('全量重放锚点: 完成')

# 4) 去掉字符串/注释后的括号配对（完整源码）
def strip(s):
    out=[]; i=0; n=len(s)
    while i<n:
        if s[i:i+2]=='//':
            j=s.find('\n',i); i=n if j<0 else j; continue
        if s[i:i+2]=='/*':
            j=s.find('*/',i+2); i=n if j<0 else j+2; continue
        if s[i]=='"' or s[i]=="'":
            q=s[i]; i+=1
            while i<n:
                if s[i]=='\\': i+=2; continue
                if s[i]==q: i+=1; break
                i+=1
            out.append('""'); continue
        out.append(s[i]); i+=1
    return ''.join(out)

for f,txt in state.items():
    c = strip(txt)
    for op,cl in [('(',')'),('[',']'),('{','}')]:
        d = c.count(op)-c.count(cl)
        if d != 0:
            fails.append('%s 括号不配对 %s%s diff=%d' % (f,op,cl,d))
    print('  括号配对 %s: OK' % f.split('/')[-1])

# 5) 中文 UTF-16LE 校验（新增规则里的中文必须能在 payload 里还原）
new = objs[len(prev):]
blob = ' '.join(str(x) for r in new for x in r)
for kw in ['好友黑名单','已屏蔽','已解除','列表勾选','勾选的好友','搜索好友','刷新']:
    if kw not in blob:
        fails.append('中文缺失: %s' % kw)
print('中文关键文案: OK')

# 6) 静态语法风险检查：链式点语法后跟带参方法（上次编译错误根因）
# 只在新增规则里查 .method: 模式（排除属性读取）
for f,name,o,n in new:
    clean = strip(n)
    for m in re.finditer(r'\.[A-Za-z_]\w*\s*:', clean):
        fails.append('%s 疑似链式点语法+带参方法 at col %d' % (name, m.start()))
print('链式点语法风险检查: 完成')

# 7) 检查 New 里没有孤立的 expected ';' 模式（方括号后直接点语法带参我们已避免）
for f,name,o,n in new:
    if 'stringByTrimmingCharactersInSet:' in n:
        # 确认是显式方括号形式
        if re.search(r'\.\s*stringByTrimming', n):
            fails.append('%s 仍有链式 stringByTrimming' % name)
print('trimming 语法检查: OK')

print('\n===== 验证结果 =====')
if fails:
    for x in fails:
        print('FAIL:', x)
    raise SystemExit(1)
else:
    print('ALL PASS — 规则数 %d (新增 %d)' % (len(objs), len(new)))
