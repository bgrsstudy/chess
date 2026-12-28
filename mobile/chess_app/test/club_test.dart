import 'dart:convert';
import 'package:chess_app/chess_lobby_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets(
    'Shop confirmation, equipment, challenges and pass on a narrow phone',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      int purchases = 0;
      final client = MockClient((request) async {
        expect(request.headers['Authorization'], 'Bearer test');
        if (request.method == 'POST') {
          final action = jsonDecode(request.body);
          expect(action['action'], 'chest');
          expect(action['tier'], 0);
          purchases++;
          return http.Response('', 200);
        }
        return http.Response(
          jsonEncode({
            'id': 'a',
            'displayName': 'A player',
            'stars': 2,
            'coins': 2100,
            'gems': 200 - purchases * 100,
            'owned': ifOwned(purchases),
            'prices': [100, 200, 520],
            'packs': [10, 25, 50, 100, 200, 520],
            'coinsPerGem': 10,
            'contacts': [],
            'inbox': [],
            'wins': 4,
          }),
          200,
        );
      });
      await tester.pumpWidget(
        MaterialApp(
          home: ChessLobbyScreen(
            client: client,
            token: 'test',
            displayName: 'A player',
            isOwner: false,
            onLogout: () {},
            onPlay:
                (
                  mode, {
                  required difficulty,
                  required tilted,
                  required sound,
                }) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String label) async {
        final item = ['100', 'Equip'].contains(label)
            ? find.text(label).first
            : find.text(label).last;
        await Scrollable.ensureVisible(tester.element(item), alignment: .5);
        await tester.pumpAndSettle();
        await tester.tap(item);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await tap('Shop');
      await tap('100');
      await tap('Cancel');
      expect(purchases, 0);
      await tap('100');
      await tap('Confirm');
      expect(purchases, 1);
      expect(find.text('Owned'), findsOneWidget);
      await tap('Equipment');
      await tap('Boards');
      await tap('Equip');
      expect(
        (await SharedPreferences.getInstance()).getInt('style_a_1'),
        isNotNull,
      );
      await tap('Friends');
      await tap('Inbox');
      expect(find.text('Your inbox is empty'), findsOneWidget);
      await tap('Events');
      expect(find.textContaining('1 / 3 wins'), findsOneWidget);
    },
  );
}

List<String> ifOwned(int count) => count == 0 ? [] : ['0'];
