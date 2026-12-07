//
//  AntForestExtModules.m
//  antforest
//
//  v4.2.0 起本项目采用 GNU GPLv3 许可证（用户已授权）。
//  Copyright (C) 2026 antforest contributors.
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
//  This program is distributed in the hope that it will be useful,
//  but WITHOUT ANY WARRANTY; without even the implied warranty of
//  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
//  GNU General Public License for more details.
//  You should have received a copy of the GNU General Public License
//  along with this program.  If not, see <https://www.gnu.org/licenses/>.
//
//  v4.0.0 模块化扩展中心（架构思想参考 v3.3.28-ci；v4.2.0 的 requestData 模板
//  取自其逆向产物，按 GPLv3 授权使用）
//  只做"低频、自包含、可回退、可观测"的模块：
//   1) Dodo      神奇物种   alipay.antdodo.rpc.h5.taskList
//   2) Reading   阅读森林   com.alipay.antbookpromo.taskcenter.queryTaskCenterPage
//   3) Antstall  蚂蚁新村   com.alipay.antstall.task.list
//   4) Sports    运动健康   com.alipay.sportshealth...queryCoinTaskPanel
//   5) Goldenbean 金豆      com.alipay.goldenbean.index
//   6) Loanpromo 消费金推广 com.alipay.loanpromoweb.promo.signin.query
//   7) Neverland 保护地     com.alipay.neverland.biz.rpc.queryBaseinfo
//   8) Orchard   果园增强   com.alipay.antfarm.orchardIndex
//
//  每个模块：默认开启（NSUserDefaults key = afext_enable_<id>）；
//  仅当识别到对应 URL 容器且有 bridge 时才发包；每天最多 N 次；
//  回包命中 operationType 且成功则记有效，连续无效达阈值熔断当天并写日志。
//  全部状态可从 statusSummary 读取，便于后续按日志删掉无效模块。
//

#import "AntForestExtModules.h"
#import "AntForestManager.h"
#import <objc/runtime.h>
#import <objc/message.h>

// AntForestManager 的类方法 getNumberRandom: 未在公开头文件中声明，此处前向声明避免编译告警
@interface AntForestManager (AFExtPrivate)
+ (NSString *)getNumberRandom:(int)count;
@end

// 以协议方式类型化 bridge 调用，避免 objc_msgSend 的 C99 隐式声明问题
@protocol AFExtJsBridge <NSObject>
- (void)_doFlushMessageQueue:(id)msg url:(id)url;
@end

// ---------- 配置 ----------
static NSString *const kAFExtEnablePrefix   = @"afext_enable_";
static NSString *const kAFExtDayPrefix      = @"afext_day_";
static NSString *const kAFExtSuccessPrefix  = @"afext_ok_";   // v4.7.8：累计有效次数持久化，避免重装/跨天后误判
static NSString *const kAFExtFailPrefix     = @"afext_fail_";
static NSString *const kAFExtCooldownPrefix = @"afext_cd_";
static NSInteger const kAFExtMaxPerDay      = 10;   // v4.7.27：每模块每天最多执行次数（6→10，用户要求提高频次）
static NSInteger const kAFExtFailThreshold  = 4;    // 连续无有效回包达阈值则熔断当天
static NSTimeInterval const kAFExtCooldown  = 120.0; // v4.7.27：同模块最小触发间隔（180→120秒，用户要求提高频次）

// 模块元数据
static NSArray<NSString *> *AFExtModuleIds(void) {
    return @[@"dodo", @"reading", @"antstall", @"sports",
             @"goldenbean", @"loanpromo", @"neverland", @"orchard",
             // v4.5.0 新增：果园完整链路（签到/领肥料包/抽奖）+ 会员森林合种树
             @"orchardsign", @"orchardfert", @"orcharddraw", @"memberforest",
             // v4.7.0 新增：真实公益捐赠（默认关闭，需手动开启）
             @"eggsdonate", @"walkdonate",
             // v4.7.7 新增：芝麻会员（炼金术+积分宝箱），取自 v3.3.28 AFXExtJSSesame
             @"sesame",
             // v4.7.27 新增：移植 Sesame-GR 的 6 个纯RPC功能（游戏中心走第三方HTTP+authCode，iOS不可落地已跳过）
             @"antinsurance", @"merchant", @"greenfinance", @"town", @"youth", @"ancienttree",
             // v4.7.29 新增：4仓库盘点的 A 级可落地功能（纯RPC动作链，各自独立开关）
             @"antstallshop", @"animalpiece", @"pvp", @"goldenball", @"shield", @"giftbox", @"vitality",
             @"kitchen", @"dodosocial", @"orchardplot", @"creditscore", @"oceanpuzzle", @"sportscoin",
             // v4.7.31：他人 v4.1.2 dylib 完整模板落地的自给自足功能（各自独立开关）
             @"makesnack", @"supportagri",
             // v4.7.39：庄园活动类可移植模块（各自独立开关）
             @"aikitchen", @"harvestegg", @"chickendiary", @"drawmachine"];
}

static NSString *AFExtTitle(NSString *mid) {
    NSDictionary *m = @{
        @"dodo":       @"神奇物种",
        @"reading":    @"阅读森林",
        @"antstall":   @"蚂蚁新村",
        @"sports":     @"运动健康",
        @"goldenbean": @"金豆",
        @"loanpromo":  @"消费金推广",
        @"neverland":  @"保护地",
        @"orchard":    @"果园增强",
        // v4.5.0
        @"orchardsign":  @"果园签到",
        @"orchardfert":  @"果园领肥料包",
        @"orcharddraw":  @"果园抽奖",
        @"memberforest": @"会员森林合种树",
        // v4.7.0 真实公益捐赠（默认关闭）
        @"eggsdonate":   @"捐蛋·公益（默认开）",
        @"walkdonate":   @"行走捐·公益（默认关）",
        // v4.7.7
        @"sesame":       @"芝麻会员",
        // v4.7.27
        @"antinsurance": @"蚂蚁保障",
        @"merchant":     @"商家服务",
        @"greenfinance": @"绿色经营",
        @"town":         @"小镇",
        @"youth":        @"青春特权",
        @"ancienttree":  @"古树保护",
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
        // v4.7.31
        @"makesnack":    @"庄园做面包",
        @"supportagri":  @"助农抽奖",
        // v4.7.39
        @"aikitchen":    @"小鸡大厨·风味季",
        @"harvestegg":   @"收爱心鸡蛋",
        @"chickendiary": @"小鸡日记贴贴",
        @"drawmachine":  @"装扮抽抽乐",
    };
    return m[mid] ?: mid;
}

// 模块 -> operationType（用于构造发包 + 回包自检）
static NSString *AFExtOperation(NSString *mid) {
    NSDictionary *m = @{
        @"dodo":       @"alipay.antdodo.rpc.h5.taskList",
        @"reading":    @"com.alipay.antbookpromo.taskcenter.queryTaskCenterPage",
        @"antstall":   @"com.alipay.antstall.task.list",
        @"sports":     @"com.alipay.sportshealth.biz.rpc.SportsHealthCoinTaskRpc.queryCoinTaskPanel",
        @"goldenbean": @"com.alipay.goldenbean.index",
        @"loanpromo":  @"com.alipay.loanpromoweb.promo.signin.query",
        @"neverland":  @"com.alipay.neverland.biz.rpc.queryBaseinfo",
        @"orchard":    @"com.alipay.antfarm.orchardIndex",
        // v4.5.0 果园完整链路 + 会员森林（op 取自 v3.3.28 反编译端点表）
        @"orchardsign":  @"com.alipay.antfarm.orchardSign",
        @"orchardfert":  @"com.alipay.antorchard.extraInfoSet",
        @"orcharddraw":  @"com.alipay.antorchard.drawLottery",
        @"memberforest": @"alipay.antmember.forest.h5.queryUserCooperatePlantList",
        // v4.7.0 真实公益捐赠：检测层用只读 query op（Android 逆向，iOS 待实测）
        @"eggsdonate":   @"com.alipay.antfarm.listActivityInfo",
        @"walkdonate":   @"alipay.antsports.walk.user.queryWalkStep",
        // v4.7.7 芝麻会员：检测层用幂等 queryHome（v3.3.28 AFXExtJSSesame 首包）
        @"sesame":       @"com.antgroup.zmxy.zmmemberop.biz.rpc.AlchemyRpcManager.queryHome",
        // v4.7.27
        @"antinsurance": @"com.alipay.insgiftbff.insgiftMain.queryMultiSceneWaitToGainList",
        @"merchant":     @"alipay.mrchservbase.mrchbusiness.sign.transcode.check",
        @"greenfinance": @"com.alipay.mcaplatformunit.common.mobile.newservice.GreenFinancePageQueryService.indexV2",
        @"town":         @"com.alipay.omegakoi.town.v2.user.getFengdieData",
        @"youth":        @"alipay.antforest.forest.h5.queryTaskList",
        @"ancienttree":  @"alipay.greenmatrix.rpc.h5.ancienttree.homePage",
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
        // v4.7.31 检测端点（幂等 query；appName 见 AFExtAppName）
        @"makesnack":    @"com.alipay.antfarm.syncAnimalStatus",
        @"supportagri":  @"com.alipay.antorchard.orchardLazyIndex",
        // v4.7.39 检测端点（幂等 query）
        @"aikitchen":    @"com.alipay.antfarm.enterAiKitchen",
        @"harvestegg":   @"com.alipay.antfarm.enterFarm",
        @"chickendiary": @"com.alipay.antfarm.queryChickenDiaryList",
        @"drawmachine":  @"com.alipay.antfarm.queryLoveCabin",
    };
    return m[mid] ?: @"";
}

// 模块 -> URL 识别关键词（任一命中即可）
static NSArray<NSString *> *AFExtURLKeys(NSString *mid) {
    NSDictionary *m = @{
        @"dodo":       @[@"antdodo", @"dodo"],
        @"reading":    @[@"antbookpromo", @"bookread", @"readforest", @"antbook"],
        @"antstall":   @[@"antstall", @"newvillage", @"village"],
        @"sports":     @[@"sportshealth", @"antsports", @"sport"],
        @"goldenbean": @[@"goldenbean", @"goldbean"],
        @"loanpromo":  @[@"loanpromoweb", @"loanpromo", @"consumeGold"],
        @"neverland":  @[@"neverland", @"protecteco", @"protectEco"],
        @"orchard":    @[@"orchard", @"antfarm"],
        // v4.5.0
        @"orchardsign":  @[@"orchardsign", @"orchard"],
        @"orchardfert":  @[@"orchardfert", @"fertilizer", @"orchard"],
        @"orcharddraw":  @[@"orcharddraw", @"drawLottery", @"orchard"],
        @"memberforest": @[@"antmember", @"cooperateplant", @"memberforest", @"合种"],
        // v4.7.0
        @"eggsdonate":   @[@"donation", @"antfarm", @"捐蛋", @"爱心蛋"],
        @"walkdonate":   @[@"walksports", @"charity", @"antsports", @"行走捐"],
        // v4.7.7
        @"sesame":       @[@"zmmember", @"zmxy", @"芝麻", @"alchemy", @"point"],
        // v4.7.27
        @"antinsurance": @[@"insgift", @"insmarketing", @"insbff", @"蚂蚁保障", @"安心豆", @"保障"],
        @"merchant":     @[@"mrchservbase", @"merchant", @"商家服务", @"mrchbusiness"],
        @"greenfinance": @[@"greenfinance", @"mcaplatformunit", @"绿色经营", @"greenFinance"],
        @"town":         @[@"omegakoi", @"town", @"小镇", @"koiTown"],
        @"youth":        @[@"youth", @"青春", @"student", @"college", @"membertangram"],
        @"ancienttree":  @[@"greenmatrix", @"ancienttree", @"古树", @"ancientTree"],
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
        // v4.7.31
        @"makesnack":    @[@"antfarm", @"kitchen", @"厨房", @"做面包", @"面包", @"小鸡"],
        @"supportagri":  @[@"orchard", @"antorchard", @"助农", @"抽奖", @"果园"],
        // v4.7.39
        @"aikitchen":    @[@"antfarm", @"aikitchen", @"大厨", @"厨房", @"风味", @"小鸡"],
        @"harvestegg":   @[@"antfarm", @"鸡蛋", @"爱心", @"小鸡"],
        @"chickendiary": @[@"antfarm", @"日记", @"diary", @"小鸡"],
        @"drawmachine":  @[@"antfarm", @"抽抽乐", @"娃娃机", @"drawmachine", @"装扮"],
    };
    return m[mid] ?: @[];
}

// 模块 -> requestData JSON 字符串（保守最小化，仅查询类）
// v4.2.0 / P3 字典化：requestData 模板取自 v3.3.28 逆向产物的真实 RPC 调用，
// 按 iOS 环境适配（clientOS=ios、source 用支付宝 chInfo、userId 动态注入）。
// 本项目已获授权采用 GPLv3，见文件头声明。
static NSString *AFExtRequestData(NSString *mid) {
    // 支付宝 H5 通用来源标记（与逆向模板一致）
    NSString *chInfo = @"ch_appcenter__chsub_9patch";
    NSString *srcWithCh = @"chInfo_ch_appcenter__chsub_9patch";
    NSString *uid = [AntForestManager sharedInstance].myUserId ?: @"";

    NSDictionary *m = @{
        // 逆向模板: rpc('alipay.antdodo.rpc.h5.taskList', [{version:'20241203'}])
        @"dodo":       @"{\"version\":\"20241203\"}",
        // 逆向模板: queryTaskCenterPage([{bannerId:'',chInfo:C,hasAddHome:false,miniClientVersion:'1.0.0',supportFeatures:['prize_task_20230831'],yuyanVersion:'1.0.1397'}])
        @"reading":    [NSString stringWithFormat:@"{\"bannerId\":\"\",\"chInfo\":\"%@\",\"hasAddHome\":false,\"miniClientVersion\":\"1.0.0\",\"supportFeatures\":[\"prize_task_20230831\"],\"yuyanVersion\":\"1.0.1397\"}", chInfo],
        // 逆向模板: antstall.task.list([{source:S,systemType:'android',version:V}]) —— iOS 改 systemType=ios
        @"antstall":   [NSString stringWithFormat:@"{\"source\":\"%@\",\"systemType\":\"ios\",\"version\":\"0.1.2409191354.26\"}", srcWithCh],
        // 逆向模板: queryCoinTaskPanel([PH])，PH 含 clientOS:'android' —— iOS 改 ios，剔除 userId 依赖
        @"sports":     [NSString stringWithFormat:@"{\"apiVersion\":\"energy\",\"canAddHome\":false,\"chInfo\":\"medical_health\",\"clientAuthStatus\":\"not_support\",\"clientOS\":\"ios\",\"features\":[\"DAILY_STEPS_RANK_V2\",\"STEP_BATTLE\",\"CLUB_HOME_CARD\",\"NEW_HOME_PAGE_STATIC\",\"CLOUD_SDK_AUTH\",\"STAY_ON_COMPLETE\",\"EXTRA_TREASURE_BOX\",\"SUPPORT_AI\"],\"source\":\"%@\",\"userId\":\"%@\"}", srcWithCh, uid],
        // 逆向模板: goldenbean.index([{bizType:'MASTER',darwinSceneList:[...],source:'babafarm',version:'20260803.01'}])
        @"goldenbean": @"{\"bizType\":\"MASTER\",\"darwinSceneList\":[\"indexLayoutTwo\",\"indexPreRequestCacheAB\",\"taskFlowHandGuide\"],\"source\":\"babafarm\",\"version\":\"20260803.01\"}",
        // 逆向模板: loanpromo.signin.query([{cycleCount:7,cycleType:'d',extInfo:{},needContinuous:1,sceneId:'loanpromo'}])
        @"loanpromo":  @"{\"cycleCount\":7,\"cycleType\":\"d\",\"extInfo\":{},\"needContinuous\":1,\"sceneId\":\"loanpromo\"}",
        // 逆向模板: neverland.queryBaseinfo([{}])
        @"neverland":  @"{}",
        // 逆向模板: orchardIndex([{inHomepage:'true',requestType:'NORMAL',sceneCode:'ORCHARD',source:chInfo,version:'0.1.2411251623.29'}])
        @"orchard":    [NSString stringWithFormat:@"{\"inHomepage\":\"true\",\"requestType\":\"NORMAL\",\"sceneCode\":\"ORCHARD\",\"source\":\"%@\",\"version\":\"0.1.2411251623.29\"}", chInfo],
        // v4.5.0 果园完整链路（v3.3.28 端点表真实参数）
        // orchardSign: [{requestType:'NORMAL',sceneCode:'ORCHARD',signScene:'ANTFARM_ORCHARD_SIGN_V2',source:chInfo,version:'0.1.2411251623.29'}]
        @"orchardsign":  [NSString stringWithFormat:@"{\"requestType\":\"NORMAL\",\"sceneCode\":\"ORCHARD\",\"signScene\":\"ANTFARM_ORCHARD_SIGN_V2\",\"source\":\"%@\",\"version\":\"0.1.2411251623.29\"}", chInfo],
        // extraInfoSet 领肥料包: [{bizCode:'fertilizerPacket',bizParam:{action:'queryCollectFertilizerPacket'},...}]
        @"orchardfert":  [NSString stringWithFormat:@"{\"bizCode\":\"fertilizerPacket\",\"bizParam\":{\"action\":\"queryCollectFertilizerPacket\"},\"requestType\":\"NORMAL\",\"sceneCode\":\"ORCHARD\",\"source\":\"%@\",\"version\":\"0.1.2411251623.29\"}", chInfo],
        // drawLottery 抽奖: [{lotteryScene:'receiveLotteryPlus',...}]
        @"orcharddraw":  [NSString stringWithFormat:@"{\"lotteryScene\":\"receiveLotteryPlus\",\"requestType\":\"NORMAL\",\"sceneCode\":\"ORCHARD\",\"source\":\"%@\",\"version\":\"0.1.2411251623.29\"}", chInfo],
        // 会员森林合种树列表: [{}]
        @"memberforest": @"{}",
        // v4.7.0 真实公益捐赠（Android 逆向参数，iOS 待实测）：
        // listActivityInfo: [{requestType:'NORMAL',sceneCode:'ANTFARM',source:'H5',version:V}]
        @"eggsdonate":   @"{\"requestType\":\"NORMAL\",\"sceneCode\":\"ANTFARM\",\"source\":\"H5\",\"version\":\"1.8.2302070202.46\"}",
        // queryWalkStep: [{chInfo,clientOS,features,timeZone}] —— 捐步数前先查可捐步数 produceQuantity
        @"walkdonate":   [NSString stringWithFormat:@"{\"chInfo\":\"%@\",\"clientOS\":\"android\",\"features\":[\"DAILY_STEPS_RANK_V2\",\"STEP_BATTLE\",\"CLUB_HOME_CARD\",\"NEW_HOME_PAGE_STATIC\",\"CLOUD_SDK_AUTH\",\"STAY_ON_COMPLETE\",\"EXTRA_TREASURE_BOX\",\"NEW_HOME_PAGE_STATIC\",\"SUPPORT_AI\",\"SUPPORT_TAB3\",\"SUPPORT_FLYRABBIT\",\"PROP\",\"PROPV2\",\"ASIAN_GAMES\"],\"timeZone\":\"Asia/Shanghai\"}", srcWithCh],
        // v4.7.7 芝麻会员 queryHome: [{}]（v3.3.28 AFXExtJSSesame）
        @"sesame":       @"{}",
        // v4.7.27
        @"antinsurance": @"[{\"entrance\":\"jkj_zhima_dairy66\",\"eventToWaitParamDTO\":{\"giftProdCode\":\"GIFT_UNIVERSAL_COVERAGE\",\"rightNoList\":[\"UNIVERSAL_ACCIDENT\",\"UNIVERSAL_HOSPITAL\"]},\"signInParamDTO\":{\"giftProdCode\":\"GIFT_UNIVERSAL_COVERAGE\",\"rightNoList\":[\"UNIVERSAL_ACCIDENT\"]}}]",
        @"merchant":     @"[{}]",
        @"greenfinance": @"[{\"clientVersion\":\"VERSION2\",\"custType\":\"MERCHANT\"}]",
        @"town":         @"[{\"outBizNo\":\"AFEXT\"}]",
        @"youth":        @"[{\"extend\":{\"firstTaskType\":\"DNHZ_SL_college\"},\"fromAct\":\"home_task_list\",\"source\":\"DNHZ_SL_college\",\"version\":\"1.0\"}]",
        @"ancienttree":  @"[{\"cityCode\":\"330100\",\"selectCityCode\":\"330100\",\"source\":\"antforesthome\"}]",
        // v4.7.29
        @"antstallshop": @"[{\"arouseAppParams\":{},\"source\":\"ch_appcenter__chsub_9patch\",\"systemType\":\"android\",\"version\":\"0.1.2409191354.26\"}]",
        @"animalpiece":  @"[{\"source\":\"ant_forest\",\"timezoneId\":\"Asia/Shanghai\",\"withDetail\":\"N\",\"withGift\":true}]",
        @"pvp":          @"[{\"queryWaitToReceive\":true,\"source\":\"chInfo_ch_appcenter__chsub_9patch\"}]",
        @"goldenball":   @"[{\"activityParam\":{},\"configVersionMap\":{\"wateringBubbleConfig\":\"0\"},\"skipWhackMole\":false,\"source\":\"chInfo_ch_appcenter__chsub_9patch\",\"version\":\"20230501\"}]",
        @"shield":       @"[{\"queryBizType\":\"usingProp\",\"source\":\"SELF_HOME\",\"version\":\"20240201\"}]",
        @"giftbox":      @"[{\"rankType\":\"energyRank\",\"periodType\":\"total\",\"version\":\"20231208\",\"startIndex\":0,\"pageSize\":100,\"contactsStatus\":\"N\",\"source\":\"chInfo_ch_appcenter__chsub_9patch\"}]",
        @"vitality":     @"[{\"extendInfo\":\"{}\",\"labelType\":\"SC_ASSETS\",\"pageSize\":20,\"requestType\":\"rpc\",\"sceneCode\":\"ANTFOREST_VITALITY\",\"source\":\"afEntry\",\"startIndex\":0}]",
        @"kitchen":      @"[{\"requestType\":\"RPC\",\"sceneCode\":\"ANTFARM\",\"source\":\"antfarmzuofanrw\",\"userId\":\"\",\"version\":\"unknown\"}]",
        @"dodosocial":   @"[{\"sceneCode\":\"EXCHANGE\"}]",
        @"orchardplot":  @"[{\"activityType\":[\"WISH\",\"BATTLE\",\"BATTLE_V2\",\"HELP_FARMER\",\"DEFOLIATION\",\"CAMP_TAKEOVER\"],\"appMode\":\"normal\",\"inHomePage\":false,\"requestType\":\"NORMAL\",\"sceneCode\":\"ORCHARD\",\"source\":\"ch_appcollect__chsub_my-recentlyUsed\",\"version\":\"20250812.01\"}]",
        @"creditscore":  @"[{\"queryPotential\":false,\"size\":20,\"status\":\"UNCLAIMED\"}]",
        @"oceanpuzzle":  @"[{\"skipPropId\":false,\"source\":\"ANT_FOREST\",\"version\":\"20241203\"}]",
        @"sportscoin":   @"[{\"operatorType\":\"signIn\"}]",
        // v4.7.31（userId 检测包留空，动作链里用 UID 补）
        @"makesnack":    @"[{\"operType\":\"FEEDSYNC\",\"queryFoodStockInfo\":true,\"recall\":false,\"requestType\":\"NORMAL\",\"sceneCode\":\"ANTFARM\",\"source\":\"H5\",\"userId\":\"\",\"version\":\"1.8.2302070202.46\"}]",
        @"supportagri":  @"[{\"appMode\":\"normal\",\"canAddHome\":true,\"currentPlantScene\":\"main\",\"diversionSource\":\"DEFAULT\",\"hasWaitExchange\":false,\"requestType\":\"NORMAL\",\"sceneCode\":\"ORCHARD\",\"source\":\"ch_appcenter__chsub_commonapp\",\"version\":\"20250812.01\"}]",
        // v4.7.39（userId 检测包留空，动作链里用 UID 补）
        @"aikitchen":    @"[{\"requestType\":\"RPC\",\"sceneCode\":\"ANTFARM\",\"source\":\"aikitchen_daily\"}]",
        @"harvestegg":   @"[{\"queryLastRecordNum\":true,\"recall\":false,\"requestType\":\"NORMAL\",\"sceneCode\":\"ANTFARM\",\"source\":\"H5\",\"userId\":\"\"}]",
        @"chickendiary": @"[{\"requestType\":\"NORMAL\",\"sceneCode\":\"DIARY\",\"source\":\"antfarm_icon\"}]",
        @"drawmachine":  @"[{\"requestType\":\"RPC\",\"sceneCode\":\"ANTFARM\",\"source\":\"LOVECABIN\",\"userId\":\"\"}]",
    };
    return m[mid] ?: @"{}";
}

// 模块 -> appName（多数 H5 用默认；海洋类不适用本框架）
static NSString *AFExtAppName(NSString *mid) {
    NSDictionary *m = @{
        @"dodo":       @"antdodo",
        @"reading":    @"antbookpromo",
        @"antstall":   @"antstall",
        @"sports":     @"sportshealth",
        @"goldenbean": @"goldenbean",
        @"loanpromo":  @"loanpromoweb",
        @"neverland":  @"neverland",
        @"orchard":    @"antfarm",
        // v4.5.0（果园系列继续用 antfarm；会员森林用 antmember 网关）
        @"orchardsign":  @"antfarm",
        @"orchardfert":  @"antfarm",
        @"orcharddraw":  @"antfarm",
        @"memberforest": @"antmember",
        // v4.7.0 公益捐赠走各自小程序容器（不确定，靠检测日志验证）
        @"eggsdonate":   @"antfarm",
        @"walkdonate":   @"antsports",
        // v4.7.7
        @"sesame":       @"zmmemberop",
        // v4.7.27：多数BFF/网关类用 appName 留空（由 operationType 决定业务），森林类用 antforest
        @"antinsurance": @"",
        @"merchant":     @"",
        @"greenfinance": @"",
        @"town":         @"",
        @"youth":        @"antforest",
        @"ancienttree":  @"",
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
        // v4.7.31：庄园 antfarm；果园 antorchard
        @"makesnack":    @"antfarm",
        @"supportagri":  @"antorchard",
        // v4.7.39 均为庄园 antfarm
        @"aikitchen":    @"antfarm",
        @"harvestegg":   @"antfarm",
        @"chickendiary": @"antfarm",
        @"drawmachine":  @"antfarm",
    };
    return m[mid] ?: @"";
}

@interface AntForestExtModules ()
@property(nonatomic,strong) NSMutableDictionary<NSString *, id> *bridges;   // mid -> bridge
@property(nonatomic,strong) NSMutableDictionary<NSString *, NSString *> *urls; // mid -> url
@property(nonatomic,strong) NSMutableDictionary<NSString *, NSNumber *> *lastRun;   // mid -> ts
@property(nonatomic,strong) NSMutableDictionary<NSString *, NSNumber *> *dayCount; // mid -> count
@property(nonatomic,strong) NSMutableDictionary<NSString *, NSNumber *> *failCount; // mid -> 连续失败
@property(nonatomic,strong) NSMutableDictionary<NSString *, NSNumber *> *successCount; // mid -> 累计有效
@property(nonatomic,strong) NSDateFormatter *dayFormatter;
@end

@implementation AntForestExtModules

+ (instancetype)sharedInstance {
    static AntForestExtModules *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [[AntForestExtModules alloc] init];
    });
    return inst;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _bridges = [NSMutableDictionary dictionary];
        _urls = [NSMutableDictionary dictionary];
        _lastRun = [NSMutableDictionary dictionary];
        _dayCount = [NSMutableDictionary dictionary];
        _failCount = [NSMutableDictionary dictionary];
        _successCount = [NSMutableDictionary dictionary];
        _dayFormatter = [[NSDateFormatter alloc] init];
        _dayFormatter.dateFormat = @"yyyyMMdd";
        [self loadCounters];
    }
    return self;
}

#pragma mark - 基础访问

+ (NSString *)operationTypeForModule:(NSString *)moduleId { return AFExtOperation(moduleId); }

- (NSArray<NSString *> *)allModuleIds { return AFExtModuleIds(); }

- (BOOL)enabledForModule:(NSString *)moduleId {
    if (!moduleId.length) return NO;
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    NSString *key = [kAFExtEnablePrefix stringByAppendingString:moduleId];
    // v4.7.46: 一次性迁移——v4.7.0~v4.7.43 捐蛋默认关时期，老用户已把 afext_enable_eggsdonate=0
    //   写入 NSUserDefaults；v4.7.44 的"默认开启"只对"无 key"的新用户生效，老用户实际仍是关的，
    //   这就是"改了默认开启却仍不捐蛋"的根因。这里对存值为 NO 的老用户纠正一次；用独立迁移标记
    //   保证只迁移一次，之后用户若主动关闭则尊重其选择、不再覆盖。
    if ([moduleId isEqualToString:@"eggsdonate"] &&
        [d objectForKey:key] != nil && ![d boolForKey:key] &&
        ![d boolForKey:@"afext_mig_eggs_4746"]) {
        [d setBool:YES forKey:key];
        [d setBool:YES forKey:@"afext_mig_eggs_4746"];
        [d synchronize];
    }
    if ([d objectForKey:key] == nil) {
        // v4.7.0：真实公益捐赠模块默认关闭，必须用户到面板手动开启才生效
        // v4.7.44: 用户确认捐蛋改为默认开启（真实公益、不可逆、每天最多1颗）；行走捐仍默认关。
        if ([moduleId isEqualToString:@"walkdonate"]) return NO;
        return YES; // 其余默认开启
    }
    return [d boolForKey:key];
}

- (NSString *)titleForModule:(NSString *)moduleId { return AFExtTitle(moduleId); }

- (NSArray<NSString *> *)moduleIdsForURL:(NSString *)url {
    if (!url.length) return @[];
    NSString *lower = url.lowercaseString;
    NSMutableArray *res = [NSMutableArray array];
    for (NSString *mid in AFExtModuleIds()) {
        for (NSString *key in AFExtURLKeys(mid)) {
            if ([lower containsString:key.lowercaseString]) {
                [res addObject:mid];
                break;
            }
        }
    }
    return res;
}

#pragma mark - 冷却 / 计数（持久化）

- (NSString *)todayKey {
    return [self.dayFormatter stringFromDate:[NSDate date]];
}

- (NSString *)counterKeyForModule:(NSString *)mid prefix:(NSString *)prefix {
    return [NSString stringWithFormat:@"%@%@_%@", prefix, mid, [self todayKey]];
}

- (void)loadCounters {
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    for (NSString *mid in AFExtModuleIds()) {
        NSString *dk = [self counterKeyForModule:mid prefix:kAFExtDayPrefix];
        NSString *fk = [self counterKeyForModule:mid prefix:kAFExtFailPrefix];
        NSString *okk = [self counterKeyForModule:mid prefix:kAFExtSuccessPrefix];
        NSString *ck = [self counterKeyForModule:mid prefix:kAFExtCooldownPrefix];
        self.dayCount[mid] = @([d integerForKey:dk]);
        self.failCount[mid] = @([d integerForKey:fk]);
        // v4.7.8：累计有效次数也持久化——此前只在内存累加，重装/跨天后归零导致自检误报"有效0"
        self.successCount[mid] = @([d integerForKey:okk]);
        self.lastRun[mid] = @([d doubleForKey:ck]);
    }
}

- (void)saveCounter:(NSString *)mid prefix:(NSString *)prefix value:(NSInteger)value {
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    [d setInteger:value forKey:[self counterKeyForModule:mid prefix:prefix]];
}

- (BOOL)isCircuitBrokenForModule:(NSString *)mid {
    NSInteger fails = [self.failCount[mid] integerValue];
    return fails >= kAFExtFailThreshold;
}

- (BOOL)cooldownPassedForModule:(NSString *)mid {
    NSTimeInterval last = [self.lastRun[mid] doubleValue];
    if (last <= 0) return YES;
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    // v4.7.54: 捐蛋冷却单独缩短到30秒，提高在庄园页窗口内命中可捐活动的机会。
    NSTimeInterval cd = ([mid isEqualToString:@"eggsdonate"] || [mid isEqualToString:@"walkdonate"]) ? 30.0 : kAFExtCooldown;
    return (now - last) >= cd;
}

#pragma mark - Bridge 注册

- (void)registerBridge:(id)bridge url:(NSString *)url moduleId:(NSString *)moduleId {
    if (!bridge || !moduleId.length) return;
    self.bridges[moduleId] = bridge;
    if (url.length) self.urls[moduleId] = url;
}

#pragma mark - 发包

// v4.4.0: 从 bridge 找到能执行 JS 的 webView（contentView / webView / 递归子视图）
static id AFExtFindEvalTarget(id bridge) {
    if (!bridge) return nil;
    SEL evalSel = @selector(evaluateJavaScript:completionHandler:);
    NSArray *candidates = @[@"contentView", @"webView", @"rvkContentView", @"psdContentView"];
    for (NSString *name in candidates) {
        SEL s = NSSelectorFromString(name);
        if (![bridge respondsToSelector:s]) continue;
        id obj = ((id (*)(id, SEL))objc_msgSend)(bridge, s);
        if (!obj) continue;
        if ([obj respondsToSelector:evalSel]) return obj;
        // contentView 里再找 webView
        SEL wvSel = NSSelectorFromString(@"webView");
        if ([obj respondsToSelector:wvSel]) {
            id wv = ((id (*)(id, SEL))objc_msgSend)(obj, wvSel);
            if (wv && [wv respondsToSelector:evalSel]) return wv;
        }
        if ([obj isKindOfClass:UIView.class]) {
            NSMutableArray *stack = [NSMutableArray arrayWithObject:obj];
            while (stack.count) {
                UIView *v = stack.lastObject;
                [stack removeLastObject];
                if ([v respondsToSelector:evalSel]) return v;
                for (UIView *sub in v.subviews) [stack addObject:sub];
            }
        }
    }
    return nil;
}

// ============ v4.6.0：按 v3.3.28 反编译原文移植的「完整动作链」JS ============
// 说明：检测层（query 判定）保持不变；此处在 query 成功后额外注入，让模块真正执行
// "做任务 → 领奖 → 签到 → 收能量"。动作链自带串行队列（Q/next/run），结果写入
// window.__afextActions_<mid> = {act:发包数, claim:领奖动作数}，供原生记录日志。
static NSString *AFExtActionBody(NSString *mid) {
    if ([mid isEqualToString:@"goldenbean"]) {
        return @"push('com.alipay.goldenbean.index',[{bizType:'MASTER',darwinSceneList:['indexLayoutTwo','indexPreRequestCacheAB','taskFlowHandGuide'],source:'babafarm',version:'20260803.01'}],function(r){"
               @"var sk=first(r,'signKey',''),signed=first(r,'signed',null);"
               @"if(signed===null)signed=first(r,'signStatus',null);if(signed===null)signed=first(r,'todaySigned',null);"
               @"if(sk&&!signed){push('com.alipay.goldenbean.sign',[{bizType:'MASTER',signKey:String(sk),source:'babafarm',version:'20260803.01'}]);CLAIM++;}"
               @"var tids=strs(r,'taskId',5);for(var i=0;i<tids.length;i++)(function(t){push('com.alipay.goldenbean.trigger',[{bizType:'MASTER',source:'babafarm',taskId:t,triggerType:'FINISH',version:'20260803.01'}]);CLAIM++;})(tids[i]);"
               @"});";
    }
    if ([mid isEqualToString:@"antstall"]) {
        // v4.7.0 修复：v3.3.28 在 iOS 设备上运行时 systemType 写死 'android'（反编译证实 5 处全是 android），
        // v4.2 误改为 'ios' 致 task.finish 回包结构不同、取不到 prizeId（日志"发8领1"）。改回 android 并加多候选字段兜底。
        return @"var V='0.1.2409191354.26',S='ch_appcenter__chsub_9patch',ST='android';"
               @"push('com.alipay.antstall.sign.today',[{source:S,systemType:ST,version:V}],function(){"
               @"push('com.alipay.antstall.task.list',[{source:S,systemType:ST,version:V}],function(r2){"
               @"var types=strs(r2,'taskType',8);for(var i=0;i<types.length;i++)(function(t){"
               @"push('com.alipay.antstall.task.finish',[{source:S,systemType:ST,taskType:t,version:V}],function(r3){"
               @"var pid=first(r3,'prizeId','')||first(r3,'rewardId','')||first(r3,'awardId','')||first(r3,'prizeID','');"
               @"var amt=first(r3,'amount',0)||first(r3,'prizeAmount',0)||first(r3,'awardAmount',0);"
               @"if(pid){push('com.alipay.antstall.task.award',[{amount:String(amt||1),prizeId:String(pid),source:S,systemType:ST,taskType:t,version:V}]);CLAIM++;}"
               @"});})(types[i]);"
               @"push('com.alipay.antstall.manure.collectManure',[{source:S,systemType:ST,version:V}]);CLAIM++;"
               @"});});";
    }
    if ([mid isEqualToString:@"sports"]) {
        return @"var PH={apiVersion:'energy',canAddHome:false,chInfo:'medical_health',clientAuthStatus:'not_support',clientOS:'ios',features:['DAILY_STEPS_RANK_V2','STEP_BATTLE','CLUB_HOME_CARD','NEW_HOME_PAGE_STATIC','CLOUD_SDK_AUTH','STAY_ON_COMPLETE','EXTRA_TREASURE_BOX','SUPPORT_AI'],source:'chInfo_ch_appcenter__chsub_9patch',userId:UID};"
               @"push('com.alipay.sportshealth.biz.rpc.SportsHealthCoinTaskRpc.queryCoinTaskPanel',[PH],function(r){"
               @"var tids=strs(r,'taskId',4);for(var i=0;i<tids.length;i++){push('com.alipay.sportshealth.biz.rpc.SportsHealthCoinTaskRpc.completeTask',[{taskId:tids[i],taskAction:'RECEIVE'}]);CLAIM++;}"
               @"});";
    }
    if ([mid isEqualToString:@"neverland"]) {
        return @"push('com.alipay.neverland.biz.rpc.queryBaseinfo',[{}],function(){"
               @"push('com.alipay.neverland.biz.rpc.querySign',[{source:'jkdprizesign'}],function(r2){"
               @"var signed=first(r2,'signed',null);if(signed===null)signed=first(r2,'signStatus',null);if(signed===null)signed=first(r2,'hasSign',null);"
               @"if(signed===null||signed===false||signed===0||signed==='false'){push('com.alipay.neverland.biz.rpc.takeSign',[{signType:3,source:'jkdprizesign'}]);CLAIM++;}"
               @"push('com.alipay.neverland.biz.rpc.queryTaskCenter',[{isAdvertisement:true}],function(r3){"
               @"var ids=strs(r3,'medEnergyBallInfoRecordId',12);"
               @"if(ids.length)push('com.alipay.neverland.biz.rpc.pickBubbleTaskEnergy',[{medEnergyBallInfoRecordIds:ids,pickAllEnergyBall:false}]);"
               @"else push('com.alipay.neverland.biz.rpc.pickBubbleTaskEnergy',[{pickAllEnergyBall:true}]);CLAIM++;"
               @"});});});";
    }
    if ([mid isEqualToString:@"reading"]) {
        return @"var C='ch_appcenter__chsub_9patch',MC='1.0.0',YV='1.0.1397';"
               @"push('com.alipay.antbookpromo.taskcenter.queryTaskCenterPage',[{bannerId:'',chInfo:C,hasAddHome:false,miniClientVersion:MC,supportFeatures:['prize_task_20230831'],yuyanVersion:YV}],function(r){"
               @"var tids=strs(r,'taskId',6),tts=strs(r,'taskType',6),n=Math.min(tids.length,tts.length);"
               @"for(var i=0;i<n;i++)(function(tid,tt){push('com.alipay.antbookpromo.taskcenter.taskFinish',[{chInfo:C,miniClientVersion:MC,taskId:tid,taskType:tt,yuyanVersion:YV}],function(){"
               @"push('com.alipay.antbookpromo.taskcenter.collectTaskPrize',[{chInfo:C,miniClientVersion:MC,taskId:tid,taskType:tt,yuyanVersion:YV}]);CLAIM++;"
               @"});})(tids[i],tts[i]);"
               @"push('com.alipay.antbookpromo.taskcenter.queryTreasureBox',[{chInfo:C,miniClientVersion:MC,yuyanVersion:YV}],function(r2){"
               @"var cd=first(r2,'countdownSeconds',0);if(!cd||Number(cd)<=0){push('com.alipay.antbookpromo.taskcenter.openTreasureBox',[{chInfo:C,miniClientVersion:MC,yuyanVersion:YV}]);CLAIM++;}"
               @"});});";
    }
    if ([mid isEqualToString:@"dodo"]) {
        return @"push('alipay.antdodo.rpc.h5.taskList',[{version:'20241203'}],function(r){"
               @"var scenes=strs(r,'sceneCode',3),types=strs(r,'taskType',6);"
               @"var sc=scenes.length?scenes[0]:'ANTFOREST_VITALITY_TASK';"
               @"for(var i=0;i<types.length;i++)(function(t){var obn='dodo_'+t+'_'+Date.now();"
               @"push('com.alipay.antiep.finishTask',[{outBizNo:obn,requestType:'rpc',sceneCode:sc,source:'af-biodiversity',taskType:t,uniqueId:UID}],function(){"
               @"push('com.alipay.antiep.receiveTaskAward',[{ignoreLimit:0,requestType:'rpc',sceneCode:sc,source:'af-biodiversity',taskType:t}]);CLAIM++;"
               @"});})(types[i]);"
               @"});";
    }
    if ([mid isEqualToString:@"loanpromo"]) {
        return @"push('com.alipay.loanpromoweb.promo.signin.query',[{cycleCount:7,cycleType:'d',extInfo:{},needContinuous:1,sceneId:'loanpromo'}],function(r){"
               @"var sg=null;(function w(o,d){if(!o||typeof o!=='object'||d>6)return;for(var k in o){if(k==='signed'||k==='todaySigned'||k==='signStatus'){sg=o[k];return;}if(typeof o[k]==='object')w(o[k],d+1);}})(r,0);"
               @"if(sg===false||sg===0||sg==='false'){push('com.alipay.loanpromoweb.promo.signin.trigger',[{}]);CLAIM++;}"
               @"});";
    }
    if ([mid isEqualToString:@"memberforest"]) {
        return @"push('alipay.antmember.forest.h5.queryUserCooperatePlantList',[{}],function(){"
               @"push('alipay.antmember.forest.h5.queryAreaTrees',[{}],function(){"
               @"push('alipay.antforest.forest.h5.queryTreeItemsForExchange',[{cityCode:'',itemTypes:'',source:'chInfo_ch_appcenter__chsub_9patch',version:'20230522'}]);"
               @"});});";
    }
    // v4.7.0 真实公益捐赠：每天最多一次(localStorage 日期去重)、保守额度、跳过自营项目。
    // 端点来自 Android 逆向(Sesame-GR/XQuickEnergy)，iOS 未必支持——靠检测日志实测。
    if ([mid isEqualToString:@"eggsdonate"]) {
        // v4.7.3 修复：①DK 去重标记只在 donation 明确成功后才写（旧版在 query 回包就无条件写，
        //   导致"查询成功即视为今日已捐"，之后每轮直接早退——这正是捐蛋发包0的根因）。
        //   ②DK key 加 v473 前缀，升级后旧的错误标记自动失效，当天可重新尝试一次。
        //   ③活动列表/活动id/结果码均加多候选兜底，兼容 iOS 回包结构差异。
        // v4.7.46: DK key v473->v476，升级后当天可重新尝试一次，绕开旧版可能残留的"今日已捐"标记。
        // v4.7.64: ①原 toISOString() 是 UTC，北京时间 00:00~08:00 仍是前一天，
        //   导致"跨天恢复"要等到早八点；改用 UTC+8 的北京时间日期。
        //   ②key v477->v478，升级后旧的(可能被误判写入的)"今日已捐"标记自动失效，当天可真正重试。
        return @"var DK='__afeg_v478_eggs_'+new Date(Date.now()+8*3600*1000).toISOString().slice(0,10);"
               @"try{if(localStorage.getItem(DK)){SAVE({act:0,claim:0,memo:'今日已捐蛋(成功)',fin:1});return;}}catch(e){}"
               @"push('com.alipay.antfarm.listActivityInfo',[{requestType:'NORMAL',sceneCode:'ANTFARM',source:'H5',version:'1.8.2302070202.46'}],function(r){"
               @"var acts=first(r,'activityInfos',null)||first(r,'activities',null)||first(r,'activityList',null)||[];"
               @"if(Object.prototype.toString.call(acts)!=='[object Array]')acts=[];var picked=0;"
               @"var asum='';try{asum='活动数'+(acts.length||0);if(acts.length&&acts[0]){var a0=acts[0];asum+='|首个:'+String(first(a0,'memo',''))+',类型:'+String(first(a0,'projectType',''))+',限:'+String(first(a0,'donationLimit',''))+'/'+String(first(a0,'donationTotal',''))+',id:'+String(first(a0,'activityId',''));}}catch(e){asum='摘要异常';}"
               @"SAVE({act:ACT,claim:CLAIM,memo:'捐蛋检测·'+asum});"
               @"for(var i=0;i<acts.length&&picked<1;i++){var a=acts[i];try{"
               @"if(a.projectType==='SOLDBY')continue;"
               @"var lim=Number(first(a,'donationLimit',0)),tot=Number(first(a,'donationTotal',0));if(lim-tot<=0)continue;"
               @"var aid=first(a,'activityId','')||first(a,'id','');if(!aid)continue;"
               @"push('com.alipay.antfarm.donation',[{activityId:aid,donationAmount:1,requestType:'NORMAL',sceneCode:'ANTFARM',source:'H5',version:'1.8.2302070202.46'}],function(dr){"
               @"var dstr='';try{dstr=JSON.stringify(dr).slice(0,140);}catch(e){dstr=String(dr).slice(0,80);}"
               @"var rc=String(first(dr,'resultCode',''));var mem=String(first(dr,'memo',''));"
               // v4.7.64: 去掉 first(dr,'donation',null)!==null —— 失败回包常带 donation 状态对象，
               //   旧判定会把"已捐过/失败"误判为成功并写 DK，此后每天早退显示"今日已捐过"却没真捐。
               //   只认明确成功码(memo/resultCode/success)，与 v4.7.4 严格判定一致。
               @"var ok=dr&&(mem==='SUCCESS'||mem==='成功'||rc==='SUCCESS'||rc==='100'||first(dr,'success',false)===true||first(dr,'success',false)==='true');"
               @"if(ok){CLAIM++;try{localStorage.setItem(DK,'1');}catch(e){}SAVE({act:ACT,claim:CLAIM,memo:'捐蛋成功·'+dstr,fin:1});}"
               @"else SAVE({act:ACT,claim:CLAIM,memo:'捐蛋回包未确认成功·'+dstr,fin:1});});"
               @"picked++;"
               @"}catch(e){}}"
               @"if(!picked)SAVE({act:ACT,claim:0,memo:'无可捐蛋活动(列表空/已达标)',fin:1});"
               @"});";
    }
    if ([mid isEqualToString:@"walkdonate"]) {
        // v4.7.1 修正：行走捐=捐步数做公益，不是捐公益币。链路取自 XQuickEnergy 真实实现：
        // queryWalkStep → walkDonateSignInfo → home(取 donateToken/activityId) → exchange(捐出步数)。
        // v4.7.3 修复：①DK 只在 exchange 明确成功后写（旧版在 query 回包无条件写→永久早退）。
        //   ②步数多候选：produceQuantity / canDonateStep / availableStep / dailyStep 等递归取值。
        //   ③donateToken/activityId 多候选递归取值，兼容 iOS 回包结构差异。
        //   ④CLAIM 改为"捐赠成功后+1"（旧版发包即+1，虚报领奖数）。
        return @"var DK='__afeg_v474_walk_'+new Date().toISOString().slice(0,10);"
               @"try{if(localStorage.getItem(DK)){SAVE({act:0,claim:0,memo:'今日已捐步(成功)',fin:1});STOP=1;return;}}catch(e){}"
               @"var FEAT=['DAILY_STEPS_RANK_V2','STEP_BATTLE','CLUB_HOME_CARD','NEW_HOME_PAGE_STATIC','CLOUD_SDK_AUTH','STAY_ON_COMPLETE','EXTRA_TREASURE_BOX','NEW_HOME_PAGE_STATIC','SUPPORT_AI','SUPPORT_TAB3','SUPPORT_FLYRABBIT','PROP','PROPV2','ASIAN_GAMES'];"
               @"push('alipay.antsports.walk.user.queryWalkStep',[{chInfo:'chInfo_ch_appcenter__chsub_9patch',clientOS:'android',features:FEAT,timeZone:'Asia/Shanghai'}],function(r){"
               @"var dg='';try{dg=JSON.stringify(r).slice(0,260);}catch(e){dg=String(r).slice(0,120);}"
               @"var steps=Number(first(r,'produceQuantity',0)||first(r,'canDonateStep',0)||first(r,'availableStep',0)||first(r,'canDonateQuantity',0)||first(r,'produceStep',0)||0);"
               @"if(!(steps>0)&&r&&r.dailyStepModel)steps=Number(first(r.dailyStepModel,'produceQuantity',0)||first(r.dailyStepModel,'stepCount',0)||first(r.dailyStepModel,'consumeQuantity',0)||0);"
               @"if(!(steps>0)){ABORT('无可捐步数 steps=0 回包:'+dg);return;}"
               @"push('alipay.charity.mobile.donate.walk.walkDonateSignInfo',[{needDonateAction:false,source:'walkDonateHome',steps:steps,timezoneId:'Asia/Shanghai'}]);"
               @"push('alipay.charity.mobile.donate.walk.home',[{module:'3',steps:steps,timezoneId:'Asia/Shanghai'}],function(h){"
               @"var hg='';try{hg=JSON.stringify(h).slice(0,200);}catch(e){}"
               @"var token=first(h,'donateToken','')||first(h,'token','');"
               @"var act=first(h,'activityId','')||first(h,'actId','');"
               @"var exf=first(h,'exchangeFlag',null);"
               @"if(!token||!act){ABORT('无token/act 回包:'+hg);return;}"
               @"push('alipay.charity.mobile.donate.walk.exchange',[{actId:act,count:steps,donateToken:token,timezoneId:'Asia/Shanghai',ver:0}],function(dr){"
               @"var ok=dr&&(first(dr,'isSuccess',false)===true||first(dr,'success',false)===true||first(dr,'resultCode','')==='SUCCESS');"
               @"if(ok){CLAIM++;try{localStorage.setItem(DK,'1');}catch(e){}}"
               @"else SAVE({act:ACT,claim:CLAIM,memo:'捐步exchange回包未确认成功',fin:1});});"
               @"});"
               @"});";
    }
    // v4.7.6：补齐果园4项真实领奖动作链（此前 AFExtActionBody 对果园返回空串→只探活不领奖）。
    // 接口与参数取自 XQuickEnergy AntOrchardRpcCall + v3.3.28 反编译端点表。
    if ([mid isEqualToString:@"orchard"]) {
        // 果园增强：orchardListTask 查任务 → TRIGGER/ADD_HOME 类 finishTask 完成 → triggerTbTask 领已完成奖。
        return @"var V='0.1.2411251623.29',S='ch_appcenter__chsub_9patch';"
               @"push('com.alipay.antfarm.orchardListTask',[{plantHiddenMMC:'false',requestType:'NORMAL',sceneCode:'ORCHARD',source:S,version:V}],function(r){"
               @"var sts=walk(r,'taskStatus',[],0),tids=walk(r,'taskId',[],0),scs=walk(r,'sceneCode',[],0),acts=walk(r,'actionType',[],0),plts=walk(r,'taskPlantType',[],0);"
               @"for(var i=0;i<tids.length;i++){var tid=tids[i];if(typeof tid!=='string'||!tid)continue;"
               @"var st=String(sts[i]||''),ac=String(acts[i]||''),sc=String(scs[i]||'ORCHARD');"
               @"if(st==='TODO'&&(ac==='TRIGGER'||ac==='ADD_HOME'||ac==='PUSH_SUBSCRIBE')){push('com.alipay.antiep.finishTask',[{outBizNo:UID+'_'+Date.now()+'_'+i,requestType:'NORMAL',sceneCode:sc,source:S,taskType:tid,userId:UID,version:V}]);}"
               @"if(st==='FINISHED'){push('com.alipay.antfarm.triggerTbTask',[{requestType:'NORMAL',sceneCode:'ORCHARD',source:S,taskId:tid,taskPlantType:String(plts[i]||''),version:V}],function(d){if(okr(d))CLAIM++;});}"
               @"}"
               @"});"
               // v4.7.7 换种子：orchardSeedList → 选一个与当前不同的 seedCode → orchardSelectSeed（v3.3.28 反编译）
               @"push('com.alipay.antfarm.orchardSeedList',[{from:'SEED_LIST',page:0}],function(r){"
               @"var cur=first(r,'currentSeedCode',''),codes=strs(r,'seedCode',6),pick='';"
               @"for(var i=0;i<codes.length;i++){if(codes[i]&&codes[i]!==cur){pick=codes[i];break;}}"
               @"if(pick){push('com.alipay.antfarm.orchardSelectSeed',[{supplyUpgrade:false,seedCode:pick}],function(d){if(okr(d))CLAIM++;});}"
               @"});";
    }
    if ([mid isEqualToString:@"orchardsign"]) {
        // 果园签到：orchardListTask 查 signTaskInfo.currentSignItem.signed → 未签则 orchardSign。
        return @"var V='0.1.2411251623.29',S='ch_appcenter__chsub_9patch';"
               @"push('com.alipay.antfarm.orchardListTask',[{plantHiddenMMC:'false',requestType:'NORMAL',sceneCode:'ORCHARD',source:S,version:V}],function(r){"
               @"var signed=first(r,'signed',null);"
               @"if(signed===false||signed===0||signed==='false'||signed==='0'){"
               @"push('com.alipay.antfarm.orchardSign',[{requestType:'NORMAL',sceneCode:'ORCHARD',signScene:'ANTFARM_ORCHARD_SIGN_V2',source:S,version:V}],function(d){if(okr(d))CLAIM++;});}"
               @"});";
    }
    if ([mid isEqualToString:@"orchardfert"]) {
        // 果园领肥料包：extraInfoGet 查 fertilizerPacket.status=='todayFertilizerWaitTake' → extraInfoSet 领取。
        return @"var V='0.1.2411251623.29',S='ch_appcenter__chsub_9patch';"
               @"push('com.alipay.antorchard.extraInfoGet',[{from:'entry',requestType:'NORMAL',sceneCode:'FUGUO',source:S,version:V}],function(r){"
               @"var st=first(r,'status','');"
               @"if(String(st).indexOf('todayFertilizerWaitTake')>=0){"
               @"push('com.alipay.antorchard.extraInfoSet',[{bizCode:'fertilizerPacket',bizParam:{action:'queryCollectFertilizerPacket'},requestType:'NORMAL',sceneCode:'ORCHARD',source:S,version:V}],function(d){if(okr(d))CLAIM++;});}"
               @"});";
    }
    if ([mid isEqualToString:@"orcharddraw"]) {
        // 果园抽奖（七日礼包）：orchardIndex 查 lotteryPlusInfo.userEverydayGiftItems 未 received 的 → drawLottery。
        return @"var V='0.1.2411251623.29',S='ch_appcenter__chsub_9patch';"
               @"push('com.alipay.antfarm.orchardIndex',[{inHomepage:'true',requestType:'NORMAL',sceneCode:'ORCHARD',source:S,version:V}],function(r){"
               @"var rcs=walk(r,'received',[],0),need=false;"
               @"for(var i=0;i<rcs.length;i++){if(rcs[i]===false||rcs[i]===0||rcs[i]==='false'){need=true;break;}}"
               @"if(need){push('com.alipay.antorchard.drawLottery',[{lotteryScene:'receiveLotteryPlus',requestType:'NORMAL',sceneCode:'ORCHARD',source:S,version:V}],function(d){if(okr(d))CLAIM++;});}"
               @"});";
    }
    if ([mid isEqualToString:@"sesame"]) {
        // v4.7.7 芝麻会员：取自 v3.3.28 AFXExtJSSesame —— 炼金术(queryHome→alchemy→claimAward) + 积分宝箱(queryTreasureBox→openTreasureBox)。
        return @"var P='com.antgroup.zmxy.zmmemberop.biz.rpc.';"
               @"push(P+'AlchemyRpcManager.queryHome',[{}],function(){"
               @"push(P+'AlchemyRpcManager.alchemy',[{outerNewHand:false}]);"
               @"push(P+'AlchemyRpcManager.claimAward',[{}],function(d){if(okr(d))CLAIM++;});"
               @"push(P+'PointHomeRpcManager.queryTreasureBox',[{}],function(r2){"
               @"var cd=first(r2,'countdownSeconds',0);"
               @"if(!cd||Number(cd)<=0){push(P+'PointHomeRpcManager.openTreasureBox',[{}],function(d){if(okr(d))CLAIM++;});}"
               @"});"
               @"});";
    }
    // ===== v4.7.27 移植 Sesame-GR 的 6 个完整动作链 =====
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
        // 古树保护（杭州330100）：首页→区县详情→项目详情→认养保护
        return @"push('alipay.greenmatrix.rpc.h5.ancienttree.homePage',[{cityCode:'330100',selectCityCode:'330100',source:'antforesthome'}],function(r){"
               @"var dcs=strs(r,'districtCode',10);for(var i=0;i<dcs.length&&i<6;i++)(function(dc){"
               @"push('alipay.greenmatrix.rpc.h5.ancienttree.districtDetail',[{districtCode:dc,source:'antforesthome'}],function(r2){"
               @"var pids=strs(r2,'projectId',5);for(var j=0;j<pids.length&&j<3;j++)(function(pid){"
               @"push('alipay.greenmatrix.rpc.h5.ancienttree.projectDetail',[{ancientTreeProjectId:pid,channel:'ONLINE',cityCode:'330100',source:'ancientreethome'}],function(r3){"
               @"var acts=strs(r3,'activityId',3);for(var k=0;k<acts.length;k++)(function(aid){"
               @"push('alipay.greenmatrix.rpc.h5.ancienttree.protect',[{ancientTreeActivityId:aid,ancientTreeProjectId:pid,cityCode:'330100',source:'ancientreethome'}],function(d){if(okr(d))CLAIM++;});})(acts[k]);"
               @"});})(pids[j]);"
               @"});})(dcs[i]);"
               @"});";
    }
    // ===== v4.7.29 · 4仓库盘点 A 级 13 项完整动作链 =====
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
    // ===== v4.7.31 · 他人 v4.1.2 dylib 完整模板落地的 2 项自给自足动作链 =====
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
    if ([mid isEqualToString:@"aikitchen"]) {
        // 小鸡大厨·风味季：enterAiKitchen 取 seasonId+食材 → 取库存前3种 cookAiKitchen 做菜 → AI厨房任务 finish+领奖。seasonId 动态提取，换季通用。
        return @"var SC='ANTFARM',SRC='aikitchen_daily',MAX=8;push('com.alipay.antfarm.enterAiKitchen',[{requestType:'RPC',sceneCode:'ANTFARM',source:SRC}],function(k){var sid=first(k,'seasonId','AIKitchenSeasonOne');var ing=walk(k,'ingredientList',[],0),ids=[];for(var i=0;i<ing.length;i++){var it=ing[i];if(it&&it.count>0&&it.ingredientId)ids.push(it.ingredientId);}var made=0;function cook(){if(made>=MAX||ids.length<3){task();return;}var trio=ids.slice(0,3);push('com.alipay.antfarm.cookAiKitchen',[{ingredientIds:trio,requestType:'RPC',sceneCode:'ANTFARM',seasonId:String(sid),source:SRC}],function(d){if(okr(d)){CLAIM++;made++;ids=ids.slice(3);setTimeout(cook,GAP);}else task();});}function task(){push('com.alipay.antfarm.listFarmTask',[{requestType:'NORMAL',sceneCode:'ANTFARM',signSceneCode:'',source:'H5',taskSceneCode:'ANTFARM_AI_KITCHEN_TASK',topTask:''}],function(r){var list=first(r,'farmTaskList',[]);if(!list||!list.length){done();return;}for(var i=0;i<list.length;i++)(function(t){var st=String(first(t,'taskStatus','')||'');var tt=first(t,'taskType','')||first(t,'taskId','');var bk=first(t,'bizKey','')||tt;var lim=Number(first(t,'rightsTimesLimit',0))||0,got=Number(first(t,'rightsTimes',0))||0;var aw=Number(first(t,'canReceiveAwardCount',first(t,'awardCount',1)))||1;if(st==='FINISHED'||st==='TO_RECEIVE'){push('com.alipay.antieptask.receiveTaskAwardantfarm',[{awardCountForReceive:aw,ignoreLimit:true,requestType:'RPC',sceneCode:'ANTFARM_AI_KITCHEN_TASK',source:'antfarm',taskType:String(tt)}],function(d){if(okr(d))CLAIM++;});}else if(st==='TODO'&&lim>got){var ob=UID+'_'+Date.now();push('com.alipay.antieptask.finishTaskantfarm',[{bizKey:String(bk),outBizNo:ob,requestType:'NORMAL',sceneCode:'ANTFARM_AI_KITCHEN_TASK',source:SRC,taskSceneCode:'ANTFARM_AI_KITCHEN_TASK',taskType:String(tt),userId:UID}],function(d){if(okr(d)){CLAIM++;push('com.alipay.antieptask.receiveTaskAwardantfarm',[{awardCountForReceive:aw,ignoreLimit:true,requestType:'RPC',sceneCode:'ANTFARM_AI_KITCHEN_TASK',source:'antfarm',taskType:String(tt)}],function(x){if(okr(x))CLAIM++;});}});}})(list[i]);});}cook();});";
    }
    if ([mid isEqualToString:@"harvestegg"]) {
        // 收爱心鸡蛋：enterFarm 取 farmId/爱心值，有可收则 harvestProduce。
        return @"push('com.alipay.antfarm.enterFarm',[{queryLastRecordNum:true,recall:false,requestType:'NORMAL',sceneCode:'ANTFARM',source:'H5',userId:UID}],function(r){var fid=first(r,'farmId','')||first(r,'currentFarmId','');var bs=Number(first(r,'benevolenceScore',0))||0;if(fid&&bs>=1){push('com.alipay.antfarm.harvestProduce',[{canMock:true,farmId:String(fid),giftType:'',requestType:'NORMAL',sceneCode:'ANTFARM',source:'H5',version:'1.8.2302070202.46'}],function(d){if(okr(d))CLAIM++;});}});";
    }
    if ([mid isEqualToString:@"chickendiary"]) {
        // 小鸡日记贴贴：queryChickenDiaryList 遍历未读日记，逐条 queryChickenDiary。
        return @"push('com.alipay.antfarm.queryChickenDiaryList',[{requestType:'NORMAL',sceneCode:'DIARY',source:'antfarm_icon'}],function(r){var list=walk(r,'chickenDiaryBriefList',[],0);for(var i=0;i<list.length;i++)(function(it){if(it&&it.read===false){var ds=first(it,'dateStr','');if(ds){push('com.alipay.antfarm.queryChickenDiary',[{queryDayStr:String(ds),requestType:'NORMAL',sceneCode:'DIARY',source:'antfarm_icon'}],function(d){if(okr(d))CLAIM++;});}}})(list[i]);});";
    }
    if ([mid isEqualToString:@"drawmachine"]) {
        // 装扮抽抽乐：queryLoveCabin → queryDrawMachineActivity → drawMachine 两个场景。
        return @"push('com.alipay.antfarm.queryLoveCabin',[{requestType:'RPC',sceneCode:'ANTFARM',source:'LOVECABIN',userId:UID}],function(r){if(!okr(r))return;push('com.alipay.antfarm.queryDrawMachineActivity',[{otherScenes:['ipDrawMachine'],requestType:'RPC',scene:'dailyDrawMachine',sceneCode:'ANTFARM',source:'H5'}],function(q){push('com.alipay.antfarm.drawMachine',[{requestType:'RPC',scene:'dailyDrawMachine',sceneCode:'ANTFARM',source:'H5'}],function(d){if(okr(d))CLAIM++;});var others=walk(q,'otherDrawMachineActivityIds',[],0);if(others.length){push('com.alipay.antfarm.drawMachine',[{requestType:'RPC',scene:'ipDrawMachine',sceneCode:'ANTFARM',source:'H5'}],function(d){if(okr(d))CLAIM++;});}});});";
    }
    return @"";
}

// v4.7.2 修复要点（解决"检测全有效但动作全发包0"）：
//  1) 进度同时写 localStorage + window：H5 页面跳转会销毁 window，但同源 localStorage 跨页面保留，
//     原生读取时优先读 localStorage，不再因页面跳走而读到 NONE。
//  2) 每发出一个包就立即 SAVE 一次（ACT++ 在发包时而非回包时），即使动作链被中途打断，
//     也能如实反映"已发包N"，消除"发包0"假象，并能从 op/memo 看出卡在哪一步。
//  3) getResponse 统一为 true，无论业务方是否要回包，callback 都会触发并推动队列，避免队列卡死。
//  4) GAP 从 1200ms 降到 350ms：领奖励流程会连续跳转 H5，缩短间隔让动作链在页面存活期内尽量多发。
//  5) body 里的早退分支（今日已捐/无可捐步数等）改用 SAVE 写入 fin 标记。
static NSString *AFExtActionScript(NSString *mid, NSString *uid, NSString *appName) {
    NSString *body = AFExtActionBody(mid);
    if (!body.length) return nil;
    NSString *rk = [NSString stringWithFormat:@"__afextActions_%@", mid];
    NSMutableString *js = [NSMutableString stringWithString:@"(function(){try{"];
    [js appendFormat:@"var RKEY='%@',B=window.AlipayJSBridge,MEMO='',STOP=0;"
        @"function SAVE(o){o=o||{};if(MEMO&&!o.memo)o.memo=MEMO;var s=JSON.stringify(o);try{localStorage.setItem(RKEY,s);}catch(e){}try{window[RKEY]=s;}catch(e){}};"
        @"function ABORT(m){MEMO=String(m||'').slice(0,150);STOP=1;SAVE({act:ACT,claim:CLAIM,q:IDX,fin:1});}"
        @"if(!B||!B.call){SAVE({act:0,claim:0,memo:'页面无AlipayJSBridge',fin:1});return;}"
        @"var H={source:'chInfo_ch_appcenter__chsub_9patch','ags-source':'chInfo_ch_appcenter__chsub_9patch'};"
        @"var UID='%@',AFAPP='%@';", rk, uid ?: @"", appName ?: @"antfarm"];
    [js appendString:@"var Q=[],IDX=0,GAP=350,ACT=0,CLAIM=0,DONE=0;"];
    [js appendString:@"function walk(o,key,out,d){if(o==null||d>6)return out;if(Object.prototype.toString.call(o)==='[object Array]'){for(var i=0;i<o.length;i++)walk(o[i],key,out,d+1);return out;}if(typeof o!=='object')return out;for(var k in o){if(!Object.prototype.hasOwnProperty.call(o,k))continue;if(k===key)out.push(o[k]);walk(o[k],key,out,d+1);}return out;}"];
    [js appendString:@"function first(o,key,def){var a=walk(o,key,[],0);return a.length?a[0]:def;}"];
    [js appendString:@"function strs(o,key,lim){var a=walk(o,key,[],0),r=[],seen={};for(var i=0;i<a.length;i++){var v=a[i];if(typeof v!=='string'||!v||v.length>120)continue;if(seen[v])continue;seen[v]=1;r.push(v);if(lim&&r.length>=lim)break;}return r;}"];
    // v4.7.6：果园领奖回包判定（resultCode 100/SUCCESS 或 success=true，宽松兜底有数据字段）。
    [js appendString:@"function okr(x){if(!x||typeof x!=='object')return false;var rc=String(first(x,'resultCode',''));if(rc==='100'||rc==='SUCCESS'||first(x,'success',false)===true)return true;try{return Object.keys(x).length>0;}catch(e){return false;}};"];
    [js appendString:@"function push(op,req,cb){Q.push({op:op,req:req,cb:cb});}"];
    [js appendString:@"function done(){DONE=1;SAVE({act:ACT,claim:CLAIM,q:IDX,fin:1});}"];
    // 发包前 ACT++ 并即时落盘；getResponse 统一 true 保证 callback 触发推动队列；回包后再记一次领奖数。
    [js appendString:@"function next(){if(IDX>=Q.length){done();return;}var t=Q[IDX++];ACT++;SAVE({act:ACT,claim:CLAIM,q:IDX,op:t.op,run:1});try{B.call('rpc',{operationType:t.op,showError:false,showLoading:false,headers:H,requestData:t.req,appName:AFAPP,getResponse:true},function(r){if(t.cb){try{t.cb(r);}catch(e){MEMO='cb异常:'+String(e&&e.message);}}if(STOP){done();return;}SAVE({act:ACT,claim:CLAIM,q:IDX,run:1});if(IDX<Q.length)setTimeout(next,GAP);else done();});}catch(e){MEMO='发包异常:'+String(e&&e.message);SAVE({act:ACT,claim:CLAIM,q:IDX,fin:1});STOP=1;}}"];
    [js appendString:@"function run(){SAVE({act:0,claim:0,q:0,run:1});if(Q.length)setTimeout(next,0);else done();}"];
    [js appendString:body];
    [js appendString:@"run();}catch(e){SAVE({act:0,claim:0,memo:'脚本异常:'+String(e&&e.message),fin:1});}})()"];
    return js;
}

- (void)flushMessageForModule:(NSString *)mid bridge:(id)bridge url:(NSString *)url {
    NSString *op = AFExtOperation(mid);
    if (!op.length) return;

    NSString *req = AFExtRequestData(mid);
    NSString *appName = AFExtAppName(mid);
    // v4.4.0：改用 JS 注入，借前端 window.AlipayJSBridge.call 发包（与 v3.3.28 同通道），
    // 回包走前端 JS callback，写入 window.__afextResult_<mid>，随后由原生读取判定。
    // 结果键用 mid 做后缀，避免多模块并发互相覆盖。
    NSString *resultKey = [NSString stringWithFormat:@"__afextResult_%@", mid];
    // v4.5.0 判定修复：v3.3.28 逆向证实——多数业务 op 的回包是"纯业务结构"（递归取字段），
    // 并没有 success/resultCode 标志。旧逻辑只认 success===true，会把这类成功回包误判为失败
    // （典型：loanpromo 的 signin.query 回包只有 signed/todaySigned 字段）。
    // 新判定：只要前端 callback 被触发且拿到非空对象/数组，即视为"该 op 在当前页面可用"（回包有效）；
    // 仅当明确失败标志（success===false / resultCode 为 FAIL/ERROR 类）时才判失败。
    // v4.5.0：loanpromo 的 query 回包未签到时补发 signin.trigger（v3.3.28 反编译证实的真实两步逻辑）。
    // 其余模块 follow 为空串。变量 res/B/H/memo 均在 callback 作用域内可用。
    NSString *follow = @"";
    if ([mid isEqualToString:@"loanpromo"]) {
        follow = @"(function(){try{var sg=null;(function w(o,d){if(!o||typeof o!=='object'||d>6)return;"
                  @"for(var k in o){if(k==='signed'||k==='todaySigned'||k==='signStatus'){sg=o[k];return;}"
                  @"if(typeof o[k]==='object')w(o[k],d+1);}})(res,0);"
                  @"if(sg===false||sg===0||sg==='false'){"
                  @"B.call('rpc',{operationType:'com.alipay.loanpromoweb.promo.signin.trigger',showError:false,"
                  @"showLoading:false,headers:H,requestData:[{}],appName:'loanpromoweb',getResponse:false},function(){});"
                  @"memo=(memo?memo+' · ':'')+'已补发signin.trigger';}}catch(e){}})();";
    }
    NSString *js = [NSString stringWithFormat:
        @"(function(){try{var B=window.AlipayJSBridge;if(!B||!B.call){window.%@='NOBRIDGE';return;}"
        @"var H={source:'chInfo_ch_appcenter__chsub_9patch','ags-source':'chInfo_ch_appcenter__chsub_9patch'};"
        @"function _cnt(o){try{if(o==null)return 0;if(Array.isArray(o))return o.length;if(typeof o==='object')return Object.keys(o).length;return 0;}catch(e){return 0;}}"
        @"function _bad(c){c=String(c||'');return c==='FAIL'||c==='FAILURE'||c==='ERROR'||c==='FAILED';}"
        @"B.call('rpc',{operationType:'%@',showError:false,showLoading:false,headers:H,requestData:[%@],appName:'%@',getResponse:true},function(res){try{"
        @"var ok=false,memo='';"
        @"if(res!=null&&typeof res==='object'){"
        @"if(res.success===true||String(res.resultCode||'')==='SUCCESS'){ok=true;}"
        @"else if(res.success===false||_bad(res.resultCode)||_bad(res.resultStatus)){ok=false;}"
        @"else{ok=_cnt(res)>0;}"
        @"memo=(res.memo||res.resultMemo||res.resultCode||'')||'';"
        @"}else if(typeof res==='string'&&res){ok=true;memo=String(res).slice(0,40);}"
        @"%@"
        @"window.%@=JSON.stringify({ok:ok,memo:String(memo).slice(0,120)});"
        @"}catch(e){window.%@='CBERR:'+(e&&e.message);}});window.%@='SENT';}catch(e){window.%@='ERR:'+(e&&e.message);}})()",
        resultKey, op, req, appName, follow, resultKey, resultKey, resultKey, resultKey];

    SEL evalSel = @selector(evaluateJavaScript:completionHandler:);
    id target = AFExtFindEvalTarget(bridge);
    if (!target || ![target respondsToSelector:evalSel]) {
        // v4.7.5：未进入对应容器属常态，静默跳过，不再刷日志
        return;
    }

    void (^inject)(void) = ^{
        @try {
            ((void (*)(id, SEL, NSString *, void (^)(id, NSError *)))objc_msgSend)(target, evalSel, js, nil);
        } @catch (NSException *e) {}
    };
    if ([NSThread isMainThread]) inject(); else dispatch_async(dispatch_get_main_queue(), inject);

    // 记账
    NSInteger cnt = [self.dayCount[mid] integerValue] + 1;
    self.dayCount[mid] = @(cnt);
    [self saveCounter:mid prefix:kAFExtDayPrefix value:cnt];
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    self.lastRun[mid] = @(now);
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    [d setDouble:now forKey:[self counterKeyForModule:mid prefix:kAFExtCooldownPrefix]];

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        // 读回包结果：evaluateJavaScript 读 window.<resultKey>。
        // v4.4.0 判定原则：每种情况都给出明确结论（成功/失败），不再留"待判定"死循环。
        NSString *readJs = [NSString stringWithFormat:@"(function(){try{return window.%@||'PENDING';}catch(e){return 'ERR';}})()", resultKey];
        @try {
            ((void (*)(id, SEL, NSString *, void (^)(id, NSError *)))objc_msgSend)(target, evalSel, readJs, ^(id result, NSError *error) {
                BOOL ok = NO;
                NSString *memo = @"";
                NSString *raw = (error || !result) ? @"ERR" : [NSString stringWithFormat:@"%@", result];
                if ([raw hasPrefix:@"{"]) {
                    // JS callback 已写入结果 JSON
                    NSData *jd = [raw dataUsingEncoding:NSUTF8StringEncoding];
                    NSDictionary *jo = [NSJSONSerialization JSONObjectWithData:jd options:0 error:nil];
                    if ([jo isKindOfClass:NSDictionary.class]) {
                        ok = [jo[@"ok"] boolValue];
                        memo = jo[@"memo"] ?: @"";
                    }
                } else if ([raw isEqualToString:@"SENT"] || [raw isEqualToString:@"PENDING"]) {
                    memo = @"前端回调未返回（该op在当前页面上下文不可用或回包未触发）";
                } else if ([raw isEqualToString:@"NOBRIDGE"]) {
                    memo = @"页面无AlipayJSBridge";
                } else {
                    memo = [NSString stringWithFormat:@"JS异常:%@", [raw substringToIndex:MIN((NSUInteger)40, raw.length)]];
                }
                // v4.7.22: 页面上下文不可用（回调未触发/无Bridge/JS异常）不算模块失败——
                // 检测包发出时用户可能不在该模块对应页面，回包自然拿不到。静默跳过，
                // 不计 failCount、不刷异常日志，避免"不在对应页面"被误报成"连续N次回包失败"。
                // 只有真正拿到 JSON 回包（hasPrefix "{"，即前端 callback 已写入结果）才参与成败判定。
                BOOL ctxUnavailable = ![raw hasPrefix:@"{"];
                // v4.7.55：诊断日志已精简移除；成功由动作结果给出完成提示，异常见下方分支。
                // v4.7.5：成功静默（不再逐条刷"回包成功✓"），只在失败时给明确异常提示
                if (!ctxUnavailable) {
                    [weakSelf observeOperationType:op success:ok];
                    if (!ok) {
                        [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
                            @"⚠️ 扩展异常·%@ · 检测回包失败✗（%@）", AFExtTitle(mid),
                            memo.length ? memo : @"无有效回包"]];
                    }
                }

                // v4.7.2：query 判定成功后，额外注入 v3.3.28 完整动作链（做任务→领奖→签到→收能量）。
                // 动作链进度实时写 localStorage + window；读取提前到 12 秒，降低被领奖励流程跳转销毁的概率。
                if (ok) {
                    NSString *uid = [AntForestManager sharedInstance].myUserId ?: @"";
                    NSString *actionJs = AFExtActionScript(mid, uid, AFExtAppName(mid));
                    if (actionJs.length) {
                        // 注入前先清掉上一轮残留（localStorage + window），避免旧进度污染本轮统计
                        @try {
                            NSString *clrOld = [NSString stringWithFormat:
                                @"(function(){try{localStorage.removeItem('__afextActions_%@');delete window.__afextActions_%@;}catch(e){}})()", mid, mid];
                            ((void (*)(id, SEL, NSString *, void (^)(id, NSError *)))objc_msgSend)(target, evalSel, clrOld, nil);
                        } @catch (NSException *e) {}
                        @try {
                            ((void (*)(id, SEL, NSString *, void (^)(id, NSError *)))objc_msgSend)(target, evalSel, actionJs, nil);
                        } @catch (NSException *e) {}
                        // v4.7.2：30s→12s 读取，动作链 GAP 已降到 350ms，12 秒足够跑完一轮；
                        // 且进度存 localStorage，即便领奖励流程跳转页面，原生读时仍可取回已发包数。
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(12.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                            [weakSelf readActionResultForModule:mid target:target];
                        });
                    }
                }
                // 清理，便于下轮重新判定
                @try {
                    NSString *clr = [NSString stringWithFormat:@"(function(){try{delete window.%@;}catch(e){}})()", resultKey];
                    ((void (*)(id, SEL, NSString *, void (^)(id, NSError *)))objc_msgSend)(target, evalSel, clr, nil);
                } @catch (NSException *e) {}
            });
        } @catch (NSException *e) {
            [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
                @"⚠️ 扩展异常·%@ · 回包失败（读取WebView异常）", AFExtTitle(mid)]];
        }
    });

    // v4.7.5：成功发包为常态，静默不再逐条记日志（异常仍由检测/动作/熔断分支提示）
}

// v4.7.2：延迟读取动作链执行结果。优先读 localStorage（页面跳转后仍在），window 作兜底。
// 记录实际发包数/领奖数/最后发包 op/早退原因，即使动作链被页面跳转打断也能如实反映进度。
- (void)readActionResultForModule:(NSString *)mid target:(id)target {
    SEL evalSel = @selector(evaluateJavaScript:completionHandler:);
    if (!target || ![target respondsToSelector:evalSel]) return;
    NSString *rk = [NSString stringWithFormat:@"__afextActions_%@", mid];
    // 优先 localStorage，其次 window；同源 localStorage 跨 H5 导航保留。
    NSString *readJs = [NSString stringWithFormat:
        @"(function(){try{var s=localStorage.getItem('%@');if(s)return s;return window.%@||'NONE';}catch(e){try{return window.%@||'NONE';}catch(_){return 'ERR';}}})()",
        rk, rk, rk];
    @try {
        ((void (*)(id, SEL, NSString *, void (^)(id, NSError *)))objc_msgSend)(target, evalSel, readJs, ^(id result, NSError *error) {
            NSString *raw = (error || !result) ? @"NONE" : [NSString stringWithFormat:@"%@", result];
            NSInteger act = 0, claim = 0;
            NSString *memo = @"", *lastOp = @"";
            BOOL fin = NO;
            if ([raw hasPrefix:@"{"]) {
                NSData *jd = [raw dataUsingEncoding:NSUTF8StringEncoding];
                NSDictionary *jo = [NSJSONSerialization JSONObjectWithData:jd options:0 error:nil];
                if ([jo isKindOfClass:NSDictionary.class]) {
                    act = [jo[@"act"] integerValue];
                    claim = [jo[@"claim"] integerValue];
                    memo = jo[@"memo"] ?: @"";
                    lastOp = jo[@"op"] ?: @"";
                    fin = [jo[@"fin"] boolValue];
                }
            }
            NSMutableString *detail = [NSMutableString string];
            [detail appendFormat:@"发包%ld / 领取动作%ld", (long)act, (long)claim];
            if (lastOp.length) [detail appendFormat:@" / 末包%@", lastOp];
            if (memo.length) [detail appendFormat:@" / %@", memo];
            // v4.7.5：普通模块成功静默；公益捐赠成功单独高亮（用户要求每次捐赠单独记日志）；
            // 只有真异常（NONE/JS异常/发包异常/cb异常/无可捐原因外的失败）才给 ⚠️ 提示。
            BOOL charity = [mid isEqualToString:@"eggsdonate"] || [mid isEqualToString:@"walkdonate"];
            BOOL orchard = [mid isEqualToString:@"orchard"] || [mid isEqualToString:@"orchardsign"] ||
                [mid isEqualToString:@"orchardfert"] || [mid isEqualToString:@"orcharddraw"];
            BOOL benignMemo = [memo rangeOfString:@"今日已捐"].location != NSNotFound;
            BOOL hardFail = [raw isEqualToString:@"NONE"] ||
                [memo rangeOfString:@"异常"].location != NSNotFound ||
                [memo rangeOfString:@"无AlipayJSBridge"].location != NSNotFound;
            // v4.7.7：扩展领奖成功统一提示（由 recordStage 归类为「✅ [扩展·第N项]」）。
            // 公益/果园用各自文案（recordStage 会识别），其余普通模块用「扩展领奖·」；均只在 claim>0 时提示。
            // v4.7.63: 公益捐赠(捐蛋/捐步)结果独立成行 + 每天每状态节流一次。
            //   此前成功走"✅ 公益捐赠成功·"会被 recordStage(④ 扩展领奖归类)合并进 ⟳[扩展领奖] 行，
            //   用户看不到独立日志；未成功状态(今日已捐/无可捐/步数不足)则完全静默，无法判断成败。
            //   新前缀 🎗️/⏭/⏳ 不在 afClaimCategoryForStage 与 eventMarks 中，会独立成行输出。
            if (charity) {
                NSString *afCharName = [mid isEqualToString:@"eggsdonate"] ? @"捐蛋" : @"捐步";
                NSString *afState = nil;
                NSString *afLine = nil;
                if (claim > 0 && !hardFail) {
                    afState = @"ok";
                    afLine = [NSString stringWithFormat:@"🎗️ %@成功·今日已捐出（%@）", afCharName, detail];
                } else if (hardFail) {
                    afState = @"err";
                    afLine = [NSString stringWithFormat:@"⚠️ %@异常·动作链未完成（%@）", afCharName, detail];
                } else if (benignMemo) {
                    afState = @"done";
                    afLine = [NSString stringWithFormat:@"⏭ %@·今日已捐过（本地去重标记·本轮发包%ld·跨天恢复；%@）", afCharName, (long)act, detail];
                } else if ([memo rangeOfString:@"无可捐"].location != NSNotFound ||
                           [memo rangeOfString:@"steps=0"].location != NSNotFound ||
                           [memo rangeOfString:@"未达标"].location != NSNotFound ||
                           [memo rangeOfString:@"未确认成功"].location != NSNotFound) {
                    afState = @"wait";
                    // v4.7.66: 捐步"步数未达标"退还本次检测包额度——查询包不再永久耗额度，
                    //   保证步数达标那一刻一定有额度可捐（与捐蛋同源问题的根治）。
                    if ([mid isEqualToString:@"walkdonate"]) {
                        NSInteger afRefund = MAX(0, [self.dayCount[mid] integerValue] - 1);
                        self.dayCount[mid] = @(afRefund);
                        [self saveCounter:mid prefix:kAFExtDayPrefix value:afRefund];
                    }
                    NSString *afWhy = [mid isEqualToString:@"walkdonate"] ? @"待步数达标，达标后自动捐" : @"无可捐活动";
                    afLine = [NSString stringWithFormat:@"⏳ %@·今日暂未捐出（%@）", afCharName, afWhy];
                }
                if (afState && afLine) {
                    NSUserDefaults *afCD = NSUserDefaults.standardUserDefaults;
                    NSString *afCK = [NSString stringWithFormat:@"afcharitylog_%@_%@_%@", mid, afState, getCurrentDateString()];
                    if (![afCD boolForKey:afCK]) {
                        [afCD setBool:YES forKey:afCK];
                        [afCD synchronize];
                        [[AntForestManager sharedInstance] recordStage:afLine];
                    }
                }
            } else if (claim > 0 && !hardFail) {
                NSString *tag = orchard ? @"果园领奖成功" : @"扩展领奖";
                [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
                    @"✅ %@·%@（%@）", tag, AFExtTitle(mid), detail]];
            } else if (hardFail) {
                [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
                    @"⚠️ 扩展异常·%@ · 动作链未完成（%@）", AFExtTitle(mid), detail]];
            } else if (!benignMemo && act == 0 && claim == 0) {
                [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
                    @"⚠️ 扩展异常·%@ · 本轮无动作（%@）", AFExtTitle(mid), detail]];
            }
            // v4.7.55：诊断日志已精简移除；成功由上方"✅ 公益捐赠成功"给出完成提示。
            // 其余（普通模块仅发包未领奖、公益"今日已捐/无可捐"正常去重）静默
            // 清理 window/localStorage，便于下一轮重新统计
            @try {
                NSString *clr = [NSString stringWithFormat:
                    @"(function(){try{delete window.%@;localStorage.removeItem('%@');}catch(e){}})()", rk, rk];
                ((void (*)(id, SEL, NSString *, void (^)(id, NSError *)))objc_msgSend)(target, evalSel, clr, nil);
            } @catch (NSException *e) {}
        });
    } @catch (NSException *e) {}
}

#pragma mark - 触发

- (void)runModule:(NSString *)mid {
    if (![self enabledForModule:mid]) return;
    if ([self isCircuitBrokenForModule:mid]) {
        [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
            @"⚠️ 扩展异常·%@ · 连续%ld次无有效回包，今日已熔断（可到面板关闭此模块）",
            AFExtTitle(mid), (long)kAFExtFailThreshold]];
        return;
    }
    // v4.7.54: 公益捐蛋每天实际最多1次(DK去重)，检测包无副作用；额度单独放宽到30，
    //   避免旧判定 bug 下 10 次在庄园页窗口外耗尽后今天彻底停摆。
    NSInteger afDayCap = ([mid isEqualToString:@"eggsdonate"] || [mid isEqualToString:@"walkdonate"]) ? 30 : kAFExtMaxPerDay;
    if ([self.dayCount[mid] integerValue] >= afDayCap) return;
    if (![self cooldownPassedForModule:mid]) return;

    id bridge = self.bridges[mid];
    NSString *url = self.urls[mid];
    if (!bridge) {
        // 兜底1：从 Manager 按模块取已绑定 bridge
        AntForestManager *m = [AntForestManager sharedInstance];
        if ([mid isEqualToString:@"orchard"]) { bridge = m.farmBridge; url = m.farmH5Url; }
        else if ([mid isEqualToString:@"neverland"]) { bridge = m.monopolyBridge; url = m.monopolyH5Url; }
        if (bridge && url.length) { self.bridges[mid] = bridge; self.urls[mid] = url; }
    }
    if (!bridge || !url.length) {
        // v4.1.0 兜底2：跨容器主动发包。RPC 走统一 handlerName="rpc" 原生网关，
        // 由 operationType + appName 决定业务，与当前 WebView 页面无关（与 Android 同通道）。
        // 复用森林首页 bridge 作为网关，让 8 项模块无需用户手动进入对应页面即可发包。
        // 有效性由回包自检 + 连续失败熔断负责筛选，无效模块自动停发，可按日志删除。
        AntForestManager *m = [AntForestManager sharedInstance];
        id anyBridge = m.jsBridge;
        if (anyBridge && [anyBridge respondsToSelector:@selector(_doFlushMessageQueue:url:)]) {
            bridge = anyBridge;
            url = [m effectiveUrlForBridge:anyBridge] ?: @"https://render.alipay.com/p/yuyan/180020010001247580/home.html";
        }
    }
    if (!bridge || !url.length) return; // 完全没有 bridge 时不发，避免无效请求触发风控

    [self flushMessageForModule:mid bridge:bridge url:url];
}

- (void)triggerForURL:(NSString *)url {
    if (!url.length) return;
    for (NSString *mid in [self moduleIdsForURL:url]) {
        [self runModule:mid];
    }
}

- (void)runAllRegisteredModules {
    // v4.1.0: 跨容器主动发包——遍历所有启用模块（runModule 内部有 jsBridge 网关兜底、
    // 冷却/每日上限/熔断/回包自检），不再要求必须先捕获专用容器 bridge。
    for (NSString *mid in AFExtModuleIds()) {
        [self runModule:mid];
    }
}

#pragma mark - 有效性自检

- (void)observeOperationType:(NSString *)operationType success:(BOOL)success {
    if (!operationType.length) return;
    // 找到匹配的模块
    NSString *hit = nil;
    for (NSString *mid in AFExtModuleIds()) {
        if ([operationType isEqualToString:AFExtOperation(mid)]) { hit = mid; break; }
    }
    if (!hit) return;

    // v4.3.0 功能检测日志：每次回包都写一条明确判定（前缀"扩展检测·"，便于过滤）
    AntForestManager *mgr = [AntForestManager sharedInstance];
    if (success) {
        NSInteger s = [self.successCount[hit] integerValue] + 1;
        self.successCount[hit] = @(s);
        self.failCount[hit] = @(0);
        [self saveCounter:hit prefix:kAFExtFailPrefix value:0];
        [self saveCounter:hit prefix:kAFExtSuccessPrefix value:s];   // v4.7.8：持久化累计有效
        // v4.7.5：成功静默，不再刷"回包成功✓"
    } else {
        NSInteger f = [self.failCount[hit] integerValue] + 1;
        self.failCount[hit] = @(f);
        [self saveCounter:hit prefix:kAFExtFailPrefix value:f];
        [mgr recordStage:[NSString stringWithFormat:
            @"⚠️ 扩展异常·%@ · 回包失败✗（连续 %ld/%ld 次，可能此功能在iOS不可用或参数需调整）",
            AFExtTitle(hit), (long)f, (long)kAFExtFailThreshold]];
        if (f >= kAFExtFailThreshold) {
            [mgr recordStage:[NSString stringWithFormat:
                @"⚠️ 扩展异常·%@ · 已熔断（连续%ld次无有效回包，可到面板关闭此模块）",
                AFExtTitle(hit), (long)f]];
        }
    }
}

#pragma mark - 汇总

- (NSString *)statusSummary {
    // v4.7.5：去掉冗长检测报告——全绿时只回一行"全部正常"，仅在有异常模块时列出异常项。
    NSMutableString *abnormal = [NSMutableString string];
    NSInteger total = 0, problem = 0;
    for (NSString *mid in AFExtModuleIds()) {
        if (![self enabledForModule:mid]) continue;
        total++;
        BOOL broken = [self isCircuitBrokenForModule:mid];
        NSInteger fails = [self.failCount[mid] integerValue];
        // v4.7.8：只认真实失败回包（failCount 达阈值=熔断）。旧版用 ok==0 && 发包>=阈值 推断，
        // 但 successCount 曾不持久化、跨天/重装归零，导致"连续0次失败"却报异常的自相矛盾误报。
        // v4.7.24: 清除历史误报残留的"幽灵失败计数"。
        //  v4.7.22 起, 只有真正拿到 JSON 回包且业务失败才累加 failCount;
        //  页面上下文不可达(不在对应H5页)已被 ctxUnavailable 静默跳过。
        //  但 loadCounters 启动时仍会把旧版持久化的 afext_fail_* (1~3) 读回内存,
        //  而清零只能靠成功回包——用户不在该页面时永远拿不到, 于是这个残留变成
        //  无法自愈的幽灵, 每次自检都误报"连续1次回包失败"(典型: 芝麻会员)。
        //  处理: 未达熔断阈值(fails 1~3)的计数视为历史误报, 清零内存+持久化, 不计异常。
        //  达阈值(>=4)的真熔断照常报错, 保证"有问题及时报"不被削弱。
        if (!broken && fails > 0 && fails < kAFExtFailThreshold) {
            self.failCount[mid] = @(0);
            [self saveCounter:mid prefix:kAFExtFailPrefix value:0];
            fails = 0;  // v4.7.25: 同步局部变量——v4.7.24漏改此处，导致下面仍用旧值误报
        }
        if (broken || fails > 0) {
            problem++;
            [abnormal appendFormat:@"\n  ⚠️ %@(%@)：连续%ld次回包失败%@", AFExtTitle(mid), mid,
                (long)fails, broken ? @"，今日已熔断，建议到面板关闭" : @""];
        }
    }
    if (problem == 0) {
        // v4.7.25 扩展心跳：全绿时给出各模块累计发包/有效回包计数，便于判断模块是否仍在干活。
        NSInteger afTotalDispatch = 0, afTotalEffect = 0;
        for (NSString *mid in AFExtModuleIds()) {
            if (![self enabledForModule:mid]) continue;
            afTotalDispatch += [self.dayCount[mid] integerValue];
            afTotalEffect += [self.successCount[mid] integerValue];
        }
        return [NSString stringWithFormat:@"扩展模块自检：%ld/%ld 全部正常 · 发包 %ld / 有效 %ld", (long)total, (long)total, (long)afTotalDispatch, (long)afTotalEffect];
    }
    return [NSString stringWithFormat:@"⚠️ 扩展模块自检：%ld/%ld 项异常%@", (long)problem, (long)total, abnormal];
}

- (void)resetCooldownForModule:(NSString *)moduleId {
    if (!moduleId.length) return;
    self.lastRun[moduleId] = @(0);
    self.failCount[moduleId] = @(0);
    [self saveCounter:moduleId prefix:kAFExtFailPrefix value:0];
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    [d removeObjectForKey:[self counterKeyForModule:moduleId prefix:kAFExtCooldownPrefix]];
}

#pragma mark - v4.1.0 面板数据接口

- (NSString *)detailForModule:(NSString *)mid {
    NSDictionary *m = @{
        @"dodo":       @"神奇物种：拉取 Dodo 日常任务列表并领取（需对应业务网关）",
        @"reading":    @"阅读森林：拉取任务中心页面并领取阅读奖励",
        @"antstall":   @"蚂蚁新村：拉取新村任务列表并自动处理",
        @"sports":     @"运动健康：拉取运动金币任务面板并领取",
        @"goldenbean": @"金豆：拉取金豆首页任务并领取",
        @"loanpromo":  @"消费金推广：拉取签到页并领取签到奖励",
        @"neverland":  @"保护地：拉取保护地基信息与巡护任务",
        @"orchard":    @"果园增强：拉取果园任务列表，完成待办任务并领取已完成奖励",
        // v4.5.0
        @"orchardsign":  @"果园签到：每日果园签到（ANTFARM_ORCHARD_SIGN_V2）",
        @"orchardfert":  @"果园领肥料包：查询并领取果园肥料包",
        @"orcharddraw":  @"果园抽奖：领取果园抽奖/加倍机会",
        @"memberforest": @"会员森林合种树：拉取合种树/区域树列表（查询类）",
        // v4.7.0 真实公益捐赠 —— 默认关闭，手动开启后每天最多捐一次
        @"eggsdonate":   @"捐蛋·公益（默认开）：庄园爱心蛋捐给公益项目，每次1颗、每天1次。真实公益行为，不可逆，请谨慎开启",
        @"walkdonate":   @"行走捐·公益（默认关）：把当日可捐步数捐给公益项目(捐步数换公益金)，每天1次。真实公益行为，不可逆，请谨慎开启",
        @"sesame":       @"芝麻会员：炼金术(alchemy→领奖)与积分宝箱(倒计时结束自动开箱)，取自 v3.3.28",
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
        // v4.7.31
        @"makesnack":    @"庄园做面包：读饲料库存、预留180g保底喂鸡，库存充裕时做少量面包/零食（消耗饲料，保守反风控）",
        @"supportagri":  @"助农抽奖：查果园助农索引，领周期阶段奖并用免费次数批量抽奖（消耗抽奖次数）",
        // v4.7.43
        @"aikitchen":    @"小鸡大厨·风味季：读季节ID与食材库存，用前3种食材做菜最多8次，并自动完成/领取AI厨房任务",
        @"harvestegg":   @"收爱心鸡蛋：进庄园读取可收农产品，一键收取爱心鸡蛋",
        @"chickendiary": @"小鸡日记贴贴：拉取日记列表，逐篇自动贴贴互动",
        @"drawmachine":  @"装扮抽抽乐：查小屋与抽奖活动，用免费次数抽取装扮",
    };
    return m[mid] ?: @"扩展模块";
}

- (void)setEnabled:(BOOL)enabled forModule:(NSString *)moduleId {
    if (!moduleId.length) return;
    NSString *key = [kAFExtEnablePrefix stringByAppendingString:moduleId];
    [NSUserDefaults.standardUserDefaults setBool:enabled forKey:key];
    [NSUserDefaults.standardUserDefaults synchronize];
    [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
        @"扩展·%@ · 已%@", AFExtTitle(moduleId), enabled ? @"开启" : @"关闭"]];
}

- (NSInteger)dayCountForModule:(NSString *)moduleId { return [self.dayCount[moduleId] integerValue]; }
- (NSInteger)successCountForModule:(NSString *)moduleId { return [self.successCount[moduleId] integerValue]; }

- (BOOL)hasCaptureForModule:(NSString *)moduleId {
    if (!moduleId.length) return NO;
    id b = self.bridges[moduleId];
    if (b) return YES;
    AntForestManager *m = [AntForestManager sharedInstance];
    if ([moduleId isEqualToString:@"orchard"]) return m.farmBridge != nil;
    if ([moduleId isEqualToString:@"neverland"]) return m.monopolyBridge != nil;
    return NO;
}

- (NSString *)statusLineForModule:(NSString *)moduleId {
    NSString *state = [self enabledForModule:moduleId] ? @"开" : @"关";
    NSString *cap = [self hasCaptureForModule:moduleId] ? @"专用容器" : @"跨容器网关";
    NSString *broken = [self isCircuitBrokenForModule:moduleId] ? @" · 今日已熔断" : @"";
    return [NSString stringWithFormat:@"%@ · %@ · 今日%ld包/%ld有效 · 连续无效%ld%@",
        state, cap,
        (long)[self dayCountForModule:moduleId],
        (long)[self successCountForModule:moduleId],
        (long)[self.failCount[moduleId] integerValue], broken];
}

- (void)resetAllModulesToday {
    for (NSString *mid in AFExtModuleIds()) {
        self.lastRun[mid] = @(0);
        self.failCount[mid] = @(0);
        self.dayCount[mid] = @(0);
        self.successCount[mid] = @(0);
        [self saveCounter:mid prefix:kAFExtFailPrefix value:0];
        [self saveCounter:mid prefix:kAFExtDayPrefix value:0];
        NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
        [d removeObjectForKey:[self counterKeyForModule:mid prefix:kAFExtCooldownPrefix]];
    }
    [[AntForestManager sharedInstance] recordStage:@"扩展模块 · 今日状态已重置，下一轮调度重新发包"];
}

@end

#pragma mark - v4.1.0 二级面板

@implementation AntForestExtModulesPanel

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = [NSString stringWithFormat:@"扩展模块（%lu 项）", (unsigned long)[AntForestExtModules sharedInstance].allModuleIds.count];
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];

    UILabel *tip = [[UILabel alloc] init];
    tip.text = @"每项独立开关。默认全部开启，通过回包自检自动识别有效性：连续无有效回包当日熔断。无效项可在日志确认后关闭。";
    tip.font = [UIFont systemFontOfSize:12];
    tip.textColor = [UIColor secondaryLabelColor];
    tip.numberOfLines = 0;
    tip.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:tip];

    UITableView *tv = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    tv.dataSource = self;
    tv.delegate = self;
    tv.translatesAutoresizingMaskIntoConstraints = NO;
    // v4.7.34: 默认样式 detailTextLabel 为 nil，状态行赋值静默失效；
    //  改为 cellForRow 里手动 initWithStyle:Subtitle 创建，此处不再注册默认样式。
    [self.view addSubview:tv];

    UIButton *reportBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [reportBtn setTitle:@"📋 立即生成检测报告到日志" forState:UIControlStateNormal];
    [reportBtn addTarget:self action:@selector(generateReport) forControlEvents:UIControlEventTouchUpInside];
    reportBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:reportBtn];

    UIButton *resetBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [resetBtn setTitle:@"重置今日状态（重新发包）" forState:UIControlStateNormal];
    [resetBtn addTarget:self action:@selector(resetToday) forControlEvents:UIControlEventTouchUpInside];
    resetBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:resetBtn];

    [NSLayoutConstraint activateConstraints:@[
        [tip.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:12],
        [tip.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [tip.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],
        [tv.topAnchor constraintEqualToAnchor:tip.bottomAnchor constant:12],
        [tv.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [tv.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [tv.bottomAnchor constraintEqualToAnchor:reportBtn.topAnchor constant:-8],
        [reportBtn.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [reportBtn.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],
        [reportBtn.bottomAnchor constraintEqualToAnchor:resetBtn.topAnchor constant:-4],
        [resetBtn.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [resetBtn.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],
        [resetBtn.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-16],
    ]];
}

- (void)generateReport {
    AntForestExtModules *ext = [AntForestExtModules sharedInstance];
    [[AntForestManager sharedInstance] recordStage:[ext statusSummary]];
}

- (void)resetToday {
    [[AntForestExtModules sharedInstance] resetAllModulesToday];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [AntForestExtModules sharedInstance].allModuleIds.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    // v4.7.34: 默认样式 detailTextLabel 为 nil，改 Subtitle 样式创建，状态行才可见。
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"afextcellSubtitle"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"afextcellSubtitle"];
    AntForestExtModules *ext = [AntForestExtModules sharedInstance];
    NSString *mid = ext.allModuleIds[indexPath.row];
    cell.textLabel.text = [NSString stringWithFormat:@"%@（%@）", [ext titleForModule:mid], mid];
    cell.textLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@\n%@", [ext detailForModule:mid], [ext statusLineForModule:mid]];
    cell.detailTextLabel.numberOfLines = 0;
    cell.detailTextLabel.font = [UIFont systemFontOfSize:11];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];

    UISwitch *sw = [[UISwitch alloc] init];
    sw.on = [ext enabledForModule:mid];
    sw.tag = 4000 + indexPath.row;
    [sw addTarget:self action:@selector(toggleModule:) forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = sw;
    return cell;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return 92;
}

- (void)toggleModule:(UISwitch *)sender {
    AntForestExtModules *ext = [AntForestExtModules sharedInstance];
    NSInteger row = sender.tag - 4000;
    if (row < 0 || row >= (NSInteger)ext.allModuleIds.count) return;
    NSString *mid = ext.allModuleIds[row];
    [ext setEnabled:sender.on forModule:mid];
}

@end
