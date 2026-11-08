import 'dart:convert';

import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mycents/data/iden_auth.dart';

String _jwt(Map<String, dynamic> claims) {
  String part(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return '${part({'alg': 'RS256'})}.${part(claims)}.sig';
}

final _idToken = _jwt({'sub': 'u-1', 'email': 'ann@x.org', 'name': 'Ann'});

class FakeAppAuth implements FlutterAppAuth {
  int refreshes = 0;
  bool cancel = false;
  Object? refreshError;
  final List<String?> refreshTokensSeen = [];

  @override
  Future<AuthorizationTokenResponse> authorizeAndExchangeCode(
      AuthorizationTokenRequest request) async {
    if (cancel) {
      throw FlutterAppAuthUserCancelledException(
        code: 'user_cancelled',
        platformErrorDetails: FlutterAppAuthPlatformErrorDetails(),
      );
    }
    return AuthorizationTokenResponse('at-1', 'rt-1',
        DateTime.now().add(const Duration(minutes: 10)), _idToken, 'Bearer', null, null, null);
  }

  @override
  Future<TokenResponse> token(TokenRequest request) async {
    refreshes++;
    refreshTokensSeen.add(request.refreshToken);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    if (refreshError != null) throw refreshError!;
    return TokenResponse('at-$refreshes-new', 'rt-$refreshes-new',
        DateTime.now().add(const Duration(minutes: 10)), null, 'Bearer', null, null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeAppAuth appAuth;
  late List<http.Request> posts;

  IdenAuth make({bool configured = true}) => IdenAuth(
        appAuth: appAuth,
        storage: const FlutterSecureStorage(),
        configured: configured,
        client: MockClient((r) async {
          posts.add(r);
          return http.Response('', 200);
        }),
      );

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    appAuth = FakeAppAuth();
    posts = [];
  });

  test('not configured: never claims a session, so Firebase is used', () async {
    FlutterSecureStorage.setMockInitialValues({'iden.refresh_token': 'stale'});
    expect(await make(configured: false).hasSession(), isFalse);
  });

  test('sign-in stores tokens and reads the profile from the ID token', () async {
    final auth = make();
    final profile = await auth.signIn();
    expect(profile?.sub, 'u-1');
    expect(profile?.email, 'ann@x.org');
    expect(await auth.accessToken(), 'at-1');
    expect(appAuth.refreshes, 0);

    // A fresh instance (next launch) restores it from secure storage.
    final next = make();
    expect(await next.hasSession(), isTrue);
    expect((await next.profile())?.name, 'Ann');
  });

  test('closing the browser is not an error', () async {
    appAuth.cancel = true;
    expect(await make().signIn(), isNull);
    expect(await make().hasSession(), isFalse);
  });

  test('expired access token: concurrent callers share ONE refresh', () async {
    FlutterSecureStorage.setMockInitialValues({
      'iden.access_token': 'old',
      'iden.refresh_token': 'rt-0',
      'iden.id_token': _idToken,
      'iden.expires_at': DateTime.now().subtract(const Duration(minutes: 1)).toIso8601String(),
    });
    final auth = make();
    final tokens = await Future.wait([auth.accessToken(), auth.accessToken(), auth.accessToken()]);
    expect(tokens, everyElement('at-1-new'));
    expect(appAuth.refreshes, 1);
    expect(appAuth.refreshTokensSeen, ['rt-0']);
    // The rotated refresh token is what the next refresh would spend.
    expect(await const FlutterSecureStorage().read(key: 'iden.refresh_token'), 'rt-1-new');
  });

  test('invalid_grant ends the session; other failures keep it', () async {
    FlutterSecureStorage.setMockInitialValues({
      'iden.refresh_token': 'rt-0',
      'iden.expires_at': DateTime(2000).toIso8601String(),
    });
    appAuth.refreshError = FlutterAppAuthPlatformException(
      code: 'token_failed',
      platformErrorDetails: FlutterAppAuthPlatformErrorDetails(error: 'temporarily_unavailable'),
    );
    final auth = make();
    await expectLater(auth.accessToken(), throwsA(isA<FlutterAppAuthPlatformException>()));
    expect(await auth.hasSession(), isTrue);

    appAuth.refreshError = FlutterAppAuthPlatformException(
      code: 'token_failed',
      platformErrorDetails: FlutterAppAuthPlatformErrorDetails(error: 'invalid_grant'),
    );
    expect(await auth.accessToken(), isNull);
    expect(await auth.hasSession(), isFalse);
  });

  test('sign-out revokes the refresh token at IDEN and forgets everything', () async {
    final auth = make();
    await auth.signIn();
    await auth.signOut();
    expect(await auth.hasSession(), isFalse);
    expect(await make().hasSession(), isFalse);
    expect(posts.single.url.path, '/oauth2/revoke');
    expect(posts.single.bodyFields['token'], 'rt-1');
    expect(posts.single.bodyFields['token_type_hint'], 'refresh_token');
  });
}
