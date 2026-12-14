import 'dart:io';

// The same call path as serverpod_client: a dart:io HttpClient.
Future<void> main(List<String> args) async {
  final client = HttpClient();
  try {
    final request = await client.postUrl(Uri.parse(args[0]));
    await request.close();
  } on Object catch (error) {
    stdout.writeln('expected failure: ${error.runtimeType}');
  } finally {
    client.close(force: true);
  }
}
