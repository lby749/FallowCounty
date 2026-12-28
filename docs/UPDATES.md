# 弗洛县 Windows 更新

把 [正式发行包](https://github.com/lby749/FallowCounty/releases/latest) 解压到有写权限的文件夹，保留 FallowCounty.exe 文件名。0.5.4 及以前的客户端需先手动安装一次。源码运行、旧版备份和测试进程不自动联网。

- 开启自动更新后，游戏启动时检查。上次检查未满 24 小时会跳过。游戏过程中没有定时轮询。
- 主菜单左下角的「检查更新」可手动触发，忽略时间限制。发现新版后会下载，正常退出时安装，下次启动生效。手动检查也会重置 24 小时计时。
- 设置可关闭自动更新或关闭优先镜像。自动检查使用 jsDelivr，手动检查和程序下载优先使用 gh-proxy.com。请求失败或文件校验不通过会改用 GitHub 原站。镜像可能有缓存延迟，急需新版可在设置中关闭优先镜像再手动检查。
- 只请求公开版本清单和程序。网络服务可见普通 HTTPS 请求信息，游戏不上传存档或账号。下载单独的自包含 EXE，附带的文档和图鉴可从新版 ZIP 取得。
- 更新清单由发布端用 RSA-3072 和 SHA-256 签名。程序内置公钥，按版本、文件大小和哈希校验，只接受更高版本。使用同目录临时文件，退出后保留 FallowCounty.previous.exe，存档不参与替换。如果中途断电，关闭游戏，保留副本并把上一版恢复为 FallowCounty.exe。只读目录请手动解压。建议预留 1 GB 空间。

## 发布者流程

Windows 发布机需有 Git、GitHub CLI、Python、cryptography 和 pywin32。首次创建独立发行渠道前替换仓库地址、新建自己的密钥并重新编译。原渠道公钥在 src/core/release_key.gd。私钥由 Windows 当前用户的 DPAPI 保护，不能从仓库恢复。原发布者应安全备份发布环境。不要提交私钥。

1. 递增配置和文档版本，导出并测试自包含 EXE，完成打包。运行 python tools/sign_release.py build/FallowCounty.exe 生成 update.txt。
2. 先提交并推送源码，暂不提交 update.txt。建立对应版本的 GitHub Release，标签使用 v 加三段版本号。上传 FallowCounty.exe、版本 ZIP 和 update.txt。
3. 从公开下载地址验证文件，再提交并推送 update.txt 到 main。这一步让已有客户端看见新版。不要替换已发布版本的文件，修订使用新版本号。
