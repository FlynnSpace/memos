#!/usr/bin/env bash
# 一次性安装（root 运行）：把 Memos 切到自用版，并设置每天曼谷时间 04:17 自动检查更新。
set -euo pipefail
curl -fsSL https://raw.githubusercontent.com/FlynnSpace/memos/custom/vps/memos-update.sh -o /usr/local/sbin/memos-update
chmod 0755 /usr/local/sbin/memos-update

cat >/etc/systemd/system/memos-update.service <<'UNIT'
[Unit]
Description=Update self-hosted Memos to the newest custom build
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/memos-update
UNIT

cat >/etc/systemd/system/memos-update.timer <<'UNIT'
[Unit]
Description=Daily check for a new custom Memos build

[Timer]
OnCalendar=*-*-* 04:17 Asia/Bangkok
Persistent=true

[Install]
WantedBy=timers.target
UNIT

systemctl daemon-reload
systemctl enable --now memos-update.timer >/dev/null
/usr/local/sbin/memos-update
echo "已设置每天自动更新。查看记录：journalctl -u memos-update；数据备份在 /var/backups/memos"
