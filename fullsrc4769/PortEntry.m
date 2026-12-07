#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <math.h>
#import <QuartzCore/QuartzCore.h>

#import "antforest/AntForestManager.h"
#import "antforest/StepSimulator.h"
#import "antforest/AntForestExtModules.h"

static void (*originalViewDidLoad)(id, SEL);
static void (*originalViewDidAppear)(id, SEL, BOOL);
static id (*originalTransformResponseData)(id, SEL, id);
static void (*originalUpdateBridgeReadyStatus)(id, SEL, id);
static NSTimeInterval lastWaterGiftTapAt;
static const void *GiftFullProbeKey = &GiftFullProbeKey;

static id findWebViewInController(id controller);
static BOOL hookMethod(Class cls, SEL selector, IMP replacement, IMP *original);
static void tryAutoCollectWaterGift(void);
static void reportWaterGiftTapResult(void);

static void portInstallMarker(id self, SEL _cmd) {}
static NSInteger const AntForestButtonTag = 941204;
static NSString * const AntForestButtonXKey = @"AntForestButtonX";
static NSString * const AntForestButtonYKey = @"AntForestButtonY";
static NSString * const AntForestButtonSideKey = @"AntForestButtonSide";
static const void *AntForestButtonCollapsedKey = &AntForestButtonCollapsedKey;
static const void *AntForestButtonCollapseTokenKey = &AntForestButtonCollapseTokenKey;
static const void *ForestHomeStartKey = &ForestHomeStartKey;
static const void *ForestHomeBridgeKey = &ForestHomeBridgeKey;
static BOOL shouldRevealLeafOnNextForestAppearance = YES;

static BOOL isEnergyRain(NSURL *url, id controller) {
    if (controller) {
        for (NSString *sel in @[@"appId", @"appID", @"currentAppId", @"appName", @"name", @"title", @"defaultTitle"]) {
            SEL s = NSSelectorFromString(sel);
            if ([controller respondsToSelector:s]) {
                id val = ((id (*)(id, SEL))objc_msgSend)(controller, s);
                NSString *str = [val isKindOfClass:NSString.class] ? val : [val description];
                if ([str containsString:@"68687791"] || [str containsString:@"68687130"] || [str containsString:@"能量雨"]) {
                    return YES;
                }
            }
        }
    }
    if (url) {
        NSString *text = [url.absoluteString lowercaseString];
        if ([text containsString:@"energyrain"] || [text containsString:@"energy-rain"] || [text containsString:@"energy_rain"] ||
            [text containsString:@"68687791"] || [text containsString:@"68687130"] ||
            [text containsString:@"/p/c/18031y38qhq8"] || [text containsString:@"rain.html"] || [text containsString:@"energyrainhome"]) {
            return YES;
        }
    }
    return NO;
}

static BOOL isEnergyRainURL(NSURL *url) {
    return isEnergyRain(url, nil);
}

static BOOL isForestHomeURL(NSURL *url) {
    if (!url) return NO;
    if (isEnergyRainURL(url)) return NO;
    NSString *str = [url.absoluteString lowercaseString] ?: @"";
    if ([str containsString:@"exchange.html"] || [str containsString:@"listrank.html"] || [str containsString:@"cert.html"]) return NO;
    if ([str containsString:@"pk"] || [str containsString:@"challenge"] || [str containsString:@"pvp"] || [str containsString:@"arena"] || [str containsString:@"rank"]) return NO;
    return ([str containsString:@"180020010001247580"] && [str containsString:@"home.html"]) || ([str containsString:@"60000002"] && [str containsString:@"home.html"]);
}

static BOOL isSelfForestHomeURL(NSURL *url) {
    if (!isForestHomeURL(url)) return NO;
    NSString *urlString = url.absoluteString ?: @"";
    if ([urlString containsString:@"userId="]) {
        NSString *myUid = [[AntForestManager sharedInstance] myUserId];
        if (myUid.length && [urlString containsString:[NSString stringWithFormat:@"userId=%@", myUid]]) {
            return YES;
        }
        return NO; // 包含非本人 userId 说明是好友森林页面
    }
    return YES; // 无 userId 参数即本人森林首页
}

static BOOL isEarnEnergyURL(NSURL *url) {
    NSString *text = [url.absoluteString lowercaseString];
    return [text containsString:@"forcewhackmole=y"] || [text containsString:@"whackmole"] || [text containsString:@"earnenergy"] || [text containsString:@"earn_energy"] || [text containsString:@"earn.html"];
}

static BOOL isPkOrChallengeURL(NSURL *url) {
    if (!url) return NO;
    NSString *text = [url.absoluteString lowercaseString];
    return [text containsString:@"pvphome"] ||
           [text containsString:@"pvprecord"] ||
           [text containsString:@"pkcontest"] ||
           [text containsString:@"pkfind"] ||
           [text containsString:@"pkrank"] ||
           [text containsString:@"challenge"] ||
           [text containsString:@"arena"];
}

static BOOL isLotteryURL(NSURL *url) {
    if (!url) return NO;
    NSString *text = [url.absoluteString lowercaseString];
    return [text containsString:@"180020010001279274"] ||
           [text containsString:@"lotterymachine"] ||
           [text containsString:@"antforestdraw"];
}

static BOOL isRewardTaskURL(NSURL *url) {
    if (!url) return NO;
    if (isEnergyRainURL(url)) return NO;
    if (isForestHomeURL(url)) return NO;
    if (isLotteryURL(url)) return NO;
    NSString *text = [url.absoluteString lowercaseString];
    return [text containsString:@"lottery"] ||
           [text containsString:@"draw"] ||
           [text containsString:@"vitality"] ||
           [text containsString:@"exchange.html"];
}

static BOOL isOceanURL(NSURL *url) {
    if (!url) return NO;
    NSString *text = [url.absoluteString lowercaseString];
    return [text containsString:@"2021003115672468"] || [text containsString:@"antocean"];
}

static BOOL isAIFishURL(NSURL *url) {
    if (!url) return NO;
    NSString *text = [url.absoluteString lowercaseString];
    return [text containsString:@"180020010001290531"] || [text containsString:@"aifish"] || [text containsString:@"antaifish"];
}

static BOOL isFarmURL(NSURL *url) {
    if (!url) return NO;
    if ([AntForestManager isManorURL:url]) return NO;
    NSString *text = [url.absoluteString lowercaseString];
    if ([text containsString:@"66666674"] || [text containsString:@"2017090512380701"] || [text containsString:@"antfarm"] || [text containsString:@"ant_farm"]) return NO;
    return [text containsString:@"alipayfarm"] ||
           [text containsString:@"tmfarm"] ||
           [text containsString:@"babafarm"] ||
           [text containsString:@"orchard"] ||
           [text containsString:@"180020010001263018"] ||
           [text containsString:@"68687599"];
}

static id rewardBridgeFromController(id controller) {
    if (!controller) return nil;
    NSMutableArray *objects = [NSMutableArray arrayWithObject:controller];
    for (NSString *name in @[ @"contentView", @"rvkContentView" ]) {
        SEL selector = NSSelectorFromString(name);
        if ([controller respondsToSelector:selector]) {
            id contentView = ((id (*)(id, SEL))objc_msgSend)(controller, selector);
            if (contentView) [objects addObject:contentView];
        }
    }
    for (id object in objects) {
        for (NSString *name in @[ @"jsBridge", @"bridge" ]) {
            SEL selector = NSSelectorFromString(name);
            if (![object respondsToSelector:selector]) continue;
            id bridge = ((id (*)(id, SEL))objc_msgSend)(object, selector);
            if (bridge && [bridge respondsToSelector:@selector(_doFlushMessageQueue:url:)]) return bridge;
        }
    }
    return nil;
}

static BOOL isForestBridgeAlive(id bridge) {
    if (!bridge) return NO;
    @try {
        if ([bridge respondsToSelector:@selector(contentView)]) {
            id cv = ((id (*)(id, SEL))objc_msgSend)(bridge, @selector(contentView));
            if (!cv) return NO;
            if ([cv respondsToSelector:@selector(webView)]) {
                id wv = ((id (*)(id, SEL))objc_msgSend)(cv, @selector(webView));
                if (!wv) return NO;
            }
        }
        return YES;
    } @catch (__unused NSException *e) {
        return NO;
    }
}

static id forestBridgeFromController(id controller) {
    if (!controller) return nil;
    NSMutableArray *objects = [NSMutableArray arrayWithObject:controller];
    for (NSString *name in @[ @"contentView", @"rvkContentView" ]) {
        SEL selector = NSSelectorFromString(name);
        if ([controller respondsToSelector:selector]) {
            id contentView = ((id (*)(id, SEL))objc_msgSend)(controller, selector);
            if (contentView) [objects addObject:contentView];
        }
    }
    for (id object in objects) {
        for (NSString *name in @[@"jsBridge", @"bridge"]) {
            SEL selector = NSSelectorFromString(name);
            if (![object respondsToSelector:selector]) continue;
            id bridge = ((id (*)(id, SEL))objc_msgSend)(object, selector);
            if ([bridge isKindOfClass:NSClassFromString(@"PSDJsBridge")]) {
                if (isForestBridgeAlive(bridge)) return bridge;
            }
        }
    }
    return nil;
}

static __weak id currentForestHomeController = nil;

static id forestControllerForBridge(id bridge) {
    id contentView = [bridge respondsToSelector:@selector(contentView)] ? ((id (*)(id, SEL))objc_msgSend)(bridge, @selector(contentView)) : nil;
    for (NSString *name in @[ @"rvkViewController", @"psdViewController" ]) {
        SEL selector = NSSelectorFromString(name);
        if ([contentView respondsToSelector:selector]) return ((id (*)(id, SEL))objc_msgSend)(contentView, selector);
    }
    return nil;
}

static id findAnyForestController(void) {
    if (currentForestHomeController) {
        NSURL *curUrl = [currentForestHomeController respondsToSelector:@selector(url)] ? ((NSURL *(*)(id, SEL))objc_msgSend)(currentForestHomeController, @selector(url)) : nil;
        if (!curUrl || isSelfForestHomeURL(curUrl)) {
            return currentForestHomeController;
        }
    }
    AntForestManager *manager = AntForestManager.sharedInstance;
    if (manager.jsBridge && isForestBridgeAlive(manager.jsBridge)) {
        id c = forestControllerForBridge(manager.jsBridge);
        if (c) {
            NSURL *u = [c respondsToSelector:@selector(url)] ? ((NSURL *(*)(id, SEL))objc_msgSend)(c, @selector(url)) : nil;
            if (!u || isSelfForestHomeURL(u)) return c;
        }
    }
    NSArray *windows = nil;
    if ([UIApplication.sharedApplication respondsToSelector:@selector(windows)]) {
        windows = [UIApplication.sharedApplication windows];
    }
    for (UIWindow *w in windows) {
        UIViewController *root = w.rootViewController;
        if (!root) continue;
        NSMutableArray *queue = [NSMutableArray arrayWithObject:root];
        while (queue.count) {
            UIViewController *vc = queue.firstObject;
            [queue removeObjectAtIndex:0];
            if (!vc) continue;
            NSURL *url = [vc respondsToSelector:@selector(url)] ? ((NSURL *(*)(id, SEL))objc_msgSend)(vc, @selector(url)) : nil;
            if (url && isSelfForestHomeURL(url)) return vc;
            if (vc.presentedViewController) [queue addObject:vc.presentedViewController];
            if ([vc isKindOfClass:[UINavigationController class]]) {
                [queue addObjectsFromArray:[(UINavigationController *)vc viewControllers]];
            }
            if ([vc isKindOfClass:[UITabBarController class]]) {
                [queue addObjectsFromArray:[(UITabBarController *)vc viewControllers]];
            }
            [queue addObjectsFromArray:vc.childViewControllers];
        }
    }
    return nil;
}

static void startSilentRewardContext(id forestController);

static void probeAndRestoreForestBridge(void) {
    static BOOL sIsProbingForestBridge = NO;
    if (sIsProbingForestBridge) return;
    sIsProbingForestBridge = YES;
    @try {
        AntForestManager *manager = AntForestManager.sharedInstance;
        // 检查当前绑定的森林首页 bridge 是否仍然存活（真后台下 WebProcess 崩溃或释放后自动重构）
        if (manager.jsBridge && !isForestBridgeAlive(manager.jsBridge)) {
            manager.jsBridge = nil;
            [manager recordStage:@"诊断 · 检测到森林首页 Bridge 已失效/脱落，正在自动重新探针绑定"];
        }
        id controller = findAnyForestController();
        if (controller) {
            id bridge = forestBridgeFromController(controller) ?: rewardBridgeFromController(controller);
            if (bridge && !manager.jsBridge) {
                manager.jsBridge = bridge;
                [manager recordStage:@"诊断 · 后台探针绑定森林首页 H5 Bridge"];
            }
            if (manager.rewardTaskBridge && manager.rewardTaskBridge != manager.jsBridge) {
                NSString *rtUrlStr = [manager effectiveUrlForBridge:manager.rewardTaskBridge];
                NSURL *rtUrl = rtUrlStr.length ? [NSURL URLWithString:rtUrlStr] : nil;
                if (!isForestBridgeAlive(manager.rewardTaskBridge) || (rtUrl && isPkOrChallengeURL(rtUrl))) {
                    manager.rewardTaskBridge = manager.jsBridge;
                }
            }
            if (!manager.rewardTaskBridge && manager.jsBridge) {
                manager.rewardTaskBridge = manager.jsBridge;
            }
            if (!manager.rewardTaskBridge) {
                startSilentRewardContext(controller);
            }
        }
    } @finally {
        sIsProbingForestBridge = NO;
    }
}

static void startSilentRewardContext(id forestController) {
    AntForestManager *manager = AntForestManager.sharedInstance;
    if (!manager.enableAutoRewardTasks) return;
    if (manager.rewardTaskBridge) return;
    id session = nil;
    for (NSString *name in @[ @"rvkSession", @"session" ]) {
        SEL selector = NSSelectorFromString(name);
        if ([forestController respondsToSelector:selector]) {
            session = ((id (*)(id, SEL))objc_msgSend)(forestController, selector);
            if (session) break;
        }
    }
    SEL daemonSelector = NSSelectorFromString(@"daemonView");
    id daemonView = [session respondsToSelector:daemonSelector] ? ((id (*)(id, SEL))objc_msgSend)(session, daemonSelector) : nil;
    id bridge = rewardBridgeFromController(daemonView) ?: forestBridgeFromController(forestController) ?: manager.jsBridge;
    BOOL ready = bridge && (![bridge respondsToSelector:@selector(isBridgeReady)] || ((BOOL (*)(id, SEL))objc_msgSend)(bridge, @selector(isBridgeReady)));
    NSLog(@"[AntForestPort][RewardSessionProbe] controller=%@ session=%@ daemon=%@ bridge=%@ ready=%d", forestController ? NSStringFromClass([forestController class]) : @"nil", session ? NSStringFromClass([session class]) : @"nil", daemonView ? NSStringFromClass([daemonView class]) : @"nil", bridge ? NSStringFromClass([bridge class]) : @"nil", ready);
    [manager recordStage:[NSString stringWithFormat:@"诊断 · 首页后台：会话探针 session=%@ daemon=%@ bridge=%d ready=%d", session ? NSStringFromClass([session class]) : @"无", daemonView ? NSStringFromClass([daemonView class]) : @"无", bridge != nil, ready]];
    if (bridge) {
        manager.rewardTaskBridge = bridge;
        [manager recordStage:@"诊断 · 首页后台：后台会话奖励桥接已就绪"];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [manager queryVitalityTaskList];
        });
    }
}

static void afShowWalkDonateTipIfNeeded(void) {
    @try {
        NSDate *tipNow = [NSDate date];
        NSDateFormatter *tipFmt = [[NSDateFormatter alloc] init];
        tipFmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        tipFmt.dateFormat = @"HH";
        NSInteger tipHour = [[tipFmt stringFromDate:tipNow] integerValue];
        if (tipHour < 12) return; // 仅中午 12:00 之后
        tipFmt.dateFormat = @"yyyy-MM-dd";
        NSString *tipToday = [tipFmt stringFromDate:tipNow];
        NSUserDefaults *tipDefs = [NSUserDefaults standardUserDefaults];
        if ([[tipDefs stringForKey:@"afWalkDonateTipDate"] isEqualToString:tipToday]) return; // 当天已提示
        [tipDefs setObject:tipToday forKey:@"afWalkDonateTipDate"];

        UIWindow *tipWin = [UIApplication sharedApplication].keyWindow;
        if (!tipWin) tipWin = [[UIApplication sharedApplication].windows firstObject];
        if (!tipWin || [tipWin viewWithTag:20261201]) return; // 全局防重

        UIView *tipMask = [[UIView alloc] initWithFrame:tipWin.bounds];
        tipMask.tag = 20261201;
        tipMask.backgroundColor = [UIColor colorWithWhite:0 alpha:0.44];
        tipMask.alpha = 0;
        [tipWin addSubview:tipMask];

        CGFloat tipW = MIN(320.0, tipWin.bounds.size.width - 48.0);
        CGFloat tipH = 366.0;
        UIView *tipCard = [[UIView alloc] initWithFrame:CGRectMake((tipWin.bounds.size.width - tipW) / 2, (tipWin.bounds.size.height - tipH) / 2, tipW, tipH)];
        tipCard.backgroundColor = [UIColor whiteColor];
        tipCard.layer.cornerRadius = 24;
        tipCard.layer.shadowColor = [UIColor blackColor].CGColor;
        tipCard.layer.shadowOpacity = 0.28;
        tipCard.layer.shadowRadius = 24;
        tipCard.layer.shadowOffset = CGSizeMake(0, 10);
        [tipMask addSubview:tipCard];

        // 渐变头部（仅上方两角圆角）
        UIView *tipHeader = [[UIView alloc] initWithFrame:CGRectMake(0, 0, tipW, 118)];
        CAGradientLayer *tipHeadGrad = [CAGradientLayer layer];
        tipHeadGrad.frame = tipHeader.bounds;
        tipHeadGrad.colors = @[(__bridge id)[UIColor colorWithRed:0.03 green:0.52 blue:0.26 alpha:1.0].CGColor, (__bridge id)[UIColor colorWithRed:0.16 green:0.74 blue:0.42 alpha:1.0].CGColor];
        tipHeadGrad.startPoint = CGPointMake(0, 0); tipHeadGrad.endPoint = CGPointMake(1, 1);
        UIBezierPath *tipMaskPath = [UIBezierPath bezierPathWithRoundedRect:tipHeader.bounds byRoundingCorners:(UIRectCornerTopLeft | UIRectCornerTopRight) cornerRadii:CGSizeMake(24, 24)];
        CAShapeLayer *tipHeadMask = [CAShapeLayer layer]; tipHeadMask.frame = tipHeader.bounds; tipHeadMask.path = tipMaskPath.CGPath;
        tipHeadGrad.mask = tipHeadMask;
        [tipHeader.layer insertSublayer:tipHeadGrad atIndex:0];
        [tipCard addSubview:tipHeader];

        // 呼吸光环（静态双层，低开销）
        UIView *tipHaloOuter = [[UIView alloc] initWithFrame:CGRectMake((tipW - 96) / 2, 12, 96, 96)];
        tipHaloOuter.layer.cornerRadius = 48; tipHaloOuter.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.12];
        [tipCard addSubview:tipHaloOuter];
        UIView *tipHaloInner = [[UIView alloc] initWithFrame:CGRectMake((tipW - 82) / 2, 19, 82, 82)];
        tipHaloInner.layer.cornerRadius = 41; tipHaloInner.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.18];
        [tipCard addSubview:tipHaloInner];

        // 白色圆形徽标 + 绿色爱心 SF Symbol
        UIView *tipIconBg = [[UIView alloc] initWithFrame:CGRectMake((tipW - 66) / 2, 27, 66, 66)];
        tipIconBg.layer.cornerRadius = 33; tipIconBg.backgroundColor = [UIColor whiteColor];
        tipIconBg.layer.shadowColor = [UIColor colorWithWhite:0 alpha:0.18].CGColor; tipIconBg.layer.shadowRadius = 8; tipIconBg.layer.shadowOffset = CGSizeMake(0, 3); tipIconBg.layer.shadowOpacity = 1.0;
        UIImageView *tipHeart = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"heart.fill"]];
        tipHeart.tintColor = [UIColor colorWithRed:0.06 green:0.62 blue:0.32 alpha:1.0];
        tipHeart.contentMode = UIViewContentModeScaleAspectFit;
        tipHeart.frame = CGRectMake(18, 18, 30, 30);
        [tipIconBg addSubview:tipHeart];
        [tipCard addSubview:tipIconBg];

        UILabel *tipTitle = [[UILabel alloc] initWithFrame:CGRectMake(16, 128, tipW - 32, 32)];
        tipTitle.text = @"该去行走捐啦";
        tipTitle.font = [UIFont systemFontOfSize:21 weight:UIFontWeightBold];
        tipTitle.textColor = [UIColor colorWithRed:0.08 green:0.24 blue:0.15 alpha:1.0];
        tipTitle.textAlignment = NSTextAlignmentCenter;
        [tipCard addSubview:tipTitle];

        UILabel *tipSub = [[UILabel alloc] initWithFrame:CGRectMake(24, 164, tipW - 48, 46)];
        tipSub.text = @"今日步数已就绪，去【行走捐】做公益吧\n每走一步，都是一份爱心";
        tipSub.font = [UIFont systemFontOfSize:14];
        tipSub.textColor = [UIColor darkGrayColor];
        tipSub.textAlignment = NSTextAlignmentCenter;
        tipSub.numberOfLines = 2;
        [tipCard addSubview:tipSub];

        // 数据条：示意今日步数 + 去捐步
        UIView *tipDataBar = [[UIView alloc] initWithFrame:CGRectMake(24, 220, tipW - 48, 44)];
        tipDataBar.backgroundColor = [UIColor colorWithRed:0.93 green:0.97 blue:0.94 alpha:1.0];
        tipDataBar.layer.cornerRadius = 12;
        UILabel *tipSteps = [[UILabel alloc] initWithFrame:CGRectMake(14, 0, tipW - 140, 44)];
        NSInteger tipStepValue = [[NSUserDefaults standardUserDefaults] integerForKey:@"afLastRealStep"];
        tipSteps.text = tipStepValue > 0 ? [NSString stringWithFormat:@"今日已走 %ld 步", (long)tipStepValue] : @"今日步数已就绪";
        tipSteps.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
        tipSteps.textColor = [UIColor colorWithRed:0.09 green:0.24 blue:0.16 alpha:1.0];
        [tipDataBar addSubview:tipSteps];
        UILabel *tipGo = [[UILabel alloc] initWithFrame:CGRectMake(tipW - 118, 0, 92, 44)];
        tipGo.text = @"去捐步 ›";
        tipGo.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
        tipGo.textColor = [UIColor colorWithRed:0.06 green:0.62 blue:0.32 alpha:1.0];
        tipGo.textAlignment = NSTextAlignmentRight;
        [tipDataBar addSubview:tipGo];
        [tipCard addSubview:tipDataBar];

        UILabel *tipFoot = [[UILabel alloc] initWithFrame:CGRectMake(20, 276, tipW - 40, 18)];
        tipFoot.text = @"每天中午 12 点提醒一次 · 当天不重复";
        tipFoot.font = [UIFont systemFontOfSize:11];
        tipFoot.textColor = [UIColor lightGrayColor];
        tipFoot.textAlignment = NSTextAlignmentCenter;
        [tipCard addSubview:tipFoot];

        UIButton *tipOk = [UIButton buttonWithType:UIButtonTypeCustom];
        tipOk.frame = CGRectMake(28, tipH - 64, tipW - 56, 46);
        // v3.2.51: 渐变渲染为圆角背景图，文字由 setTitle 置于其上，不再被渐变层遮挡。
        CGSize tipSz = tipOk.bounds.size;
        UIGraphicsImageRenderer *tipRenderer = [[UIGraphicsImageRenderer alloc] initWithSize:tipSz];
        UIImage *tipBg = [tipRenderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
            CGContextRef c = ctx.CGContext;
            [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, tipSz.width, tipSz.height) cornerRadius:23] addClip];
            CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
            CGFloat comps[] = {0.12f, 0.70f, 0.36f, 1.0f, 0.04f, 0.55f, 0.27f, 1.0f};
            CGFloat locs[] = {0.0f, 1.0f};
            CGGradientRef g = CGGradientCreateWithColorComponents(cs, comps, locs, 2);
            CGContextDrawLinearGradient(c, g, CGPointMake(0, 0), CGPointMake(tipSz.width, 0), 0);
            CGGradientRelease(g);
            CGColorSpaceRelease(cs);
        }];
        [tipOk setBackgroundImage:tipBg forState:UIControlStateNormal];
        tipOk.layer.cornerRadius = 23; tipOk.layer.masksToBounds = YES;
        [tipOk setTitle:@"知道了" forState:UIControlStateNormal];
        [tipOk setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        tipOk.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
        [tipOk addTarget:tipMask action:@selector(removeFromSuperview) forControlEvents:UIControlEventTouchUpInside];
        [tipCard addSubview:tipOk];

        [UIView animateWithDuration:0.3 animations:^{ tipMask.alpha = 1.0; }];
        [[AntForestManager sharedInstance] recordStage:@"🌱 行走捐提醒：本日 12 点后首次进首页，已提示一次"];
    } @catch (NSException *exception) {
        NSLog(@"[AntForestPort] walk donate tip error: %@", exception);
    }
}

static void finishForestHomeStart(id controller, id bridge) {
    if (!controller || !bridge || !objc_getAssociatedObject(controller, ForestHomeStartKey)) return;
    AntForestManager *manager = AntForestManager.sharedInstance;
    manager.jsBridge = bridge;
    // v3.2.22 ②: 中午 12 点后当天首次进首页提示去行走捐（函数内按日期去重）
    afShowWalkDonateTipIfNeeded();
    objc_setAssociatedObject(controller, ForestHomeStartKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    static NSTimeInterval sLastHomeBridgeLogTime = 0;
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    if (now - sLastHomeBridgeLogTime > 30.0) {
        sLastHomeBridgeLogTime = now;
        [manager recordStage:@"收取 · 森林首页 H5 Bridge 已就绪"];
    }
    startSilentRewardContext(controller);
    // 森林首页就绪后统一拉起所有已开启玩法（单线程，按当日完成状态跳过）
    [manager launchAllEnabledTaskPullsFromForestHome];
    if (manager.enableWaterOnLaunch) [manager startLaunchWateringThenCollect];
    else if (manager.enableAutoCollect) {
        if (manager.isScanRunning) {
            [manager recordStage:@"诊断 · 首页桥接就绪：前一轮扫描执行中，跳过重复启动"];
            return;
        }
        // v3.2.12: 首页扫描冷却——90 秒内进页面来回不重复扫描。
        static NSTimeInterval sLastHomeScanTime = 0;
        NSTimeInterval scanNow = [[NSDate date] timeIntervalSince1970];
        if (scanNow - sLastHomeScanTime < 90.0) return;
        sLastHomeScanTime = scanNow;
        [manager recordStage:@"诊断 · 首页桥接就绪，平滑延迟启动好友扫描"];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3500 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
            if (manager.enableAutoCollect && !manager.isScanRunning && manager.jsBridge) {
                [manager autoCollectBubbles];
            }
        });
    }
}

static void startForestHomeWhenBridgeReady(id controller) {
    if (objc_getAssociatedObject(controller, ForestHomeStartKey)) return;
    objc_setAssociatedObject(controller, ForestHomeStartKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __unsafe_unretained id weakController = controller;
    __block NSUInteger attempts = 0;
    __block void (^waitForBridge)(void);
    waitForBridge = ^{
        id currentController = weakController;
        NSURL *url = [currentController respondsToSelector:@selector(url)] ? [currentController url] : nil;
        if (!currentController || !isForestHomeURL(url) || isEarnEnergyURL(url)) { waitForBridge = nil; return; }
        id bridge = forestBridgeFromController(currentController) ?: objc_getAssociatedObject(currentController, ForestHomeBridgeKey);
        if (bridge) {
            finishForestHomeStart(currentController, bridge);
            waitForBridge = nil;
            return;
        }
        if (++attempts >= 10) {
            objc_setAssociatedObject(currentController, ForestHomeStartKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [AntForestManager.sharedInstance recordStage:@"收取 · 森林首页 H5 Bridge 等待超时"];
            waitForBridge = nil;
            return;
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(500 * NSEC_PER_MSEC)), dispatch_get_main_queue(), waitForBridge);
    };
    waitForBridge();
}

static inline BOOL isStrictPkOperationName(NSString *opType) {
    if (!opType.length) return NO;
    NSString *lower = [opType lowercaseString];
    if ([lower containsString:@"energychallenge"] ||
        [lower containsString:@"challengerank"] ||
        [lower containsString:@"pvphome"] ||
        [lower containsString:@"energypvp"] ||
        [lower containsString:@"matchpvp"] ||
        [lower containsString:@"filluserrobflag"]) {
        return YES;
    }
    if ([lower hasSuffix:@".pk"] || [lower containsString:@".pk."] || [lower containsString:@"pkhome"]) {
        return YES;
    }
    return NO;
}

static BOOL isPkOrPvpOrLeaderboardResponse(id value) {
    if (![value isKindOfClass:NSDictionary.class]) return NO;
    NSDictionary *dict = (NSDictionary *)value;
    NSDictionary *resData = [dict[@"resData"] isKindOfClass:NSDictionary.class] ? dict[@"resData"] : dict;
    
    // 领奖励/活力/海洋任务等普通任务列表绝对不是 PK 榜
    if (resData[@"taskInfoList"] || dict[@"taskInfoList"] || resData[@"taskList"] || dict[@"taskList"] ||
        resData[@"antOceanTaskVOList"] || dict[@"antOceanTaskVOList"] || resData[@"signModel"] || dict[@"signModel"]) {
        return NO;
    }
    
    NSString *opType = [NSString stringWithFormat:@"%@", dict[@"operationType"] ?: (resData[@"operationType"] ?: @"")];
    if (isStrictPkOperationName(opType)) {
        return YES;
    }
    
    if (resData[@"combineHandlerVOMap"][@"energyPvpInfo"] || dict[@"combineHandlerVOMap"][@"energyPvpInfo"]) return YES;
    if (resData[@"combineHandlerVOMap"][@"energyChallengeRank"] || dict[@"combineHandlerVOMap"][@"energyChallengeRank"]) return YES;
    if (resData[@"energyPvpInfo"] || dict[@"energyPvpInfo"]) return YES;
    if (resData[@"energyChallengeRank"] || dict[@"energyChallengeRank"]) return YES;
    if (resData[@"rankDisplayParamsVO"] || dict[@"rankDisplayParamsVO"]) return YES;
    if (resData[@"dynamicPromoteVO"] || dict[@"dynamicPromoteVO"]) return YES;
    if (resData[@"promoteLineEnergy"] || dict[@"promoteLineEnergy"]) return YES;
    if (resData[@"nextRankLevelName"] || dict[@"nextRankLevelName"]) return YES;
    if (resData[@"promoteCount"] || dict[@"promoteCount"]) return YES;
    if (resData[@"extendInfo"][@"rankHeadPortraitVOS"] || dict[@"extendInfo"][@"rankHeadPortraitVOS"]) return YES;
    if (resData[@"rankHeadPortraitVOS"] || dict[@"rankHeadPortraitVOS"]) return YES;
    if (resData[@"userPkInfo"] || dict[@"userPkInfo"]) return YES;
    if (resData[@"pkRanking"] || dict[@"pkRanking"]) return YES;
    if (resData[@"pkRankList"] || dict[@"pkRankList"]) return YES;
    if (resData[@"pkDatas"] || dict[@"pkDatas"]) return YES;
    if (resData[@"currentSeasonInfo"] || dict[@"currentSeasonInfo"]) return YES;
    if (resData[@"seasonInfo"] || dict[@"seasonInfo"]) return YES;
    if (resData[@"challengeRank"] || dict[@"challengeRank"]) return YES;
    if (resData[@"pkTaskList"] || dict[@"pkTaskList"]) return YES;
    if (resData[@"pkTasks"] || dict[@"pkTasks"]) return YES;
    if (resData[@"friendRanking"] || dict[@"friendRanking"]) return YES;
    if (resData[@"totalDatas"] || dict[@"totalDatas"]) return YES;
    if (resData[@"totalData"] || dict[@"totalData"]) return YES;
    if (resData[@"myself"] && [resData[@"myself"][@"rank"] integerValue] > 0 && !resData[@"bubbles"] && !resData[@"wateringBubbles"] && !resData[@"userBaseInfo"]) return YES;
    
    return NO;
}

static BOOL isForestResponse(id value) {
    if (![value isKindOfClass:NSDictionary.class]) return NO;
    NSDictionary *response = value;
    NSDictionary *data = [response[@"resData"] isKindOfClass:NSDictionary.class] ? response[@"resData"] : nil;
    BOOL hasBubbles = (response[@"bubbles"] || response[@"wateringBubbles"] || data[@"bubbles"] || data[@"wateringBubbles"]);
    BOOL hasUser = (response[@"userBaseInfo"] || response[@"loginUserBaseInfo"] || response[@"userEnergy"] || data[@"userBaseInfo"] || data[@"loginUserBaseInfo"] || data[@"userEnergy"] || data[@"combineHandlerVOMap"]);
    BOOL isPkOrSeason = isPkOrPvpOrLeaderboardResponse(value);
    return (hasBubbles && hasUser) || data[@"totalDatas"] || data[@"friendRanking"] || data[@"myself"] || data[@"friendId"] || data[@"combineHandlerVOMap"] || isPkOrSeason;
}

static BOOL isMyHomeResponse(id value, AntForestManager *manager) {
    NSDictionary *response = [value isKindOfClass:NSDictionary.class] ? value : nil;
    if (!response) return NO;
    NSDictionary *resData = [response[@"resData"] isKindOfClass:NSDictionary.class] ? response[@"resData"] : response;
    
    // 1. 严禁将 PK 榜、排行榜、赛季、擂台等回包误判为本人森林首页
    if (isPkOrPvpOrLeaderboardResponse(value)) return NO;
    
    // 2. 好友森林页面绝对不是本人森林首页
    if ([resData[@"nextAction"] isEqualToString:@"Friend"] || [response[@"nextAction"] isEqualToString:@"Friend"]) return NO;
    
    // 3. 必须具备森林首页专属特征（如 userEnergy、或挂在主树上的气泡）
    BOOL hasHomeFeatures = (resData[@"userEnergy"] != nil || response[@"userEnergy"] != nil ||
                            resData[@"bubbles"] != nil || response[@"bubbles"] != nil ||
                            resData[@"wateringBubbles"] != nil || response[@"wateringBubbles"] != nil);
    if (!hasHomeFeatures) return NO;
    
    // 4. 严格校验本人 UID
    NSDictionary *base = [response[@"userBaseInfo"] isKindOfClass:NSDictionary.class] ? response[@"userBaseInfo"] :
                         ([resData[@"userBaseInfo"] isKindOfClass:NSDictionary.class] ? resData[@"userBaseInfo"] :
                         ([response[@"loginUserBaseInfo"] isKindOfClass:NSDictionary.class] ? response[@"loginUserBaseInfo"] :
                         ([resData[@"combineHandlerVOMap"][@"userInfo"][@"userBaseInfo"] isKindOfClass:NSDictionary.class] ? resData[@"combineHandlerVOMap"][@"userInfo"][@"userBaseInfo"] : nil)));
    return manager.myUserId.length && [base[@"userId"] isEqualToString:manager.myUserId];
}

static void tryAutoCollectWaterGift(void) {
    // 彻底停用 Canvas 盲点坐标触摸，杜绝误触巡护动物跳转保护地小程序(68687842)或误触庄园
    // 巡护动物能量已 100% 由 matchFriendIdAndBubbles 提取 propId/animalId 走原生 RPC 安全精准收割
    [[AntForestManager sharedInstance] receiveAnimalPartnerEnergy];
}

static id findWebViewRecursively(UIView *view, SEL evaluate) {
    if (!view) return nil;
    if ([view respondsToSelector:evaluate]) return view;
    for (UIView *sub in view.subviews) {
        id found = findWebViewRecursively(sub, evaluate);
        if (found) return found;
    }
    return nil;
}

static id findWebViewInController(id controller) {
    if (!controller) return nil;
    SEL evaluate = @selector(evaluateJavaScript:completionHandler:);
    for (NSString *selName in @[@"webView", @"psdContentView", @"h5WebView", @"contentView", @"rvkContentView"]) {
        SEL s = NSSelectorFromString(selName);
        if ([controller respondsToSelector:s]) {
            id obj = ((id (*)(id, SEL))objc_msgSend)(controller, s);
            if (obj && [obj respondsToSelector:evaluate]) return obj;
            if ([obj isKindOfClass:UIView.class]) {
                id found = findWebViewRecursively((UIView *)obj, evaluate);
                if (found) return found;
            }
        }
    }
    if ([controller respondsToSelector:@selector(view)]) {
        UIView *v = ((id (*)(id, SEL))objc_msgSend)(controller, @selector(view));
        if ([v isKindOfClass:UIView.class]) {
            id found = findWebViewRecursively(v, evaluate);
            if (found) return found;
        }
    }
    return nil;
}

static NSURL *urlFromController(id controller) {
    if (!controller) return nil;
    if ([controller respondsToSelector:@selector(curUrl)]) {
        id u = ((id (*)(id, SEL))objc_msgSend)(controller, @selector(curUrl));
        if ([u isKindOfClass:NSURL.class]) return u;
        if ([u isKindOfClass:NSString.class]) return [NSURL URLWithString:u];
    }
    if ([controller respondsToSelector:@selector(url)]) {
        id u = ((id (*)(id, SEL))objc_msgSend)(controller, @selector(url));
        if ([u isKindOfClass:NSURL.class]) return u;
        if ([u isKindOfClass:NSString.class]) return [NSURL URLWithString:u];
    }
    if ([controller respondsToSelector:@selector(currentUrl)]) {
        id u = ((id (*)(id, SEL))objc_msgSend)(controller, @selector(currentUrl));
        if ([u isKindOfClass:NSURL.class]) return u;
        if ([u isKindOfClass:NSString.class]) return [NSURL URLWithString:u];
    }
    id webView = findWebViewInController(controller);
    if (webView && [webView respondsToSelector:@selector(URL)]) {
        id u = ((id (*)(id, SEL))objc_msgSend)(webView, @selector(URL));
        if ([u isKindOfClass:NSURL.class]) return u;
    }
    return nil;
}

static void installEnergyRainCollector(id controller) {
    static const void *collectorKey = &collectorKey;
    if (objc_getAssociatedObject(controller, collectorKey)) return;
    
    id webView = [controller respondsToSelector:@selector(webView)] ? ((id (*)(id, SEL))objc_msgSend)(controller, @selector(webView)) : nil;
    if (!webView) webView = findWebViewInController(controller);
    SEL evaluate = @selector(evaluateJavaScript:completionHandler:);
    if (![webView respondsToSelector:evaluate]) {
        NSLog(@"[AntForestRain] collector unavailable");
        return;
    }
    objc_setAssociatedObject(controller, collectorKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    
    NSString *script = @"(()=>{const c=document.querySelector('canvas');if(!c)return 'canvas unavailable';if(window.__antForestRainCollectorHook)return 'already installed';window.__antForestRainCollectorHook=1;const state={frames:{}},rects=d=>{try{const b=d instanceof ArrayBuffer?d:d.buffer;if(!b)return[];const o=d.byteOffset||0;if(o%4!==0)return[];const len=Math.floor(d.byteLength/4);if(len<20)return[];const f=new Float32Array(b,o,len),a=[];for(let i=0;i+19<f.length;i+=20){const xs=[f[i],f[i+5],f[i+10],f[i+15]],ys=[f[i+1],f[i+6],f[i+11],f[i+16]];if(xs.every(Number.isFinite)&&ys.every(Number.isFinite)){const x=Math.min(...xs),y=Math.min(...ys),w=Math.max(...xs)-x,h=Math.max(...ys)-y;if(w>0&&h>0)a.push({x,y,w,h})}}return a}catch(_){return[]}},event=(type,t,active)=>{try{let e;try{const touch=new Touch(t);e=new TouchEvent(type,{bubbles:true,cancelable:true,touches:active?[touch]:[],targetTouches:active?[touch]:[],changedTouches:[touch]})}catch(_){e=new Event(type,{bubbles:true,cancelable:true});Object.defineProperties(e,{touches:{value:active?[t]:[]},targetTouches:{value:active?[t]:[]},changedTouches:{value:[t]}})}c.dispatchEvent(e)}catch(_){}},tap=(x,y)=>{const t={identifier:Date.now()%1000000,target:c,clientX:x,clientY:y,pageX:x,pageY:y,screenX:x,screenY:y};event('touchstart',t,true);setTimeout(()=>event('touchend',t,false),12)},hook=P=>{if(!P)return;const f=P.bufferSubData;if(f){P.bufferSubData=function(target,offset,data,...v){try{if(c&&this.canvas===c&&data&&data.byteLength>=80){const now=rects(data);if(now&&now.length){const key=data.byteLength+':'+now.slice(0,2).map(q=>[q.x,q.y,q.w,q.h].map(Math.round).join(',')).join('/'),old=state.frames[key],time=Date.now();if(old&&old.boxes.length===now.length){now.forEach((q,i)=>{const r=old.boxes[i],dy=q.y-r.y,cx=q.x+q.w/2,cy=q.y+q.h/2;if(Math.abs(q.x-r.x)<5&&dy>.2&&dy<30&&q.w>=25&&q.w<=180&&q.h>=25&&q.h<=180&&cx>10&&cx<383&&cy>80&&cy<780&&time-(old.taps[i]||0)>400){old.taps[i]=time;setTimeout(()=>tap(cx,cy),0)}})}state.frames[key]={boxes:now,taps:old?old.taps:{}}}}}catch(_){}return f.call(this,target,offset,data,...v)}}};hook(window.WebGLRenderingContext&&WebGLRenderingContext.prototype);hook(window.WebGL2RenderingContext&&WebGL2RenderingContext.prototype);return 'installed'})()";
    
    void (*runJavaScript)(id, SEL, NSString *, void (^)(id, NSError *)) = (void *)objc_msgSend;
    runJavaScript(webView, evaluate, script, ^(id result, NSError *error) {
        NSLog(@"[AntForestRain] collector: %@%@", result ?: @"", error ? [NSString stringWithFormat:@" error=%@", error] : @"");
        if ([result isEqual:@"canvas unavailable"]) {
            objc_setAssociatedObject(controller, collectorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                installEnergyRainCollector(controller);
            });
        }
    });
}

@interface UITouch (PrivateSynthesis)
- (void)setWindow:(UIWindow *)window;
- (void)setView:(UIView *)view;
- (void)setTapCount:(NSUInteger)tapCount;
- (void)setIsTap:(BOOL)isTap;
- (void)setTimestamp:(NSTimeInterval)timestamp;
- (void)setPhase:(UITouchPhase)phase;
- (void)setLocationInWindow:(CGPoint)location;
@end

static void simulateNativeTapOnView(UIView *view, CGPoint point) {
    if (!view) return;
    UIView *hitView = [view hitTest:point withEvent:nil] ?: view;
    UIWindow *window = view.window;
    if (!window) {
        for (UIWindow *w in [UIApplication sharedApplication].windows) {
            if (w.isKeyWindow) { window = w; break; }
        }
    }
    if (!window) window = [UIApplication sharedApplication].windows.firstObject;
    CGPoint winPoint = [view convertPoint:point toView:window];
    
    UITouch *touch = [[NSClassFromString(@"UITouch") alloc] init];
    if ([touch respondsToSelector:@selector(setWindow:)]) [touch setWindow:window];
    if ([touch respondsToSelector:@selector(setView:)]) [touch setView:hitView];
    if ([touch respondsToSelector:@selector(setTapCount:)]) [touch setTapCount:1];
    if ([touch respondsToSelector:@selector(setIsTap:)]) [touch setIsTap:YES];
    if ([touch respondsToSelector:@selector(setTimestamp:)]) [touch setTimestamp:[[NSDate date] timeIntervalSince1970]];
    if ([touch respondsToSelector:@selector(setPhase:)]) [touch setPhase:UITouchPhaseBegan];
    if ([touch respondsToSelector:@selector(setLocationInWindow:)]) [touch setLocationInWindow:winPoint];
    
    NSSet *touches = [NSSet setWithObject:touch];
    
    NSMutableSet *recognizers = [NSMutableSet set];
    UIView *v = hitView;
    while (v) {
        if (v.gestureRecognizers) [recognizers addObjectsFromArray:v.gestureRecognizers];
        v = v.superview;
    }
    
    @try {
        [hitView touchesBegan:touches withEvent:nil];
        for (UIGestureRecognizer *gr in recognizers) {
            if ([gr respondsToSelector:@selector(touchesBegan:withEvent:)]) {
                [gr touchesBegan:touches withEvent:nil];
            }
        }
    } @catch (NSException *e) {}
    
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.04 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if ([touch respondsToSelector:@selector(setPhase:)]) [touch setPhase:UITouchPhaseEnded];
        if ([touch respondsToSelector:@selector(setTimestamp:)]) [touch setTimestamp:[[NSDate date] timeIntervalSince1970]];
        @try {
            [hitView touchesEnded:touches withEvent:nil];
            for (UIGestureRecognizer *gr in recognizers) {
                if ([gr respondsToSelector:@selector(touchesEnded:withEvent:)]) {
                    [gr touchesEnded:touches withEvent:nil];
                }
            }
        } @catch (NSException *e) {}
    });
}

static void dismissFriendAnimalPopup(id controller) {
    if (!controller) return;
    id webView = findWebViewInController(controller);
    if (!webView) return;
    SEL evaluate = @selector(evaluateJavaScript:completionHandler:);
    if ([webView respondsToSelector:evaluate]) {
        NSString *js = @"(function(){"
        "var mask = document.querySelector('[class*=\"mask\"],[class*=\"modal\"],[class*=\"dialog\"],[class*=\"popup\"],[role=\"dialog\"]');"
        "if(!mask) return 'no_modal';"
        "var maskText = (mask.innerText || mask.textContent || '').trim();"
        "if(!maskText.includes('嗨，我是') && !maskText.includes('河姆渡福猪') && !maskText.includes('帮主人自动找能量')) return 'no_friend_animal_modal';"
        "var closeEls = Array.from(mask.querySelectorAll('button,a,div,span,img,svg,[role=\"button\"]')).filter(function(el){"
        "  var clz = (el.className || '').toString().toLowerCase();"
        "  var src = (el.src || el.getAttribute('src') || '').toLowerCase();"
        "  var aria = (el.getAttribute('aria-label') || '').toLowerCase();"
        "  var txt = (el.innerText || el.textContent || '').trim();"
        "  return clz.includes('close') || src.includes('close') || aria.includes('关') || aria.includes('close') || txt === '✕' || txt === '×' || txt === 'X' || txt === '我知道了';"
        "});"
        "if(closeEls.length > 0){"
        "  try{ closeEls[0].click(); }catch(_){}"
        "  return 'closed';"
        "}"
        "return 'no_close_btn';"
        "})();";
        void (*runJavaScript)(id, SEL, NSString *, void (^)(id, NSError *)) = (void *)objc_msgSend;
        runJavaScript(webView, evaluate, js, ^(id result, NSError *error) {});
    }
}

static void collectAnimalEnergyAtHome(__unused id controller) {
    // 保护地巡护能量由 AntForestManager 在后台通过官方静默 RPC (collectAnimalRobEnergy / collectAnimalEnergy / receiveAnimalEnergy) 安全收取，
    // 严禁在森林首页通过 DOM 盲扫点击气泡，彻底避免误触跳转其他页面（如活动卡片、排行榜等）。
}

static void installForestHomeCollector(__unused id controller) {
}

static BOOL isNewPatrolURL(NSURL *url, id controller) {
    NSString *str = url.absoluteString ? url.absoluteString : @"";
    NSString *lowerStr = [str lowercaseString];
    if ([str containsString:@"180020010001293606"] ||
        [str containsString:@"2060090000398301"] ||
        [lowerStr containsString:@"forest-guardian"] ||
        [lowerStr containsString:@"guardian"] ||
        [lowerStr containsString:@"monopoly"] ||
        [lowerStr containsString:@"patrol"] ||
        [lowerStr containsString:@"antisle"] ||
        [lowerStr containsString:@"hsdwy"]) {
        return YES;
    }
    for (NSString *sel in @[@"appId", @"appID", @"currentAppId", @"appName", @"name", @"title"]) {
        SEL s = NSSelectorFromString(sel);
        if ([controller respondsToSelector:s]) {
            id val = ((id (*)(id, SEL))objc_msgSend)(controller, s);
            NSString *valStr = [val isKindOfClass:NSString.class] ? val : [val description];
            NSString *lowerVal = [valStr lowercaseString];
            if ([valStr containsString:@"180020010001293606"] ||
                [valStr containsString:@"2060090000398301"] ||
                [lowerVal containsString:@"monopoly"] ||
                [lowerVal containsString:@"patrol"] ||
                [lowerVal containsString:@"antisle"] ||
                [lowerVal containsString:@"hsdwy"] ||
                [valStr containsString:@"保护地"] ||
                [valStr containsString:@"巡护"] ||
                [valStr containsString:@"大富翁"] ||
                [valStr containsString:@"南京红山"] ||
                [valStr containsString:@"红山动物园"]) return YES;
        }
    }
    return NO;
}

static BOOL isPatrolURL(NSURL *url, id controller) {
    return isNewPatrolURL(url, controller);
}

static void installMonopolyAutoPilot(id controller) {
    id webView = findWebViewInController(controller);
    SEL evaluate = @selector(evaluateJavaScript:completionHandler:);
    if (![webView respondsToSelector:evaluate]) return;
    
    NSString *script = @"(()=>{if(window.__afMonopolyInstalled)return'already';"
    "window.__afMonopolyInstalled=true;"
    "function sendLog(data){try{console.log('PATROL_LOG:'+JSON.stringify(data))}catch(e){}};"
    "let state={diceCount:-1,isBusy:false,lastActionTime:0,reportedDone:false};"
    "let openedDrawerOnce=false;"
    "function triggerTap(el){"
    "if(!el)return;"
    "const r=el.getBoundingClientRect();"
    "const x=Math.round(r.left+r.width/2);"
    "const y=Math.round(r.top+r.height/2);"
    "const clickTarget=el.closest('button,a,[role=\"button\"],[class*=\"btn\"],[class*=\"button\"]')||el;"
    "try{if(typeof clickTarget.click==='function'){clickTarget.click();return;}}catch(_){}"
    "try{"
    "if(window.TouchEvent&&window.Touch){"
    "const touch=new Touch({identifier:Date.now(),target:clickTarget,clientX:x,clientY:y,screenX:x,screenY:y,pageX:x,pageY:y});"
    "clickTarget.dispatchEvent(new TouchEvent('touchstart',{bubbles:true,cancelable:true,touches:[touch],targetTouches:[touch],changedTouches:[touch]}));"
    "clickTarget.dispatchEvent(new TouchEvent('touchend',{bubbles:true,cancelable:true,touches:[],targetTouches:[],changedTouches:[touch]}));"
    "return;"
    "}"
    "}catch(_){}"
    "try{"
    "const mOpts={bubbles:true,cancelable:true,view:window,clientX:x,clientY:y,pageX:x,pageY:y,screenX:x,screenY:y};"
    "clickTarget.dispatchEvent(new MouseEvent('click',mOpts));"
    "}catch(_){}"
    "}"
    "function findAndClick(keywords,minTop,maxTop){"
    "const els=Array.from(document.querySelectorAll('button,a,[role=\"button\"],[class*=\"btn\"],[class*=\"button\"],div,span,p'));"
    "for(let kw of keywords){"
    "for(let el of els){"
    "const rect=el.getBoundingClientRect();"
    "if(rect.width<=0||rect.height<=0||rect.height>140||rect.top<(minTop||50))continue;"
    "if(maxTop&&rect.bottom>maxTop)continue;"
    "const txt=(el.innerText||el.textContent||'').trim();"
    "const aria=(el.getAttribute('aria-label')||'').trim();"
    "if(txt===kw||aria===kw||(kw.length>=2&&(txt===' '+kw||txt===kw+' '||txt==='【'+kw+'】'))){triggerTap(el);return kw;}"
    "if(kw.length>=2&&(txt.startsWith(kw)||txt.endsWith(kw)||(kw==='GO'&&txt.toUpperCase()==='GO')||(kw==='前进'&&txt==='前进'))){triggerTap(el);return kw;}"
    "}}"
    "return null;}"
    "function tryOpenDrawerOnce(){"
    "if(window.__afMonopolyDrawerEverOpened)return;"
    "const isDrawerOpen=Array.from(document.querySelectorAll('*')).some(el=>{"
    "const t=(el.innerText||el.textContent||'').trim();"
    "return t==='做任务领骰子'||t==='做任务得机会'||t==='更多巡护步数'||t==='巡护任务'||t==='做任务领步数'||t.includes('做任务领骰子')||t.includes('更多巡护步数');"
    "});"
    "if(isDrawerOpen){window.__afMonopolyDrawerEverOpened=true;return;}"
    "const kw=findAndClick(['更多步数','更多巡护步数','领步数','赚步数','做任务领步数','做任务领骰子','做任务得机会','领骰子','做任务','巡护步数','巡护任务'],50);"
    "if(kw){window.__afMonopolyDrawerEverOpened=true;sendLog({type:'STATUS',msg:'保护地大富翁：已自动点击【'+kw+'】展开步数任务抽屉'});}"
    "}"
    "function checkIsOutOfDice(){"
    "if(state.diceCount===0)return true;"
    "const isTaskDrawerVisible=Array.from(document.querySelectorAll('*')).some(el=>{"
    "const t=(el.innerText||el.textContent||'').trim();"
    "return t==='做任务领骰子'||t==='做任务得机会'||t==='更多巡护步数'||t==='巡护任务'||t==='领骰子'||t.includes('做任务领骰子')||t.includes('更多巡护步数');"
    "});"
    "if(isTaskDrawerVisible){state.diceCount=0;return true;}"
    "const h=window.innerHeight;"
    "const bottomEls=Array.from(document.querySelectorAll('*')).filter(el=>{"
    "const r=el.getBoundingClientRect();"
    "return r.top>h*0.4&&r.width>0&&r.height>0&&r.width<120&&r.height<60;"
    "});"
    "for(let el of bottomEls){"
    "const t=(el.innerText||el.textContent||'').trim();"
    "if(t==='0'||t==='0个'||t==='x0'||t==='X0'||t==='0/5'||t==='0次'||t==='0个骰子'){state.diceCount=0;return true;}"
    "const m=t.match(/^[xX]?(\\d+)(?:个|次)?$/);"
    "if(m){const c=parseInt(m[1],10);if(c===0){state.diceCount=0;return true;}else if(c>0&&c<100){state.diceCount=c;}}"
    "}"
    "return false;"
    "}"
    "function monopolyStep(){"
    "if(state.isBusy)return;"
    "const now=Date.now();"
    "if(now-state.lastActionTime<1200)return;"
    "const evBtn=findAndClick(['跳过','开心收下','立即收下','收下动物','收下勋章','我知道了','确定','好的'],70);"
    "if(evBtn){"
    "state.isBusy=true;state.lastActionTime=now;"
    "sendLog({type:'STATUS',msg:'保护地大富翁：自动点击【'+evBtn+'】推进事件'});"
    "setTimeout(()=>{state.isBusy=false;},1500);"
    "return;"
    "}"
    // 新版巡护地：不自动关闭弹窗，允许用户自由查看“更多步数”与任务列表
    "if(checkIsOutOfDice()){"
    "if(!state.reportedDone){"
    "state.reportedDone=true;"
    "sendLog({type:'STATUS',msg:'保护地大富翁：今日巡护骰子已全部用尽，巡护圆满完成！'});"
    "}"
    "return;"
    "}"
    // 新版巡护地：保留自动做任务与弹窗事件处理，GO 摇骰子由用户手动点击
    "}"
    "function hookBridge(){"
    "if(!window.AlipayJSBridge||!window.AlipayJSBridge.call)return;"
    "if(window.__afMonopolyHooked)return;"
    "window.__afMonopolyHooked=true;"
    "const _call=window.AlipayJSBridge.call;"
    "window.AlipayJSBridge.call=function(name,params,cb){"
    "if(name==='rpc'&&params&&params.operationType){"
    "const origCb=cb;"
    "cb=function(res){"
    "let dc=undefined;"
    "if(res){"
    "if(res.totalDiceCount!==undefined)dc=Number(res.totalDiceCount);"
    "else if(res.resData&&res.resData.totalDiceCount!==undefined)dc=Number(res.resData.totalDiceCount);"
    "else if(res.diceCount!==undefined)dc=Number(res.diceCount);"
    "else if(res.resData&&res.resData.diceCount!==undefined)dc=Number(res.resData.diceCount);"
    "}"
    "if(dc!==undefined){"
    "state.diceCount=dc;"
    "if(dc===0&&!state.reportedDone){state.reportedDone=true;sendLog({type:'STATUS',msg:'保护地大富翁：今日巡护骰子已全部用尽，巡护圆满完成！'});}"
    "}"
    "setTimeout(monopolyStep,500);"
    "if(origCb)origCb(res);"
    "};"
    "}"
    "return _call.apply(window.AlipayJSBridge,[name,params,cb]);"
    "};"
    "}"
    "hookBridge();"
    "setTimeout(tryOpenDrawerOnce,600);"
    "setTimeout(monopolyStep,600);"
    "setInterval(monopolyStep,1200);"
    "sendLog({type:'STATUS',msg:'保护地大富翁：自动掷骰巡护已就绪'});"
    "return'monopoly-autopilot-installed';})()";
    
    void (*runJavaScript)(id, SEL, NSString *, void (^)(id, NSError *)) = (void *)objc_msgSend;
    runJavaScript(webView, evaluate, script, ^(id result, NSError *error) {
        NSLog(@"[AntForestPatrol] monopoly hook result: %@ error: %@", result, error);
    });
}

static void installPatrolAutoPilot(id controller) {
    NSURL *curUrl = urlFromController(controller);
    if (isNewPatrolURL(curUrl, controller)) {
        if ([AntForestManager sharedInstance].enableAutoPatrolNew) {
            installMonopolyAutoPilot(controller);
        }
    }
}

static void installEarnEnergyCollector(id controller) {
    static const void *collectorKey = &collectorKey;
    if (objc_getAssociatedObject(controller, collectorKey)) return;
    objc_setAssociatedObject(controller, collectorKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    id webView = [controller respondsToSelector:@selector(webView)] ? ((id (*)(id, SEL))objc_msgSend)(controller, @selector(webView)) : findWebViewInController(controller);
    SEL evaluate = @selector(evaluateJavaScript:completionHandler:);
    if (![webView respondsToSelector:evaluate]) return;
    NSString *script = @"(()=>{if(window.__antForestEarnCollectorInstalled)return 'installed';window.__antForestEarnCollectorInstalled=1;function initEarn(){const c=document.getElementById('J_treeCanvas')||document.querySelector('canvas');if(!c)return false;const p={active:true,hits:[]};window.__antForestEarnCollector=p;const tap=r=>{if(!p.active)return;const now=Date.now(),x=r.x+r.w/2,y=r.y+r.h/2,old=p.hits.find(q=>Math.abs(q.x-x)<55&&Math.abs(q.y-y)<80&&now-q.t<850);if(old)return;p.hits=p.hits.filter(q=>now-q.t<850);p.hits.push({x,y,t:now});const b=c.getBoundingClientRect(),cx=b.left+x*b.width/c.width,cy=b.top+y*b.height/c.height,t={identifier:now%1000000,target:c,clientX:cx,clientY:cy,pageX:cx,pageY:cy,screenX:cx,screenY:cy};try{const q=new Touch(t);c.dispatchEvent(new TouchEvent('touchstart',{bubbles:true,cancelable:true,touches:[q],targetTouches:[q],changedTouches:[q]}));setTimeout(()=>c.dispatchEvent(new TouchEvent('touchend',{bubbles:true,cancelable:true,touches:[],targetTouches:[],changedTouches:[q]})),12)}catch(_){}};const rect=d=>{try{if(!d||d.byteLength!==192)return null;const f=new Float32Array(d.buffer||d,d.byteOffset||0,24),xs=[f[0],f[6],f[12],f[18]],ys=[f[1],f[7],f[13],f[19]];if(!xs.every(Number.isFinite)||!ys.every(Number.isFinite))return null;const x=Math.min(...xs),y=Math.min(...ys),w=Math.max(...xs)-x,h=Math.max(...ys)-y;return w>=70&&w<=130&&h>=70&&h<=130?{x,y,w,h}:null}catch(_){return null}};const b=window.AlipayJSBridge;if(b&&b.call&&!b.__afEarnCollector){b.__afEarnCollector=1;const f=b.call;b.call=function(handler,data){if(/settlementWhackMole/.test(String(data&&data.operationType||'')))p.active=false;return f.apply(this,arguments)}}const hook=P=>{if(!P||P.__afEarnCollector)return;P.__afEarnCollector=1;const f=P.bufferSubData;if(f)P.bufferSubData=function(target,offset,data,...a){const r=this.canvas===c&&rect(data);if(r)tap(r);return f.call(this,target,offset,data,...a)}};hook(window.WebGLRenderingContext&&WebGLRenderingContext.prototype);hook(window.WebGL2RenderingContext&&WebGL2RenderingContext.prototype);return true}if(!initEarn()){const timer=setInterval(()=>{if(initEarn())clearInterval(timer)},300)}return 'installed'})()";
    void (*runJavaScript)(id, SEL, NSString *, void (^)(id, NSError *)) = (void *)objc_msgSend;
    runJavaScript(webView, evaluate, script, ^(id result, NSError *error) {
        if (error || ![result isEqual:@"installed"]) {
            objc_setAssociatedObject(controller, collectorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ installEarnEnergyCollector(controller); });
        }
    });
}

@interface AntForestFriendRankPanel : UIViewController <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UISegmentedControl *segment;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) NSArray *rankRows;
@end

@interface AntForestLogPanel : UIViewController <UITableViewDataSource>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UILabel *todayLabel;
@property (nonatomic, strong) UILabel *totalLabel;
@property (nonatomic, strong) UILabel *statusLabel;
// v4.7.43: 首页任务完成度速览（待办置顶）
@property (nonatomic, strong) UILabel *afOverviewLabel;
// v3.2.51: removed unused intervalButton property
@end

@interface AntForestSchedulePanel : UIViewController <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIDatePicker *picker;
@property (nonatomic, strong) UIButton *saveButton;
@property (nonatomic, strong) UILabel *emptyLabel;
@property (nonatomic) NSInteger editingIndex;
@end

@interface AntForestIntervalPanel : UIViewController
@end

@interface AntForestStepSimulatorPanel : UIViewController
@property (nonatomic, strong) UISwitch *enabledSwitch;
@property (nonatomic, strong) UITextField *minField;
@property (nonatomic, strong) UITextField *maxField;
@property (nonatomic, strong) UISegmentedControl *modeControl;
@property (nonatomic, strong) UILabel *statusLabel;
@end

@interface AntForestSettingsPanel : UIViewController
@property (nonatomic, strong) UIButton *rewardButton;
@end

@interface AntForestWaterPanel : UIViewController <UITableViewDataSource, UITableViewDelegate, UISearchResultsUpdating>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) NSArray<NSString *> *friendIds;
@property (nonatomic, strong) NSArray<NSString *> *filteredFriendIds;
@property (nonatomic, strong) UISearchController *searchController;
@end

// v4.7.69: 好友黑名单列表勾选面板（复用浇水好友列表模式）
@interface AntForestBlacklistPanel : UIViewController <UITableViewDataSource, UITableViewDelegate, UISearchResultsUpdating>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) NSArray<NSString *> *friendIds;
@property (nonatomic, strong) NSArray<NSString *> *filteredFriendIds;
@property (nonatomic, strong) UISearchController *searchController;
@end

@interface AntForestWaterSchedulePanel : UIViewController <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIDatePicker *picker;
@property (nonatomic, strong) UIButton *saveButton;
@property (nonatomic) NSInteger editingIndex;
@end

@implementation AntForestIntervalPanel
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:0.96 green:0.98 blue:0.96 alpha:1.0];
    // v3.2.51: 渐变头部 banner
    UIView *banner = [[UIView alloc] init]; banner.translatesAutoresizingMaskIntoConstraints = NO;
    CAGradientLayer *bannerGrad = [CAGradientLayer layer]; bannerGrad.frame = CGRectMake(0, 0, 1000, 150); bannerGrad.colors = @[(__bridge id)[UIColor colorWithRed:0.03 green:0.52 blue:0.26 alpha:1.0].CGColor, (__bridge id)[UIColor colorWithRed:0.16 green:0.74 blue:0.42 alpha:1.0].CGColor]; bannerGrad.startPoint = CGPointMake(0, 0); bannerGrad.endPoint = CGPointMake(1, 1); [banner.layer insertSublayer:bannerGrad atIndex:0];
    UIView *bannerIcon = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 46, 46)]; bannerIcon.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.20]; bannerIcon.layer.cornerRadius = 23;
    UIImageView *bannerGlyph = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"timer"]]; bannerGlyph.tintColor = [UIColor whiteColor]; bannerGlyph.frame = CGRectMake(12, 12, 22, 22); [bannerIcon addSubview:bannerGlyph];
    [banner addSubview:bannerIcon];
    // 数据条
    UIView *valueCard = [[UIView alloc] init]; valueCard.backgroundColor = [UIColor whiteColor]; valueCard.layer.cornerRadius = 16; valueCard.layer.shadowColor = [UIColor colorWithRed:0.05 green:0.20 blue:0.10 alpha:0.08].CGColor; valueCard.layer.shadowOpacity = 1.0; valueCard.layer.shadowRadius = 6; valueCard.layer.shadowOffset = CGSizeMake(0, 2); valueCard.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *title = [[UILabel alloc] init]; title.text = @"后台循环间隔"; title.font = [UIFont boldSystemFontOfSize:24]; title.textColor = [UIColor whiteColor]; title.translatesAutoresizingMaskIntoConstraints = NO;
    UISlider *slider = [[UISlider alloc] init]; slider.minimumValue = 1; slider.maximumValue = 60; slider.value = [NSUserDefaults.standardUserDefaults integerForKey:@"backgroundIntervalMinutes"] ?: 5; slider.tintColor = [UIColor colorWithRed:0.06 green:0.62 blue:0.32 alpha:1.0]; slider.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *value = [[UILabel alloc] init]; value.font = [UIFont systemFontOfSize:34 weight:UIFontWeightBold]; value.textColor = [UIColor colorWithRed:0.06 green:0.62 blue:0.32 alpha:1.0]; value.textAlignment = NSTextAlignmentCenter; value.translatesAutoresizingMaskIntoConstraints = NO;
    void (^update)(void) = ^{ value.text = [NSString stringWithFormat:@"%d 分钟", (int)lroundf(slider.value)]; };
    update();
    [slider addAction:[UIAction actionWithHandler:^(__unused UIAction *action) { slider.value = roundf(slider.value); update(); }] forControlEvents:UIControlEventValueChanged];
    UIButton *save = [UIButton buttonWithType:UIButtonTypeCustom];
    // v3.2.51: 渐变渲染为圆角背景图，文字由 setTitle 置于其上，不再被渐变层遮挡。
    CGSize saveSz = CGSizeMake(260, 50);
    UIGraphicsImageRenderer *saveRenderer = [[UIGraphicsImageRenderer alloc] initWithSize:saveSz];
    UIImage *saveBg = [saveRenderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, saveSz.width, saveSz.height) cornerRadius:25] addClip];
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[] = {0.12f, 0.70f, 0.36f, 1.0f, 0.04f, 0.55f, 0.27f, 1.0f};
        CGFloat locs[] = {0.0f, 1.0f};
        CGGradientRef g = CGGradientCreateWithColorComponents(cs, comps, locs, 2);
        CGContextDrawLinearGradient(c, g, CGPointMake(0, 0), CGPointMake(saveSz.width, 0), 0);
        CGGradientRelease(g);
        CGColorSpaceRelease(cs);
    }];
    [save setBackgroundImage:saveBg forState:UIControlStateNormal];
    [save setTitle:@"保存" forState:UIControlStateNormal]; [save setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal]; save.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold]; save.layer.cornerRadius = 25; save.layer.masksToBounds = YES; save.translatesAutoresizingMaskIntoConstraints = NO;
    [save addAction:[UIAction actionWithHandler:^(__unused UIAction *action) { NSInteger minutes = lroundf(slider.value); AntForestManager *manager = AntForestManager.sharedInstance; manager.collectInterval = minutes * 60; [NSUserDefaults.standardUserDefaults setInteger:minutes forKey:@"backgroundIntervalMinutes"]; if (manager.enableAutoCollect && manager.enableBackgroundLoop) [manager startAutoCollectTimerWithInterval:manager.collectInterval]; [self dismissViewControllerAnimated:YES completion:nil]; }] forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:banner]; [self.view addSubview:valueCard]; [self.view addSubview:title]; [valueCard addSubview:value]; [valueCard addSubview:slider]; [self.view addSubview:save];
    [NSLayoutConstraint activateConstraints:@[
        [banner.topAnchor constraintEqualToAnchor:self.view.topAnchor], [banner.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor], [banner.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor], [banner.heightAnchor constraintEqualToConstant:150],
        [bannerIcon.centerXAnchor constraintEqualToAnchor:banner.centerXAnchor], [bannerIcon.topAnchor constraintEqualToAnchor:banner.safeAreaLayoutGuide.topAnchor constant:28],
        [title.topAnchor constraintEqualToAnchor:banner.bottomAnchor constant:-44], [title.centerXAnchor constraintEqualToAnchor:banner.centerXAnchor],
        [valueCard.topAnchor constraintEqualToAnchor:banner.bottomAnchor constant:28], [valueCard.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:24], [valueCard.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-24],
        [value.topAnchor constraintEqualToAnchor:valueCard.topAnchor constant:20], [value.leadingAnchor constraintEqualToAnchor:valueCard.leadingAnchor], [value.trailingAnchor constraintEqualToAnchor:valueCard.trailingAnchor],
        [slider.topAnchor constraintEqualToAnchor:value.bottomAnchor constant:16], [slider.leadingAnchor constraintEqualToAnchor:valueCard.leadingAnchor constant:20], [slider.trailingAnchor constraintEqualToAnchor:valueCard.trailingAnchor constant:-20], [slider.bottomAnchor constraintEqualToAnchor:valueCard.bottomAnchor constant:-20],
        [save.topAnchor constraintEqualToAnchor:valueCard.bottomAnchor constant:32], [save.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor], [save.widthAnchor constraintEqualToConstant:260], [save.heightAnchor constraintEqualToConstant:50],
    ]];
}
@end

@implementation AntForestSchedulePanel

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"定时收取设置";
    self.editingIndex = NSNotFound;
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;

    UIView *enabledCard = [[UIView alloc] init]; enabledCard.backgroundColor = UIColor.systemBackgroundColor; enabledCard.layer.cornerRadius = 16; enabledCard.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *enabledTitle = [[UILabel alloc] init]; enabledTitle.text = @"启用每日定时收取"; enabledTitle.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold]; enabledTitle.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *enabledDetail = [[UILabel alloc] init]; enabledDetail.text = @"仅收取好友与自己的成熟能量"; enabledDetail.font = [UIFont systemFontOfSize:12]; enabledDetail.textColor = UIColor.secondaryLabelColor; enabledDetail.translatesAutoresizingMaskIntoConstraints = NO;
    UISwitch *enabled = [[UISwitch alloc] init]; enabled.on = [AntForestManager sharedInstance].enableScheduledCollect; [enabled addTarget:self action:@selector(toggle:) forControlEvents:UIControlEventValueChanged]; enabled.translatesAutoresizingMaskIntoConstraints = NO;
    [enabledCard addSubview:enabledTitle]; [enabledCard addSubview:enabledDetail]; [enabledCard addSubview:enabled];

    self.picker = [[UIDatePicker alloc] init];
    self.picker.datePickerMode = UIDatePickerModeTime;
    if (@available(iOS 13.4, *)) {
        self.picker.preferredDatePickerStyle = UIDatePickerStyleCompact;
    }
    self.saveButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.saveButton setTitle:@"添加时间" forState:UIControlStateNormal];
    self.saveButton.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    self.saveButton.backgroundColor = [UIColor colorWithRed:0.07 green:0.31 blue:0.18 alpha:1.0];
    [self.saveButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    self.saveButton.layer.cornerRadius = 8;
    self.saveButton.contentEdgeInsets = UIEdgeInsetsMake(6, 14, 6, 14);
    [self.saveButton addTarget:self action:@selector(addTime) forControlEvents:UIControlEventTouchUpInside];

    UIView *addCard = [[UIView alloc] init]; addCard.backgroundColor = UIColor.systemBackgroundColor; addCard.layer.cornerRadius = 16; addCard.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *addTitle = [[UILabel alloc] init]; addTitle.text = @"添加定时收取时间"; addTitle.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold]; addTitle.translatesAutoresizingMaskIntoConstraints = NO;
    UIStackView *bar = [[UIStackView alloc] initWithArrangedSubviews:@[self.picker, self.saveButton]];
    bar.spacing = 16; bar.alignment = UIStackViewAlignmentCenter; bar.translatesAutoresizingMaskIntoConstraints = NO;
    [addCard addSubview:addTitle]; [addCard addSubview:bar];

    UILabel *sectionTitle = [[UILabel alloc] init]; sectionTitle.text = @"已添加的定时时间"; sectionTitle.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold]; sectionTitle.textColor = UIColor.secondaryLabelColor; sectionTitle.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    self.tableView.dataSource = self; self.tableView.delegate = self; self.tableView.backgroundColor = UIColor.clearColor; self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.emptyLabel = [[UILabel alloc] init]; self.emptyLabel.text = @"尚未添加定时任务"; self.emptyLabel.font = [UIFont systemFontOfSize:14]; self.emptyLabel.textColor = UIColor.secondaryLabelColor; self.emptyLabel.textAlignment = NSTextAlignmentCenter; self.emptyLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:enabledCard]; [self.view addSubview:addCard]; [self.view addSubview:sectionTitle]; [self.view addSubview:self.tableView]; [self.view addSubview:self.emptyLabel];
    [NSLayoutConstraint activateConstraints:@[
        [enabledCard.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:16], [enabledCard.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16], [enabledCard.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16], [enabledCard.heightAnchor constraintEqualToConstant:70],
        [enabledTitle.topAnchor constraintEqualToAnchor:enabledCard.topAnchor constant:14], [enabledTitle.leadingAnchor constraintEqualToAnchor:enabledCard.leadingAnchor constant:16],
        [enabledDetail.topAnchor constraintEqualToAnchor:enabledTitle.bottomAnchor constant:4], [enabledDetail.leadingAnchor constraintEqualToAnchor:enabledTitle.leadingAnchor],
        [enabled.centerYAnchor constraintEqualToAnchor:enabledCard.centerYAnchor], [enabled.trailingAnchor constraintEqualToAnchor:enabledCard.trailingAnchor constant:-16],
        [addCard.topAnchor constraintEqualToAnchor:enabledCard.bottomAnchor constant:12], [addCard.leadingAnchor constraintEqualToAnchor:enabledCard.leadingAnchor], [addCard.trailingAnchor constraintEqualToAnchor:enabledCard.trailingAnchor], [addCard.heightAnchor constraintEqualToConstant:74],
        [addTitle.topAnchor constraintEqualToAnchor:addCard.topAnchor constant:12], [addTitle.leadingAnchor constraintEqualToAnchor:addCard.leadingAnchor constant:16],
        [bar.topAnchor constraintEqualToAnchor:addTitle.bottomAnchor constant:6], [bar.leadingAnchor constraintEqualToAnchor:addCard.leadingAnchor constant:16],
        [sectionTitle.topAnchor constraintEqualToAnchor:addCard.bottomAnchor constant:18], [sectionTitle.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:24],
        [self.tableView.topAnchor constraintEqualToAnchor:sectionTitle.bottomAnchor constant:2],
        [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.tableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.emptyLabel.topAnchor constraintEqualToAnchor:sectionTitle.bottomAnchor constant:38], [self.emptyLabel.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
    ]];
    [self updateEmptyState];
}

- (void)close {
    if (self.navigationController.viewControllers.count > 1) [self.navigationController popViewControllerAnimated:YES];
    else [self dismissViewControllerAnimated:YES completion:nil];
}
- (void)updateEmptyState { self.emptyLabel.hidden = [AntForestManager sharedInstance].scheduledTimes.count > 0; }
- (void)toggle:(UISwitch *)sender {
    AntForestManager *manager = AntForestManager.sharedInstance;
    manager.enableScheduledCollect = sender.on;
    [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:@"enableScheduledCollect"];
    if (sender.on) [manager startScheduledCollectTimer]; else { [manager.scheduledCollectTimer invalidate]; manager.scheduledCollectTimer = nil; }
}
- (void)addTime {
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init]; formatter.dateFormat = @"HH:mm";
    NSString *time = [formatter stringFromDate:self.picker.date];
    NSMutableArray *times = [[AntForestManager sharedInstance].scheduledTimes mutableCopy] ?: NSMutableArray.array;
    if (self.editingIndex != NSNotFound) [times removeObjectAtIndex:self.editingIndex];
    if (![times containsObject:time]) [times addObject:time];
    [times sortUsingSelector:@selector(compare:)];
    [AntForestManager sharedInstance].scheduledTimes = times;
    [NSUserDefaults.standardUserDefaults setObject:times forKey:@"scheduledCollectTimes"];
    self.editingIndex = NSNotFound;
    [self.saveButton setTitle:@"添加时间" forState:UIControlStateNormal];
    [self.tableView reloadData];
    [self updateEmptyState];
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return [AntForestManager sharedInstance].scheduledTimes.count; }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"time"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"time"];
    NSString *timeStr = [AntForestManager sharedInstance].scheduledTimes[indexPath.row];
    NSMutableAttributedString *attr = [[NSMutableAttributedString alloc] initWithString:timeStr attributes:@{
        NSFontAttributeName: [UIFont monospacedDigitSystemFontOfSize:18 weight:UIFontWeightSemibold],
        NSForegroundColorAttributeName: UIColor.labelColor
    }];
    NSAttributedString *hint = [[NSAttributedString alloc] initWithString:@"   点击修改" attributes:@{
        NSFontAttributeName: [UIFont systemFontOfSize:12 weight:UIFontWeightRegular],
        NSForegroundColorAttributeName: UIColor.secondaryLabelColor
    }];
    [attr appendAttributedString:hint];
    cell.textLabel.attributedText = attr;
    cell.imageView.image = [UIImage systemImageNamed:@"clock.fill"];
    cell.imageView.tintColor = [UIColor colorWithRed:0.07 green:0.31 blue:0.18 alpha:1.0];
    
    UIButton *trashBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    trashBtn.frame = CGRectMake(0, 0, 36, 36);
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightRegular];
    [trashBtn setImage:[UIImage systemImageNamed:@"trash" withConfiguration:config] forState:UIControlStateNormal];
    trashBtn.tintColor = [UIColor colorWithRed:0.90 green:0.25 blue:0.25 alpha:1.0];
    trashBtn.tag = indexPath.row;
    [trashBtn addTarget:self action:@selector(handleDeleteButton:) forControlEvents:UIControlEventTouchUpInside];
    cell.accessoryView = trashBtn;
    return cell;
}
- (void)handleDeleteButton:(UIButton *)sender {
    NSInteger row = sender.tag;
    NSMutableArray *times = [[AntForestManager sharedInstance].scheduledTimes mutableCopy];
    if (row < times.count) {
        [times removeObjectAtIndex:row];
        [AntForestManager sharedInstance].scheduledTimes = times;
        [NSUserDefaults.standardUserDefaults setObject:times forKey:@"scheduledCollectTimes"];
        [self.tableView reloadData];
        [self updateEmptyState];
    }
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSString *currentTime = [AntForestManager sharedInstance].scheduledTimes[indexPath.row];
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.dateFormat = @"HH:mm";
    NSDate *currentDate = [formatter dateFromString:currentTime] ?: [NSDate date];
    
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"修改定时收取时间"
                                                                   message:nil
                                                            preferredStyle:UIAlertControllerStyleAlert];
    UIViewController *vc = [[UIViewController alloc] init];
    vc.preferredContentSize = CGSizeMake(270, 160);
    UIDatePicker *picker = [[UIDatePicker alloc] initWithFrame:CGRectMake(0, 0, 270, 160)];
    picker.datePickerMode = UIDatePickerModeTime;
    if (@available(iOS 13.4, *)) {
        picker.preferredDatePickerStyle = UIDatePickerStyleWheels;
    }
    picker.date = currentDate;
    [vc.view addSubview:picker];
    [alert setValue:vc forKey:@"contentViewController"];
    
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"保存修改" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        NSString *newTime = [formatter stringFromDate:picker.date];
        NSMutableArray *times = [[AntForestManager sharedInstance].scheduledTimes mutableCopy] ?: NSMutableArray.array;
        if (indexPath.row < times.count) {
            [times removeObjectAtIndex:indexPath.row];
        }
        if (![times containsObject:newTime]) {
            [times addObject:newTime];
        }
        [times sortUsingSelector:@selector(compare:)];
        [AntForestManager sharedInstance].scheduledTimes = times;
        [NSUserDefaults.standardUserDefaults setObject:times forKey:@"scheduledCollectTimes"];
        [weakSelf.tableView reloadData];
        [weakSelf updateEmptyState];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (style != UITableViewCellEditingStyleDelete) return;
    NSMutableArray *times = [[AntForestManager sharedInstance].scheduledTimes mutableCopy]; [times removeObjectAtIndex:indexPath.row]; [AntForestManager sharedInstance].scheduledTimes = times; [NSUserDefaults.standardUserDefaults setObject:times forKey:@"scheduledCollectTimes"]; [tableView deleteRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationAutomatic];
    [self updateEmptyState];
}
@end

@implementation AntForestWaterSchedulePanel

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"定时浇水设置";
    self.editingIndex = NSNotFound;
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    
    UIView *addCard = [[UIView alloc] init]; addCard.backgroundColor = UIColor.systemBackgroundColor; addCard.layer.cornerRadius = 16; addCard.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *addTitle = [[UILabel alloc] init]; addTitle.text = @"添加定时浇水时间"; addTitle.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold]; addTitle.translatesAutoresizingMaskIntoConstraints = NO;
    
    self.picker = [[UIDatePicker alloc] init]; self.picker.datePickerMode = UIDatePickerModeTime;
    if (@available(iOS 13.4, *)) {
        self.picker.preferredDatePickerStyle = UIDatePickerStyleCompact;
    }
    self.saveButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.saveButton setTitle:@"添加时间" forState:UIControlStateNormal];
    self.saveButton.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    self.saveButton.backgroundColor = [UIColor colorWithRed:0.07 green:0.31 blue:0.18 alpha:1.0];
    [self.saveButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    self.saveButton.layer.cornerRadius = 8;
    self.saveButton.contentEdgeInsets = UIEdgeInsetsMake(6, 14, 6, 14);
    [self.saveButton addTarget:self action:@selector(addTime) forControlEvents:UIControlEventTouchUpInside];
    
    UIStackView *bar = [[UIStackView alloc] initWithArrangedSubviews:@[self.picker, self.saveButton]];
    bar.spacing = 16; bar.alignment = UIStackViewAlignmentCenter; bar.translatesAutoresizingMaskIntoConstraints = NO;
    [addCard addSubview:addTitle]; [addCard addSubview:bar];
    
    UILabel *sectionTitle = [[UILabel alloc] init]; sectionTitle.text = @"已添加的定时时间"; sectionTitle.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold]; sectionTitle.textColor = UIColor.secondaryLabelColor; sectionTitle.translatesAutoresizingMaskIntoConstraints = NO;
    
    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    self.tableView.dataSource = self; self.tableView.delegate = self; self.tableView.backgroundColor = UIColor.clearColor; self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    
    [self.view addSubview:addCard]; [self.view addSubview:sectionTitle]; [self.view addSubview:self.tableView];
    [NSLayoutConstraint activateConstraints:@[
        [addCard.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:16],
        [addCard.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [addCard.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [addCard.heightAnchor constraintEqualToConstant:74],
        [addTitle.topAnchor constraintEqualToAnchor:addCard.topAnchor constant:12],
        [addTitle.leadingAnchor constraintEqualToAnchor:addCard.leadingAnchor constant:16],
        [bar.topAnchor constraintEqualToAnchor:addTitle.bottomAnchor constant:6],
        [bar.leadingAnchor constraintEqualToAnchor:addCard.leadingAnchor constant:16],
        [sectionTitle.topAnchor constraintEqualToAnchor:addCard.bottomAnchor constant:18],
        [sectionTitle.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:24],
        [self.tableView.topAnchor constraintEqualToAnchor:sectionTitle.bottomAnchor constant:2],
        [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.tableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ]];
}

- (void)close { [self.navigationController popViewControllerAnimated:YES]; }
- (void)addTime {
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init]; formatter.dateFormat = @"HH:mm";
    NSString *time = [formatter stringFromDate:self.picker.date];
    NSMutableArray *times = [AntForestManager.sharedInstance.waterScheduledTimes mutableCopy] ?: NSMutableArray.array;
    if (self.editingIndex != NSNotFound) [times removeObjectAtIndex:self.editingIndex];
    if (![times containsObject:time]) [times addObject:time];
    [times sortUsingSelector:@selector(compare:)];
    AntForestManager.sharedInstance.waterScheduledTimes = times;
    [NSUserDefaults.standardUserDefaults setObject:times forKey:@"waterScheduledTimes"];
    self.editingIndex = NSNotFound;
    [self.saveButton setTitle:@"添加时间" forState:UIControlStateNormal];
    [self.tableView reloadData];
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return AntForestManager.sharedInstance.waterScheduledTimes.count; }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"waterTime"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"waterTime"];
    NSString *timeStr = AntForestManager.sharedInstance.waterScheduledTimes[indexPath.row];
    NSMutableAttributedString *attr = [[NSMutableAttributedString alloc] initWithString:timeStr attributes:@{
        NSFontAttributeName: [UIFont monospacedDigitSystemFontOfSize:18 weight:UIFontWeightSemibold],
        NSForegroundColorAttributeName: UIColor.labelColor
    }];
    NSAttributedString *hint = [[NSAttributedString alloc] initWithString:@"   点击修改" attributes:@{
        NSFontAttributeName: [UIFont systemFontOfSize:12 weight:UIFontWeightRegular],
        NSForegroundColorAttributeName: UIColor.secondaryLabelColor
    }];
    [attr appendAttributedString:hint];
    cell.textLabel.attributedText = attr;
    cell.imageView.image = [UIImage systemImageNamed:@"clock.fill"];
    cell.imageView.tintColor = [UIColor colorWithRed:0.07 green:0.31 blue:0.18 alpha:1.0];
    
    UIButton *trashBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    trashBtn.frame = CGRectMake(0, 0, 36, 36);
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightRegular];
    [trashBtn setImage:[UIImage systemImageNamed:@"trash" withConfiguration:config] forState:UIControlStateNormal];
    trashBtn.tintColor = [UIColor colorWithRed:0.90 green:0.25 blue:0.25 alpha:1.0];
    trashBtn.tag = indexPath.row;
    [trashBtn addTarget:self action:@selector(handleDeleteButton:) forControlEvents:UIControlEventTouchUpInside];
    cell.accessoryView = trashBtn;
    return cell;
}
- (void)handleDeleteButton:(UIButton *)sender {
    NSInteger row = sender.tag;
    NSMutableArray *times = [AntForestManager.sharedInstance.waterScheduledTimes mutableCopy];
    if (row < times.count) {
        [times removeObjectAtIndex:row];
        AntForestManager.sharedInstance.waterScheduledTimes = times;
        [NSUserDefaults.standardUserDefaults setObject:times forKey:@"waterScheduledTimes"];
        [self.tableView reloadData];
    }
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSString *currentTime = AntForestManager.sharedInstance.waterScheduledTimes[indexPath.row];
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.dateFormat = @"HH:mm";
    NSDate *currentDate = [formatter dateFromString:currentTime] ?: [NSDate date];
    
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"修改定时浇水时间"
                                                                   message:nil
                                                            preferredStyle:UIAlertControllerStyleAlert];
    UIViewController *vc = [[UIViewController alloc] init];
    vc.preferredContentSize = CGSizeMake(270, 160);
    UIDatePicker *picker = [[UIDatePicker alloc] initWithFrame:CGRectMake(0, 0, 270, 160)];
    picker.datePickerMode = UIDatePickerModeTime;
    if (@available(iOS 13.4, *)) {
        picker.preferredDatePickerStyle = UIDatePickerStyleWheels;
    }
    picker.date = currentDate;
    [vc.view addSubview:picker];
    [alert setValue:vc forKey:@"contentViewController"];
    
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"保存修改" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        NSString *newTime = [formatter stringFromDate:picker.date];
        NSMutableArray *times = [AntForestManager.sharedInstance.waterScheduledTimes mutableCopy] ?: NSMutableArray.array;
        if (indexPath.row < times.count) {
            [times removeObjectAtIndex:indexPath.row];
        }
        if (![times containsObject:newTime]) {
            [times addObject:newTime];
        }
        [times sortUsingSelector:@selector(compare:)];
        AntForestManager.sharedInstance.waterScheduledTimes = times;
        [NSUserDefaults.standardUserDefaults setObject:times forKey:@"waterScheduledTimes"];
        [weakSelf.tableView reloadData];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (style != UITableViewCellEditingStyleDelete) return;
    NSMutableArray *times = [AntForestManager.sharedInstance.waterScheduledTimes mutableCopy]; [times removeObjectAtIndex:indexPath.row]; AntForestManager.sharedInstance.waterScheduledTimes = times; [NSUserDefaults.standardUserDefaults setObject:times forKey:@"waterScheduledTimes"]; [tableView deleteRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationAutomatic];
}
@end

@implementation AntForestWaterPanel

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"好友浇水设置";
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"开始浇水" style:UIBarButtonItemStyleDone target:self action:@selector(confirmStart)];
    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil]; self.searchController.searchResultsUpdater = self; self.searchController.obscuresBackgroundDuringPresentation = NO; self.searchController.searchBar.placeholder = @"搜索好友"; self.navigationItem.searchController = self.searchController;
    
    UIView *options = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 240)];
    
    UIView *card1 = [[UIView alloc] init];
    card1.backgroundColor = UIColor.systemBackgroundColor;
    card1.layer.cornerRadius = 16;
    card1.translatesAutoresizingMaskIntoConstraints = NO;
    
    UILabel *launchLabel = [[UILabel alloc] init]; launchLabel.text = @"打开蚂蚁森林自动浇水"; launchLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold]; launchLabel.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *launchDetail = [[UILabel alloc] init]; launchDetail.text = @"进入森林首页时触发一次"; launchDetail.font = [UIFont systemFontOfSize:12]; launchDetail.textColor = UIColor.secondaryLabelColor; launchDetail.translatesAutoresizingMaskIntoConstraints = NO;
    UISwitch *launchSwitch = [[UISwitch alloc] init]; launchSwitch.on = AntForestManager.sharedInstance.enableWaterOnLaunch; [launchSwitch addTarget:self action:@selector(toggleWaterOnLaunch:) forControlEvents:UIControlEventValueChanged]; launchSwitch.translatesAutoresizingMaskIntoConstraints = NO;
    
    UIView *div1 = [[UIView alloc] init]; div1.backgroundColor = UIColor.systemGray5Color; div1.translatesAutoresizingMaskIntoConstraints = NO;
    
    UILabel *autoLabel = [[UILabel alloc] init]; autoLabel.text = @"启用定时自动浇水"; autoLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold]; autoLabel.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *autoDetail = [[UILabel alloc] init]; autoDetail.text = @"按设定时刻在后台定时浇水"; autoDetail.font = [UIFont systemFontOfSize:12]; autoDetail.textColor = UIColor.secondaryLabelColor; autoDetail.translatesAutoresizingMaskIntoConstraints = NO;
    UISwitch *autoSwitch = [[UISwitch alloc] init]; autoSwitch.on = AntForestManager.sharedInstance.enableAutoWater; [autoSwitch addTarget:self action:@selector(toggleAutoWater:) forControlEvents:UIControlEventValueChanged]; autoSwitch.translatesAutoresizingMaskIntoConstraints = NO;
    
    [card1 addSubview:launchLabel]; [card1 addSubview:launchDetail]; [card1 addSubview:launchSwitch];
    [card1 addSubview:div1];
    [card1 addSubview:autoLabel]; [card1 addSubview:autoDetail]; [card1 addSubview:autoSwitch];
    
    UIView *card2 = [[UIView alloc] init];
    card2.backgroundColor = UIColor.systemBackgroundColor;
    card2.layer.cornerRadius = 16;
    card2.translatesAutoresizingMaskIntoConstraints = NO;
    
    UILabel *amountTitle = [[UILabel alloc] init]; amountTitle.text = @"每次浇水量"; amountTitle.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold]; amountTitle.translatesAutoresizingMaskIntoConstraints = NO;
    UISegmentedControl *amount = [[UISegmentedControl alloc] initWithItems:@[@"10g", @"18g", @"33g", @"66g"]];
    NSInteger index = MAX(0, MIN(3, AntForestManager.sharedInstance.waterEnergyId - 39));
    amount.selectedSegmentIndex = index;
    [amount addTarget:self action:@selector(changeAmount:) forControlEvents:UIControlEventValueChanged];
    amount.translatesAutoresizingMaskIntoConstraints = NO;
    
    UIView *div2 = [[UIView alloc] init]; div2.backgroundColor = UIColor.systemGray5Color; div2.translatesAutoresizingMaskIntoConstraints = NO;
    
    UIButton *scheduleBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [scheduleBtn setTitle:@"定时浇水设置" forState:UIControlStateNormal];
    scheduleBtn.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    scheduleBtn.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    [scheduleBtn addTarget:self action:@selector(showSchedule) forControlEvents:UIControlEventTouchUpInside];
    scheduleBtn.translatesAutoresizingMaskIntoConstraints = NO;
    
    UIImageView *chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    chevron.tintColor = UIColor.systemGray3Color;
    chevron.translatesAutoresizingMaskIntoConstraints = NO;
    
    [card2 addSubview:amountTitle]; [card2 addSubview:amount];
    [card2 addSubview:div2];
    [card2 addSubview:scheduleBtn]; [card2 addSubview:chevron];
    
    [options addSubview:card1]; [options addSubview:card2];
    
    [NSLayoutConstraint activateConstraints:@[
        [card1.topAnchor constraintEqualToAnchor:options.topAnchor constant:10],
        [card1.leadingAnchor constraintEqualToAnchor:options.leadingAnchor constant:16],
        [card1.trailingAnchor constraintEqualToAnchor:options.trailingAnchor constant:-16],
        [card1.heightAnchor constraintEqualToConstant:120],
        
        [launchLabel.topAnchor constraintEqualToAnchor:card1.topAnchor constant:12],
        [launchLabel.leadingAnchor constraintEqualToAnchor:card1.leadingAnchor constant:16],
        [launchDetail.topAnchor constraintEqualToAnchor:launchLabel.bottomAnchor constant:3],
        [launchDetail.leadingAnchor constraintEqualToAnchor:launchLabel.leadingAnchor],
        [launchSwitch.centerYAnchor constraintEqualToAnchor:launchLabel.bottomAnchor constant:1],
        [launchSwitch.trailingAnchor constraintEqualToAnchor:card1.trailingAnchor constant:-16],
        
        [div1.topAnchor constraintEqualToAnchor:card1.topAnchor constant:60],
        [div1.leadingAnchor constraintEqualToAnchor:card1.leadingAnchor constant:16],
        [div1.trailingAnchor constraintEqualToAnchor:card1.trailingAnchor constant:-16],
        [div1.heightAnchor constraintEqualToConstant:1],
        
        [autoLabel.topAnchor constraintEqualToAnchor:div1.bottomAnchor constant:10],
        [autoLabel.leadingAnchor constraintEqualToAnchor:card1.leadingAnchor constant:16],
        [autoDetail.topAnchor constraintEqualToAnchor:autoLabel.bottomAnchor constant:3],
        [autoDetail.leadingAnchor constraintEqualToAnchor:autoLabel.leadingAnchor],
        [autoSwitch.centerYAnchor constraintEqualToAnchor:autoLabel.bottomAnchor constant:1],
        [autoSwitch.trailingAnchor constraintEqualToAnchor:card1.trailingAnchor constant:-16],
        
        [card2.topAnchor constraintEqualToAnchor:card1.bottomAnchor constant:10],
        [card2.leadingAnchor constraintEqualToAnchor:options.leadingAnchor constant:16],
        [card2.trailingAnchor constraintEqualToAnchor:options.trailingAnchor constant:-16],
        [card2.heightAnchor constraintEqualToConstant:98],
        
        [amountTitle.topAnchor constraintEqualToAnchor:card2.topAnchor constant:12],
        [amountTitle.leadingAnchor constraintEqualToAnchor:card2.leadingAnchor constant:16],
        [amount.centerYAnchor constraintEqualToAnchor:amountTitle.centerYAnchor],
        [amount.trailingAnchor constraintEqualToAnchor:card2.trailingAnchor constant:-16],
        [amount.widthAnchor constraintEqualToConstant:200],
        
        [div2.topAnchor constraintEqualToAnchor:card2.topAnchor constant:48],
        [div2.leadingAnchor constraintEqualToAnchor:card2.leadingAnchor constant:16],
        [div2.trailingAnchor constraintEqualToAnchor:card2.trailingAnchor constant:-16],
        [div2.heightAnchor constraintEqualToConstant:1],
        
        [scheduleBtn.topAnchor constraintEqualToAnchor:div2.bottomAnchor constant:8],
        [scheduleBtn.leadingAnchor constraintEqualToAnchor:card2.leadingAnchor constant:16],
        [scheduleBtn.trailingAnchor constraintEqualToAnchor:card2.trailingAnchor constant:-36],
        [scheduleBtn.heightAnchor constraintEqualToConstant:34],
        
        [chevron.centerYAnchor constraintEqualToAnchor:scheduleBtn.centerYAnchor],
        [chevron.trailingAnchor constraintEqualToAnchor:card2.trailingAnchor constant:-16],
    ]];
    
    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped]; self.tableView.dataSource = self; self.tableView.delegate = self; self.tableView.tableHeaderView = options; self.tableView.allowsMultipleSelection = YES; self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.tableView]; [NSLayoutConstraint activateConstraints:@[[self.tableView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor], [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor], [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor], [self.tableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]]];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadFriends) name:@"WaterFriendListUpdated" object:nil];
    [self reloadFriends];
}

- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self reloadFriends]; }
- (void)reloadFriends {
    AntForestManager *manager = AntForestManager.sharedInstance;
    self.friendIds = [[manager.friendsRank allKeys] filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSString *uid, __unused NSDictionary *bindings) { return uid.length > 0 && ![uid isEqualToString:manager.myUserId]; }]];
    self.friendIds = [self.friendIds sortedArrayUsingComparator:^NSComparisonResult(NSString *left, NSString *right) { return [manager.friendsRank[left] integerValue] < [manager.friendsRank[right] integerValue] ? NSOrderedAscending : NSOrderedDescending; }];
    [self updateSearchResultsForSearchController:self.searchController];
}
- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    NSString *query = searchController.searchBar.text.lowercaseString;
    AntForestManager *manager = AntForestManager.sharedInstance;
    self.filteredFriendIds = query.length ? [self.friendIds filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSString *uid, __unused NSDictionary *bindings) { NSDictionary *c = manager.friendsName[uid]; NSString *name = [AntForestManager extractNameFromDictionary:c] ?: @""; return [name.lowercaseString containsString:query]; }]] : self.friendIds;
    [self.tableView reloadData];
}
- (void)refreshFriends { [AntForestManager.sharedInstance refreshWaterFriends]; }
- (void)toggleWaterOnLaunch:(UISwitch *)sender { AntForestManager.sharedInstance.enableWaterOnLaunch = sender.on; [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:@"enableWaterOnLaunch"]; [AntForestManager.sharedInstance recordStage:[NSString stringWithFormat:@"收取 · 打开蚂蚁森林自动浇水已%@", sender.on ? @"开启" : @"关闭"]]; }
- (void)toggleAutoWater:(UISwitch *)sender { AntForestManager *m = AntForestManager.sharedInstance; m.enableAutoWater = sender.on; [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:@"enableAutoWater"]; if (sender.on) [m startScheduledWaterTimer]; else { [m.scheduledWaterTimer invalidate]; m.scheduledWaterTimer = nil; } }
- (void)changeAmount:(UISegmentedControl *)sender { AntForestManager.sharedInstance.waterEnergyId = 39 + sender.selectedSegmentIndex; [NSUserDefaults.standardUserDefaults setInteger:AntForestManager.sharedInstance.waterEnergyId forKey:@"waterEnergyId"]; }
- (void)toggleReminder:(UISwitch *)sender { AntForestManager.sharedInstance.waterReminderEnabled = sender.on; [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:@"waterReminderEnabled"]; }
- (void)showSchedule { [self.navigationController pushViewController:[[AntForestWaterSchedulePanel alloc] init] animated:YES]; }
- (void)confirmStart {
    AntForestManager *manager = AntForestManager.sharedInstance;
    NSUInteger count = manager.waterFriendIds.count; NSInteger grams = manager.waterGrams;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"确认开始浇水？" message:[NSString stringWithFormat:@"已选 %lu 位好友，按每人最多 3 次、每次 %ld g 计算，最多消耗 %ld g。", (unsigned long)count, (long)grams, (long)(count * 3 * grams)] preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"开始浇水" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) { [manager startWateringSelectedFriendsWithReason:@"手动浇水"]; }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 1; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.filteredFriendIds.count; }
- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section { return 46; }
- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, tableView.bounds.size.width, 46)];
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(20, 7, header.bounds.size.width - 110, 32)]; title.autoresizingMask = UIViewAutoresizingFlexibleWidth; title.text = [NSString stringWithFormat:@"好友列表（已选 %lu 位）", (unsigned long)AntForestManager.sharedInstance.waterFriendIds.count]; title.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold]; title.textColor = UIColor.secondaryLabelColor;
    UIButton *refresh = [UIButton buttonWithType:UIButtonTypeSystem]; refresh.frame = CGRectMake(header.bounds.size.width - 84, 4, 68, 36); refresh.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin; [refresh setTitle:@"刷新" forState:UIControlStateNormal]; refresh.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold]; [refresh addTarget:self action:@selector(refreshFriends) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:title]; [header addSubview:refresh]; return header;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"waterFriend"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"waterFriend"];
    NSString *uid = self.filteredFriendIds[indexPath.row]; NSDictionary *contact = AntForestManager.sharedInstance.friendsName[uid]; NSString *name = [AntForestManager extractNameFromDictionary:contact]; cell.textLabel.text = name.length ? name : @"好友"; cell.accessoryType = [AntForestManager.sharedInstance.waterFriendIds containsObject:uid] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone; return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    NSString *uid = self.filteredFriendIds[indexPath.row]; NSMutableArray *selected = [AntForestManager.sharedInstance.waterFriendIds mutableCopy] ?: NSMutableArray.array; if ([selected containsObject:uid]) [selected removeObject:uid]; else [selected addObject:uid]; AntForestManager.sharedInstance.waterFriendIds = selected; [NSUserDefaults.standardUserDefaults setObject:selected forKey:@"waterFriendIds"]; [tableView deselectRowAtIndexPath:indexPath animated:YES]; [self.tableView reloadData];
}
@end

// v4.7.69: 好友黑名单列表勾选面板
@implementation AntForestBlacklistPanel

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"好友黑名单";
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];
    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil]; self.searchController.searchResultsUpdater = self; self.searchController.obscuresBackgroundDuringPresentation = NO; self.searchController.searchBar.placeholder = @"搜索好友"; self.navigationItem.searchController = self.searchController;
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 58)];
    UILabel *tip = [[UILabel alloc] initWithFrame:CGRectMake(20, 8, header.bounds.size.width - 40, 42)]; tip.autoresizingMask = UIViewAutoresizingFlexibleWidth; tip.numberOfLines = 0; tip.font = [UIFont systemFontOfSize:12]; tip.textColor = UIColor.secondaryLabelColor; tip.text = @"勾选的好友将不被收取能量、不被浇水（按 uid 精确屏蔽）。带 ✓ 表示已屏蔽。";
    [header addSubview:tip];
    self.tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped]; self.tableView.dataSource = self; self.tableView.delegate = self; self.tableView.tableHeaderView = header; self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.tableView]; [NSLayoutConstraint activateConstraints:@[[self.tableView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor], [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor], [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor], [self.tableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]]];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(afBlReloadFriends) name:@"WaterFriendListUpdated" object:nil];
    [self afBlReloadFriends];
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self afBlReloadFriends]; }
- (void)afBlReloadFriends {
    AntForestManager *manager = AntForestManager.sharedInstance;
    self.friendIds = [[manager.friendsRank allKeys] filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSString *uid, __unused NSDictionary *bindings) { return uid.length > 0 && ![uid isEqualToString:manager.myUserId]; }]];
    self.friendIds = [self.friendIds sortedArrayUsingComparator:^NSComparisonResult(NSString *left, NSString *right) { return [manager.friendsRank[left] integerValue] < [manager.friendsRank[right] integerValue] ? NSOrderedAscending : NSOrderedDescending; }];
    NSString *query = self.searchController.searchBar.text.lowercaseString;
    self.filteredFriendIds = query.length ? [self.friendIds filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSString *uid, __unused NSDictionary *bindings) { NSDictionary *c = manager.friendsName[uid]; NSString *name = [AntForestManager extractNameFromDictionary:c] ?: @""; return [name.lowercaseString containsString:query]; }]] : self.friendIds;
    [self.tableView reloadData];
}
- (void)updateSearchResultsForSearchController:(UISearchController *)searchController { [self afBlReloadFriends]; }
- (void)afBlRefreshFriends { [AntForestManager.sharedInstance refreshWaterFriends]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 1; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.filteredFriendIds.count; }
- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section { return 40; }
- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    UIView *h = [[UIView alloc] initWithFrame:CGRectMake(0, 0, tableView.bounds.size.width, 40)];
    UILabel *t = [[UILabel alloc] initWithFrame:CGRectMake(20, 6, h.bounds.size.width - 110, 28)]; t.autoresizingMask = UIViewAutoresizingFlexibleWidth; t.text = [NSString stringWithFormat:@"好友（已屏蔽 %lu 位）", (unsigned long)AntForestManager.sharedInstance.afFriendBlacklistUids.count]; t.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold]; t.textColor = UIColor.secondaryLabelColor;
    UIButton *refresh = [UIButton buttonWithType:UIButtonTypeSystem]; refresh.frame = CGRectMake(h.bounds.size.width - 84, 2, 68, 36); refresh.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin; [refresh setTitle:@"刷新" forState:UIControlStateNormal]; refresh.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold]; [refresh addTarget:self action:@selector(afBlRefreshFriends) forControlEvents:UIControlEventTouchUpInside];
    [h addSubview:t]; [h addSubview:refresh]; return h;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"blacklistFriend"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"blacklistFriend"];
    NSString *uid = self.filteredFriendIds[indexPath.row]; NSDictionary *contact = AntForestManager.sharedInstance.friendsName[uid]; NSString *name = [AntForestManager extractNameFromDictionary:contact]; cell.textLabel.text = name.length ? name : @"好友"; cell.accessoryType = [AntForestManager.sharedInstance.afFriendBlacklistUids containsObject:uid] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone; return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    NSString *uid = self.filteredFriendIds[indexPath.row]; AntForestManager *m = AntForestManager.sharedInstance; NSMutableArray *selected = [m.afFriendBlacklistUids mutableCopy] ?: NSMutableArray.array; if ([selected containsObject:uid]) [selected removeObject:uid]; else [selected addObject:uid]; [m afSetFriendBlacklistUids:selected]; NSDictionary *contact = m.friendsName[uid]; NSString *name = [AntForestManager extractNameFromDictionary:contact] ?: uid; [m recordStage:[NSString stringWithFormat:@"好友黑名单 · %@「%@」，当前 %lu 位", [selected containsObject:uid] ? @"已屏蔽" : @"已解除", name, (unsigned long)selected.count]]; [tableView deselectRowAtIndexPath:indexPath animated:YES]; [self.tableView reloadData];
}
@end

@implementation AntForestStepSimulatorPanel

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"步数模拟设置";
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    AFStepSimulator *simulator = AFStepSimulator.shared;
    [simulator installAvailableHooks];
    
    UIView *card = [[UIView alloc] init]; card.backgroundColor = UIColor.systemBackgroundColor; card.layer.cornerRadius = 16; card.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *enabledTitle = [[UILabel alloc] init]; enabledTitle.text = @"启用步数模拟"; enabledTitle.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold]; enabledTitle.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *enabledDetail = [[UILabel alloc] init]; enabledDetail.text = @"关闭后立即恢复支付宝读取到的真实步数"; enabledDetail.font = [UIFont systemFontOfSize:12]; enabledDetail.textColor = UIColor.secondaryLabelColor; enabledDetail.translatesAutoresizingMaskIntoConstraints = NO;
    self.enabledSwitch = [[UISwitch alloc] init]; self.enabledSwitch.on = simulator.enabled; self.enabledSwitch.translatesAutoresizingMaskIntoConstraints = NO;
    [self.enabledSwitch addTarget:self action:@selector(toggleEnabled:) forControlEvents:UIControlEventValueChanged];
    
    UIView *rangeCard = [[UIView alloc] init]; rangeCard.backgroundColor = UIColor.systemBackgroundColor; rangeCard.layer.cornerRadius = 16; rangeCard.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *rangeTitle = [[UILabel alloc] init]; rangeTitle.text = @"步数范围"; rangeTitle.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold]; rangeTitle.translatesAutoresizingMaskIntoConstraints = NO;
    self.minField = [self numberFieldWithText:[NSString stringWithFormat:@"%ld", (long)simulator.minStep] placeholder:@"最小值"];
    self.maxField = [self numberFieldWithText:[NSString stringWithFormat:@"%ld", (long)simulator.maxStep] placeholder:@"最大值"];
    UILabel *separator = [[UILabel alloc] init]; separator.text = @"至"; separator.textColor = UIColor.secondaryLabelColor; separator.font = [UIFont systemFontOfSize:14]; separator.translatesAutoresizingMaskIntoConstraints = NO;
    UIStackView *range = [[UIStackView alloc] initWithArrangedSubviews:@[self.minField, separator, self.maxField]]; range.axis = UILayoutConstraintAxisHorizontal; range.spacing = 10; range.alignment = UIStackViewAlignmentCenter; range.translatesAutoresizingMaskIntoConstraints = NO;
    [self.minField.widthAnchor constraintEqualToConstant:112].active = YES; [self.maxField.widthAnchor constraintEqualToConstant:112].active = YES;
    
    UIView *rangeDiv = [[UIView alloc] init]; rangeDiv.backgroundColor = UIColor.systemGray5Color; rangeDiv.translatesAutoresizingMaskIntoConstraints = NO;
    
    UILabel *modeTitle = [[UILabel alloc] init]; modeTitle.text = @"生成方式"; modeTitle.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold]; modeTitle.translatesAutoresizingMaskIntoConstraints = NO;
    self.modeControl = [[UISegmentedControl alloc] initWithItems:@[@"日稳定", @"每次随机"]]; self.modeControl.selectedSegmentIndex = simulator.mode; self.modeControl.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *hint = [[UILabel alloc] init]; hint.text = @"日稳定：同一天读数一致；每次随机：每次读取实时变动。"; hint.font = [UIFont systemFontOfSize:12]; hint.textColor = UIColor.secondaryLabelColor; hint.numberOfLines = 0; hint.translatesAutoresizingMaskIntoConstraints = NO;
    
    UIView *modeDiv = [[UIView alloc] init]; modeDiv.backgroundColor = UIColor.systemGray5Color; modeDiv.translatesAutoresizingMaskIntoConstraints = NO;
    
    self.statusLabel = [[UILabel alloc] init]; self.statusLabel.font = [UIFont systemFontOfSize:12]; self.statusLabel.textColor = UIColor.secondaryLabelColor; self.statusLabel.numberOfLines = 0; self.statusLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self refreshStatus];
    
    UIButton *save = [UIButton buttonWithType:UIButtonTypeSystem];
    [save setTitle:@"保存设置" forState:UIControlStateNormal];
    save.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    save.backgroundColor = [UIColor colorWithRed:0.07 green:0.31 blue:0.18 alpha:1.0];
    [save setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    save.layer.cornerRadius = 14;
    save.layer.masksToBounds = YES;
    [save addTarget:self action:@selector(save) forControlEvents:UIControlEventTouchUpInside];
    save.translatesAutoresizingMaskIntoConstraints = NO;
    
    [self.view addSubview:card]; [self.view addSubview:rangeCard]; [card addSubview:enabledTitle]; [card addSubview:enabledDetail]; [card addSubview:self.enabledSwitch];
    [rangeCard addSubview:rangeTitle]; [rangeCard addSubview:range];
    [rangeCard addSubview:rangeDiv];
    [rangeCard addSubview:modeTitle]; [rangeCard addSubview:self.modeControl]; [rangeCard addSubview:hint];
    [rangeCard addSubview:modeDiv];
    [rangeCard addSubview:self.statusLabel]; [self.view addSubview:save];
    
    [NSLayoutConstraint activateConstraints:@[
        [card.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:16], [card.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16], [card.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16], [card.heightAnchor constraintEqualToConstant:70],
        [enabledTitle.topAnchor constraintEqualToAnchor:card.topAnchor constant:14], [enabledTitle.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16], [enabledDetail.topAnchor constraintEqualToAnchor:enabledTitle.bottomAnchor constant:4], [enabledDetail.leadingAnchor constraintEqualToAnchor:enabledTitle.leadingAnchor], [self.enabledSwitch.centerYAnchor constraintEqualToAnchor:card.centerYAnchor], [self.enabledSwitch.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        
        [rangeCard.topAnchor constraintEqualToAnchor:card.bottomAnchor constant:12], [rangeCard.leadingAnchor constraintEqualToAnchor:card.leadingAnchor], [rangeCard.trailingAnchor constraintEqualToAnchor:card.trailingAnchor],
        [rangeTitle.topAnchor constraintEqualToAnchor:rangeCard.topAnchor constant:14], [rangeTitle.leadingAnchor constraintEqualToAnchor:rangeCard.leadingAnchor constant:16], [range.topAnchor constraintEqualToAnchor:rangeTitle.bottomAnchor constant:10], [range.leadingAnchor constraintEqualToAnchor:rangeCard.leadingAnchor constant:16],
        
        [rangeDiv.topAnchor constraintEqualToAnchor:range.bottomAnchor constant:14], [rangeDiv.leadingAnchor constraintEqualToAnchor:rangeCard.leadingAnchor constant:16], [rangeDiv.trailingAnchor constraintEqualToAnchor:rangeCard.trailingAnchor constant:-16], [rangeDiv.heightAnchor constraintEqualToConstant:1],
        
        [modeTitle.topAnchor constraintEqualToAnchor:rangeDiv.bottomAnchor constant:14], [modeTitle.leadingAnchor constraintEqualToAnchor:rangeCard.leadingAnchor constant:16],
        [self.modeControl.topAnchor constraintEqualToAnchor:modeTitle.bottomAnchor constant:10], [self.modeControl.leadingAnchor constraintEqualToAnchor:rangeCard.leadingAnchor constant:16], [self.modeControl.trailingAnchor constraintEqualToAnchor:rangeCard.trailingAnchor constant:-16],
        [hint.topAnchor constraintEqualToAnchor:self.modeControl.bottomAnchor constant:8], [hint.leadingAnchor constraintEqualToAnchor:rangeCard.leadingAnchor constant:16], [hint.trailingAnchor constraintEqualToAnchor:rangeCard.trailingAnchor constant:-16],
        
        [modeDiv.topAnchor constraintEqualToAnchor:hint.bottomAnchor constant:12], [modeDiv.leadingAnchor constraintEqualToAnchor:rangeCard.leadingAnchor constant:16], [modeDiv.trailingAnchor constraintEqualToAnchor:rangeCard.trailingAnchor constant:-16], [modeDiv.heightAnchor constraintEqualToConstant:1],
        
        [self.statusLabel.topAnchor constraintEqualToAnchor:modeDiv.bottomAnchor constant:10], [self.statusLabel.leadingAnchor constraintEqualToAnchor:rangeCard.leadingAnchor constant:16], [self.statusLabel.trailingAnchor constraintEqualToAnchor:rangeCard.trailingAnchor constant:-16], [self.statusLabel.bottomAnchor constraintEqualToAnchor:rangeCard.bottomAnchor constant:-14],
        
        [save.topAnchor constraintEqualToAnchor:rangeCard.bottomAnchor constant:24], [save.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20], [save.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20], [save.heightAnchor constraintEqualToConstant:48],
    ]];
}

- (UITextField *)numberFieldWithText:(NSString *)text placeholder:(NSString *)placeholder {
    UITextField *field = [[UITextField alloc] init]; field.text = text; field.placeholder = placeholder; field.keyboardType = UIKeyboardTypeNumberPad; field.textAlignment = NSTextAlignmentCenter; field.borderStyle = UITextBorderStyleRoundedRect; field.font = [UIFont monospacedDigitSystemFontOfSize:16 weight:UIFontWeightMedium]; field.translatesAutoresizingMaskIntoConstraints = NO; return field;
}

- (void)refreshStatus { self.statusLabel.text = [NSString stringWithFormat:@"Hook 状态：%@", AFStepSimulator.shared.hookStatusText]; }
- (void)close { [self.navigationController popViewControllerAnimated:YES]; }
- (void)toggleEnabled:(UISwitch *)sender {
    AFStepSimulator *simulator = AFStepSimulator.shared;
    [simulator updateEnabled:sender.on minStep:simulator.minStep maxStep:simulator.maxStep mode:simulator.mode];
    [self refreshStatus];
}
- (void)save {
    NSInteger minStep = self.minField.text.integerValue;
    NSInteger maxStep = self.maxField.text.integerValue;
    if (minStep < 1 || maxStep < minStep || maxStep > 1000000) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"范围无效" message:@"请输入 1 至 1,000,000 之间、且最大值不小于最小值的步数范围。" preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    AFStepSimulator *simulator = AFStepSimulator.shared;
    [simulator updateEnabled:simulator.enabled minStep:minStep maxStep:maxStep mode:(AFStepSimulatorMode)self.modeControl.selectedSegmentIndex];
    [self refreshStatus];
    UIAlertController *okAlert = [UIAlertController alertControllerWithTitle:@"保存成功" message:@"步数模拟配置已生效" preferredStyle:UIAlertControllerStyleAlert];
    [okAlert addAction:[UIAlertAction actionWithTitle:@"好的" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:okAlert animated:YES completion:nil];
}

@end

@implementation AntForestSettingsPanel

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    NSInteger minutes = MAX(1, [NSUserDefaults.standardUserDefaults integerForKey:@"backgroundIntervalMinutes"] ?: 5);
    NSString *detail = [NSString stringWithFormat:@"当前每 %ld 分钟后台轮询一次，点击调整", (long)minutes];
    for (UIView *v in self.view.subviews) {
        for (UIView *row in v.subviews) {
            if (row.tag != 3232401) continue;
            for (UIView *sub in row.subviews) {
                if ([sub isKindOfClass:[UILabel class]] && sub.tag == 1002) ((UILabel *)sub).text = detail;
            }
        }
    }
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"功能设置";
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"返回" style:UIBarButtonItemStylePlain target:self action:@selector(close)];

    UIScrollView *scrollView = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    scrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    scrollView.alwaysBounceVertical = YES;
    [self.view addSubview:scrollView];

    UIView *contentView = [[UIView alloc] init];
    contentView.translatesAutoresizingMaskIntoConstraints = NO;
    [scrollView addSubview:contentView];

    // v4.7.43: 首页「自动收取」总开关移入本面板；设置项按功能域分 4 组。
    UIButton *autoCollect = [self settingsButtonWithTitle:@"自动收取" detail:@"智能扫描成熟能量并自动拾取（总开关）" icon:@"bag.fill" action:nil];
    UISwitch *autoCollectSwitch = [[UISwitch alloc] init]; autoCollectSwitch.on = ((AntForestManager *)[AntForestManager sharedInstance]).enableAutoCollect; autoCollectSwitch.translatesAutoresizingMaskIntoConstraints = NO; [autoCollectSwitch addTarget:self action:@selector(toggleAutoCollect:) forControlEvents:UIControlEventValueChanged]; [autoCollect addSubview:autoCollectSwitch];
    // v3.2.23: 收取记录的三个收取选项并入本面板
    UIButton *selfCollect = [self settingsButtonWithTitle:@"收取自己能量" detail:@"优先收取本人森林产生的成熟能量" icon:@"person.fill" action:nil];
    UISwitch *selfCollectSwitch = [[UISwitch alloc] init]; selfCollectSwitch.on = AntForestManager.sharedInstance.enableSelfCollect; selfCollectSwitch.translatesAutoresizingMaskIntoConstraints = NO; [selfCollectSwitch addTarget:self action:@selector(toggleSelfCollect:) forControlEvents:UIControlEventValueChanged]; [selfCollect addSubview:selfCollectSwitch];
    UIButton *autoRain = [self settingsButtonWithTitle:@"自动能量雨" detail:@"手动进入能量雨后自动点击能量雨滴" icon:@"cloud.rain.fill" action:nil];
    UISwitch *autoRainSwitch = [[UISwitch alloc] init]; autoRainSwitch.on = ((AntForestManager *)[AntForestManager sharedInstance]).enableAutoRain; autoRainSwitch.translatesAutoresizingMaskIntoConstraints = NO; [autoRainSwitch addTarget:self action:@selector(toggleAutoRain:) forControlEvents:UIControlEventValueChanged]; [autoRain addSubview:autoRainSwitch];
    UIButton *loop = [self settingsButtonWithTitle:@"后台循环" detail:@"按设定间隔在后台定时静默轮询" icon:@"clock.arrow.circlepath" action:nil];
    UISwitch *loopSwitch = [[UISwitch alloc] init]; loopSwitch.on = AntForestManager.sharedInstance.enableBackgroundLoop; loopSwitch.translatesAutoresizingMaskIntoConstraints = NO; [loopSwitch addTarget:self action:@selector(toggleBackgroundLoop:) forControlEvents:UIControlEventValueChanged]; [loop addSubview:loopSwitch];
    NSInteger loopMinutes = MAX(1, [NSUserDefaults.standardUserDefaults integerForKey:@"backgroundIntervalMinutes"] ?: 5);
    NSString *intervalDetail = [NSString stringWithFormat:@"当前每 %ld 分钟后台轮询一次，点击调整", (long)loopMinutes];
    UIButton *intervalRow = [self settingsButtonWithTitle:@"后台循环间隔" detail:intervalDetail icon:@"timer" action:@selector(showIntervalSettings)]; intervalRow.tag = 3232401;

    UIButton *schedule = [self settingsButtonWithTitle:@"定时收取设置" detail:@"管理每日固定收取时刻" icon:@"calendar" action:@selector(showSchedule)];
    UIButton *step = [self settingsButtonWithTitle:@"步数模拟设置" detail:@"独立配置支付宝可见步数" icon:@"figure.walk" action:@selector(showStepSimulator)];
    UIButton *water = [self settingsButtonWithTitle:@"好友浇水设置" detail:@"选择好友、克数与定时任务" icon:@"drop.fill" action:@selector(showWater)];
    UIButton *blacklist = [self settingsButtonWithTitle:@"好友黑名单" detail:@"列表勾选好友，命中者不收取能量、不浇水" icon:@"hand.raised.fill" action:@selector(showFriendBlacklist)];
    UIButton *pkRank = [self settingsButtonWithTitle:@"PK榜能量收取" detail:@"打开PK榜自动记录队伍好友并收取其能量" icon:@"trophy.fill" action:nil];
    UISwitch *pkRankSwitch = [[UISwitch alloc] init]; pkRankSwitch.on = AntForestManager.sharedInstance.enablePkRankCollect; pkRankSwitch.translatesAutoresizingMaskIntoConstraints = NO; [pkRankSwitch addTarget:self action:@selector(togglePkRankCollect:) forControlEvents:UIControlEventValueChanged]; [pkRank addSubview:pkRankSwitch];
    UIButton *revive = [self settingsButtonWithTitle:@"自动复活好友过期能量" detail:@"每日最多帮助 6 位可复活好友" icon:@"heart.circle.fill" action:nil];
    UISwitch *reviveSwitch = [[UISwitch alloc] init]; reviveSwitch.on = AntForestManager.sharedInstance.enableAutoRevive; reviveSwitch.translatesAutoresizingMaskIntoConstraints = NO; [reviveSwitch addTarget:self action:@selector(toggleAutoRevive:) forControlEvents:UIControlEventValueChanged]; [revive addSubview:reviveSwitch];
    UIButton *earn = [self settingsButtonWithTitle:@"赚能量（打地鼠玩法）" detail:@"手动进入活动后自动点击好友头像" icon:@"hand.tap.fill" action:nil];
    UISwitch *earnSwitch = [[UISwitch alloc] init]; earnSwitch.on = AntForestManager.sharedInstance.enableAutoEarn; earnSwitch.translatesAutoresizingMaskIntoConstraints = NO; [earnSwitch addTarget:self action:@selector(toggleAutoEarn:) forControlEvents:UIControlEventValueChanged]; [earn addSubview:earnSwitch];
    UIButton *ocean = [self settingsButtonWithTitle:@"神奇海洋（清理与拼图）" detail:@"自动清理海域与收集拼图" icon:@"sparkles" action:nil];
    UISwitch *oceanSwitch = [[UISwitch alloc] init]; oceanSwitch.on = AntForestManager.sharedInstance.enableCleanOcean; oceanSwitch.translatesAutoresizingMaskIntoConstraints = NO; [oceanSwitch addTarget:self action:@selector(toggleCleanOcean:) forControlEvents:UIControlEventValueChanged]; [ocean addSubview:oceanSwitch];
    UIButton *oceanTasks = [self settingsButtonWithTitle:@"神奇海洋（自动任务）" detail:@"自动完成海洋日常任务与拼图领奖" icon:@"sparkles.rectangle.stack.fill" action:nil];
    UISwitch *oceanTasksSwitch = [[UISwitch alloc] init]; oceanTasksSwitch.on = AntForestManager.sharedInstance.enableAutoOceanTasks; oceanTasksSwitch.translatesAutoresizingMaskIntoConstraints = NO; [oceanTasksSwitch addTarget:self action:@selector(toggleAutoOceanTasks:) forControlEvents:UIControlEventValueChanged]; [oceanTasks addSubview:oceanTasksSwitch];
    NSString *currentRewardStartTime = AntForestManager.sharedInstance.rewardTaskStartTime ?: @"07:00";
    NSString *rewardDetail = [NSString stringWithFormat:@"每日 %@ 开启任务（点击修改时刻）；自动浏览任务与奖励领取。", currentRewardStartTime];
    UIButton *reward = [self settingsButtonWithTitle:@"领奖励 & 森林寻宝" detail:rewardDetail icon:@"gift.fill" action:@selector(showRewardTimePicker)];
    self.rewardButton = reward;
    UISwitch *rewardSwitch = [[UISwitch alloc] init]; rewardSwitch.on = AntForestManager.sharedInstance.enableAutoRewardTasks; rewardSwitch.translatesAutoresizingMaskIntoConstraints = NO; [rewardSwitch addTarget:self action:@selector(toggleAutoRewardTasks:) forControlEvents:UIControlEventValueChanged]; [reward addSubview:rewardSwitch];

    UIButton *aiFish = [self settingsButtonWithTitle:@"AI摸鱼（任务与机会）" detail:@"手动进入AI摸鱼自动完成奖励任务并领取" icon:@"fish.fill" action:nil];
    UISwitch *aiFishSwitch = [[UISwitch alloc] init]; aiFishSwitch.on = AntForestManager.sharedInstance.enableAutoAIFish; aiFishSwitch.translatesAutoresizingMaskIntoConstraints = NO; [aiFishSwitch addTarget:self action:@selector(toggleAutoAIFish:) forControlEvents:UIControlEventValueChanged]; [aiFish addSubview:aiFishSwitch];

    UIButton *farmTasks = [self settingsButtonWithTitle:@"芭芭农场（做任务集肥料）" detail:@"手动进入芭芭农场后自动做部分浏览任务、游戏、连续签到和肥料领取。" icon:@"leaf.circle.fill" action:nil];
    UISwitch *farmTasksSwitch = [[UISwitch alloc] init]; farmTasksSwitch.on = AntForestManager.sharedInstance.enableAutoFarmTasks; farmTasksSwitch.translatesAutoresizingMaskIntoConstraints = NO; [farmTasksSwitch addTarget:self action:@selector(toggleAutoFarmTasks:) forControlEvents:UIControlEventValueChanged]; [farmTasks addSubview:farmTasksSwitch];

    UIButton *manorTasks = [self settingsButtonWithTitle:@"蚂蚁庄园" detail:@"手动进入蚂蚁庄园后点击领饲料自动做部分任务、喂养与收饲料" icon:@"oval.portrait.fill" action:nil];
    UISwitch *manorTasksSwitch = [[UISwitch alloc] init]; manorTasksSwitch.on = AntForestManager.sharedInstance.enableAutoManor; manorTasksSwitch.translatesAutoresizingMaskIntoConstraints = NO; [manorTasksSwitch addTarget:self action:@selector(toggleAutoManor:) forControlEvents:UIControlEventValueChanged]; [manorTasks addSubview:manorTasksSwitch];

    UIButton *patrolNew = [self settingsButtonWithTitle:@"新版保护地（大富翁）" detail:@"手动进入保护地后自动完成更多巡护步数任务" icon:@"dice.fill" action:nil];
    UISwitch *patrolNewSwitch = [[UISwitch alloc] init]; patrolNewSwitch.on = AntForestManager.sharedInstance.enableAutoPatrolNew; patrolNewSwitch.translatesAutoresizingMaskIntoConstraints = NO; [patrolNewSwitch addTarget:self action:@selector(toggleAutoPatrolNew:) forControlEvents:UIControlEventValueChanged]; [patrolNew addSubview:patrolNewSwitch];

    UIButton *extEntry = [self settingsButtonWithTitle:[NSString stringWithFormat:@"扩展模块（%lu 项）", (unsigned long)[AntForestExtModules sharedInstance].allModuleIds.count] detail:@"Dodo/阅读/新村/运动/金豆/消费金/保护地/果园 + 果园签到/领肥料/抽奖/会员森林合种树 + 捐蛋/行走捐公益(默认关) · 逐项开关与有效性状态" icon:@"puzzlepiece.fill" action:@selector(showExtModules)];
    
    UIButton *versionCheck = [self settingsButtonWithTitle:@"检查新版本" detail:@"从 GitHub 检查是否有更新版本" icon:@"arrow.up.circle" action:@selector(checkVersionUpdate)];
    UIButton *rpcProbe = [self settingsButtonWithTitle:@"RPC抓包探针（默认关）" detail:@"开启后把支付宝页面每次RPC发包的 operationType 与 requestData 原文写入日志，供抓包分析；抓完请关闭" icon:@"antenna.radiowaves.left.and.right" action:nil];
    UISwitch *rpcProbeSwitch = [[UISwitch alloc] init]; rpcProbeSwitch.on = AntForestManager.sharedInstance.enableRPCProbe; rpcProbeSwitch.translatesAutoresizingMaskIntoConstraints = NO; [rpcProbeSwitch addTarget:self action:@selector(toggleRPCProbe:) forControlEvents:UIControlEventValueChanged]; [rpcProbe addSubview:rpcProbeSwitch];
    // v4.7.43: 4 个分组标题
    UILabel *afSec1 = [[UILabel alloc] init]; afSec1.text = @"收取核心"; afSec1.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold]; afSec1.textColor = [UIColor secondaryLabelColor]; afSec1.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *afSec2 = [[UILabel alloc] init]; afSec2.text = @"好友互动"; afSec2.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold]; afSec2.textColor = [UIColor secondaryLabelColor]; afSec2.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *afSec3 = [[UILabel alloc] init]; afSec3.text = @"玩法自动化"; afSec3.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold]; afSec3.textColor = [UIColor secondaryLabelColor]; afSec3.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *afSec4 = [[UILabel alloc] init]; afSec4.text = @"工具与调试"; afSec4.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold]; afSec4.textColor = [UIColor secondaryLabelColor]; afSec4.translatesAutoresizingMaskIntoConstraints = NO;
    [contentView addSubview:afSec1]; [contentView addSubview:afSec2]; [contentView addSubview:afSec3]; [contentView addSubview:afSec4];
    [contentView addSubview:autoCollect]; [contentView addSubview:selfCollect]; [contentView addSubview:autoRain]; [contentView addSubview:loop]; [contentView addSubview:intervalRow]; [contentView addSubview:schedule]; [contentView addSubview:step]; [contentView addSubview:water]; [contentView addSubview:blacklist]; [contentView addSubview:revive]; [contentView addSubview:earn]; [contentView addSubview:ocean]; [contentView addSubview:oceanTasks]; [contentView addSubview:reward]; [contentView addSubview:aiFish]; [contentView addSubview:farmTasks]; [contentView addSubview:manorTasks]; [contentView addSubview:patrolNew]; [contentView addSubview:pkRank]; [contentView addSubview:extEntry]; [contentView addSubview:versionCheck]; [contentView addSubview:rpcProbe];
    [NSLayoutConstraint activateConstraints:@[
        [contentView.topAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.topAnchor],
        [contentView.leadingAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.leadingAnchor],
        [contentView.trailingAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.trailingAnchor],
        [contentView.bottomAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.bottomAnchor],
        [contentView.widthAnchor constraintEqualToAnchor:scrollView.frameLayoutGuide.widthAnchor],

        // v4.7.43 分组①收取核心
        [afSec1.topAnchor constraintEqualToAnchor:contentView.topAnchor constant:18], [afSec1.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [afSec1.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16],
        [autoCollect.topAnchor constraintEqualToAnchor:afSec1.bottomAnchor constant:8], [autoCollect.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [autoCollect.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [autoCollect.heightAnchor constraintEqualToConstant:70],
        [selfCollect.topAnchor constraintEqualToAnchor:autoCollect.bottomAnchor constant:12], [selfCollect.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [selfCollect.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [selfCollect.heightAnchor constraintEqualToConstant:70],
        [autoRain.topAnchor constraintEqualToAnchor:selfCollect.bottomAnchor constant:12], [autoRain.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [autoRain.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [autoRain.heightAnchor constraintEqualToConstant:70],
        [loop.topAnchor constraintEqualToAnchor:autoRain.bottomAnchor constant:12], [loop.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [loop.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [loop.heightAnchor constraintEqualToConstant:70],
        [intervalRow.topAnchor constraintEqualToAnchor:loop.bottomAnchor constant:12], [intervalRow.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [intervalRow.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [intervalRow.heightAnchor constraintEqualToConstant:70],
        [schedule.topAnchor constraintEqualToAnchor:intervalRow.bottomAnchor constant:12], [schedule.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [schedule.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [schedule.heightAnchor constraintEqualToConstant:70],
        // 分组②好友互动
        [afSec2.topAnchor constraintEqualToAnchor:schedule.bottomAnchor constant:24], [afSec2.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [afSec2.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16],
        [water.topAnchor constraintEqualToAnchor:afSec2.bottomAnchor constant:8], [water.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [water.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [water.heightAnchor constraintEqualToConstant:70],
        [blacklist.topAnchor constraintEqualToAnchor:water.bottomAnchor constant:12], [blacklist.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [blacklist.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [blacklist.heightAnchor constraintEqualToConstant:70],
        [pkRank.topAnchor constraintEqualToAnchor:blacklist.bottomAnchor constant:12], [pkRank.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [pkRank.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [pkRank.heightAnchor constraintEqualToConstant:70],
        [revive.topAnchor constraintEqualToAnchor:pkRank.bottomAnchor constant:12], [revive.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [revive.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [revive.heightAnchor constraintEqualToConstant:70],
        // 分组③玩法自动化
        [afSec3.topAnchor constraintEqualToAnchor:revive.bottomAnchor constant:24], [afSec3.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [afSec3.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16],
        [ocean.topAnchor constraintEqualToAnchor:afSec3.bottomAnchor constant:8], [ocean.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [ocean.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [ocean.heightAnchor constraintEqualToConstant:70],
        [oceanTasks.topAnchor constraintEqualToAnchor:ocean.bottomAnchor constant:12], [oceanTasks.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [oceanTasks.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [oceanTasks.heightAnchor constraintEqualToConstant:70],
        [reward.topAnchor constraintEqualToAnchor:oceanTasks.bottomAnchor constant:12], [reward.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [reward.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [reward.heightAnchor constraintEqualToConstant:70],
        [aiFish.topAnchor constraintEqualToAnchor:reward.bottomAnchor constant:12], [aiFish.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [aiFish.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [aiFish.heightAnchor constraintEqualToConstant:70],
        [farmTasks.topAnchor constraintEqualToAnchor:aiFish.bottomAnchor constant:12], [farmTasks.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [farmTasks.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [farmTasks.heightAnchor constraintEqualToConstant:70],
        [manorTasks.topAnchor constraintEqualToAnchor:farmTasks.bottomAnchor constant:12], [manorTasks.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [manorTasks.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [manorTasks.heightAnchor constraintEqualToConstant:70],
        [patrolNew.topAnchor constraintEqualToAnchor:manorTasks.bottomAnchor constant:12], [patrolNew.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [patrolNew.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [patrolNew.heightAnchor constraintEqualToConstant:70],
        [earn.topAnchor constraintEqualToAnchor:patrolNew.bottomAnchor constant:12], [earn.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [earn.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [earn.heightAnchor constraintEqualToConstant:70],
        // 分组④工具与调试
        [afSec4.topAnchor constraintEqualToAnchor:earn.bottomAnchor constant:24], [afSec4.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [afSec4.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16],
        [step.topAnchor constraintEqualToAnchor:afSec4.bottomAnchor constant:8], [step.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [step.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [step.heightAnchor constraintEqualToConstant:70],
        [extEntry.topAnchor constraintEqualToAnchor:step.bottomAnchor constant:12], [extEntry.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [extEntry.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [extEntry.heightAnchor constraintEqualToConstant:70],
        [versionCheck.topAnchor constraintEqualToAnchor:extEntry.bottomAnchor constant:12], [versionCheck.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [versionCheck.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [versionCheck.heightAnchor constraintEqualToConstant:70],
        [rpcProbe.topAnchor constraintEqualToAnchor:versionCheck.bottomAnchor constant:12], [rpcProbe.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [rpcProbe.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [rpcProbe.heightAnchor constraintEqualToConstant:70],
        [rpcProbe.bottomAnchor constraintEqualToAnchor:contentView.bottomAnchor constant:-24],
        [rpcProbeSwitch.trailingAnchor constraintEqualToAnchor:rpcProbe.trailingAnchor constant:-18], [rpcProbeSwitch.centerYAnchor constraintEqualToAnchor:rpcProbe.centerYAnchor],

        [autoCollectSwitch.trailingAnchor constraintEqualToAnchor:autoCollect.trailingAnchor constant:-18], [autoCollectSwitch.centerYAnchor constraintEqualToAnchor:autoCollect.centerYAnchor],
        [selfCollectSwitch.trailingAnchor constraintEqualToAnchor:selfCollect.trailingAnchor constant:-18], [selfCollectSwitch.centerYAnchor constraintEqualToAnchor:selfCollect.centerYAnchor],
        [autoRainSwitch.trailingAnchor constraintEqualToAnchor:autoRain.trailingAnchor constant:-18], [autoRainSwitch.centerYAnchor constraintEqualToAnchor:autoRain.centerYAnchor],
        [loopSwitch.trailingAnchor constraintEqualToAnchor:loop.trailingAnchor constant:-18], [loopSwitch.centerYAnchor constraintEqualToAnchor:loop.centerYAnchor],
        [reviveSwitch.trailingAnchor constraintEqualToAnchor:revive.trailingAnchor constant:-18], [reviveSwitch.centerYAnchor constraintEqualToAnchor:revive.centerYAnchor],
        [earnSwitch.trailingAnchor constraintEqualToAnchor:earn.trailingAnchor constant:-18], [earnSwitch.centerYAnchor constraintEqualToAnchor:earn.centerYAnchor],
        [oceanSwitch.trailingAnchor constraintEqualToAnchor:ocean.trailingAnchor constant:-18], [oceanSwitch.centerYAnchor constraintEqualToAnchor:ocean.centerYAnchor],
        [oceanTasksSwitch.trailingAnchor constraintEqualToAnchor:oceanTasks.trailingAnchor constant:-18], [oceanTasksSwitch.centerYAnchor constraintEqualToAnchor:oceanTasks.centerYAnchor],
        [rewardSwitch.trailingAnchor constraintEqualToAnchor:reward.trailingAnchor constant:-18], [rewardSwitch.centerYAnchor constraintEqualToAnchor:reward.centerYAnchor],
        [aiFishSwitch.trailingAnchor constraintEqualToAnchor:aiFish.trailingAnchor constant:-18], [aiFishSwitch.centerYAnchor constraintEqualToAnchor:aiFish.centerYAnchor],
        [farmTasksSwitch.trailingAnchor constraintEqualToAnchor:farmTasks.trailingAnchor constant:-18], [farmTasksSwitch.centerYAnchor constraintEqualToAnchor:farmTasks.centerYAnchor],
        [manorTasksSwitch.trailingAnchor constraintEqualToAnchor:manorTasks.trailingAnchor constant:-18], [manorTasksSwitch.centerYAnchor constraintEqualToAnchor:manorTasks.centerYAnchor],
        [patrolNewSwitch.trailingAnchor constraintEqualToAnchor:patrolNew.trailingAnchor constant:-18], [patrolNewSwitch.centerYAnchor constraintEqualToAnchor:patrolNew.centerYAnchor],
        [pkRankSwitch.trailingAnchor constraintEqualToAnchor:pkRank.trailingAnchor constant:-18], [pkRankSwitch.centerYAnchor constraintEqualToAnchor:pkRank.centerYAnchor],
    ]];
}

- (UIButton *)settingsButtonWithTitle:(NSString *)title detail:(NSString *)detail icon:(NSString *)icon action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom]; button.backgroundColor = [UIColor whiteColor]; button.layer.cornerRadius = 16; button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft; button.translatesAutoresizingMaskIntoConstraints = NO; button.layer.shadowColor = [UIColor colorWithRed:0.05 green:0.20 blue:0.10 alpha:0.08].CGColor; button.layer.shadowOpacity = 1.0; button.layer.shadowRadius = 6; button.layer.shadowOffset = CGSizeMake(0, 2); if (action) [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    UIView *iconBg = [[UIView alloc] init]; iconBg.translatesAutoresizingMaskIntoConstraints = NO;
    CAGradientLayer *iconGrad = [CAGradientLayer layer]; iconGrad.frame = CGRectMake(0, 0, 34, 34); iconGrad.colors = @[(__bridge id)[UIColor colorWithRed:0.16 green:0.74 blue:0.42 alpha:1.0].CGColor, (__bridge id)[UIColor colorWithRed:0.04 green:0.55 blue:0.27 alpha:1.0].CGColor]; iconGrad.startPoint = CGPointMake(0, 0); iconGrad.endPoint = CGPointMake(1, 1); iconGrad.cornerRadius = 11; [iconBg.layer insertSublayer:iconGrad atIndex:0];
    UIImageView *image = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:icon]]; image.tintColor = [UIColor whiteColor]; image.translatesAutoresizingMaskIntoConstraints = NO;
    [iconBg addSubview:image];
    [NSLayoutConstraint activateConstraints:@[
        [image.centerXAnchor constraintEqualToAnchor:iconBg.centerXAnchor], [image.centerYAnchor constraintEqualToAnchor:iconBg.centerYAnchor], [image.widthAnchor constraintEqualToConstant:18], [image.heightAnchor constraintEqualToConstant:18],
    ]];
    UILabel *titleLabel = [[UILabel alloc] init]; titleLabel.text = title; titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold]; titleLabel.textColor = [UIColor colorWithRed:0.08 green:0.24 blue:0.15 alpha:1.0]; titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *detailLabel = [[UILabel alloc] init]; detailLabel.text = detail; detailLabel.font = [UIFont systemFontOfSize:11]; detailLabel.textColor = UIColor.secondaryLabelColor; detailLabel.translatesAutoresizingMaskIntoConstraints = NO;
    detailLabel.tag = 1002;
    detailLabel.numberOfLines = 2;
    detailLabel.adjustsFontSizeToFitWidth = YES;
    detailLabel.minimumScaleFactor = 0.75;
    UIImageView *chevron = action ? [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]] : nil; chevron.tintColor = [UIColor colorWithRed:0.06 green:0.62 blue:0.32 alpha:1.0]; chevron.translatesAutoresizingMaskIntoConstraints = NO;
    [button addSubview:iconBg]; [button addSubview:titleLabel]; [button addSubview:detailLabel]; if (chevron) [button addSubview:chevron];
    [NSLayoutConstraint activateConstraints:@[
        [iconBg.leadingAnchor constraintEqualToAnchor:button.leadingAnchor constant:16], [iconBg.centerYAnchor constraintEqualToAnchor:button.centerYAnchor], [iconBg.widthAnchor constraintEqualToConstant:34], [iconBg.heightAnchor constraintEqualToConstant:34],
        [titleLabel.topAnchor constraintEqualToAnchor:button.topAnchor constant:12], [titleLabel.leadingAnchor constraintEqualToAnchor:iconBg.trailingAnchor constant:12],
        [titleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:button.trailingAnchor constant:-76],
        [detailLabel.topAnchor constraintEqualToAnchor:titleLabel.bottomAnchor constant:3], [detailLabel.leadingAnchor constraintEqualToAnchor:titleLabel.leadingAnchor],
        [detailLabel.trailingAnchor constraintLessThanOrEqualToAnchor:button.trailingAnchor constant:-76],
    ]];
    if (chevron) [NSLayoutConstraint activateConstraints:@[[chevron.trailingAnchor constraintEqualToAnchor:button.trailingAnchor constant:-18], [chevron.centerYAnchor constraintEqualToAnchor:button.centerYAnchor]]];
    return button;
}

- (void)showSchedule { [self.navigationController pushViewController:[[AntForestSchedulePanel alloc] init] animated:YES]; }
- (void)showStepSimulator { [self.navigationController pushViewController:[[AntForestStepSimulatorPanel alloc] init] animated:YES]; }
- (void)showWater { [self.navigationController pushViewController:[[AntForestWaterPanel alloc] init] animated:YES]; }
- (void)showExtModules { AntForestExtModulesPanel *panel = [[AntForestExtModulesPanel alloc] init]; [self.navigationController pushViewController:panel animated:YES]; }

// v4.7.69: 好友黑名单管理（列表勾选式）
- (void)showFriendBlacklist {
    [self.navigationController pushViewController:[[AntForestBlacklistPanel alloc] init] animated:YES];
}

// v4.7.68: 检查新版本
- (void)checkVersionUpdate {
    AntForestManager *m = AntForestManager.sharedInstance;
    UIAlertController *loading = [UIAlertController alertControllerWithTitle:@"检查更新" message:@"正在连接 GitHub 检查最新版本…" preferredStyle:UIAlertControllerStyleAlert];
    [self presentViewController:loading animated:YES completion:nil];
    NSString *localVersion = @"v4.7.68";
    [m afCheckLatestVersionWithCompletion:^(NSString *latest, NSError *error) {
        [loading dismissViewControllerAnimated:YES completion:^{
            UIAlertController *result = nil;
            if (latest.length) {
                NSComparisonResult cmp = [m afCompareVersion:localVersion with:latest];
                if (cmp == NSOrderedAscending) {
                    result = [UIAlertController alertControllerWithTitle:@"发现新版本" message:[NSString stringWithFormat:@"当前：%@\n最新：%@\n\n请到 GitHub 仓库 dist 分支下载最新 dylib 重新注入。", localVersion, latest] preferredStyle:UIAlertControllerStyleAlert];
                    [result addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
                } else {
                    result = [UIAlertController alertControllerWithTitle:@"已是最新版本" message:[NSString stringWithFormat:@"当前 %@，已是最新（GitHub：%@）。", localVersion, latest] preferredStyle:UIAlertControllerStyleAlert];
                    [result addAction:[UIAlertAction actionWithTitle:@"好的" style:UIAlertActionStyleDefault handler:nil]];
                }
            } else {
                result = [UIAlertController alertControllerWithTitle:@"检查失败" message:@"无法连接 GitHub 获取版本信息，请检查网络后重试。" preferredStyle:UIAlertControllerStyleAlert];
                [result addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
            }
            [self presentViewController:result animated:YES completion:nil];
        }];
    }];
}
- (void)updateRewardButtonDetail {
    if (!self.rewardButton) return;
    UILabel *detailLabel = (UILabel *)[self.rewardButton viewWithTag:1002];
    if (detailLabel) {
        NSString *currentRewardStartTime = AntForestManager.sharedInstance.rewardTaskStartTime ?: @"07:00";
        detailLabel.text = [NSString stringWithFormat:@"每日 %@ 开启任务（点击修改时刻）；自动浏览任务与奖励领取。", currentRewardStartTime];
    }
}
- (void)showRewardTimePicker {
    NSString *currentTime = AntForestManager.sharedInstance.rewardTaskStartTime ?: @"07:00";
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.dateFormat = @"HH:mm";
    NSDate *currentDate = [formatter dateFromString:currentTime] ?: [formatter dateFromString:@"07:00"] ?: [NSDate date];
    
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"设置任务开始时间"
                                                                   message:@"请选择每日开始执行领奖励等日常任务的时间（默认 07:00）"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    UIViewController *vc = [[UIViewController alloc] init];
    vc.preferredContentSize = CGSizeMake(270, 160);
    UIDatePicker *picker = [[UIDatePicker alloc] initWithFrame:CGRectMake(0, 0, 270, 160)];
    picker.datePickerMode = UIDatePickerModeTime;
    if (@available(iOS 13.4, *)) {
        picker.preferredDatePickerStyle = UIDatePickerStyleWheels;
    }
    picker.date = currentDate;
    [vc.view addSubview:picker];
    [alert setValue:vc forKey:@"contentViewController"];
    
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"保存设置" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        NSString *newTime = [formatter stringFromDate:picker.date];
        AntForestManager.sharedInstance.rewardTaskStartTime = newTime;
        [NSUserDefaults.standardUserDefaults setObject:newTime forKey:@"rewardTaskStartTime"];
        [AntForestManager.sharedInstance recordStage:[NSString stringWithFormat:@"领奖励 · 任务每日开始时间已设置为 %@", newTime]];
        [weakSelf updateRewardButtonDetail];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)togglePkRankCollect:(UISwitch *)sender { AntForestManager.sharedInstance.enablePkRankCollect = sender.on; [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:@"enablePkRankCollect"]; [AntForestManager.sharedInstance recordStage:[NSString stringWithFormat:@"PK榜收取 · 功能已%@", sender.on ? @"开启" : @"关闭"]]; }
- (void)toggleRPCProbe:(UISwitch *)sender { AntForestManager.sharedInstance.enableRPCProbe = sender.on; [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:@"enableRPCProbe"]; [[AntForestManager sharedInstance] clearProbeLogs]; [AntForestManager.sharedInstance recordStage:[NSString stringWithFormat:@"RPC抓包探针 · 已%@（抓完请关闭）", sender.on ? @"开启，接下来页面每次发包都会记入日志" : @"关闭"]]; }
- (void)toggleAutoRevive:(UISwitch *)sender { AntForestManager.sharedInstance.enableAutoRevive = sender.on; [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:@"enableAutoRevive"]; [AntForestManager.sharedInstance recordStage:[NSString stringWithFormat:@"复活能量 · 功能已%@", sender.on ? @"开启" : @"关闭"]]; }
- (void)toggleAutoEarn:(UISwitch *)sender { AntForestManager.sharedInstance.enableAutoEarn = sender.on; [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:@"enableAutoEarn"]; [AntForestManager.sharedInstance recordStage:[NSString stringWithFormat:@"打地鼠 · 功能已%@", sender.on ? @"开启" : @"关闭"]]; }
- (void)toggleCleanOcean:(UISwitch *)sender { AntForestManager.sharedInstance.enableCleanOcean = sender.on; [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:@"enableCleanOcean"]; [AntForestManager.sharedInstance recordStage:[NSString stringWithFormat:@"神奇海洋 · 自动清理已%@", sender.on ? @"开启" : @"关闭"]]; }
- (void)toggleAutoOceanTasks:(UISwitch *)sender { AntForestManager.sharedInstance.enableAutoOceanTasks = sender.on; [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:@"enableAutoOceanTasks"]; [AntForestManager.sharedInstance recordStage:[NSString stringWithFormat:@"神奇海洋 · 自动任务已%@", sender.on ? @"开启" : @"关闭"]]; }
- (void)toggleAutoRewardTasks:(UISwitch *)sender { AntForestManager.sharedInstance.enableAutoRewardTasks = sender.on; [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:@"enableAutoRewardTasks"]; [AntForestManager.sharedInstance recordStage:[NSString stringWithFormat:@"领奖励与森林寻宝 · 自动处理已%@", sender.on ? @"开启" : @"关闭"]]; }
- (void)toggleAutoAIFish:(UISwitch *)sender { AntForestManager.sharedInstance.enableAutoAIFish = sender.on; [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:@"enableAutoAIFish"]; [AntForestManager.sharedInstance recordStage:[NSString stringWithFormat:@"AI摸鱼 · 功能已%@", sender.on ? @"开启" : @"关闭"]]; }
- (void)toggleAutoFarmTasks:(UISwitch *)sender { AntForestManager.sharedInstance.enableAutoFarmTasks = sender.on; [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:@"enableAutoFarmTasks"]; [AntForestManager.sharedInstance recordStage:[NSString stringWithFormat:@"芭芭农场 · 做任务集肥料已%@", sender.on ? @"开启" : @"关闭"]]; }
- (void)toggleAutoManor:(UISwitch *)sender { AntForestManager.sharedInstance.enableAutoManor = sender.on; [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:@"enableAutoManor"]; [AntForestManager.sharedInstance recordStage:[NSString stringWithFormat:@"蚂蚁庄园 · 功能已%@", sender.on ? @"开启" : @"关闭"]]; }
- (void)toggleAutoPatrolNew:(UISwitch *)sender { AntForestManager.sharedInstance.enableAutoPatrolNew = sender.on; [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:@"enableAutoPatrolNew"]; [AntForestManager.sharedInstance recordStage:[NSString stringWithFormat:@"新版保护地（大富翁） · 功能已%@", sender.on ? @"开启" : @"关闭"]]; }
// v4.7.43: 自动收取总开关从首页迁入，SettingsPanel 自己的回调实现
- (void)toggleAutoCollect:(UISwitch *)sender {
    AntForestManager *manager = [AntForestManager sharedInstance];
    manager.enableAutoCollect = sender.on;
    [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:@"enableAutoCollect"];
    [manager recordStage:[NSString stringWithFormat:@"收取 · 自动收取已%@", sender.on ? @"开启" : @"关闭"]];
    if (sender.on) {
        if (manager.enableBackgroundLoop) [manager startAutoCollectTimerWithInterval:manager.collectInterval ?: 300];
        [manager startScheduledCollectTimer];
        if (!manager.enableBackgroundLoop && manager.jsBridge) [manager autoCollectBubbles];
    } else {
        [manager stopAutoCollectTimer];
        [manager.scheduledCollectTimer invalidate];
        manager.scheduledCollectTimer = nil;
        if (!manager.isScanRunning) [manager stopBackgroundPulseTimer];
    }
}
// v3.2.23: 三个收取开关从 LogPanel 迁入后，SettingsPanel 需要自己的回调实现
- (void)toggleSelfCollect:(UISwitch *)sender {
    AntForestManager *manager = AntForestManager.sharedInstance;
    manager.enableSelfCollect = sender.on;
    [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:@"enableSelfCollect"];
    [manager recordStage:[NSString stringWithFormat:@"收取 · 收取自己能量已%@", sender.on ? @"开启" : @"关闭"]];
    if (sender.on && manager.enableAutoCollect && manager.jsBridge && manager.myUserId.length) {
        [manager recordStage:@"收取 · 请求本人首页（含赠能）"];
        [manager queryMyBubbles];
    }
}
- (void)toggleAutoRain:(UISwitch *)sender {
    AntForestManager *manager = [AntForestManager sharedInstance];
    manager.enableAutoRain = sender.on;
    [[NSUserDefaults standardUserDefaults] setBool:sender.on forKey:@"enableAutoRain"];
}
- (void)toggleBackgroundLoop:(UISwitch *)sender {
    AntForestManager *manager = AntForestManager.sharedInstance;
    manager.enableBackgroundLoop = sender.on;
    [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:@"enableBackgroundLoop"];
    [manager recordStage:[NSString stringWithFormat:@"收取 · 后台循环已%@", sender.on ? @"开启" : @"关闭"]];
    if (sender.on && manager.enableAutoCollect) [manager startAutoCollectTimerWithInterval:manager.collectInterval ?: 300]; else [manager stopAutoCollectTimer];
}
- (void)showIntervalSettings {
    AntForestIntervalPanel *settings = [[AntForestIntervalPanel alloc] init];
    settings.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) settings.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.mediumDetent];
    [self presentViewController:settings animated:YES completion:nil];
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }

@end

@implementation AntForestLogPanel

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:0.96 green:0.98 blue:0.96 alpha:1.0];

    UIView *grabber = [[UIView alloc] init];
    grabber.backgroundColor = [UIColor systemGray3Color];
    grabber.layer.cornerRadius = 3;
    grabber.translatesAutoresizingMaskIntoConstraints = NO;

    UIView *titleIcon = [self iconWithName:@"leaf.fill" size:22];
    titleIcon.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *title = [[UILabel alloc] init];
    title.text = @"收取记录";
    title.font = [UIFont boldSystemFontOfSize:22];
    title.textColor = [UIColor colorWithRed:0.09 green:0.23 blue:0.16 alpha:1.0];
    title.translatesAutoresizingMaskIntoConstraints = NO;

    UIButton *settingsButton = [self topBarButtonWithIcon:@"gearshape.fill" action:@selector(showSettings) accessibilityLabel:@"功能设置"];
    UIButton *copyButton = [self topBarButtonWithIcon:@"doc.on.doc.fill" action:@selector(copyDiagnosticLogs:) accessibilityLabel:@"复制日志"];
    UIButton *clearButton = [self topBarButtonWithIcon:@"trash.fill" action:@selector(clearLogs) accessibilityLabel:@"清空日志"];

    UIStackView *stats = [[UIStackView alloc] init];
    stats.axis = UILayoutConstraintAxisHorizontal;
    stats.distribution = UIStackViewDistributionFill;
    stats.alignment = UIStackViewAlignmentCenter;
    stats.translatesAutoresizingMaskIntoConstraints = NO;
    self.todayLabel = [self statLabelWithPrefix:@"今日\n"];
    self.totalLabel = [self statLabelWithPrefix:@"累计\n"];
    UIStackView *todayStat = [self statWithIcon:@"tray.full.fill" label:self.todayLabel];
    // v3.2.51: 点击"今日"能量数查看好友收取排行榜
    todayStat.userInteractionEnabled = YES;
    UITapGestureRecognizer *afRankTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(showFriendRankPanel)];
    [todayStat addGestureRecognizer:afRankTap];
    UIStackView *totalStat = [self statWithIcon:@"house.fill" label:self.totalLabel];
    totalStat.layoutMargins = UIEdgeInsetsMake(0, 20, 0, 0);
    totalStat.layoutMarginsRelativeArrangement = YES;
    UIView *divider = [[UIView alloc] init];
    divider.backgroundColor = [UIColor systemGray5Color];
    [divider.widthAnchor constraintEqualToConstant:1].active = YES;
    [divider.heightAnchor constraintEqualToConstant:52].active = YES;
    [stats addArrangedSubview:todayStat];
    [stats addArrangedSubview:divider];
    [stats addArrangedSubview:totalStat];
    [todayStat.widthAnchor constraintEqualToAnchor:totalStat.widthAnchor].active = YES;

    // v4.7.43: 首页不再放自动收取开关（已移入「功能设置」）；原位置改为"任务完成度速览"卡片，待办置顶。
    UIView *ovIcon = [self iconWithName:@"checkmark.circle.fill" size:24];
    UILabel *ovTitle = [[UILabel alloc] init];
    ovTitle.text = @"任务速览";
    ovTitle.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    ovTitle.textColor = [UIColor colorWithRed:0.08 green:0.24 blue:0.15 alpha:1.0];
    ovTitle.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *ovLeading = [[UIView alloc] init];
    [ovLeading addSubview:ovIcon]; [ovLeading addSubview:ovTitle];
    [NSLayoutConstraint activateConstraints:@[
        [ovIcon.leadingAnchor constraintEqualToAnchor:ovLeading.leadingAnchor],
        [ovIcon.centerYAnchor constraintEqualToAnchor:ovLeading.centerYAnchor],
        [ovTitle.leadingAnchor constraintEqualToAnchor:ovIcon.trailingAnchor constant:10],
        [ovTitle.centerYAnchor constraintEqualToAnchor:ovLeading.centerYAnchor],
        [ovLeading.widthAnchor constraintEqualToConstant:150],
    ]];
    self.afOverviewLabel = [[UILabel alloc] init];
    self.afOverviewLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightRegular];
    self.afOverviewLabel.textColor = [UIColor colorWithRed:0.16 green:0.24 blue:0.19 alpha:1.0];
    self.afOverviewLabel.numberOfLines = 0;
    self.afOverviewLabel.text = @"暂无进行中的任务";
    UIStackView *autoRow = [[UIStackView alloc] initWithArrangedSubviews:@[ovLeading, self.afOverviewLabel]];
    autoRow.axis = UILayoutConstraintAxisHorizontal;
    autoRow.alignment = UIStackViewAlignmentTop;
    autoRow.spacing = 10;
    autoRow.layoutMargins = UIEdgeInsetsMake(12, 14, 12, 14);
    autoRow.layoutMarginsRelativeArrangement = YES;
    autoRow.translatesAutoresizingMaskIntoConstraints = NO;

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.tableView.dataSource = self;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 60;
    self.tableView.backgroundColor = [UIColor clearColor];
    self.tableView.separatorColor = [UIColor systemGray5Color];
    self.tableView.separatorInset = UIEdgeInsetsMake(0, 20, 0, 20);
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;

    UIView *card = [[UIView alloc] init];
    card.backgroundColor = [UIColor whiteColor];
    card.layer.cornerRadius = 20;
    card.layer.borderWidth = 1;
    card.layer.borderColor = [UIColor systemGray5Color].CGColor;
    card.layer.shadowColor = [UIColor colorWithRed:0.05 green:0.2 blue:0.1 alpha:0.10].CGColor;
    card.layer.shadowOpacity = 1.0;
    card.layer.shadowRadius = 12;
    card.layer.shadowOffset = CGSizeMake(0, 4);
    card.translatesAutoresizingMaskIntoConstraints = NO;

    [self.view addSubview:grabber];
    UILabel *versionLabel = [[UILabel alloc] init];
    versionLabel.text = @"当前版本：v3.2.51 正式版";
    versionLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightRegular];
    versionLabel.textColor = [UIColor systemGray2Color];
    versionLabel.textAlignment = NSTextAlignmentCenter;
    versionLabel.translatesAutoresizingMaskIntoConstraints = NO;

    [self.view addSubview:titleIcon];
    [self.view addSubview:title];
    [self.view addSubview:settingsButton];
    [self.view addSubview:copyButton];
    [self.view addSubview:clearButton];
    [self.view addSubview:stats];
    [self.view addSubview:card];
    [self.view addSubview:self.tableView];
    [self.view addSubview:versionLabel];
    [card addSubview:autoRow];
    [NSLayoutConstraint activateConstraints:@[
        [grabber.topAnchor constraintEqualToAnchor:self.view.topAnchor constant:10],
        [grabber.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [grabber.widthAnchor constraintEqualToConstant:44], [grabber.heightAnchor constraintEqualToConstant:6],
        [titleIcon.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:24],
        [titleIcon.centerYAnchor constraintEqualToAnchor:title.centerYAnchor],
        [titleIcon.widthAnchor constraintEqualToConstant:30], [titleIcon.heightAnchor constraintEqualToConstant:30],
        [title.topAnchor constraintEqualToAnchor:grabber.bottomAnchor constant:18],
        [title.leadingAnchor constraintEqualToAnchor:titleIcon.trailingAnchor constant:10],
        [title.trailingAnchor constraintLessThanOrEqualToAnchor:settingsButton.leadingAnchor constant:-10],
        [settingsButton.trailingAnchor constraintEqualToAnchor:copyButton.leadingAnchor constant:-8],
        [settingsButton.centerYAnchor constraintEqualToAnchor:title.centerYAnchor],
        [copyButton.trailingAnchor constraintEqualToAnchor:clearButton.leadingAnchor constant:-8],
        [copyButton.centerYAnchor constraintEqualToAnchor:title.centerYAnchor],
        [clearButton.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],
        [clearButton.centerYAnchor constraintEqualToAnchor:title.centerYAnchor],
        [stats.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:18],
        [stats.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:24],
        [stats.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-24],
        [card.topAnchor constraintEqualToAnchor:stats.bottomAnchor constant:18],
        [card.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [card.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],

        [autoRow.topAnchor constraintEqualToAnchor:card.topAnchor constant:14],
        [autoRow.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [autoRow.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],

        [card.bottomAnchor constraintEqualToAnchor:autoRow.bottomAnchor constant:14],
        [self.tableView.topAnchor constraintEqualToAnchor:card.bottomAnchor constant:12],
        [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [self.tableView.bottomAnchor constraintEqualToAnchor:versionLabel.topAnchor constant:-6],
        [versionLabel.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [versionLabel.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-4],
    ]];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onLogUpdated) name:@"LogUpdated" object:nil];
    [self refresh];
}

- (UIView *)iconWithName:(NSString *)name size:(CGFloat)size {
    UIImageView *imageView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:name]];
    imageView.tintColor = [UIColor whiteColor];
    imageView.contentMode = UIViewContentModeScaleAspectFit;
    if (size <= 26) {
        UIView *badge = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 30, 30)];
        CAGradientLayer *grad = [CAGradientLayer layer];
        grad.frame = badge.bounds;
        grad.colors = @[(__bridge id)[UIColor colorWithRed:0.12 green:0.70 blue:0.36 alpha:1.0].CGColor, (__bridge id)[UIColor colorWithRed:0.04 green:0.55 blue:0.27 alpha:1.0].CGColor];
        grad.startPoint = CGPointMake(0, 0); grad.endPoint = CGPointMake(1, 1);
        grad.cornerRadius = 15;
        [badge.layer insertSublayer:grad atIndex:0];
        imageView.frame = CGRectMake(8, 8, 14, 14);
        [badge addSubview:imageView];
        [badge.widthAnchor constraintEqualToConstant:30].active = YES;
        [badge.heightAnchor constraintEqualToConstant:30].active = YES;
        return badge;
    }
    imageView.tintColor = [UIColor colorWithRed:0.06 green:0.62 blue:0.32 alpha:1.0];
    return imageView;
}

- (UIButton *)topBarButtonWithIcon:(NSString *)iconName action:(SEL)action accessibilityLabel:(NSString *)label {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold];
    UIImage *img = [UIImage systemImageNamed:iconName withConfiguration:config];
    [btn setImage:img forState:UIControlStateNormal];
    btn.tintColor = [UIColor whiteColor];
    // v3.2.51: 渐变渲染为圆形背景图，图标由 setImage 置于其上，不再被渐变层遮挡。
    CGSize sz = CGSizeMake(34, 34);
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:sz];
    UIImage *bg = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, sz.width, sz.height)] addClip];
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[] = {0.16f, 0.74f, 0.42f, 1.0f, 0.03f, 0.52f, 0.26f, 1.0f};
        CGFloat locs[] = {0.0f, 1.0f};
        CGGradientRef g = CGGradientCreateWithColorComponents(cs, comps, locs, 2);
        CGContextDrawLinearGradient(c, g, CGPointMake(0, 0), CGPointMake(sz.width, sz.height), 0);
        CGGradientRelease(g);
        CGColorSpaceRelease(cs);
    }];
    [btn setBackgroundImage:bg forState:UIControlStateNormal];
    btn.accessibilityLabel = label;
    if (action) [btn addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    btn.translatesAutoresizingMaskIntoConstraints = NO;
    [btn.widthAnchor constraintEqualToConstant:34].active = YES;
    [btn.heightAnchor constraintEqualToConstant:34].active = YES;
    return btn;
}

- (UILabel *)statLabelWithPrefix:(NSString *)prefix {
    UILabel *label = [[UILabel alloc] init];
    label.numberOfLines = 2;
    label.font = [UIFont monospacedDigitSystemFontOfSize:20 weight:UIFontWeightBold];
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.72;
    label.textColor = [UIColor colorWithRed:0.06 green:0.62 blue:0.32 alpha:1.0];
    return label;
}

- (UIStackView *)statWithIcon:(NSString *)icon label:(UILabel *)label {
    UIView *badge = [self iconWithName:icon size:24];
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[badge, label]];
    stack.spacing = 8;
    stack.alignment = UIStackViewAlignmentCenter;
    return stack;
}

- (void)showFriendRankPanel {
    AntForestFriendRankPanel *panel = [[AntForestFriendRankPanel alloc] init];
    panel.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 15.0, *)) {
        panel.sheetPresentationController.detents = @[[UISheetPresentationControllerDetent mediumDetent], [UISheetPresentationControllerDetent largeDetent]];
    }
    [self presentViewController:panel animated:YES completion:nil];
}

- (void)onLogUpdated {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(refresh) object:nil];
    [self performSelector:@selector(refresh) withObject:nil afterDelay:0.15];
}

- (void)refresh {
    AntForestManager *manager = [AntForestManager sharedInstance];
    [manager checkAndResetTodayEnergyIfNeeded];
    self.todayLabel.text = [NSString stringWithFormat:@"今日\n%ld g", (long)manager.todayCollectedEnergy];
    if (manager.totalCollectedEnergy >= 1000) {
        self.totalLabel.text = [NSString stringWithFormat:@"累计\n%.2f kg", manager.totalCollectedEnergy / 1000.0];
    } else {
        self.totalLabel.text = [NSString stringWithFormat:@"累计\n%ld g", (long)manager.totalCollectedEnergy];
    }
    [self.tableView reloadData];
    // v4.7.43: 刷新首页"任务完成度速览"——与导出日志同源，未完成置顶、同类只取最新一行。
    if (self.afOverviewLabel) {
        NSArray *afOvLogs = manager.logRecord.reverseObjectEnumerator.allObjects;
        NSMutableArray *afOvPending = [NSMutableArray array];
        NSMutableArray *afOvDone = [NSMutableArray array];
        NSMutableSet *afOvSeen = [NSMutableSet set];
        for (NSString *afOvRec in afOvLogs) {
            if (![afOvRec isKindOfClass:NSString.class]) continue;
            NSRange afOvMk = [afOvRec rangeOfString:@"⟳["];
            if (afOvMk.location == NSNotFound) continue;
            NSString *afOvLine = [afOvRec substringFromIndex:afOvMk.location];
            if ([afOvLine rangeOfString:@"%）"].location == NSNotFound) continue;
            NSRange afOvRb = [afOvLine rangeOfString:@"]"];
            NSString *afOvCat = afOvRb.location != NSNotFound ? [afOvLine substringToIndex:afOvRb.location + 1] : afOvLine;
            if ([afOvSeen containsObject:afOvCat]) continue;
            [afOvSeen addObject:afOvCat];
            if ([afOvLine containsString:@"（100%）"]) [afOvDone addObject:afOvLine]; else [afOvPending addObject:afOvLine];
        }
        // v4.7.45: 速览只显示未完成任务；已完成的不在本区域展示（导出日志里仍保留完成分组）。
        if (!afOvPending.count) {
            self.afOverviewLabel.text = afOvDone.count ? @"✅ 今日任务已全部完成" : @"暂无进行中的任务";
        } else {
            NSMutableString *afOvText = [NSMutableString string];
            for (NSString *afOvLine in afOvPending) [afOvText appendFormat:@"%@\n", afOvLine];
            self.afOverviewLabel.text = [afOvText stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]];
        }
    }
}

- (void)toggleAutoCollect:(UISwitch *)sender {
    AntForestManager *manager = [AntForestManager sharedInstance];
    manager.enableAutoCollect = sender.on;
    self.statusLabel.text = sender.on ? @"运行中" : @"已关闭";
    [[NSUserDefaults standardUserDefaults] setBool:sender.on forKey:@"enableAutoCollect"];
    [manager recordStage:[NSString stringWithFormat:@"收取 · 自动收取已%@", sender.on ? @"开启" : @"关闭"]];
    if (sender.on) {
        if (manager.enableBackgroundLoop) [manager startAutoCollectTimerWithInterval:manager.collectInterval ?: 300];
        [manager startScheduledCollectTimer];
        if (!manager.enableBackgroundLoop && manager.jsBridge) [manager autoCollectBubbles];
    } else {
        [manager stopAutoCollectTimer];
        [manager.scheduledCollectTimer invalidate];
        manager.scheduledCollectTimer = nil;
        // 自动收取与定时收取均关闭、且无扫描在跑时停掉后台脉冲定时器，避免关闭后仍每 5s 唤醒主线程。
        // 若仍有扫描在跑则保留，让看门狗继续兜底解除可能的锁死。
        if (!manager.isScanRunning) [manager stopBackgroundPulseTimer];
    }
}// v3.2.51: removed 5 unused collect methods (moved to SettingsPanel)
- (void)toggleScheduledCollect:(UISwitch *)sender {
    AntForestManager *manager = AntForestManager.sharedInstance;
    manager.enableScheduledCollect = sender.on;
    [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:@"enableScheduledCollect"];
    if (manager.enableAutoCollect) [manager startScheduledCollectTimer];
}

- (void)showSettings {
    AntForestSettingsPanel *settings = [[AntForestSettingsPanel alloc] init];
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:settings];
    navigation.modalPresentationStyle = UIModalPresentationPageSheet;
    [self presentViewController:navigation animated:YES completion:nil];
}

- (void)clearLogs {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"清理选项" message:@"请选择您需要执行的清理操作：" preferredStyle:UIAlertControllerStyleActionSheet];
    
    [alert addAction:[UIAlertAction actionWithTitle:@"仅清空运行日志（保留今日/累计克数）" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        AntForestManager *manager = [AntForestManager sharedInstance];
        [manager.logRecord removeAllObjects];
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"logRecord"];
        [manager clearProbeLogs];
        [self refresh];
    }]];
    
    [alert addAction:[UIAlertAction actionWithTitle:@"清空日志并重置能量统计克数" style:UIAlertActionStyleDestructive handler:^(UIAlertAction * _Nonnull action) {
        AntForestManager *manager = [AntForestManager sharedInstance];
        [manager.logRecord removeAllObjects];
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"logRecord"];
        [manager clearProbeLogs];
        manager.todayCollectedEnergy = 0;
        manager.totalCollectedEnergy = 0;
        [[NSUserDefaults standardUserDefaults] setInteger:0 forKey:@"todayCollectedEnergy"];
        [[NSUserDefaults standardUserDefaults] setInteger:0 forKey:@"totalCollectedEnergy"];
        [self refresh];
    }]];
    
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    
    if (alert.popoverPresentationController) {
        alert.popoverPresentationController.sourceView = self.view;
        alert.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2, 1, 1);
    }
    
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)copyDiagnosticLogs:(UIButton *)sender {
    AntForestManager *manager = AntForestManager.sharedInstance;
    [manager checkAndResetTodayEnergyIfNeeded];
    NSArray *logs = manager.logRecord.reverseObjectEnumerator.allObjects;
    NSPredicate *predicate = [NSPredicate predicateWithBlock:^BOOL(NSString *log, __unused NSDictionary *bindings) {
        return log.length > 0 && ![log containsString:@"[Diag]"] && ![log containsString:@"诊断 ·"];
    }];
    NSArray *records = [logs filteredArrayUsingPredicate:predicate];
    NSString *rewardDesc = manager.enableAutoRewardTasks ? [NSString stringWithFormat:@"开（每日 %@）", manager.rewardTaskStartTime ?: @"07:00"] : @"关";
    NSString *header = [NSString stringWithFormat:@"AntForestPort-Ocean 收取日志\n导出时间：%@\n配置：自动收取=%@，收取自己=%@，自动能量雨=%@，赚能量（打地鼠玩法）=%@，神奇海洋清理=%@，神奇海洋任务=%@，领奖励与森林寻宝=%@，AI摸鱼=%@，芭芭农场做任务集肥料=%@，蚂蚁庄园=%@，新版保护地（大富翁）=%@，自动复活好友过期能量=%@，后台循环=%@，循环间隔=%ld 秒，定时收取=%@，打开蚂蚁森林自动浇水=%@，定时自动浇水=%@（%ld g，%lu 位好友），步数模拟=%@\n统计：今日=%ld g，累计=%ld g，日志条目=%lu\n\n",
                      getCurrentDateTimeString(), manager.enableAutoCollect ? @"开" : @"关", manager.enableSelfCollect ? @"开" : @"关", manager.enableAutoRain ? @"开" : @"关", manager.enableAutoEarn ? @"开" : @"关", manager.enableCleanOcean ? @"开" : @"关", manager.enableAutoOceanTasks ? @"开" : @"关", rewardDesc, manager.enableAutoAIFish ? @"开" : @"关", manager.enableAutoFarmTasks ? @"开" : @"关", manager.enableAutoManor ? @"开" : @"关", manager.enableAutoPatrolNew ? @"开" : @"关", manager.enableAutoRevive ? @"开" : @"关", manager.enableBackgroundLoop ? @"开" : @"关", (long)manager.collectInterval, manager.enableScheduledCollect ? @"开" : @"关", manager.enableWaterOnLaunch ? @"开" : @"关", manager.enableAutoWater ? @"开" : @"关", (long)manager.waterGrams, (unsigned long)manager.waterFriendIds.count, AFStepSimulator.shared.enabled ? @"开" : @"关", (long)manager.todayCollectedEnergy, (long)manager.totalCollectedEnergy, (unsigned long)records.count];
    NSMutableString *fullOutput = [NSMutableString stringWithString:header];
    // v4.7.41: 未完成任务速览置顶——把带进度的 ⟳ 行集中到顶部，未完成的在前，免去逐条翻找。
    {
        NSMutableArray *pendingLines = [NSMutableArray array];
        NSMutableArray *finishedLines = [NSMutableArray array];
        for (NSString *rec in records) {
            NSRange mk = [rec rangeOfString:@"⟳["];
            if (mk.location == NSNotFound) continue;
            NSString *line = [rec substringFromIndex:mk.location];
            if ([line rangeOfString:@"%）"].location == NSNotFound) continue;
            if ([line containsString:@"（100%）"]) [finishedLines addObject:line];
            else [pendingLines addObject:line];
        }
        if (pendingLines.count || finishedLines.count) {
            [fullOutput appendFormat:@"========================================\n🔔 任务完成度速览（未完成置顶 · 待办 %lu 项）\n========================================\n\n", (unsigned long)pendingLines.count];
            for (NSString *l in pendingLines) [fullOutput appendFormat:@"%@\n", l];
            if (finishedLines.count) {
                [fullOutput appendString:@"\n—— 已完成 ——\n"];
                for (NSString *l in finishedLines) [fullOutput appendFormat:@"%@\n", l];
            }
            [fullOutput appendString:@"\n"];
        }
    }
    if (records.count) {
        [fullOutput appendString:[records componentsJoinedByString:@"\n\n"]];
    } else {
        [fullOutput appendString:@"没有常规收取日志\n"];
    }
    
    // v3.2.16 ⑤执行历史：带出今日各玩法的调度决策（跳过/降级/AlreadyDone 原因）
    {
        NSDateFormatter *hFmt = [[NSDateFormatter alloc] init];
        [hFmt setDateFormat:@"yyyy-MM-dd"];
        NSString *hToday = [hFmt stringFromDate:[NSDate date]];
        NSString *hKey = [@"afTaskHistory_" stringByAppendingString:hToday];
        NSArray *history = [NSUserDefaults.standardUserDefaults arrayForKey:hKey];
        if (history.count) {
            [fullOutput appendFormat:@"\n\n========================================\n📋 今日执行历史（共 %lu 条）\n========================================\n\n", (unsigned long)history.count];
            [fullOutput appendString:[history componentsJoinedByString:@"\n"]];
        }
        NSString *hReason = [NSUserDefaults.standardUserDefaults stringForKey:@"afGlobalRiskStopReason"];
        NSString *hStopDate = [NSUserDefaults.standardUserDefaults stringForKey:@"afGlobalRiskStopDate"];
        if ([hStopDate isEqualToString:hToday] && hReason.length) {
            [fullOutput appendFormat:@"\n\n⚠️ 今日已触发全局风控熔断（原因：%@），所有自动化已暂停，跨天自动恢复。", hReason];
        }
    }
    
    NSArray *probes = manager.probeRecords;
    if (probes.count) {
        [fullOutput appendFormat:@"\n\n========================================\n📋 全量抓包探针数据（共 %lu 条）\n========================================\n\n", (unsigned long)probes.count];
        [fullOutput appendString:[probes componentsJoinedByString:@"\n\n"]];
    }
    
    UIPasteboard.generalPasteboard.string = fullOutput;
    [sender setImage:[UIImage systemImageNamed:@"checkmark"] forState:UIControlStateNormal];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [sender setImage:[UIImage systemImageNamed:@"doc.on.doc"] forState:UIControlStateNormal];
    });
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return ((AntForestManager *)[AntForestManager sharedInstance]).logRecord.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *identifier = @"LogCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    UIImageView *icon;
    UILabel *label;
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark.circle.fill"]];
        icon.tag = 1;
        icon.tintColor = [UIColor colorWithRed:0.07 green:0.31 blue:0.18 alpha:1.0];
        icon.translatesAutoresizingMaskIntoConstraints = NO;
        label = [[UILabel alloc] init];
        label.tag = 2;
        label.font = [UIFont systemFontOfSize:14];
        label.numberOfLines = 0;
        label.lineBreakMode = NSLineBreakByWordWrapping;
        label.translatesAutoresizingMaskIntoConstraints = NO;
        [cell.contentView addSubview:icon];
        [cell.contentView addSubview:label];
        [NSLayoutConstraint activateConstraints:@[
            [icon.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:20],
            [icon.centerYAnchor constraintEqualToAnchor:cell.contentView.centerYAnchor],
            [icon.widthAnchor constraintEqualToConstant:24], [icon.heightAnchor constraintEqualToConstant:24],
            [label.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:12],
            [label.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:8],
            [label.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-20],
            [label.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-8],
        ]];
    } else {
        icon = [cell.contentView viewWithTag:1];
        label = [cell.contentView viewWithTag:2];
    }
    NSArray *logs = ((AntForestManager *)[AntForestManager sharedInstance]).logRecord;
    label.text = logs[logs.count - indexPath.row - 1];
    cell.backgroundColor = [UIColor clearColor];
    return cell;
}

@end

#pragma mark - v3.2.51 好友收取排行榜面板
@implementation AntForestFriendRankPanel

- (void)viewDidLoad {
    [super viewDidLoad];
    // v4.7.35: App 从后台回前台时，面板可能仍开着且 rankRows 缓存了跨天前的数据，自动重载一次。
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(loadRank) name:UIApplicationDidBecomeActiveNotification object:nil];
    self.view.backgroundColor = [UIColor colorWithRed:0.96 green:0.98 blue:0.96 alpha:1.0];
    self.title = @"收取排行榜";

    UIView *grabber = [[UIView alloc] init];
    grabber.backgroundColor = [UIColor systemGray3Color];
    grabber.layer.cornerRadius = 3;
    grabber.translatesAutoresizingMaskIntoConstraints = NO;

    UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:@[@"好友榜", @"PK榜好友"]];
    seg.selectedSegmentIndex = 0;
    [seg addTarget:self action:@selector(switchRank:) forControlEvents:UIControlEventValueChanged];
    seg.translatesAutoresizingMaskIntoConstraints = NO;
    self.segment = seg;

    UILabel *hint = [[UILabel alloc] init];
    hint.text = @"仅展示今日实际收取过能量的好友";
    hint.font = [UIFont systemFontOfSize:12];
    hint.textColor = [UIColor secondaryLabelColor];
    hint.textAlignment = NSTextAlignmentCenter;
    hint.translatesAutoresizingMaskIntoConstraints = NO;

    UITableView *tv = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    tv.dataSource = self;
    tv.delegate = self;
    tv.rowHeight = 54;
    tv.backgroundColor = [UIColor clearColor];
    tv.tableFooterView = [UIView new];
    tv.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView = tv;

    [self.view addSubview:grabber];
    [self.view addSubview:seg];
    [self.view addSubview:hint];
    [self.view addSubview:tv];

    [NSLayoutConstraint activateConstraints:@[
        [grabber.topAnchor constraintEqualToAnchor:self.view.topAnchor constant:10],
        [grabber.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [grabber.widthAnchor constraintEqualToConstant:44], [grabber.heightAnchor constraintEqualToConstant:6],
        [seg.topAnchor constraintEqualToAnchor:grabber.bottomAnchor constant:16],
        [seg.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [seg.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],
        [hint.topAnchor constraintEqualToAnchor:seg.bottomAnchor constant:10],
        [hint.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [hint.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],
        [tv.topAnchor constraintEqualToAnchor:hint.bottomAnchor constant:10],
        [tv.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:0],
        [tv.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:0],
        [tv.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor constant:0],
    ]];
    [self loadRank];
}

- (void)switchRank:(UISegmentedControl *)sender {
    [self loadRank];
}

- (void)loadRank {
    // v4.7.35: 打开榜单前先做跨天校验——凌晨跨天后若尚未收取，持久键里仍是昨天的榜单残留。
    //  checkAndResetTodayEnergyIfNeeded 幂等（按 todayCollectedEnergyDate 判跨天），同一天不误清。
    [[AntForestManager sharedInstance] checkAndResetTodayEnergyIfNeeded];
    NSString *key = (self.segment.selectedSegmentIndex == 0) ? @"afFriendCollectRankToday" : @"afPkFriendCollectRankToday";
    NSDictionary *raw = [[NSUserDefaults standardUserDefaults] dictionaryForKey:key] ?: @{};
    NSMutableArray *rows = [NSMutableArray array];
    [raw enumerateKeysAndObjectsUsingBlock:^(id uid, id obj, BOOL *stop) {
        if (![obj isKindOfClass:NSDictionary.class]) return;
        NSInteger grams = [obj[@"e"] integerValue];
        if (grams <= 0) return;
        NSString *name = [obj[@"n"] isKindOfClass:NSString.class] ? obj[@"n"] : @"好友";
        // v3.2.51: 历史排行榜记录名为"好友"占位时, 用 uid 实时回查 friendsName 补真名(当前数据立即生效)。
        if ([name isEqualToString:@"好友"] && [uid isKindOfClass:NSString.class]) {
            id afLiveContact = AntForestManager.sharedInstance.friendsName[uid];
            NSString *afLiveName = nil;
            if ([afLiveContact isKindOfClass:NSString.class]) afLiveName = (NSString *)afLiveContact;
            else afLiveName = [AntForestManager extractNameFromDictionary:afLiveContact];
            if (afLiveName.length && ![afLiveName isEqualToString:@"好友"]) name = afLiveName;
        }
        [rows addObject:@{@"n": name, @"e": @(grams)}];
    }];
    [rows sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"e"] compare:a[@"e"]];
    }];
    self.rankRows = rows;
    [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.rankRows.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cid = @"afFriendRankCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:cid];
    NSDictionary *row = self.rankRows[indexPath.row];
    NSInteger rank = indexPath.row + 1;
    NSString *badge = [NSString stringWithFormat:@"%ld", (long)rank];
    cell.textLabel.text = [NSString stringWithFormat:@"%@  %@", badge, row[@"n"]];
    cell.textLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%ld g", (long)[row[@"e"] integerValue]];
    cell.detailTextLabel.textColor = [UIColor colorWithRed:0.06 green:0.62 blue:0.32 alpha:1.0];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    return cell;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    NSInteger total = 0;
    for (NSDictionary *r in self.rankRows) total += [r[@"e"] integerValue];
    UILabel *h = [[UILabel alloc] init];
    NSInteger afGiftG = [[NSUserDefaults standardUserDefaults] integerForKey:@"afTodayGiftEnergy"];
    h.numberOfLines = 2;
    h.text = [NSString stringWithFormat:@"  共 %lu 位好友 · 好友榜合计 %ld g\n  今日赠能/巡护 %ld g（单列 · 不进好友榜）", (unsigned long)self.rankRows.count, (long)total, (long)afGiftG];
    h.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    h.textColor = [UIColor colorWithRed:0.06 green:0.62 blue:0.32 alpha:1.0];
    h.backgroundColor = [UIColor colorWithRed:0.91 green:0.97 blue:0.93 alpha:1.0];
    return h;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return 46;
}

@end

static void showLogPanel(UIButton *button) {
    UIResponder *responder = button;
    while (responder && ![responder isKindOfClass:[UIViewController class]]) responder = responder.nextResponder;
    UIViewController *presenter = (UIViewController *)responder;
    if (!presenter) presenter = [UIApplication sharedApplication].keyWindow.rootViewController;
    while (presenter.presentedViewController) presenter = presenter.presentedViewController;
    if (!presenter) return;
    AntForestLogPanel *panel = [[AntForestLogPanel alloc] init];
    panel.modalPresentationStyle = UIModalPresentationPageSheet;
    if (@available(iOS 16.0, *)) {
        panel.sheetPresentationController.detents = @[[UISheetPresentationControllerDetent customDetentWithIdentifier:@"log" resolver:^CGFloat(id<UISheetPresentationControllerDetentResolutionContext> context) { return 600; }]];
    } else if (@available(iOS 15.0, *)) {
        panel.sheetPresentationController.detents = @[[UISheetPresentationControllerDetent mediumDetent], [UISheetPresentationControllerDetent largeDetent]];
        if ([UIScreen mainScreen].bounds.size.height <= 736) {
            panel.sheetPresentationController.selectedDetentIdentifier = UISheetPresentationControllerDetentIdentifierLarge;
        }
    }
    [presenter presentViewController:panel animated:YES completion:nil];
}

static BOOL buttonIsCollapsed(UIButton *button) {
    return [objc_getAssociatedObject(button, AntForestButtonCollapsedKey) boolValue];
}

static BOOL buttonIsOnLeft(UIButton *button) {
    NSNumber *side = [[NSUserDefaults standardUserDefaults] objectForKey:AntForestButtonSideKey];
    return side ? side.boolValue : button.center.x <= button.superview.bounds.size.width / 2;
}

static CGFloat buttonCenterY(UIButton *button) {
    UIView *view = button.superview;
    UIEdgeInsets safe = view.safeAreaInsets;
    return MIN(MAX(button.center.y, safe.top + 24), view.bounds.size.height - safe.bottom - 24);
}

static void saveButtonPosition(UIButton *button, BOOL left) {
    UIView *view = button.superview;
    if (!view.bounds.size.width || !view.bounds.size.height) return;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    [defaults setFloat:button.center.x / view.bounds.size.width forKey:AntForestButtonXKey];
    [defaults setFloat:button.center.y / view.bounds.size.height forKey:AntForestButtonYKey];
    [defaults setBool:left forKey:AntForestButtonSideKey];
}

static void setButtonCollapsed(UIButton *button, BOOL collapsed, BOOL animated) {
    UIView *view = button.superview;
    if (!view) return;
    BOOL left = buttonIsOnLeft(button);
    UIEdgeInsets safe = view.safeAreaInsets;
    CGFloat scale = 0.72;
    CGFloat visibleWidth = 14;
    CGFloat halfWidth = button.bounds.size.width * scale / 2;
    CGPoint center = CGPointMake(left ? safe.left - halfWidth + visibleWidth : view.bounds.size.width - safe.right + halfWidth - visibleWidth, buttonCenterY(button));
    if (!collapsed) center.x = left ? safe.left + 24 : view.bounds.size.width - safe.right - 24;
    void (^changes)(void) = ^{
        button.transform = collapsed ? CGAffineTransformMakeScale(scale, scale) : CGAffineTransformIdentity;
        button.alpha = collapsed ? 0.88 : 1.0;
        button.center = center;
    };
    if (animated) [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut animations:changes completion:nil];
    else changes();
    objc_setAssociatedObject(button, AntForestButtonCollapsedKey, @(collapsed), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void scheduleButtonCollapse(UIButton *button) {
    NSInteger token = [objc_getAssociatedObject(button, AntForestButtonCollapseTokenKey) integerValue] + 1;
    objc_setAssociatedObject(button, AntForestButtonCollapseTokenKey, @(token), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (button.superview && [objc_getAssociatedObject(button, AntForestButtonCollapseTokenKey) integerValue] == token) {
            setButtonCollapsed(button, YES, YES);
        }
    });
}

static void expandButton(UIButton *button) {
    NSInteger token = [objc_getAssociatedObject(button, AntForestButtonCollapseTokenKey) integerValue] + 1;
    objc_setAssociatedObject(button, AntForestButtonCollapseTokenKey, @(token), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (buttonIsCollapsed(button)) setButtonCollapsed(button, NO, YES);
}

static void dockButton(UIButton *button) {
    UIView *view = button.superview;
    BOOL left = button.center.x <= view.bounds.size.width / 2;
    [[NSUserDefaults standardUserDefaults] setBool:left forKey:AntForestButtonSideKey];
    setButtonCollapsed(button, NO, YES);
    saveButtonPosition(button, left);
    scheduleButtonCollapse(button);
}

static void handleButtonPan(id controller, SEL _cmd, UIPanGestureRecognizer *gesture) {
    UIButton *button = (UIButton *)gesture.view;
    UIView *view = button.superview;
    if (!view) return;
    CGPoint translation = [gesture translationInView:view];
    if (buttonIsCollapsed(button)) {
        BOOL inward = buttonIsOnLeft(button) ? translation.x > 10 : translation.x < -10;
        if (inward) {
            expandButton(button);
            [gesture setTranslation:CGPointZero inView:view];
        } else if (gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled) {
            scheduleButtonCollapse(button);
        }
        return;
    }
    if (gesture.state == UIGestureRecognizerStateBegan) expandButton(button);
    if (gesture.state == UIGestureRecognizerStateChanged || gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled) {
        CGPoint center = CGPointMake(button.center.x + translation.x, button.center.y + translation.y);
        UIEdgeInsets safe = view.safeAreaInsets;
        center.x = MIN(MAX(center.x, safe.left + 24), view.bounds.size.width - safe.right - 24);
        center.y = MIN(MAX(center.y, safe.top + 24), view.bounds.size.height - safe.bottom - 24);
        button.center = center;
        [gesture setTranslation:CGPointZero inView:view];
    }
    if (gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled) dockButton(button);
}

static void addLogButton(UIViewController *controller, BOOL reveal) {
    if (!controller.view) return;
    
    UIWindow *window = controller.view.window;
    if (!window) window = [UIApplication sharedApplication].keyWindow;
    if (!window && [UIApplication sharedApplication].windows.count > 0) {
        window = [UIApplication sharedApplication].windows.firstObject;
    }
    
    // 全局 Window 层级防重：保证全局有且仅有一个叶子按钮
    UIButton *existingButton = nil;
    if (window) {
        existingButton = (UIButton *)[window viewWithTag:AntForestButtonTag];
    }
    if (!existingButton && controller.view) {
        existingButton = (UIButton *)[controller.view viewWithTag:AntForestButtonTag];
    }
    
    if (existingButton) {
        if (reveal) {
            expandButton(existingButton);
            scheduleButtonCollapse(existingButton);
        }
        return;
    }
    
    NSString *clsName = NSStringFromClass(controller.class);
    if (![controller isKindOfClass:NSClassFromString(@"H5WebViewController")] &&
        ![clsName containsString:@"Launcher"] &&
        ![clsName isEqualToString:@"DTViewController"]) {
        return;
    }
    
    UIView *parentView = window ?: controller.view;
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.tag = AntForestButtonTag;
    button.tintColor = UIColor.whiteColor;
    button.backgroundColor = [UIColor colorWithRed:0.06 green:0.22 blue:0.14 alpha:0.92];
    button.layer.cornerRadius = 24;
    button.layer.shadowColor = UIColor.blackColor.CGColor;
    button.layer.shadowOpacity = 0.2;
    button.layer.shadowRadius = 8;
    button.frame = CGRectMake(parentView.bounds.size.width - 64, parentView.safeAreaInsets.top + 160, 48, 48);
    button.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleBottomMargin;
    UIImage *image = [UIImage systemImageNamed:@"leaf.fill"];
    [button setImage:image forState:UIControlStateNormal];
    [parentView addSubview:button];
    [button addAction:[UIAction actionWithHandler:^(__kindof UIAction * _Nonnull action) {
        if (buttonIsCollapsed(button)) { expandButton(button); scheduleButtonCollapse(button); }
        else showLogPanel(button);
    }] forControlEvents:UIControlEventTouchUpInside];
    CGFloat savedX = [[NSUserDefaults standardUserDefaults] floatForKey:AntForestButtonXKey];
    CGFloat savedY = [[NSUserDefaults standardUserDefaults] floatForKey:AntForestButtonYKey];
    if (savedX > 0 && savedY > 0) button.center = CGPointMake(savedX * parentView.bounds.size.width, savedY * parentView.bounds.size.height);
    
    Class targetClass = parentView.class;
    if (!class_getInstanceMethod(targetClass, @selector(antforestHandlePan:))) {
        class_addMethod(targetClass, @selector(antforestHandlePan:), (IMP)handleButtonPan, "v@:@");
    }
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:parentView action:@selector(antforestHandlePan:)];
    [button addGestureRecognizer:pan];
    if (reveal) scheduleButtonCollapse(button);
    else setButtonCollapsed(button, YES, NO);
}

static id unarchiveDataSafe(NSData *data, Class primaryClass) {
    if (!data) return nil;
    NSError *error = nil;
    NSSet *classes = [NSSet setWithArray:@[NSDictionary.class, NSArray.class, NSString.class, NSNumber.class]];
    id obj = [NSKeyedUnarchiver unarchivedObjectOfClasses:classes fromData:data error:&error];
    if (!obj) {
        @try {
            obj = [NSKeyedUnarchiver unarchiveObjectWithData:data];
        } @catch (__unused NSException *e) {}
    }
    return [obj isKindOfClass:primaryClass] ? obj : nil;
}

static void initializeManager(void) {
    AntForestManager *manager = [AntForestManager sharedInstance];
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSData *bubbles = [defaults objectForKey:@"friendsBubbles"];
    NSData *names = [defaults objectForKey:@"friendsName"];
    NSData *logs = [defaults objectForKey:@"logRecord"];
    NSData *ranks = [defaults objectForKey:@"cachedFriendsRank"];
    manager.friendsBubbles = [unarchiveDataSafe(bubbles, NSDictionary.class) mutableCopy] ?: [NSMutableDictionary dictionary];
    manager.friendsName = [unarchiveDataSafe(names, NSDictionary.class) mutableCopy] ?: [NSMutableDictionary dictionary];
    manager.friendsRank = [unarchiveDataSafe(ranks, NSDictionary.class) mutableCopy] ?: [NSMutableDictionary dictionary];
    manager.logRecord = [unarchiveDataSafe(logs, NSArray.class) mutableCopy] ?: [NSMutableArray array];
    manager.totalCollectedEnergy = [defaults integerForKey:@"totalCollectedEnergy"];
    if (manager.totalCollectedEnergy > 1000000) {
        manager.totalCollectedEnergy = 0;
        [defaults setInteger:0 forKey:@"totalCollectedEnergy"];
    }
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.dateFormat = @"yyyy-MM-dd";
    NSString *today = [formatter stringFromDate:NSDate.date];
    if ([[defaults stringForKey:@"todayCollectedEnergyDate"] isEqualToString:today]) {
        manager.todayCollectedEnergy = [defaults integerForKey:@"todayCollectedEnergy"];
        if (manager.todayCollectedEnergy > 50000) {
            manager.todayCollectedEnergy = 0;
            [defaults setInteger:0 forKey:@"todayCollectedEnergy"];
        }
    } else {
        manager.todayCollectedEnergy = 0;
        [defaults setInteger:0 forKey:@"todayCollectedEnergy"];
        [defaults setObject:today forKey:@"todayCollectedEnergyDate"];
        // v4.7.36: 此处曾只写日期、漏清榜单键，导致后续 checkAndReset 误判"已跨天"跳过，
        //          排行榜一直显示昨天的残留数据。补清，与 checkAndResetTodayEnergyIfNeeded 保持一致。
        [defaults removeObjectForKey:@"afFriendCollectRankToday"];
        [defaults removeObjectForKey:@"afPkFriendCollectRankToday"];
        [defaults synchronize];
    }
    // v4.7.37: 一次性自愈——升级前日期开关已被写成今天、榜单却残留昨天数据（跨天分支不再触发），
    //  首次启动本版强制清一次并置标记；今天是哪天都归零重算，之后交回正常跨天逻辑。
    if (![defaults boolForKey:@"afRankResetMigrated4737"]) {
        [defaults removeObjectForKey:@"afFriendCollectRankToday"];
        [defaults removeObjectForKey:@"afPkFriendCollectRankToday"];
        [defaults setBool:YES forKey:@"afRankResetMigrated4737"];
        [defaults synchronize];
    }
    manager.enableAutoCollect = [defaults boolForKey:@"enableAutoCollect"];
    manager.enableSelfCollect = [defaults objectForKey:@"enableSelfCollect"] ? [defaults boolForKey:@"enableSelfCollect"] : YES;
    manager.enableAutoRain = [defaults objectForKey:@"enableAutoRain"] ? [defaults boolForKey:@"enableAutoRain"] : manager.enableAutoCollect;
    manager.enableAutoEarn = [defaults objectForKey:@"enableAutoEarn"] ? [defaults boolForKey:@"enableAutoEarn"] : YES;
    manager.enableAutoRevive = [defaults objectForKey:@"enableAutoRevive"] ? [defaults boolForKey:@"enableAutoRevive"] : YES;
    manager.enablePkRankCollect = [defaults objectForKey:@"enablePkRankCollect"] ? [defaults boolForKey:@"enablePkRankCollect"] : NO;
    manager.enableRPCProbe = [defaults boolForKey:@"enableRPCProbe"]; // v4.7.30 默认关
    manager.enableCleanOcean = [defaults objectForKey:@"enableCleanOcean"] ? [defaults boolForKey:@"enableCleanOcean"] : YES;
    manager.enableAutoOceanTasks = [defaults objectForKey:@"enableAutoOceanTasks"] ? [defaults boolForKey:@"enableAutoOceanTasks"] : YES;
    manager.enableAutoRewardTasks = [defaults objectForKey:@"enableAutoRewardTasks"] ? [defaults boolForKey:@"enableAutoRewardTasks"] : YES;
    manager.rewardTaskStartTime = [defaults stringForKey:@"rewardTaskStartTime"] ?: @"07:00";
    manager.enableAutoAIFish = [defaults objectForKey:@"enableAutoAIFish"] ? [defaults boolForKey:@"enableAutoAIFish"] : YES;
    manager.enableAutoFarmTasks = [defaults objectForKey:@"enableAutoFarmTasks"] ? [defaults boolForKey:@"enableAutoFarmTasks"] : YES;
    manager.enableAutoManor = [defaults objectForKey:@"enableAutoManor"] ? [defaults boolForKey:@"enableAutoManor"] : YES;
    manager.enableAutoPatrol = NO;
    manager.enableAutoPatrolNew = [defaults objectForKey:@"enableAutoPatrolNew"] ? [defaults boolForKey:@"enableAutoPatrolNew"] : YES;
    manager.enableBackgroundLoop = [defaults objectForKey:@"enableBackgroundLoop"] ? [defaults boolForKey:@"enableBackgroundLoop"] : YES;
    manager.enableScheduledCollect = [defaults boolForKey:@"enableScheduledCollect"];
    manager.scheduledTimes = [defaults arrayForKey:@"scheduledCollectTimes"] ?: @[];
    manager.enableAutoWater = [defaults boolForKey:@"enableAutoWater"];
    manager.enableWaterOnLaunch = [defaults boolForKey:@"enableWaterOnLaunch"];
    manager.waterReminderEnabled = [defaults objectForKey:@"waterReminderEnabled"] ? [defaults boolForKey:@"waterReminderEnabled"] : YES;
    NSInteger waterEnergyId = [defaults integerForKey:@"waterEnergyId"];
    manager.waterEnergyId = (waterEnergyId >= 39 && waterEnergyId <= 42) ? waterEnergyId : 39;
    manager.waterFriendIds = [defaults arrayForKey:@"waterFriendIds"] ?: @[];
    manager.waterScheduledTimes = [defaults arrayForKey:@"waterScheduledTimes"] ?: @[];
    manager.collectInterval = MAX(1, [defaults integerForKey:@"backgroundIntervalMinutes"] ?: 5) * 60;
    manager.bridgeProbeHandler = ^{
        probeAndRestoreForestBridge();
    };
    probeAndRestoreForestBridge();
    [manager recordStage:[NSString stringWithFormat:@"诊断 · 初始化：自动=%d，循环=%d", manager.enableAutoCollect, manager.enableBackgroundLoop]];
    if (manager.enableAutoCollect && manager.enableBackgroundLoop) [manager startAutoCollectTimerWithInterval:manager.collectInterval];
    if (manager.enableAutoCollect) [manager startScheduledCollectTimer];
    if (manager.enableAutoWater) [manager startScheduledWaterTimer];
}

static BOOL isSilentTransitTaskURL(NSURL *url) {
    if (!url) return NO;
    NSString *urlStr = [url.absoluteString lowercaseString];
    return [urlStr containsString:@"starlink"] ||
           [urlStr containsString:@"market.m.taobao.com"] ||
           [urlStr containsString:@"taobao.com"] ||
           [urlStr containsString:@"tmall.com"] ||
           [urlStr containsString:@"tb.cn"] ||
           [urlStr containsString:@"wakeup-transit"] ||
           [urlStr containsString:@"taobaoqiandao"] ||
           [urlStr containsString:@"qiandao"] ||
           [urlStr containsString:@"daoliu"];
}

static void portViewDidLoad(id self, SEL _cmd) {
    originalViewDidLoad(self, _cmd);
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ initializeManager(); });
    NSURL *url = urlFromController(self);
    NSTimeInterval lastTrigger = [AntForestManager sharedInstance].lastSilentTaskTransitTimestamp;
    BOOL isRecentSilent = (lastTrigger > 0 && [[NSDate date] timeIntervalSince1970] - lastTrigger < 10.0);
    if (isRecentSilent && isSilentTransitTaskURL(url)) {
        if ([self respondsToSelector:@selector(view)]) {
            UIView *v = [self view];
            v.alpha = 0.001;
            v.hidden = YES;
        }
    }
}

static void portViewDidAppear(id self, SEL _cmd, BOOL animated) {
    originalViewDidAppear(self, _cmd, animated);
    [[AFStepSimulator shared] installAvailableHooks];
    NSURL *url = urlFromController(self);
    
    // 静默外链任务（如淘宝签到星链唤端中间页）：在真实端内容器全透明静默加载，并在完成鉴权归因后自动无感关闭
    NSTimeInterval lastTrigger = [AntForestManager sharedInstance].lastSilentTaskTransitTimestamp;
    BOOL isRecentSilent = (lastTrigger > 0 && [[NSDate date] timeIntervalSince1970] - lastTrigger < 10.0);
    if (isRecentSilent && isSilentTransitTaskURL(url)) {
        if ([self respondsToSelector:@selector(view)]) {
            UIView *v = [self view];
            v.alpha = 0.001;
            v.hidden = YES;
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if ([self respondsToSelector:@selector(navigationController)] && [self navigationController]) {
                [[self navigationController] popViewControllerAnimated:NO];
            } else if ([self respondsToSelector:@selector(dismissViewControllerAnimated:completion:)]) {
                [self dismissViewControllerAnimated:NO completion:nil];
            }
        });
        return;
    }

    AntForestManager *manager = [AntForestManager sharedInstance];
    
    // 第一优先级：能量雨快速判定并彻底返回，绝不执行任何森林首页、巡护、寻宝逻辑
    if (isEnergyRain(url, self)) {
        if (manager.enableAutoRain) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                installEnergyRainCollector(self);
            });
        }
        addLogButton(self, NO);
        return;
    }

    // 1v1能量挑战 / PK挑战赛子页面隔离保护：绝不绑定或污染森林首页/任务 Bridge，直接返回
    if (isPkOrChallengeURL(url)) {
        manager.lastPkInteractionTime = [[NSDate date] timeIntervalSince1970];
        addLogButton(self, NO);
        return;
    }

    BOOL earnEnergy = isEarnEnergyURL(url);
    BOOL forestHome = isForestHomeURL(url) && !earnEnergy;
    BOOL isSelfHome = isSelfForestHomeURL(url) && !earnEnergy;
    id pageBridge = isSelfHome ? forestBridgeFromController(self) : nil;
    if (pageBridge && manager.jsBridge != pageBridge) {
        manager.jsBridge = pageBridge;
        [manager recordStage:@"诊断 · 已绑定森林首页 H5 Bridge"];
    }
    if (isSelfHome) {
        currentForestHomeController = self;
        [manager recordStage:[NSString stringWithFormat:@"诊断 · 森林首页出现：桥接=%d", manager.jsBridge != nil]];
    }
    BOOL revealLeaf = isSelfHome && shouldRevealLeafOnNextForestAppearance;
    if (revealLeaf) shouldRevealLeafOnNextForestAppearance = NO;
    if (isSelfHome && (manager.enableWaterOnLaunch || manager.enableAutoCollect)) {
        startForestHomeWhenBridgeReady(self);
    } else if (forestHome && !isSelfHome) {
        // 在好友森林页面：严禁运行首页动物收集脉冲，自动扫描并关闭“河姆渡福猪”等动物引导弹窗
        NSArray<NSNumber *> *delays = @[@200, @600, @1200, @2000, @3200];
        for (NSNumber *d in delays) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)([d integerValue] * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
                dismissFriendAnimalPopup(self);
            });
        }
    }
    if (isPatrolURL(url, self) && manager.enableAutoPatrolNew) {
        manager.monopolyDrawerOpened = NO;
        id bridge = rewardBridgeFromController(self) ?: forestBridgeFromController(self);
        if (bridge && [bridge respondsToSelector:@selector(_doFlushMessageQueue:url:)]) {
            manager.monopolyBridge = bridge;
            manager.monopolyH5Url = url.absoluteString;
            [manager recordStage:@"新版保护地：进入保护地界面，已绑定 Bridge"];
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(300 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
            [manager queryMonopolyTaskListWithForce:YES];
            if (!manager.monopolyDrawerOpened) {
                [manager openMonopolyTaskPanelOnWebView];
            }
        });
        NSArray<NSNumber *> *delays = @[@800, @1500, @2500, @4000, @6000];
        for (NSNumber *d in delays) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)([d integerValue] * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
                NSURL *cur = urlFromController(self);
                if (isPatrolURL(cur, self)) {
                    id b = rewardBridgeFromController(self) ?: forestBridgeFromController(self);
                    if (b && [b respondsToSelector:@selector(_doFlushMessageQueue:url:)]) {
                        if (manager.monopolyBridge != b) {
                            manager.monopolyBridge = b;
                            manager.monopolyH5Url = cur.absoluteString ?: url.absoluteString;
                            [manager recordStage:@"新版保护地：轮询中成功就绪并绑定 Bridge"];
                        }
                    }
                    [manager queryMonopolyTaskListWithForce:YES];
                    if (!manager.monopolyDrawerOpened) {
                        [manager openMonopolyTaskPanelOnWebView];
                    }
                    installPatrolAutoPilot(self);
                }
            });
        }
    }
    if (earnEnergy && manager.enableAutoEarn) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            installEarnEnergyCollector(self);
        });
    }
    if (isLotteryURL(url) && manager.enableAutoRewardTasks) {
        id bridge = rewardBridgeFromController(self) ?: forestBridgeFromController(self);
        if (bridge && [bridge respondsToSelector:@selector(_doFlushMessageQueue:url:)]) {
            manager.lotteryBridge = bridge;
            manager.lotteryH5Url = url.absoluteString;
        }
        NSLog(@"[AntForestPort] 🎰 进入森林寻宝，已就绪 Bridge: %@", bridge);
        [manager recordStage:@"森林寻宝：进入寻宝界面，已就绪 Bridge，开始拉取寻宝任务与抽奖机会..."];
        NSArray<NSNumber *> *delays = @[@400, @1200, @2500];
        for (NSNumber *d in delays) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)([d integerValue] * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
                NSURL *cur = urlFromController(self);
                if (isLotteryURL(cur)) {
                    id b = rewardBridgeFromController(self) ?: forestBridgeFromController(self);
                    if (b && [b respondsToSelector:@selector(_doFlushMessageQueue:url:)]) {
                        manager.lotteryBridge = b;
                        manager.lotteryH5Url = cur.absoluteString;
                    }
                    [manager queryLotteryTaskListWithForce:YES];
                }
            });
        }
    }
    if (isRewardTaskURL(url) && manager.enableAutoRewardTasks) {
        id bridge = rewardBridgeFromController(self) ?: forestBridgeFromController(self);
        if (bridge && [bridge respondsToSelector:@selector(_doFlushMessageQueue:url:)]) {
            manager.rewardTaskBridge = bridge;
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(400 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
            [manager queryVitalityTaskListWithForce:YES];
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1200 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
            [manager queryVitalityTaskListWithForce:YES];
        });
    }
    if (isOceanURL(url)) {
        id bridge = rewardBridgeFromController(self) ?: forestBridgeFromController(self);
        if (bridge && [bridge respondsToSelector:@selector(_doFlushMessageQueue:url:)]) {
            manager.oceanBridge = bridge;
            manager.oceanH5Url = url.absoluteString;
        }
        if (manager.enableAutoOceanTasks) {
            // 海洋 Bridge 依赖 RPC 响应特征绑定，进页面瞬间常未就绪：多轮轮询重绑后再拉，避免单次错过。
            NSArray<NSNumber *> *oceanDelays = @[@600, @1500, @2500, @4000, @6000];
            for (NSNumber *delayNum in oceanDelays) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delayNum.integerValue * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
                    NSURL *cur = urlFromController(self);
                    if (!isOceanURL(cur)) return;
                    id b = rewardBridgeFromController(self) ?: forestBridgeFromController(self);
                    if (b && [b respondsToSelector:@selector(_doFlushMessageQueue:url:)]) {
                        manager.oceanBridge = b;
                        manager.oceanH5Url = cur.absoluteString ?: url.absoluteString;
                    }
                    if (manager.oceanBridge && manager.oceanBridge != manager.jsBridge) {
                        // 用 force:NO 让 query 内部 2 秒节流生效：多轮轮询里间隔 <2s 的轮次自动跳过，
                        // 避免一次进页面连发 5 次 listTask RPC；间隔够的轮次仍会拉取，兼顾 Bridge 时序补偿。
                        [manager queryOceanTaskListWithForce:NO];
                    }
                });
            }
        }
        if (manager.enableCleanOcean) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(800 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
                [manager cleanMyOceanThoroughly];
                [manager queryOceanFriendList];
                NSMutableOrderedSet *candidateFriends = [NSMutableOrderedSet orderedSet];
                if (manager.friendsRank.allKeys.count) [candidateFriends addObjectsFromArray:manager.friendsRank.allKeys];
                if (manager.friendsName.allKeys.count) [candidateFriends addObjectsFromArray:manager.friendsName.allKeys];
                if (candidateFriends.count) [manager scanOceanForFriends:candidateFriends.array];
            });
        }
    }
    if (isAIFishURL(url)) {
        id bridge = rewardBridgeFromController(self) ?: forestBridgeFromController(self);
        if (bridge && [bridge respondsToSelector:@selector(_doFlushMessageQueue:url:)]) {
            manager.aiFishBridge = bridge;
            manager.aiFishH5Url = url.absoluteString;
        }
        if (manager.enableAutoAIFish) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(600 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
                [manager queryAIFishTaskListWithForce:YES];
            });
        }
    }
    if (isFarmURL(url)) {
        id bridge = rewardBridgeFromController(self) ?: forestBridgeFromController(self);
        if (bridge && [bridge respondsToSelector:@selector(_doFlushMessageQueue:url:)]) {
            manager.farmBridge = bridge;
            manager.farmH5Url = url.absoluteString;
        }
        if (manager.enableAutoFarmTasks) {
            // v4.7.26: 芭芭农场 Bridge 就绪日志静默——页面每次 appear/URL flush 都会走到这里，
            //  此前无条件 recordStage 导致农场页反复操作时 100 秒刷 5 条；且这条只是框架就绪提示，
            //  无实际信息价值。农场运行状态由 ⟳[农场] 进度行独立呈现，此处不再写导出日志，
            //  仅保留控制台 NSLog 供调试。后续真正的任务/肥料动作照常记录。
            NSLog(@"[AntForestPort] 🌾 进入芭芭农场，已就绪 Bridge: %@", bridge);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(800 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
                [manager queryFarmTaskListWithForce:YES];
                [manager openFarmTaskPanelOnWebView];
                [manager claimAllVisibleFarmRewardsOnWebView];
            });
        }
    }
    if ([AntForestManager isManorURL:url] && manager.enableAutoManor) {
        id bridge = rewardBridgeFromController(self) ?: forestBridgeFromController(self);
        if (bridge && [bridge respondsToSelector:@selector(_doFlushMessageQueue:url:)]) {
            if (manager.manorBridge != bridge) {
                manager.manorBridge = bridge;
                manager.manorH5Url = url.absoluteString;
                [manager recordStage:@"蚂蚁庄园：进入庄园，已就绪 Bridge，开始自动体检与任务调度..."];
            }
        }
        // 庄园 Bridge 就绪存在时序差：多轮重绑 Bridge，但 checkAndRunManorAutomations 自带 15 秒硬节流，
        // 6 秒内的多轮全挤在节流窗口里会被吞。改为"每轮都重绑 Bridge，但只触发一次体检"：
        // 用 didTrigger 标志确保第一个就绪轮次启动体检，后续轮次仅重绑不重复触发，避免节流空转。
        NSArray<NSNumber *> *manorDelays = @[@500, @1500, @2500, @4000, @6000];
        __block BOOL didTriggerManorCheck = NO;
        for (NSNumber *delayNum in manorDelays) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delayNum.integerValue * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
                NSURL *cur = urlFromController(self);
                if (![AntForestManager isManorURL:cur]) return;
                id b = rewardBridgeFromController(self) ?: forestBridgeFromController(self);
                if (b && [b respondsToSelector:@selector(_doFlushMessageQueue:url:)]) {
                    manager.manorBridge = b;
                    manager.manorH5Url = cur.absoluteString ?: url.absoluteString;
                }
                if (manager.manorBridge && !didTriggerManorCheck) {
                    didTriggerManorCheck = YES;
                    [manager checkAndRunManorAutomations];
                }
            });
        }
    }
    addLogButton(self, revealLeaf);
}

static BOOL isNoiseProbeLog(NSString *log) {
    if (!log) return YES;
    if ([log containsString:@"deliverByPageId"] ||
        [log containsString:@"ANTFOREST_GAME_CENTER_FLOW"] ||
        [log containsString:@"offlineResources"] ||
        [log containsString:@"manifest.json"] ||
        [log containsString:@"runtime."] ||
        [log containsString:@"all_vendor."] ||
        [log containsString:@"galacean_downgrade"] ||
        [log containsString:@"signInWarmCopyConfig"] ||
        [log containsString:@"swiper.min"] ||
        [log containsString:@"dataPrefetch"] ||
        [log containsString:@"contactsDicArray"] ||
        [log containsString:@"recentApps"] ||
        [log containsString:@"systemMemoryLevel"] ||
        [log containsString:@"screenReaderEnabled"] ||
        [log containsString:@"SHOULDUSENEWTOUCHEVENT"] ||
        [log containsString:@"\"safeArea\""] ||
        [log containsString:@"queryFriendHomePage"] ||
        [log containsString:@"setAPDataStorage"] ||
        [log containsString:@"getAPDataStorage"] ||
        [log containsString:@"batchQuerySendTreeItems"] ||
        [log containsString:@"querySendTreeFriendList"]) {
        return YES;
    }
    return NO;
}

static inline BOOL isRelevantPluginURL(NSString *urlStr) {
    if (!urlStr.length) return NO;
    NSString *u = [urlStr lowercaseString];
    return [u containsString:@"forest"] || [u containsString:@"orchard"] || [u containsString:@"farm"] ||
           [u containsString:@"ocean"] || [u containsString:@"aifish"] || [u containsString:@"patrol"] ||
           [u containsString:@"monopoly"] || [u containsString:@"lottery"] || [u containsString:@"draw"] ||
           [u containsString:@"vitality"] || [u containsString:@"antisle"] || [u containsString:@"hsdwy"] ||
           [u containsString:@"manor"] || [u containsString:@"antfarm"] || [u containsString:@"66666674"] || [u containsString:@"2017090512380701"] ||
           [u containsString:@"180020010001247580"] ||
           [u containsString:@"180020010001263018"] || [u containsString:@"180020010001279274"] ||
           [u containsString:@"180020010001290531"] || [u containsString:@"180020010001293606"] ||
           [u containsString:@"2060090000398301"] ||
           [u containsString:@"2021003115672468"];
}

#ifndef ENABLE_PROBE_LOGS
#define ENABLE_PROBE_LOGS 0
#endif
#define AFProbeLog(...) do { if (ENABLE_PROBE_LOGS) NSLog(__VA_ARGS__); } while(0)

static const void *PortRPCOriginalIMPKey = &PortRPCOriginalIMPKey;
static id portCallRPC(id self, SEL _cmd, id rpcConfig, id completeBlock) {
    @try {
        NSString *str = nil;
        if ([rpcConfig isKindOfClass:NSString.class]) str = rpcConfig;
        else if ([NSJSONSerialization isValidJSONObject:rpcConfig]) {
            NSData *d = [NSJSONSerialization dataWithJSONObject:rpcConfig options:0 error:nil];
            if (d) str = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
        }
        if (!str) str = [rpcConfig description];
        
        NSString *opType = nil;
        id reqDataObj = nil;
        if ([rpcConfig isKindOfClass:NSDictionary.class]) {
            opType = rpcConfig[@"operationType"];
            reqDataObj = rpcConfig[@"requestData"];
        } else {
            @try {
                id val = [rpcConfig valueForKey:@"operationType"];
                if ([val isKindOfClass:NSString.class]) opType = val;
            } @catch (NSException *e) {}
            @try {
                reqDataObj = [rpcConfig valueForKey:@"requestData"];
            } @catch (NSException *e) {}
        }
        
        NSString *reqDataStr = nil;
        if ([NSJSONSerialization isValidJSONObject:reqDataObj]) {
            NSData *d = [NSJSONSerialization dataWithJSONObject:reqDataObj options:0 error:nil];
            if (d) reqDataStr = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
        } else if (reqDataObj) {
            reqDataStr = [reqDataObj description];
        }
        
        if (opType.length && reqDataStr.length && (!str.length || [str containsString:@"<"])) {
            str = [NSString stringWithFormat:@"{\"operationType\":\"%@\",\"requestData\":%@}", opType, reqDataStr];
        }
        
#if ENABLE_PROBE_LOGS
        if (str.length && !isNoiseProbeLog(str)) {
            AFProbeLog(@"\n🔍 [PatrolProbe-RPC-REQ]\n📦 %@", str);
            [[AntForestManager sharedInstance] recordProbeLog:[NSString stringWithFormat:@"[RPC-REQ] %@", str]];
            
            NSString *preview = (reqDataStr ?: str);
            if (preview.length > 500) preview = [preview substringToIndex:500];
            [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:@"🎯 探针·请求方法：%@\n入参：%@", opType ?: @"-", preview]];
        }
#endif
    } @catch (NSException *e) {}
    
    IMP original = NULL;
    for (Class cls = object_getClass(self); cls && !original; cls = class_getSuperclass(cls)) {
        original = [objc_getAssociatedObject(cls, PortRPCOriginalIMPKey) pointerValue];
    }
    if (original) {
        return ((id (*)(id, SEL, id, id))original)(self, _cmd, rpcConfig, completeBlock);
    }
    return nil;
}

static BOOL hookRPCProbeMethod(Class cls) {
#if !ENABLE_PROBE_LOGS
    return NO;
#else
    SEL selector = @selector(callRPC:completeBlock:);
    unsigned int methodCount = 0;
    Method *methods = class_copyMethodList(cls, &methodCount);
    Method target = NULL;
    for (unsigned int i = 0; i < methodCount; i++) {
        if (method_getName(methods[i]) == selector) { target = methods[i]; break; }
    }
    if (!target || method_getImplementation(target) == (IMP)portCallRPC) {
        if (methods) free(methods);
        return NO;
    }
    IMP original = method_getImplementation(target);
    objc_setAssociatedObject(cls, PortRPCOriginalIMPKey, [NSValue valueWithPointer:original], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    method_setImplementation(target, (IMP)portCallRPC);
    if (methods) free(methods);
    return YES;
#endif
}

static NSString *gLastRpcOperationType = nil;
static void (*originalDoFlushMessageQueue)(id, SEL, id, id);
static void portDoFlushMessageQueue(id self, SEL _cmd, id msg, id url) {
    @try {
        NSString *urlStr = [url isKindOfClass:NSString.class] ? url : ([url respondsToSelector:@selector(absoluteString)] ? [url absoluteString] : @"");
        NSString *msgStr = nil;
        if ([msg isKindOfClass:NSString.class]) {
            msgStr = msg;
        } else if ([NSJSONSerialization isValidJSONObject:msg]) {
            NSData *d = [NSJSONSerialization dataWithJSONObject:msg options:0 error:nil];
            if (d) msgStr = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
        }
        if (!msgStr) msgStr = [msg description];
        
        if (msgStr.length) {
            static NSRegularExpression *opRegex = nil;
            static dispatch_once_t onceToken;
            dispatch_once(&onceToken, ^{
                opRegex = [NSRegularExpression regularExpressionWithPattern:@"\"operationType\"\\s*:\\s*\"([^\"]+)\"" options:0 error:nil];
            });
            NSTextCheckingResult *match = [opRegex firstMatchInString:msgStr options:0 range:NSMakeRange(0, msgStr.length)];
            if (match && match.numberOfRanges > 1) {
                NSString *extractedOp = [msgStr substringWithRange:[match rangeAtIndex:1]];
                if (extractedOp.length) {
                    gLastRpcOperationType = [extractedOp copy];
                    [AntForestManager sharedInstance].lastRpcOperationType = [extractedOp copy];
                    if (isStrictPkOperationName(extractedOp)) {
                        [AntForestManager sharedInstance].lastPkInteractionTime = [[NSDate date] timeIntervalSince1970];
                    }
                }
            }
            
            // 神奇海洋：精准捕获正在清理的海域目标用户ID（好友海域 vs 个人海域）
            if ([msgStr containsString:@"cleanFriendOcean"] || [msgStr containsString:@"cleanedUserId"]) {
                static NSRegularExpression *userRegex = nil;
                static dispatch_once_t uToken;
                dispatch_once(&uToken, ^{
                    userRegex = [NSRegularExpression regularExpressionWithPattern:@"\"(?:cleanedUserId|userId)\"\\s*:\\s*\"([^\"]+)\"" options:0 error:nil];
                });
                NSTextCheckingResult *uMatch = [userRegex firstMatchInString:msgStr options:0 range:NSMakeRange(0, msgStr.length)];
                NSString *u = (uMatch && uMatch.numberOfRanges > 1) ? [msgStr substringWithRange:[uMatch rangeAtIndex:1]] : nil;
                if (!u.length || [u isEqualToString:[AntForestManager sharedInstance].myUserId]) {
                    static NSRegularExpression *urlUserRegex = nil;
                    static dispatch_once_t urlUToken;
                    dispatch_once(&urlUToken, ^{
                        urlUserRegex = [NSRegularExpression regularExpressionWithPattern:@"[?&]userId=([^&#]+)" options:0 error:nil];
                    });
                    NSTextCheckingResult *urlMatch = [urlUserRegex firstMatchInString:urlStr options:0 range:NSMakeRange(0, urlStr.length)];
                    if (urlMatch && urlMatch.numberOfRanges > 1) {
                        NSString *urlUid = [urlStr substringWithRange:[urlMatch rangeAtIndex:1]];
                        if (urlUid.length && ![urlUid isEqualToString:[AntForestManager sharedInstance].myUserId]) {
                            u = urlUid;
                        }
                    }
                }
                if (u.length) {
                    [AntForestManager sharedInstance].lastCleanedOceanUserId = u;
                }
            } else if ([msgStr containsString:@"cleanOcean"]) {
                NSString *u = nil;
                if ([urlStr containsString:@"userId="]) {
                    static NSRegularExpression *urlUserRegex = nil;
                    static dispatch_once_t urlUToken;
                    dispatch_once(&urlUToken, ^{
                        urlUserRegex = [NSRegularExpression regularExpressionWithPattern:@"[?&]userId=([^&#]+)" options:0 error:nil];
                    });
                    NSTextCheckingResult *urlMatch = [urlUserRegex firstMatchInString:urlStr options:0 range:NSMakeRange(0, urlStr.length)];
                    if (urlMatch && urlMatch.numberOfRanges > 1) {
                        NSString *urlUid = [urlStr substringWithRange:[urlMatch rangeAtIndex:1]];
                        if (urlUid.length && ![urlUid isEqualToString:[AntForestManager sharedInstance].myUserId]) {
                            u = urlUid;
                        }
                    }
                }
                if (u.length) {
                    [AntForestManager sharedInstance].lastCleanedOceanUserId = u;
                } else {
                    [AntForestManager sharedInstance].lastCleanedOceanUserId = [AntForestManager sharedInstance].myUserId;
                }
            }
        }
        
#if ENABLE_PROBE_LOGS
        if (msgStr.length && !isNoiseProbeLog(msgStr)) {
            AFProbeLog(@"\n🔍 [PatrolProbe-REQ]\n📍 URL: %@\n📦 Request: %@\n", urlStr, msgStr);
            [[AntForestManager sharedInstance] recordProbeLog:[NSString stringWithFormat:@"[REQ] URL: %@\nData: %@", urlStr, msgStr]];
            
            NSString *preview = msgStr.length > 500 ? [msgStr substringToIndex:500] : msgStr;
            [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:@"🎯 探针·JSBridge调用：\n%@", preview]];
        }
#endif
        // v4.7.30 RPC抓包探针：运行时开关（默认关），把完整发包原文记进可导出主日志。
        if ([AntForestManager sharedInstance].enableRPCProbe && msgStr.length) {
            NSString *probeBody = msgStr.length > 4000 ? [msgStr substringToIndex:4000] : msgStr;
            probeBody = [probeBody stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
            NSString *pageHint = urlStr.length > 160 ? [urlStr substringToIndex:160] : urlStr;
            [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:@"🎯[抓包] 页面:%@ ｜ 发包:%@", pageHint, probeBody]];
        }
    } @catch (NSException *e) {}
    
    if (originalDoFlushMessageQueue) {
        originalDoFlushMessageQueue(self, _cmd, msg, url);
    }
}

static id portTransformResponseData(id self, SEL _cmd, id value) {
    id controller = forestControllerForBridge(self);
    if (isEnergyRain(nil, controller)) {
        if (originalTransformResponseData) {
            return originalTransformResponseData(self, _cmd, value);
        }
        return value;
    }

#if ENABLE_PROBE_LOGS
    @try {
        NSString *resStr = nil;
        if ([NSJSONSerialization isValidJSONObject:value]) {
            NSData *d = [NSJSONSerialization dataWithJSONObject:value options:0 error:nil];
            if (d) resStr = [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
        }
        if (!resStr) resStr = [value description];
        
        if (resStr.length && !isNoiseProbeLog(resStr)) {
            [[AntForestManager sharedInstance] recordProbeLog:[NSString stringWithFormat:@"[RES] %@", resStr]];
            
            NSString *preview = resStr.length > 500 ? [resStr substringToIndex:500] : resStr;
            [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:@"🎯 探针·服务端RPC回包：\n%@", preview]];
        }
    } @catch (NSException *e) {}
#endif

    AntForestManager *manager = [AntForestManager sharedInstance];
    NSDictionary *dict = [value isKindOfClass:NSDictionary.class] ? value : nil;
    NSDictionary *resData = [dict[@"resData"] isKindOfClass:NSDictionary.class] ? dict[@"resData"] : nil;

    NSURL *ctrlUrl = [controller respondsToSelector:@selector(url)] ? [controller url] : nil;
    if (!ctrlUrl) {
        NSString *bridgeUrlStr = [manager effectiveUrlForBridge:self];
        if (bridgeUrlStr.length) ctrlUrl = [NSURL URLWithString:bridgeUrlStr];
    }

    // 0. 1v1能量挑战 (pvpHome.html) / PK排位赛独立子页面绝对隔离保护：
    // 该页面初始化时会并发请求 queryPvpHomeInfo 与 com.alipay.antiep.listTask(ANTFOREST_VITALITY_TASK)，
    // 若不隔离会导致插件将 pvpHome.html 的 Bridge 误绑为 rewardTaskBridge/jsBridge 并在其上狂发森林任务 RPC，导致卡在“稍等片刻...”！
    if (ctrlUrl && isPkOrChallengeURL(ctrlUrl)) {
        manager.lastPkInteractionTime = [[NSDate date] timeIntervalSince1970];
        if (manager.rewardTaskBridge == self) {
            manager.rewardTaskBridge = manager.jsBridge;
        }
        if (originalTransformResponseData) {
            return originalTransformResponseData(self, _cmd, value);
        }
        return value;
    }

    // 1. URL与Bridge上下文特征探测
    BOOL isForestByUrl = ctrlUrl && isForestHomeURL(ctrlUrl);
    BOOL isKnownForestBridge = (manager.jsBridge == self);
    BOOL isManorByUrl = ctrlUrl && [AntForestManager isManorURL:ctrlUrl];
    BOOL isFarmByUrl = ctrlUrl && isFarmURL(ctrlUrl);

    // 森林首页绝对优先保护：若是森林首页URL或已绑定的森林首页Bridge（且未发生向庄园/农场的明确跳转），100%锁定为森林，绝不被农场/庄园判定截胡！
    BOOL isForest = NO;
    if (isForestByUrl || (isKnownForestBridge && !isManorByUrl && !isFarmByUrl) || isForestResponse(value)) {
        if (!isManorByUrl && !isFarmByUrl) {
            isForest = YES;
        }
    }

    BOOL isManor = NO;
    BOOL isFarmResp = NO;

    if (isForest) {
        if (manager.manorBridge == self) manager.manorBridge = nil;
        if (manager.farmBridge == self) manager.farmBridge = nil;
        if (manager.oceanBridge == self) manager.oceanBridge = nil;
    } else {
        // 仅在明确不是森林的场景下，才判定庄园与农场
        BOOL isManorByData = [AntForestManager isManorResponse:value];
        isManor = isManorByUrl || isManorByData || (manager.manorBridge == self);

        BOOL isFarmByData = (resData[@"manureFactory"] || dict[@"manureFactory"] ||
                             resData[@"signTaskInfo"] || dict[@"signTaskInfo"] ||
                             resData[@"balloonCooper"] || dict[@"balloonCooper"] ||
                             resData[@"helpFarmChannelConfig"] || dict[@"helpFarmChannelConfig"] ||
                             resData[@"subplotsActivityList"] || dict[@"subplotsActivityList"] ||
                             resData[@"indexDeliveryList"] || dict[@"indexDeliveryList"] ||
                             ((isFarmByUrl || manager.farmBridge == self) && (resData[@"taskList"] || dict[@"taskList"] || resData[@"limitedTimeChallenge"] || dict[@"limitedTimeChallenge"])));
        isFarmResp = !isManor && (isFarmByUrl || isFarmByData || (manager.farmBridge == self));

        if (isFarmResp) {
            if (manager.manorBridge == self) manager.manorBridge = nil;
        } else if (isManor) {
            if (manager.farmBridge == self) manager.farmBridge = nil;
        }
    }

    if (isForest) {
        if (ctrlUrl && isSelfForestHomeURL(ctrlUrl)) {
            if (manager.jsBridge != self) {
                manager.jsBridge = self;
                [manager recordStage:@"诊断 · 已绑定森林首页 H5 Bridge"];
            }
        }
    }
    if ([self respondsToSelector:@selector(_doFlushMessageQueue:url:)]) {
        if (isFarmResp) {
            BOOL isFirstBind = (manager.farmBridge != self);
            if (isFirstBind) {
                manager.farmBridge = self;
                [manager recordStage:@"芭芭农场 · 已绑定农场 H5 Bridge"];
                if (manager.enableAutoFarmTasks) {
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1000 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
                        [manager queryFarmTaskList];
                        [manager openFarmTaskPanelOnWebView];
                        [manager claimAllVisibleFarmRewardsOnWebView];
                    });
                }
            }
            [manager handleFarmResponse:dict ?: resData];
        }
        if (isManor && manager.enableAutoManor) {
            // ManorProbe-RPC-REQ: 庄园自动化由 handleManorResponse 与静默 RPC 驱动
            BOOL isFirstBind = (manager.manorBridge != self);
            if (isFirstBind) {
                manager.manorBridge = self;
                [manager recordStage:@"蚂蚁庄园 · 已绑定庄园 H5 Bridge"];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(500 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
                    [manager checkAndRunManorAutomations];
                });
            }
            [manager handleManorResponse:dict ?: resData];
        }
        BOOL isOceanResp = !isForest && self != manager.jsBridge && (isOceanURL(ctrlUrl) || (ctrlUrl && [ctrlUrl.absoluteString containsString:@"2021003115672468"]));
        if (isOceanResp && (resData[@"antOceanTaskVOList"] || [dict[@"antOceanTaskVOList"] isKindOfClass:NSArray.class] || [gLastRpcOperationType containsString:@"antocean"])) {
            if (manager.oceanBridge != self) {
                manager.oceanBridge = self;
                [manager recordStage:@"神奇海洋 · 已绑定海洋 H5 Bridge"];
            }
        }
        BOOL isMonopolyRpcResp = (gLastRpcOperationType.length && ([gLastRpcOperationType containsString:@"monopoly"] || [gLastRpcOperationType containsString:@"antisle"] || [gLastRpcOperationType containsString:@"hsdwy"]));
        BOOL hasMonopolyData = resData[@"usingCreatureInfo"] || dict[@"usingCreatureInfo"] || resData[@"creatureCode"] || dict[@"creatureCode"] || resData[@"monopoly"] || dict[@"monopoly"] || resData[@"totalDiceCount"] || dict[@"totalDiceCount"] || resData[@"diceCount"] || dict[@"diceCount"];
        if ((isMonopolyRpcResp || hasMonopolyData) && manager.enableAutoPatrolNew && self != manager.jsBridge) {
            BOOL isFirstBind = (manager.monopolyBridge != self);
            if (isFirstBind) {
                manager.monopolyBridge = self;
                [manager recordStage:@"新版保护地 · 已绑定大富翁 H5 Bridge (RPC响应)"];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(300 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
                    [manager queryMonopolyTaskListWithForce:YES];
                    if (!manager.monopolyDrawerOpened) {
                        [manager openMonopolyTaskPanelOnWebView];
                    }
                });
            }
        }
        NSArray *taskInfoList = [resData[@"taskInfoList"] isKindOfClass:NSArray.class] ? resData[@"taskInfoList"] : ([dict[@"taskInfoList"] isKindOfClass:NSArray.class] ? dict[@"taskInfoList"] : nil);
        if (resData[@"forestTasksNew"] || taskInfoList || resData[@"drawAsset"] || resData[@"drawEntranceVO"] || resData[@"drawActivity"] || resData[@"drawPrize"] || resData[@"drawPrizes"]) {
            BOOL isMonopoly = (manager.monopolyBridge == self);
            BOOL isAIFish = (manager.aiFishBridge == self && self != manager.jsBridge);
            BOOL isOcean = (manager.oceanBridge == self);
            BOOL isFarm = (manager.farmBridge == self);
            BOOL isLottery = (manager.lotteryBridge == self);
            for (id t in taskInfoList) {
                if ([t isKindOfClass:NSDictionary.class]) {
                    NSString *sc = t[@"taskBaseInfo"][@"sceneCode"];
                    if ([sc containsString:@"MONOPOLY"] || [sc containsString:@"HSDWY"]) {
                        isMonopoly = YES;
                    } else if ([sc containsString:@"AIFISH"]) {
                        if (!isForest && self != manager.jsBridge) {
                            isAIFish = YES;
                        }
                    } else if ([sc containsString:@"OCEAN"]) {
                        isOcean = YES;
                    } else if ([sc containsString:@"FARM"] || [sc containsString:@"ORCHARD"] || [sc isEqualToString:@"10021"] || [sc isEqualToString:@"3646"] || [sc hasPrefix:@"BABA_"]) {
                        if (!isManor) {
                            isFarm = YES;
                        }
                    } else if ([sc containsString:@"DRAW"] || [sc containsString:@"LOTTERY"]) {
                        isLottery = YES;
                    }
                }
            }
            if (resData[@"drawAsset"] || resData[@"drawEntranceVO"] || resData[@"drawActivity"] || resData[@"drawPrize"] || resData[@"drawPrizes"]) {
                isLottery = YES;
            }
            if (isMonopoly) {
                BOOL isFirstBind = (manager.monopolyBridge != self);
                manager.monopolyBridge = self;
                if (isFirstBind) {
                    [manager recordStage:@"新版保护地 · 已绑定大富翁 H5 Bridge (任务列表)"];
                }
                manager.monopolyDrawerOpened = YES;
            }
            if (isAIFish && !isForest && self != manager.jsBridge) {
                manager.aiFishBridge = self;
            }
            if (isOcean && !isForest && self != manager.jsBridge) {
                manager.oceanBridge = self;
            }
            if (isFarm && !isManor && !isForest) {
                manager.farmBridge = self;
            }
            if (isLottery) {
                manager.lotteryBridge = self;
            }
            if (!isMonopoly && !isAIFish && !isOcean && !isFarm && !isLottery && !isManor) {
                if (!ctrlUrl || isSelfForestHomeURL(ctrlUrl) || isRewardTaskURL(ctrlUrl)) {
                    if (manager.rewardTaskBridge != self) {
                        manager.rewardTaskBridge = self;
                    }
                }
            }
        }
    }
    if (!isManor) {
        [manager matchFriendIdAndBubbles:value];
    }
    if (manager.enableAutoCollect && manager.enableSelfCollect && isMyHomeResponse(value, manager)) {
        manager.lastPkInteractionTime = 0;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(700 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{ tryAutoCollectWaterGift(); });
    }
    
    // 隔离插件后台静默发起的非用户点击请求（精准匹配 af_silent_ 唯一前缀）：
    // 1. 绝不拦截用户手动点击的榜单（用户的 callbackId 是前端生成的，无 af_silent_ 前缀，100% 透传完整 totalDatas）；
    // 2. 插件后台发起的静默请求（如 queryFriendsBubbles、takeLook、queryTotalRank 等）若透传给前端，会导致 H5 收到 nextAction="Friend" 误判为已离开首页，从而卸载/死锁首页排行榜；
    // 对 af_silent_ 前缀的后台回包，返回纯净的空成功回包，切断对 H5 视图路由的跨页面污染。
    NSString *respId = dict[@"responseId"] ?: dict[@"callbackId"];
    // v4.0.0: 扩展模块回包自检——识别 afext_<mid>_ 前缀的 callbackId，判定有效性
    @try {
        if (respId.length && [respId hasPrefix:@"afext_"]) {
            NSString *rest = [respId substringFromIndex:6];
            NSRange dot = [rest rangeOfString:@"_"];
            NSString *mid = dot.location != NSNotFound ? [rest substringToIndex:dot.location] : rest;
            NSString *op = [AntForestExtModules operationTypeForModule:mid];
            if (op.length) {
                BOOL ok = NO;
                id resData = dict[@"resData"];
                NSDictionary *rd = [resData isKindOfClass:NSDictionary.class] ? resData : dict;
                ok = [rd[@"success"] boolValue] ||
                     [[rd[@"resultCode"] description] isEqualToString:@"SUCCESS"] ||
                     [[dict[@"resultCode"] description] isEqualToString:@"SUCCESS"] ||
                     [dict[@"resultStatus"] integerValue] == 1000;
                [[AntForestExtModules sharedInstance] observeOperationType:op success:ok];
            }
        }
    } @catch (NSException *e) {}
    if (respId.length && [respId containsString:@"af_silent_"]) {
        NSMutableDictionary *safeResp = [NSMutableDictionary dictionary];
        safeResp[@"resultStatus"] = @1000;
        safeResp[@"resultCode"] = @"SUCCESS";
        safeResp[@"success"] = @YES;
        safeResp[@"resData"] = @{@"success": @YES, @"resultCode": @"SUCCESS"};
        safeResp[@"responseId"] = respId;
        if (originalTransformResponseData) {
            return originalTransformResponseData(self, _cmd, safeResp);
        }
        return safeResp;
    }
    
    if (originalTransformResponseData) {
        return originalTransformResponseData(self, _cmd, value);
    }
    return value;
}

static void portUpdateBridgeReadyStatus(id self, SEL _cmd, id value) {
    if (originalUpdateBridgeReadyStatus) {
        originalUpdateBridgeReadyStatus(self, _cmd, value);
    }
    id controller = forestControllerForBridge(self);
    if (isEnergyRain(nil, controller)) {
        return;
    }
    static BOOL isUpdatingBridge = NO;
    if (isUpdatingBridge) return;
    isUpdatingBridge = YES;
    @try {
        if ([self respondsToSelector:@selector(isBridgeReady)] && !((BOOL (*)(id, SEL))objc_msgSend)(self, @selector(isBridgeReady))) {
            isUpdatingBridge = NO;
            return;
        }
        id controller = forestControllerForBridge(self);
        NSURL *url = [controller respondsToSelector:@selector(url)] ? [controller url] : nil;
        if (isForestHomeURL(url) && !isEarnEnergyURL(url)) {
            objc_setAssociatedObject(controller, ForestHomeBridgeKey, self, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            dispatch_async(dispatch_get_main_queue(), ^{
                finishForestHomeStart(controller, self);
            });
        }
    } @catch (NSException *e) {
    } @finally {
        isUpdatingBridge = NO;
    }
}

static BOOL hookMethod(Class cls, SEL selector, IMP replacement, IMP *original) {
    if (!cls || !selector || !replacement) return NO;
    Method method = class_getInstanceMethod(cls, selector);
    if (!method) return NO;
    IMP existing = method_getImplementation(method);
    if (existing == replacement) return NO; // Already hooked!
    IMP prev = method_setImplementation(method, replacement);
    if (original && !*original) {
        *original = prev;
    }
    return YES;
}

static void (*originalDTViewDidAppear)(UIViewController *self, SEL _cmd, BOOL animated);
static void portDTViewDidAppear(UIViewController *self, SEL _cmd, BOOL animated) {
    if (originalDTViewDidAppear) originalDTViewDidAppear(self, _cmd, animated);
    NSString *clsName = NSStringFromClass(self.class);
    if ([clsName containsString:@"Launcher"] || [clsName isEqualToString:@"DTViewController"]) {
        addLogButton(self, NO);
    }
}

__attribute__((constructor))
static void installHooks(void) {
    @autoreleasepool {
        BOOL shouldInstall = NO;
        @synchronized (NSProcessInfo.class) {
            shouldInstall = class_addMethod(NSProcessInfo.class, sel_registerName("antforestPortHooksInstalled"), (IMP)portInstallMarker, "v@:");
        }
        if (!shouldInstall) return;
        initializeManager();
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *notification) {
            shouldRevealLeafOnNextForestAppearance = YES;
            [[AFStepSimulator shared] installAvailableHooks];
        }];
        [[AFStepSimulator shared] installAvailableHooks];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [[AFStepSimulator shared] installAvailableHooks]; });
        Class webController = NSClassFromString(@"H5WebViewController");
        if (webController) {
            class_addMethod(webController, @selector(antforestHandlePan:), (IMP)handleButtonPan, "v@:@");
            hookMethod(webController, @selector(viewDidLoad), (IMP)portViewDidLoad, (IMP *)&originalViewDidLoad);
            hookMethod(webController, @selector(viewDidAppear:), (IMP)portViewDidAppear, (IMP *)&originalViewDidAppear);
        }
        
        Class dtController = NSClassFromString(@"DTViewController");
        if (dtController) {
            class_addMethod(dtController, @selector(antforestHandlePan:), (IMP)handleButtonPan, "v@:@");
            hookMethod(dtController, @selector(viewDidAppear:), (IMP)portDTViewDidAppear, (IMP *)&originalDTViewDidAppear);
        }
        
        Class psdClass = NSClassFromString(@"PSDJsBridge");
        Class rvkClass = NSClassFromString(@"RVKJsBridge");
        Class targetBridgeClass = psdClass ?: rvkClass;
        if (targetBridgeClass) {
            hookMethod(targetBridgeClass, @selector(transformResponseData:), (IMP)portTransformResponseData, (IMP *)&originalTransformResponseData);
            hookMethod(targetBridgeClass, @selector(updateBridgeReadyStatus:), (IMP)portUpdateBridgeReadyStatus, (IMP *)&originalUpdateBridgeReadyStatus);
            hookMethod(targetBridgeClass, @selector(_doFlushMessageQueue:url:), (IMP)portDoFlushMessageQueue, (IMP *)&originalDoFlushMessageQueue);
        }
        
        int classCount = objc_getClassList(NULL, 0);
        if (classCount > 0) {
            Class *classes = (Class *)malloc(sizeof(Class) * classCount);
            if (classes) {
                classCount = objc_getClassList(classes, classCount);
                for (int i = 0; i < classCount; i++) {
                    hookRPCProbeMethod(classes[i]);
                }
                free(classes);
            }
        }
        NSLog(@"[AntForestPort] Bridge and controllers hooked safely.");
    }
}
