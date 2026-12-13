import 'dart:io' show Platform;

import 'package:flutter/services.dart';

/// iOS location permission, driven by the app itself (see ios/Runner/AppDelegate.swift).
/// The status getter is synchronous on the native side, so it never hangs.
class NativeLocation {
  static const _ch = MethodChannel('smartclass/location');
  static bool get available => Platform.isIOS;

  /// always | whenInUse | denied | restricted | notDetermined | unknown
  static Future<String> status() async => (await _ch.invokeMethod<String>('status')) ?? 'unknown';
  static Future<bool> servicesEnabled() async => (await _ch.invokeMethod<bool>('servicesEnabled')) ?? true;
  static Future<void> requestWhenInUse() => _ch.invokeMethod<bool>('requestWhenInUse');
  static Future<void> requestAlways() => _ch.invokeMethod<bool>('requestAlways');
  static Future<void> openSettings() => _ch.invokeMethod<bool>('openSettings');

  /// Turns the background keep-alive on or off (see power_plan.dart). Off lets iOS suspend the app until
  /// the phone walks into a classroom region. Never throws.
  static Future<void> setKeepAlive(bool on) async {
    if (!available) return;
    try {
      await _ch.invokeMethod<bool>('setKeepAlive', on).timeout(const Duration(seconds: 2));
    } catch (_) {}
  }

  /// foreground | inactive | background, straight from iOS. Null when unavailable; never throws.
  static Future<String?> appState() async {
    if (!available) return null;
    try {
      return await _ch.invokeMethod<String>('appState').timeout(const Duration(seconds: 2));
    } catch (_) {
      return null;
    }
  }

  /// The background keep-alive's state, e.g. "keep-alive on · 42 fixes · last 1s ago · background".
  /// Null when unavailable; never throws.
  static Future<String?> keepAliveStatus() async {
    if (!available) return null;
    try {
      return await _ch.invokeMethod<String>('keepAliveStatus').timeout(const Duration(seconds: 2));
    } catch (_) {
      return null;
    }
  }
}
