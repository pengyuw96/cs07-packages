# CS-07 软件包

[下载 APK](packages/aarch64_cortex-a53/) · [构建记录](https://github.com/pengyuw96/cs07-packages/actions/workflows/packages.yml) · [软件包选择](ci/packages.txt)

面向京东云 RE-CS-07 的 ImmortalWrt 用户空间软件包。使用 qualcommax/ipq60xx SDK，在每天北京时间 04:23 检查上游提交，也可以在 Actions 手动运行。构建成功后直接更新仓库里的 APK 和 SHA256SUMS。无需本地编译机，工作流不会刷写路由器。

包含 Vantage 系列、Argon、Bootstrap、Footstrap、Clashoo、MosDNS、AdGuard Home、DDNS-Go、SQM 和 qBittorrent 的 LuCI 界面及可用的简体中文翻译。管理界面需要对应后端，安装前请核对本机依赖。这里不提供内核或 NSS 模块。

流量统计提供 nlbwmon 后端、LuCI 页面、Chart.js 依赖和中文翻译。原生包使用 [CS-07 的 libubox 构建配方](https://github.com/pengyuw96/immortalwrt-jdcloud-cs-07/blob/e4c16c8c787efb2fa81a46d8c510949e80204dd4/package/libs/libubox/Makefile)。发布前校验 aarch64_cortex-a53、libubox20261127、libnl-tiny1 和 kmod-nf-conntrack-netlink。请确认本机已有这些依赖并启用连接跟踪计数。

本仓库 nlbwmon r3 带有[流量统计补丁](ci/101-account-missing-new.patch)。在 CS-07 上观察到连接有字节计数，但没有相应的新建事件。轮询时若该统计项尚不存在且有流量，就补建一次。已有记录仍按字节增量累加。未收到新建事件时，连接数仅作参考。

[源码提交](state/sources.txt)与 [SDK 校验值](state/sdk.sum)随软件包更新。包的许可和版权归各上游项目。SHA256 校验用于检测下载损坏，不能替代可信软件源签名。
