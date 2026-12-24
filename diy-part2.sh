#!/bin/bash
#
# diy-part2.sh — TYFZA1 4GE ASIC 定制（分层 Honk 方案）
# 在 feeds install 之后、make defconfig 之前由 GitHub Actions 调用，cwd=源码根。
# 上游 RTL9617c.config 保持不动，本脚本只做幂等调整，便于以后同步上游。
#

CFG=./scripts/config

# 1) 机型：只保留 TianYi TYFZA1 4GE ASIC，关闭其余机型
for d in \
  tianyi_tyfca1_2p5g \
  tianyi_tyfza1_2p5g \
  tianyi_tyfza1_2p5g_asic \
  tianyi_tyfza1_4ge \
  youhua_pt1500_h01_2p5g \
  youhua_pt1500_h10_2p5g \
  youhua_pt1570_h10_ct_2p5g \
  youhua_pt1570_h10_cu_2p5g \
  youhua_pt1570_r10_4ge
do
  $CFG -d "CONFIG_TARGET_DEVICE_taurus_generic_DEVICE_${d}"
done
# 显式确保目标机型开启：只编这一个，CI 时间最短
$CFG -e CONFIG_TARGET_DEVICE_taurus_generic_DEVICE_tianyi_tyfza1_4ge_asic

# 2) 关闭有明确卸载/替代依据的组件（Honk 已替代旧代理栈；haproxy 已卸载）
$CFG -d CONFIG_PACKAGE_haproxy
$CFG -d CONFIG_PACKAGE_luci-app-passwall
$CFG -d CONFIG_PACKAGE_luci-app-ssr-plus

# 3) Honk/eBPF 数据面：内核自带 BTF + 标准内核模块（随固件内核，避免手编 .ko 失配）
#    BTF 依赖 KERNEL_DEBUG_INFO 且必须关闭 KERNEL_DEBUG_INFO_REDUCED；DWARVES 由构建系统 select。
#    kmod-tcp-bbr：编出 tcp_bbr.ko 并随镜像落盘，开机 AutoProbe 加载，附带 12-tcp-bbr.conf
$CFG -e CONFIG_KERNEL_DEBUG_INFO
$CFG -d CONFIG_KERNEL_DEBUG_INFO_REDUCED
$CFG -e CONFIG_KERNEL_DEBUG_INFO_BTF
for p in \
  kmod-sched-bpf \
  kmod-veth \
  kmod-nft-queue \
  kmod-nfnetlink-queue \
  kmod-nf-conntrack-netlink \
  kmod-udptunnel4 \
  kmod-udptunnel6 \
  kmod-sched-mqprio \
  kmod-sched-mqprio-common \
  kmod-tcp-bbr
do
  $CFG -e "CONFIG_PACKAGE_${p}"
done

# 4) Honk 用户态运行依赖 + 本机实装的顶层工具/数据
#    （honk 本体与 LuCI 不进只读分区：fit/rootfs 已满，刷后用 apk 装到 overlay）
for p in \
  libstdcpp \
  sqlite3-cli \
  coreutils \
  coreutils-stat \
  v2ray-geoip \
  v2ray-geosite \
  luci-app-vantage \
  luci-i18n-vantage-zh-cn
do
  $CFG -e "CONFIG_PACKAGE_${p}"
done

echo "=== custom diy-part2 applied (single-device 4ge_asic / layered-honk / bbr) ==="
grep -E 'CONFIG_TARGET_DEVICE_.*=y|KERNEL_DEBUG_INFO_BTF|PACKAGE_(haproxy|udpxy|msd_lite|rtp2httpd|luci-app-rtl9617c-iptv-v2|kmod-tcp-bbr)' .config || true
