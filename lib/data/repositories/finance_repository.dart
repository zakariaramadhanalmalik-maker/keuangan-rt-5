import 'package:sqflite_common/sqlite_api.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/app_constants.dart';
import '../../core/errors/app_exceptions.dart';
import '../../core/security/role_guard.dart';
import '../../core/utils/date_wib_formatter.dart';
import '../../core/utils/input_validators.dart';
import '../db/app_database.dart';
import '../models/category.dart';
import '../models/finance_summary.dart';
import '../models/finance_transaction.dart';
import 'audit_repository.dart';

/// Filter pencarian & penyaringan riwayat transaksi.
class TransactionFilter {
  const TransactionFilter({
    this.type,
    this.categoryId,
    this.startDate,
    this.endDate,
    this.searchQuery,
    this.includeVoided = false,
  });

  final TransactionType? type;
  final int? categoryId;
  final String? startDate; // YYYY-MM-DD
  final String? endDate; // YYYY-MM-DD
  final String? searchQuery;
  final bool includeVoided;
}

/// Repositori utama buku besar kas RT 005 / RW 006.
/// - Seluruh nominal berupa integer 64-bit Rupiah penuh.
/// - Seluruh mutasi berjalan di dalam transaksi SQLite atomik.
/// - Larangan hard delete: koreksi membuat jurnal pengganti, hapus melakukan void.
/// - Otorisasi peran diverifikasi di setiap operasi tulis.
class FinanceRepository {
  FinanceRepository({
    required AppDatabase database,
    required AuditRepository auditRepository,
    required RoleGuard roleGuard,
  })  : _appDb = database,
        _audit = auditRepository,
        _roleGuard = roleGuard;

  final AppDatabase _appDb;
  final AuditRepository _audit;
  final RoleGuard _roleGuard;
  final Uuid _uuid = const Uuid();

  Future<List<CategoryItem>> getCategories({
    TransactionType? type,
    bool activeOnly = true,
  }) async {
    final Database db = _appDb.executor;
    final List<String> whereClauses = <String>[];
    final List<Object?> whereArgs = <Object?>[];

    if (type != null) {
      whereClauses.add('type = ?');
      whereArgs.add(type.code);
    }
    if (activeOnly) {
      whereClauses.add('is_active = 1');
    }

    final List<Map<String, Object?>> rows = await db.query(
      'categories',
      where: whereClauses.isEmpty ? null : whereClauses.join(' AND '),
      whereArgs: whereArgs.isEmpty ? null : whereArgs,
      orderBy: 'sort_order ASC, id ASC',
    );
    return rows.map(CategoryItem.fromMap).toList();
  }

  /// Menghitung ringkasan saldo otomatis (SALDO = TOTAL UANG MASUK - TOTAL UANG KELUAR)
  /// hanya dari transaksi berstatus ACTIVE.
  Future<FinanceSummary> getSummary({
    String? startDate,
    String? endDate,
  }) async {
    final Database db = _appDb.executor;
    final List<String> whereClauses = <String>[];
    final List<Object?> whereArgs = <Object?>[];

    if (startDate != null && startDate.isNotEmpty) {
      whereClauses.add('tx_date >= ?');
      whereArgs.add(InputValidators.validateStorageDate(startDate));
    }
    if (endDate != null && endDate.isNotEmpty) {
      whereClauses.add('tx_date <= ?');
      whereArgs.add(InputValidators.validateStorageDate(endDate));
    }

    final String whereSql =
        whereClauses.isEmpty ? '' : 'WHERE ${whereClauses.join(' AND ')}';

    final List<Map<String, Object?>> rows = await db.rawQuery(
      '''
      SELECT
        COALESCE(SUM(CASE WHEN tx_type = 'IN' AND status = 'ACTIVE' THEN amount_idr ELSE 0 END), 0) AS total_in,
        COALESCE(SUM(CASE WHEN tx_type = 'OUT' AND status = 'ACTIVE' THEN amount_idr ELSE 0 END), 0) AS total_out,
        COALESCE(SUM(CASE WHEN status = 'ACTIVE' THEN 1 ELSE 0 END), 0) AS active_count,
        COALESCE(SUM(CASE WHEN status = 'VOIDED' THEN 1 ELSE 0 END), 0) AS voided_count
      FROM transactions
      $whereSql
      ''',
      whereArgs,
    );

    if (rows.isEmpty) {
      return FinanceSummary.empty;
    }
    final Map<String, Object?> r = rows.first;
    return FinanceSummary(
      totalIncomeIdr: (r['total_in'] as int?) ?? 0,
      totalExpenseIdr: (r['total_out'] as int?) ?? 0,
      activeTransactionCount: (r['active_count'] as int?) ?? 0,
      voidedTransactionCount: (r['voided_count'] as int?) ?? 0,
    );
  }

  /// Rekap nominal per kategori untuk halaman Laporan & ekspor.
  Future<List<CategorySummaryItem>> getCategoryBreakdown({
    String? startDate,
    String? endDate,
  }) async {
    final Database db = _appDb.executor;
    final List<String> txConditions = <String>["t.status = 'ACTIVE'"];
    final List<Object?> args = <Object?>[];

    if (startDate != null && startDate.isNotEmpty) {
      txConditions.add('t.tx_date >= ?');
      args.add(InputValidators.validateStorageDate(startDate));
    }
    if (endDate != null && endDate.isNotEmpty) {
      txConditions.add('t.tx_date <= ?');
      args.add(InputValidators.validateStorageDate(endDate));
    }

    final List<Map<String, Object?>> rows = await db.rawQuery(
      '''
      SELECT
        c.id AS category_id,
        c.name AS category_name,
        c.type AS category_type,
        COALESCE(SUM(t.amount_idr), 0) AS total_idr,
        COUNT(t.id) AS tx_count
      FROM categories c
      LEFT JOIN transactions t
        ON t.category_id = c.id AND ${txConditions.join(' AND ')}
      WHERE c.is_active = 1
      GROUP BY c.id, c.name, c.type
      ORDER BY c.type ASC, c.sort_order ASC, c.id ASC
      ''',
      args,
    );

    return rows.map((Map<String, Object?> r) {
      return CategorySummaryItem(
        categoryId: r['category_id']! as int,
        categoryName: r['category_name']! as String,
        type: TransactionType.fromCode(r['category_type']! as String),
        totalIdr: (r['total_idr'] as int?) ?? 0,
        txCount: (r['tx_count'] as int?) ?? 0,
      );
    }).toList();
  }

  /// Mengambil daftar transaksi dengan parameter terikat (anti SQL injection).
  Future<List<FinanceTransaction>> listTransactions({
    TransactionFilter filter = const TransactionFilter(),
    int? limit,
    bool ascending = false,
  }) async {
    final Database db = _appDb.executor;
    final List<String> whereClauses = <String>[];
    final List<Object?> whereArgs = <Object?>[];

    if (!filter.includeVoided) {
      whereClauses.add('t.status = ?');
      whereArgs.add(TransactionStatus.active.code);
    }
    if (filter.type != null) {
      whereClauses.add('t.tx_type = ?');
      whereArgs.add(filter.type!.code);
    }
    if (filter.categoryId != null) {
      whereClauses.add('t.category_id = ?');
      whereArgs.add(filter.categoryId);
    }
    if (filter.startDate != null && filter.startDate!.isNotEmpty) {
      whereClauses.add('t.tx_date >= ?');
      whereArgs.add(InputValidators.validateStorageDate(filter.startDate!));
    }
    if (filter.endDate != null && filter.endDate!.isNotEmpty) {
      whereClauses.add('t.tx_date <= ?');
      whereArgs.add(InputValidators.validateStorageDate(filter.endDate!));
    }
    if (filter.searchQuery != null && filter.searchQuery!.trim().isNotEmpty) {
      final String pattern = '%${filter.searchQuery!.trim()}%';
      whereClauses.add('(t.description LIKE ? OR c.name LIKE ?)');
      whereArgs.add(pattern);
      whereArgs.add(pattern);
    }

    final String whereSql =
        whereClauses.isEmpty ? '' : 'WHERE ${whereClauses.join(' AND ')}';
    final String orderDir = ascending ? 'ASC' : 'DESC';
    final String limitSql = limit == null ? '' : 'LIMIT ?';
    if (limit != null) {
      whereArgs.add(limit);
    }

    final List<Map<String, Object?>> rows = await db.rawQuery(
      '''
      SELECT
        t.*,
        c.name AS category_name
      FROM transactions t
      INNER JOIN categories c ON c.id = t.category_id
      $whereSql
      ORDER BY t.tx_date $orderDir, t.created_at_ms $orderDir
      $limitSql
      ''',
      whereArgs,
    );

    return rows.map(FinanceTransaction.fromMap).toList();
  }

  Future<FinanceTransaction?> getTransactionById(String id) async {
    final Database db = _appDb.executor;
    final List<Map<String, Object?>> rows = await db.rawQuery(
      '''
      SELECT t.*, c.name AS category_name
      FROM transactions t
      INNER JOIN categories c ON c.id = t.category_id
      WHERE t.id = ?
      LIMIT 1
      ''',
      <Object?>[id],
    );
    if (rows.isEmpty) {
      return null;
    }
    return FinanceTransaction.fromMap(rows.first);
  }

  /// Menambah transaksi Uang Masuk atau Uang Keluar secara atomik.
  Future<FinanceTransaction> createTransaction({
    required TransactionType type,
    required int categoryId,
    required String txDate,
    required String description,
    required int amountIdr,
  }) async {
    _roleGuard.requireTreasurerWrite();

    final int validAmount = InputValidators.validateAmountInt(amountIdr);
    final String validDate = InputValidators.validateStorageDate(txDate);
    final String validDesc = InputValidators.validateDescription(description);

    final Database db = _appDb.executor;
    return db.transaction<FinanceTransaction>((Transaction txn) async {
      final CategoryItem category = await _requireMatchingCategory(
        txn,
        categoryId: categoryId,
        expectedType: type,
      );

      final int nowMs = DateWibFormatter.nowEpochMs();
      final String nowWib = DateWibFormatter.formatIsoWib(nowMs);
      final String newId = _uuid.v4();

      final FinanceTransaction record = FinanceTransaction(
        id: newId,
        type: type,
        categoryId: category.id,
        categoryName: category.name,
        txDate: validDate,
        txDateTimeWib: nowWib,
        description: validDesc,
        amountIdr: validAmount,
        status: TransactionStatus.active,
        createdAtMs: nowMs,
        updatedAtMs: nowMs,
        createdByRole: _roleGuard.currentMode.code,
      );

      await txn.insert('transactions', record.toDbMap());

      await _audit.appendInTransaction(
        txn,
        action: 'TX_CREATE',
        entityType: 'transaction',
        entityId: newId,
        actorRole: _roleGuard.currentMode.code,
        timestampMs: nowMs,
        payload: <String, Object?>{
          'amount_idr': validAmount,
          'category_id': category.id,
          'category_name': category.name,
          'description': validDesc,
          'tx_date': validDate,
          'tx_type': type.code,
        },
      );

      return record;
    });
  }

  /// Mengoreksi transaksi ("Edit") memakai jurnal koreksi atomik tanpa hard delete:
  /// baris lama ditandai `VOIDED`, baris pengganti `ACTIVE` merujuk `replaces_tx_id`.
  Future<FinanceTransaction> correctTransaction({
    required String originalTxId,
    required TransactionType type,
    required int categoryId,
    required String txDate,
    required String description,
    required int amountIdr,
    required String reason,
  }) async {
    _roleGuard.requireTreasurerWrite();

    final int validAmount = InputValidators.validateAmountInt(amountIdr);
    final String validDate = InputValidators.validateStorageDate(txDate);
    final String validDesc = InputValidators.validateDescription(description);
    final String validReason = InputValidators.validateVoidReason(reason);

    final Database db = _appDb.executor;
    return db.transaction<FinanceTransaction>((Transaction txn) async {
      final List<Map<String, Object?>> existingRows = await txn.query(
        'transactions',
        where: 'id = ?',
        whereArgs: <Object?>[originalTxId],
        limit: 1,
      );
      if (existingRows.isEmpty) {
        throw const ValidationException('Transaksi asal tidak ditemukan.');
      }
      final Map<String, Object?> existing = existingRows.first;
      if (existing['status'] != TransactionStatus.active.code) {
        throw const ValidationException(
          'Hanya transaksi berstatus Aktif yang dapat dikoreksi.',
        );
      }

      final CategoryItem category = await _requireMatchingCategory(
        txn,
        categoryId: categoryId,
        expectedType: type,
      );

      final int nowMs = DateWibFormatter.nowEpochMs();
      final String nowWib = DateWibFormatter.formatIsoWib(nowMs);
      final String replacementId = _uuid.v4();

      // 1. Batalkan transaksi asal dengan alasan koreksi
      await txn.update(
        'transactions',
        <String, Object?>{
          'status': TransactionStatus.voided.code,
          'void_reason': 'Dikoreksi: $validReason',
          'updated_at_ms': nowMs,
        },
        where: 'id = ?',
        whereArgs: <Object?>[originalTxId],
      );

      // 2. Sisipkan baris koreksi baru yang merujuk ke ID lama
      final FinanceTransaction corrected = FinanceTransaction(
        id: replacementId,
        type: type,
        categoryId: category.id,
        categoryName: category.name,
        txDate: validDate,
        txDateTimeWib: nowWib,
        description: validDesc,
        amountIdr: validAmount,
        status: TransactionStatus.active,
        replacesTxId: originalTxId,
        createdAtMs: nowMs,
        updatedAtMs: nowMs,
        createdByRole: _roleGuard.currentMode.code,
      );
      await txn.insert('transactions', corrected.toDbMap());

      await _audit.appendInTransaction(
        txn,
        action: 'TX_CORRECT',
        entityType: 'transaction',
        entityId: replacementId,
        actorRole: _roleGuard.currentMode.code,
        timestampMs: nowMs,
        payload: <String, Object?>{
          'new_amount_idr': validAmount,
          'new_category_id': category.id,
          'new_description': validDesc,
          'new_tx_date': validDate,
          'new_tx_type': type.code,
          'old_amount_idr': existing['amount_idr'],
          'reason': validReason,
          'replaces_tx_id': originalTxId,
        },
      );

      return corrected;
    });
  }

  /// Membatalkan transaksi ("Hapus" aman / Void) tanpa hard delete.
  Future<void> voidTransaction({
    required String txId,
    required String reason,
  }) async {
    _roleGuard.requireTreasurerWrite();
    final String validReason = InputValidators.validateVoidReason(reason);

    final Database db = _appDb.executor;
    await db.transaction<void>((Transaction txn) async {
      final List<Map<String, Object?>> existingRows = await txn.query(
        'transactions',
        where: 'id = ?',
        whereArgs: <Object?>[txId],
        limit: 1,
      );
      if (existingRows.isEmpty) {
        throw const ValidationException('Transaksi tidak ditemukan.');
      }
      final Map<String, Object?> existing = existingRows.first;
      if (existing['status'] != TransactionStatus.active.code) {
        throw const ValidationException('Transaksi sudah berstatus Dibatalkan.');
      }

      final int nowMs = DateWibFormatter.nowEpochMs();
      await txn.update(
        'transactions',
        <String, Object?>{
          'status': TransactionStatus.voided.code,
          'void_reason': validReason,
          'updated_at_ms': nowMs,
        },
        where: 'id = ?',
        whereArgs: <Object?>[txId],
      );

      await _audit.appendInTransaction(
        txn,
        action: 'TX_VOID',
        entityType: 'transaction',
        entityId: txId,
        actorRole: _roleGuard.currentMode.code,
        timestampMs: nowMs,
        payload: <String, Object?>{
          'amount_idr': existing['amount_idr'],
          'description': existing['description'],
          'reason': validReason,
          'tx_type': existing['tx_type'],
        },
      );
    });
  }

  Future<CategoryItem> _requireMatchingCategory(
    Transaction txn, {
    required int categoryId,
    required TransactionType expectedType,
  }) async {
    final List<Map<String, Object?>> rows = await txn.query(
      'categories',
      where: 'id = ? AND is_active = 1',
      whereArgs: <Object?>[categoryId],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw const ValidationException('Kategori transaksi tidak valid atau tidak aktif.');
    }
    final CategoryItem category = CategoryItem.fromMap(rows.first);
    if (category.type != expectedType) {
      throw ValidationException(
        'Kategori "${category.name}" tidak sesuai dengan jenis ${expectedType.label}.',
      );
    }
    return category;
  }
}
