#!/usr/bin/env bash
# 一次性安装：把 Memos 切到自用版镜像，并设置每天自动检查更新（曼谷时间凌晨 4 点左右）。
set -euo pipefail
curl -fsSL https://raw.githubusercontent.com/FlynnSpace/memos/custom/vps/memos-update.sh -o "$HOME/memos-update.sh"
chmod +x "$HOME/memos-update.sh"
"$HOME/memos-update.sh"
(crontab -l 2>/dev/null | grep -v 'memos-update.sh' || true; echo "17 21 * * * $HOME/memos-update.sh >> $HOME/memos-update.log 2>&1") | crontab -
echo "已设置每天自动更新，日志在 $HOME/memos-update.log，数据备份在 $HOME/memos-backups"
