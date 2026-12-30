import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:health_expert_app/api.dart';
import 'package:health_expert_app/ui/auth_page.dart';
import 'package:health_expert_renderer/health_expert_renderer.dart';
import 'package:material_ui/material_ui.dart';

const Meta _meta = Meta(
  name: 'HealthExpert',
  catalogId: 'c',
  defaultModel: 'deepseek-chat',
  keyProvided: true,
  openers: [],
  membershipLevels: [],
);

AuthResult _resultFor(String username) => AuthResult(
  token: 'tok',
  user: User(
    id: '1',
    username: username,
    role: 'user',
    membershipLevel: 'free',
    isActive: true,
  ),
);

Widget _app({
  Future<AuthResult> Function(String username, String password)? onLogin,
  Future<AuthResult> Function(
    String username,
    String password,
    String? displayName,
  )?
  onRegister,
  void Function(AuthResult result)? onAuthenticated,
}) => MaterialApp(
  theme: HealthTheme.light,
  home: AuthPage(
    meta: _meta,
    onLogin: onLogin ?? (u, p) async => _resultFor(u),
    onRegister: onRegister ?? (u, p, d) async => _resultFor(u),
    onAuthenticated: onAuthenticated ?? (_) {},
  ),
);

Future<void> _fillAndSubmit(
  WidgetTester tester, {
  String username = 'alice',
  String password = 'secret123',
}) async {
  await tester.enterText(find.byKey(const Key('auth-username')), username);
  await tester.enterText(find.byKey(const Key('auth-password')), password);
  await tester.ensureVisible(find.byKey(const Key('auth-submit')));
  await tester.tap(find.byKey(const Key('auth-submit')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('login submits credentials and reports the result', (
    tester,
  ) async {
    AuthResult? got;
    String? sentUser;
    await tester.pumpWidget(
      MaterialApp(
        theme: HealthTheme.light,
        home: AuthPage(
          meta: const Meta(
            name: 'HealthExpert',
            catalogId: 'c',
            defaultModel: 'deepseek-chat',
            keyProvided: true,
            openers: [],
            membershipLevels: [],
          ),
          onLogin: (u, p) async {
            sentUser = u;
            return AuthResult(
              token: 'tok',
              user: User(
                id: '1',
                username: u,
                role: 'user',
                membershipLevel: 'free',
                isActive: true,
              ),
            );
          },
          onRegister: (u, p, d) async => throw UnimplementedError(),
          onAuthenticated: (r) => got = r,
        ),
      ),
    );
    await _fillAndSubmit(tester);
    expect(sentUser, 'alice');
    expect(got?.token, 'tok');
  });

  testWidgets('register mode passes the display name to onRegister', (
    tester,
  ) async {
    AuthResult? got;
    String? sentUser;
    String? sentPassword;
    String? sentDisplay;
    await tester.pumpWidget(
      _app(
        onRegister: (u, p, d) async {
          sentUser = u;
          sentPassword = p;
          sentDisplay = d;
          return _resultFor(u);
        },
        onAuthenticated: (r) => got = r,
      ),
    );
    await tester.ensureVisible(find.byKey(const Key('auth-toggle')));
    await tester.tap(find.byKey(const Key('auth-toggle')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('auth-username')), 'bob');
    await tester.enterText(find.byKey(const Key('auth-password')), 'secret123');
    await tester.enterText(find.byKey(const Key('auth-display-name')), '小博');
    await tester.ensureVisible(find.byKey(const Key('auth-submit')));
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();
    expect(sentUser, 'bob');
    expect(sentPassword, 'secret123');
    expect(sentDisplay, '小博');
    expect(got?.token, 'tok');
  });

  testWidgets('a 401 shows the invalid-credentials message', (tester) async {
    await tester.pumpWidget(
      _app(
        onLogin: (u, p) async =>
            throw const ApiException(401, 'Invalid credentials'),
      ),
    );
    await _fillAndSubmit(tester, password: 'wrong');
    expect(find.text('用户名或密码错误'), findsOneWidget);
  });

  testWidgets('a 403 Account disabled shows the disabled message', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        onLogin: (u, p) async =>
            throw const ApiException(403, 'Account disabled'),
      ),
    );
    await _fillAndSubmit(tester);
    expect(find.text('账号已被禁用，请联系管理员'), findsOneWidget);
  });

  testWidgets('a 403 Account deleted shows the deleted message', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        onLogin: (u, p) async =>
            throw const ApiException(403, 'Account deleted'),
      ),
    );
    await _fillAndSubmit(tester);
    expect(find.text('账号已被删除'), findsOneWidget);
  });

  testWidgets('a 429 shows the rate-limit message', (tester) async {
    await tester.pumpWidget(
      _app(
        onLogin: (u, p) async => throw const ApiException(429, 'Too many'),
      ),
    );
    await _fillAndSubmit(tester);
    expect(find.text('登录失败次数过多，请稍后再试'), findsOneWidget);
  });

  testWidgets('a 409 shows the username-taken message', (tester) async {
    await tester.pumpWidget(
      _app(
        onRegister: (u, p, d) async =>
            throw const ApiException(409, 'Username exists'),
      ),
    );
    await tester.tap(find.byKey(const Key('auth-toggle')));
    await tester.pumpAndSettle();
    await _fillAndSubmit(tester);
    expect(find.text('用户名已存在'), findsOneWidget);
  });

  testWidgets('another ApiException shows its own message', (tester) async {
    await tester.pumpWidget(
      _app(
        onLogin: (u, p) async => throw const ApiException(500, '服务器开小差了'),
      ),
    );
    await _fillAndSubmit(tester);
    expect(find.text('服务器开小差了'), findsOneWidget);
  });

  testWidgets('a network failure shows the connection message', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(onLogin: (u, p) async => throw Exception('connection refused')),
    );
    await _fillAndSubmit(tester);
    expect(find.text('无法连接服务器，请稍后重试'), findsOneWidget);
  });

  testWidgets('empty fields do not submit', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      _app(
        onLogin: (u, p) async {
          calls += 1;
          return _resultFor(u);
        },
      ),
    );
    await tester.ensureVisible(find.byKey(const Key('auth-submit')));
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('auth-username')), 'alice');
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('auth-password')), 'secret123');
    await tester.enterText(find.byKey(const Key('auth-username')), '   ');
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();
    expect(calls, 0);
  });

  testWidgets('the form is busy while submitting and ignores extra taps', (
    tester,
  ) async {
    final Completer<AuthResult> completer = Completer<AuthResult>();
    var calls = 0;
    AuthResult? got;
    await tester.pumpWidget(
      _app(
        onLogin: (u, p) {
          calls += 1;
          return completer.future;
        },
        onAuthenticated: (r) => got = r,
      ),
    );
    await tester.enterText(find.byKey(const Key('auth-username')), 'alice');
    await tester.enterText(find.byKey(const Key('auth-password')), 'secret123');
    await tester.ensureVisible(find.byKey(const Key('auth-submit')));
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pump();
    expect(find.text('请稍候…'), findsOneWidget);
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pump();
    expect(calls, 1);
    completer.complete(_resultFor('alice'));
    await tester.pumpAndSettle();
    expect(got?.token, 'tok');
    expect(find.text('请稍候…'), findsNothing);
  });
}
