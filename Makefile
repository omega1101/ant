SDK := $(shell xcrun --sdk iphoneos --show-sdk-path)
CLANG := $(shell xcrun --sdk iphoneos --find clang)
LIPO := $(shell xcrun --sdk iphoneos --find lipo)
VERSION := v3.2.8
TARGET := build/AntForestPort-$(VERSION).dylib
IOS14_TARGET := build/AntForestPort-$(VERSION)-iOS14.dylib
SOURCES := PortEntry.m antforest/AntForestManager.m antforest/StepSimulator.m antforest/DebugTool/Tool.m antforest/DebugTool/UIView+Toast.m

.PHONY: all clean test ios14

all: $(TARGET) $(IOS14_TARGET)

test:
	sh tests/check_water_gift_recheck.sh
	sh tests/check_reward_patrol_paths.sh
	sh tests/check_ocean_task_paths.sh
	sh tests/check_manor_automation_paths.sh
	sh tests/check_farm_task_paths.sh
	sh tests/check_auto_revive_paths.sh
	sh tests/check_optimizations.sh
	sh tests/check_ocean_circuit_breaker.sh
	sh tests/check_rank_pagination.sh
	sh tests/check_v5153_restore.sh
	sh tests/check_v5155_quiet_window.sh
	sh tests/check_v5156_task_master_switch.sh
	sh tests/check_v5157_split_hardening.sh
	sh tests/check_v5158_ocean_manual_tasks.sh
	sh tests/check_v5159_leyuan_farm_progress.sh
	sh tests/check_v5160_task_count_truth.sh
	sh tests/check_v5161_farm_official_v330.sh
	sh tests/check_v5162_stall_tasks_privacy.sh
	sh tests/check_v5163_patrol_ext_schedule.sh
	sh tests/check_v5164_ext_log_aggregate.sh
	sh tests/check_v5165_mono_region_h5.sh
	sh tests/check_v5166_patrol_dice_leyuan.sh
	sh tests/check_v5167_farm_settled_overview.sh
	sh tests/check_v5168_farm_settled_fix.sh
	sh tests/check_v5169_farm_claim_stuck.sh
	sh tests/check_v5170_stats_persist.sh
	sh tests/check_v5171_uid_switch_stats.sh
	sh tests/check_v5172_rpc_pacing.sh
	sh tests/check_v5173_vpn_autoclose.sh
	sh tests/check_v5174_antirisk_pacing.sh
	sh tests/check_v5175_ext_daycap_revert.sh
	sh tests/check_v5176_conservative.sh
	sh tests/check_v5177_speed_restore.sh
	sh tests/check_v5178_pvp_reward.sh
	sh tests/check_v5179_dk_uid_scope.sh
	sh tests/check_v5180_audit_fixes.sh
	sh tests/check_v5181_ab_plan.sh
	sh tests/check_v5182_t1_stagger.sh
	sh tests/check_v5183_module_prune.sh
	sh tests/check_v5184_master_schedule.sh
	sh tests/check_v5185_remove_ocean_answer_ui.sh
	sh tests/check_v5186_vpn_scan_and_serial.sh
	sh tests/check_v5187_risk_dedup_and_pvp.sh
	sh tests/check_v5188_prune_and_reseek.sh
	sh tests/check_v5189_heavy_bulk_gate.sh
	sh tests/check_v5190_tri_state_schedule.sh
	sh tests/check_v5191_log_text_align.sh
	sh tests/check_v5194_ext_serial.sh
	sh tests/check_v5195_pvp_and_scoping.sh
	sh tests/check_v5196_agri.sh
	sh tests/check_v5197_draw.sh
	sh tests/check_v5198_thirdparty.sh
	sh tests/check_v5199_speed.sh
	sh tests/check_v5200_ui_cool.sh

$(TARGET): $(SOURCES)
	@mkdir -p build
	$(CLANG) -target arm64-apple-ios15.0 -isysroot $(SDK) -fobjc-arc -dynamiclib $(SOURCES) -Iantforest -Iantforest/Headers/PSDJsBridge -Iantforest/Headers/PSDJsBridge/Protocol -Iantforest/DebugTool -framework Foundation -framework UIKit -framework QuartzCore -framework CoreGraphics -framework WebKit -o build/AntForestPort-arm64-ios15.dylib
	$(CLANG) -target arm64e-apple-ios15.0 -isysroot $(SDK) -fobjc-arc -dynamiclib $(SOURCES) -Iantforest -Iantforest/Headers/PSDJsBridge -Iantforest/Headers/PSDJsBridge/Protocol -Iantforest/DebugTool -framework Foundation -framework UIKit -framework QuartzCore -framework CoreGraphics -framework WebKit -o build/AntForestPort-arm64e-ios15.dylib
	$(LIPO) -create build/AntForestPort-arm64-ios15.dylib build/AntForestPort-arm64e-ios15.dylib -output $@
	rm -f build/AntForestPort-arm64-ios15.dylib build/AntForestPort-arm64e-ios15.dylib

$(IOS14_TARGET): $(SOURCES)
	@mkdir -p build
	$(CLANG) -target arm64-apple-ios14.0 -isysroot $(SDK) -fobjc-arc -dynamiclib $(SOURCES) -Iantforest -Iantforest/Headers/PSDJsBridge -Iantforest/Headers/PSDJsBridge/Protocol -Iantforest/DebugTool -framework Foundation -framework UIKit -framework QuartzCore -framework CoreGraphics -framework WebKit -o build/AntForestPort-arm64-ios14.dylib
	$(CLANG) -target arm64e-apple-ios14.0 -isysroot $(SDK) -fobjc-arc -dynamiclib $(SOURCES) -Iantforest -Iantforest/Headers/PSDJsBridge -Iantforest/Headers/PSDJsBridge/Protocol -Iantforest/DebugTool -framework Foundation -framework UIKit -framework QuartzCore -framework CoreGraphics -framework WebKit -o build/AntForestPort-arm64e-ios14.dylib
	$(LIPO) -create build/AntForestPort-arm64-ios14.dylib build/AntForestPort-arm64e-ios14.dylib -output $@
	rm -f build/AntForestPort-arm64-ios14.dylib build/AntForestPort-arm64e-ios14.dylib

clean:
	rm -rf build
