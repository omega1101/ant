//
//  AntForestExtModules.m
//  antforest
//
//  v4.0.0 模块化扩展中心（独立重写，架构思想参考 v3.3.28-ci）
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
static NSString *const kAFExtFailPrefix     = @"afext_fail_";
static NSString *const kAFExtCooldownPrefix = @"afext_cd_";
static NSInteger const kAFExtMaxPerDay      = 6;    // 每模块每天最多执行次数
static NSInteger const kAFExtFailThreshold  = 4;    // 连续无有效回包达阈值则熔断当天
static NSTimeInterval const kAFExtCooldown  = 180.0; // 同模块最小触发间隔（秒）

// 模块元数据
static NSArray<NSString *> *AFExtModuleIds(void) {
    return @[@"dodo", @"reading", @"antstall", @"sports",
             @"goldenbean", @"loanpromo", @"neverland", @"orchard"];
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
    };
    return m[mid] ?: @[];
}

// 模块 -> requestData JSON 字符串（保守最小化，仅查询类）
static NSString *AFExtRequestData(NSString *mid) {
    NSDictionary *m = @{
        @"dodo":       @"{\"source\":\"ANT_FOREST\"}",
        @"reading":    @"{\"source\":\"ANT_FOREST\"}",
        @"antstall":   @"{\"source\":\"ANT_FOREST\"}",
        @"sports":     @"{\"source\":\"ANT_FOREST\"}",
        @"goldenbean": @"{\"source\":\"ANT_FOREST\"}",
        @"loanpromo":  @"{\"source\":\"ANT_FOREST\"}",
        @"neverland":  @"{\"source\":\"ANT_FOREST\"}",
        @"orchard":    @"{\"source\":\"ANT_FOREST\"}",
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
    if ([d objectForKey:key] == nil) return YES; // 默认开启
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
        NSString *ck = [self counterKeyForModule:mid prefix:kAFExtCooldownPrefix];
        self.dayCount[mid] = @([d integerForKey:dk]);
        self.failCount[mid] = @([d integerForKey:fk]);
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

- (void)flushMessageForModule:(NSString *)mid bridge:(id)bridge url:(NSString *)url {
    if (!bridge || ![bridge respondsToSelector:@selector(_doFlushMessageQueue:url:)]) return;
    NSString *op = AFExtOperation(mid);
    if (!op.length) return;

    NSString *ts = [NSString stringWithFormat:@"%ld", (long)([[NSDate date] timeIntervalSince1970] * 1000)];
    NSString *rand = [AntForestManager getNumberRandom:12] ?: @"";
    if (!rand.length) rand = ts;
    NSString *callbackId = [NSString stringWithFormat:@"afext_%@_%@.%@", mid, ts, rand];

    NSString *req = AFExtRequestData(mid);
    NSString *appName = AFExtAppName(mid);
    NSString *msg = [NSString stringWithFormat:
        @"[{\"handlerName\":\"rpc\",\"data\":{\"operationType\":\"%@\",\"showError\":false,\"showLoading\":false,\"headers\":{\"source\":\"chInfo_ch_appcenter__chsub_9patch\",\"ags-source\":\"chInfo_ch_appcenter__chsub_9patch\"},\"requestData\":[%@],\"appName\":\"%@\",\"getResponse\":true},\"callbackId\":\"%@\"}]",
        op, req, appName, callbackId];

    void (^send)(void) = ^{
        @try {
            [(id<AFExtJsBridge>)bridge _doFlushMessageQueue:msg url:url];
        } @catch (NSException *e) {}
    };
    if ([NSThread isMainThread]) {
        send();
    } else {
        dispatch_async(dispatch_get_main_queue(), send);
    }

    // 记账
    NSInteger cnt = [self.dayCount[mid] integerValue] + 1;
    self.dayCount[mid] = @(cnt);
    [self saveCounter:mid prefix:kAFExtDayPrefix value:cnt];
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    self.lastRun[mid] = @(now);
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    [d setDouble:now forKey:[self counterKeyForModule:mid prefix:kAFExtCooldownPrefix]];

    [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
        @"扩展·%@ · 已发包（%@，今日第%ld次）", AFExtTitle(mid), op, (long)cnt]];
}

#pragma mark - 触发

- (void)runModule:(NSString *)mid {
    if (![self enabledForModule:mid]) return;
    if ([self isCircuitBrokenForModule:mid]) {
        [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
            @"扩展·%@ · 连续%ld次无有效回包，今日已熔断（可在日志确认后删除此模块）",
            AFExtTitle(mid), (long)kAFExtFailThreshold]];
        return;
    }
    if ([self.dayCount[mid] integerValue] >= kAFExtMaxPerDay) return;
    if (![self cooldownPassedForModule:mid]) return;

    id bridge = self.bridges[mid];
    NSString *url = self.urls[mid];
    if (!bridge) {
        // 兜底：从 Manager 按模块取已绑定 bridge
        AntForestManager *m = [AntForestManager sharedInstance];
        if ([mid isEqualToString:@"orchard"]) { bridge = m.farmBridge; url = m.farmH5Url; }
        else if ([mid isEqualToString:@"neverland"]) { bridge = m.monopolyBridge; url = m.monopolyH5Url; }
        if (bridge && url.length) { self.bridges[mid] = bridge; self.urls[mid] = url; }
    }
    if (!bridge || !url.length) return; // 无容器不发，避免无效请求触发风控

    [self flushMessageForModule:mid bridge:bridge url:url];
}

- (void)triggerForURL:(NSString *)url {
    if (!url.length) return;
    for (NSString *mid in [self moduleIdsForURL:url]) {
        [self runModule:mid];
    }
}

- (void)runAllRegisteredModules {
    for (NSString *mid in AFExtModuleIds()) {
        if (self.bridges[mid]) [self runModule:mid];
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

    if (success) {
        NSInteger s = [self.successCount[hit] integerValue] + 1;
        self.successCount[hit] = @(s);
        self.failCount[hit] = @(0);
        [self saveCounter:hit prefix:kAFExtFailPrefix value:0];
    } else {
        NSInteger f = [self.failCount[hit] integerValue] + 1;
        self.failCount[hit] = @(f);
        [self saveCounter:hit prefix:kAFExtFailPrefix value:f];
        if (f >= kAFExtFailThreshold) {
            [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:
                @"扩展·%@ · 连续%ld次回包无效，今日熔断（后续可按日志删除）", AFExtTitle(hit), (long)f]];
        }
    }
}

#pragma mark - 汇总

- (NSString *)statusSummary {
    NSMutableString *s = [NSMutableString stringWithString:@"扩展模块状态：\n"];
    for (NSString *mid in AFExtModuleIds()) {
        [s appendFormat:@"  %@(%@)：%@，今日%ld次，有效%ld次，连续无效%ld次%@\n",
            AFExtTitle(mid), mid,
            [self enabledForModule:mid] ? @"开" : @"关",
            (long)[self.dayCount[mid] integerValue],
            (long)[self.successCount[mid] integerValue],
            (long)[self.failCount[mid] integerValue],
            [self isCircuitBrokenForModule:mid] ? @" [已熔断]" : @""];
    }
    return s;
}

- (void)resetCooldownForModule:(NSString *)moduleId {
    if (!moduleId.length) return;
    self.lastRun[moduleId] = @(0);
    self.failCount[moduleId] = @(0);
    [self saveCounter:moduleId prefix:kAFExtFailPrefix value:0];
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    [d removeObjectForKey:[self counterKeyForModule:moduleId prefix:kAFExtCooldownPrefix]];
}

@end
