# -*- coding: utf-8 -*-
"""
v4.7.69 payload 生成脚本
把好友黑名单从"昵称关键词输入式"改为"好友列表勾选式"（列表选项式）：
- AntForestManager 新增按 uid 的黑名单存储 afFriendBlacklistUids + afSetFriendBlacklistUids
- afIsFriendBlacklisted: 优先 uid 精确匹配，兼容旧昵称关键词（老数据不失效）
- 新增 AntForestBlacklistPanel：复用浇水好友列表模式（friendsRank + friendsName + 搜索 + 多选勾选）
- 设置入口 action 改为 push 勾选面板，入口文案改"列表勾选式"
基于 af_payload_v47680.b64 追加规则。
"""
import base64, gzip, json

SRC = 'af_payload_v47680.b64'
DST = 'af_payload_v47690.b64'

objs = json.loads(gzip.decompress(base64.b64decode(open(SRC, encoding='utf-8').read().strip())).decode('utf-8'))
print('baseline rules:', len(objs))

MANAGER = 'antforest/AntForestManager.m'
HEADER = 'antforest/AntForestManager.h'
ENTRY = 'PortEntry.m'

rules = []

def add(f, name, old, new):
    rules.append([f, name, old, new])

# ============ 1) Manager: uid 黑名单存储 + 兼容判断 ============

# R1: 在旧黑名单核心方法后追加 uid 存储方法，并改写 afIsFriendBlacklisted 支持 uid 精确匹配
add(MANAGER, 'v4769-blacklist-uid-store',
'''static NSString * const AF_FRIEND_BLACKLIST_KEY = @"afFriendBlacklistKeywords";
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
''',
'''static NSString * const AF_FRIEND_BLACKLIST_KEY = @"afFriendBlacklistKeywords";
static NSString * const AF_FRIEND_BLACKLIST_UID_KEY = @"afFriendBlacklistUids";
- (NSArray<NSString *> *)afFriendBlacklistKeywords {
    NSArray *raw = [[NSUserDefaults standardUserDefaults] arrayForKey:AF_FRIEND_BLACKLIST_KEY];
    return [raw isKindOfClass:NSArray.class] ? raw : @[];
}
- (void)afSetFriendBlacklistKeywords:(NSArray<NSString *> *)keywords {
    NSArray *safe = [keywords isKindOfClass:NSArray.class] ? keywords : @[];
    [[NSUserDefaults standardUserDefaults] setObject:safe forKey:AF_FRIEND_BLACKLIST_KEY];
}
// v4.7.69: 列表勾选式黑名单——按 uid 精确存储
- (NSArray<NSString *> *)afFriendBlacklistUids {
    NSArray *raw = [[NSUserDefaults standardUserDefaults] arrayForKey:AF_FRIEND_BLACKLIST_UID_KEY];
    return [raw isKindOfClass:NSArray.class] ? raw : @[];
}
- (void)afSetFriendBlacklistUids:(NSArray<NSString *> *)uids {
    NSArray *safe = [uids isKindOfClass:NSArray.class] ? uids : @[];
    [[NSUserDefaults standardUserDefaults] setObject:safe forKey:AF_FRIEND_BLACKLIST_UID_KEY];
}
- (BOOL)afIsFriendBlacklisted:(NSString *)uid {
    if (!uid.length) return NO;
    if ([uid isEqualToString:self.myUserId]) return NO; // 自己永不列入黑名单
    // v4.7.69: 优先按 uid 精确匹配（列表勾选式）
    NSArray *uids = [self afFriendBlacklistUids];
    for (NSString *blocked in uids) {
        if ([blocked isKindOfClass:NSString.class] && [blocked isEqualToString:uid]) return YES;
    }
    // 兼容 v4.7.68 旧数据：按昵称关键词匹配
    NSArray *keywords = [self afFriendBlacklistKeywords];
    if (!keywords.count) return NO;
    NSString *name = [self friendDisplayNameForUser:uid];
    NSString *nameLower = name.lowercaseString;
    for (NSString *kw in keywords) {
        if (![kw isKindOfClass:NSString.class] || !kw.length) continue;
        if ([nameLower containsString:kw.lowercaseString]) return YES;
    }
    return NO;
}
''')

# R2: .h 声明 uid 存储方法
add(HEADER, 'v4769-blacklist-uid-header',
'''// v4.7.68: 好友黑名单（按昵称关键词，命中则不收取/不浇水）
- (NSArray<NSString *> *)afFriendBlacklistKeywords;
- (void)afSetFriendBlacklistKeywords:(NSArray<NSString *> *)keywords;
- (BOOL)afIsFriendBlacklisted:(NSString *)uid;
''',
'''// v4.7.68: 好友黑名单（按昵称关键词，命中则不收取/不浇水）
- (NSArray<NSString *> *)afFriendBlacklistKeywords;
- (void)afSetFriendBlacklistKeywords:(NSArray<NSString *> *)keywords;
// v4.7.69: 列表勾选式黑名单（按 uid 精确）
- (NSArray<NSString *> *)afFriendBlacklistUids;
- (void)afSetFriendBlacklistUids:(NSArray<NSString *> *)uids;
- (BOOL)afIsFriendBlacklisted:(NSString *)uid;
''')

# ============ 2) PortEntry: 新增 AntForestBlacklistPanel 类声明 + 实现 ============

# R3: 类声明——插在 AntForestWaterPanel @interface 之后
add(ENTRY, 'v4769-blacklist-panel-interface',
'''@interface AntForestWaterPanel : UIViewController <UITableViewDataSource, UITableViewDelegate, UISearchResultsUpdating>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) NSArray<NSString *> *friendIds;
@property (nonatomic, strong) NSArray<NSString *> *filteredFriendIds;
@property (nonatomic, strong) UISearchController *searchController;
@end
''',
'''@interface AntForestWaterPanel : UIViewController <UITableViewDataSource, UITableViewDelegate, UISearchResultsUpdating>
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
''')

# R4: 类实现——插在 AntForestWaterPanel @end 之后（didSelectRowAtIndexPath 唯一锚点）
add(ENTRY, 'v4769-blacklist-panel-impl',
'''- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    NSString *uid = self.filteredFriendIds[indexPath.row]; NSMutableArray *selected = [AntForestManager.sharedInstance.waterFriendIds mutableCopy] ?: NSMutableArray.array; if ([selected containsObject:uid]) [selected removeObject:uid]; else [selected addObject:uid]; AntForestManager.sharedInstance.waterFriendIds = selected; [NSUserDefaults.standardUserDefaults setObject:selected forKey:@"waterFriendIds"]; [tableView deselectRowAtIndexPath:indexPath animated:YES]; [self.tableView reloadData];
}
@end

@implementation AntForestStepSimulatorPanel
''',
'''- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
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
''')

# ============ 3) PortEntry: 入口文案 + action 改为 push 勾选面板 ============

# R5: 入口按钮文案改为"列表勾选式"
add(ENTRY, 'v4769-blacklist-ui-detail',
'''    UIButton *blacklist = [self settingsButtonWithTitle:@"好友黑名单" detail:@"按昵称关键词屏蔽，命中者不收取能量、不浇水" icon:@"hand.raised.fill" action:@selector(showFriendBlacklist)];''',
'''    UIButton *blacklist = [self settingsButtonWithTitle:@"好友黑名单" detail:@"列表勾选好友，命中者不收取能量、不浇水" icon:@"hand.raised.fill" action:@selector(showFriendBlacklist)];''')

# R6: showFriendBlacklist 改为 push 勾选面板（替换整个旧 UIAlertController 实现）
add(ENTRY, 'v4769-blacklist-action',
'''// v4.7.68: 好友黑名单管理（按昵称关键词）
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
''',
'''// v4.7.69: 好友黑名单管理（列表勾选式）
- (void)showFriendBlacklist {
    [self.navigationController pushViewController:[[AntForestBlacklistPanel alloc] init] animated:YES];
}
''')

print('new rules:', len(rules))

objs.extend(rules)

out = gzip.compress(json.dumps(objs, ensure_ascii=False, separators=(',', ':')).encode('utf-8'))
open(DST, 'wb').write(base64.b64encode(out))
print('wrote', DST, 'total rules', len(objs), 'b64 bytes', len(base64.b64encode(out)))
