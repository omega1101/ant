#!/usr/bin/env python3.11
# -*- coding: utf-8 -*-
# v4.7.27: 移植 Sesame-GR 的 6 个纯RPC功能到 iOS 扩展模块框架
#   蚂蚁保障 antinsurance / 商家服务 merchant / 绿色经营 greenfinance
#   小镇 town / 青春特权 youth / 古树保护 ancienttree(武汉420100)
#   游戏中心走第三方HTTP+authCode签名，iOS不可落地，跳过。
# 风控：MaxPerDay 6->10, Cooldown 180->120（用户要求提高频次）
import base64, gzip, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
PREV = os.path.join(HERE, 'af_payload_v47260.b64')
OUT  = os.path.join(HERE, 'af_payload_v47270.b64')
EXT  = 'antforest/AntForestExtModules.m'

prev = json.loads(gzip.decompress(base64.b64decode(open(PREV, encoding='utf-8').read().strip())))

rules = []
def add(name, old, new):
    rules.append([EXT, name, old, new])

# ---------- 1. 提高频次 ----------
add('V4727-00-freq-up',
'''static NSInteger const kAFExtMaxPerDay      = 6;    // 每模块每天最多执行次数''',
'''static NSInteger const kAFExtMaxPerDay      = 10;   // v4.7.27：每模块每天最多执行次数（6→10，用户要求提高频次）''')
add('V4727-00b-cd-up',
'''static NSTimeInterval const kAFExtCooldown  = 180.0; // 同模块最小触发间隔（秒）''',
'''static NSTimeInterval const kAFExtCooldown  = 120.0; // v4.7.27：同模块最小触发间隔（180→120秒，用户要求提高频次）''')

# ---------- 2. ModuleIds ----------
add('V4727-01-ids',
'''             // v4.7.7 新增：芝麻会员（炼金术+积分宝箱），取自 v3.3.28 AFXExtJSSesame
             @"sesame"];''',
'''             // v4.7.7 新增：芝麻会员（炼金术+积分宝箱），取自 v3.3.28 AFXExtJSSesame
             @"sesame",
             // v4.7.27 新增：移植 Sesame-GR 的 6 个纯RPC功能（游戏中心走第三方HTTP+authCode，iOS不可落地已跳过）
             @"antinsurance", @"merchant", @"greenfinance", @"town", @"youth", @"ancienttree"];''')

# ---------- 3. Title ----------
add('V4727-02-title',
'''        @"sesame":       @"芝麻会员",
    };''',
'''        @"sesame":       @"芝麻会员",
        // v4.7.27
        @"antinsurance": @"蚂蚁保障",
        @"merchant":     @"商家服务",
        @"greenfinance": @"绿色经营",
        @"town":         @"小镇",
        @"youth":        @"青春特权",
        @"ancienttree":  @"古树保护",
    };''')

# ---------- 4. Operation（检测端点）----------
add('V4727-03-operation',
'''        @"sesame":       @"com.antgroup.zmxy.zmmemberop.biz.rpc.AlchemyRpcManager.queryHome",
    };''',
'''        @"sesame":       @"com.antgroup.zmxy.zmmemberop.biz.rpc.AlchemyRpcManager.queryHome",
        // v4.7.27
        @"antinsurance": @"com.alipay.insgiftbff.insgiftMain.queryMultiSceneWaitToGainList",
        @"merchant":     @"alipay.mrchservbase.mrchbusiness.sign.transcode.check",
        @"greenfinance": @"com.alipay.mcaplatformunit.common.mobile.newservice.GreenFinancePageQueryService.indexV2",
        @"town":         @"com.alipay.omegakoi.town.v2.user.getFengdieData",
        @"youth":        @"alipay.antforest.forest.h5.queryTaskList",
        @"ancienttree":  @"alipay.greenmatrix.rpc.h5.ancienttree.homePage",
    };''')

# ---------- 5. URLKeys ----------
add('V4727-04-urlkeys',
'''        @"sesame":       @[@"zmmember", @"zmxy", @"芝麻", @"alchemy", @"point"],
    };''',
'''        @"sesame":       @[@"zmmember", @"zmxy", @"芝麻", @"alchemy", @"point"],
        // v4.7.27
        @"antinsurance": @[@"insgift", @"insmarketing", @"insbff", @"蚂蚁保障", @"安心豆", @"保障"],
        @"merchant":     @[@"mrchservbase", @"merchant", @"商家服务", @"mrchbusiness"],
        @"greenfinance": @[@"greenfinance", @"mcaplatformunit", @"绿色经营", @"greenFinance"],
        @"town":         @[@"omegakoi", @"town", @"小镇", @"koiTown"],
        @"youth":        @[@"youth", @"青春", @"student", @"college", @"membertangram"],
        @"ancienttree":  @[@"greenmatrix", @"ancienttree", @"古树", @"ancientTree"],
    };''')

# ---------- 6. AppName ----------
add('V4727-05-appname',
'''        @"sesame":       @"zmmemberop",
    };
    return m[mid] ?: @"";''',
'''        @"sesame":       @"zmmemberop",
        // v4.7.27：多数BFF/网关类用 appName 留空（由 operationType 决定业务），森林类用 antforest
        @"antinsurance": @"",
        @"merchant":     @"",
        @"greenfinance": @"",
        @"town":         @"",
        @"youth":        @"antforest",
        @"ancienttree":  @"",
    };
    return m[mid] ?: @"";''')

# ---------- 7. RequestData（检测包）----------
add('V4727-06-requestdata',
'''        // v4.7.7 芝麻会员 queryHome: [{}]（v3.3.28 AFXExtJSSesame）
        @"sesame":       @"{}",
    };''',
'''        // v4.7.7 芝麻会员 queryHome: [{}]（v3.3.28 AFXExtJSSesame）
        @"sesame":       @"{}",
        // v4.7.27
        @"antinsurance": @"[{\\"entrance\\":\\"jkj_zhima_dairy66\\",\\"eventToWaitParamDTO\\":{\\"giftProdCode\\":\\"GIFT_UNIVERSAL_COVERAGE\\",\\"rightNoList\\":[\\"UNIVERSAL_ACCIDENT\\",\\"UNIVERSAL_HOSPITAL\\"]},\\"signInParamDTO\\":{\\"giftProdCode\\":\\"GIFT_UNIVERSAL_COVERAGE\\",\\"rightNoList\\":[\\"UNIVERSAL_ACCIDENT\\"]}}]",
        @"merchant":     @"[{}]",
        @"greenfinance": @"[{\\"clientVersion\\":\\"VERSION2\\",\\"custType\\":\\"MERCHANT\\"}]",
        @"town":         @"[{\\"outBizNo\\":\\"AFEXT\\"}]",
        @"youth":        @"[{\\"extend\\":{\\"firstTaskType\\":\\"DNHZ_SL_college\\"},\\"fromAct\\":\\"home_task_list\\",\\"source\\":\\"DNHZ_SL_college\\",\\"version\\":\\"1.0\\"}]",
        @"ancienttree":  @"[{\\"cityCode\\":\\"330100\\",\\"selectCityCode\\":\\"420100\\",\\"source\\":\\"antforesthome\\"}]",
    };''')

# ---------- 8. ActionBody（完整动作链）----------
add('V4727-07-actionbody',
'''    return @"";
}

// v4.7.2 修复要点''',
'''    // ===== v4.7.27 移植 Sesame-GR 的 6 个完整动作链 =====
    if ([mid isEqualToString:@"antinsurance"]) {
        // 蚂蚁保障：查待领保障金→领、天天福利抽奖、安心豆签到+兑换
        return @"push('com.alipay.insgiftbff.insgiftMain.queryMultiSceneWaitToGainList',[{entrance:'jkj_zhima_dairy66',eventToWaitParamDTO:{giftProdCode:'GIFT_UNIVERSAL_COVERAGE',rightNoList:['UNIVERSAL_ACCIDENT','UNIVERSAL_HOSPITAL','UNIVERSAL_OUTPATIENT','UNIVERSAL_SERIOUSNESS','UNIVERSAL_WEALTH','UNIVERSAL_TRANS','UNIVERSAL_FRAUD_LIABILITY']},signInParamDTO:{giftProdCode:'GIFT_UNIVERSAL_COVERAGE',rightNoList:['UNIVERSAL_ACCIDENT']}}],function(r){"
               @"var sends=walk(r,'sendType',[],0);for(var i=0;i<sends.length;i++){if(Number(sends[i])===1){push('com.alipay.insgiftbff.insgiftMain.gainMyAndFamilySumInsured',[{entrance:'jkj_zhima_dairy66',sendType:1}]);CLAIM++;break;}}"
               @"});"
               @"push('com.alipay.insmarketingbff.lottery.queryAvailableNum',[{planId:'INSP10723155',scene:'INSIOP_BUILD_SCENE_1000100100192_@alipay/insiop-lottery-image-draw'}],function(r){"
               @"var num=first(r,'num',0);if(Number(num)>=3){push('com.alipay.insmarketingbff.lottery.draw',[{extParams:{componentType:'insiop-lottery-draw-image'},planId:'INSP10723155',scene:'INSIOP_BUILD_SCENE_1000100100192_@alipay/insiop-lottery-image-draw'}]);CLAIM++;}"
               @"});"
               @"push('com.alipay.insmarketingbff.bean.querySignInProcess',[{appletId:'AP16242232',scene:'INS_BLUE_BEAN_SIGN'}],function(r){"
               @"if(first(r,'canPush',false)===true){push('com.alipay.insmarketingbff.bean.signInTrigger',[{appletId:'AP16242232',scene:'INS_BLUE_BEAN_SIGN'}]);CLAIM++;}"
               @"});"
               @"push('com.alipay.insmarketingbff.point.queryUserAccountInfo',[{channel:'HiChat',pointProdCode:'INS_BLUE_BEAN',pointUnitType:'COUNT'}]);";
    }
    if ([mid isEqualToString:@"merchant"]) {
        // 商家服务：签到→任务列表→完成/领奖→积分球→开门打卡
        return @"push('alipay.mrchservbase.mrchbusiness.sign.transcode.check',[{}],function(){"
               @"push('alipay.mrchservbase.zcj.view.invoke',[{compId:'ZCJ_SIGN_IN_QUERY'}],function(r){"
               @"if(okr(r)){push('alipay.mrchservbase.zcj.view.invoke',[{compId:'ZCJ_SIGN_IN_EXECUTE'}]);CLAIM++;}"
               @"});"
               @"push('alipay.mrchservbase.zcj.taskList.query.v2',[{}],function(r){"
               @"var codes=strs(r,'taskItemCode',8);for(var i=0;i<codes.length;i++)(function(c){"
               @"push('alipay.mrchservbase.task.query.by.actioncode',[{actionCode:c}],function(r2){"
               @"var b=first(r2,'bizId','');if(b)push('com.alipay.adtask.biz.mobilegw.service.task.finish',[{bizId:b}],function(d){if(okr(d))CLAIM++;});"
               @"});})(codes[i]);});"
               @"push('alipay.mrchservbase.mrchpoint.ball.query.v1',[{}],function(r){"
               @"var ids=strs(r,'ballId',8);for(var i=0;i<ids.length;i++)(function(id){"
               @"push('alipay.mrchservbase.mrchpoint.ball.receive',[{ballIds:[id],channel:'MRCH_SELF',outBizNo:'AFEXT_'+Date.now()+'_'+i}],function(d){if(okr(d))CLAIM++;});})(ids[i]);});"
               @"push('alipay.merchant.kmdk.query.activity',[{scene:'activityCenter'}],function(r){"
               @"var ans=strs(r,'activityNo',3);for(var i=0;i<ans.length;i++)(function(a){"
               @"push('alipay.merchant.kmdk.signIn',[{activityNo:a}],function(d){if(okr(d))CLAIM++;});})(ans[i]);});"
               @"});";
    }
    if ([mid isEqualToString:@"greenfinance"]) {
        // 绿色经营：首页→批量收金币→签到→打卡→到期金币→排行榜偷币
        return @"push('com.alipay.mcaplatformunit.common.mobile.newservice.GreenFinancePageQueryService.indexV2',[{clientVersion:'VERSION2',custType:'MERCHANT'}],function(r){"
               @"var bsns=walk(r,'bsnId',[],0).concat(walk(r,'bsnIds',[],0));if(bsns.length)push('com.alipay.mcaplatformunit.common.mobile.service.GreenFinancePointCollectService.batchSelfCollect',[{bsnIds:bsns.slice(0,20),clientVersion:'VERSION2',custType:'MERCHANT',uid:UID}],function(d){if(okr(d))CLAIM++;});"
               @"});"
               @"push('com.alipay.loanpromoweb.promo.signin.query',[{cycleCount:7,cycleType:'d',extInfo:{},needContinuous:1,sceneId:'loanpromo'}],function(r){"
               @"var sg=null;(function w(o,d){if(!o||typeof o!=='object'||d>6)return;for(var k in o){if(k==='signed'||k==='todaySigned'){sg=o[k];return;}if(typeof o[k]==='object')w(o[k],d+1);}})(r,0);"
               @"if(sg===false||sg===0||sg==='false'){push('com.alipay.loanpromoweb.promo.signin.trigger',[{}]);CLAIM++;}"
               @"});"
               @"push('com.alipay.mcaplatformunit.common.mobile.newservice.GreenFinanceTickService.queryUserTickItem',[{custType:'MERCHANT',firstBehaviorType:'ALL',uid:UID}],function(r){"
               @"var codes=strs(r,'behaviorCode',5);for(var i=0;i<codes.length;i++)(function(c){"
               @"push('com.alipay.mcaplatformunit.common.mobile.newservice.GreenFinanceTickService.submitTick',[{custType:'MERCHANT',firstBehaviorType:'ALL',uid:UID,behaviorCode:c}],function(d){if(okr(d))CLAIM++;});})(codes[i]);});"
               @"push('com.alipay.mcaplatformunit.common.mobile.newservice.GreenFinancePageQueryService.queryExpireMcaPoint',[{custType:'MERCHANT',profitType:'MYBK_LOAN_DISCOUNT',uid:UID,expireDate:Date.now()+86400000}]);";
    }
    if ([mid isEqualToString:@"town"]) {
        // 小镇：签到→任务领奖→场景任务→收房屋产出→收气球
        return @"push('com.alipay.omegakoi.town.v2.signIn.getSignInStatus',[{outBizNo:'AFEXT'}],function(r){"
               @"var st=first(r,'signed',null);if(st===false||st===0||st==='false'){push('com.alipay.omegakoi.town.v2.signIn.signIn',[{outBizNo:'AFEXT_'+Date.now()}],function(d){if(okr(d))CLAIM++;});}"
               @"});"
               @"push('com.alipay.omegakoi.town.v2.task.getUserTasks',[{outBizNo:'AFEXT'}],function(r){"
               @"var ids=strs(r,'taskId',8);for(var i=0;i<ids.length;i++)(function(id){"
               @"push('com.alipay.omegakoi.town.v2.task.triggerTaskReward',[{outBizNo:'AFEXT_'+Date.now()+'_'+i,taskId:id}],function(d){if(okr(d))CLAIM++;});})(ids[i]);});"
               @"push('com.alipay.omegakoi.town.v2.scenario.getUserQuests',[{disableQuests:true,outBizNo:'AFEXT',scenarioId:'shopNewestTips'}],function(r){"
               @"var qs=walk(r,'questId',[],0),ss=walk(r,'scenarioId',[],0);for(var i=0;i<qs.length&&i<3;i++)(function(q,s){"
               @"push('com.alipay.omegakoi.town.v2.scenario.completeQuest',[{optionIndex:0,outBizNo:'AFEXT_'+i,questId:q,scenarioId:s||'shopNewestTips',showType:'mayor'}]);CLAIM++;})(qs[i],ss[i]);});"
               @"push('com.alipay.omegakoi.town.v2.house.product',[{outBizNo:'AFEXT',shouldScoreReward:true}],function(r){"
               @"var hs=walk(r,'houseId',[],0);for(var i=0;i<hs.length&&i<5;i++)(function(h){"
               @"push('com.alipay.omegakoi.town.v2.house.collect',[{houseId:h,id:Date.now(),outBizNo:'AFEXT_'+i}],function(d){if(okr(d))CLAIM++;});})(hs[i]);});"
               @"push('com.alipay.omegakoi.town.v2.balloon.getBalloonsReadyToCollect',[{outBizNo:'AFEXT'}]);";
    }
    if ([mid isEqualToString:@"youth"]) {
        // 青春特权：3类道具任务(双击卡/保护罩/加速器)查状态→领取 + 学生签到红包
        return @"var TS=[['DNHZ_SL_college','DAXUESHENG_SJK','DNHZ_SL_college'],['DXS_BHZ','NENGLIANGZHAO_20230807','202212TJBRW'],['DXS_JSQ','JIASUQI_20230808','202212TJBRW']];"
               @"for(var i=0;i<TS.length;i++)(function(t){"
               @"push('alipay.antforest.forest.h5.queryTaskList',[{extend:{firstTaskType:t[0]},fromAct:'home_task_list',source:t[2],version:'1.0'}],function(r){"
               @"var sts=walk(r,'taskStatus',[],0);for(var j=0;j<sts.length;j++){if(sts[j]==='FINISHED'||sts[j]==='RECEIVED'){"
               @"push('com.alipay.antiep.receiveTaskAward',[{ignoreLimit:false,requestType:'H5',sceneCode:'ANTFOREST_VITALITY_TASK',taskType:t[1],source:'ANTFOREST'}],function(d){if(okr(d))CLAIM++;});break;}}"
               @"});})(TS[i]);"
               @"push('alipay.membertangram.biz.rpc.student.queryCheckInModel',[{chInfo:'ch_appcollect__chsub_my-recentlyUsed',skipTaskModule:false}],function(r){"
               @"push('alipay.membertangram.biz.rpc.student.checkIn',[{source:'chInfo_ch_appcenter__chsub_9patch'}],function(d){if(okr(d))CLAIM++;});"
               @"});";
    }
    if ([mid isEqualToString:@"ancienttree"]) {
        // 古树保护（武汉420100）：首页→区县详情→项目详情→认养保护
        return @"push('alipay.greenmatrix.rpc.h5.ancienttree.homePage',[{cityCode:'330100',selectCityCode:'420100',source:'antforesthome'}],function(r){"
               @"var dcs=strs(r,'districtCode',10);for(var i=0;i<dcs.length&&i<6;i++)(function(dc){"
               @"push('alipay.greenmatrix.rpc.h5.ancienttree.districtDetail',[{districtCode:dc,source:'antforesthome'}],function(r2){"
               @"var pids=strs(r2,'projectId',5);for(var j=0;j<pids.length&&j<3;j++)(function(pid){"
               @"push('alipay.greenmatrix.rpc.h5.ancienttree.projectDetail',[{ancientTreeProjectId:pid,channel:'ONLINE',cityCode:'420100',source:'ancientreethome'}],function(r3){"
               @"var acts=strs(r3,'activityId',3);for(var k=0;k<acts.length;k++)(function(aid){"
               @"push('alipay.greenmatrix.rpc.h5.ancienttree.protect',[{ancientTreeActivityId:aid,ancientTreeProjectId:pid,cityCode:'420100',source:'ancientreethome'}],function(d){if(okr(d))CLAIM++;});})(acts[k]);"
               @"});})(pids[j]);"
               @"});})(dcs[i]);"
               @"});";
    }
    return @"";
}

// v4.7.2 修复要点''')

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
for mid in ['antinsurance','merchant','greenfinance','town','youth','ancienttree']:
    assert f'@"{mid}"' in src, f'{mid} 未注入'
assert 'kAFExtMaxPerDay      = 10' in src
assert 'kAFExtCooldown  = 120.0' in src
print('6 新模块 + 频次提升 落地确认')

# 写出 gzip+base64
blob = json.dumps(allrules, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
open(OUT, 'wb').write(base64.b64encode(gzip.compress(blob)))
print(f'OK: {os.path.basename(OUT)} rules={len(allrules)} (prev={len(prev)} + {len(rules)})')
