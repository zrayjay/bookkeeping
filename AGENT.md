# AGENT.md

本文件是本仓库的 AI 开发规范。任何 AI 或自动化代理在改代码、跑测试、装包、提交之前，都必须先读完并遵守本文。和 `README.md` 冲突时，以当前代码和本文为准。

## 1. 项目是什么

本地 Flutter 记账应用，包名 `bookkeeping`，应用 ID `com.zrayjay.bookkeeping`。支持 Android 和 iOS。账本留在本机，可通过扫码或备份文件迁移。

当前能力包括：手动记账、截图/拍照识别、系统分享和最新截图识别、可选模型识别、待确认、账单整理、周期账、导入与撤销、分类和支付方式、资产、总预算和分类预算、分析、本地 AI 助手、备份迁移、自动备份、流水导出、版本更新。

技术栈：

- Flutter / Dart
- 状态：`flutter_riverpod`
- 账本：`sqflite`，文件在应用 Documents 目录的 `bookkeeping.db`
- 金额：整数分，使用 `Money`
- 界面文案：中文

## 2. 工作方式

1. 先读相关代码和测试，再改。沿用现有分层、命名和组件，不另起一套架构。
2. 只改完成当前任务所需的文件。不顺手重构、不扩无关范围、不提交密钥。
3. 用户可见文案用中文。对用户说明也用中文。
4. 未明确要求时：不 `commit`，不 `push`，不改 git config，不 force push，不跳过 hook。
5. `todos/`、`assets/tmp_recognition/` 是本地目录，不要提交。
6. 不要把 API Key、证书、备份账本、真实账单截图写进仓库。
7. 发现无关脏文件时不要擅自还原或提交，除非它们是本次改动产生的。`pod install` 若只改了 `ios/Podfile.lock` 且与任务无关，应恢复该文件。

## 3. 架构

依赖只朝内：

```text
界面层 features / app
    ↓
应用层 application     用例编排
    ↓
领域层 domain           金额、流水、解析、去重、总账、策略
    ↑
基础设施层 infrastructure   SQLite、OCR、文件系统、网络
```

约定：

- 业务动作写成 application 层 Command / 用例，例如 `SearchTransactions`、`ConfirmDraft`。界面不直接写 SQL，也不直接拼业务规则。
- 领域规则放 `domain`：校验、匹配、分类、入账策略、导入撤销策略。
- 持久化通过 `LedgerRepository`。生产用 `SqliteLedgerRepository`，测试用 `InMemoryLedgerRepository`。新增仓储方法时，两个实现都要改。
- 依赖装配集中在 `lib/app/di/providers.dart`。
- 平台差异走 `PlatformCapabilities`、`ModelEndpointPolicy`、更新安装适配器。界面不要直接判断 Android / iOS。
- 返回值优先用现有 `Result` / `AppFailure`，不要在领域层抛随意字符串了事。
- 日志用 `AppLog`，不要 `print`。

目录对应：

- `lib/app`：壳、主题、路由级组件、DI
- `lib/features`：页面
- `lib/application`：用例
- `lib/domain`：实体、仓储接口、策略
- `lib/infrastructure`：实现
- `lib/core`：金额、结果、时间、通用组件
- `test`：按同样分层补测试

## 4. 解耦、设计模式、模块化

技术实现必须解耦，优先沿用仓库里已有模式，按模块落地。禁止为了“用上模式”而空造一层，也禁止把规则、存储、平台判断和界面揉进同一个类。

### 4.1 解耦

- 界面只负责展示和交互，通过 Provider 调用用例。页面里不写 SQL、HTTP、文件路径拼装、入账规则。
- 领域层只依赖接口和纯规则，不依赖 Flutter、sqflite、SharedPreferences、平台通道。
- 基础设施实现 `domain` 里的 port，例如 `LedgerRepository`、`TextRecognizer`、`UpdateInstaller`、`ModelSettingsStore`。
- 平台差异停在能力和适配器后面。业务代码问“能不能应用内安装”，不问“是不是 Android”。
- 模块之间通过明确接口协作。`features/ledger` 不要直接依赖 `features/chat` 的内部实现；共用能力下沉到 `domain`、`application`、`app/widgets` 或 `core`。
- 新增外部依赖时，先加 port，再写 adapter，最后在 `providers.dart` 装配。测试替换 fake / in-memory 实现，不打真实网络和真机存储。

### 4.2 优先使用的设计模式

按问题选模式，并与现有代码保持一致：

| 场景 | 模式 | 现有例子 |
| --- | --- | --- |
| 一次业务动作 | Command | `SearchTransactions`、`ConfirmDraft`、`UndoImportBatch` |
| 可替换规则 | Strategy / Policy | `PostingPolicy`、`ImportUndoPolicy`、`CategoryAssignmentPolicy`、`ModelEndpointPolicy` |
| 存储或外部系统可替换 | Repository / Port + Adapter | `LedgerRepository`、`TextRecognizer`、`ModelCatalog` |
| 按平台选实现 | Factory | `DeviceUpdateInstaller.create()` |
| 读取时按平台修正数据 | Decorator | `PlatformAwareModelSettingsStore` |
| 一组批量动作共用入口 | Strategy + Facade | `LedgerBatchAction`、`LedgerBatchCoordinator` |
| 多步界面状态 | 会话对象 | `LedgerQuerySession`、`LedgerSelection` |
| 解析多种来源 | Registry / Chain | `ParserRegistry` |
| 组装依赖 | DI | `lib/app/di/providers.dart` |

使用要求：

- 有分支规则时，先抽 Policy / Strategy，再让 Command 调用。不要在 Widget 或 Repository 里堆 `if`。
- 有第二种实现的可能时，先定 port，再写 adapter。SQLite 与内存仓储必须成对出现。
- 同一流程有多步校验、落库、记日志时，放进一个 Command，由它编排，不让页面逐步调用仓储。
- 页面之间复用的交互做成小组件或 action 对象，不要复制整页逻辑。

### 4.3 模块化

按业务能力拆模块，不按“一个大文件什么都放”扩展：

- 账本：`domain/ledger`、`application/ledger`、`features/ledger`、`features/home`、`features/record`
- 识别：`domain/capture`、`application/capture`、`features/inbox`
- 助手：`domain/chat`、`application/chat`、`features/chat`
- 迁移备份：`domain/migration`、`application/migration`、`features/settings` 下的迁移页
- 更新：`domain/update`、`application/update`、`infrastructure/update`
- 平台：`domain/platform`、`infrastructure/platform`

新增功能时：

1. 先判断属于哪个模块，缺哪一层补哪一层。
2. 一个文件只做一件事。页面、用例、策略、仓储、编解码分开。
3. 模块对外只暴露必要类型。内部 widget、临时状态不要被其他 feature 直接引用。
4. 测试目录跟着模块走：`test/domain`、`test/application`、页面测试放 `test/` 对应页面。
5. 公共 UI 进 `lib/app/widgets` 或 `lib/core/widgets`，不要每个页面复制按钮、弹层、空态。

### 4.4 反例

- 在 `home_page.dart` 里直接查 SQLite 或调用 HTTP。
- 在 `SqliteLedgerRepository` 里写“该不该入账”“能不能撤销导入”。
- 在页面里写 `Platform.isIOS` 决定更新或模型地址。
- 为了一个新按钮，把无关模块的内部类 import 进来。
- 新建 `Manager`、`Helper`、`Utils` 大杂烩，把多个模块的逻辑堆在一起。

## 5. 账本规则

这些规则改功能时必须保持一致：

- 金额以分存储和计算，展示再用元。禁止用 `double` 做账本合计。
- 账单类型：`expense` 支出、`income` 收入、`transfer` 转账、`refund` 退款。
- 收入使用收入分类；支出、转账、退款使用支出分类。收入和支出不能混在一次批量改分类里。
- 转账不计入收入和支出合计，但会改两个账户余额。转账必须有不同的转入账户。
- 退款冲减支出，并增加对应账户余额。
- 查询和月份选择没有写死的下限，最早到第一笔账；最晚今天 / 当前月。首页月份走 `selectedMonthProvider` 和 `clampSelectableMonth`。
- 今天以后的账目不算数：时钟往回拨之后账本里可能留下这样的账。合计（首页本月、分析页年 / 月范围）、账单、可选的年份和周都排除它们，判断统一用 `isAfterToday`。今天之内的账照常算。
- 识别成功且足够确定时直接入账；金额、商户、转账或疑似重复时进入待确认。
- 指纹用于去重。临时识别图片用完删除，不另存长期截图到账本目录。
- 商户分类记忆跳过空商户和 `未填写商户`。
- 导入提交必须原子：`commitImportedBatch`。导入撤销必须原子：`applyImportUndo`。
- 导入撤销时，只要 `updatedAt` 与 `createdAt` 不是同一时刻，就视为用户改过。编辑时若时钟未前进，要把 `updatedAt` 至少加 1 微秒。

## 6. 数据库与兼容

当前 SQLite schema 版本以 `LedgerDatabaseSchema.version` 为准，现在是 6。

改表时必须同时做完这些事：

1. 更新 `lib/infrastructure/persistence/ledger_database_schema.dart` 的 `create`。
2. 把 `version` 加一。
3. 在 `upgrade()` 里按旧版本逐步迁移。
4. 新列必须可空，或带 `DEFAULT`。新表用 `CREATE TABLE IF NOT EXISTS`。
5. 同步改 SQLite 仓储、内存仓储、备份编解码和测试。
6. 读库兼容旧行：新增字段按空值处理，不能假设老数据一定有新列。

禁止：

- 升级时 `DROP` 整库或重建后不回填旧数据。
- 删列、改列名、改类型却不迁移旧数据。
- 只改 `CREATE TABLE`，不写 `onUpgrade`。
- 引入 `sqflite_common_ffi`。本仓库测试走现有内存仓储，不要为了单测再拉原生 sqlite 资源。

覆盖安装必须保留 `bookkeeping.db`。卸载会清空账本，未经用户确认不得卸载真机应用。

备份格式是 `bookkeeping.backup`，当前 version 2。新增字段必须让旧备份仍能恢复；缺字段时给安全默认值。旧 App 读不懂的更高备份版本应明确失败，并提示先升级。

`SharedPreferences`、安全存储、Documents 文件里的配置，新增键可以；改键名必须做迁移。

当前没有数据库降级逻辑。不要假设旧版 App 能打开新版本数据库。

## 7. 界面

- 颜色、字体、间距跟 `AppTheme`，不要在页面里散落一套新色板。
- 提示用 `showAppToast`，确认框和底栏用 `showAppConfirmDialog`、`showAppBottomSheet`、`AppSheetScaffold`。
- 按钮优先用现有 `AppButton`、`AppOverlayButton`。
- 可点击区域至少约 44px。长文案保持单行，必要时省略，不要把按钮撑换行。
- 空态、加载、失败沿用 `EmptyState`、`AppError`、现有 skeleton / loading。
- 首页入口保持现有信息架构：底部「首页 / 分析 / 记账 / 资产 / 我的」。聊天从首页助手头像进入；助手名字在聊天页标题修改。
- 「我的」里不要再加回已经去掉的重复入口。
- 模型识别配置应保持短路径：选厂商、填或粘贴 API Key、保存。已知厂商不强迫用户改接口地址。Ollama 和自定义才突出地址。
- 待确认在多条时应能批量确认或丢弃，同时保留单条修改。

这是手机 App，不是网站。改完界面后，用测试和模拟器验证，不要用浏览器验收。

## 8. 平台

- Android `minSdk` 24。Android 构建需要 JDK 17；本机若默认 Java 更高，按 README 配置 JDK。
- iOS 最低 15.5。中文 OCR 依赖当前 ML Kit 配置，不要随意升级到不再支持中文的版本。
- iOS 公网接口用 HTTPS；局域网 HTTP 仅用于本地模型等明确场景。iPhone 不能把 `127.0.0.1` 或 `10.0.2.2` 当成电脑上的 Ollama。
- Android 可走应用内 APK 更新；iOS 打开更新页，不走 APK 安装。
- 相册、相机、局域网权限失败时，给出可理解的中文说明。
- HEIC / HEIF 先转 JPEG，失败再回退原图。

## 9. 测试与验收

改完至少做：

```bash
flutter analyze
flutter test
```

要求：

- `flutter analyze` 无新增问题。
- 相关单测和页面测试通过。修 bug 时补回归测试。
- 领域规则、迁移、备份、批量操作优先写 application / domain 测试。
- 页面测试覆盖主路径和这次改到的空态、失败态、窄屏。
- 不要为了让测试通过而删断言或放宽业务规则。

本应用用模拟器或真机验收，不用浏览器。顺序：

1. 先 Android 模拟器和 iOS 模拟器。
2. 全部通过后，才考虑真机。
3. 真机只覆盖安装，保留账本。
4. 未经用户明确要求，不要装到无线 iPhone，不要卸载现有真机 App。

验证时走真实操作：打开相关页、完成主流程、看返回和失败提示。不要只截一张图就宣布完成。

## 10. Git

- 先看 `git status`、`git diff`、近期提交说明，再提交。
- 提交说明写原因，风格接近现有英文短句，例如：`Add batch ledger maintenance and simplify model recognition setup.`
- 只提交任务相关文件。不要提交 `todos/`、构建产物、本地截图、密钥。
- 用户没要求时，不要推送，不要合并到 `main`。

## 11. 禁止事项

- 不要把业务规则只写在 Widget 里。
- 不要在新代码里绕过仓储直接 `openDatabase`。
- 不要让界面依赖基础设施实现类，只依赖 Provider、用例和领域类型。
- 不要跨 feature 引用对方的内部页面状态或私有组件。
- 不要用浮点元做存储或合计。
- 不要在升级时清空用户账本。
- 不要为了省事关闭 lint、跳过测试或提交失败的分析。
- 不要引入与当前架构平行的第二套状态管理或数据库方案。
- 不要为了套模式而增加没有替换点、没有规则边界的空抽象。
- 不要在未确认的情况下改应用 ID、签名、许可证或发布渠道。

## 12. 开始一项任务时

1. 读本文。
2. 确认任务属于哪个模块、落在哪一层，以及会不会动账本规则、schema、备份格式。
3. 先定接口和规则，再写实现；能复用现有 Command、Policy、Repository、Adapter 的，不要另起炉灶。
4. 先补或改测试，再改实现。领域和用例测试不依赖真实数据库和网络。
5. 跑 `flutter analyze` 和相关测试，必要时全量 `flutter test`。
6. 界面改动在 Android / iOS 模拟器上核对。
7. 用中文说明改了什么、怎么验证、还有什么限制。
