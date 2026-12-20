#!/usr/bin/env bash
# =====================================================================
# install.sh — Cai dat engine cho skill "report-be"
# Copy daily-report.sh vao ~/.claude/report-be/ va tao config mau neu chua co.
# KHONG dong den secret: nguoi dung tu dien config sau khi cai.
# =====================================================================
set -euo pipefail

SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST="$HOME/.claude/report-be"

mkdir -p "$DEST"
for f in daily-report.sh week-notes.sh read-task.sh xperc-refresh-token.sh; do
  cp -f "$SRC_DIR/$f" "$DEST/$f"; chmod +x "$DEST/$f"
done
echo "Engine -> $DEST (can: bash curl python3 jq)"

if [ -f "$DEST/config" ]; then
  echo "CONFIG_EXISTS: giu nguyen $DEST/config (khong ghi de)"
elif [ -f "$SRC_DIR/config" ]; then
  # Ban ca nhan: zip co dong goi san config -> cai luon (CHI dung cho may cua chinh chu)
  cp "$SRC_DIR/config" "$DEST/config"
  chmod 600 "$DEST/config"
  echo "CONFIG_INSTALLED: da cai config dong goi san vao $DEST/config"
else
  cat > "$DEST/config" <<'EOF'
# =====================================================
# Config cho skill "report-be" (Daily Report cuoi ngay)
# File nay chua SECRET — KHONG commit, giu chmod 600.
# =====================================================

# --- xperc (api2.xperc.com) ---
# JWT Bearer goi API xperc (het han ~7 ngay).
# Cap nhat: bash ~/.claude/report-be/daily-report.sh set-jwt <JWT_MOI>
XPERC_JWT=
# userId cua BAN tren xperc
XPERC_USER_ID=
# Prefix link task hien thi trong report
XPERC_TASK_URL_PREFIX=https://xperc.xcorp.app/en/task-mgmt/tasks/

# --- GitLab ---
GITLAB_HOST=https://gitlab.com
# GitLab user id cua BAN (author cua MR)
GITLAB_AUTHOR_ID=
# Token mac dinh cho cac repo khong khai bao token rieng
# Cap nhat: bash ~/.claude/report-be/daily-report.sh set-token <glpat>
GITLAB_TOKEN=
# Danh sach repo lay MR — moi dong 1 repo:
#   GITLAB_REPO=<group/project>                  (dung GITLAB_TOKEN mac dinh)
#   GITLAB_REPO=<group/project>|<token-rieng>    (dung token rieng cho repo nay)
GITLAB_REPO=xperc-internal/xcorp-backend
EOF
  chmod 600 "$DEST/config"
  echo "CONFIG_CREATED: $DEST/config"
  echo "=> Hay dien: XPERC_JWT, XPERC_USER_ID, GITLAB_AUTHOR_ID, GITLAB_TOKEN, GITLAB_REPO"
fi

echo "OK_INSTALLED"
