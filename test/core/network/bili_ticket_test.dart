import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/core/network/bili_ticket_service.dart';

void main() {
  test('GenWebTicket hexsign 使用 HMAC-SHA256(key: XgwSnGZ1p, msg: ts+时间戳)', () {
    // 与 bilibili-API-collect 文档示例一致的向量。
    expect(
      BiliTicketService.hmacSha256('XgwSnGZ1p', 'ts1700000000'),
      'bb79f0d980ffbb51597aa1a3e8b55603025cc1322ac766f4c1a98852e6182514',
    );
  });
}
