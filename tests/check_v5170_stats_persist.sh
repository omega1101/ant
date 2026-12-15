#!/bin/sh
# v5.1.70 回归：今日/累计能量 Keychain 备份，升级重装同日不归零；手动重置/切号同步清除备份
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
M="$ROOT/antforest/AntForestManager.m"
H="$ROOT/antforest/AntForestManager.h"
P="$ROOT/PortEntry.m"
MK="$ROOT/Makefile"
chk() { if ! grep -Fq -- "$2" "$1"; then echo "FAIL: $3"; exit 1; fi; echo "ok: $3"; }

chk "$M" '#import <Security/Security.h>' '引入 Security 框架'
chk "$MK" '-framework Security' 'Makefile 链接 Security'
chk "$H" 'void afStatsKeychainSave70(NSInteger today, NSInteger total, NSString *date);' '声明备份保存'
chk "$H" 'BOOL afStatsKeychainLoad70(NSInteger *today, NSInteger *total, NSString **date);' '声明备份读取'
chk "$H" 'void afStatsKeychainClear70(void);' '声明备份清除'
chk "$M" 'kSecClassGenericPassword' 'Keychain 条目类型'
chk "$M" 'com.antforestport.stats.backup' 'Keychain service 固定'
chk "$M" 'SecItemUpdate' '已存在则更新备份'
chk "$M" 'SecItemAdd' '不存在则新增备份'
chk "$M" 'SecItemCopyMatching' '启动时读取备份'
chk "$P" 'BOOL afHasKc70 = afStatsKeychainLoad70(&afKcToday70, &afKcTotal70, &afKcDate70);' '初始化读取备份'
chk "$P" '重装/升级后 defaults 被清空，但同一天的安全备份仍在 → 恢复今日已收，不再归零' '同日恢复分支存在'
chk "$P" 'afStatsKeychainSave70(manager.todayCollectedEnergy, manager.totalCollectedEnergy, today);' '初始化后同步备份'
chk "$P" '已从安全备份恢复今日已收' '恢复日志可见'
chk "$M" '容器被清空但同一天的安全备份还在时，恢复而不是归零' 'checkAndReset 兜底恢复'
chk "$M" 'afStatsKeychainSave70(self.todayCollectedEnergy, self.totalCollectedEnergy, getCurrentDateString());' '收取入账同步备份'
chk "$M" 'afStatsKeychainClear70();' '切号清除旧账号备份'
chk "$P" 'afStatsKeychainClear70();' '手动重置清除备份'
echo "ALL PASS v5170"
