import 'package:flutter/material.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 120),
      children: const [
        Text('使用说明', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        SizedBox(height: 12),
        Text('1. 付款后截取支付成功页。'),
        SizedBox(height: 8),
        Text('2. 回到本应用，点右下角“识别截图”，从相册选择刚才的截图。'),
        SizedBox(height: 8),
        Text('3. 识别成功会直接入账；拿不准的记录会进入待确认。'),
        SizedBox(height: 8),
        Text('4. 识别过程只在手机本地完成，临时图片用完即删。系统相册里的原截图需要你自己决定是否删除。'),
        SizedBox(height: 20),
        Text('当前版本先做 Android。账本、解析和总账已经按可扩展结构拆开，后续可以再接自动识屏和 iPhone。'),
      ],
    );
  }
}
