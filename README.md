# Muse

只服务 muse.ai 的 iPhone 单站点浏览器。

## 特性

- 启动直接进入 muse.ai，没有地址栏和标签页
- 登录态持久保存，重启 App 不用重新登录
- 外链默认拦截：可取消、用 Safari 打开，或临时留在 App 内
- 支持语音/相机权限（Muse 语音对话）、文件上传、下载到「文件」App
- 底部工具栏：后退、前进、首页、刷新、更多
- 兼容处理：iOS 16 状态栏常显、屏蔽 App 切换器缩略图内容

## 构建

```bash
xcodegen generate
xcodebuild -project MuseBrowser.xcodeproj -scheme MuseBrowser \
  -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO build
```

GitHub Actions 会自动打无签名 IPA，用 TrollStore 安装。
