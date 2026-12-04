import 'dart:io';

bool get runningUnderFlutterTest => Platform.environment.containsKey('FLUTTER_TEST');
