import 'dart:io';

import 'package:open_file/open_file.dart';
import 'package:path_provider/path_provider.dart';

/// Android/iOS: writes the PDF to the app's documents folder. Returns a
/// callback that opens it.
Future<Future<void> Function()> savePdf(List<int> bytes, String name) async {
  final dir = await getApplicationDocumentsDirectory();
  final path = '${dir.path}/$name';
  await File(path).writeAsBytes(bytes);
  return () async {
    await OpenFile.open(path);
  };
}
