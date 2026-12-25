# 记账

本地记账应用，支持 Android 和 iOS。先把每天的收支记下来，并自动计算总账。日常尽量不用逐条手填：付款后截取支付成功页，再从相册识别入账。

账本数据留在本机。Android 和 iOS 可以通过扫码或备份文件互相迁移。

## 当前能力

- 手动记收入、支出
- 从相册选择支付截图，本地 OCR 识别金额、商户和收支方向
- 可选接入兼容 OpenAI 的模型；接入后截图改走模型识别
- 识别确定的记录直接入账，拿不准的进入待确认
- 首页计算今日 / 本月收入、支出、结余和分类合计
- 退款冲减支出，转账不计入收支
- 临时识别图片用完即删，不额外写入账本目录

## 架构

```text
界面层 features / app
    ↓
应用层 application  用例编排
    ↓
领域层 domain        金额、流水、解析、去重、总账
    ↑
基础设施层 infrastructure  SQLite、ML Kit、文件系统
```

依赖只朝内。截图识别、手动记账最终都写入同一本账。

## 本地运行

需要 Flutter。Android 需要 Android SDK 和一台 Android 手机或模拟器；iOS 需要 macOS、Xcode、CocoaPods，以及一台 iPhone 或模拟器。iOS 最低系统版本是 15.5。

```bash
flutter pub get
flutter test
flutter run
```

Windows 上如果 `flutter` 不在 PATH 中，先把 Flutter SDK 的 `bin` 目录加进去。

Android 构建需要 JDK 17。如果本机默认 Java 版本过高，先执行：

```bash
flutter config --jdk-dir <JDK 17 路径>
```

iOS 首次构建前先安装 CocoaPods，然后执行：

```bash
cd ios
pod install
cd ..
flutter run
```

## 使用方式

1. 用微信或支付宝完成付款，停在支付成功页并截屏。
2. 打开本应用，点「识别截图」，从相册选择刚才的截图。
3. 到首页查看总账，到「待确认」处理识别不确定的记录。
4. 长按流水可以删除记错的一笔。
5. 如需模型识别，到「我的 → 模型识别」选择厂商，填写 API Key，获取并选择模型，再打开开关。

系统截屏仍会保存在手机相册里。应用自己不会再存一份长期截图。

Android 可以在应用内下载并安装 GitHub Release 里的 APK。iOS 会打开发布页，通过商店或发布渠道更新。

## 许可

本项目使用 [PolyForm Noncommercial License 1.0.0](https://polyformproject.org/licenses/noncommercial/1.0.0)。允许个人学习、研究和非商业使用，不允许商业使用。完整条款见 [LICENSE](LICENSE)。
