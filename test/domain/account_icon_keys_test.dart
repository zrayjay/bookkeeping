import 'package:bookkeeping/domain/ledger/account_icon_keys.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('seeded accounts keep distinct default icons', () {
    expect(defaultIconKeyForAccount('wechat'), 'wechat');
    expect(defaultIconKeyForAccount('alipay'), 'alipay');
    expect(defaultIconKeyForAccount('cash'), 'cash');
    expect(defaultIconKeyForAccount('bank'), 'bank');
  });

  test('infers icons from common payment names', () {
    expect(inferAccountIconKey('信用卡'), 'credit');
    expect(inferAccountIconKey('招行储蓄卡'), 'debit');
    expect(inferAccountIconKey('花呗'), 'huabei');
    expect(inferAccountIconKey('公积金'), 'housing');
    expect(inferAccountIconKey('校园卡'), 'campus');
    expect(defaultIconKeyForAccount(null, name: '饭卡'), 'meal');
    expect(defaultIconKeyForAccount(null, name: '自定义钱包'), 'wallet');
  });

  test('unknown stored keys fall back to id or name', () {
    expect(
      resolvedAccountIconKey(iconKey: '', accountId: 'wechat', name: '微信'),
      'wechat',
    );
    expect(
      resolvedAccountIconKey(iconKey: 'not-an-icon', accountId: 'custom', name: '交通卡'),
      'transit',
    );
    expect(resolveAccountIconKey('信用卡'), 'credit');
    expect(isKnownAccountIcon('wallet'), isTrue);
    expect(isKnownAccountIcon('restaurant'), isFalse);
  });
}
