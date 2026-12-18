import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// 使用 PEM 格式 RSA 公钥按 PKCS#1 v1.5 加密文本，返回标准 Base64 密文。
///
/// 用于 Bilibili 密码登录：明文为 `服务端 hash + 密码`，加密后再 Base64。
String rsaEncryptPkcs1v15(
  String plainText,
  String pemPublicKey, {
  Random? random,
}) {
  final publicKey = _parseRsaPublicKey(pemPublicKey);
  final modulus = publicKey.modulus;
  final exponent = publicKey.exponent;
  final keyLength = (modulus.bitLength + 7) ~/ 8;
  final message = utf8.encode(plainText);
  if (message.length > keyLength - 11) {
    throw const FormatException('RSA 待加密内容过长');
  }

  final paddingLength = keyLength - message.length - 3;
  final rng = random ?? Random.secure();
  final block = Uint8List(keyLength);
  block[0] = 0x00;
  block[1] = 0x02;
  for (var i = 0; i < paddingLength; i++) {
    var value = 0;
    while (value == 0) {
      value = rng.nextInt(256);
    }
    block[2 + i] = value;
  }
  block[2 + paddingLength] = 0x00;
  block.setRange(3 + paddingLength, keyLength, message);

  final encoded = _bytesToBigInt(block);
  final encrypted = encoded.modPow(exponent, modulus);
  return base64Encode(_bigIntToBytes(encrypted, keyLength));
}

class _RsaPublicKey {
  const _RsaPublicKey(this.modulus, this.exponent);

  final BigInt modulus;
  final BigInt exponent;
}

_RsaPublicKey _parseRsaPublicKey(String pem) {
  final body = pem
      .replaceAll(RegExp(r'-----[^-]+-----'), '')
      .replaceAll(RegExp(r'\s+'), '');
  final der = base64Decode(body);
  final outer = _DerReader(der).readElement(0x30);
  final outerReader = _DerReader(outer);
  outerReader.skipElement(); // AlgorithmIdentifier
  final bitString = outerReader.readElement(0x03);
  if (bitString.isEmpty || bitString[0] != 0x00) {
    throw const FormatException('RSA 公钥 BIT STRING 格式异常');
  }
  final rsaSequence = _DerReader(Uint8List.sublistView(bitString, 1))
      .readElement(0x30);
  final rsaReader = _DerReader(rsaSequence);
  final modulusBytes = rsaReader.readElement(0x02);
  final exponentBytes = rsaReader.readElement(0x02);
  return _RsaPublicKey(
    _bytesToBigInt(modulusBytes),
    _bytesToBigInt(exponentBytes),
  );
}

class _DerReader {
  _DerReader(this._bytes);

  final Uint8List _bytes;
  int _offset = 0;

  Uint8List readElement(int expectedTag) {
    final tag = _bytes[_offset++];
    if (tag != expectedTag) {
      throw FormatException('DER 标签错误：期望 0x${expectedTag.toRadixString(16)}');
    }
    final length = _readLength();
    final start = _offset;
    _offset += length;
    if (_offset > _bytes.length) {
      throw const FormatException('DER 数据长度异常');
    }
    return Uint8List.sublistView(_bytes, start, _offset);
  }

  void skipElement() {
    _offset++;
    final length = _readLength();
    _offset += length;
    if (_offset > _bytes.length) {
      throw const FormatException('DER 数据长度异常');
    }
  }

  int _readLength() {
    var length = _bytes[_offset++];
    if (length < 0x80) return length;
    final count = length & 0x7f;
    if (count == 0 || count > 4 || _offset + count > _bytes.length) {
      throw const FormatException('DER 长度格式异常');
    }
    length = 0;
    for (var i = 0; i < count; i++) {
      length = (length << 8) | _bytes[_offset++];
    }
    return length;
  }
}

BigInt _bytesToBigInt(List<int> bytes) {
  if (bytes.isEmpty) return BigInt.zero;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return BigInt.parse(hex, radix: 16);
}

Uint8List _bigIntToBytes(BigInt value, int length) {
  final hex = value.toRadixString(16).padLeft(length * 2, '0');
  final bytes = Uint8List(length);
  for (var i = 0; i < length; i++) {
    bytes[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return bytes;
}
