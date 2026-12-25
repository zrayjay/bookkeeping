import 'package:bookkeeping/core/money/money.dart';
import 'package:bookkeeping/domain/chat/chat_history_codec.dart';
import 'package:bookkeeping/domain/chat/chat_history_limits.dart';
import 'package:bookkeeping/domain/chat/entities/chat_message.dart';
import 'package:bookkeeping/domain/chat/entities/chat_turn.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_enums.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_summary.dart';
import 'package:bookkeeping/domain/ledger/entities/ledger_transaction.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerTransaction _tx(int index) {
  final time = DateTime(2026, 12, 22, 19);
  return LedgerTransaction(
    id: 'tx-$index',
    type: TransactionType.expense,
    amount: Money.fromFen(1000 + index),
    occurredAt: time,
    accountId: 'cash',
    categoryId: 'food',
    merchant: '商户$index',
    note: '备注$index',
    source: EntrySource.manual,
    fingerprint: 'fp-$index',
    createdAt: time,
    updatedAt: time,
  );
}

void main() {
  test('chat history codec keeps compare and pending cards', () {
    final messages = [
      const ChatMessage(role: ChatRole.user, content: '对比一下'),
      ChatMessage(
        role: ChatRole.assistant,
        content: '请确认删除。',
        turn: ChatTurn(
          reply: '请确认删除。',
          compare: const ChatCompareResult(
            currentTitle: '2026年12月收支',
            previousTitle: '2026年11月收支',
            currentExpense: Money.fromFen(3000),
            previousExpense: Money.fromFen(1200),
            currentIncome: Money.fromFen(0),
            previousIncome: Money.fromFen(0),
            expenseDelta: Money.fromFen(1800),
            incomeDelta: Money.fromFen(0),
          ),
          pending: const ChatPendingAction(
            kind: ChatPendingKind.deleteEntry,
            title: '确认删除这笔账单？',
            detail: '面馆 ¥18.50',
            payload: {'id': 'tx-1'},
          ),
        ),
      ),
    ];

    final decoded = ChatHistoryCodec.decode(ChatHistoryCodec.encode(messages));
    expect(decoded, hasLength(2));
    expect(decoded.last.turn?.compare?.expenseDelta.fen, 1800);
    expect(decoded.last.turn?.pending?.payload['id'], 'tx-1');
  });

  test('chat history codec keeps analysis and annual bill cards', () {
    final messages = [
      const ChatMessage(role: ChatRole.user, content: '看看今年'),
      ChatMessage(
        role: ChatRole.assistant,
        content: '已经算好了。',
        turn: ChatTurn(
          reply: '已经算好了。',
          analysis: const ChatAnalysisResult(
            title: '2026年趋势',
            trend: [
              ChatTrendPoint(
                label: '12月',
                income: Money.fromFen(8000),
                expense: Money.fromFen(2500),
              ),
            ],
          ),
          annualBill: const ChatAnnualBillResult(
            year: 2026,
            income: Money.fromFen(8000),
            expense: Money.fromFen(3000),
            balance: Money.fromFen(5000),
            months: [
              ChatAnnualMonth(
                month: 12,
                income: Money.fromFen(8000),
                expense: Money.fromFen(3000),
                balance: Money.fromFen(5000),
              ),
            ],
          ),
        ),
      ),
    ];

    final decoded = ChatHistoryCodec.decode(ChatHistoryCodec.encode(messages));
    expect(decoded.last.turn?.analysis?.trend.single.expense.fen, 2500);
    expect(decoded.last.turn?.annualBill?.balance.fen, 5000);
  });

  test(
    'chat history codec drops images, old messages and extra query rows',
    () {
      final messages = [
        for (var i = 0; i < 70; i++)
          ChatMessage(
            role: i.isEven ? ChatRole.user : ChatRole.assistant,
            content: '消息$i',
            imagePath: i.isEven ? '/tmp/shot-$i.jpg' : null,
            turn: i.isOdd
                ? ChatTurn(
                    reply: '消息$i',
                    query: ChatQueryResult(
                      title: '本月支出',
                      income: Money.zero(),
                      expense: const Money.fromFen(8000),
                      balance: const Money.fromFen(-8000),
                      categories: [
                        for (var c = 0; c < 8; c++)
                          CategorySpend(
                            categoryId: 'c$c',
                            categoryName: '分类$c',
                            amount: Money.fromFen(100 * (c + 1)),
                          ),
                      ],
                      transactions: [for (var t = 0; t < 8; t++) _tx(t)],
                    ),
                  )
                : null,
          ),
      ];

      final bounded = ChatHistoryCodec.bound(messages);
      expect(bounded, hasLength(ChatHistoryLimits.maxMessages));
      expect(bounded.first.content, '消息10');
      expect(bounded.every((item) => item.imagePath == null), isTrue);
      expect(
        bounded.last.turn?.query?.categories,
        hasLength(ChatHistoryLimits.maxCategories),
      );
      expect(
        bounded.last.turn?.query?.transactions,
        hasLength(ChatHistoryLimits.maxTransactions),
      );
      expect(
        ChatHistoryCodec.encodedBytes(bounded),
        lessThanOrEqualTo(ChatHistoryLimits.maxBytes),
      );
    },
  );

  test('restored history expires pending confirmation', () {
    final decoded = ChatHistoryCodec.decode(
      ChatHistoryCodec.encode([
        ChatMessage(
          role: ChatRole.assistant,
          content: '请确认删除。',
          turn: const ChatTurn(
            reply: '请确认删除。',
            pending: ChatPendingAction(
              kind: ChatPendingKind.deleteEntry,
              title: '确认删除这笔账单？',
              detail: '面馆 ¥18.50',
              payload: {'id': 'tx-1'},
            ),
          ),
        ),
      ]),
      expirePending: true,
    );

    expect(decoded.single.turn?.pending, isNull);
  });

  test('model context keeps only the latest short window', () {
    final history = [
      for (var i = 0; i < 24; i++)
        ChatMessage(role: ChatRole.user, content: '问题$i ${'啊' * 80}'),
    ];

    final context = ChatHistoryCodec.modelContext(history);
    expect(
      context.length,
      lessThanOrEqualTo(ChatHistoryLimits.modelContextMessages),
    );
    expect(context.first.content, startsWith('问题8'));
    expect(context.last.content, startsWith('问题23'));
  });
}
