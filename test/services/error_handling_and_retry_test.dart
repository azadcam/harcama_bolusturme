import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:harcama_bolusturme/data/ortak_repository.dart';
import 'package:harcama_bolusturme/services/ortak_error_mapper.dart';
import 'package:harcama_bolusturme/widgets/ortak_error_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('OrtakErrorMapper [D9]', () {
    test('tum hata turlerini dogru Turkce mesaj ve sinifa esler', () {
      final st = StackTrace.current;

      final network = OrtakErrorMapper.map(
        const SocketException('No route to host'),
        st,
        context: 'test',
      );
      expect(network.type, OrtakErrorType.network);
      expect(network.message, contains('İnternet'));

      final timeout = OrtakErrorMapper.map(
        TimeoutException('timeout'),
        st,
        context: 'test',
      );
      expect(timeout.type, OrtakErrorType.network);

      final permission = OrtakErrorMapper.map(
        const PostgrestException(message: '', code: '42501'),
        st,
        context: 'test',
      );
      expect(permission.type, OrtakErrorType.permission);
      expect(permission.message, contains('yetkiniz'));

      final notFound = OrtakErrorMapper.map(
        const PostgrestException(message: '', code: 'PGRST116'),
        st,
        context: 'test',
      );
      expect(notFound.type, OrtakErrorType.notFound);
      expect(notFound.message, contains('bulunamadı'));

      final validation = OrtakErrorMapper.map(
        const PostgrestException(message: 'Tutar sıfır olamaz.', code: '23514'),
        st,
        context: 'test',
      );
      expect(validation.type, OrtakErrorType.validation);
      expect(validation.message, 'Tutar sıfır olamaz.');

      final storagePermission = OrtakErrorMapper.map(
        const StorageException('Forbidden', statusCode: '403'),
        st,
        context: 'test',
      );
      expect(storagePermission.type, OrtakErrorType.permission);

      final storageNotFound = OrtakErrorMapper.map(
        const StorageException('Not found', statusCode: '404'),
        st,
        context: 'test',
      );
      expect(storageNotFound.type, OrtakErrorType.notFound);

      final unexpected = OrtakErrorMapper.map(
        StateError('boom'),
        st,
        context: 'test',
        fallbackMessage: 'Özel yedek mesaj',
      );
      expect(unexpected.type, OrtakErrorType.unexpected);
      expect(unexpected.message, 'Özel yedek mesaj');
    });

    test('hassas verileri (IBAN, JWT, Bearer) log mesajinda maskeler', () {
      const raw =
          'Error for TR33 0006 1005 1978 6457 8413 26 with Bearer secret123 '
          'and eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTYifQ.sigXYZ';
      final sanitized = OrtakErrorMapper.sanitizeLogMessage(raw);
      expect(sanitized, isNot(contains('TR33')));
      expect(sanitized, isNot(contains('secret123')));
      expect(sanitized, isNot(contains('eyJhbGci')));
      expect(sanitized, contains('[IBAN_MASKED]'));
      expect(sanitized, contains('Bearer [MASKED]'));
      expect(sanitized, contains('[JWT_MASKED]'));
    });
  });

  testWidgets(
    'OrtakErrorView mesaji gosterir ve Tekrar Dene callback cagirir',
    (tester) async {
      var retried = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OrtakErrorView(
              message: 'Gruplar yüklenemedi.',
              onRetry: () => retried = true,
            ),
          ),
        ),
      );

      expect(find.text('Gruplar yüklenemedi.'), findsOneWidget);
      expect(find.text('Tekrar Dene'), findsOneWidget);

      await tester.tap(find.text('Tekrar Dene'));
      await tester.pump();
      expect(retried, isTrue);
    },
  );
}
