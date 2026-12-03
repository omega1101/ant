# -*- coding: utf-8 -*-
"""v4.7.54 payload 生成器 — 修复捐蛋：中文成功回包判定 + 活动解析诊断 + 额度/冷却

日志铁证（用户已装 v4.7.52）：
  🔍 捐蛋诊断·入口 · 开关开 · 熔断否 · 今日10包(上限10) · 冷却已过 · 网关有
  → eggsdonate 今天 10 次发包额度已耗尽，runModule 的 dayCount>=10 门控静默 return，
    之后永远不再发包/无诊断/不可能成功。40/40 发包400/有效400 说明检测全 ok、动作链注入了却没捐成。

根因（对照 Sesame-GR 逆向参考 AntFarm.java 的 donation()）：
  我们的 donation 成功判定只认 memo==='SUCCESS' / resultCode==='SUCCESS' / success===true，
  逆向权威实现明确还认 memo==='成功'（中文）和 resultCode 数值。iOS 回包若是 memo:'成功'
  即被误判失败 → DK 不写、claim 不+1 → 每轮重试直到额度耗尽，看起来"一直没成功"。

修复：
  1) donation 成功判定放宽：+ memo==='成功' / resultCode==='100' / success==='true' 字符串 / 有 donation 数据体
  2) listActivityInfo 回包诊断：把活动数/首个活动关键字段 SAVE 进 memo，日志可读出到底卡在哪
  3) DK key v476->v477：清残留标记，今天干净重试一次
  4) eggsdonate 每日额度 10->30、冷却 120->30s：避免额度耗尽后今天彻底停摆（检测包无副作用）
  5) 入口诊断上限数字改真实值 30
基于 af_payload_v47530.b64（286 条全量）追加。
"""
import base64, gzip, json, sys

BASE = 'af_payload_v47530.b64'
OUT = 'af_payload_v47540.b64'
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

# ---------- 规则1：DK key bump v476->v477 ----------
add('V4754-01-eggs-dk-bump',
    'antforest/AntForestExtModules.m',
    '''        return @"var DK='__afeg_v476_eggs_'+new Date().toISOString().slice(0,10);"''',
    '''        return @"var DK='__afeg_v477_eggs_'+new Date().toISOString().slice(0,10);"''')

# ---------- 规则2：donation 成功判定放宽 + 活动解析诊断 ----------
old2 = '''               @"var lim=Number(first(a,'donationLimit',0)),tot=Number(first(a,'donationTotal',0));if(lim-tot<=0)continue;"
               @"var aid=first(a,'activityId','')||first(a,'id','');if(!aid)continue;"
               @"push('com.alipay.antfarm.donation',[{activityId:aid,donationAmount:1,requestType:'NORMAL',sceneCode:'ANTFARM',source:'H5',version:'1.8.2302070202.46'}],function(dr){"
               @"var ok=dr&&(dr.memo==='SUCCESS'||first(dr,'resultCode','')==='SUCCESS'||first(dr,'success',false)===true);"
               @"if(ok){CLAIM++;try{localStorage.setItem(DK,'1');}catch(e){}}"
               @"else SAVE({act:ACT,claim:CLAIM,memo:'捐蛋回包未确认成功',fin:1});});"
               @"picked++;"
               @"}catch(e){}}"
               @"if(!picked)SAVE({act:ACT,claim:0,memo:'无可捐蛋活动(列表空/已达标)',fin:1});"
               @"});";'''
new2 = '''               @"var lim=Number(first(a,'donationLimit',0)),tot=Number(first(a,'donationTotal',0));if(lim-tot<=0)continue;"
               @"var aid=first(a,'activityId','')||first(a,'id','');if(!aid)continue;"
               @"push('com.alipay.antfarm.donation',[{activityId:aid,donationAmount:1,requestType:'NORMAL',sceneCode:'ANTFARM',source:'H5',version:'1.8.2302070202.46'}],function(dr){"
               @"var dstr='';try{dstr=JSON.stringify(dr).slice(0,140);}catch(e){dstr=String(dr).slice(0,80);}"
               @"var rc=String(first(dr,'resultCode',''));var mem=String(first(dr,'memo',''));"
               @"var ok=dr&&(mem==='SUCCESS'||mem==='成功'||rc==='SUCCESS'||rc==='100'||first(dr,'success',false)===true||first(dr,'success',false)==='true'||first(dr,'donation',null)!==null);"
               @"if(ok){CLAIM++;try{localStorage.setItem(DK,'1');}catch(e){}}"
               @"else SAVE({act:ACT,claim:CLAIM,memo:'捐蛋回包未确认成功·'+dstr,fin:1});});"
               @"picked++;"
               @"}catch(e){}}"
               @"if(!picked)SAVE({act:ACT,claim:0,memo:'无可捐蛋活动(列表空/已达标)',fin:1});"
               @"});";'''
add('V4754-02-eggs-success-and-diag', 'antforest/AntForestExtModules.m', old2, new2)

# ---------- 规则3：listActivityInfo 回包诊断（活动数 + 首个活动摘要） ----------
old3 = '''               @"var acts=first(r,'activityInfos',null)||first(r,'activities',null)||first(r,'activityList',null)||[];"
               @"if(Object.prototype.toString.call(acts)!=='[object Array]')acts=[];var picked=0;"'''
new3 = '''               @"var acts=first(r,'activityInfos',null)||first(r,'activities',null)||first(r,'activityList',null)||[];"
               @"if(Object.prototype.toString.call(acts)!=='[object Array]')acts=[];var picked=0;"
               @"var asum='';try{asum='活动数'+(acts.length||0);if(acts.length&&acts[0]){var a0=acts[0];asum+='|首个:'+String(first(a0,'memo',''))+',类型:'+String(first(a0,'projectType',''))+',限:'+String(first(a0,'donationLimit',''))+'/'+String(first(a0,'donationTotal',''))+',id:'+String(first(a0,'activityId',''));}}catch(e){asum='摘要异常';}"
               @"SAVE({act:ACT,claim:CLAIM,memo:'捐蛋检测·'+asum});"'''
add('V4754-03-eggs-activity-diag', 'antforest/AntForestExtModules.m', old3, new3)

# ---------- 规则4：eggsdonate 每日额度 10->30 ----------
add('V4754-04-eggs-daycap',
    'antforest/AntForestExtModules.m',
    '    if ([self.dayCount[mid] integerValue] >= kAFExtMaxPerDay) return;',
    '''    // v4.7.54: 公益捐蛋每天实际最多1次(DK去重)，检测包无副作用；额度单独放宽到30，
    //   避免旧判定 bug 下 10 次在庄园页窗口外耗尽后今天彻底停摆。
    NSInteger afDayCap = [mid isEqualToString:@"eggsdonate"] ? 30 : kAFExtMaxPerDay;
    if ([self.dayCount[mid] integerValue] >= afDayCap) return;''')

# ---------- 规则5：eggsdonate 冷却 120->30s ----------
old5 = '''- (BOOL)cooldownPassedForModule:(NSString *)mid {
    NSTimeInterval last = [self.lastRun[mid] doubleValue];
    if (last <= 0) return YES;
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    return (now - last) >= kAFExtCooldown;
}'''
new5 = '''- (BOOL)cooldownPassedForModule:(NSString *)mid {
    NSTimeInterval last = [self.lastRun[mid] doubleValue];
    if (last <= 0) return YES;
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    // v4.7.54: 捐蛋冷却单独缩短到30秒，提高在庄园页窗口内命中可捐活动的机会。
    NSTimeInterval cd = [mid isEqualToString:@"eggsdonate"] ? 30.0 : kAFExtCooldown;
    return (now - last) >= cd;
}'''
add('V4754-05-eggs-cooldown', 'antforest/AntForestExtModules.m', old5, new5)

# ---------- 规则6：入口诊断上限数字 10->30 ----------
add('V4754-06-eggs-entry-cap-text',
    'antforest/AntForestExtModules.m',
    '(long)egDay, (long)kAFExtMaxPerDay, egCd ? @"已过" : @"未过",',
    '(long)egDay, (long)30, egCd ? @"已过" : @"未过",')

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
