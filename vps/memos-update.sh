#!/usr/bin/env bash
# 自用版 Memos 的切换 / 更新脚本，在 VPS 上以 root 运行。
# 适用于：Memos 原生二进制 /usr/local/bin/memos + systemd 服务 memos + 数据目录 /var/lib/memos。
#
# - 查 FlynnSpace/memos 最新的 Release；和已装的一样就什么都不做
# - 有新版本：下载并校验 SHA256 → 停 Memos → 备份数据目录（保留最近 7 份）→ 换二进制 → 启动
# - 启动后健康检查不通过：自动换回旧二进制和旧数据
# - 只动 Memos，不碰 Caddy、xray 或其他服务
set -euo pipefail

REPO="FlynnSpace/memos"
BIN="/usr/local/bin/memos"
DATA="/var/lib/memos"
SERVICE="memos"
STATE_DIR="/var/lib/memos-custom"
BACKUP_DIR="/var/backups/memos"
KEEP=7
HEALTH_URL="http://127.0.0.1:5230/healthz"

log() { echo "[$(date '+%F %T')] $*"; }

[ "$(id -u)" = "0" ] || { log "请用 root 运行"; exit 1; }
[ -x "$BIN" ] && [ -d "$DATA" ] || { log "没找到 $BIN 或 $DATA，什么都没改"; exit 1; }

LATEST_JSON="$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest")"
RELEASE="$(sed -nE 's/.*"tag_name": *"([^"]+)".*/\1/p' <<<"$LATEST_JSON" | head -1)"
[ -n "$RELEASE" ] || { log "查不到最新 Release，什么都没改"; exit 1; }
VERSION="${RELEASE%%-custom.*}"

mkdir -p "$STATE_DIR"
if [ "$(cat "$STATE_DIR/installed" 2>/dev/null || true)" = "$RELEASE" ]; then
  log "已是最新版本 $RELEASE"
  exit 0
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
cd "$WORK"
BASE="https://github.com/$REPO/releases/download/$RELEASE"
ARCHIVE="memos_${VERSION}_linux_amd64.tar.gz"
curl -fsSLO "$BASE/$ARCHIVE"
curl -fsSLO "$BASE/checksums.txt"
grep " $ARCHIVE\$" checksums.txt | sha256sum -c - >/dev/null
tar -xzf "$ARCHIVE"
[ -x ./memos ] || { log "压缩包里没有 memos，什么都没改"; exit 1; }
log "已下载并校验 $RELEASE"

systemctl stop "$SERVICE"
mkdir -p "$BACKUP_DIR"
BACKUP="$BACKUP_DIR/memos-$(date +%F-%H%M%S).tar.gz"
tar -czf "$BACKUP" -C "$(dirname "$DATA")" "$(basename "$DATA")"
log "数据已备份到 $BACKUP"
ls -1t "$BACKUP_DIR"/memos-*.tar.gz | tail -n +$((KEEP + 1)) | xargs -r rm -f

cp -p "$BIN" "$BIN.prev"
install -m 0755 ./memos "$BIN"
systemctl start "$SERVICE"

healthy=false
for _ in $(seq 1 30); do
  if curl -fsS "$HEALTH_URL" >/dev/null 2>&1; then healthy=true; break; fi
  sleep 1
done

if $healthy; then
  echo "$RELEASE" >"$STATE_DIR/installed"
  log "完成：Memos 已更新到 $RELEASE（$("$BIN" --version 2>/dev/null | head -1)）"
else
  log "新版本没有启动成功，正在换回旧版本和旧数据……"
  journalctl -u "$SERVICE" -n 30 --no-pager || true
  systemctl stop "$SERVICE" || true
  install -m 0755 "$BIN.prev" "$BIN"
  rm -rf "$DATA"
  tar -xzf "$BACKUP" -C "$(dirname "$DATA")"
  systemctl start "$SERVICE"
  log "已换回旧版本。请把这段输出发给 Claude"
  exit 1
fi
