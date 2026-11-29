import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:overtone/core/app_navigator.dart';
import 'package:overtone/core/session/session_expiry_bus.dart';
import 'package:overtone/core/source/music_platform.dart';
import 'package:overtone/features/auth/session_expiry_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<GoRouter> _pumpGate(WidgetTester tester) async {
  final router = GoRouter(
    navigatorKey: overtoneNavigatorKey,
    initialLocation: '/home',
    routes: [
      GoRoute(
        path: '/home',
        builder: (_, _) => const Scaffold(body: Text('首页')),
      ),
      GoRoute(
        path: '/login',
        builder: (_, _) => const Scaffold(body: Text('酷狗登录页')),
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => SessionExpiryGate(
          router: router,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    ),
  );
  await tester.pump();
  return router;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    sessionExpiryBus.resetForTest();
    addTearDown(sessionExpiryBus.resetForTest);
  });

  testWidgets('会话过期上报后弹出确认框，取消即关闭', (tester) async {
    await _pumpGate(tester);

    sessionExpiryBus.report(MusicPlatform.kugou, '20017');
    await tester.pumpAndSettle();

    expect(find.text('登录已过期'), findsOneWidget);
    expect(find.text('重新登录'), findsOneWidget);

    // 同一源重复上报不应叠第二个窗。
    sessionExpiryBus.report(MusicPlatform.kugou, '20017');
    await tester.pumpAndSettle();
    expect(find.text('登录已过期'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(find.text('登录已过期'), findsNothing);
    // 取消后该源已处理完，允许下次再上报。
    expect(sessionExpiryBus.pending, isEmpty);
  });

  testWidgets('选择重新登录后跳到对应源登录页', (tester) async {
    await _pumpGate(tester);

    sessionExpiryBus.report(MusicPlatform.kugou, '20017');
    await tester.pumpAndSettle();

    await tester.tap(find.text('重新登录'));
    await tester.pumpAndSettle();

    expect(find.text('登录已过期'), findsNothing);
    expect(find.text('酷狗登录页'), findsOneWidget);
  });
}