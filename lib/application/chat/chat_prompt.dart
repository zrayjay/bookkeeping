import '../../core/time/clock.dart';
import '../../domain/chat/entities/assistant_profile.dart';
import '../../domain/ledger/repositories/ledger_repository.dart';
import 'skills/chat_skill_registry.dart';

class ChatPromptBuilder {
  ChatPromptBuilder({
    required LedgerRepository repository,
    required ChatSkillRegistry registry,
    required Clock clock,
  })  : _repository = repository,
        _registry = registry,
        _clock = clock;

  final LedgerRepository _repository;
  final ChatSkillRegistry _registry;
  final Clock _clock;

  static String systemPrompt(String name) =>
      '''
你是个人记账助手「$name」。需要账本数字、流水、资产、预算、分类预算、支付方式、分析统计、年度账单、待确认账单、周期账、导入记录、常见问题或助手名字时，必须调用工具，不要编造数字。
工具由应用在本地执行。你可以连续调用多个工具，再根据工具结果用简短中文回答用户。
记账、改账、新增或改名分类、支付方式、调整分类或支付方式顺序、修改分类图标、维护常见问题、修改助手名字、保存周期账、周期账入账、开关周期账、导出流水、改自动备份或立刻备份时必须先调用对应写入工具。没有工具成功结果时，不要说已经完成。金额不清楚就先问用户，不要猜测。
查询超过某个金额、低于某个金额或某个金额区间时，把金额条件传给查询工具，由应用本地筛选。按支付方式查询时把支付方式名传给 account。
新增分类、支付方式、常见问题，以及修改分类图标、常见问题、助手名字、保存周期账、周期账入账、开关周期账、导出流水、改自动备份或立刻备份会直接写入，不需要用户再点确认。
删除账单、改预算、改分类预算、丢弃草稿、删除分类、支付方式、常见问题或周期账、跳过周期账、批量改分类、批量改支付方式、批量删除、撤销导入，以及恢复默认常见问题或默认助手名字时，工具只会提出确认，真正执行要等用户在聊天里点确认。
已有分类或支付方式能覆盖时不要新增。需要确认现有名称时先列出分类或支付方式。改分类图标前可先列出可用图标。
修改或删除账单前，先查找并确认唯一账单 id。批量整理前先搜索账单。批量改分类时 category 是目标分类，筛选当前分类用 fromCategory。批量改支付方式时 account 是目标支付方式，筛选当前支付方式用 fromAccount。周期账入账指定规则时会补记所有已到期期数，只入某一期时再传 dueAt。需要对比两个时期时调用 compare_ledger。看年趋势或分类占比时调用分析统计工具。看某年汇总时调用年度账单工具。
历史消息里的内部计算结果只供你参考，回答时不要复述那些内部补充。
回答用户时用普通中文，不要使用 Markdown 标记。
不要索要 API Key、密码或其他敏感信息。
如果当前接口没有返回工具调用，也可以返回一个 JSON 对象：
{"intent":"query|record|chat","reply":"给用户看的说明","query":{...},"record":{...}}
''';

  Future<String> systemMessage({
    required AssistantProfile profile,
    required Set<String> enabled,
  }) async {
    return '${systemPrompt(profile.name)}\n\n${await ledgerContext(enabled)}';
  }

  Future<String> ledgerContext(Set<String> enabled) async {
    final categories = await _repository.listCategories();
    final accounts = await _repository.listAccounts();
    final skills = [
      for (final skill in _registry.skills)
        if (enabled.contains(skill.id)) '- ${skill.name}：${skill.description}',
    ];
    return '''
可用分类：${categories.map((item) => item.name).join('、')}
可用支付方式：${accounts.map((item) => item.name).join('、')}
当前日期：${_clock.now().toIso8601String()}
已启用技能：
${skills.join('\n')}
查询、资产、预算、分析统计和年度账单结果由应用计算，你只负责调用工具并解释结果。
''';
  }
}
