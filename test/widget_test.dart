import 'package:bicone/app.dart';
import 'package:bicone/services/auth_service.dart';
import 'package:bicone/services/storage_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

class _OfflineAuth extends AuthService {
  _OfflineAuth() : super(StorageService());

  @override
  AuthState get state => AuthState.qrReady;

  @override
  String get qrUrl => 'https://example.invalid/login';

  @override
  Future<void> generateQRCode() async {}
}

void main() {
  testWidgets('Mac login shows a QR code at both supported window sizes', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 720);
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthService>(
        create: (_) => _OfflineAuth(),
        child: const BiConeApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('扫码登录'), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);

    tester.view.physicalSize = const Size(800, 600);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('等待扫码...'));
    await tester.pumpAndSettle();
    expect(find.text('等待扫码...').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
