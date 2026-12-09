import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:prisva_app/features/offline/loopback_header_proxy.dart';

void main() {
  test('LoopbackHeaderProxy injects custom headers, rewrites HLS segments, and blocks unauthorized tokens', () async {
    String? capturedReferer;
    String? capturedUa;
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));

    upstream.listen((req) async {
      capturedReferer = req.headers.value('referer');
      capturedUa = req.headers.value('user-agent');
      if (req.uri.path == '/master.m3u8') {
        req.response.headers.set(
          HttpHeaders.contentTypeHeader,
          'application/vnd.apple.mpegurl',
        );
        req.response.write('#EXTM3U\n#EXTINF:6,\nseg1.ts\n');
      } else {
        req.response.write('CHUNK_BYTES');
      }
      await req.response.close();
    });

    final blockedProdProxy = await LoopbackHeaderProxy.start(
      targetUri: Uri.parse('http://127.0.0.1:${upstream.port}/master.m3u8'),
      headers: const {'Referer': 'https://allowed-origin.example/'},
    );
    expect(blockedProdProxy, isNull);

    final proxy = await LoopbackHeaderProxy.start(
      targetUri: Uri.parse('http://127.0.0.1:${upstream.port}/master.m3u8'),
      headers: const {
        'Referer': 'https://allowed-origin.example/',
        'User-Agent': 'Prisva-Test-Agent/1.0',
      },
      allowLoopbackForTest: true,
    );
    expect(proxy, isNotNull);
    addTearDown(proxy!.dispose);

    final client = HttpClient();
    addTearDown(() => client.close(force: true));

    final badReq = await client.getUrl(
      Uri.parse('http://127.0.0.1:${proxy.entryUri.port}/s/wrong/stream'),
    );
    final badRes = await badReq.close();
    expect(badRes.statusCode, HttpStatus.forbidden);

    final goodReq = await client.getUrl(proxy.entryUri);
    final goodRes = await goodReq.close();
    expect(goodRes.statusCode, HttpStatus.ok);
    final playlistText = await utf8.decodeStream(goodRes);
    expect(capturedReferer, 'https://allowed-origin.example/');
    expect(capturedUa, 'Prisva-Test-Agent/1.0');
    expect(
      playlistText,
      contains('http://127.0.0.1:${proxy.entryUri.port}/s/'),
    );
    expect(playlistText, contains('seg1.ts'));
  });
}
