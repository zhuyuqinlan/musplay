#!/usr/bin/env bash
# 从导出的 GPG 私钥确定性派生 Android APK 签名密钥（RSA / PKCS#12）。
#
# 用法: scripts/derive-android-keystore.sh <gpg-secret-export.bin> [android-dir]
#
# 在 [android-dir]（默认 android）生成：
#   release.p12        PKCS#12 签名密钥（keyAlias=musplay）
#   key.properties     Gradle signingConfig 配置
#
# 仅支持无口令的 RSA GPG 私钥（scripts/gen-signing-key.sh 默认生成 RSA 4096）。
# 证书的序列号、主题、有效期与 RSA 签名全部固定，因此同一私钥会得到逐字节一致
# 的签名证书，保证后续版本 APK 可以覆盖安装；轮换 GPG_PRIVATE_KEY 会改变签名。
set -euo pipefail

secret_file="${1:?用法: derive-android-keystore.sh <gpg-secret-export.bin> [android-dir]}"
android_dir="${2:-android}"
store_pass="musplay-release"
alias="musplay"

command -v python3 >/dev/null 2>&1 || { echo "未找到 python3" >&2; exit 1; }
command -v openssl >/dev/null 2>&1 || { echo "未找到 openssl" >&2; exit 1; }
[[ -s "$secret_file" ]] || { echo "GPG 私钥导出文件不存在或为空: $secret_file" >&2; exit 1; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

input_file="$secret_file"
if grep -q "BEGIN PGP PRIVATE KEY" "$secret_file"; then
  command -v gpg >/dev/null 2>&1 || { echo "未找到 gpg（无法解码 armored 私钥）" >&2; exit 1; }
  gpg --batch --yes --dearmor < "$secret_file" > "$work/secret.gpg"
  input_file="$work/secret.gpg"
fi

python3 - "$input_file" "$work/rsa-key.pem" "$work/cert.pem" <<'PY'
import base64
import hashlib
import sys


def read_packets(data: bytes):
    i = 0
    while i < len(data):
        header = data[i]
        i += 1
        if not header & 0x80:
            raise SystemExit('OpenPGP 数据包头部无效')
        if header & 0x40:
            tag = header & 0x3F
            first = data[i]
            i += 1
            if first < 192:
                length = first
            elif first < 224:
                length = ((first - 192) << 8) + data[i] + 192
                i += 1
            elif first == 255:
                length = int.from_bytes(data[i:i + 4], 'big')
                i += 4
            else:
                raise SystemExit('不支持 OpenPGP 部分长度数据包')
        else:
            tag = (header >> 2) & 0x0F
            length_type = header & 0x03
            if length_type == 0:
                length = data[i]
                i += 1
            elif length_type == 1:
                length = int.from_bytes(data[i:i + 2], 'big')
                i += 2
            elif length_type == 2:
                length = int.from_bytes(data[i:i + 4], 'big')
                i += 4
            else:
                length = len(data) - i
        body = data[i:i + length]
        i += length
        yield tag, body


def read_mpi(body: bytes, pos: int):
    bits = int.from_bytes(body[pos:pos + 2], 'big')
    pos += 2
    size = (bits + 7) // 8
    value = int.from_bytes(body[pos:pos + size], 'big')
    return value, pos + size


def der_len(length: int) -> bytes:
    if length < 0x80:
        return bytes([length])
    raw = length.to_bytes((length.bit_length() + 7) // 8, 'big')
    return bytes([0x80 | len(raw)]) + raw


def tlv(tag: int, value: bytes) -> bytes:
    return bytes([tag]) + der_len(len(value)) + value


def der_seq(parts: bytes) -> bytes:
    return tlv(0x30, parts)


def der_int(value: int) -> bytes:
    raw = value.to_bytes(max(1, (value.bit_length() + 7) // 8), 'big')
    if raw[0] & 0x80:
        raw = b'\x00' + raw
    return tlv(0x02, raw)


def der_oid(dotted: str) -> bytes:
    parts = [int(part) for part in dotted.split('.')]
    raw = bytearray([parts[0] * 40 + parts[1]])
    for value in parts[2:]:
        if value == 0:
            raw.append(0)
            continue
        chunks = []
        while value > 0:
            chunks.append(value & 0x7F)
            value >>= 7
        chunks.reverse()
        for index, chunk in enumerate(chunks):
            raw.append(chunk | (0x80 if index < len(chunks) - 1 else 0))
    return tlv(0x06, bytes(raw))


def encode_pem(label: str, der: bytes) -> str:
    b64 = base64.b64encode(der).decode('ascii')
    body = '\n'.join(b64[i:i + 64] for i in range(0, len(b64), 64))
    return f'-----BEGIN {label}-----\n{body}\n-----END {label}-----\n'


raw = open(sys.argv[1], 'rb').read()
key_packet = None
for tag, body in read_packets(raw):
    if tag == 5:
        key_packet = body
        break
if key_packet is None:
    raise SystemExit('未在私钥导出中找到 OpenPGP Secret Key 数据包')
if key_packet[0] != 4:
    raise SystemExit('仅支持 OpenPGP v4 私钥')
algo = key_packet[5]
if algo not in (1, 2, 3):
    raise SystemExit('GPG 私钥必须为 RSA 密钥（请用 scripts/gen-signing-key.sh 生成）')
pos = 6
n, pos = read_mpi(key_packet, pos)
e, pos = read_mpi(key_packet, pos)
if key_packet[pos] != 0:
    raise SystemExit('GPG 私钥带口令，CI 需要无口令私钥（与 netgw 相同）')
pos += 1
d, pos = read_mpi(key_packet, pos)
p, pos = read_mpi(key_packet, pos)
q, pos = read_mpi(key_packet, pos)
_u, pos = read_mpi(key_packet, pos)
dp = d % (p - 1)
dq = d % (q - 1)
qi = pow(q, -1, p)

pkcs1 = der_seq(b''.join(
    der_int(value) for value in (0, n, e, d, p, q, dp, dq, qi)
))
open(sys.argv[2], 'w').write(encode_pem('RSA PRIVATE KEY', pkcs1))

# 固定序列号 / 主题 / 有效期，并用 RSA PKCS#1 v1.5 生成确定性自签证书。
sha256_rsa_alg = der_seq(der_oid('1.2.840.113549.1.1.11') + tlv(0x05, b''))
rsa_alg = der_seq(der_oid('1.2.840.113549.1.1.1') + tlv(0x05, b''))
name = der_seq(
    tlv(0x31, der_seq(der_oid('2.5.4.3') + tlv(0x0C, b'Musplay Release')))
    + tlv(0x31, der_seq(der_oid('2.5.4.10') + tlv(0x0C, b'Musplay')))
)
rsa_public = der_seq(der_int(n) + der_int(e))
spki = der_seq(rsa_alg + tlv(0x03, b'\x00' + rsa_public))
extensions = der_seq(
    der_seq(
        der_oid('2.5.29.19')
        + tlv(0x01, b'\xff')
        + tlv(0x04, der_seq(b''))
    )
    + der_seq(
        der_oid('2.5.29.15')
        + tlv(0x01, b'\xff')
        + tlv(0x04, tlv(0x03, b'\x07\x80'))
    )
    + der_seq(
        der_oid('2.5.29.14')
        + tlv(0x04, tlv(0x04, hashlib.sha1(rsa_public).digest()))
    )
)
tbs = der_seq(
    tlv(0xA0, der_int(2))
    + der_int(1)
    + sha256_rsa_alg
    + name
    + der_seq(tlv(0x17, b'260101000000Z') + tlv(0x18, b'21260101000000Z'))
    + name
    + spki
    + tlv(0xA3, extensions)
)
digest_info = bytes.fromhex('3031300d060960864801650304020105000420') + hashlib.sha256(tbs).digest()
key_size = (n.bit_length() + 7) // 8
padding_len = key_size - len(digest_info) - 3
if padding_len < 8:
    raise SystemExit('RSA 密钥长度不足，无法生成证书签名')
em = b'\x00\x01' + b'\xff' * padding_len + b'\x00' + digest_info
signature = pow(int.from_bytes(em, 'big'), d, n).to_bytes(key_size, 'big')
certificate = der_seq(tbs + sha256_rsa_alg + tlv(0x03, b'\x00' + signature))
open(sys.argv[3], 'w').write(encode_pem('CERTIFICATE', certificate))
PY

mkdir -p "$android_dir"
openssl pkcs12 -export \
  -inkey "$work/rsa-key.pem" \
  -in "$work/cert.pem" \
  -name "$alias" \
  -out "$android_dir/release.p12" \
  -passout "pass:$store_pass" >/dev/null 2>&1

cat > "$android_dir/key.properties" <<EOM
storePassword=$store_pass
keyPassword=$store_pass
keyAlias=$alias
storeFile=../release.p12
EOM

chmod 600 "$android_dir/release.p12" "$android_dir/key.properties"
echo "Android 签名密钥已生成: $android_dir/release.p12 (alias=$alias)"
