import 'dart:convert';

import 'package:baoxianji/logic/sync_record.dart';
import 'package:baoxianji/logic/text_repair.dart';
import 'package:baoxianji/services/nutstore_exception.dart';
import 'package:baoxianji/services/household_sync.dart';
import 'package:baoxianji/services/webdav_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  SyncRecord row(String id, {int revision = 1, String updatedAt = '2026-12-05T00:00:00.000Z', String? finishedAt, String? deletedAt, String? imageSha, String name = '纯牛奶'}) {
    return SyncRecord(
      syncId: id,
      name: name,
      productionDate: '2026-11-20',
      expiryDate: '2026-12-20',
      storageMethod: 'cold',
      location: '冰箱',
      createdAt: '2026-11-20T00:00:00.000Z',
      updatedAt: updatedAt,
      revision: revision,
      finishedAt: finishedAt,
      deletedAt: deletedAt,
      imageSha: imageSha,
    );
  }

  test('different foods from two phones are both kept', () {
    final merged = mergeRecords([row('a', name: '纯牛奶')], [row('b', name: '鸡蛋')]);
    expect(merged.map((record) => record.syncId).toSet(), {'a', 'b'});
  });

  test('higher revision wins, including 已吃完 and delete', () {
    final eaten = mergeRecords(
      [row('a', revision: 2, finishedAt: '2026-12-05T01:00:00.000Z')],
      [row('a', revision: 1, name: '旧名字')],
    );
    expect(eaten.single.finishedAt, isNotNull);
    expect(eaten.single.name, '纯牛奶');

    final removed = mergeRecords(
      [row('a', revision: 3, deletedAt: '2026-12-05T02:00:00.000Z')],
      [row('a', revision: 2, finishedAt: '2026-12-05T01:00:00.000Z')],
    );
    expect(removed.single.isDeleted, isTrue);
  });

  test('equal revisions use the later update time', () {
    final merged = mergeRecords(
      [row('a', revision: 2, updatedAt: '2026-12-05T03:00:00.000Z', name: '新名字')],
      [row('a', revision: 2, updatedAt: '2026-12-05T02:00:00.000Z', name: '旧名字')],
    );
    expect(merged.single.name, '新名字');
  });

  test('photos move only when the winning file is missing on one side', () {
    final winner = row('a', imageSha: 'abc');
    expect(planPhoto(winner: winner, remoteSha: 'abc', localFileSha: 'abc'), PhotoAction.none);
    expect(planPhoto(winner: winner, remoteSha: null, localFileSha: 'abc'), PhotoAction.upload);
    expect(planPhoto(winner: winner, remoteSha: 'abc', localFileSha: null), PhotoAction.download);
    expect(
      planPhoto(winner: row('a', imageSha: 'abc', deletedAt: '2026-12-05T00:00:00.000Z'), remoteSha: 'abc', localFileSha: 'abc'),
      PhotoAction.deleteRemote,
    );
    expect(planPhoto(winner: row('a'), remoteSha: 'abc', localFileSha: null), PhotoAction.deleteRemote);
  });

  test('a delete removes the food even if the other phone edited it later', () {
    final settled = settleLedger(
      local: [row('a', revision: 2, deletedAt: '2026-12-05T02:00:00.000Z')],
      remote: [row('a', revision: 9, updatedAt: '2026-12-05T03:00:00.000Z', name: '改过的名字')],
    );
    expect(settled.live, isEmpty);
    expect(settled.removed, ['a']);

    final fromCloud = settleLedger(
      local: [row('b', revision: 4, name: '还在', imageSha: 'pic')],
      remote: const [],
      remoteRemoved: ['b'],
    );
    expect(fromCloud.live, isEmpty);
    expect(fromCloud.removed, ['b']);

    final eaten = settleLedger(
      local: [row('c', revision: 2, finishedAt: '2026-12-05T01:00:00.000Z', imageSha: 'pic')],
      remote: [row('c', revision: 1, imageSha: 'pic')],
    );
    expect(eaten.live.single.finishedAt, isNotNull);
    expect(eaten.live.single.imageSha, 'pic');
    expect(eaten.removed, isEmpty);
  });

  test('latin-1 mojibake of chinese is repaired and does not beat clean text', () {
    final broken = latin1.decode(utf8.encode('冰箱'));
    expect(repairUtf8Mojibake(broken), '冰箱');
    expect(repairUtf8Mojibake('冰箱'), isNull);
    expect(repairUtf8Mojibake('常温'), isNull);

    final merged = mergeRecords(
      [row('a', revision: 1, name: '纯牛奶')],
      [row('a', revision: 8, name: latin1.decode(utf8.encode('纯牛奶')))],
    );
    expect(merged.single.name, '纯牛奶');
  });

  test('webdav reads utf-8 bytes even when the server says iso-8859-1', () async {
    final fake = _FakeClient();
    final payload = jsonEncode({
      'version': 1,
      'records': [
        {
          'syncId': 'a',
          'name': '纯牛奶',
          'productionDate': '2026-11-20',
          'expiryDate': '2026-12-20',
          'storageMethod': 'cold',
          'location': '冰箱',
          'createdAt': '2026-11-20T00:00:00.000Z',
          'updatedAt': '2026-12-05T00:00:00.000Z',
          'revision': 1,
        },
      ],
    });
    fake.body = utf8.encode(payload);
    fake.headersOut = {'content-type': 'application/json; charset=ISO-8859-1'};
    fake.status = 200;
    final client = WebDavClient(
      baseUrl: NutstoreCredentials.webDavUrl,
      email: 'family@example.com',
      appPassword: 'app-secret',
      httpClient: fake,
    );
    final ledger = await client.fetchLedger();
    expect(ledger.records.single.name, '纯牛奶');
    expect(ledger.records.single.location, '冰箱');

    fake.body = utf8.encode(jsonEncode({'version': 2, 'records': [], 'removed': ['gone']}));
    fake.headersOut = {'content-type': 'application/json; charset=ISO-8859-1'};
    final removed = await client.fetchLedger();
    expect(removed.removed, ['gone']);

    fake.status = 404;
    await client.deletePhoto('gone');
    expect(fake.method, 'DELETE');
    expect(fake.uri.toString(), contains('/photos/gone.jpg'));
  });

  test('webdav uses basic auth and the fixed Nutstore folder', () async {
    final fake = _FakeClient();
    final client = WebDavClient(
      baseUrl: NutstoreCredentials.webDavUrl,
      email: 'family@example.com',
      appPassword: 'app-secret',
      httpClient: fake,
    );
    await client.probe();
    expect(fake.method, 'PROPFIND');
    expect(fake.uri.toString(), 'https://dav.jianguoyun.com/dav/');
    expect(fake.headers['Authorization'], startsWith('Basic '));
    expect(fake.headers['Depth'], '0');

    fake.status = 401;
    expect(client.probe(), throwsA(isA<NutstoreException>()));
  });

  test('ledger json round trip keeps sync id and revision', () {
    final record = row('a', revision: 4);
    final encoded = jsonEncode({'version': 1, 'records': [record.toJson()]});
    final decoded = jsonDecode(encoded) as Map<String, Object?>;
    final again = SyncRecord.fromJson((decoded['records'] as List).single as Map<String, Object?>);
    expect(again.syncId, 'a');
    expect(again.revision, 4);
  });
}

class _FakeClient extends http.BaseClient {
  String? method;
  Uri? uri;
  Map<String, String> headers = {};
  Map<String, String> headersOut = {};
  List<int> body = const [];
  int status = 207;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    method = request.method;
    uri = request.url;
    headers = request.headers;
    return http.StreamedResponse(Stream<List<int>>.value(body), status, headers: headersOut);
  }
}
