# -*- coding: utf-8 -*-
"""v4.7.43 payload 生成器
改动：
  1) 首页自动收取开关移入「功能设置」，原位放"任务完成度速览"卡片并美化 UI
  2) 功能设置面板平铺改 4 分组（收取核心/好友互动/玩法自动化/工具与调试）+ Section 标题
  3) 赠能/巡护逐球日志静默
  4) 新4活动补 detail 详情文案
基于 af_payload_v47420.b64（247 条全量）追加新规则。
"""
import base64, gzip, json, sys

BASE = 'af_payload_v47420.b64'
OUT = 'af_payload_v47430.b64'
rules = json.loads(gzip.decompress(base64.b64decode(open(BASE, encoding='utf-8').read().strip())).decode('utf-8'))
NEW = []
def add(name, f, old, new): NEW.append((f, name, old, new))

# 先在内存重放历史规则（新规则锚点基于重放后源码）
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
print('历史 247 条重放到内存完成')

def R(f): return read(f)

# ========== 1. 首页速览卡片 ==========
add('V4743-01-prop', 'PortEntry.m',
'''@interface AntForestLogPanel : UIViewController <UITableViewDataSource>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UILabel *todayLabel;
@property (nonatomic, strong) UILabel *totalLabel;
@property (nonatomic, strong) UILabel *statusLabel;
// v3.2.51: removed unused intervalButton property
@end''',
'''@interface AntForestLogPanel : UIViewController <UITableViewDataSource>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UILabel *todayLabel;
@property (nonatomic, strong) UILabel *totalLabel;
@property (nonatomic, strong) UILabel *statusLabel;
// v4.7.43: 首页任务完成度速览（待办置顶）
@property (nonatomic, strong) UILabel *afOverviewLabel;
// v3.2.51: removed unused intervalButton property
@end''')

add('V4743-02-overview-card', 'PortEntry.m',
'''    // v3.2.51 主面板只保留「自动收取」，其余收取选项已移入右上角「功能设置」
    UIView *autoIcon = [self iconWithName:@"bag.fill" size:24];
    UILabel *autoLabel = [[UILabel alloc] init];
    autoLabel.text = @"自动收取";
    autoLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    autoLabel.textColor = UIColor.labelColor;
    UILabel *autoDetail = [[UILabel alloc] init];
    autoDetail.text = @"智能扫描成熟能量并自动拾取 · 更多选项见「功能设置」";
    autoDetail.font = [UIFont systemFontOfSize:12];
    autoDetail.textColor = UIColor.secondaryLabelColor;
    autoDetail.adjustsFontSizeToFitWidth = YES;
    autoDetail.minimumScaleFactor = 0.8;
    UIStackView *autoText = [[UIStackView alloc] initWithArrangedSubviews:@[autoLabel, autoDetail]];
    autoText.axis = UILayoutConstraintAxisVertical;
    autoText.spacing = 3;
    UISwitch *autoSwitch = [[UISwitch alloc] init];
    autoSwitch.on = ((AntForestManager *)[AntForestManager sharedInstance]).enableAutoCollect;
    [autoSwitch addTarget:self action:@selector(toggleAutoCollect:) forControlEvents:UIControlEventValueChanged];
    UIStackView *autoLeading = [[UIStackView alloc] initWithArrangedSubviews:@[autoIcon, autoText]];
    autoLeading.spacing = 10;
    autoLeading.alignment = UIStackViewAlignmentCenter;
    self.statusLabel = [[UILabel alloc] init];
    self.statusLabel.text = autoSwitch.on ? @"运行中" : @"已关闭";
    self.statusLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.statusLabel.textColor = autoSwitch.on ? [UIColor colorWithRed:0.06 green:0.62 blue:0.32 alpha:1.0] : [UIColor secondaryLabelColor];
    UIStackView *autoTrailing = [[UIStackView alloc] initWithArrangedSubviews:@[autoSwitch, self.statusLabel]];
    autoTrailing.axis = UILayoutConstraintAxisVertical;
    autoTrailing.alignment = UIStackViewAlignmentCenter;
    autoTrailing.spacing = 2;
    [autoTrailing.widthAnchor constraintEqualToConstant:51].active = YES;
    UIStackView *autoRow = [[UIStackView alloc] initWithArrangedSubviews:@[autoLeading, autoTrailing]];
    autoRow.alignment = UIStackViewAlignmentCenter;
    autoRow.distribution = UIStackViewDistributionEqualSpacing;
    autoRow.translatesAutoresizingMaskIntoConstraints = NO;''',
'''    // v4.7.43: 首页不再放自动收取开关（已移入「功能设置」）；原位置改为"任务完成度速览"卡片，待办置顶。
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
    autoRow.translatesAutoresizingMaskIntoConstraints = NO;''')

add('V4743-03-overview-constraints', 'PortEntry.m',
'''        [autoRow.topAnchor constraintEqualToAnchor:card.topAnchor constant:14],
        [autoRow.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [autoRow.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        [autoLeading.trailingAnchor constraintLessThanOrEqualToAnchor:autoTrailing.leadingAnchor constant:-10],

        [card.bottomAnchor constraintEqualToAnchor:autoRow.bottomAnchor constant:14],''',
'''        [autoRow.topAnchor constraintEqualToAnchor:card.topAnchor constant:14],
        [autoRow.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [autoRow.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],

        [card.bottomAnchor constraintEqualToAnchor:autoRow.bottomAnchor constant:14],''')

add('V4743-04-refresh-overview', 'PortEntry.m',
'''    [self.tableView reloadData];
}

- (void)toggleAutoCollect:(UISwitch *)sender {''',
'''    [self.tableView reloadData];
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
        if (!afOvPending.count && !afOvDone.count) {
            self.afOverviewLabel.text = @"暂无进行中的任务";
        } else {
            NSMutableString *afOvText = [NSMutableString string];
            for (NSString *afOvLine in afOvPending) [afOvText appendFormat:@"%@\\n", afOvLine];
            if (afOvPending.count && afOvDone.count) [afOvText appendString:@"—— 已完成 ——\\n"];
            for (NSString *afOvLine in afOvDone) [afOvText appendFormat:@"%@\\n", afOvLine];
            self.afOverviewLabel.text = [afOvText stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]];
        }
    }
}

- (void)toggleAutoCollect:(UISwitch *)sender {''')

# ========== 2. 功能设置：自动收取开关 + 4 分组 ==========
add('V4743-05-setting-row', 'PortEntry.m',
'''    // v3.2.23: 收取记录的三个收取选项并入本面板（主面板只保留「自动收取」）
    UIButton *selfCollect = [self settingsButtonWithTitle:@"收取自己能量" detail:@"优先收取本人森林产生的成熟能量" icon:@"person.fill" action:nil];''',
'''    // v4.7.43: 首页「自动收取」总开关移入本面板；设置项按功能域分 4 组。
    UIButton *autoCollect = [self settingsButtonWithTitle:@"自动收取" detail:@"智能扫描成熟能量并自动拾取（总开关）" icon:@"bag.fill" action:nil];
    UISwitch *autoCollectSwitch = [[UISwitch alloc] init]; autoCollectSwitch.on = ((AntForestManager *)[AntForestManager sharedInstance]).enableAutoCollect; autoCollectSwitch.translatesAutoresizingMaskIntoConstraints = NO; [autoCollectSwitch addTarget:self action:@selector(toggleAutoCollect:) forControlEvents:UIControlEventValueChanged]; [autoCollect addSubview:autoCollectSwitch];
    // v3.2.23: 收取记录的三个收取选项并入本面板
    UIButton *selfCollect = [self settingsButtonWithTitle:@"收取自己能量" detail:@"优先收取本人森林产生的成熟能量" icon:@"person.fill" action:nil];''')

# 4 个分组标题（创建 + addSubview），插在 rpcProbeSwitch 创建之后
add('V4743-06-section-headers', 'PortEntry.m',
'''    UISwitch *rpcProbeSwitch = [[UISwitch alloc] init]; rpcProbeSwitch.on = AntForestManager.sharedInstance.enableRPCProbe; rpcProbeSwitch.translatesAutoresizingMaskIntoConstraints = NO; [rpcProbeSwitch addTarget:self action:@selector(toggleRPCProbe:) forControlEvents:UIControlEventValueChanged]; [rpcProbe addSubview:rpcProbeSwitch];
    [contentView addSubview:selfCollect];''',
'''    UISwitch *rpcProbeSwitch = [[UISwitch alloc] init]; rpcProbeSwitch.on = AntForestManager.sharedInstance.enableRPCProbe; rpcProbeSwitch.translatesAutoresizingMaskIntoConstraints = NO; [rpcProbeSwitch addTarget:self action:@selector(toggleRPCProbe:) forControlEvents:UIControlEventValueChanged]; [rpcProbe addSubview:rpcProbeSwitch];
    // v4.7.43: 4 个分组标题
    UILabel *afSec1 = [[UILabel alloc] init]; afSec1.text = @"收取核心"; afSec1.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold]; afSec1.textColor = [UIColor secondaryLabelColor]; afSec1.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *afSec2 = [[UILabel alloc] init]; afSec2.text = @"好友互动"; afSec2.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold]; afSec2.textColor = [UIColor secondaryLabelColor]; afSec2.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *afSec3 = [[UILabel alloc] init]; afSec3.text = @"玩法自动化"; afSec3.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold]; afSec3.textColor = [UIColor secondaryLabelColor]; afSec3.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *afSec4 = [[UILabel alloc] init]; afSec4.text = @"工具与调试"; afSec4.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold]; afSec4.textColor = [UIColor secondaryLabelColor]; afSec4.translatesAutoresizingMaskIntoConstraints = NO;
    [contentView addSubview:afSec1]; [contentView addSubview:afSec2]; [contentView addSubview:afSec3]; [contentView addSubview:afSec4];
    [contentView addSubview:autoCollect]; [contentView addSubview:selfCollect];''')

# 约束块整体替换：从 selfCollect.topAnchor 到 rpcProbe.bottomAnchor（用标记动态提取）
_s = R('PortEntry.m')
_m1 = '        [selfCollect.topAnchor constraintEqualToAnchor:contentView.topAnchor constant:16]'
_m2 = '        [rpcProbe.bottomAnchor constraintEqualToAnchor:contentView.bottomAnchor constant:-24],'
_i1 = _s.find(_m1); _i2 = _s.find(_m2)
if _i1 < 0 or _i2 < 0 or _i2 < _i1:
    print('约束块标记定位失败', _i1, _i2); sys.exit(1)
_old_constraints = _s[_i1:_i2 + len(_m2)]

_new_constraints = '''        // v4.7.43 分组①收取核心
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
        [pkRank.topAnchor constraintEqualToAnchor:water.bottomAnchor constant:12], [pkRank.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [pkRank.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [pkRank.heightAnchor constraintEqualToConstant:70],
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
        [rpcProbe.topAnchor constraintEqualToAnchor:extEntry.bottomAnchor constant:12], [rpcProbe.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:16], [rpcProbe.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-16], [rpcProbe.heightAnchor constraintEqualToConstant:70],
        [rpcProbe.bottomAnchor constraintEqualToAnchor:contentView.bottomAnchor constant:-24],'''
add('V4743-07-setting-constraints', 'PortEntry.m', _old_constraints, _new_constraints)

# 开关约束：加 autoCollectSwitch
add('V4743-08-setting-switch-constraint', 'PortEntry.m',
'''        [selfCollectSwitch.trailingAnchor constraintEqualToAnchor:selfCollect.trailingAnchor constant:-18], [selfCollectSwitch.centerYAnchor constraintEqualToAnchor:selfCollect.centerYAnchor],''',
'''        [autoCollectSwitch.trailingAnchor constraintEqualToAnchor:autoCollect.trailingAnchor constant:-18], [autoCollectSwitch.centerYAnchor constraintEqualToAnchor:autoCollect.centerYAnchor],
        [selfCollectSwitch.trailingAnchor constraintEqualToAnchor:selfCollect.trailingAnchor constant:-18], [selfCollectSwitch.centerYAnchor constraintEqualToAnchor:selfCollect.centerYAnchor],''')

# SettingsPanel toggle 回调
add('V4743-09-setting-toggle', 'PortEntry.m',
'''// v3.2.23: 三个收取开关从 LogPanel 迁入后，SettingsPanel 需要自己的回调实现
- (void)toggleSelfCollect:(UISwitch *)sender {''',
'''// v4.7.43: 自动收取总开关从首页迁入，SettingsPanel 自己的回调实现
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
- (void)toggleSelfCollect:(UISwitch *)sender {''')

# ========== 3. 赠能逐球日志静默 ==========
add('V4743-10-gift-log-silent', 'antforest/AntForestManager.m',
'''                                [self recordStage:[NSString stringWithFormat:@"发现赠能/巡护能量（%@g，ID：%@）并自动收取", fullEnergy, bid]];''',
'''                                // v4.7.43: 赠能/巡护逐球日志静默——每颗球一条会刷屏且暴露原始ID；累计已由 afTodayGiftEnergy 单列统计、回包由 recordCollectedEnergyFromResponse 统一记录。''')

# ========== 4. 新4活动详情文案 ==========
add('V4743-11-detail-text', 'antforest/AntForestExtModules.m',
'''        @"supportagri":  @"助农抽奖：查果园助农索引，领周期阶段奖并用免费次数批量抽奖（消耗抽奖次数）",
    };
    return m[mid] ?: @"扩展模块";''',
'''        @"supportagri":  @"助农抽奖：查果园助农索引，领周期阶段奖并用免费次数批量抽奖（消耗抽奖次数）",
        // v4.7.43
        @"aikitchen":    @"小鸡大厨·风味季：读季节ID与食材库存，用前3种食材做菜最多8次，并自动完成/领取AI厨房任务",
        @"harvestegg":   @"收爱心鸡蛋：进庄园读取可收农产品，一键收取爱心鸡蛋",
        @"chickendiary": @"小鸡日记贴贴：拉取日记列表，逐篇自动贴贴互动",
        @"drawmachine":  @"装扮抽抽乐：查小屋与抽奖活动，用免费次数抽取装扮",
    };
    return m[mid] ?: @"扩展模块";''')

# ========== 校验新规则锚点并写出 ==========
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
