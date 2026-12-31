import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../constants/app_constants.dart';

/// Layanan kriptografi modern (PBKDF2-HMAC-SHA256, AES-256-GCM, Ed25519, SHA-256).
class CryptoService {
  CryptoService({
    AesGcm? aesGcm,
    Ed25519? ed25519,
    Sha256? sha256,
  })  : _aesGcm = aesGcm ?? AesGcm.with256bits(),
        _ed25519 = ed25519 ?? Ed25519(),
        _sha256 = sha256 ?? Sha256();

  final AesGcm _aesGcm;
  final Ed25519 _ed25519;
  final Sha256 _sha256;
  final Random _csprng = Random.secure();

  /// Membangkitkan byte acak kriptografis aman memakai CSPRNG.
  Uint8List randomBytes(int length) {
    final Uint8List out = Uint8List(length);
    for (int i = 0; i < length; i++) {
      out[i] = _csprng.nextInt(256);
    }
    return out;
  }

  /// Membangkitkan kunci database 256-bit dalam format base64url.
  String generateDatabaseKeyBase64() {
    return base64Url.encode(randomBytes(AppConstants.dbKeyLengthBytes));
  }

  /// Hash SHA-256 heksadesimal huruf kecil.
  Future<String> sha256Hex(List<int> data) async {
    final Hash digest = await _sha256.hash(data);
    return bytesToHex(digest.bytes);
  }

  Future<String> sha256Utf8Hex(String input) => sha256Hex(utf8.encode(input));

  /// Derivasi kunci 256-bit dari rahasia/frasa sandi dengan PBKDF2-HMAC-SHA256.
  Future<SecretKey> deriveKeyPbkdf2({
    required String secret,
    required List<int> salt,
    required int iterations,
  }) async {
    final Pbkdf2 kdf = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    );
    return kdf.deriveKeyFromPassword(password: secret, nonce: salt);
  }

  Future<Uint8List> deriveKeyBytesPbkdf2({
    required String secret,
    required List<int> salt,
    required int iterations,
  }) async {
    final SecretKey key = await deriveKeyPbkdf2(
      secret: secret,
      salt: salt,
      iterations: iterations,
    );
    final List<int> bytes = await key.extractBytes();
    return Uint8List.fromList(bytes);
  }

  /// Perbandingan waktu-konstan untuk mencegah serangan timing.
  bool constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) {
      return false;
    }
    int diff = 0;
    for (int i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  /// Enkripsi terautentikasi AES-256-GCM dengan nonce acak unik 12-byte.
  Future<AesGcmEncryptedPayload> encryptAesGcm({
    required List<int> plaintext,
    required SecretKey secretKey,
    List<int> aad = const <int>[],
  }) async {
    final Uint8List nonce = randomBytes(12);
    final SecretBox box = await _aesGcm.encrypt(
      plaintext,
      secretKey: secretKey,
      nonce: nonce,
      aad: aad,
    );
    return AesGcmEncryptedPayload(
      nonce: Uint8List.fromList(box.nonce),
      cipherText: Uint8List.fromList(box.cipherText),
      mac: Uint8List.fromList(box.mac.bytes),
    );
  }

  /// Dekripsi AES-256-GCM; melempar [SecretBoxAuthenticationError] jika kunci salah
  /// atau data/AAD/MAC dimodifikasi.
  Future<Uint8List> decryptAesGcm({
    required AesGcmEncryptedPayload payload,
    required SecretKey secretKey,
    List<int> aad = const <int>[],
  }) async {
    final SecretBox box = SecretBox(
      payload.cipherText,
      nonce: payload.nonce,
      mac: Mac(payload.mac),
    );
    final List<int> clear = await _aesGcm.decrypt(
      box,
      secretKey: secretKey,
      aad: aad,
    );
    return Uint8List.fromList(clear);
  }

  /// Membangkitkan pasangan kunci tanda tangan digital Ed25519 baru.
  Future<Ed25519KeyMaterial> generateEd25519KeyPair() async {
    final SimpleKeyPair keyPair = await _ed25519.newKeyPair();
    final List<int> privateSeed = await keyPair.extractPrivateKeyBytes();
    final SimplePublicKey publicKey = await keyPair.extractPublicKey();
    final String fingerprint = await computePublicKeyFingerprint(publicKey.bytes);
    return Ed25519KeyMaterial(
      privateSeedBase64: base64.encode(privateSeed),
      publicKeyBase64: base64.encode(publicKey.bytes),
      fingerprint: fingerprint,
    );
  }

  /// Sidik jari pendek kunci publik untuk pencocokan manual Bendahara <-> Pengurus.
  Future<String> computePublicKeyFingerprint(List<int> publicKeyBytes) async {
    final String fullHex = (await sha256Hex(publicKeyBytes)).toUpperCase();
    final StringBuffer formatted = StringBuffer();
    for (int i = 0; i < 24; i += 4) {
      if (i > 0) {
        formatted.write('-');
      }
      formatted.write(fullHex.substring(i, i + 4));
    }
    return formatted.toString();
  }

  Future<String> computePublicKeyFingerprintFromBase64(String publicKeyBase64) {
    return computePublicKeyFingerprint(base64.decode(publicKeyBase64));
  }

  /// Menandatangani pesan memakai seed privat Ed25519.
  Future<String> signEd25519Base64({
    required List<int> message,
    required String privateSeedBase64,
  }) async {
    final Uint8List seed = Uint8List.fromList(base64.decode(privateSeedBase64));
    final SimpleKeyPair keyPair = await _ed25519.newKeyPairFromSeed(seed);
    final Signature signature = await _ed25519.sign(message, keyPair: keyPair);
    return base64.encode(signature.bytes);
  }

  /// Memverifikasi tanda tangan digital Ed25519 terhadap kunci publik pengirim.
  Future<bool> verifyEd25519({
    required List<int> message,
    required String signatureBase64,
    required String publicKeyBase64,
  }) async {
    try {
      final Uint8List sigBytes = Uint8List.fromList(base64.decode(signatureBase64));
      final Uint8List pubBytes = Uint8List.fromList(base64.decode(publicKeyBase64));
      if (sigBytes.length != 64 || pubBytes.length != 32) {
        return false;
      }
      final SimplePublicKey publicKey = SimplePublicKey(
        pubBytes,
        type: KeyPairType.ed25519,
      );
      return await _ed25519.verify(
        message,
        signature: Signature(sigBytes, publicKey: publicKey),
      );
    } on FormatException {
      return false;
    }
  }

  static String bytesToHex(List<int> bytes) {
    final StringBuffer buffer = StringBuffer();
    for (final int b in bytes) {
      buffer.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}

class AesGcmEncryptedPayload {
  const AesGcmEncryptedPayload({
    required this.nonce,
    required this.cipherText,
    required this.mac,
  });

  final Uint8List nonce;
  final Uint8List cipherText;
  final Uint8List mac;
}

class Ed25519KeyMaterial {
  const Ed25519KeyMaterial({
    required this.privateSeedBase64,
    required this.publicKeyBase64,
    required this.fingerprint,
  });

  final String privateSeedBase64;
  final String publicKeyBase64;
  final String fingerprint;
}
