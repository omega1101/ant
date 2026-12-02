#!/usr/bin/env python3.11
# -*- coding: utf-8 -*-
# v4.7.31: 从他人 iOS tweak v4.1.2 dylib 的完整 RPC 模板落地 2 个自给自足功能
#   makesnack  做面包/零食：enterKitchen(带 UID) + makeSnack(保守 count, 读饲料库存预留下限)
#   supportagri 助农抽奖：orchardLazyIndex 拿 activityId/periodId/stageId → claimSupportAgriReward + enterDraw + batchDraw
#   每项独立开关（框架 afext_enable_<id> 自动生成，默认开）
# 参数来源：/refs/v412/AntForestPort-v4.1.2-ci.dylib strings 提取的真实 iOS RPC 模板
import base64, gzip, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
PREV = os.path.join(HERE, 'af_payload_v47300.b64')
OUT  = os.path.join(HERE, 'af_payload_v47310.b64')
EXT  = 'antforest/AntForestExtModules.m'

prev = json.loads(gzip.decompress(base64.b64decode(open(PREV, encoding='utf-8').read().strip())))

rules = []
def add(name, old, new):
    rules.append([EXT, name, old, new])

IDS = ['makesnack', 'supportagri']

# ---------- 1. ModuleIds ----------
add('V4731-01-ids',
'''             @"kitchen", @"dodosocial", @"orchardplot", @"creditscore", @"oceanpuzzle", @"sportscoin"];''',
'''             @"kitchen", @"dodosocial", @"orchardplot", @"creditscore", @"oceanpuzzle", @"sportscoin",
             // v4.7.31：他人 v4.1.2 dylib 完整模板落地的自给自足功能（各自独立开关）
             @"makesnack", @"supportagri"];''')

# ---------- 2. Title ----------
add('V4731-02-title',
'''        @"sportscoin":   @"运动币签到",
    };''',
'''        @"sportscoin":   @"运动币签到",
        // v4.7.31
        @"makesnack":    @"庄园做面包",
        @"supportagri":  @"助农抽奖",
    };''')

# ---------- 3. Operation（检测端点）----------
add('V4731-03-operation',
'''        @"sportscoin":   @"com.alipay.sportshealth.biz.rpc.SportsHealthCoinTaskRpc.signInCoinTask",
    };''',
'''        @"sportscoin":   @"com.alipay.sportshealth.biz.rpc.SportsHealthCoinTaskRpc.signInCoinTask",
        // v4.7.31 检测端点（幂等 query；appName 见 AFExtAppName）
        @"makesnack":    @"com.alipay.antfarm.syncAnimalStatus",
        @"supportagri":  @"com.alipay.antorchard.orchardLazyIndex",
    };''')

# ---------- 4. URLKeys ----------
add('V4731-04-urlkeys',
'''        @"sportscoin":   @[@"sportshealth", @"运动币", @"signincoin", @"coin"],
    };''',
'''        @"sportscoin":   @[@"sportshealth", @"运动币", @"signincoin", @"coin"],
        // v4.7.31
        @"makesnack":    @[@"antfarm", @"kitchen", @"厨房", @"做面包", @"面包", @"小鸡"],
        @"supportagri":  @[@"orchard", @"antorchard", @"助农", @"抽奖", @"果园"],
    };''')

# ---------- 5. AppName ----------
add('V4731-05-appname',
'''        @"sportscoin":   @"sportshealth",
    };
    return m[mid] ?: @"";''',
'''        @"sportscoin":   @"sportshealth",
        // v4.7.31：庄园 antfarm；果园 antorchard
        @"makesnack":    @"antfarm",
        @"supportagri":  @"antorchard",
    };
    return m[mid] ?: @"";''')

# ---------- 6. RequestData（检测包，全部静态 JSON 字符串）----------
add('V4731-06-requestdata',
'''        @"sportscoin":   @"[{\\"operatorType\\":\\"signIn\\"}]",
    };''',
'''        @"sportscoin":   @"[{\\"operatorType\\":\\"signIn\\"}]",
        // v4.7.31（userId 检测包留空，动作链里用 UID 补）
        @"makesnack":    @"[{\\"operType\\":\\"FEEDSYNC\\",\\"queryFoodStockInfo\\":true,\\"recall\\":false,\\"requestType\\":\\"NORMAL\\",\\"sceneCode\\":\\"ANTFARM\\",\\"source\\":\\"H5\\",\\"userId\\":\\"\\",\\"version\\":\\"1.8.2302070202.46\\"}]",
        @"supportagri":  @"[{\\"appMode\\":\\"normal\\",\\"canAddHome\\":true,\\"currentPlantScene\\":\\"main\\",\\"diversionSource\\":\\"DEFAULT\\",\\"hasWaitExchange\\":false,\\"requestType\\":\\"NORMAL\\",\\"sceneCode\\":\\"ORCHARD\\",\\"source\\":\\"ch_appcenter__chsub_commonapp\\",\\"version\\":\\"20250812.01\\"}]",
    };''')

# ---------- 7. ActionBody（真实动作链）----------
add('V4731-07-actionbody',
'''    return @"";
}

// v4.7.2 修复要点''',
r'''    // ===== v4.7.31 · 他人 v4.1.2 dylib 完整模板落地的 2 项自给自足动作链 =====
    if ([mid isEqualToString:@"makesnack"]) {
        // 庄园做面包：从 syncAnimalStatus 回包读饲料库存，预留下限（保守反风控），库存充裕时做少量面包。
        // enterKitchen 带当前 UID；makeSnack 的 count 按可用饲料算，最多 3 个，预留 180g 保底喂鸡。
        // 参数模板取自 v4.1.2 dylib: com.alipay.antfarm.enterKitchen / makeSnack / syncAnimalStatus
        return @"push('com.alipay.antfarm.enterKitchen',[{requestType:'RPC',sceneCode:'ANTFARM',source:'antfarmzuofanrw',userId:UID,version:'unknown'}],function(k){"
               @"push('com.alipay.antfarm.syncAnimalStatus',[{operType:'FEEDSYNC',queryFoodStockInfo:true,recall:false,requestType:'NORMAL',sceneCode:'ANTFARM',source:'H5',userId:UID,version:'1.8.2302070202.46'}],function(r){"
               @"var stock=first(r,'foodStock',0),limit=first(r,'foodStockLimit',0);"
               @"if(limit===0)limit=first(r,'foodStockMax',0);"
               @"var s=Number(stock)||0,l=Number(limit)||0;"
               @"var avail=s>180?(s-180):(l>280&&s>l*0.6?(s-l*0.35):0);"
               @"var n=Math.floor(avail/60);if(n>3)n=3;"
               @"if(n>0)push('com.alipay.antfarm.makeSnack',[{count:n,requestType:'NORMAL',sceneCode:'ANTFARM',source:'H5',version:'1.8.2302070202.46'}],function(d){if(okr(d))CLAIM++;});"
               @"});});";
    }
    if ([mid isEqualToString:@"supportagri"]) {
        // 助农抽奖：orchardLazyIndex 拿 activityId/periodId/stageId → 领周期阶段奖 + 进抽奖 + 批量抽。
        // 参数模板取自 v4.1.2 dylib: orchardLazyIndex / claimSupportAgriReward / enterDrawActivityantorchard / batchDrawantorchard
        return @"var SC='ch_appcenter__chsub_commonapp',DR='antorchard',V='20250812.01';"
               @"push('com.alipay.antorchard.orchardLazyIndex',[{appMode:'normal',canAddHome:true,currentPlantScene:'main',diversionSource:'DEFAULT',hasWaitExchange:false,requestType:'NORMAL',sceneCode:'ORCHARD',source:SC,version:V}],function(r){"
               @"var pid=first(r,'periodId',''),sid=first(r,'stageId',''),aid=first(r,'activityId','');"
               @"if(pid&&sid)push('com.alipay.antorchard.claimSupportAgriReward',[{periodId:String(pid),requestType:'NORMAL',sceneCode:'ORCHARD',source:SC,stageId:String(sid),version:V}],function(d){if(okr(d))CLAIM++;});"
               @"if(!aid)aid=first(r,'drawActivityId','');"
               @"if(aid){"
               @"push('com.alipay.antiepdrawprod.enterDrawActivityantorchard',[{activityId:String(aid),requestType:'NORMAL',sceneCode:'ORCHARD_GOODS_DRAW',source:DR,version:V}],function(d){"
               @"var bal=first(d,'drawBalance',0),left=first(d,'remainTimes',0),times=Math.min(Number(left)||0,10);"
               @"if(times<1)times=Number(bal)||0;if(times>10)times=10;"
               @"if(times>0)push('com.alipay.antiepdrawprod.batchDrawantorchard',[{activityId:String(aid),requestType:'NORMAL',sceneCode:'ORCHARD_GOODS_DRAW',source:DR,times:times,version:V}],function(x){if(okr(x))CLAIM++;});"
               @"});}"
               @"});";
    }
    return @"";
}

// v4.7.2 修复要点''')

# ---------- 8. detailForModule ----------
add('V4731-08-detail',
'''        @"sportscoin":   @"运动币签到：每日签到领运动币（兑换需用户在商品页选定，未启用）",
    };''',
'''        @"sportscoin":   @"运动币签到：每日签到领运动币（兑换需用户在商品页选定，未启用）",
        // v4.7.31
        @"makesnack":    @"庄园做面包：读饲料库存、预留180g保底喂鸡，库存充裕时做少量面包/零食（消耗饲料，保守反风控）",
        @"supportagri":  @"助农抽奖：查果园助农索引，领周期阶段奖并用免费次数批量抽奖（消耗抽奖次数）",
    };''')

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

src = files[EXT]
for mid in IDS:
    assert f'@"{mid}"' in src, f'{mid} 未注入'
print(f'{len(IDS)} 新模块全部注入确认')

blob = json.dumps(allrules, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
open(OUT, 'wb').write(base64.b64encode(gzip.compress(blob)))
print(f'OK: {os.path.basename(OUT)} rules={len(allrules)} (prev={len(prev)} + {len(rules)})')
