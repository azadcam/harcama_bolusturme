import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/ortak_repository.dart';

class OrtakErrorMapper {
  const OrtakErrorMapper._();

  static final RegExp _ibanPattern = RegExp(
    r'\bTR\d{2}(?:[\s\-]?\d{4}){5}[\s\-]?\d{2}\b',
    caseSensitive: false,
  );
  static final RegExp _jwtPattern = RegExp(
    r'eyJ[A-Za-z0-9_\-]+\.eyJ[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+',
  );
  static final RegExp _bearerPattern = RegExp(
    r'Bearer\s+[A-Za-z0-9\-._~+/]+=*',
    caseSensitive: false,
  );
  static final RegExp _emailPattern = RegExp(
    r'[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}',
  );

  /// Hassas verileri (IBAN, JWT, Bearer token ve e-posta) log çıktısında maskeler.
  static String sanitizeLogMessage(String raw) {
    return raw
        .replaceAll(_bearerPattern, 'Bearer [MASKED]')
        .replaceAll(_jwtPattern, '[JWT_MASKED]')
        .replaceAll(_ibanPattern, '[IBAN_MASKED]')
        .replaceAll(_emailPattern, '[EMAIL_MASKED]');
  }

  static void logError(
    Object error,
    StackTrace stackTrace, {
    required String context,
  }) {
    final safeMessage = sanitizeLogMessage(error.toString());
    debugPrint('[Ortak][$context] $safeMessage\n$stackTrace');
  }

  static OrtakException map(
    Object error,
    StackTrace stackTrace, {
    required String context,
    String? fallbackMessage,
  }) {
    if (error is OrtakException) return error;

    logError(error, stackTrace, context: context);

    if (error is SocketException ||
        error is TimeoutException ||
        error is HttpException) {
      return const OrtakException(
        'Bağlantı kurulamadı. İnternet bağlantınızı kontrol edip tekrar deneyin.',
        type: OrtakErrorType.network,
      );
    }

    if (error is AuthException) {
      return _mapAuthException(error);
    }

    if (error is PostgrestException) {
      return _mapPostgrestException(error, fallbackMessage: fallbackMessage);
    }

    if (error is StorageException) {
      return _mapStorageException(error, fallbackMessage: fallbackMessage);
    }

    final lower = error.toString().toLowerCase();
    if (lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('network is unreachable') ||
        lower.contains('connection closed') ||
        lower.contains('timeout')) {
      return const OrtakException(
        'Bağlantı kurulamadı. İnternet bağlantınızı kontrol edip tekrar deneyin.',
        type: OrtakErrorType.network,
      );
    }

    return OrtakException(
      fallbackMessage ?? 'Beklenmeyen bir hata oluştu. Lütfen tekrar deneyin.',
      type: OrtakErrorType.unexpected,
    );
  }

  static OrtakException _mapAuthException(AuthException exception) {
    final msg = exception.message.toLowerCase();
    if (msg.contains('invalid login credentials')) {
      return const OrtakException(
        'E-posta veya şifre hatalı.',
        type: OrtakErrorType.permission,
      );
    }
    if (msg.contains('email not confirmed')) {
      return const OrtakException(
        'Lütfen önce e-posta adresinizi doğrulayın.',
        type: OrtakErrorType.permission,
      );
    }
    if (msg.contains('user already registered')) {
      return const OrtakException(
        'Bu e-posta adresi zaten kayıtlı.',
        type: OrtakErrorType.validation,
      );
    }
    if (msg.contains('password')) {
      return const OrtakException(
        'Şifre en az 6 karakter olmalıdır.',
        type: OrtakErrorType.validation,
      );
    }
    if (msg.contains('network') || msg.contains('timeout')) {
      return const OrtakException(
        'Bağlantı kurulamadı. İnternet bağlantınızı kontrol edip tekrar deneyin.',
        type: OrtakErrorType.network,
      );
    }
    return const OrtakException(
      'Kimlik doğrulama işlemi tamamlanamadı. Lütfen bilgilerinizi kontrol edin.',
      type: OrtakErrorType.permission,
    );
  }

  static OrtakException _mapPostgrestException(
    PostgrestException exception, {
    String? fallbackMessage,
  }) {
    final code = exception.code ?? '';
    final message = exception.message.trim();

    if (code == '42501') {
      return OrtakException(
        message.isNotEmpty ? message : 'Bu işlem için yetkiniz bulunmuyor.',
        type: OrtakErrorType.permission,
      );
    }
    if (code == 'PGRST116') {
      return OrtakException(
        message.isNotEmpty ? message : 'İstenen kayıt bulunamadı.',
        type: OrtakErrorType.notFound,
      );
    }
    if (code == '23505') {
      return OrtakException(
        message.isNotEmpty ? message : 'Bu kayıt zaten mevcut.',
        type: OrtakErrorType.validation,
      );
    }
    if (code == '23514' || code == '22P02' || code == '23503') {
      return OrtakException(
        message.isNotEmpty ? message : 'Girilen bilgiler geçersiz.',
        type: OrtakErrorType.validation,
      );
    }
    if (code == 'P0001' && message.isNotEmpty) {
      final lower = message.toLowerCase();
      if (lower.contains('yetkiniz') || lower.contains('yalnızca')) {
        return OrtakException(message, type: OrtakErrorType.permission);
      }
      if (lower.contains('bulunamadı')) {
        return OrtakException(message, type: OrtakErrorType.notFound);
      }
      return OrtakException(message, type: OrtakErrorType.validation);
    }

    return OrtakException(
      message.isNotEmpty
          ? message
          : (fallbackMessage ??
                'İşlem sırasında bir veritabanı hatası oluştu.'),
      type: OrtakErrorType.unexpected,
    );
  }

  static OrtakException _mapStorageException(
    StorageException exception, {
    String? fallbackMessage,
  }) {
    final status = exception.statusCode;
    if (status == '401' || status == '403') {
      return const OrtakException(
        'Bu dosya üzerinde işlem yapma yetkiniz yok.',
        type: OrtakErrorType.permission,
      );
    }
    if (status == '404') {
      return const OrtakException(
        'İstenen dosya bulunamadı.',
        type: OrtakErrorType.notFound,
      );
    }
    return OrtakException(
      fallbackMessage ?? 'Dosya işlemi sırasında bir hata oluştu.',
      type: OrtakErrorType.unexpected,
    );
  }
}
