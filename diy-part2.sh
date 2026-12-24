#!/bin/bash
#
# diy-part2.sh — TYFZA1 4GE ASIC 定制（分层 Honk 方案）
# 在 feeds install 之后、make defconfig 之前由 GitHub Actions 调用，cwd=源码根。
# 上游 RTL9617c.config 保持不动，本脚本只做幂等调整，便于以后同步上游。
#
# 【重要】本源码树的 scripts/config 是目录（kconfig 源码），不是可执行命令。
# 之前用 `$CFG -e/-d` 的写法会报 "Is a directory" 并静默跳过定制，
# 导致机型未收敛、BBR/Honk 模块未入镜像、haproxy 仍在。
# 因此这里改为直接改写 .config，交给后续 make defconfig 规范化。
#

cfg_set() {
  key="$1"
  val="$2"
  sed -i "/^${key}=/d" .config
  sed -i "/^# ${key} is not set$/d" .config
  if [ "$val" = "y" ]; then
    echo "${key}=y" >> .config
  else
    echo "# ${key} is not set" >> .config
  fi
}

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
  sed -i "/^CONFIG_TARGET_DEVICE_taurus_generic_DEVICE_${d}=/d" .config
  sed -i "/^# CONFIG_TARGET_DEVICE_taurus_generic_DEVICE_${d} is not set$/d" .config
done
# 显式确保目标机型开启：只编这一个，CI 时间最短
cfg_set CONFIG_TARGET_DEVICE_taurus_generic_DEVICE_tianyi_tyfza1_4ge_asic y

# 2) 关闭有明确卸载/替代依据的组件（Honk 已替代旧代理栈；haproxy 已卸载）
cfg_set CONFIG_PACKAGE_haproxy n
cfg_set CONFIG_PACKAGE_luci-app-passwall n
cfg_set CONFIG_PACKAGE_luci-app-ssr-plus n

# 3) Honk/eBPF 数据面：内核自带 BTF + 标准内核模块（随固件内核，避免手编 .ko 失配）
#    BTF 依赖 KERNEL_DEBUG_INFO 且必须关闭 KERNEL_DEBUG_INFO_REDUCED；DWARVES 由构建系统 select。
#    kmod-tcp-bbr：编出 tcp_bbr.ko 并随镜像落盘，开机 AutoProbe 加载，附带 12-tcp-bbr.conf
cfg_set CONFIG_KERNEL_DEBUG_INFO y
cfg_set CONFIG_KERNEL_DEBUG_INFO_REDUCED n
cfg_set CONFIG_KERNEL_DEBUG_INFO_BTF y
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
  cfg_set "CONFIG_PACKAGE_${p}" y
done

# 4) Honk 用户态运行依赖 + 本机实装的顶层工具/数据
#    （honk 本体与 LuCI 不进只读分区：fit/rootfs 已满，刷后用 apk 装到 overlay）
#    注意 vantage 主题的真实包名是 luci-theme-vantage / luci-i18n-vantage-theme-zh-cn
for p in \
  libstdcpp \
  sqlite3-cli \
  coreutils \
  coreutils-stat \
  v2ray-geoip \
  v2ray-geosite \
  luci-theme-vantage \
  luci-i18n-vantage-theme-zh-cn
do
  cfg_set "CONFIG_PACKAGE_${p}" y
done

echo "=== custom diy-part2 applied (single-device 4ge_asic / layered-honk / bbr) ==="
echo "device count: $(grep -cE '^CONFIG_TARGET_DEVICE_[a-z0-9_]+=y' .config)"
grep -E 'CONFIG_TARGET_DEVICE_.*=y|KERNEL_DEBUG_INFO_BTF|PACKAGE_(haproxy|udpxy|msd_lite|rtp2httpd|luci-app-rtl9617c-iptv-v2|kmod-tcp-bbr)' .config || true
