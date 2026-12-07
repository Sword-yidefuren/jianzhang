# 简账

本地优先的中文记账本。打开就能记，月底自然清楚。

当前开发版 **1.6.0** 以 Android 为主要验收端，改为松绿主题、四列分类与可确认的语音输入。安装包在本地 `dist/简账-1.6.0.apk`；下方 GitHub 下载仍为上一公开版本。

## 功能

- **一句话记账**：点底部中间的加号，直接输入「午饭 25 微信」「昨天打车 18.5 支付宝」「工资 12000」，自动解析金额、收支方向、分类、账户和日期；也可以按住麦克风说话（默认请求本机识别，失败时可选择系统识别）。
- **详细记分三步**：先选支出/收入和分类，再用大号数字键盘输金额，最后补账户、日期、商家和备注。
- **官方账单导入**：支持微信支付、支付宝导出的 CSV / Excel（.xlsx）；自动识别表头和编码，按交易单号去重，导入前可预览。
- **自有备份可回导**：设置里导出的「简账 CSV」可以直接重新导入，保留日期、分类、账户、商家、备注和来源。
- **AI 使用分类**：ChatGPT、Claude、DeepSeek、Gemini、API 充值等会自动归入「AI使用」。
- **存钱目标**：设置本月、全年存钱目标，存钱页显示结余、完成进度和差额；可以写一句自己的存钱口号（如「存够钱买手机」）。首页同步显示「已存多少、还差多少」。固定月收入可开启自动计入，也可以手动记。
- **首页即账本**：本月概览、筛选、搜索和账目列表都在首页，不再单独设明细页；搜索支持商家、备注、分类、账户和日期（如 `11月3日`、`昨天`），统计页支持按月、按年查看。
- **本地优先**：SQLite 单文件账本，无账号、无云同步、无埋点；导入的原始文件只在内存解析，不保留副本。
- **深浅外观**：设置页可选浅色、深色或跟随系统；两套主题统一松绿主操作，普通支出用中性色、负结余与错误用暗朱红。
- **响应式界面**：手机四个入口加中间加号，Windows 宽屏侧栏。



## 运行

### Android

下载 [简账-1.5.1.apk](https://github.com/Sword-yidefuren/jianzhang/releases/download/v1.5.1/jianzhang-1.5.1.apk)。当前是 debug 签名，适合自用和测试，不上架应用商店。

### Windows

下载 [简账-1.5.1-windows.zip](https://github.com/Sword-yidefuren/jianzhang/releases/download/v1.5.1/jianzhang-1.5.1-windows.zip)，解压后运行 `jianzhang.exe`。整个目录一起使用，不要只拿 exe。

Windows 首次启动会在 `%APPDATA%\Sword\简账\jianzhang.sqlite` 建账本。如果该目录不可写，会自动退到 exe 同级的 `jianzhang-data\jianzhang.sqlite`。

## 账单导入

1. 微信：我 → 服务 → 钱包 → 账单 → 常见问题 → 下载账单 → 用于个人对账；账单是加密 ZIP，先用邮件里的解压码解压。
2. 支付宝：我的 → 账单 → 右上角更多 → 开具交易流水证明；或在电脑端下载余额收支明细。
3. 得到 CSV 或 .xlsx 后，在「设置 → 导入微信 / 支付宝账单」选择文件，确认预览，再导入。

不要直接把微信的加密 ZIP 拖进来；App 只接收解压后的 CSV、TXT 或 .xlsx。旧版二进制 `.xls` 不支持，请在 Excel/WPS 里另存为 `.xlsx` 或 CSV。

简账自己在设置里导出的 CSV 也可以直接选入导入页，用于换机或恢复。

![Excel 账单导入预览](docs/images/android-xlsx.png)

## 存钱与固定收入

- 存钱页的「本月已存」就是首页的结余（本月收入减支出），没有另存一笔虚拟账。
- 目标在存钱页设置，分本月和全年；正结余用松绿，负结余用暗朱红与警示图标提醒。
- 存钱页顶部可以写一句口号，比如「存够钱买手机」；不写也可以。
- 设置 → 固定月收入：开启后每月 1 号自动生成一笔「工资」收入，金额可改；关闭后不再新增，已生成的不删除。
- 如果习惯手动记收入，保持关闭即可，正常用一句话或详细记账输入。

## 语音记账

- 空输入框短按打开键盘、长按说话；已有文字保留选择/复制/粘贴。麦克风支持按住说话、松开结束，也可轻点开始/再点结束；上滑取消。面板可切换「一句话」和「详细记」。
- 默认请求本机识别，能否真正离线取决于设备服务。用户明确同意后才使用可能联网的系统识别，当前应用会话记住选择，并提供切回本机。
- 启动先显示准备状态，再调用语音服务；准备时松手会取消，关闭面板后不接受旧结果。系统服务的冷启动耗时需要真机测量，不能保证完全无停顿。
- 语音文字先供核对，不自动保存；金额、分类、账户、日期和备注可修改，默认账户/日期会标注。支持“二十五块五”等常见口语金额，多个金额不再静默选最大值。
- 只有语音功能可能联网，其他记账、导入、统计、存钱功能都可以离线使用；说话内容不会进入账本，只有最终文字会参与解析。

## 详细记

加号面板里选「详细记」：

1. 选支出/收入，再点分类，自动进入下一步。
2. 用大号数字键盘输金额，点确定。
3. 补账户、日期、商家、备注；默认值已经填好，点保存才落库。

编辑已有账目仍直接打开完整表单，不走分步。

## 外观

- 设置 → 外观：浅色 / 深色 / 跟随系统。
- 选择会保存在本地，下次启动继续使用；跟随系统时响应系统深浅色变化。
- 深色不是简单反色：背景、卡片、输入框、图表、状态栏都单独配色。

## 数据

- 金额一律以整数分存储，避免浮点误差。
- Android：`/data/user/0/com.sword.jianzhang/files/jianzhang.sqlite`
- Windows：`%APPDATA%\Sword\简账\jianzhang.sqlite`，或便携回退路径
- 设置页可导出 CSV（带 BOM，Excel 直接打开），也可清空全部账目。

## 架构

```mermaid
flowchart LR
  UI[Flutter UI<br/>页面 / 组件 / 主题] --> Controller[LedgerController<br/>选中月份 / 设置]
  Controller --> Store[LedgerStore<br/>SQLite 事务 / 去重]
  Store --> DB[(jianzhang.sqlite<br/>entries + settings)]
  File[微信/支付宝/简账 CSV/XLSX] --> Importer[BillImporter<br/>表头识别 / 编码 / 分类]
  Importer --> Plan[导入预览 / 去重计划]
  Plan --> Store
  Voice[一句话输入<br/>键盘 / 语音] --> Parser[QuickParser<br/>金额 / 日期 / 分类]
  Parser --> Controller
```

- 图层不依赖网络；只有语音兜底需要联网。
- 导入先解析成内存列表，预览确认后才写库；写入使用事务。

## 隐私边界

- 账目、设置只存在本机 SQLite；没有账号、云同步、埋点或广告 SDK。
- 导入的原始 CSV/Excel 只在内存解析，不保留副本。
- 语音默认走设备离线识别；设备没有离线中文包时，只有用户主动点「用系统识别」才会联网。
- 剪贴板、通知、无障碍服务都不读取。

## 已知限制

- `.xls` 旧格式不支持，需要另存为 `.xlsx` 或 CSV。
- 没有加密数据库；设备被解锁后，有 root/调试权限的人可以读到 SQLite。
- 分类是关键词规则，不是模型；导入后仍建议抽查。
- 去重依赖来源 + 交易单号；原始账单没有单号时只能按内容生成稳定 ID。
- 语音识别质量取决于系统/离线语音包，App 不保存音频。
- Windows 构建路径必须是纯 ASCII。

## 开发

```bash
flutter pub get
flutter test
dart analyze --fatal-infos
flutter run
```

CI 在 `.github/workflows/ci.yml`，每次 push 和 PR 跑 `dart analyze --fatal-infos` + `flutter test`；不跑 Windows/Android 打包。

构建：

```bash
flutter build apk --release
flutter build windows --release
```

### 本机构建注意

1. Windows 构建必须放在 **纯 ASCII 路径**。中文路径会触发 CMake/MSBuild 的 `Unable to read file ... app.dill`。
2. `package:sqlite3` 默认从 GitHub 下载预编译库；当前网络下会失败。项目已内置 SQLite 3.54.1 amalgamation：
   ```yaml
   hooks:
     user_defines:
       sqlite3:
         source: source
         path: third_party/sqlite3/sqlite3.c
   ```
   不要删除这段配置。
3. Windows 窗口标题在 `windows/runner/main.cpp` 里用 Unicode 转义 `L"\u7B80\u8D26"`，不要改回中文字面量，否则 MSVC 代码页报错。
4. 图标由 `python tools/generate_icon.py` 生成，依赖 Pillow 和微软雅黑字体。

## 目录

- `lib/domain/`：一句话解析、分类、账单导入
- `lib/data/`：SQLite 存储与数据模型
- `lib/state/`：页面共享状态
- `lib/ui/`：主题、页面、组件、编辑面板
- `docs/可行性说明.md`：为什么不做实时同步
- `docs/产品与交互.md`：信息架构、字段映射、验收标准
- `docs/验收清单.md`：本轮实际验证结果
