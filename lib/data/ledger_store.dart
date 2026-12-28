import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import '../core/dates.dart';
import '../domain/categories.dart';
import 'ledger_entry.dart';
import 'recurring_bill.dart';

class BackupInfo {
  const BackupInfo({
    required this.entryCount,
    required this.hasSettings,
    this.hasRecurring = false,
    required this.first,
    required this.last,
  });

  final int entryCount;
  final bool hasSettings;
  final bool hasRecurring;
  final DateTime? first;
  final DateTime? last;
}

class ImportWriteResult {
  const ImportWriteResult({required this.inserted, required this.duplicates});

  final int inserted;
  final int duplicates;
}

class PeriodExtremes {
  const PeriodExtremes({this.biggestCents, required this.activeDays});

  final int? biggestCents;
  final int activeDays;
}

class LedgerStore {
  LedgerStore._(this._db, {required this.databasePath}) {
    _db.execute('PRAGMA busy_timeout = 5000;');
    _migrate();
  }

  factory LedgerStore.open(String path) {
    final db = sqlite3.open(path);
    try {
      db.execute('PRAGMA journal_mode = WAL;');
    } on SqliteException {
      // 某些文件系统不支持 WAL，退回默认日志模式即可。
    }
    return LedgerStore._(db, databasePath: path);
  }

  factory LedgerStore.inMemory() {
    final db = sqlite3.openInMemory();
    return LedgerStore._(db, databasePath: ':memory:');
  }

  final Database _db;
  final String databasePath;

  void _migrate() {
    final version =
        _db.select('PRAGMA user_version;').first.columnAt(0) as int? ?? 0;
    if (version < 1) {
      _db.execute('''
        CREATE TABLE IF NOT EXISTS entries (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          occurred_at TEXT NOT NULL,
          direction INTEGER NOT NULL,
          amount_cents INTEGER NOT NULL,
          category TEXT NOT NULL,
          account TEXT NOT NULL,
          merchant TEXT NOT NULL DEFAULT '',
          note TEXT NOT NULL DEFAULT '',
          source TEXT NOT NULL DEFAULT 'manual',
          external_id TEXT,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        );
      ''');
      _db.execute(
        'CREATE INDEX IF NOT EXISTS idx_entries_occurred '
        'ON entries(occurred_at);',
      );
      _db.execute('''
        CREATE UNIQUE INDEX IF NOT EXISTS idx_entries_external
        ON entries(source, external_id)
        WHERE external_id IS NOT NULL AND external_id <> '';
      ''');
      _db.execute('PRAGMA user_version = 1;');
    }
    if (version < 2) {
      _db.execute('''
        CREATE TABLE IF NOT EXISTS settings (
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL
        );
      ''');
      _db.execute('PRAGMA user_version = 2;');
    }
    if (version < 3) {
      _db.execute('''
        CREATE TABLE IF NOT EXISTS recurring_rules (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL,
          amount_cents INTEGER NOT NULL,
          category TEXT NOT NULL,
          account TEXT NOT NULL,
          frequency TEXT NOT NULL,
          day_of_month INTEGER NOT NULL,
          month_of_year INTEGER,
          start_date TEXT NOT NULL,
          end_date TEXT,
          active INTEGER NOT NULL DEFAULT 1,
          note TEXT NOT NULL DEFAULT '',
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        );
      ''');
      _db.execute('''
        CREATE TABLE IF NOT EXISTS recurring_occurrences (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          rule_id INTEGER NOT NULL,
          period_key TEXT NOT NULL,
          due_date TEXT NOT NULL,
          status TEXT NOT NULL,
          entry_id INTEGER,
          updated_at TEXT NOT NULL,
          UNIQUE(rule_id, period_key)
        );
      ''');
      _db.execute(
        'CREATE INDEX IF NOT EXISTS idx_recurring_occ_due '
        'ON recurring_occurrences(due_date);',
      );
      _db.execute(
        'CREATE INDEX IF NOT EXISTS idx_recurring_occ_entry '
        'ON recurring_occurrences(entry_id);',
      );
      _db.execute('PRAGMA user_version = 3;');
    }
    _db.execute(
      'CREATE INDEX IF NOT EXISTS idx_entries_occurred_dir '
      'ON entries(occurred_at, direction);',
    );
  }

  int insert(LedgerEntry entry) {
    _db.execute(
      '''
      INSERT INTO entries (
        occurred_at, direction, amount_cents, category, account,
        merchant, note, source, external_id, created_at, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
      ''',
      [
        entry.occurredAt.toIso8601String(),
        entry.direction.storageValue,
        entry.amountCents,
        entry.category,
        entry.account,
        entry.merchant,
        entry.note,
        entry.source,
        entry.externalId,
        entry.createdAt.toIso8601String(),
        entry.updatedAt.toIso8601String(),
      ],
    );
    return _db.lastInsertRowId;
  }

  void update(LedgerEntry entry) {
    final id = entry.id;
    if (id == null) throw ArgumentError('更新账目时必须带 id');
    _db.execute(
      '''
      UPDATE entries SET
        occurred_at = ?, direction = ?, amount_cents = ?, category = ?,
        account = ?, merchant = ?, note = ?, updated_at = ?
      WHERE id = ?;
      ''',
      [
        entry.occurredAt.toIso8601String(),
        entry.direction.storageValue,
        entry.amountCents,
        entry.category,
        entry.account,
        entry.merchant,
        entry.note,
        entry.updatedAt.toIso8601String(),
        id,
      ],
    );
  }

  void delete(int id) {
    _db.execute('DELETE FROM entries WHERE id = ?;', [id]);
    _db.execute('DELETE FROM recurring_occurrences WHERE entry_id = ?;', [id]);
  }

  ImportWriteResult insertImported(List<LedgerEntry> entries, String source) {
    if (entries.isEmpty) {
      return const ImportWriteResult(inserted: 0, duplicates: 0);
    }
    var inserted = 0;
    var duplicates = 0;
    _db.execute('BEGIN IMMEDIATE;');
    try {
      final stmt = _db.prepare('''
        INSERT OR IGNORE INTO entries (
          occurred_at, direction, amount_cents, category, account,
          merchant, note, source, external_id, created_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
      ''');
      try {
        for (final entry in entries) {
          final externalId = entry.externalId?.trim();
          if (externalId == null || externalId.isEmpty) continue;
          stmt.execute([
            entry.occurredAt.toIso8601String(),
            entry.direction.storageValue,
            entry.amountCents,
            entry.category,
            entry.account,
            entry.merchant,
            entry.note,
            source,
            externalId,
            entry.createdAt.toIso8601String(),
            entry.updatedAt.toIso8601String(),
          ]);
          if (_db.updatedRows > 0) {
            inserted++;
          } else {
            duplicates++;
          }
        }
      } finally {
        stmt.close();
      }
      _db.execute('COMMIT;');
    } catch (_) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
    return ImportWriteResult(inserted: inserted, duplicates: duplicates);
  }

  List<LedgerEntry> entriesForMonth(
    DateTime month, {
    EntryDirection? direction,
    String query = '',
    int? limit,
  }) {
    final start = monthStart(month);
    final end = addMonths(start, 1);
    final clauses = <String>['occurred_at >= ?', 'occurred_at < ?'];
    final params = <Object?>[start.toIso8601String(), end.toIso8601String()];

    if (direction != null) {
      clauses.add('direction = ?');
      params.add(direction.storageValue);
    }
    final trimmed = query.trim();
    if (trimmed.isNotEmpty) {
      final like = '%$trimmed%';
      clauses.add(
        '(merchant LIKE ? OR note LIKE ? OR category LIKE ? OR account LIKE ?)',
      );
      params.addAll([like, like, like, like]);
    }
    final limitClause = limit == null ? '' : ' LIMIT ?';
    if (limit != null) params.add(limit);

    final rows = _db.select(
      'SELECT * FROM entries WHERE ${clauses.join(' AND ')} '
      'ORDER BY occurred_at DESC, id DESC$limitClause;',
      params,
    );
    return rows.map(_fromRow).toList();
  }

  List<LedgerEntry> recent({int limit = 6}) {
    final rows = _db.select(
      'SELECT * FROM entries ORDER BY occurred_at DESC, id DESC LIMIT ?;',
      [limit],
    );
    return rows.map(_fromRow).toList();
  }

  List<LedgerEntry> allEntries() {
    final rows = _db.select(
      'SELECT * FROM entries ORDER BY occurred_at ASC, id ASC;',
    );
    return rows.map(_fromRow).toList();
  }

  List<LedgerEntry> entriesInRange(
    DateTime from,
    DateTime to, {
    EntryDirection? direction,
    List<String>? sources,
  }) {
    if (sources != null && sources.isEmpty) return const [];
    final start = dateOnly(from);
    final toDay = dateOnly(to);
    final end = DateTime(toDay.year, toDay.month, toDay.day + 1);
    final clauses = <String>['occurred_at >= ?', 'occurred_at < ?'];
    final params = <Object?>[start.toIso8601String(), end.toIso8601String()];

    if (direction != null) {
      clauses.add('direction = ?');
      params.add(direction.storageValue);
    }
    if (sources != null) {
      final placeholders = List.filled(sources.length, '?').join(', ');
      clauses.add('source IN ($placeholders)');
      params.addAll(sources);
    }

    final rows = _db.select(
      'SELECT * FROM entries WHERE ${clauses.join(' AND ')} '
      'ORDER BY occurred_at ASC, id ASC;',
      params,
    );
    return rows.map(_fromRow).toList();
  }

  LedgerEntry? byId(int id) {
    final rows = _db.select('SELECT * FROM entries WHERE id = ?;', [id]);
    if (rows.isEmpty) return null;
    return _fromRow(rows.first);
  }

  LedgerEntry? entryByExternal(String source, String externalId) {
    final rows = _db.select(
      'SELECT * FROM entries WHERE source = ? AND external_id = ? LIMIT 1;',
      [source, externalId],
    );
    if (rows.isEmpty) return null;
    return _fromRow(rows.first);
  }

  String? readSetting(String key) {
    final rows = _db.select('SELECT value FROM settings WHERE key = ?;', [key]);
    if (rows.isEmpty) return null;
    return rows.first['value'] as String;
  }

  void writeSetting(String key, String value) {
    _db.execute('INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?);', [
      key,
      value,
    ]);
  }

  LedgerSummary summaryForYear(int year) {
    final start = DateTime(year);
    final end = DateTime(year + 1);
    final row = _db
        .select(
          '''
      SELECT
        COALESCE(SUM(CASE WHEN direction = 0 THEN amount_cents ELSE 0 END), 0)
          AS expense,
        COALESCE(SUM(CASE WHEN direction = 1 THEN amount_cents ELSE 0 END), 0)
          AS income,
        COUNT(*) AS count
      FROM entries WHERE occurred_at >= ? AND occurred_at < ?;
      ''',
          [start.toIso8601String(), end.toIso8601String()],
        )
        .first;
    return LedgerSummary(
      expenseCents: row['expense'] as int,
      incomeCents: row['income'] as int,
      count: row['count'] as int,
    );
  }

  List<LedgerEntry> entriesForYear(int year) {
    final start = DateTime(year);
    final end = DateTime(year + 1);
    final rows = _db.select(
      'SELECT * FROM entries WHERE occurred_at >= ? AND occurred_at < ? '
      'ORDER BY occurred_at ASC, id ASC;',
      [start.toIso8601String(), end.toIso8601String()],
    );
    return rows.map(_fromRow).toList();
  }

  List<CategoryTotal> categoryTotalsForYear(
    int year,
    EntryDirection direction,
  ) {
    final start = DateTime(year);
    final end = DateTime(year + 1);
    final rows = _db.select(
      '''
      SELECT category, SUM(amount_cents) AS amount, COUNT(*) AS count
      FROM entries
      WHERE occurred_at >= ? AND occurred_at < ? AND direction = ?
      GROUP BY category
      ORDER BY amount DESC, category ASC;
      ''',
      [start.toIso8601String(), end.toIso8601String(), direction.storageValue],
    );
    return rows
        .map(
          (row) => CategoryTotal(
            category: row['category'] as String,
            amountCents: row['amount'] as int,
            count: row['count'] as int,
          ),
        )
        .toList();
  }

  List<MonthTotal> monthlyTotalsForYear(int year) {
    final start = DateTime(year);
    final end = DateTime(year + 1);
    final rows = _db.select(
      '''
      SELECT
        substr(occurred_at, 1, 7) AS ym,
        COALESCE(SUM(CASE WHEN direction = 0 THEN amount_cents ELSE 0 END), 0)
          AS expense,
        COALESCE(SUM(CASE WHEN direction = 1 THEN amount_cents ELSE 0 END), 0)
          AS income
      FROM entries
      WHERE occurred_at >= ? AND occurred_at < ?
      GROUP BY ym;
      ''',
      [start.toIso8601String(), end.toIso8601String()],
    );
    final byYm = <String, ({int expense, int income})>{};
    for (final row in rows) {
      byYm[row['ym'] as String] = (
        expense: row['expense'] as int,
        income: row['income'] as int,
      );
    }
    final yearText = year.toString().padLeft(4, '0');
    return [
      for (var month = 1; month <= 12; month++)
        () {
          final ym = '$yearText-${month.toString().padLeft(2, '0')}';
          final totals = byYm[ym];
          return MonthTotal(
            month: DateTime(year, month),
            expenseCents: totals?.expense ?? 0,
            incomeCents: totals?.income ?? 0,
          );
        }(),
    ];
  }

  PeriodExtremes periodExtremesForMonth(
    DateTime month,
    EntryDirection direction,
  ) {
    final start = monthStart(month);
    final end = addMonths(start, 1);
    return _periodExtremes(start, end, direction);
  }

  PeriodExtremes periodExtremesForYear(int year, EntryDirection direction) {
    final start = DateTime(year);
    final end = DateTime(year + 1);
    return _periodExtremes(start, end, direction);
  }

  PeriodExtremes _periodExtremes(
    DateTime start,
    DateTime end,
    EntryDirection direction,
  ) {
    final row = _db
        .select(
          '''
      SELECT
        MAX(amount_cents) AS biggest,
        COUNT(DISTINCT substr(occurred_at, 1, 10)) AS active_days
      FROM entries
      WHERE occurred_at >= ? AND occurred_at < ? AND direction = ?;
      ''',
          [
            start.toIso8601String(),
            end.toIso8601String(),
            direction.storageValue,
          ],
        )
        .first;
    return PeriodExtremes(
      biggestCents: row['biggest'] as int?,
      activeDays: (row['active_days'] as int?) ?? 0,
    );
  }

  LedgerSummary summaryForMonth(DateTime month) {
    final start = monthStart(month);
    final end = addMonths(start, 1);
    final row = _db
        .select(
          '''
      SELECT
        COALESCE(SUM(CASE WHEN direction = 0 THEN amount_cents ELSE 0 END), 0)
          AS expense,
        COALESCE(SUM(CASE WHEN direction = 1 THEN amount_cents ELSE 0 END), 0)
          AS income,
        COUNT(*) AS count
      FROM entries WHERE occurred_at >= ? AND occurred_at < ?;
      ''',
          [start.toIso8601String(), end.toIso8601String()],
        )
        .first;
    return LedgerSummary(
      expenseCents: row['expense'] as int,
      incomeCents: row['income'] as int,
      count: row['count'] as int,
    );
  }

  List<CategoryTotal> categoryTotals(DateTime month, EntryDirection direction) {
    final start = monthStart(month);
    final end = addMonths(start, 1);
    final rows = _db.select(
      '''
      SELECT category, SUM(amount_cents) AS amount, COUNT(*) AS count
      FROM entries
      WHERE occurred_at >= ? AND occurred_at < ? AND direction = ?
      GROUP BY category
      ORDER BY amount DESC, category ASC;
      ''',
      [start.toIso8601String(), end.toIso8601String(), direction.storageValue],
    );
    return rows
        .map(
          (row) => CategoryTotal(
            category: row['category'] as String,
            amountCents: row['amount'] as int,
            count: row['count'] as int,
          ),
        )
        .toList();
  }

  List<MonthTotal> monthlyTotals(DateTime endMonth, {int count = 6}) {
    final result = <MonthTotal>[];
    for (var offset = count - 1; offset >= 0; offset--) {
      final month = addMonths(monthStart(endMonth), -offset);
      final summary = summaryForMonth(month);
      result.add(
        MonthTotal(
          month: month,
          expenseCents: summary.expenseCents,
          incomeCents: summary.incomeCents,
        ),
      );
    }
    return result;
  }

  int totalCount() {
    final row = _db.select('SELECT COUNT(*) AS count FROM entries;').first;
    return row['count'] as int;
  }

  int maxEntryId() {
    final row = _db
        .select('SELECT COALESCE(MAX(id), 0) AS max_id FROM entries;')
        .first;
    return row['max_id'] as int;
  }

  int netCentsSince({required int afterId, required DateTime fromDate}) {
    final row = _db
        .select(
          '''
      SELECT COALESCE(
        SUM(CASE WHEN direction = 1 THEN amount_cents ELSE -amount_cents END),
        0
      ) AS net
      FROM entries
      WHERE id > ? AND occurred_at >= ?;
      ''',
          [afterId, fromDate.toIso8601String()],
        )
        .first;
    return row['net'] as int;
  }

  Set<String> externalKeys() {
    final rows = _db.select(
      'SELECT source, external_id FROM entries '
      "WHERE external_id IS NOT NULL AND external_id <> '';",
    );
    return {for (final row in rows) '${row['source']}|${row['external_id']}'};
  }

  void deleteAll() {
    _db.execute('DELETE FROM entries;');
    _db.execute(
      'DELETE FROM recurring_occurrences WHERE entry_id IS NOT NULL;',
    );
  }

  List<RecurringRule> allRecurringRules() {
    final rows = _db.select(
      'SELECT * FROM recurring_rules ORDER BY active DESC, id ASC;',
    );
    return rows.map(_ruleFromRow).toList();
  }

  RecurringRule? recurringRuleById(int id) {
    final rows = _db.select(
      'SELECT * FROM recurring_rules WHERE id = ? LIMIT 1;',
      [id],
    );
    if (rows.isEmpty) return null;
    return _ruleFromRow(rows.first);
  }

  int insertRecurringRule(RecurringRule rule) {
    _db.execute(
      '''
      INSERT INTO recurring_rules (
        title, amount_cents, category, account, frequency, day_of_month,
        month_of_year, start_date, end_date, active, note, created_at, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
      ''',
      [
        rule.title,
        rule.amountCents,
        rule.category,
        rule.account,
        rule.frequency.storageValue,
        rule.dayOfMonth,
        rule.monthOfYear,
        compactDate(rule.startDate),
        rule.endDate == null ? null : compactDate(rule.endDate!),
        rule.active ? 1 : 0,
        rule.note,
        rule.createdAt.toIso8601String(),
        rule.updatedAt.toIso8601String(),
      ],
    );
    return _db.lastInsertRowId;
  }

  void updateRecurringRule(RecurringRule rule) {
    final id = rule.id;
    if (id == null) throw ArgumentError('更新周期账单时必须带 id');
    _db.execute(
      '''
      UPDATE recurring_rules SET
        title = ?, amount_cents = ?, category = ?, account = ?, frequency = ?,
        day_of_month = ?, month_of_year = ?, start_date = ?, end_date = ?,
        active = ?, note = ?, updated_at = ?
      WHERE id = ?;
      ''',
      [
        rule.title,
        rule.amountCents,
        rule.category,
        rule.account,
        rule.frequency.storageValue,
        rule.dayOfMonth,
        rule.monthOfYear,
        compactDate(rule.startDate),
        rule.endDate == null ? null : compactDate(rule.endDate!),
        rule.active ? 1 : 0,
        rule.note,
        rule.updatedAt.toIso8601String(),
        id,
      ],
    );
  }

  void deleteRecurringRule(int id) {
    _db.execute('BEGIN IMMEDIATE;');
    try {
      _db.execute('DELETE FROM recurring_occurrences WHERE rule_id = ?;', [id]);
      _db.execute('DELETE FROM recurring_rules WHERE id = ?;', [id]);
      _db.execute('COMMIT;');
    } catch (_) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  List<RecurringOccurrenceRecord> allRecurringOccurrences() {
    final rows = _db.select(
      'SELECT * FROM recurring_occurrences ORDER BY due_date ASC, id ASC;',
    );
    return rows.map(_occurrenceFromRow).toList();
  }

  void upsertRecurringOccurrence(RecurringOccurrenceRecord record) {
    _db.execute(
      '''
      INSERT INTO recurring_occurrences (
        rule_id, period_key, due_date, status, entry_id, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?)
      ON CONFLICT(rule_id, period_key) DO UPDATE SET
        due_date = excluded.due_date,
        status = excluded.status,
        entry_id = excluded.entry_id,
        updated_at = excluded.updated_at;
      ''',
      [
        record.ruleId,
        record.periodKey,
        compactDate(record.dueDate),
        record.status,
        record.entryId,
        record.updatedAt.toIso8601String(),
      ],
    );
  }

  void deleteRecurringOccurrence(int ruleId, String periodKey) {
    _db.execute(
      'DELETE FROM recurring_occurrences WHERE rule_id = ? AND period_key = ?;',
      [ruleId, periodKey],
    );
  }

  void backupTo(String path) {
    if (_isSameDatabaseFile(path)) {
      throw const FormatException('不能覆盖当前正在使用的账本文件');
    }
    final target = File(path);
    final tmpPath = '$path.tmp';
    final tmpFile = File(tmpPath);
    if (tmpFile.existsSync()) {
      tmpFile.deleteSync();
    }
    try {
      _db.execute('VACUUM INTO ?', [tmpPath]);
      if (!tmpFile.existsSync()) {
        throw const FileSystemException('备份临时文件未生成');
      }
      if (target.existsSync()) {
        target.deleteSync();
      }
      tmpFile.renameSync(path);
    } catch (_) {
      if (tmpFile.existsSync()) {
        try {
          tmpFile.deleteSync();
        } catch (_) {}
      }
      rethrow;
    }
  }

  static BackupInfo inspectBackup(String path) {
    Database? db;
    try {
      db = sqlite3.open(path, mode: OpenMode.readOnly);
      final tables = db
          .select(
            "SELECT name FROM sqlite_master WHERE type = 'table' "
            "AND name IN ('entries', 'settings', 'recurring_rules', 'recurring_occurrences');",
          )
          .map((row) => row['name'] as String)
          .toSet();
      if (!tables.contains('entries')) {
        throw const FormatException('不是简账备份文件');
      }
      final version =
          db.select('PRAGMA user_version;').first.columnAt(0) as int? ?? 0;
      if (version > 3) {
        throw const FormatException('不是简账备份文件');
      }
      final stats = db
          .select(
            'SELECT COUNT(*) AS count, MIN(occurred_at) AS first, '
            'MAX(occurred_at) AS last FROM entries;',
          )
          .first;
      final firstRaw = stats['first'] as String?;
      final lastRaw = stats['last'] as String?;
      return BackupInfo(
        entryCount: stats['count'] as int,
        hasSettings: tables.contains('settings'),
        hasRecurring: tables.contains('recurring_rules'),
        first: firstRaw == null ? null : DateTime.tryParse(firstRaw),
        last: lastRaw == null ? null : DateTime.tryParse(lastRaw),
      );
    } on SqliteException {
      throw const FormatException('不是简账备份文件');
    } finally {
      db?.close();
    }
  }

  void restoreFrom(String path, {Set<String> keepSettingKeys = const {}}) {
    if (_isSameDatabaseFile(path)) {
      throw const FormatException('不能从当前账本自身恢复');
    }
    final info = inspectBackup(path);
    final kept = <String, String>{};
    for (final key in keepSettingKeys) {
      final value = readSetting(key);
      if (value != null) kept[key] = value;
    }

    _db.execute('ATTACH DATABASE ? AS bak;', [path]);
    var inTx = false;
    try {
      final bakTables = _db
          .select(
            "SELECT name FROM bak.sqlite_master WHERE type = 'table' "
            "AND name IN ('recurring_rules', 'recurring_occurrences');",
          )
          .map((row) => row['name'] as String)
          .toSet();
      _db.execute('BEGIN IMMEDIATE;');
      inTx = true;
      _db.execute('DELETE FROM main.entries;');
      _db.execute('''
        INSERT INTO main.entries (
          id, occurred_at, direction, amount_cents, category, account,
          merchant, note, source, external_id, created_at, updated_at
        )
        SELECT
          id, occurred_at, direction, amount_cents, category, account,
          merchant, note, source, external_id, created_at, updated_at
        FROM bak.entries;
      ''');
      if (info.hasSettings) {
        _db.execute('DELETE FROM main.settings;');
        _db.execute(
          'INSERT INTO main.settings (key, value) '
          'SELECT key, value FROM bak.settings;',
        );
      }
      _db.execute('DELETE FROM main.recurring_occurrences;');
      _db.execute('DELETE FROM main.recurring_rules;');
      if (bakTables.contains('recurring_rules')) {
        _db.execute('''
          INSERT INTO main.recurring_rules (
            id, title, amount_cents, category, account, frequency,
            day_of_month, month_of_year, start_date, end_date, active, note,
            created_at, updated_at
          )
          SELECT
            id, title, amount_cents, category, account, frequency,
            day_of_month, month_of_year, start_date, end_date, active, note,
            created_at, updated_at
          FROM bak.recurring_rules;
        ''');
      }
      if (bakTables.contains('recurring_occurrences')) {
        _db.execute('''
          INSERT INTO main.recurring_occurrences (
            id, rule_id, period_key, due_date, status, entry_id, updated_at
          )
          SELECT
            id, rule_id, period_key, due_date, status, entry_id, updated_at
          FROM bak.recurring_occurrences;
        ''');
      }
      for (final item in kept.entries) {
        _db.execute(
          'INSERT OR REPLACE INTO main.settings (key, value) VALUES (?, ?);',
          [item.key, item.value],
        );
      }
      _db.execute('COMMIT;');
      inTx = false;
    } catch (_) {
      if (inTx) {
        _db.execute('ROLLBACK;');
      }
      rethrow;
    } finally {
      _db.execute('DETACH DATABASE bak;');
    }
  }

  void close() {
    _db.close();
  }

  bool _isSameDatabaseFile(String path) {
    if (databasePath == ':memory:') return false;
    String normalize(String raw) {
      final file = File(raw).absolute;
      final resolved = file.existsSync()
          ? file.resolveSymbolicLinksSync()
          : Uri.file(file.path).normalizePath().toFilePath();
      return Platform.isWindows ? resolved.toLowerCase() : resolved;
    }

    return normalize(path) == normalize(databasePath);
  }

  LedgerEntry _fromRow(Row row) {
    final external = row['external_id'] as String?;
    return LedgerEntry(
      id: row['id'] as int,
      occurredAt: DateTime.parse(row['occurred_at'] as String),
      direction: EntryDirectionX.fromStorage(row['direction'] as int),
      amountCents: row['amount_cents'] as int,
      category: row['category'] as String,
      account: row['account'] as String,
      merchant: (row['merchant'] as String?) ?? '',
      note: (row['note'] as String?) ?? '',
      source: (row['source'] as String?) ?? 'manual',
      externalId: external == null || external.isEmpty ? null : external,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
    );
  }

  RecurringRule _ruleFromRow(Row row) {
    final endRaw = row['end_date'] as String?;
    return RecurringRule(
      id: row['id'] as int,
      title: row['title'] as String,
      amountCents: row['amount_cents'] as int,
      category: row['category'] as String,
      account: row['account'] as String,
      frequency: RecurringFrequencyX.fromStorage(row['frequency'] as String),
      dayOfMonth: row['day_of_month'] as int,
      monthOfYear: row['month_of_year'] as int?,
      startDate: dateOnly(DateTime.parse(row['start_date'] as String)),
      endDate: (endRaw == null || endRaw.isEmpty)
          ? null
          : dateOnly(DateTime.parse(endRaw)),
      active: (row['active'] as int) != 0,
      note: (row['note'] as String?) ?? '',
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
    );
  }

  RecurringOccurrenceRecord _occurrenceFromRow(Row row) {
    return RecurringOccurrenceRecord(
      id: row['id'] as int,
      ruleId: row['rule_id'] as int,
      periodKey: row['period_key'] as String,
      dueDate: dateOnly(DateTime.parse(row['due_date'] as String)),
      status: row['status'] as String,
      entryId: row['entry_id'] as int?,
      updatedAt: DateTime.parse(row['updated_at'] as String),
    );
  }
}
