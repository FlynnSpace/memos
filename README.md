# 自用版 Memos

这个分支只放改动，不放 Memos 源码：

- `patches/`：在官方版本上加的改动（目前：帖子卡片上的“复制为纯文本”按钮；菜单里拆成“复制为 Markdown / 复制为纯文本”；在帖子正文里选中文字复制时，也去掉转义的反斜杠）
- `.github/workflows/build.yml`：每天检查官方有没有新的正式版。有的话，自动套上 `patches/` 里的改动，打包成 Linux amd64 二进制，发布到这个仓库的 Releases（格式和官方一样）

如果某次官方更新改动太大、补丁套不上，这次构建会失败，GitHub 会发邮件通知。服务器上跑的还是上一个版本，不受影响，改好补丁就行。

## 服务器

服务器上是官方二进制 + systemd 的部署（见 OreVault 里的运维手册）。一次性安装（root）：

    curl -fsSL https://raw.githubusercontent.com/FlynnSpace/memos/custom/vps/install.sh | bash

之后 `memos-update.timer` 每天曼谷时间 04:17 自动检查新 Release：先备份 `/var/lib/memos` 到 `/var/backups/memos`（保留 7 份），再换二进制；新版本起不来会自动换回。
