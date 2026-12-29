# 自用版 Memos

这个分支只放改动，不放 Memos 源码：

- `patches/`：在官方版本上加的改动（目前：帖子卡片上的“复制为纯文本”按钮，菜单里拆成“复制为 Markdown / 复制为纯文本”）
- `.github/workflows/build.yml`：每天检查官方有没有新的正式版。有的话，自动套上 `patches/` 里的改动，打包成镜像 `ghcr.io/flynnspace/memos:stable`

如果某次官方更新改动太大、补丁套不上，这次构建会失败，GitHub 会发邮件通知。服务器上跑的还是上一个版本，不受影响，改好补丁就行。
