#!/usr/bin/env python3.11
# -*- coding: utf-8 -*-
# v4.7.29: 从 4 个参考仓库移植 A 级 13 项可落地功能到 iOS 扩展模块框架
#   新村摆摊/动物碎片/1V1挑战/金球/保护罩/好友礼盒/活力兑换/小鸡厨房/
#   物种帮抽/果园剧情砸蛋/攒芝麻分/海洋拼图/运动币签到
#   每项独立开关（框架 afext_enable_<id> 自动生成，默认开）
# 草案见 /workspace/feasibility/GitHub四仓库未移植功能盘点-2026-12-02.md
import base64, gzip, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
PREV = os.path.join(HERE, 'af_payload_v47280.b64')
OUT  = os.path.join(HERE, 'af_payload_v47290.b64')
EXT  = 'antforest/AntForestExtModules.m'

prev = json.loads(gzip.decompress(base64.b64decode(open(PREV, encoding='utf-8').read().strip())))

rules = []
def add(name, old, new):
    rules.append([EXT, name, old, new])

IDS = ['antstallshop','animalpiece','pvp','goldenball','shield','giftbox','vitality',
       'kitchen','dodosocial','orchardplot','creditscore','oceanpuzzle','sportscoin']

# ---------- 1. ModuleIds ----------
add('V4729-01-ids',
'''             @"antinsurance", @"merchant", @"greenfinance", @"town", @"youth", @"ancienttree"];''',
'''             @"antinsurance", @"merchant", @"greenfinance", @"town", @"youth", @"ancienttree",
             // v4.7.29 新增：4仓库盘点的 A 级可落地功能（纯RPC动作链，各自独立开关）
             @"antstallshop", @"animalpiece", @"pvp", @"goldenball", @"shield", @"giftbox", @"vitality",
             @"kitchen", @"dodosocial", @"orchardplot", @"creditscore", @"oceanpuzzle", @"sportscoin"];''')

# ---------- 2. Title ----------
add('V4729-02-title',
'''        @"ancienttree":  @"古树保护",
    };''',
'''        @"ancienttree":  @"古树保护",
        // v4.7.29
        @"antstallshop": @"新村摆摊",
        @"animalpiece":  @"动物碎片",
        @"pvp":          @"1V1挑战",
        @"goldenball":   @"金球收取",
        @"shield":       @"保护罩续用",
        @"giftbox":      @"好友礼盒",
        @"vitality":     @"活力兑换",
        @"kitchen":      @"小鸡厨房",
        @"dodosocial":   @"物种帮抽",
        @"orchardplot":  @"果园剧情砸蛋",
        @"creditscore":  @"攒芝麻分",
        @"oceanpuzzle":  @"海洋拼图",
        @"sportscoin":   @"运动币签到",
    };''')

# ---------- 3. Operation（检测端点）----------
add('V4729-03-operation',
'''        @"ancienttree":  @"alipay.greenmatrix.rpc.h5.ancienttree.homePage",
    };''',
'''        @"ancienttree":  @"alipay.greenmatrix.rpc.h5.ancienttree.homePage",
        // v4.7.29 检测端点（幂等 query；appName 见 AFExtAppName）
        @"antstallshop": @"com.alipay.antstall.self.home",
        @"animalpiece":  @"alipay.antforest.forest.h5.queryAnimalAndPiece",
        @"pvp":          @"alipay.antforest.forest.h5.queryPvpHomeInfo",
        @"goldenball":   @"alipay.antforest.forest.h5.queryHomePage",
        @"shield":       @"alipay.antforest.forest.h5.queryMiscInfo",
        @"giftbox":      @"alipay.antmember.forest.h5.queryEnergyRanking",
        @"vitality":     @"com.alipay.antiep.itemList",
        @"kitchen":      @"com.alipay.antfarm.enterKitchen",
        @"dodosocial":   @"alipay.antdodo.rpc.h5.queryFriend",
        @"orchardplot":  @"com.alipay.antorchard.querySubplotsActivity",
        @"creditscore":  @"com.antgroup.zmxy.zmcustprod.biz.rpc.home.creditaccumulate.api.CreditAccumulateRpcManager.queryCreditFeedback",
        @"oceanpuzzle":  @"alipay.antocean.ocean.h5.queryOceanPropList",
        @"sportscoin":   @"com.alipay.sportshealth.biz.rpc.SportsHealthCoinTaskRpc.signInCoinTask",
    };''')

# ---------- 4. URLKeys ----------
add('V4729-04-urlkeys',
'''        @"ancienttree":  @[@"greenmatrix", @"ancienttree", @"古树", @"ancientTree"],
    };''',
'''        @"ancienttree":  @[@"greenmatrix", @"ancienttree", @"古树", @"ancientTree"],
        // v4.7.29
        @"antstallshop": @[@"antstall", @"newvillage", @"village", @"摆摊", @"摊位"],
        @"animalpiece":  @[@"animal", @"animalpiece", @"动物", @"碎片", @"forest.h5"],
        @"pvp":          @[@"pvp", @"challenge", @"挑战", @"1v1", @"forest.h5"],
        @"goldenball":   @[@"home.html", @"金球", @"forest.h5", @"wateringbubble"],
        @"shield":       @[@"usingprop", @"prop", @"保护罩", @"forest.h5"],
        @"giftbox":      @[@"giftbox", @"礼盒", @"forest.h5", @"friendhome"],
        @"vitality":     @[@"antiep", @"vitality", @"活力", @"兑换"],
        @"kitchen":      @[@"kitchen", @"厨房", @"antfarm", @"做饭"],
        @"dodosocial":   @[@"antdodo", @"dodo", @"物种", @"exchange"],
        @"orchardplot":  @[@"orchard", @"金蛋", @"剧情", @"antorchard"],
        @"creditscore":  @[@"creditaccumulate", @"zmcustprod", @"zmxy", @"芝麻分"],
        @"oceanpuzzle":  @[@"antocean", @"拼图", @"ocean", @"replica"],
        @"sportscoin":   @[@"sportshealth", @"运动币", @"signincoin", @"coin"],
    };''')

# ---------- 5. AppName ----------
add('V4729-05-appname',
'''        @"ancienttree":  @"",
    };
    return m[mid] ?: @"";''',
'''        @"ancienttree":  @"",
        // v4.7.29：森林类 antforest / antmember；果园 antorchard；蚂蚁庄园 antfarm；物种 antdodo；海洋 antocean；芝麻 zmmemberop；网关类留空
        @"antstallshop": @"",
        @"animalpiece":  @"antforest",
        @"pvp":          @"antforest",
        @"goldenball":   @"antforest",
        @"shield":       @"antforest",
        @"giftbox":      @"antforest",
        @"vitality":     @"antforest",
        @"kitchen":      @"antfarm",
        @"dodosocial":   @"antdodo",
        @"orchardplot":  @"antorchard",
        @"creditscore":  @"zmmemberop",
        @"oceanpuzzle":  @"antocean",
        @"sportscoin":   @"sportshealth",
    };
    return m[mid] ?: @"";''')

# ---------- 6. RequestData（检测包，全部静态 JSON 字符串）----------
add('V4729-06-requestdata',
'''        @"ancienttree":  @"[{\\"cityCode\\":\\"330100\\",\\"selectCityCode\\":\\"330100\\",\\"source\\":\\"antforesthome\\"}]",
    };''',
'''        @"ancienttree":  @"[{\\"cityCode\\":\\"330100\\",\\"selectCityCode\\":\\"330100\\",\\"source\\":\\"antforesthome\\"}]",
        // v4.7.29
        @"antstallshop": @"[{\\"arouseAppParams\\":{},\\"source\\":\\"ch_appcenter__chsub_9patch\\",\\"systemType\\":\\"android\\",\\"version\\":\\"0.1.2409191354.26\\"}]",
        @"animalpiece":  @"[{\\"source\\":\\"ant_forest\\",\\"timezoneId\\":\\"Asia/Shanghai\\",\\"withDetail\\":\\"N\\",\\"withGift\\":true}]",
        @"pvp":          @"[{\\"queryWaitToReceive\\":true,\\"source\\":\\"chInfo_ch_appcenter__chsub_9patch\\"}]",
        @"goldenball":   @"[{\\"activityParam\\":{},\\"configVersionMap\\":{\\"wateringBubbleConfig\\":\\"0\\"},\\"skipWhackMole\\":false,\\"source\\":\\"chInfo_ch_appcenter__chsub_9patch\\",\\"version\\":\\"20230501\\"}]",
        @"shield":       @"[{\\"queryBizType\\":\\"usingProp\\",\\"source\\":\\"SELF_HOME\\",\\"version\\":\\"20240201\\"}]",
        @"giftbox":      @"[{\\"rankType\\":\\"energyRank\\",\\"periodType\\":\\"total\\",\\"version\\":\\"20231208\\",\\"startIndex\\":0,\\"pageSize\\":100,\\"contactsStatus\\":\\"N\\",\\"source\\":\\"chInfo_ch_appcenter__chsub_9patch\\"}]",
        @"vitality":     @"[{\\"extendInfo\\":\\"{}\\",\\"labelType\\":\\"SC_ASSETS\\",\\"pageSize\\":20,\\"requestType\\":\\"rpc\\",\\"sceneCode\\":\\"ANTFOREST_VITALITY\\",\\"source\\":\\"afEntry\\",\\"startIndex\\":0}]",
        @"kitchen":      @"[{\\"requestType\\":\\"RPC\\",\\"sceneCode\\":\\"ANTFARM\\",\\"source\\":\\"antfarmzuofanrw\\",\\"userId\\":\\"\\",\\"version\\":\\"unknown\\"}]",
        @"dodosocial":   @"[{\\"sceneCode\\":\\"EXCHANGE\\"}]",
        @"orchardplot":  @"[{\\"activityType\\":[\\"WISH\\",\\"BATTLE\\",\\"BATTLE_V2\\",\\"HELP_FARMER\\",\\"DEFOLIATION\\",\\"CAMP_TAKEOVER\\"],\\"appMode\\":\\"normal\\",\\"inHomePage\\":false,\\"requestType\\":\\"NORMAL\\",\\"sceneCode\\":\\"ORCHARD\\",\\"source\\":\\"ch_appcollect__chsub_my-recentlyUsed\\",\\"version\\":\\"20250812.01\\"}]",
        @"creditscore":  @"[{\\"queryPotential\\":false,\\"size\\":20,\\"status\\":\\"UNCLAIMED\\"}]",
        @"oceanpuzzle":  @"[{\\"skipPropId\\":false,\\"source\\":\\"ANT_FOREST\\",\\"version\\":\\"20241203\\"}]",
        @"sportscoin":   @"[{\\"operatorType\\":\\"signIn\\"}]",
    };''')

# ---------- 7. ActionBody（真实动作链）----------
add('V4729-07-actionbody',
'''    return @"";
}

// v4.7.2 修复要点''',
r'''    // ===== v4.7.29 · 4仓库盘点 A 级 13 项完整动作链 =====
    if ([mid isEqualToString:@"antstallshop"]) {
        // 新村摆摊：结算应收金币 + 座位金币 + 收肥料。赶人/贴罚单/丢肥料属影响好友行为，未启用。
        return @"var S='ch_appcenter__chsub_9patch',ST='android',V='0.1.2409191354.26';"
               @"push('com.alipay.antstall.self.home',[{arouseAppParams:{},source:S,systemType:ST,version:V}],function(r){"
               @"var hc=first(r,'hasCoin',false);if(hc===true||hc===1){push('com.alipay.antstall.self.settle.receivable',[{source:S,systemType:ST,version:V}],function(d){if(okr(d))CLAIM++;});}"
               @"var ads=walk(r,'assetId',[],0),amts=walk(r,'amount',[],0);for(var i=0;i<ads.length&&i<4;i++)(function(a,amt){if(Number(amt)>50){push('com.alipay.antstall.self.settle',[{assetId:a,coinType:'MASTER',settleCoin:Number(amt),source:S,systemType:ST,version:V}],function(d){if(okr(d))CLAIM++;});}})(ads[i],amts[i]);"
               @"});"
               @"push('com.alipay.antstall.manure.queryManureInfo',[{queryManureType:'ANTSTALL',source:S,systemType:ST,version:V}],function(r){"
               @"if(first(r,'hasManure',false)===true||first(r,'hasManure',0)===1){push('com.alipay.antstall.manure.collectManure',[{source:S,systemType:ST,version:V}],function(d){if(okr(d))CLAIM++;});}"
               @"});";
    }
    if ([mid isEqualToString:@"animalpiece"]) {
        // 动物碎片：详情取 propIdList，集齐后合成动物伙伴
        return @"push('alipay.antforest.forest.h5.queryAnimalAndPiece',[{source:'ant_forest',timezoneId:'Asia/Shanghai',withDetail:'N',withGift:true}],function(r){"
               @"var aids=walk(r,'animalId',[],0);for(var i=0;i<aids.length&&i<8;i++)(function(aid){"
               @"push('alipay.antforest.forest.h5.queryAnimalAndPiece',[{animalId:aid,source:'ant_forest',timezoneId:'Asia/Shanghai'}],function(d){"
               @"var pids=strs(d,'propIdList',20);if(pids.length>=2){push('alipay.antforest.forest.h5.combineAnimalPiece',[{animalId:aid,piecePropIds:pids,timezoneId:'Asia/Shanghai',source:'ant_forest'}],function(x){if(okr(x))CLAIM++;});}"
               @"});})(aids[i]);});";
    }
    if ([mid isEqualToString:@"pvp"]) {
        // 1V1 能量挑战：有可领奖励时自动领取
        return @"push('alipay.antforest.forest.h5.queryPvpHomeInfo',[{queryWaitToReceive:true,source:'chInfo_ch_appcenter__chsub_9patch'}],function(r){"
               @"var hr=first(r,'hasReward',false);if(hr===true||hr===1){push('alipay.antforest.forest.h5.receivePvpRewards',[{source:'chInfo_ch_appcenter__chsub_9patch'}],function(d){if(okr(d))CLAIM++;});}"
               @"});";
    }
    if ([mid isEqualToString:@"goldenball"]) {
        // 金球收取：浇水/回赠走 collectEnergy，复活走 collectRebornEnergy（频率受全局冷却约束）
        return @"push('alipay.antforest.forest.h5.queryHomePage',[{configVersionMap:{wateringBubbleConfig:'0'},skipWhackMole:false,source:'chInfo_ch_appcenter__chsub_9patch',version:'20230501',activityParam:{}}],function(r){"
               @"var bts=walk(r,'bizType',[],0),ids=walk(r,'id',[],0),uids=walk(r,'userId',[],0);"
               @"for(var i=0;i<ids.length&&i<20;i++)(function(bt,id,uid){"
               @"if(bt==='fuhuo'){push('alipay.antforest.forest.h5.collectRebornEnergy',[{source:'chInfo_ch_appcenter__chsub_9patch'}],function(d){if(okr(d))CLAIM++;});}"
               @"else if(bt==='jiaoshui'||bt==='baohuhuizeng'){push('alipay.antmember.forest.h5.collectEnergy',[{bizType:bt,bubbleIds:[String(id)],source:'chInfo_ch_appcenter__chsub_9patch',userId:uid||UID}],function(d){if(okr(d))CLAIM++;});}"
               @"})(bts[i],ids[i],uids[i]);});";
    }
    if ([mid isEqualToString:@"shield"]) {
        // 保护罩续用：剩余不足12小时且有库存卡时 consumeProp（消耗库存卡，secondConfirm）
        return @"push('alipay.antforest.forest.h5.queryMiscInfo',[{queryBizType:'usingProp',source:'SELF_HOME',version:'20240201'}],function(r){"
               @"var pgs=walk(r,'propGroup',[],0),ends=walk(r,'endTime',[],0),now=Date.now(),need=false;"
               @"for(var i=0;i<pgs.length;i++){if(String(pgs[i])==='shield'){var e=Number(ends[i]||0);if(!e||e-now<12*3600*1000)need=true;}}"
               @"if(!need)return;"
               @"push('alipay.antforest.forest.h5.queryPropList',[{onlyGive:'',source:'chInfo_ch_appcenter__chsub_9patch',version:'20250813'}],function(d){"
               @"var p2=walk(d,'propGroup',[],0),pids=walk(d,'propIdList',[],0),pt=walk(d,'propType',[],0),hn=walk(d,'holdsNum',[],0);"
               @"for(var j=0;j<p2.length;j++){if(String(p2[j])==='shield'&&Number(hn[j]||0)>0){"
               @"var tok=String(Date.now())+'_'+String(Math.floor(Math.random()*100000000));"
               @"push('alipay.antforest.forest.h5.consumeProp',[{propGroup:'shield',propId:Array.isArray(pids[j])?pids[j][0]:pids[j],propType:pt[j],sToken:tok,secondConfirm:true,source:'chInfo_ch_appcenter__chsub_9patch',timezoneId:'Asia/Shanghai',version:'20250813'}],function(x){if(okr(x))CLAIM++;});break;}}"
               @"});});";
    }
    if ([mid isEqualToString:@"giftbox"]) {
        // 好友礼盒：好友总榜取 userId → 逐个好友首页查 giftBoxId → 领取礼盒
        return @"push('alipay.antmember.forest.h5.queryEnergyRanking',[{rankType:'energyRank',periodType:'total',version:'20231208',startIndex:0,pageSize:100,contactsStatus:'N',source:'chInfo_ch_appcenter__chsub_9patch'}],function(r){"
               @"var fids=walk(r,'userId',[],0);for(var i=0;i<fids.length&&i<8;i++)(function(fid){"
               @"push('alipay.antforest.forest.h5.queryFriendHomePage',[{canRobFlags:'F,F,F,F,F',configVersionMap:{redPacketConfig:0,wateringBubbleConfig:'10'},source:'chInfo_ch_appcenter__chsub_9patch',userId:fid,version:'20231208'}],function(d){"
               @"var gids=strs(d,'giftBoxId',5);for(var j=0;j<gids.length;j++)(function(gid){"
               @"push('alipay.antforest.forest.h5.collectFriendGiftBox',[{source:'chInfo_ch_appcenter__chsub_9patch',targetId:gid,targetUserId:fid}],function(x){if(okr(x))CLAIM++;});})(gids[j]);"
               @"});})(fids[i]);});";
    }
    if ([mid isEqualToString:@"vitality"]) {
        // 活力兑换：itemList 找内置 3 个安全候选 sku → exchangeBenefit（消耗活力值）
        return @"var CAND=['SK20250117005985','SK20240805004754','CR20230516000363'];"
               @"push('com.alipay.antiep.itemList',[{extendInfo:'{}',labelType:'SC_ASSETS',pageSize:20,requestType:'rpc',sceneCode:'ANTFOREST_VITALITY',source:'afEntry',startIndex:0}],function(r){"
               @"var spus=strs(r,'spuId',10),skus=strs(r,'skuId',20);"
               @"for(var i=0;i<skus.length&&i<3;i++)(function(sku,idx){if(CAND.indexOf(sku)<0)return;var spu=spus[idx]||'';if(!spu)return;"
               @"var rid=String(Date.now())+'_'+String(Math.floor(Math.random()*1000000000000000));"
               @"push('com.alipay.antcommonweal.exchange.h5.exchangeBenefit',[{sceneCode:'ANTFOREST_VITALITY',requestId:rid,spuId:spu,skuId:sku,source:'GOOD_DETAIL'}],function(d){if(okr(d))CLAIM++;});})(skus[i],i);"
               @"});";
    }
    if ([mid isEqualToString:@"kitchen"]) {
        // 小鸡厨房：收每日食材/垃圾/限量食材 + 做饭加速产蛋
        return @"push('com.alipay.antfarm.enterKitchen',[{requestType:'RPC',sceneCode:'ANTFARM',source:'antfarmzuofanrw',userId:UID,version:'unknown'}],function(r){"
               @"var n=Number(first(r,'dailyFoodMaterialAmount',0)||0);if(n>0)push('com.alipay.antfarm.collectDailyFoodMaterial',[{collectDailyFoodMaterialAmount:n,requestType:'RPC',sceneCode:'ANTFARM',source:'antfarmzuofanrw',version:'unknown'}],function(d){if(okr(d))CLAIM++;});"
               @"var g=Number(first(r,'garbageAmount',0)||0);if(g>0)push('com.alipay.antfarm.collectKitchenGarbage',[{requestType:'RPC',sceneCode:'ANTFARM',source:'VILLA',version:'unknown'}],function(d){if(okr(d))CLAIM++;});"
               @"if(first(r,'orchardFoodMaterialStatus',null))push('com.alipay.antfarm.queryFoodMaterialPack',[{requestType:'RPC',sceneCode:'ANTFARM',source:'kitchen',version:'unknown'}],function(d){"
               @"var m=Number(first(d,'dailyLimitedFoodMaterialAmount',0)||0);if(m>0)push('com.alipay.antfarm.collectDailyLimitedFoodMaterial',[{collectDailyLimitedFoodMaterialAmount:m,requestType:'RPC',sceneCode:'ANTFARM',source:'kitchen',version:'unknown'}],function(x){if(okr(x))CLAIM++;});});"
               @"var ct=Number(first(r,'cookTimesAllowed',0)||0);for(var i=0;i<ct&&i<4;i++)push('com.alipay.antfarm.cook',[{requestType:'RPC',sceneCode:'ANTFARM',source:'antfarmzuofanrw',userId:UID,version:'unknown'}],function(d){if(okr(d))CLAIM++;});"
               @"});";
    }
    if ([mid isEqualToString:@"dodosocial"]) {
        // 物种帮抽：把每日帮抽机会用满给自己加卡；赠卡/互换涉及资产转移，未启用
        return @"push('alipay.antdodo.rpc.h5.queryFriend',[{sceneCode:'EXCHANGE'}],function(r){"
               @"var fids=walk(r,'userId',[],0),daily=walk(r,'dailyCollect',[],0);"
               @"for(var i=0;i<fids.length&&i<5;i++)(function(fid,d){if(d===true)return;"
               @"push('alipay.antdodo.rpc.h5.collect',[{targetUserId:Number(fid)||fid}],function(x){if(okr(x))CLAIM++;});})(fids[i],daily[i]);"
               @"});";
    }
    if ([mid isEqualToString:@"orchardplot"]) {
        // 果园剧情：WISH 完成领奖 + BATTLE_V2 结果结算 + 砸金蛋（seneCode 拼写照抄仓库）
        return @"push('com.alipay.antorchard.querySubplotsActivity',[{activityType:['WISH','BATTLE','BATTLE_V2','HELP_FARMER','DEFOLIATION','CAMP_TAKEOVER'],appMode:'normal',inHomePage:false,requestType:'NORMAL',sceneCode:'ORCHARD',source:'ch_appcollect__chsub_my-recentlyUsed',version:'20250812.01'}],function(r){"
               @"var list=walk(r,'subplotsActivityList',[],0);for(var i=0;i<list.length&&i<6;i++)(function(a){"
               @"var ty=first(a,'activityType',''),st=first(a,'status',''),aid=first(a,'activityId','');if(!aid)return;"
               @"if(ty==='WISH'&&st==='FINISHED'){push('com.alipay.antorchard.receiveOrchardRights',[{activityId:aid,activityType:'WISH',requestType:'NORMAL',sceneCode:'ORCHARD',source:'ch_appcenter__chsub_9patch',version:'20250812.01'}],function(d){if(okr(d))CLAIM++;});}"
               @"if(ty==='BATTLE_V2'){var ex=first(a,'extend','');try{if(typeof ex==='string')ex=JSON.parse(ex);}catch(e){}var rw=first(ex||{},'reward',{});"
               @"if(first(rw,'hasReward',false)===true&&first(rw,'issued',false)===false){push('com.alipay.antorchard.triggerSubplotsActivity',[{activityId:aid,activityType:'BATTLE_V2',optionKey:'CONFIRM_RESULT',requestType:'NORMAL',sceneCode:'ORCHARD',source:'ch_appcenter__chsub_9patch',version:'20250812.01'}],function(d){if(okr(d))CLAIM++;});}}"
               @"})(list[i]);});"
               @"push('com.alipay.antfarm.orchardIndex',[{inHomepage:'true',requestType:'NORMAL',sceneCode:'ORCHARD',source:'ch_appcenter__chsub_9patch',version:'20250812.01'}],function(r){"
               @"var n=Number(first(r,'unsmashedGoldenEggs',0)||0);for(var i=0;i<n&&i<5;i++)push('com.alipay.antorchard.smashedGoldenEgg',[{requestType:'NORMAL',seneCode:'ORCHARD',source:'ch_appcenter__chsub_9patch',version:'20250812.01'}],function(d){if(okr(d))CLAIM++;});"
               @"});";
    }
    if ([mid isEqualToString:@"creditscore"]) {
        // 攒芝麻分：待收芝麻粒一键领 + 进度球 + 限时任务（答题类不碰）
        return @"var P='com.antgroup.zmxy.zmcustprod.biz.rpc.';"
               @"push(P+'home.creditaccumulate.api.CreditAccumulateRpcManager.queryCreditFeedback',[{queryPotential:false,size:20,status:'UNCLAIMED'}],function(r){"
               @"var sts=walk(r,'status',[],0),need=false;for(var i=0;i<sts.length;i++){if(sts[i]==='UNCLAIMED'){need=true;break;}}"
               @"if(need){push(P+'home.creditaccumulate.api.CreditAccumulateRpcManager.collectCreditFeedback',[{collectAll:true,status:'UNCLAIMED'}],function(d){if(okr(d))CLAIM++;});}});"
               @"push(P+'home.api.HomeV8RpcManager.queryScoreProgress',[{needTotalProcess:'TRUE',queryGuideInfo:true,switchNewPage:true}],function(r){"
               @"var balls=walk(r,'totalProgressIdList',[],0);if(balls.length)push(P+'growthbehavior.apiGrowthBehaviorRpcManager.collectProgressBall',[{ballIdList:balls}],function(d){if(okr(d))CLAIM++;});});"
               @"push('com.antgroup.zmxy.zmmemberop.biz.rpc.pointtask.TimeLimitedTaskRpcManager.queryTask',[{}],function(r){"
               @"var tids=walk(r,'templateId',[],0),states=walk(r,'state',[],0);for(var i=0;i<tids.length&&i<3;i++){if(Number(states[i])===1){push('com.antgroup.zmxy.zmmemberop.biz.rpc.pointtask.TimeLimitedTaskRpcManager.completeTask',[{templateId:tids[i]}],function(d){if(okr(d))CLAIM++;});}}});";
    }
    if ([mid isEqualToString:@"oceanpuzzle"]) {
        // 海洋拼图：重复拼图兑万能卡 + 潘多拉海域收能量/解锁（使用万能卡补缺图需遍历缺图，未启用）
        return @"var UN=String(Date.now())+'_'+String(Math.floor(Math.random()*100000000));"
               @"push('alipay.antocean.ocean.h5.queryOceanPropList',[{skipPropId:false,source:'ANT_FOREST',uniqueId:UN,version:'20241203'}],function(r){"
               @"var dup=Number(first(r,'duplicatePieceNum',0)||0);if(dup>=10){var num=Math.floor(dup/10);if(num>50)num=50;"
               @"push('alipay.antocean.ocean.h5.exchangeProp',[{bizNo:String(Date.now()),exchangeNum:String(num),propCode:'UNIVERSAL_PIECE',propType:'UNIVERSAL_PIECE',source:'ANT_FOREST',uniqueId:UN}],function(d){if(okr(d))CLAIM++;});}});"
               @"push('alipay.antocean.ocean.h5.queryReplicaHome',[{replicaCode:'avatar',source:'seaAreaList',uniqueId:UN}],function(r){"
               @"var st=first(r,'phaseStatus',''),pc=first(r,'phaseCode',''),cn=Number(first(r,'canCollectAssetNum',0)||0);"
               @"for(var i=0;i<cn&&i<5;i++)push('alipay.antocean.ocean.h5.collectReplicaAsset',[{replicaCode:'avatar',source:'senlinzuoshangjiao',uniqueId:UN,version:'20241203'}],function(d){if(okr(d))CLAIM++;});"
               @"if(st==='COMPLETED'&&pc)push('alipay.antocean.ocean.h5.unLockReplicaPhase',[{replicaCode:'avatar',replicaPhaseCode:pc,source:'senlinzuoshangjiao',uniqueId:UN,version:'20220707'}],function(d){if(okr(d))CLAIM++;});});";
    }
    if ([mid isEqualToString:@"sportscoin"]) {
        // 运动币签到：每日签到领运动币（兑换需用户在商品页选定 itemId，未启用）
        return @"push('com.alipay.sportshealth.biz.rpc.SportsHealthCoinTaskRpc.signInCoinTask',[{operatorType:'signIn'}],function(r){"
               @"var sg=first(r,'signed',null);if(sg===false||sg===0||sg==='false'){CLAIM++;}"
               @"else if(okr(r))CLAIM++;"
               @"});";
    }
    return @"";
}

// v4.7.2 修复要点''')

# ---------- 8. detailForModule 说明 ----------
add('V4729-08-detail',
'''        @"sesame":       @"芝麻会员：炼金术(alchemy→领奖)与积分宝箱(倒计时结束自动开箱)，取自 v3.3.28",
    };''',
'''        @"sesame":       @"芝麻会员：炼金术(alchemy→领奖)与积分宝箱(倒计时结束自动开箱)，取自 v3.3.28",
        // v4.7.29
        @"antstallshop": @"新村摆摊：结算摊位应收/座位金币、收肥料。赶人/贴罚单/丢肥料会影响好友，未启用",
        @"animalpiece":  @"动物碎片：查询碎片持有，集齐后自动合成动物伙伴",
        @"pvp":          @"1V1能量挑战：有可领奖励时自动领取（需先参与过挑战）",
        @"goldenball":   @"金球收取：收取浇水/复活/回赠金球（频率受全局冷却约束）",
        @"shield":       @"保护罩续用：剩余不足12小时且有库存卡时自动续用（消耗库存保护罩卡）",
        @"giftbox":      @"好友礼盒：扫描好友家赠送的礼盒并领取（需好友先赠送）",
        @"vitality":     @"活力兑换：用活力值兑换内置候选好礼（真实消耗活力值）",
        @"kitchen":      @"小鸡厨房：收食材/垃圾/限量食材，做饭加速产蛋",
        @"dodosocial":   @"物种帮抽：用满每日帮抽机会给自己加卡；赠卡/互换涉及资产转移，未启用",
        @"orchardplot":  @"果园剧情砸蛋：领WISH剧情奖励、结算对战、砸金蛋（消耗金蛋）",
        @"creditscore":  @"攒芝麻分：一键领待收芝麻粒、收进度球、完成限时任务（不含答题）",
        @"oceanpuzzle":  @"海洋拼图：10重复拼图兑1万能卡、潘多拉海域收能量/解锁（消耗重复拼图）",
        @"sportscoin":   @"运动币签到：每日签到领运动币（兑换需用户在商品页选定，未启用）",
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
