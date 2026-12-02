# myPaste(显示名:Paste)

自用本地剪贴板历史工具(macOS 菜单栏常驻),Paste(pasteapp.io)的免费本地替代。参考了 Maccy 的思路,代码全部手写。

**用户可见的 App 名为「Paste」**(CFBundleDisplayName);项目/仓库/target/bundle id 保持 myPaste / com.lzhmini.mypaste 不变——改 bundle id 会导致辅助功能授权与已存数据失效,不值得。注意:/Applications 里若还装着破解版 Paste 会与本品撞名,先卸载它。

**特点:免费、无订阅、无账号、零网络请求,数据全部留在本机。**

## 功能

- 菜单栏常驻(无 Dock 图标),后台轮询剪贴板,记录:
  - 纯文本(自动识别 http/https 链接)
  - 图片(存为文件,列表显示缩略图)
  - 文件路径(记录路径列表)
- 全局快捷键 **⌘⇧V** 唤出历史面板(可自定义;Carbon 实现,无需辅助功能权限)
- 面板为 Paste 式底部横向条带:上方搜索框,下方左右滚动的卡片条目;面板占满屏幕整宽、贴左贴底,高度约为屏幕 35%(360~400pt)
- 每张卡片顶部显示**来源 App(图标+名称)和相对复制时间**(刚刚 / N分钟前 / 昨天 HH:mm …);从 myPaste 自己粘贴的内容不记来源
- 面板内:**←→ 移动高亮**(↑↓ 翻页)、打字即搜索、↩ 粘贴到前台 App、双击条目粘贴、Esc 关闭
- 右键菜单:粘贴 / 置顶(置顶不参与上限清理)/ 删除
- 历史上限默认 500 条,超出自动清理最旧的未置顶记录(图片文件一并删除),可在设置中调整
- 开机自启(SMAppService)
- 相同内容去重:再次复制只把它顶到最前
- 自动跳过密码管理器标记的隐藏内容(`org.nspasteboard.ConcealedType`)

## 构建

依赖:macOS 13+,Swift 工具链(本机 Command Line Tools 即可,无需完整 Xcode)。

```bash
# 跑测试(存储层:增删查、搜索、去重、置顶、上限清理、持久化)
swift run myPasteTestRunner

# 产出 .app(SPM 编译 + 组装 bundle + 固定证书签名)
./scripts/build-app.sh            # 默认 release
./scripts/build-app.sh debug      # 调试版
```

产物在 `build/myPaste.app`。**自己拖到 /Applications(或任意固定位置)后打开** —— 脚本不会碰 /Applications。

### 固定证书签名(重要)

构建脚本会用名为 **myPaste-signer** 的自签名代码签名证书签名,证书存放在专用钥匙串
`~/Library/Keychains/myPaste-signer.keychain-db`(首次构建自动创建,密码保存在
`~/.mypaste-signer-keychain-pass`,仅用于解锁这个钥匙串)。

这样做的目的:**代码指纹(Designated Requirement)锚定在证书而不是每次都变的 cdhash 上,
重建 .app 后辅助功能授权不会失效**。可用 `codesign -d -r- build/myPaste.app` 验证,
应显示 `certificate leaf = H"…"` 而非 `cdhash`。

若证书创建失败,脚本会回退 ad-hoc 签名并打印醒目警告(ad-hoc 签名重建后需重新勾选辅助功能权限)。

## 安装与权限

1. 打开 `build/myPaste.app` 所在 Finder,把 myPaste.app 拖到你想要的位置(建议 /Applications),双击运行。
2. 菜单栏出现 📋 图标即常驻成功。复制几段文字/图片,按 ⌘⇧V 即可看到历史。
3. **自动粘贴需要辅助功能权限**(模拟 ⌘V 所需):
   - 首次按回车粘贴时,若未授权会弹窗引导;
   - 也可在菜单栏 → 设置… → 辅助功能权限 中点"打开系统设置";
   - 路径:系统设置 → 隐私与安全性 → 辅助功能 → 勾选 myPaste,然后重新打开 myPaste。
   - 用固定证书签名后,授权跨重建稳定,**正常情况只需授权一次**(从 ad-hoc 版本升级到
     固定证书签名的第一次仍需重新勾选一次);
   - 未授权时功能不完全丢失:选中条目回车后内容仍在剪贴板,手动 ⌘V 即可。
4. 开机自启:设置… → 登录时自动启动(需以 .app 方式运行;从 build 目录直接双击也行,但移动位置后需重新勾选)。

## 数据位置

- 数据库与图片附件:`~/Library/Application Support/myPaste/`
  - `history.sqlite`(文本与元数据)
  - `attachments/`(图片原图 + 缩略图)
- 设置:`~/Library/Preferences/com.lzhmini.mypaste.plist`(UserDefaults)
- 想彻底重置:退出 myPaste 后删除上述目录即可。

## 断网验证

代码中没有任何网络 API(URLSession/Network.framework 均未使用),断网使用完全正常。

## 项目结构

```
Sources/myPasteCore/        核心逻辑(可独立测试)
  Models.swift              ClipItem / ClipKind
  HistoryStore.swift        SQLite 存储、去重、置顶、上限清理、附件管理
  SQLiteDatabase.swift      极简 SQLite C API 封装
  ClipboardMonitor.swift    changeCount 轮询(0.4s)
  HotkeyManager.swift       Carbon 全局快捷键(无需权限)
  Paster.swift              写回剪贴板 + CGEvent 模拟 ⌘V
  SettingsStore.swift       设置(UserDefaults + SMAppService)
Sources/myPaste/            App 层(AppKit 生命周期 + SwiftUI 视图)
  main.swift                accessory 模式启动
  AppDelegate.swift         菜单栏图标与菜单
  PanelController.swift     历史面板 NSPanel(底部条带定位)、粘贴流程
  PanelViewModel.swift      搜索/选中/键盘导航
  Views/HistoryPanelView    底部横向卡片条带
  Views/SearchFieldView     搜索框 + field editor 命令路由(←→/回车/Esc)
  Views/RowClickHandler     AppKit 单击选中/双击粘贴
  Views/SettingsView 等     设置页
Sources/myPasteTestRunner/  自包含测试运行器(见下)
Tests/myPasteTests/         Swift Testing 版测试(装完整工具链后 swift test 可跑)
scripts/build-app.sh        构建脚本
scripts/ensure-signing-cert.sh  固定签名证书(专用钥匙串)自动创建/解锁
scripts/make-icon.swift    App 图标生成(squircle 蓝色渐变 + 剪贴板堆叠,产出 Resources/AppIcon.icns)
```

## 关于测试的说明

任务原计划用 XCTest,但本机只有 Command Line Tools(没有 Xcode):

- CLT 不带 XCTest 框架(`import XCTest` 直接报 no such module);
- 本机 CLT 的 Swift Testing 运行器也残缺(`_Testing_Foundation` 缺 swiftmodule,SPM 无法执行测试)。

因此提供了两条路:

1. `swift run myPasteTestRunner` —— 自包含测试运行器,覆盖存储层全部核心逻辑(增删查、大小写不敏感搜索、文件类型往返、附件删除、去重置顶、置顶排序、清空保留置顶、上限清理淘汰最旧/不删置顶、持久化),**本机可直接跑,13 个用例全绿**;
2. `Tests/myPasteTests/` 保留了等价的 Swift Testing 测试,装了完整 Xcode 工具链后 `swift test` 可运行。

## 已知限制 / 待办

- ⌘⇧V 与部分 App 的自带"粘贴并匹配样式"冲突时,可在设置里换键;
- 富文本(RTF)按纯文本记录;
- 密码管理器隐藏类型会被跳过,但普通复制的密码同样会被记录(本机单人使用场景);
- 全局快捷键目前不支持 fn 键参与组合。
