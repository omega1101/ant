# -*- coding: utf-8 -*-
"""v4.7.56 payload 生成器 — 进度尾数收敛：剩余<=2且已有跳过视为完成，进度到100%

用户日志：⟳[海洋] 任务 57/59（96%）· 含跳过4 —— 速览区一直挂"待办1项"。
根因（数学）：分子 = done+skip = 57；分母 afp_total = done+pending+skip = 59（pending=2）。
  进度 = 57/59 = 96%。只要 pending>0 就永远到不了 100%。
  那 2 个 pending 是反复探测入队却始终完不成的"幽灵任务"，既没完成也没进 skip。
修复：尾数收敛——当天已有跳过任务(skipped>0)时，若剩余待办 = total-effectiveDone 在 1~2 个，
  视为同样无法完成，把分母收敛到 effectiveDone，进度到 100%、速览正确判定"今日全部完成"。
  用 skipped>0 作为"当天存在无法完成任务"的信号，避免误伤刚拉起时 pending 很多的正常进度。
  该改动在 afProgressLineBody 通用函数里，对海洋/农场/领奖等所有类别统一生效。
基于 af_payload_v47550.b64（296 条全量）追加。
"""
import base64, gzip, json, sys

BASE = 'af_payload_v47550.b64'
OUT = 'af_payload_v47560.b64'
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

old1 = '''    NSInteger skipped = [[d objectForKey:[NSString stringWithFormat:@"afp_skip_%@_%@", cat, dayKey]] integerValue];
    NSInteger effectiveDone = done + skipped;
    NSString *head = nil;'''
new1 = '''    NSInteger skipped = [[d objectForKey:[NSString stringWithFormat:@"afp_skip_%@_%@", cat, dayKey]] integerValue];
    NSInteger effectiveDone = done + skipped;
    // v4.7.56 尾数收敛：当天已有无法完成而跳过的任务时，剩余待办若只剩 1~2 个，
    //   它们多半也是反复入队却完不成的幽灵任务，直接视为完成，避免进度卡在 9x%、
    //   速览区一直挂"待办"。用 skipped>0 作为"当天存在无法完成任务"的信号，
    //   避免误伤刚拉起、pending 很多的正常进度。
    if (skipped > 0 && total > effectiveDone && (total - effectiveDone) <= 2) {
        total = effectiveDone;
    }
    NSString *head = nil;'''
add('V4756-01-tail-converge', 'antforest/AntForestManager.m', old1, new1)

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
