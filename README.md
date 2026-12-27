# nailink-devices-ci

在 GitHub Actions 编译 [jian108/NaiLink](https://github.com/jian108/NaiLink)（daed 二次开发，三内核 dae/sing-box/mihomo），生成 ZTE G7615、G7615V2、友华 PT1570-R10-4GE 三台通用的一键安装包。

三台同为 `aarch64_cortex-a53` + APK v3 固件（ZTE 为 ZWRT/ImmortalWrt 25.12 系，PT1570 为 ImmortalWrt taurus / rtl9617c-openwrt refactor），所以只编一条 arm64 线，不要按机型编三遍。

## 怎么编

Actions → **Build NaiLink for G7615 / G7615V2 / PT1570-R10** → Run workflow：

- `nailink_ref`：NaiLink 分支/tag/SHA，默认 `main`
- `version`：默认 `0.6.98`，prepare 步用上游 `scripts/publish-openwrt.py check-version` 校验，必须与源码 Makefile/install.sh 一致，不一致几分钟内失败
- `publish_release`：默认 true，产 release `nailink-<version>-devices`（重复发布 `--clobber` 覆盖附件）

流程复用上游脚本：web（pnpm 10.24.0 / node 22）→ optional/extra/mihomo core arm64 → runtime arm64（go 1.26.0、clang/llvm/zstd，dae eBPF）→ packages apk-arm64（OpenWrt 25.12.4 SDK，`fetch-openwrt-sdk.py` + `build.py` + `verify-gateway-packages.py`）→ 组装一键包。跳过上游 test/backend/x86 回归省时。

两处对上游的最小适配（prepare 步只读断言 patch 目标存在，实际改动在 cores 之后——上游 `reuse-protocol-extension.py` 会逐字节校验 `build.py`/`sdk-matrix.json` 等源码与已审核归档一致，提前改会报 Extension source changed，run #1 教训）：

1. `openwrt/sdk-matrix.json` 的 apk-arm64 architectures 只留 `aarch64_cortex-a53`（上游默认 9 个 arch 标签重复打包同一二进制）。
2. `openwrt/build.py` 只在 `cpu==x86_64` 时产出 luci 包（noarch 共用一份）；arm64 单线改到 cortex-a53 那轮产出，否则一键包缺 LuCI 面板。

缓存：pnpm（setup-node）、Go（setup-go，`wing/go.sum`）、SDK 压缩包（key 绑 sdk-matrix 里 apk-arm64 的 sha256）。SDK 预编译，无 toolchain 缓存。

## 产物

- `nailink-<version>-zte-g7615-g7615v2-pt1570.tar.gz` — 一键包，内含两个 apk、`cores/` 三个 arm64 可选内核归档、中文 `install.sh`、`README-安装说明.md`、`SHA256SUMS`
- 两个 apk 单独附在 release/artifact 里

一键命令（路由器 SSH，root）：

```sh
cd /tmp && uclient-fetch -O nailink.tar.gz https://github.com/lt8864/nailink-devices-ci/releases/download/nailink-0.6.98-devices/nailink-0.6.98-zte-g7615-g7615v2-pt1570.tar.gz && tar -xzf nailink.tar.gz && cd nailink-0.6.98-devices && sh install.sh
```

## 注意

- **BTF**：dae 内核需要内核 BTF/eBPF。PT1570 daed 版、ZTE honk 版固件有 BTF；ZTE PassWall2 版没加 BTF fragment，无 BTF 时在面板选 sing-box/mihomo（不需要 BTF）。install.sh 会预检并提示，不阻断。
- **冲突**：上游包 `CONFLICTS:=daed / luci-app-daed`，PT1570 daed 版固件自带旧 daed，install.sh 默认停下提示，确认替换用 `sh install.sh --replace-daed`（先备份配置）。
- **空间**：本体约 52–57 MiB，install.sh 要求 overlay 至少剩 150MB。
- **依赖**：ca-bundle、jshn、jsonfilter、uclient-fetch、kmod-sched-core、kmod-sched-bpf、kmod-veth、v2ray-geoip/geosite、luci-base、rpcd；kmod 必须与当前内核严格匹配，软件源与固件同版本。
- 服务默认 `enabled=0`，install.sh 会置 `daed.main.enabled=1` 并 enable+restart；入口 LuCI → 服务 → NaiLink。卸载 `sh install.sh --uninstall`。
