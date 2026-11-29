#!/bin/sh
set -e

M="$(dirname "$0")/../antforest/AntForestManager.m"

echo "[1/3] Checking pagination flag is snapshotted before consumption..."
grep -q "BOOL waterFriendPaginationRequested = waterFriendRefreshPending;" "$M" || {
    echo "❌ Pagination flag not snapshotted before updateWaterFriendListFromResponse"
    exit 1
}

echo "[2/3] Checking snapshot happens before the consuming call..."
# 快照行必须出现在消费调用（updateWaterFriendListFromResponse）之前
snap_line=$(grep -n "BOOL waterFriendPaginationRequested = waterFriendRefreshPending;" "$M" | head -1 | cut -d: -f1)
consume_line=$(grep -n "\[self updateWaterFriendListFromResponse:args\]" "$M" | head -1 | cut -d: -f1)
if [ -z "$snap_line" ] || [ -z "$consume_line" ] || [ "$snap_line" -ge "$consume_line" ]; then
    echo "❌ Snapshot must come before updateWaterFriendListFromResponse consumes the flag"
    exit 1
fi

echo "[3/3] Checking pagination decision reads the snapshot, not the consumed flag..."
grep -q "BOOL shouldPaginate = waterFriendPaginationRequested;" "$M" || {
    echo "❌ Pagination decision does not read the snapshotted flag"
    exit 1
}
grep -q "BOOL shouldPaginate = waterFriendRefreshPending;" "$M" && {
    echo "❌ Pagination still reads the consumed global flag"
    exit 1
}

echo "✅ Manual water-friend rank pagination checks passed successfully!"
