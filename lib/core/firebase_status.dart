import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether `Firebase.initializeApp` succeeded.
///
/// Everything online-facing checks this first. Offline play never does.
final firebaseReadyProvider = Provider<bool>((ref) => false);
