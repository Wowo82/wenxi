import 'package:asterlink/core/json.dart';
import 'package:asterlink/data/http.dart';
import 'package:asterlink/data/providers/c139.dart';
import 'package:asterlink/domain/auth.dart';
import 'package:asterlink/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support.dart';

HttpResult _ok(Json data) => jsonResponse({'resultCode': '0', 'data': data});

ParsedLink _link() => ParsedLink(
  source: 'https://yun.139.com/shareweb/#/w/i/2yA8ywQ6cho0g',
  url: 'https://yun.139.com/shareweb/#/w/i/2yA8ywQ6cho0g',
  kind: LinkKind.cloudShare,
  platform: CloudPlatform.c139,
  shareId: '2yA8ywQ6cho0g',
  passcode: 'anmc',
);

Json _general() => {
  'getOutLinkGeneralResp': {
    'outLinkGeneral': [
      {'linkID': '2yA8ywQ6cho0g', 'lkName': '手机动态壁纸', 'passwd': ''},
    ],
  },
};

Json _listing({required String presentUrl}) => {
  'coLst': [
    {
      'coID': 'video-1',
      'coName': '伽罗神女.mp4',
      'coSize': '100',
      'coSuffix': 'mp4',
      'presentURL': presentUrl,
    },
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('139 guests download a shared video from its playable address', () async {
    const address =
        'https://hhhtkdhls.mcloud.139.com/v3/hls/1/playlist.m3u8?ci=fixture';
    final http = FakeHttp((r) {
      if (r.uri.path.endsWith('/IOutLink/getOutLinkGeneral')) {
        return _ok(_general());
      }
      if (r.uri.path.endsWith('/IOutLink/getOutLinkInfoV6')) {
        return _ok(_listing(presentUrl: address));
      }
      throw StateError('Unexpected fixture request ${r.uri.path}');
    });
    final connector = C139Connector(http);
    final session = await connector.openShare(_link(), null);
    final file = (await connector.list(session, session.rootId, null)).single;
    expect(file.name, '伽罗神女.mp4');

    final spec = await connector.download(session, file, null);
    expect(spec.url, address);
    expect(spec.fileName, '伽罗神女.mp4');
    // The playable address is a transcode, so its size is not the source size.
    expect(spec.expectedSize, 0);
    expect(spec.headers['Referer'], 'https://yun.139.com/');
    expect(
      http.calls.where(
        (r) => r.uri.path.endsWith('/IOutLink/getOutLinkInfoV6'),
      ),
      hasLength(2),
    );
  });

  test(
    '139 guests get a login hint for shared files that are not video',
    () async {
      final http = FakeHttp((r) {
        if (r.uri.path.endsWith('/IOutLink/getOutLinkGeneral')) {
          return _ok(_general());
        }
        if (r.uri.path.endsWith('/IOutLink/getOutLinkInfoV6')) {
          return _ok(_listing(presentUrl: ''));
        }
        throw StateError('Unexpected fixture request ${r.uri.path}');
      });
      final connector = C139Connector(http);
      final session = await connector.openShare(_link(), null);
      final file = (await connector.list(session, session.rootId, null)).single;
      await expectLater(
        connector.download(session, file, null),
        throwsA(
          isA<AccountLoginRequired>().having(
            (error) => error.message,
            'message',
            contains('只有视频支持免登录播放和下载'),
          ),
        ),
      );
    },
  );
}
