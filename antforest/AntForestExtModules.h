//
//  AntForestExtModules.h
//  antforest
//
//  v4.0.0 模块化扩展中心
//  参考 v3.3.28-ci 的 AntForestExtModules 架构思想，独立重写实现。
//  设计目标：按 URL 识别模块 → 开关控制 → 冷却调度 → 有效性自检 → 统一状态汇总。
//  每个模块默认开启（NSUserDefaults 可关闭），连续无效回包达到阈值自动熔断当天，
//  便于按运行日志判断哪些模块在 iOS 端真实有效，后续按需删除。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface AntForestExtModules : NSObject

+ (instancetype)sharedInstance;

/// 模块 ID 对应的 operationType（供回包自检识别）
+ (NSString *)operationTypeForModule:(NSString *)moduleId;

/// 模块 ID 列表（稳定顺序）
- (NSArray<NSString *> *)allModuleIds;

/// 模块是否启用（读取 NSUserDefaults，默认 YES）
- (BOOL)enabledForModule:(NSString *)moduleId;

/// 模块显示名
- (NSString *)titleForModule:(NSString *)moduleId;

/// 由 Page URL 推断应触发的模块 ID（可能多个）
- (NSArray<NSString *> *)moduleIdsForURL:(NSString *)url;

/// 注册/更新某个模块对应的 bridge 与 url（由 Manager 在 registerBridge 时调用）
- (void)registerBridge:(id)bridge url:(NSString *)url moduleId:(NSString *)moduleId;

/// 页面就绪时触发匹配模块执行
- (void)triggerForURL:(NSString *)url;

/// 定时兜底：执行所有当前有 bridge 且已启用的模块
- (void)runAllRegisteredModules;

/// 回包观测：由 PortEntry 回包 hook 转发，用于有效性自检
/// @param operationType 本次回包的 operationType
/// @param success 回包是否判定为成功
- (void)observeOperationType:(NSString *)operationType success:(BOOL)success;

/// 模块状态汇总（供日志输出）
- (NSString *)statusSummary;

/// 重置某模块当天冷却（调试用）
- (void)resetCooldownForModule:(NSString *)moduleId;

@end

NS_ASSUME_NONNULL_END
