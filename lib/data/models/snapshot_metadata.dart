class SnapshotImportRecord {
  const SnapshotImportRecord({
    required this.id,
    required this.snapshotSeq,
    required this.exportedAtWib,
    required this.signerPublicKeyB64,
    required this.payloadSha256,
    required this.txCount,
    required this.balanceIdr,
    required this.importedAtMs,
  });

  final String id;
  final int snapshotSeq;
  final String exportedAtWib;
  final String signerPublicKeyB64;
  final String payloadSha256;
  final int txCount;
  final int balanceIdr;
  final int importedAtMs;

  factory SnapshotImportRecord.fromMap(Map<String, Object?> map) {
    return SnapshotImportRecord(
      id: map['id']! as String,
      snapshotSeq: map['snapshot_seq']! as int,
      exportedAtWib: map['exported_at_wib']! as String,
      signerPublicKeyB64: map['signer_public_key_b64']! as String,
      payloadSha256: map['payload_sha256']! as String,
      txCount: map['tx_count']! as int,
      balanceIdr: map['balance_idr']! as int,
      importedAtMs: map['imported_at_ms']! as int,
    );
  }
}

class SnapshotImportPreview {
  const SnapshotImportPreview({
    required this.snapshotSeq,
    required this.exportedAtWib,
    required this.signerPublicKeyB64,
    required this.signerFingerprint,
    required this.isNewPairing,
    required this.txCount,
    required this.totalIncomeIdr,
    required this.totalExpenseIdr,
    required this.balanceIdr,
    required this.payloadSha256,
    required this.decryptedCanonicalJson,
  });

  final int snapshotSeq;
  final String exportedAtWib;
  final String signerPublicKeyB64;
  final String signerFingerprint;
  final bool isNewPairing;
  final int txCount;
  final int totalIncomeIdr;
  final int totalExpenseIdr;
  final int balanceIdr;
  final String payloadSha256;
  final String decryptedCanonicalJson;
}
