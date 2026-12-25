import '../../domain/chat/entities/chat_message.dart';
import '../../domain/chat/entities/chat_turn.dart';
import '../../domain/ledger/entities/ledger_transaction.dart';

class ChatReply {
  const ChatReply._();

  static String safe(
    String raw, {
    required bool mutated,
    ChatPendingAction? pending,
    LedgerTransaction? recorded,
  }) {
    final plain = plainText(raw);
    if (!mutated &&
        pending == null &&
        recorded == null &&
        claimsCompletedWrite(plain)) {
      return '这次没有真正写入账本。请再说一次要做的操作。';
    }
    return plain.isEmpty ? '已根据账本处理完成。' : plain;
  }

  static bool claimsCompletedWrite(String reply) {
    return RegExp(
      r'已(经)?(记好|记入|新增|添加|删除|改名|改为|修改|恢复|设置|丢弃|确认入账|排序|调整顺序)',
    ).hasMatch(reply);
  }

  static String plainText(String raw) {
    final lines = raw
        .replaceAll('**', '')
        .replaceAll('__', '')
        .replaceAll('`', '')
        .split('\n')
        .map((line) {
          var text = line.trimRight();
          text = text.replaceFirst(RegExp(r'^#{1,6}\s*'), '');
          text = text.replaceFirst(RegExp(r'^[-*]\s+'), '');
          text = text.replaceFirst(RegExp(r'^\d+\.\s+'), '');
          return text;
        })
        .where((line) {
          final text = line.trim();
          return !text.startsWith('[内部') &&
              !text.startsWith('本地计算结果') &&
              !text.startsWith('本地资产') &&
              !text.startsWith('本地预算') &&
              !text.startsWith('本地对比') &&
              !text.startsWith('本地分析') &&
              !text.startsWith('本地年度账单') &&
              !text.startsWith('本地草稿') &&
              !text.startsWith('已处理账单') &&
              !text.startsWith('待用户确认');
        });
    return lines.join('\n').trim();
  }

  static ChatMessage historyForModel(ChatMessage item) {
    if (item.role != ChatRole.assistant || item.turn == null) {
      return item;
    }
    return ChatMessage(role: ChatRole.assistant, content: historyText(item));
  }

  static String historyText(ChatMessage item) {
    final turn = item.turn!;
    final buffer = StringBuffer(item.content);
    if (turn.query != null) {
      final query = turn.query!;
      buffer
        ..writeln()
        ..write(
          '[内部，不要复述] 本地计算结果：${query.title} 收入 ${query.income.formatYuan()} 支出 ${query.expense.formatYuan()} 结余 ${query.balance.formatYuan()}',
        );
    }
    if (turn.assets != null) {
      buffer
        ..writeln()
        ..write('[内部，不要复述] 本地资产合计：${turn.assets!.total.formatYuan()}');
    }
    if (turn.budget != null) {
      buffer
        ..writeln()
        ..write(
          '[内部，不要复述] 本地预算：预算 ${turn.budget!.budget.formatYuan()} 已花 ${turn.budget!.spent.formatYuan()} 剩余 ${turn.budget!.remaining.formatYuan()}',
        );
    }
    if (turn.recorded != null) {
      buffer
        ..writeln()
        ..write(
          '[内部，不要复述] 已处理账单：${turn.recorded!.merchant} ${turn.recorded!.amount.formatYuan()}',
        );
    }
    if (turn.compare != null) {
      final compare = turn.compare!;
      buffer
        ..writeln()
        ..write(
          '[内部，不要复述] 本地对比：${compare.currentTitle} 支出 ${compare.currentExpense.formatYuan()}，${compare.previousTitle} 支出 ${compare.previousExpense.formatYuan()}，差额 ${compare.expenseDelta.formatYuan()}',
        );
    }
    if (turn.analysis != null) {
      buffer
        ..writeln()
        ..write('[内部，不要复述] 本地分析：${turn.analysis!.title}');
    }
    if (turn.annualBill != null) {
      final bill = turn.annualBill!;
      buffer
        ..writeln()
        ..write(
          '[内部，不要复述] 本地年度账单：${bill.year}年 收入 ${bill.income.formatYuan()} 支出 ${bill.expense.formatYuan()} 结余 ${bill.balance.formatYuan()}',
        );
    }
    if (turn.pending != null) {
      buffer
        ..writeln()
        ..write(
          '[内部，不要复述] 待用户确认：${turn.pending!.title} ${turn.pending!.detail}',
        );
    }
    return buffer.toString();
  }
}
