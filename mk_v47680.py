# -*- coding: utf-8 -*-
"""
v4.7.68 payload 生成脚本
功能①好友黑名单：收取(queryFriendsBubbles)+浇水(waterStartNextFriend)拦截，UI 关键词管理
功能②版本检查：NSURLSession 读取 dist 分支 DOWNLOAD.txt 比对最新版本，UI 入口弹窗
基于 af_payload_v47670.b64 追加规则。
"""
import base64, gzip, json

SRC = 'af_payload_v47670.b64'
DST = 'af_payload_v47680.b64'

objs = json.loads(gzip.decompress(base64.b64decode(open(SRC, encoding='utf-8').read().strip())).decode('utf-8'))
print('baseline rules:', len(objs))

MANAGER = 'antforest/AntForestManager.m'
HEADER = 'antforest/AntForestManager.h'
ENTRY = 'PortEntry.m'

rules = []

def add(f, name, old, new):
    rules.append([f, name, old, new])

# ============ 功能① 好友黑名单 ============

# R1: 在 friendDisplayNameForUser: 方法后插入黑名单核心方法（.m 内部方法）
add(MANAGER, 'v4768-blacklist-core-methods',
'''    if (!name.length) name = [AntForestManager extractNameFromDictionary:contact];
    return name.length ? name : @"好友";
}

static NSString *waterTodayKey(void) {''',
'''    if (!name.length) name = [AntForestManager extractNameFromDictionary:contact];
    return name.length ? name : @"好友";
}

// v4.7.68: 好友黑名单——按昵称关键词匹配（大小写不敏感）。关键词存 NSUserDefaults。
// 命中黑名单的好友：不偷取其能量、不为其浇水（避免打扰熟人/家人）。
static NSString * const AF_FRIEND_BLACKLIST_KEY = @"afFriendBlacklistKeywords";
- (NSArray<NSString *> *)afFriendBlacklistKeywords {
    NSArray *raw = [[NSUserDefaults standardUserDefaults] arrayForKey:AF_FRIEND_BLACKLIST_KEY];
    return [raw isKindOfClass:NSArray.class] ? raw : @[];
}
- (void)afSetFriendBlacklistKeywords:(NSArray<NSString *> *)keywords {
    NSArray *safe = [keywords isKindOfClass:NSArray.class] ? keywords : @[];
    [[NSUserDefaults standardUserDefaults] setObject:safe forKey:AF_FRIEND_BLACKLIST_KEY];
}
- (BOOL)afIsFriendBlacklisted:(NSString *)uid {
    if (!uid.length) return NO;
    NSArray *keywords = [self afFriendBlacklistKeywords];
    if (!keywords.count) return NO;
    if ([uid isEqualToString:self.myUserId]) return NO; // 自己永不列入黑名单
    NSString *name = [self friendDisplayNameForUser:uid];
    NSString *nameLower = name.lowercaseString;
    for (NSString *kw in keywords) {
        if (![kw isKindOfClass:NSString.class] || !kw.length) continue;
        if ([nameLower containsString:kw.lowercaseString]) return YES;
    }
    return NO;
}

static NSString *waterTodayKey(void) {''')

# R2: .h 声明黑名单方法（供 PortEntry.m 调用）
add(HEADER, 'v4768-blacklist-header-decl',
'''+ (NSString *)extractNameFromDictionary:(NSDictionary *)dict;
+ (NSString *)extractUserIdFromDictionary:(NSDictionary *)dict;
''',
'''+ (NSString *)extractNameFromDictionary:(NSDictionary *)dict;
+ (NSString *)extractUserIdFromDictionary:(NSDictionary *)dict;
// v4.7.68: 好友黑名单（按昵称关键词，命中则不收取/不浇水）
- (NSArray<NSString *> *)afFriendBlacklistKeywords;
- (void)afSetFriendBlacklistKeywords:(NSArray<NSString *> *)keywords;
- (BOOL)afIsFriendBlacklisted:(NSString *)uid;
''')

# R3: 收取拦截——queryFriendsBubbles: 保护罩块之后、加锁之前
add(MANAGER, 'v4768-blacklist-collect-guard',
'''        } else if (shieldExp > 0) {
            NSMutableDictionary *cleanShield = [persistShield mutableCopy] ?: [NSMutableDictionary dictionary];
            [cleanShield removeObjectForKey:friendId];
            [[NSUserDefaults standardUserDefaults] setObject:cleanShield forKey:AF_PK_SHIELD_KEY];
        }
    }
    [[AntForestManager sharedLock] lock];''',
'''        } else if (shieldExp > 0) {
            NSMutableDictionary *cleanShield = [persistShield mutableCopy] ?: [NSMutableDictionary dictionary];
            [cleanShield removeObjectForKey:friendId];
            [[NSUserDefaults standardUserDefaults] setObject:cleanShield forKey:AF_PK_SHIELD_KEY];
        }
    }
    // v4.7.68: 好友黑名单——命中则不发包、不收取该好友能量
    if ([self afIsFriendBlacklisted:friendId]) {
        [self recordStage:[NSString stringWithFormat:@"好友“%@”在黑名单中，跳过收取", [self friendDisplayNameForUser:friendId]]];
        return;
    }
    [[AntForestManager sharedLock] lock];''')

# R4: 浇水拦截——waterStartNextFriend: 无效好友检查之后
add(MANAGER, 'v4768-blacklist-water-guard',
'''    waterCurrentUserId = waterQueue[waterQueueIndex];
    if (!waterCurrentUserId.length || [waterCurrentUserId isEqualToString:self.myUserId]) { [self waterFinishCurrentFriendWithStatus:@"无效好友，已跳过"]; return; }
    NSInteger done = [waterDailyCounts()[waterCurrentUserId] integerValue];''',
'''    waterCurrentUserId = waterQueue[waterQueueIndex];
    if (!waterCurrentUserId.length || [waterCurrentUserId isEqualToString:self.myUserId]) { [self waterFinishCurrentFriendWithStatus:@"无效好友，已跳过"]; return; }
    // v4.7.68: 好友黑名单——命中则跳过浇水
    if ([self afIsFriendBlacklisted:waterCurrentUserId]) { [self waterFinishCurrentFriendWithStatus:@"黑名单好友，已跳过浇水"]; return; }
    NSInteger done = [waterDailyCounts()[waterCurrentUserId] integerValue];''')

# ============ 功能② 版本检查 ============

# R5: 版本检查方法（.m，插在黑名单核心方法后 waterTodayKey 之前——但R1已占用该锚点，改插到 collectBubbles 之后）
add(MANAGER, 'v4768-version-check-method',
'''-(void)collectBubbles:(NSString*)uid bubblesId:(NSString*)bids {
    // v3.2.51-fix: 浇水期间禁止发包收取能量球（覆盖所有旁路/在途回调）。
    if (waterRunning) return;''',
'''// v4.7.68: 检查 GitHub dist 分支最新版本（读取 DOWNLOAD.txt 第一行 "AntForestPort vX.Y.Z - ..."）
- (void)afCheckLatestVersionWithCompletion:(void (^)(NSString * _Nullable latest, NSError * _Nullable error))completion {
    NSString *urlStr = @"https://api.github.com/repos/omega1101/antforest/contents/DOWNLOAD.txt?ref=dist";
    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url || !completion) return;
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:12.0];
    [req setValue:@"application/vnd.github+json" forHTTPHeaderField:@"Accept"];
    [req setValue:@"AntForestPort-VersionCheck" forHTTPHeaderField:@"User-Agent"];
    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (error || !data) { dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, error ?: [NSError errorWithDomain:@"AFVersion" code:-1 userInfo:nil]); }); return; }
        NSError *jsonErr = nil;
        id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:&jsonErr];
        NSString *latest = nil;
        if ([obj isKindOfClass:NSDictionary.class]) {
            NSString *b64 = obj[@"content"];
            if ([b64 isKindOfClass:NSString.class]) {
                NSData *decoded = [[NSData alloc] initWithBase64EncodedString:[[b64 componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] componentsJoinedByString:@""] options:0];
                if (decoded) {
                    NSString *text = [[NSString alloc] initWithData:decoded encoding:NSUTF8StringEncoding];
                    NSArray *afLines = [text componentsSeparatedByString:@"\\n"];
                    NSString *firstLine = afLines.firstObject ?: @"";
                    NSRange range = [firstLine rangeOfString:@"v" options:0];
                    if (range.location != NSNotFound) {
                        NSString *tail = [firstLine substringFromIndex:range.location + 1];
                        NSArray *parts = [tail componentsSeparatedByString:@" "];
                        if (parts.count && [parts[0] length]) latest = [@"v" stringByAppendingString:parts[0]];
                    }
                }
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (latest.length) completion(latest, nil);
            else completion(nil, jsonErr ?: [NSError errorWithDomain:@"AFVersion" code:-2 userInfo:nil]);
        });
    }];
    [task resume];
}

// v4.7.68: 版本字符串比较（v4.7.68 > v4.7.67），返回 NSOrderedAscending 表示本地落后
- (NSComparisonResult)afCompareVersion:(NSString *)lhs with:(NSString *)rhs {
    NSArray *(^nums)(NSString *) = ^(NSString *v) {
        NSString *s = [v hasPrefix:@"v"] ? [v substringFromIndex:1] : v;
        return [s componentsSeparatedByString:@"."];
    };
    NSArray *a = nums(lhs) ?: @[];
    NSArray *b = nums(rhs) ?: @[];
    NSUInteger n = MAX(a.count, b.count);
    for (NSUInteger i = 0; i < n; i++) {
        NSInteger av = i < a.count ? [a[i] integerValue] : 0;
        NSInteger bv = i < b.count ? [b[i] integerValue] : 0;
        if (av < bv) return NSOrderedAscending;
        if (av > bv) return NSOrderedDescending;
    }
    return NSOrderedSame;
}

-(void)collectBubbles:(NSString*)uid bubblesId:(NSString*)bids {
    // v3.2.51-fix: 浇水期间禁止发包收取能量球（覆盖所有旁路/在途回调）。
    if (waterRunning) return;''')

# R6: .h 声明版本检查方法
add(HEADER, 'v4768-version-header-decl',
'''// v4.7.68: 好友黑名单（按昵称关键词，命中则不收取/不浇水）
- (NSArray<NSString *> *)afFriendBlacklistKeywords;
- (void)afSetFriendBlacklistKeywords:(NSArray<NSString *> *)keywords;
- (BOOL)afIsFriendBlacklisted:(NSString *)uid;
''',
'''// v4.7.68: 好友黑名单（按昵称关键词，命中则不收取/不浇水）
- (NSArray<NSString *> *)afFriendBlacklistKeywords;
- (void)afSetFriendBlacklistKeywords:(NSArray<NSString *> *)keywords;
- (BOOL)afIsFriendBlacklisted:(NSString *)uid;
// v4.7.68: 版本检查与比较
- (void)afCheckLatestVersionWithCompletion:(void (^)(NSString * _Nullable latest, NSError * _Nullable error))completion;
- (NSComparisonResult)afCompareVersion:(NSString *)lhs with:(NSString *)rhs;
''')

# ============ 功能① 黑名单 UI 入口 ============

# R7: 设置面板"好友互动"分组加"好友黑名单"按钮：复用 water 按钮，插在 pkRank 前
add(ENTRY, 'v4768-blacklist-ui-button',
'''    UIButton *water = [self settingsButtonWithTitle:@"好友浇水设置" detail:@"选择好友、克数与定时任务" icon:@"drop.fill" action:@selector(showWater)];
    UIButton *pkRank = [self settingsButtonWithTitle:@"PK榜能量收取"''',
'''    UIButton *water = [self settingsButtonWithTitle:@"好友浇水设置" detail:@"选择好友、克数与定时任务" icon:@"drop.fill" action:@selector(showWater)];
    UIButton *blacklist = [self settingsButtonWithTitle:@"好友黑名单" detail:@"按昵称关键词屏蔽，命中者不收取能量、不浇水" icon:@"hand.raised.fill" action:@selector(showFriendBlacklist)];
    UIButton *pkRank = [self settingsButtonWithTitle:@"PK榜能量收取"''')

# R8: 把 blacklist 按钮加入 contentView 与约束（water 之后、pkRank 之前）
add(ENTRY, 'v4768-blacklist-ui-layout',
'''    [contentView addSubview:autoCollect]; [contentView addSubview:selfCollect]; [contentView addSubview:autoRain]; [contentView addSubview:loop]; [contentView addSubview:intervalRow]; [contentView addSubview:schedule]; [contentView addSubview:step]; [contentView addSubview:water]; [contentView addSubview:revive]; [contentView addSubview:earn]; [contentView addSubview:ocean]; [contentView addSubview:oceanTasks]; [contentView addSubview:reward]; [contentView addSubview:aiFish]; [contentView addSubview:farmTasks]; [contentView addSubview:manorTasks]; [contentView addSubview:patrolNew]; [contentView addSubview:pkRank]; [contentView addSubview:extEntry]; [contentView addSubview:rpcProbe];''',
'''    [contentView addSubview:autoCollect]; [contentView addSubview:selfCollect]; [contentView addSubview:autoRain]; [contentView addSubview:loop]; [contentView addSubview:intervalRow]; [contentView addSubview:schedule]; [contentView addSubview:step]; [contentView addSubview:water]; [contentView addSubview:blacklist]; [contentView addSubview:revive]; [contentView addSubview:earn]; [contentView addSubview:ocean]; [contentView addSubview:oceanTasks]; [contentView addSubview:reward]; [contentView addSubview:aiFish]; [contentView addSubview:farmTasks]; [contentView addSubview:manorTasks]; [contentView addSubview:patrolNew]; [contentView addSubview:pkRank]; [contentView addSubview:extEntry]; [contentView addSubview:rpcProbe];''')

# R9: 约束——water 到 pkRank 之间插入 blacklist，pkRank 改为跟随 blacklist
add(ENTRY, 'v4768-blacklist-ui-constraints',
'''        [water.topAnchor constraintEqualToAnchor:afSec2.bottomAnchor constant:8], [water.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [water.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [water.heightAnchor constraintEqualToConstant:70],
        [pkRank.topAnchor constraintEqualToAnchor:water.bottomAnchor constant:12], [pkRank.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [pkRank.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [pkRank.heightAnchor constraintEqualToConstant:70],''',
'''        [water.topAnchor constraintEqualToAnchor:afSec2.bottomAnchor constant:8], [water.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [water.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [water.heightAnchor constraintEqualToConstant:70],
        [blacklist.topAnchor constraintEqualToAnchor:water.bottomAnchor constant:12], [blacklist.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [blacklist.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [blacklist.heightAnchor constraintEqualToConstant:70],
        [pkRank.topAnchor constraintEqualToAnchor:blacklist.bottomAnchor constant:12], [pkRank.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [pkRank.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [pkRank.heightAnchor constraintEqualToConstant:70],''')

# ============ 功能② 版本检查 UI 入口 ============

# R10: "工具与调试"分组加"检查新版本"按钮：插在 rpcProbe 前
add(ENTRY, 'v4768-version-ui-button',
'''    UIButton *rpcProbe = [self settingsButtonWithTitle:@"RPC抓包探针（默认关）"''',
'''    UIButton *versionCheck = [self settingsButtonWithTitle:@"检查新版本" detail:@"从 GitHub 检查是否有更新版本" icon:@"arrow.up.circle" action:@selector(checkVersionUpdate)];
    UIButton *rpcProbe = [self settingsButtonWithTitle:@"RPC抓包探针（默认关）"''')

# R11: 把 versionCheck 加入 contentView（rpcProbe 之前）
add(ENTRY, 'v4768-version-ui-layout',
''' [contentView addSubview:extEntry]; [contentView addSubview:rpcProbe];''',
''' [contentView addSubview:extEntry]; [contentView addSubview:versionCheck]; [contentView addSubview:rpcProbe];''')

# R12: 约束——扩展模块到 rpcProbe 之间插入 versionCheck，rpcProbe 跟随 versionCheck
add(ENTRY, 'v4768-version-ui-constraints',
'''        [extEntry.topAnchor constraintEqualToAnchor:step.bottomAnchor constant:12], [extEntry.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [extEntry.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [extEntry.heightAnchor constraintEqualToConstant:70],
        [rpcProbe.topAnchor constraintEqualToAnchor:extEntry.bottomAnchor constant:12], [rpcProbe.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [rpcProbe.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [rpcProbe.heightAnchor constraintEqualToConstant:70],''',
'''        [extEntry.topAnchor constraintEqualToAnchor:step.bottomAnchor constant:12], [extEntry.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [extEntry.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [extEntry.heightAnchor constraintEqualToConstant:70],
        [versionCheck.topAnchor constraintEqualToAnchor:extEntry.bottomAnchor constant:12], [versionCheck.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [versionCheck.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [versionCheck.heightAnchor constraintEqualToConstant:70],
        [rpcProbe.topAnchor constraintEqualToAnchor:versionCheck.bottomAnchor constant:12], [rpcProbe.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [rpcProbe.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [rpcProbe.heightAnchor constraintEqualToConstant:70],''')

# R13: action 方法——插在 showExtModules 之后
add(ENTRY, 'v4768-actions',
'''- (void)showExtModules { AntForestExtModulesPanel *panel = [[AntForestExtModulesPanel alloc] init]; [self.navigationController pushViewController:panel animated:YES]; }
''',
'''- (void)showExtModules { AntForestExtModulesPanel *panel = [[AntForestExtModulesPanel alloc] init]; [self.navigationController pushViewController:panel animated:YES]; }

// v4.7.68: 好友黑名单管理（按昵称关键词）
- (void)showFriendBlacklist {
    AntForestManager *m = AntForestManager.sharedInstance;
    NSArray *keywords = [m afFriendBlacklistKeywords];
    NSString *desc = keywords.count ? [keywords componentsJoinedByString:@"、"] : @"（空）";
    UIAlertController *menu = [UIAlertController alertControllerWithTitle:@"好友黑名单" message:[NSString stringWithFormat:@"当前屏蔽关键词：%@\\n\\n命中关键词的好友将不被收取能量、不被浇水。", desc] preferredStyle:UIAlertControllerStyleAlert];
    [menu addAction:[UIAlertAction actionWithTitle:@"添加关键词" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        UIAlertController *input = [UIAlertController alertControllerWithTitle:@"添加黑名单关键词" message:@"输入好友昵称片段（大小写不敏感），命中即屏蔽。多个好友可多次添加。" preferredStyle:UIAlertControllerStyleAlert];
        [input addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"例如：张三"; }];
        [input addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [input addAction:[UIAlertAction actionWithTitle:@"添加" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a2) {
            NSString *rawKw = input.textFields.firstObject.text;
            NSString *kw = [rawKw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (kw.length) {
                NSMutableArray *next = [[m afFriendBlacklistKeywords] mutableCopy] ?: NSMutableArray.array;
                if (![next containsObject:kw]) [next addObject:kw];
                [m afSetFriendBlacklistKeywords:next];
                [m recordStage:[NSString stringWithFormat:@"好友黑名单 · 已添加关键词「%@」，当前 %lu 项", kw, (unsigned long)next.count]];
            }
        }]];
        [self presentViewController:input animated:YES completion:nil];
    }]];
    if (keywords.count) {
        [menu addAction:[UIAlertAction actionWithTitle:@"清空全部" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
            [m afSetFriendBlacklistKeywords:@[]];
            [m recordStage:@"好友黑名单 · 已清空"];
        }]];
    }
    [menu addAction:[UIAlertAction actionWithTitle:@"完成" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:menu animated:YES completion:nil];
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
                    result = [UIAlertController alertControllerWithTitle:@"发现新版本" message:[NSString stringWithFormat:@"当前：%@\\n最新：%@\\n\\n请到 GitHub 仓库 dist 分支下载最新 dylib 重新注入。", localVersion, latest] preferredStyle:UIAlertControllerStyleAlert];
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
''')

print('new rules:', len(rules))

# 追加规则
objs.extend(rules)

# 写出 payload
out = gzip.compress(json.dumps(objs, ensure_ascii=False, separators=(',', ':')).encode('utf-8'))
open(DST, 'wb').write(base64.b64encode(out))
print('wrote', DST, 'total rules', len(objs), 'b64 bytes', len(base64.b64encode(out)))
