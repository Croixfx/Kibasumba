import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:kibasumba/auth_storage.dart';
import 'package:kibasumba/main.dart';
import 'package:kibasumba/screens/login_screen.dart'
    show kMothersOnlyNotice, kWrongLoginMessage;

const _phone = '0781234567';
const _password = 'secret-pass';

const _pregnancyJson = {
  'id': 1,
  'full_name': 'Mukamana Alice',
  'age': 25,
  'gravida': 1,
  'parity': 0,
  'lmp_date': '2026-10-01',
  'is_lmp_estimated': false,
  'edd_date': '2027-07-08',
  'province': '',
  'district': '',
  'hospital': '',
  'health_centre': '',
  'health_post': '',
  'current_week': 10,
};

/// A stand-in for the Django API. Set [pregnancy] to null for an account
/// with no pregnancy record yet.
class _FakeBackend {
  Map<String, dynamic>? pregnancy;

  /// Test users offered by a development backend; null behaves like
  /// production, where the dev-login address does not exist (404).
  final List<Map<String, String>>? devUsers;

  /// Who the account that logs in is; anything but a woman is staff.
  final String role;

  /// Set to 401 to make the next logins fail like a wrong password.
  int? loginFails;
  final requests = <String>[];
  final bodies = <String, Map<String, dynamic>>{};

  _FakeBackend({this.pregnancy, this.devUsers, this.role = 'woman'});

  Future<http.Response> handle(http.Request request) async {
    final key = '${request.method} ${request.url.path}';
    requests.add(key);
    if (request.body.isNotEmpty) {
      bodies[key] = jsonDecode(request.body) as Map<String, dynamic>;
    }
    http.Response json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

    switch (key) {
      case 'GET /api/auth/dev-login/':
        return devUsers == null
            ? json({'detail': 'Not found.'}, 404)
            : json({'users': devUsers});
      case 'POST /api/auth/dev-login/':
        // Like the real backend, the mother with a record comes with one.
        pregnancy = request.body.contains('mother-pregnant')
            ? _pregnancyJson
            : null;
        return json({'token': 'test-token', 'phone_number': _phone});
      case 'POST /api/auth/request-otp/':
        return json({'message': 'OTP sent'});
      case 'POST /api/auth/login/' when loginFails != null:
        return json({'error': 'Invalid phone number or password.'}, loginFails!);
      case 'POST /api/auth/verify-otp/':
      case 'POST /api/auth/login/':
        return json({
          'token': 'test-token',
          'phone_number': _phone,
          'role': role,
        });
      case 'GET /api/auth/me/':
        return json({'role': role, 'phone_number': _phone});
      case 'GET /api/pregnancy/active/':
        return pregnancy == null
            ? json({'has_pregnancy': false}, 404)
            : json(pregnancy!);
    }
    return json({'error': 'unexpected $key'}, 500);
  }
}

/// Runs [body] with the app's HTTP calls answered by [backend].
Future<void> _withBackend(_FakeBackend backend, Future<void> Function() body) =>
    http.runWithClient(body, () => MockClient(backend.handle));

Finder _field(int index) => find.byType(TextField).at(index);

Future<void> _logIn(WidgetTester tester) async {
  await tester.enterText(_field(0), _phone);
  await tester.enterText(_field(1), _password);
  await tester.tap(find.widgetWithText(ElevatedButton, 'Injira'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await AuthStorage.clearSession();
  });

  testWidgets('first screen is login: phone, password, and a sign-up link', (
    tester,
  ) async {
    await _withBackend(_FakeBackend(), () async {
      await tester.pumpWidget(const KibasumbaApp());
      await tester.pumpAndSettle();

      expect(find.text('Numero ya telefoni'), findsOneWidget);
      expect(find.text("Ijambo ry'ibanga"), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Injira'), findsOneWidget);
      expect(find.text('Fungura konti'), findsOneWidget); // the sign-up tab
    });
  });

  const devUsers = [
    {
      'key': 'mother-new',
      'label': 'Mother, no pregnancy record yet',
      'role': 'woman',
      'phone_number': '0700000101',
    },
    {
      'key': 'mother-pregnant',
      'label': 'Mother, 10 weeks pregnant, 1 ANC visit',
      'role': 'woman',
      'phone_number': '0700000102',
    },
    {
      'key': 'midwife',
      'label': 'Midwife',
      'role': 'midwife',
      'phone_number': '0700000201',
    },
  ];

  testWidgets('no test-user links when the backend does not offer them', (
    tester,
  ) async {
    await _withBackend(_FakeBackend(devUsers: null), () async {
      await tester.pumpWidget(const KibasumbaApp());
      await tester.pumpAndSettle();

      expect(find.textContaining('Test users'), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);
    });
  });

  testWidgets('test-user link logs in as that mother in one tap', (
    tester,
  ) async {
    final backend = _FakeBackend(devUsers: devUsers);
    await _withBackend(backend, () async {
      await tester.pumpWidget(const KibasumbaApp());
      await tester.pumpAndSettle();

      // Mothers only: the midwife belongs to the web portal.
      expect(find.textContaining('Test users'), findsOneWidget);
      expect(find.textContaining('Mother, no pregnancy'), findsOneWidget);
      expect(find.textContaining('10 weeks pregnant'), findsOneWidget);
      expect(find.textContaining('Midwife'), findsNothing);

      await tester.ensureVisible(find.textContaining('Mother, no pregnancy'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Mother, no pregnancy'));
      await tester.pumpAndSettle();
      expect(backend.bodies['POST /api/auth/dev-login/'], {'key': 'mother-new'});
      expect(find.text("Nta makuru y'inda arabikwa"), findsOneWidget);
      // No password was typed or sent.
      expect(backend.requests, isNot(contains('POST /api/auth/login/')));
    });
  });

  testWidgets('test-user link for the pregnant mother opens her dashboard', (
    tester,
  ) async {
    await _withBackend(_FakeBackend(devUsers: devUsers), () async {
      await tester.pumpWidget(const KibasumbaApp());
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.textContaining('10 weeks pregnant'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('10 weeks pregnant'));
      await tester.pumpAndSettle();
      expect(find.text('Mukamana Alice'), findsOneWidget);
      expect(find.textContaining('Pakurura Ifishi'), findsOneWidget);
    });
  });

  testWidgets('login with no pregnancy lands on the dashboard empty state', (
    tester,
  ) async {
    final backend = _FakeBackend(pregnancy: null);
    await _withBackend(backend, () async {
      await tester.pumpWidget(const KibasumbaApp());
      await tester.pumpAndSettle();
      await _logIn(tester);

      expect(find.text("Nta makuru y'inda arabikwa"), findsOneWidget);
      expect(find.text("Uzuza amakuru y'inda"), findsOneWidget);
      // Not sent to the pregnancy form, and no Ifishi to download yet.
      expect(find.text("Amakuru y'inda"), findsNothing);
      expect(find.textContaining('Pakurura Ifishi'), findsNothing);
    });
  });

  testWidgets('login with a pregnancy shows the dashboard', (tester) async {
    final backend = _FakeBackend(pregnancy: _pregnancyJson);
    await _withBackend(backend, () async {
      await tester.pumpWidget(const KibasumbaApp());
      await tester.pumpAndSettle();
      await _logIn(tester);

      expect(find.text('Mukamana Alice'), findsOneWidget);
      expect(find.textContaining('Pakurura Ifishi'), findsOneWidget);
      expect(find.text("Nta makuru y'inda arabikwa"), findsNothing);
    });
  });

  testWidgets('sign up: phone + password, then the code, then the dashboard', (
    tester,
  ) async {
    final backend = _FakeBackend(pregnancy: null);
    await _withBackend(backend, () async {
      await tester.pumpWidget(const KibasumbaApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Fungura konti'));
      await tester.pumpAndSettle();

      // Screen 1: both fields together; nothing is saved yet.
      await tester.enterText(_field(0), _phone);
      await tester.enterText(_field(1), _password);
      await tester.enterText(_field(2), _password); // confirm
      await tester.tap(find.widgetWithText(ElevatedButton, 'Komeza'));
      await tester.pumpAndSettle();

      // The password is not sent when the code is requested.
      expect(
        backend.bodies['POST /api/auth/request-otp/'],
        {'phone_number': _phone},
      );

      // Screen 2: only the code.
      expect(find.byType(TextField), findsOneWidget);
      await tester.enterText(_field(0), '123456');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Emeza'));
      await tester.pumpAndSettle();

      // Code and password go together, and there is no separate
      // set-password step.
      expect(backend.bodies['POST /api/auth/verify-otp/'], {
        'phone_number': _phone,
        'code': '123456',
        'password': _password,
      });
      expect(backend.requests.any((r) => r.contains('set-password')), isFalse);

      // Straight to the dashboard (empty account), with no way back.
      expect(find.text("Nta makuru y'inda arabikwa"), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);
    });
  });

  testWidgets('short password is rejected before a code is requested', (
    tester,
  ) async {
    final backend = _FakeBackend();
    await _withBackend(backend, () async {
      await tester.pumpWidget(const KibasumbaApp());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fungura konti'));
      await tester.pumpAndSettle();

      await tester.enterText(_field(0), _phone);
      await tester.enterText(_field(1), '123');
      await tester.enterText(_field(2), '123');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Komeza'));
      await tester.pumpAndSettle();

      expect(find.textContaining('byibura inyuguti 6'), findsWidgets);
      expect(backend.requests, isNot(contains('POST /api/auth/request-otp/')));
    });
  });

  testWidgets('mismatched passwords are rejected before a code is requested', (
    tester,
  ) async {
    final backend = _FakeBackend();
    await _withBackend(backend, () async {
      await tester.pumpWidget(const KibasumbaApp());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fungura konti'));
      await tester.pumpAndSettle();

      await tester.enterText(_field(0), _phone);
      await tester.enterText(_field(1), _password);
      await tester.enterText(_field(2), 'something-else');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Komeza'));
      await tester.pumpAndSettle();

      expect(find.text("Amagambo y'ibanga ntahuye"), findsOneWidget);
      expect(backend.requests, isNot(contains('POST /api/auth/request-otp/')));
    });
  });

  testWidgets('the tabs switch between login and sign-up on one screen', (
    tester,
  ) async {
    await _withBackend(_FakeBackend(), () async {
      await tester.pumpWidget(const KibasumbaApp());
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNWidgets(2)); // phone, password

      await tester.tap(find.text('Fungura konti'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNWidgets(3)); // + confirm
      expect(find.widgetWithText(ElevatedButton, 'Komeza'), findsOneWidget);

      await tester.tap(find.text('Injira'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNWidgets(2));
      expect(find.widgetWithText(ElevatedButton, 'Injira'), findsOneWidget);
    });
  });

  testWidgets('"remember me" shows on the login tab only', (tester) async {
    await _withBackend(_FakeBackend(), () async {
      await tester.pumpWidget(const KibasumbaApp());
      await tester.pumpAndSettle();
      expect(find.text('Guma winjiye'), findsOneWidget);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);

      await tester.tap(find.text('Fungura konti'));
      await tester.pumpAndSettle();
      expect(find.text('Guma winjiye'), findsNothing);
      expect(find.byType(Switch), findsNothing);

      await tester.tap(find.text('Injira'));
      await tester.pumpAndSettle();
      expect(find.text('Guma winjiye'), findsOneWidget);
    });
  });

  testWidgets('remember me on keeps the login on the device', (tester) async {
    final backend = _FakeBackend(pregnancy: _pregnancyJson);
    await _withBackend(backend, () async {
      await tester.pumpWidget(const KibasumbaApp());
      await tester.pumpAndSettle();
      await _logIn(tester);

      expect(
        await const FlutterSecureStorage().read(key: 'auth_token'),
        'test-token',
      );
    });
  });

  testWidgets('remember me off signs in without saving the login', (
    tester,
  ) async {
    final backend = _FakeBackend(pregnancy: _pregnancyJson);
    await _withBackend(backend, () async {
      await tester.pumpWidget(const KibasumbaApp());
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch)); // turn "Guma winjiye" off
      await tester.pumpAndSettle();
      await _logIn(tester);

      // She is in, for this run...
      expect(find.text('Mukamana Alice'), findsOneWidget);
      expect(await AuthStorage.readToken(), 'test-token');
      // ...but nothing is kept on the device for next time.
      expect(await const FlutterSecureStorage().read(key: 'auth_token'), isNull);
    });
  });

  test('turning remember me off also forgets an earlier saved login', () async {
    FlutterSecureStorage.setMockInitialValues({'auth_token': 'old-token'});
    await AuthStorage.saveSession('new-token', '0781234567', remember: false);

    expect(await AuthStorage.readToken(), 'new-token');
    expect(await const FlutterSecureStorage().read(key: 'auth_token'), isNull);

    await AuthStorage.clearSession();
    expect(await AuthStorage.readToken(), isNull);
  });

  testWidgets('wrong password: message shown, password cleared, retry works', (
    tester,
  ) async {
    final backend = _FakeBackend(pregnancy: _pregnancyJson)..loginFails = 401;
    await _withBackend(backend, () async {
      await tester.pumpWidget(const KibasumbaApp());
      await tester.pumpAndSettle();
      await _logIn(tester);

      expect(find.text(kWrongLoginMessage), findsOneWidget);
      expect(tester.widget<TextField>(_field(0)).controller!.text, _phone);
      expect(tester.widget<TextField>(_field(1)).controller!.text, isEmpty);
      expect(tester.widget<TextField>(_field(1)).focusNode!.hasFocus, isTrue);

      backend.loginFails = null;
      await tester.enterText(_field(1), _password);
      await tester.ensureVisible(find.widgetWithText(ElevatedButton, 'Injira'));
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Injira'));
      await tester.pumpAndSettle();
      expect(find.text('Mukamana Alice'), findsOneWidget);
    });
  });

  testWidgets('a staff account is refused at login and nothing is saved', (
    tester,
  ) async {
    final backend = _FakeBackend(role: 'midwife');
    await _withBackend(backend, () async {
      await tester.pumpWidget(const KibasumbaApp());
      await tester.pumpAndSettle();
      await _logIn(tester);

      expect(find.text(kMothersOnlyNotice), findsOneWidget);
      expect(find.textContaining('dashboard ya mubuzi'), findsNothing);
      expect(find.widgetWithText(ElevatedButton, 'Injira'), findsOneWidget);
      expect(await AuthStorage.readToken(), isNull);
      expect(backend.requests, isNot(contains('GET /api/auth/me/')));
    });
  });

  testWidgets('a staff login saved on the device is signed out at start', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({'auth_token': 'staff-token'});
    await _withBackend(_FakeBackend(role: 'admin'), () async {
      await tester.pumpWidget(const KibasumbaApp());
      await tester.pumpAndSettle();

      expect(find.text(kMothersOnlyNotice), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Injira'), findsOneWidget);
      expect(await AuthStorage.readToken(), isNull);
    });
  });

  // A phone's keyboard takes about half the screen. Sizes are logical pixels.
  for (final (name, size, keyboard) in const [
    ('a normal phone', Size(390, 844), 340.0),
    ('a small phone', Size(360, 640), 300.0),
    ('a phone held sideways', Size(740, 360), 200.0),
  ]) {
    testWidgets('keyboard on $name: fields stay usable, nothing breaks', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final visibleBottom = size.height - keyboard;

      Future<void> openKeyboard() async {
        tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
        await tester.pumpAndSettle();
      }

      Future<void> closeKeyboard() async {
        tester.view.viewInsets = FakeViewPadding.zero;
        await tester.pumpAndSettle();
      }

      Future<void> typeWithKeyboard(int index, String text) async {
        await tester.ensureVisible(_field(index));
        await tester.pumpAndSettle();
        await tester.pumpAndSettle();
        await tester.tap(_field(index));
        await openKeyboard();
        tester.testTextInput.enterText(text);
        await tester.pumpAndSettle();
        final field = tester.widget<EditableText>(
          find.descendant(
            of: _field(index),
            matching: find.byType(EditableText),
          ),
        );
        expect(field.controller.text, text);
        expect(field.focusNode.hasFocus, isTrue, reason: 'lost focus');
        final rect = tester.getRect(_field(index));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.bottom, lessThanOrEqualTo(visibleBottom + 0.5),
            reason: 'field $index is behind the keyboard');
      }

      Future<void> reach(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.pumpAndSettle();
        expect(tester.getRect(finder).bottom,
            lessThanOrEqualTo(visibleBottom + 0.5));
      }

      await _withBackend(_FakeBackend(), () async {
        await tester.pumpWidget(const KibasumbaApp());
        await tester.pumpAndSettle();

        // Login.
        await typeWithKeyboard(0, _phone);
        await typeWithKeyboard(1, _password);
        await reach(find.widgetWithText(ElevatedButton, 'Injira'));
        await closeKeyboard();
        expect(tester.widget<TextField>(_field(1)).controller!.text, _password);

        // Sign-up, then the code screen.
        await tester.ensureVisible(find.text('Fungura konti'));
        await tester.pumpAndSettle();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Fungura konti'));
        await tester.pumpAndSettle();
        await typeWithKeyboard(0, _phone);
        await typeWithKeyboard(1, _password);
        await typeWithKeyboard(2, _password);
        final next = find.widgetWithText(ElevatedButton, 'Komeza');
        await reach(next);
        await tester.tap(next);
        await tester.pumpAndSettle();
        await closeKeyboard();

        await typeWithKeyboard(0, '123456');
        await reach(find.widgetWithText(ElevatedButton, 'Emeza'));
        await closeKeyboard();
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('pull to refresh picks up a record the midwife entered', (
    tester,
  ) async {
    final backend = _FakeBackend(pregnancy: null);
    await _withBackend(backend, () async {
      await tester.pumpWidget(const KibasumbaApp());
      await tester.pumpAndSettle();
      await _logIn(tester);
      expect(find.text("Nta makuru y'inda arabikwa"), findsOneWidget);

      backend.pregnancy = _pregnancyJson;
      await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
      await tester.pumpAndSettle();

      expect(find.text('Mukamana Alice'), findsOneWidget);
      expect(find.text("Nta makuru y'inda arabikwa"), findsNothing);
    });
  });
}
