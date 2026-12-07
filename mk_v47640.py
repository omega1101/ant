import base64, gzip, json

BASE = 'af_payload_v47630.b64'
OUT = 'af_payload_v47640.b64'
EF = 'antforest/AntForestExtModules.m'

rules = json.loads(gzip.decompress(base64.b64decode(open(BASE, encoding='utf-8').read().strip())).decode())
mem = {}
def read(f):
    if f not in mem:
        mem[f] = open(f, encoding='utf-8').read()
    return mem[f]
# 先把历史 payload 全部重放到内存
for f, name, old, new in rules:
    t = read(f)
    if new in t: continue
    if t.count(old) == 1:
        mem[f] = t.replace(old, new, 1)

def add(name, f, old, new):
    t = read(f)
    assert new not in t, name + ': new 已存在，跳过'
    n = t.count(old)
    assert n == 1, name + ': anchor 命中 %d 次(应为1)' % n
    rules.append([f, name, old, new])
    mem[f] = t.replace(old, new, 1)
    print('OK', name)

# ---- R1: 收紧捐蛋成功判定，去掉过宽的 donation!==null ----
o1 = '''               @"var ok=dr&&(mem==='SUCCESS'||mem==='成功'||rc==='SUCCESS'||rc==='100'||first(dr,'success',false)===true||first(dr,'success',false)==='true'||first(dr,'donation',null)!==null);"'''
n1 = '''               // v4.7.64: 去掉 first(dr,'donation',null)!==null —— 失败回包常带 donation 状态对象，
               //   旧判定会把"已捐过/失败"误判为成功并写 DK，此后每天早退显示"今日已捐过"却没真捐。
               //   只认明确成功码(memo/resultCode/success)，与 v4.7.4 严格判定一致。
               @"var ok=dr&&(mem==='SUCCESS'||mem==='成功'||rc==='SUCCESS'||rc==='100'||first(dr,'success',false)===true||first(dr,'success',false)==='true');"'''
add('V4764-01-eggs-tighten-success', EF, o1, n1)

# ---- R2: DK 去重标记改用北京时间日期，并升 key 让旧的错误标记失效 ----
o2 = '''        return @"var DK='__afeg_v477_eggs_'+new Date().toISOString().slice(0,10);"'''
n2 = '''        // v4.7.64: ①原 toISOString() 是 UTC，北京时间 00:00~08:00 仍是前一天，
        //   导致"跨天恢复"要等到早八点；改用 UTC+8 的北京时间日期。
        //   ②key v477->v478，升级后旧的(可能被误判写入的)"今日已捐"标记自动失效，当天可真正重试。
        return @"var DK='__afeg_v478_eggs_'+new Date(Date.now()+8*3600*1000).toISOString().slice(0,10);"'''
add('V4764-02-eggs-dk-beijing-date', EF, o2, n2)

# ---- R3: 成功时把回包判定依据写进 memo，让结果日志可自证 ----
o3 = '''               @"if(ok){CLAIM++;try{localStorage.setItem(DK,'1');}catch(e){}}"
               @"else SAVE({act:ACT,claim:CLAIM,memo:'捐蛋回包未确认成功·'+dstr,fin:1});});"'''
n3 = '''               @"if(ok){CLAIM++;try{localStorage.setItem(DK,'1');}catch(e){}SAVE({act:ACT,claim:CLAIM,memo:'捐蛋成功·'+dstr,fin:1});}"
               @"else SAVE({act:ACT,claim:CLAIM,memo:'捐蛋回包未确认成功·'+dstr,fin:1});});"'''
add('V4764-03-eggs-success-memo-basis', EF, o3, n3)

# ---- R4: "今日已捐过"日志附带本轮发包数与判定依据（区分真去重 vs 假成功残留）----
o4 = '''                    afLine = [NSString stringWithFormat:@"⏭ %@·今日已捐过（每天1次，跨天恢复）", afCharName];'''
n4 = '''                    afLine = [NSString stringWithFormat:@"⏭ %@·今日已捐过（本地去重标记·本轮发包%ld·跨天恢复；%@）", afCharName, (long)act, detail];'''
add('V4764-04-charity-done-log-basis', EF, o4, n4)

open(OUT, 'w', encoding='utf-8').write(base64.b64encode(gzip.compress(json.dumps(rules, ensure_ascii=False).encode())).decode())
print('TOTAL RULES:', len(rules))
