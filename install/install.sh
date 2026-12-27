#!/bin/sh
# NaiLink 一键安装 / 卸载（ZTE G7615、G7615V2、友华 PT1570-R10-4GE 通用）
# 三台均为 aarch64_cortex-a53 + APK v3，一份包通用，不要按机型拆包。
# 用法: sh install.sh [--replace-daed] | sh install.sh --uninstall
set -eu

VERSION="__VERSION__"
SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)

# 以下路径可用环境变量覆盖（仅供测试 fixture，路由器上不要设置）
BOARD_FILE="${NAILINK_BOARD_FILE:-/tmp/sysinfo/board_name}"
MODEL_FILE="${NAILINK_MODEL_FILE:-/tmp/sysinfo/model}"
BTF_FILE="${NAILINK_BTF_FILE:-/sys/kernel/btf/vmlinux}"
SPACE_PATH="${NAILINK_SPACE_PATH:-/overlay}"
BACKUP_ROOT="${NAILINK_BACKUP_ROOT:-/root}"
UCI_CONFIG="${NAILINK_UCI_CONFIG:-/etc/config/daed}"
DATA_DIR="${NAILINK_DATA_DIR:-/etc/daed}"
INIT_SCRIPT="${NAILINK_INIT_SCRIPT:-/etc/init.d/daed}"
MIN_FREE_MB="${NAILINK_MIN_FREE_MB:-150}"

say() { printf '%s\n' "$*"; }
warn() { printf '警告: %s\n' "$*" >&2; }
die() { printf '错误: %s\n' "$*" >&2; exit 1; }

MODE=install
REPLACE_DAED=0
for arg in "$@"; do
  case "$arg" in
    --uninstall) MODE=uninstall ;;
    --replace-daed) REPLACE_DAED=1 ;;
    -h|--help)
      say "用法: sh install.sh [--replace-daed]    安装/更新 NaiLink $VERSION"
      say "      sh install.sh --uninstall        卸载（先备份配置）"
      exit 0 ;;
    *) die "未知参数: $arg（可用 --replace-daed / --uninstall）" ;;
  esac
done

[ "$(id -u)" = "0" ] || die "请用 root 登录路由器后运行（SSH 里执行 sh install.sh）"
command -v apk >/dev/null 2>&1 || die "没找到 apk 命令：这台固件太旧（opkg 时代）或不是 OpenWrt 25.12 系 APK v3 固件，本包不能装。请先刷带 apk 的新固件（ZTE 用 ZWRT、PT1570 用 ImmortalWrt/taurus 版）。"

backup_config() {
  stamp=$(date +%Y%m%d-%H%M%S)
  dest="$BACKUP_ROOT/nailink-backup-$stamp"
  found=0
  for src in "$UCI_CONFIG" "$DATA_DIR"; do
    if [ -e "$src" ]; then
      mkdir -p "$dest"
      cp -a "$src" "$dest/" 2>/dev/null || warn "备份 $src 失败，请手动备份"
      found=1
    fi
  done
  if [ "$found" = "1" ]; then
    say "已有配置已备份到 $dest"
  else
    say "未发现已有 daed/NaiLink 配置，跳过备份"
  fi
}

if [ "$MODE" = "uninstall" ]; then
  backup_config
  if [ -x "$INIT_SCRIPT" ]; then
    "$INIT_SCRIPT" stop 2>/dev/null || true
    "$INIT_SCRIPT" disable 2>/dev/null || true
  fi
  say "正在卸载 luci-app-daed-router 和 daed-router ..."
  apk del luci-app-daed-router daed-router || die "apk del 失败，看上面的报错；可手动执行: apk del luci-app-daed-router daed-router"
  say "卸载完成。配置备份保留在 $BACKUP_ROOT/nailink-backup-* ，节点数据目录 $DATA_DIR 如仍存在可手动删除。"
  exit 0
fi

# --- 机型识别（认不准只警告，不阻断） ---
board=""
[ -r "$BOARD_FILE" ] && board=$(cat "$BOARD_FILE" 2>/dev/null || true)
model=""
[ -r "$MODEL_FILE" ] && model=$(cat "$MODEL_FILE" 2>/dev/null || true)
case "$board" in
  *g7615v2*|*G7615V2*) say "机型: ZTE G7615V2 ($board)" ;;
  *g7615*|*G7615*)     say "机型: ZTE G7615 ($board)" ;;
  *pt1570*|*PT1570*)   say "机型: 友华 PT1570-R10-4GE ($board)" ;;
  *)
    warn "没认出机型 board_name='${board:-空}' model='${model:-空}'"
    warn "本包只验证过 G7615 / G7615V2 / PT1570-R10-4GE（aarch64_cortex-a53 + apk）。"
    warn "如果这台不是这三台、或架构不是 aarch64_cortex-a53，请 Ctrl+C 中止；确认无误可继续，5 秒后自动继续..."
    sleep 5 || true
    ;;
esac

# --- BTF 预检（dae 内核需要；sing-box/mihomo 不需要，不阻断） ---
if [ -e "$BTF_FILE" ]; then
  say "BTF: 已检测到 $BTF_FILE，dae 内核可用"
else
  warn "BTF: 没找到 $BTF_FILE —— dae 内核大概率用不了（需要内核 BTF/eBPF）。"
  warn "     处理办法三选一：1) 在面板里选 sing-box 或 mihomo 内核（不需要 BTF）；"
  warn "     2) 刷带 BTF 的固件（PT1570 daed 版、ZTE honk 版有 BTF；ZTE PassWall2 版没加）；"
  warn "     3) 先装上再看面板的兼容性检查结果。安装继续，不阻断。"
fi

# --- 空间预检（本体约 52-57MiB，另需依赖/规则/备份） ---
space_dir="$SPACE_PATH"
[ -d "$space_dir" ] || space_dir="/"
free_kb=$(df -Pk "$space_dir" 2>/dev/null | awk 'NR==2 {print $4}')
case "$free_kb" in
  ''|*[!0-9]*) warn "读不到 $space_dir 可用空间，跳过空间检查，请自己确认至少留 ${MIN_FREE_MB}MB" ;;
  *)
    free_mb=$((free_kb / 1024))
    say "可用空间: $space_dir 还剩 ${free_mb}MB（要求至少 ${MIN_FREE_MB}MB）"
    [ "$free_mb" -ge "$MIN_FREE_MB" ] || die "空间不足：只剩 ${free_mb}MB。先删旧插件/日志腾空间，或扩容 overlay 后再装。"
    ;;
esac

# --- 与旧 daed 包冲突预检（上游 Makefile CONFLICTS:=daed / luci-app-daed） ---
conflict=""
for pkg in daed luci-app-daed; do
  if apk info -e "$pkg" >/dev/null 2>&1; then
    conflict="$conflict $pkg"
  fi
done
if [ -n "$conflict" ]; then
  if [ "$REPLACE_DAED" = "1" ]; then
    say "检测到旧包:$conflict ，按 --replace-daed 先卸载（配置会先备份）"
    backup_config
    # shellcheck disable=SC2086
    apk del $conflict || die "卸载旧 daed 失败，看上面报错"
  else
    die "检测到已装旧 daed 包:$conflict ，与 NaiLink 冲突（PT1570 daed 版固件自带）。确认要换成 NaiLink 就重跑: sh install.sh --replace-daed（会先备份配置）；不想换就不要装本包。"
  fi
fi

# --- 找包文件（glob 兜底，pipefail 安全） ---
router_apk=""
luci_apk=""
for f in "$SCRIPT_DIR"/daed-router-*.apk; do
  [ -e "$f" ] || continue
  case "$f" in *aarch64_cortex-a53*) router_apk="$f" ;; esac
done
for f in "$SCRIPT_DIR"/luci-app-daed-router-*.apk; do
  [ -e "$f" ] || continue
  luci_apk="$f"
done
[ -n "$router_apk" ] || die "在 $SCRIPT_DIR 没找到 daed-router-*-aarch64_cortex-a53.apk，安装包不完整，请重新下载解压"
[ -n "$luci_apk" ] || die "在 $SCRIPT_DIR 没找到 luci-app-daed-router-*.apk，安装包不完整，请重新下载解压"
say "安装包: $(basename "$router_apk") + $(basename "$luci_apk")"

backup_config

# --- 安装：先直装，依赖缺失则 apk update 后重试一次 ---
install_pkgs() {
  apk add --allow-untrusted "$router_apk" "$luci_apk"
}
if ! install_pkgs; then
  warn "第一次安装失败，可能是依赖没下全。正在 apk update 后重试一次..."
  apk update || warn "apk update 也失败了（路由器能否联网/DNS 正常？软件源是否与固件版本匹配？）"
  if ! install_pkgs; then
    cat >&2 <<'EOF'
错误: 安装仍失败。常见原因和处理:
  1) 缺依赖包（报错里 unsatisfied / requires 后面的名字）：确认路由器能联网、
     /etc/apk/repositories 指向与当前固件同版本软件源，再 apk update && apk add <缺的包>
     本包依赖: ca-bundle jshn jsonfilter uclient-fetch kmod-sched-core kmod-sched-bpf
               kmod-veth v2ray-geoip v2ray-geosite luci-base rpcd
     注意 kmod-* 必须与当前内核版本严格匹配，换过内核/固件混源会装不上。
  2) 架构不符（incompatible / arch）：本包只适用于 aarch64_cortex-a53。
  3) 与已装包冲突：先 apk del 冲突的旧包再重跑本脚本。
EOF
    exit 1
  fi
fi
say "apk 安装完成"

# --- 启用服务（上游默认 enabled=0，不开 uci 开关 init 会直接退出） ---
if command -v uci >/dev/null 2>&1; then
  uci set daed.main.enabled='1' 2>/dev/null || warn "uci set daed.main.enabled 失败，请在 LuCI 里手动启用"
  uci commit daed 2>/dev/null || true
fi
if [ -x "$INIT_SCRIPT" ]; then
  "$INIT_SCRIPT" enable 2>/dev/null || warn "服务 enable 失败"
  if "$INIT_SCRIPT" restart; then
    say "服务 daed 已启用并启动"
  else
    warn "服务启动失败（多半是 BTF/兼容性检查没过）。看日志: logread | grep -i daed"
    warn "也可以先打开 LuCI 服务 -> NaiLink 看兼容性提示，改选 sing-box/mihomo 内核。"
  fi
else
  warn "没找到 $INIT_SCRIPT，服务没启用；请检查 daed-router 是否装成功: apk info -e daed-router"
fi

cat <<EOF

安装完成: NaiLink $VERSION
  入口: LuCI 后台 -> 服务 -> NaiLink（沿用 LuCI 登录，无需另设账户）
  首次使用: 先导入节点/订阅、加入群组，再点应用配置；没配节点前不要开代理接管。
  内核选择: 有 BTF 可用 dae；无 BTF 请在面板选 sing-box / mihomo。
  可选内核归档在本目录 cores/ 下（sing-box/mihomo），面板按需下载时也可离线参考。
  卸载: sh install.sh --uninstall
EOF
