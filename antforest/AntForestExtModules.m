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
static NSInteger const kAFExtMaxPerDay      = 6;    // 每模块每天最多执行次数
static NSInteger const kAFExtFailThreshold  = 4;    // 连续无有效回包达阈值则熔断当天
static NSTimeInterval const kAFExtCooldown  = 180.0; // 同模块最小触发间隔（秒）

// 模块元数据
static NSArray<NSString *> *AFExtModuleIds(void) {
    return @[@"dodo", @"reading", @"antstall", @"sports",
             @"goldenbean", @"loanpromo", @"neverland", @"orchard",
             // v4.5.0 新增：果园完整链路（签到/领肥料包/抽奖）+ 会员森林合种树
             @"orchardsign", @"orchardfert", @"orcharddraw", @"memberforest",
             // v4.7.0 新增：真实公益捐赠（默认关闭，需手动开启）
             @"eggsdonate", @"walkdonate",
             // v4.7.7 新增：芝麻会员（炼金术+积分宝箱），取自 v3.3.28 AFXExtJSSesame
             @"sesame"];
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
        @"eggsdonate":   @"捐蛋·公益（默认关）",
        @"walkdonate":   @"行走捐·公益（默认关）",
        // v4.7.7
        @"sesame":       @"芝麻会员",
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
    if ([d objectForKey:key] == nil) {
        // v4.7.0：真实公益捐赠模块默认关闭，必须用户到面板手动开启才生效
        if ([moduleId isEqualToString:@"eggsdonate"] || [moduleId isEqualToString:@"walkdonate"]) return NO;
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
    return (now - last) >= kAFExtCooldown;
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
        return @"var DK='__afeg_v473_eggs_'+new Date().toISOString().slice(0,10);"
               @"try{if(localStorage.getItem(DK)){SAVE({act:0,claim:0,memo:'今日已捐蛋(成功)',fin:1});return;}}catch(e){}"
               @"push('com.alipay.antfarm.listActivityInfo',[{requestType:'NORMAL',sceneCode:'ANTFARM',source:'H5',version:'1.8.2302070202.46'}],function(r){"
               @"var acts=first(r,'activityInfos',null)||first(r,'activities',null)||first(r,'activityList',null)||[];"
               @"if(Object.prototype.toString.call(acts)!=='[object Array]')acts=[];var picked=0;"
               @"for(var i=0;i<acts.length&&picked<1;i++){var a=acts[i];try{"
               @"if(a.projectType==='SOLDBY')continue;"
               @"var lim=Number(first(a,'donationLimit',0)),tot=Number(first(a,'donationTotal',0));if(lim-tot<=0)continue;"
               @"var aid=first(a,'activityId','')||first(a,'id','');if(!aid)continue;"
               @"push('com.alipay.antfarm.donation',[{activityId:aid,donationAmount:1,requestType:'NORMAL',sceneCode:'ANTFARM',source:'H5',version:'1.8.2302070202.46'}],function(dr){"
               @"var ok=dr&&(dr.memo==='SUCCESS'||first(dr,'resultCode','')==='SUCCESS'||first(dr,'success',false)===true);"
               @"if(ok){CLAIM++;try{localStorage.setItem(DK,'1');}catch(e){}}"
               @"else SAVE({act:ACT,claim:CLAIM,memo:'捐蛋回包未确认成功',fin:1});});"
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
                // v4.7.5：成功静默（不再逐条刷"回包成功✓"），只在失败时给明确异常提示
                [weakSelf observeOperationType:op success:ok];
                if (!ok) {
                    [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
                        @"⚠️ 扩展异常·%@ · 检测回包失败✗（%@）", AFExtTitle(mid),
                        memo.length ? memo : @"无有效回包"]];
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
            if (claim > 0 && !hardFail) {
                NSString *tag = charity ? @"公益捐赠成功" : (orchard ? @"果园领奖成功" : @"扩展领奖");
                [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
                    @"✅ %@·%@（%@）", tag, AFExtTitle(mid), detail]];
            } else if (hardFail) {
                [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
                    @"⚠️ 扩展异常·%@ · 动作链未完成（%@）", AFExtTitle(mid), detail]];
            } else if (!benignMemo && act == 0 && claim == 0) {
                [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
                    @"⚠️ 扩展异常·%@ · 本轮无动作（%@）", AFExtTitle(mid), detail]];
            }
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
    if ([self.dayCount[mid] integerValue] >= kAFExtMaxPerDay) return;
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
        if (broken || fails > 0) {
            problem++;
            [abnormal appendFormat:@"\n  ⚠️ %@(%@)：连续%ld次回包失败%@", AFExtTitle(mid), mid,
                (long)fails, broken ? @"，今日已熔断，建议到面板关闭" : @""];
        }
    }
    if (problem == 0) {
        return [NSString stringWithFormat:@"扩展模块自检：%ld/%ld 项全部正常，无异常", (long)total, (long)total];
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
        @"eggsdonate":   @"捐蛋·公益（默认关）：庄园爱心蛋捐给公益项目，每次1颗、每天1次。真实公益行为，不可逆，请谨慎开启",
        @"walkdonate":   @"行走捐·公益（默认关）：把当日可捐步数捐给公益项目(捐步数换公益金)，每天1次。真实公益行为，不可逆，请谨慎开启",
        @"sesame":       @"芝麻会员：炼金术(alchemy→领奖)与积分宝箱(倒计时结束自动开箱)，取自 v3.3.28",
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
    self.title = @"扩展模块（15 项）";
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
    [tv registerClass:[UITableViewCell class] forCellReuseIdentifier:@"afextcell"];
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
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"afextcell" forIndexPath:indexPath];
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
