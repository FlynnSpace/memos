#!/usr/bin/env bash
# 自用版 Memos 的切换 / 更新脚本，在 VPS 上运行。
#
# - 拉取 ghcr.io/flynnspace/memos:stable；和正在跑的版本一样就什么都不做
# - 有新版本时：停掉 Memos，把数据目录打包备份（保留最近 7 份），再用新镜像启动
# - 新容器起不来就自动换回旧的
# - 只动 Memos 这一个容器，不碰服务器上的其他服务
set -euo pipefail

NEW_IMAGE="ghcr.io/flynnspace/memos:stable"
BACKUP_DIR="$HOME/memos-backups"
KEEP=7

log() { echo "[$(date '+%F %T')] $*"; }

C="$(docker ps -a --format '{{.Names}}\t{{.Image}}' |
  awk -F'\t' '$2 ~ /(neosmemo|flynnspace)\/memos/ && $1 !~ /-old$/ { print $1; exit }')"
[ -n "$C" ] || { log "没找到 Memos 容器，什么都没改"; exit 1; }

docker pull -q "$NEW_IMAGE" >/dev/null
NEW_ID="$(docker image inspect -f '{{.Id}}' "$NEW_IMAGE")"
CUR_ID="$(docker inspect -f '{{.Image}}' "$C")"
if [ "$NEW_ID" = "$CUR_ID" ]; then
  log "已是最新版本"
  exit 0
fi

DATA="$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/var/opt/memos"}}{{.Source}}{{end}}{{end}}' "$C")"
[ -n "$DATA" ] || { log "找不到 Memos 的数据目录，什么都没改"; exit 1; }

backup() {
  mkdir -p "$BACKUP_DIR"
  local file
  file="$BACKUP_DIR/memos-$(date +%F-%H%M%S).tar.gz"
  tar czf "$file" -C "$DATA" .
  log "数据已备份到 $file"
  ls -1t "$BACKUP_DIR"/memos-*.tar.gz | tail -n +$((KEEP + 1)) | xargs -r rm -f
}

wait_running() {
  sleep 10
  [ "$(docker inspect -f '{{.State.Running}}' "$1" 2>/dev/null)" = "true" ]
}

PROJECT_DIR="$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project.working_dir"}}' "$C")"

if [ -n "$PROJECT_DIR" ]; then
  # 用 docker compose 部署的：改 compose 文件里的镜像名，再重建这一个服务
  PROJECT="$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project"}}' "$C")"
  SERVICE="$(docker inspect -f '{{index .Config.Labels "com.docker.compose.service"}}' "$C")"
  FILES="$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project.config_files"}}' "$C")"
  if docker compose version >/dev/null 2>&1; then COMPOSE=(docker compose); else COMPOSE=(docker-compose); fi
  ARGS=(--project-directory "$PROJECT_DIR" -p "$PROJECT")
  IFS=',' read -ra FILE_LIST <<<"$FILES"
  for f in "${FILE_LIST[@]}"; do
    ARGS+=(-f "$f")
    if grep -qE 'neosmemo/memos' "$f"; then
      cp "$f" "$f.bak-$(date +%F-%H%M%S)"
      sed -i -E "s#(image:[[:space:]]*)['\"]?(docker\.io/)?neosmemo/memos[^[:space:]'\"]*['\"]?#\1$NEW_IMAGE#" "$f"
      log "已把 $f 里的镜像换成 $NEW_IMAGE（原文件已备份）"
    fi
  done
  "${COMPOSE[@]}" "${ARGS[@]}" stop "$SERVICE"
  backup
  "${COMPOSE[@]}" "${ARGS[@]}" up -d "$SERVICE"
  NEW_C="$(docker ps -a --filter "label=com.docker.compose.project=$PROJECT" --filter "label=com.docker.compose.service=$SERVICE" --format '{{.Names}}' | head -1)"
  if wait_running "$NEW_C"; then
    log "完成：Memos 已在用新版本运行"
  else
    log "新版本没有启动成功，请把这段输出发给 Claude"
    exit 1
  fi
else
  # 用 docker run 部署的：按原容器的端口、数据目录、重启策略、网络重建
  PORTS="$(docker inspect -f '{{range $p, $b := .HostConfig.PortBindings}}{{range $b}}-p {{if .HostIp}}{{.HostIp}}:{{end}}{{.HostPort}}:{{$p}} {{end}}{{end}}' "$C")"
  VOLUMES="$(docker inspect -f '{{range .Mounts}}-v {{if eq .Type "volume"}}{{.Name}}{{else}}{{.Source}}{{end}}:{{.Destination}} {{end}}' "$C")"
  RESTART="$(docker inspect -f '{{.HostConfig.RestartPolicy.Name}}' "$C")"
  [ -n "$RESTART" ] && [ "$RESTART" != "no" ] || RESTART="unless-stopped"
  NETWORK="$(docker inspect -f '{{.HostConfig.NetworkMode}}' "$C")"
  NET_ARGS=()
  case "$NETWORK" in default | bridge | "") ;; *) NET_ARGS=(--network "$NETWORK") ;; esac
  ENV_ARGS=()
  while IFS= read -r e; do [ -n "$e" ] && ENV_ARGS+=(-e "$e"); done < <(docker inspect -f '{{range .Config.Env}}{{println .}}{{end}}' "$C" | grep '^MEMOS_' || true)

  docker stop "$C" >/dev/null
  backup
  docker rm "$C-old" >/dev/null 2>&1 || true
  docker rename "$C" "$C-old"
  # shellcheck disable=SC2086
  docker run -d --name "$C" --restart "$RESTART" "${NET_ARGS[@]}" "${ENV_ARGS[@]}" $PORTS $VOLUMES "$NEW_IMAGE" >/dev/null
  if wait_running "$C"; then
    log "完成：Memos 已在用新版本运行（旧容器停在 $C-old，下次更新时自动清理）"
  else
    log "新版本没有启动成功，已换回旧版本。请把这段输出发给 Claude"
    docker logs --tail 30 "$C" || true
    docker rm -f "$C" >/dev/null 2>&1 || true
    docker rename "$C-old" "$C"
    docker start "$C" >/dev/null
    exit 1
  fi
fi
