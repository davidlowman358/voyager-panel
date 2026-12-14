#!/usr/bin/env bash
# ============================================================
# 航海家面板 · 上游同步脚本
# 用途：把作者仓库(MHSanaei/3x-ui)的新版本合并到你的白牌 fork
# 用法：在仓库根目录执行  bash sync-upstream.sh
# 环境：Git Bash / Linux / macOS（Windows 请用 Git Bash）
# ============================================================
set -uo pipefail

UPSTREAM_REMOTE="upstream"
UPSTREAM_BRANCH="main"
GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; NC='\033[0m'

log()  { echo -e "${GREEN}[航海家]${NC} $*"; }
warn() { echo -e "${YELLOW}[注意]${NC} $*"; }
err()  { echo -e "${RED}[错误]${NC} $*"; }

cd "$(dirname "$0")"

# 0. 前置检查
command -v git >/dev/null 2>&1 || { err "未找到 git"; exit 1; }
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { err "当前目录不是 git 仓库"; exit 1; }
git config user.name >/dev/null 2>&1 || { err "请先配置 git user.name / user.email"; exit 1; }

# 1. 工作区必须干净（白牌改动要先 commit，才能安全 merge）
if ! git diff-index --quiet HEAD --; then
  err "工作区有未提交的改动。请先 git add && git commit，再运行本脚本。"
  git status --short
  exit 1
fi

# 2. 确保 upstream 远程存在
if ! git remote get-url "$UPSTREAM_REMOTE" >/dev/null 2>&1; then
  warn "未配置 upstream，正在添加..."
  git remote add "$UPSTREAM_REMOTE" https://github.com/MHSanaei/3x-ui.git
fi

# 3. 拉取上游
log "拉取上游最新代码..."
git fetch "$UPSTREAM_REMOTE" "$UPSTREAM_BRANCH" || { err "拉取失败，检查网络"; exit 1; }

# 4. 检查有无新提交
LOCAL=$(git rev-parse HEAD)
REMOTE=$(git rev-parse "$UPSTREAM_REMOTE/$UPSTREAM_BRANCH")
if [ "$LOCAL" = "$REMOTE" ]; then
  log "已是最新，无需更新。"
  exit 0
fi
BEHIND=$(git rev-list --count HEAD.."$UPSTREAM_REMOTE/$UPSTREAM_BRANCH")
log "上游有 $BEHIND 个新提交，开始合并..."

# 5. 合并
if git merge --no-edit "$UPSTREAM_REMOTE/$UPSTREAM_BRANCH"; then
  log "合并成功，无冲突。"
else
  err "合并出现冲突（通常是上游也改了我们白牌化的文件）。"
  echo
  echo "冲突解决步骤："
  echo "  1) git status                    # 看哪些文件冲突"
  echo "  2) 打开冲突文件，保留我们的白牌改动："
  echo "     - 品牌名=航海家，不出现 MHSanaei / 3X-UI"
  echo "     - 无捐赠/文档/版本徽章/赞助组件"
  echo "     - install.sh / update.sh / x-ui.sh / panel.go 的更新地址指向 davidlowman358/voyager-panel"
  echo "     - sponsor.go 的 GetSponsors/GetSponsorLogo 保持短路返回空"
  echo "  3) git add <冲突文件> && git commit"
  echo "  4) 再跑一次本脚本做残留检查"
  exit 2
fi

# 6. 白牌残留检查
log "检查上游是否带回作者痕迹..."
FOUND=0
for kw in "donate.sanaei.dev" "docs.sanaei.dev" "SponsorSlot" "menu.sponsors"; do
  if grep -rql "$kw" frontend/src --include="*.ts" --include="*.tsx" 2>/dev/null; then
    warn "发现残留: $kw"
    FOUND=1
  fi
done
if grep -q "MHSanaei/3x-ui" install.sh update.sh x-ui.sh internal/web/service/panel/panel.go 2>/dev/null; then
  warn "发现更新地址残留: MHSanaei/3x-ui（URL 部分）"
  FOUND=1
fi
if [ "$FOUND" -eq 0 ]; then
  log "白牌检查通过，无残留。"
else
  warn "请按白牌化说明.md 清理残留后再编译发布。"
fi

# 7. 下一步提示
echo
log "同步完成。接下来（编译/打包由 GitHub Actions 自动完成，无需手动）："
echo "  1) 把本目录(3x-ui)的改动同步到可推送目录 voyager-panel-repo："
echo "     cd .. && rsync -a --delete --exclude=.git --exclude=node_modules --exclude=internal/web/dist 3x-ui/ voyager-panel-repo/"
echo "  2) cd voyager-panel-repo && git add -A && git commit -m '同步上游 vX.Y.Z' && git push origin main"
echo "  3) 打新 tag 并推送： git tag -a vX.Y.Z -m '...' && git push origin vX.Y.Z"
echo "     → Actions 自动编译、生成正式版 Release（prerelease=false）"
echo "  4) 服务器执行 x-ui update 即可升级（地址已指向你的仓库）"
