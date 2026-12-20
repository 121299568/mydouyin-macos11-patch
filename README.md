# MyDouyin macOS 11 Compatibility Patch

让 MyDouyin v0.3.24 能在 macOS 11 Big Sur 上运行的补丁。

## 背景

MyDouyin 的 macOS 构建从早期版本起就要求 macOS 13 Ventura+。在 macOS 11 上直接启动会报 dyld: Symbol not found: _SecTrustCopyCertificateChain。

这是两道门槛叠加的结果：Info.plist 里 LSMinimumSystemVersion = 13.0 可以改 plist 绕过；但二进制在运行时用 dlopen + dlsym 查找 macOS 12 才引入的 SecTrustCopyCertificateChain，光改 plist 没用，必须补符号。

## 方案

- mydouyin_shim.c：用旧版公开 Security API 重建证书链，补出 SecTrustCopyCertificateChain；同时拦截 dlopen，把 Go 运行时对 Security.framework 的请求重定向到补丁库。
- install.sh：全流程自动化——降版本门槛、重签名、编译补丁库、装启动器。
- 启动器通过 DYLD_INSERT_LIBRARIES + DYLD_FORCE_FLAT_NAMESPACE=1 注入补丁。

## 用法

下载官方 dmg（Intel 版），打补丁并安装，然后启动：

curl -fL -o mydouyin-0.3.24-amd64.dmg https://dl.imclawd.tech/mydouyin/mydouyin-0.3.24-amd64.dmg
chmod +x install.sh && ./install.sh mydouyin-0.3.24-amd64.dmg
open /Applications/MyDouyin.app

## 验证结果

在 MacBookPro11,3 / macOS 11.7.10 / Intel i7-4870HQ 上实测：应用正常启动、界面完整渲染、进程稳定常驻。

## 已知限制

- 启动时会有 Metal 着色器警告（shader 编译目标 macOS 12），系统自动回退 CPU 绘制，功能正常但图形加速受限。
- 不要点应用内置更新：升级会覆盖启动器和补丁库，导致再次无法启动。新版本出来后重新跑一遍 install.sh。
- 这是非官方兼容性 hack，上游不承诺支持 macOS 11，稳定性以实测为准。

## License

MIT
