class AuditLogEntry {
  const AuditLogEntry({
    required this.seq,
    required this.id,
    required this.timestampMs,
    required this.timestampWib,
    required this.action,
    required this.entityType,
    required this.entityId,
    required this.actorRole,
    required this.payloadJson,
    required this.prevHash,
    required this.entryHash,
  });

  final int seq;
  final String id;
  final int timestampMs;
  final String timestampWib;
  final String action;
  final String entityType;
  final String entityId;
  final String actorRole;
  final String payloadJson;
  final String prevHash;
  final String entryHash;

  factory AuditLogEntry.fromMap(Map<String, Object?> map) {
    return AuditLogEntry(
      seq: map['seq']! as int,
      id: map['id']! as String,
      timestampMs: map['timestamp_ms']! as int,
      timestampWib: map['timestamp_wib']! as String,
      action: map['action']! as String,
      entityType: map['entity_type']! as String,
      entityId: map['entity_id']! as String,
      actorRole: map['actor_role']! as String,
      payloadJson: map['payload_json']! as String,
      prevHash: map['prev_hash']! as String,
      entryHash: map['entry_hash']! as String,
    );
  }

  Map<String, Object?> toMap() => <String, Object?>{
        'seq': seq,
        'id': id,
        'timestamp_ms': timestampMs,
        'timestamp_wib': timestampWib,
        'action': action,
        'entity_type': entityType,
        'entity_id': entityId,
        'actor_role': actorRole,
        'payload_json': payloadJson,
        'prev_hash': prevHash,
        'entry_hash': entryHash,
      };
}

class AuditChainVerificationResult {
  const AuditChainVerificationResult({
    required this.isValid,
    required this.checkedCount,
    required this.headHash,
    this.brokenAtSeq,
    this.message = 'Rantai hash audit utuh dan terverifikasi.',
  });

  final bool isValid;
  final int checkedCount;
  final String headHash;
  final int? brokenAtSeq;
  final String message;
}
