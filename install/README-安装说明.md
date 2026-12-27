# NaiLink __VERSION__ 一键安装说明（G7615 / G7615V2 / PT1570-R10-4GE）

三台都是 `aarch64_cortex-a53` + APK v3 固件，**同一份包通用**，不用分机型下载。

## 一键命令（路由器 SSH，root 执行）

```sh
cd /tmp && uclient-fetch -O nailink.tar.gz https://github.com/lt8864/nailink-devices-ci/releases/download/nailink-__VERSION__-devices/nailink-__VERSION__-zte-g7615-g7615v2-pt1570.tar.gz && tar -xzf nailink.tar.gz && cd nailink-__VERSION__-devices && sh install.sh
```

下载慢或失败时，在电脑上下载 release 里的 tar.gz，上传到路由器 `/tmp` 后：

```sh
cd /tmp && tar -xzf nailink-__VERSION__-zte-g7615-g7615v2-pt1570.tar.gz && cd nailink-__VERSION__-devices && sh install.sh
```

## 包里有什么

- `daed-router-__VERSION__-aarch64_cortex-a53.apk` — 本体（约 52–57 MiB）
- `luci-app-daed-router-__VERSION__.apk` — LuCI 面板（noarch）
- `cores/` — sing-box / sing-box-extra / mihomo 的 arm64 可选内核归档（上游产出，离线备用；面板也能在线下载）
- `install.sh` — 一键安装/卸载脚本
- `SHA256SUMS` — 校验和（`sha256sum -c SHA256SUMS`）

## 安装脚本会做什么

1. 查 root、查 `apk` 命令（没有说明固件太旧，退出并提示）。
2. 读 `/tmp/sysinfo/board_name` 认机型；认不准只警告、等 5 秒可 Ctrl+C，不阻断。
3. 查 `/sys/kernel/btf/vmlinux`：没有 BTF 时明确提示 dae 内核不可用，建议选 sing-box/mihomo 或刷带 BTF 固件（PT1570 daed 版、ZTE honk 版有 BTF；ZTE PassWall2 版没加），不阻断安装。
4. 查 overlay 可用空间，少于 150MB 退出。
5. 查与旧 `daed` / `luci-app-daed` 包冲突（PT1570 daed 版固件自带）：默认停下提示，确认替换重跑 `sh install.sh --replace-daed`。
6. 备份已有 `/etc/config/daed`、`/etc/daed` 到 `/root/nailink-backup-<时间>`。
7. `apk add --allow-untrusted` 两个包；依赖缺失先 `apk update` 重试一次，仍失败打印缺失依赖和处理办法。
8. 置 `daed.main.enabled=1` 并 enable+restart 服务（上游默认 disabled，不开开关服务起不来）。

## 装完

- 入口：LuCI 后台 → **服务 → NaiLink**（沿用 LuCI 登录）。
- 首次：导入节点/订阅 → 加入群组 → 应用配置；没配节点前不要开代理接管。
- 内核：有 BTF 用 dae；无 BTF 在面板选 sing-box / mihomo。
- 卸载：`sh install.sh --uninstall`（先备份配置到 `/root/nailink-backup-*`）。
- 依赖提醒：`kmod-sched-core/kmod-sched-bpf/kmod-veth` 必须与当前内核严格匹配，软件源要与固件同版本；混源装不上先查 `/etc/apk/repositories`。
