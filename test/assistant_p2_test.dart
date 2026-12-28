import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/data/ledger_entry.dart';
import 'package:jianzhang/data/ledger_store.dart';
import 'package:jianzhang/domain/categories.dart';
import 'package:jianzhang/domain/ledger_assistant.dart';
import 'package:jianzhang/state/ledger_controller.dart';

void main() {
  final now = DateTime(2026, 12, 21, 12);

  test('#28 nonEssential 正则精准匹配超额询问，不误伤「买了100元水果超好吃」', () {
    final store = LedgerStore.inMemory();
    final controller = LedgerController(store, now: now);
    addTearDown(store.close);
    addTearDown(controller.dispose);

    controller.setTotalAssets(1000000, asOf: now);
    store.insert(
      LedgerEntry(
        occurredAt: DateTime(2026, 12, 20, 10),
        direction: EntryDirection.expense,
        amountCents: 10000,
        category: '购物',
        account: '微信',
        merchant: '水果',
        note: '',
        source: 'manual',
        createdAt: now,
        updatedAt: now,
      ),
    );
    controller.refresh();

    // 正面：明确询问是否超额应进入 nonEssential 试算
    final ask1 = LedgerAssistant.answer(
      controller: controller,
      rawQuery: '买个50元的东西超非刚需了吗',
      now: now,
    );
    expect(ask1.text, contains('非刚需上限'));

    final ask2 = LedgerAssistant.answer(
      controller: controller,
      rawQuery: '买副299元的耳机超了吗',
      now: now,
    );
    expect(ask2.text, contains('非刚需上限'));

    final ask3 = LedgerAssistant.answer(
      controller: controller,
      rawQuery: '买个100元的杯子会超吗',
      now: now,
    );
    expect(ask3.text, contains('非刚需上限'));

    // 反面：「超好吃」不应误入 nonEssential 试算
    final neg = LedgerAssistant.answer(
      controller: controller,
      rawQuery: '买了100元水果超好吃',
      now: now,
    );
    expect(neg.text, isNot(contains('非刚需上限')));
    expect(neg.scopeLabel, isNot(contains('非刚需')));
  });
}
