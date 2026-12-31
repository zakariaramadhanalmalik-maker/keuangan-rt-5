import '../../core/constants/app_constants.dart';

class FinanceTransaction {
  const FinanceTransaction({
    required this.id,
    required this.type,
    required this.categoryId,
    required this.categoryName,
    required this.txDate,
    required this.txDateTimeWib,
    required this.description,
    required this.amountIdr,
    required this.status,
    required this.createdAtMs,
    required this.updatedAtMs,
    required this.createdByRole,
    this.replacesTxId,
    this.voidReason,
  });

  final String id;
  final TransactionType type;
  final int categoryId;
  final String categoryName;
  final String txDate; // YYYY-MM-DD
  final String txDateTimeWib; // ISO-8601 +07:00
  final String description;
  final int amountIdr; // Integer 64-bit Rupiah penuh
  final TransactionStatus status;
  final String? replacesTxId;
  final String? voidReason;
  final int createdAtMs;
  final int updatedAtMs;
  final String createdByRole;

  bool get isActive => status == TransactionStatus.active;
  bool get isVoided => status == TransactionStatus.voided;

  factory FinanceTransaction.fromMap(Map<String, Object?> map) {
    return FinanceTransaction(
      id: map['id']! as String,
      type: TransactionType.fromCode(map['tx_type']! as String),
      categoryId: map['category_id']! as int,
      categoryName: (map['category_name'] as String?) ?? '-',
      txDate: map['tx_date']! as String,
      txDateTimeWib: map['tx_datetime_wib']! as String,
      description: map['description']! as String,
      amountIdr: map['amount_idr']! as int,
      status: TransactionStatus.fromCode(map['status']! as String),
      replacesTxId: map['replaces_tx_id'] as String?,
      voidReason: map['void_reason'] as String?,
      createdAtMs: map['created_at_ms']! as int,
      updatedAtMs: map['updated_at_ms']! as int,
      createdByRole: map['created_by_role']! as String,
    );
  }

  Map<String, Object?> toDbMap() => <String, Object?>{
        'id': id,
        'tx_type': type.code,
        'category_id': categoryId,
        'tx_date': txDate,
        'tx_datetime_wib': txDateTimeWib,
        'description': description,
        'amount_idr': amountIdr,
        'status': status.code,
        'replaces_tx_id': replacesTxId,
        'void_reason': voidReason,
        'created_at_ms': createdAtMs,
        'updated_at_ms': updatedAtMs,
        'created_by_role': createdByRole,
      };
}
