import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_print/flutter_print.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const prefix =
      'dev.flutter.pigeon.flutter_print_platform_interface.FlutterPrintApi';
  const paths = ['/synthetic/index.pdf', '/synthetic/record.pdf'];
  const packet = ['/synthetic/packet.pdf'];

  test(
    'preparation forwards ordered sources and caller-owned output, awaiting native completion',
    () async {
      const channel = BasicMessageChannel<Object?>(
        '$prefix.prepareBatch',
        FlutterPrintApi.pigeonChannelCodec,
      );
      final received = Completer<List<Object?>>();
      final reply = Completer<Object?>();
      binding.defaultBinaryMessenger.setMockDecodedMessageHandler(channel, (
        message,
      ) {
        received.complete(message! as List<Object?>);
        return reply.future;
      });
      addTearDown(
        () => binding.defaultBinaryMessenger.setMockDecodedMessageHandler(
          channel,
          null,
        ),
      );
      var completed = false;
      final preparation = FlutterPrint.prepareBatch(
        paths,
        '/synthetic/packet.pdf',
      ).then((_) => completed = true);
      expect(await received.future, [paths, '/synthetic/packet.pdf']);
      expect(completed, isFalse);
      reply.complete([null]);
      await preparation;
      expect(completed, isTrue);
    },
  );

  test(
    'batch printing forwards one finalized file and waits for native consumption',
    () async {
      const channel = BasicMessageChannel<Object?>(
        '$prefix.printBatch',
        FlutterPrintApi.pigeonChannelCodec,
      );
      final received = Completer<List<Object?>>();
      final reply = Completer<Object?>();
      binding.defaultBinaryMessenger.setMockDecodedMessageHandler(channel, (
        message,
      ) {
        received.complete(message! as List<Object?>);
        return reply.future;
      });
      addTearDown(
        () => binding.defaultBinaryMessenger.setMockDecodedMessageHandler(
          channel,
          null,
        ),
      );
      final options = PrintOptions(
        printerAddress: 'synthetic-printer',
        copies: 2,
        duplexMode: DuplexMode.longEdge,
        pageRanges: [PageRange(start: 2, end: 2)],
      );
      var completed = false;
      final printing = FlutterPrint.printBatch(
        packet,
        options: options,
      ).then((_) => completed = true);
      final arguments = await received.future;
      expect(arguments.first, packet);
      final sentOptions = arguments[1]! as PrintOptions;
      expect(sentOptions.printerAddress, isNull);
      expect(sentOptions.pageRanges, isNull);
      expect(sentOptions.copies, 2);
      expect(sentOptions.duplexMode, DuplexMode.longEdge);
      expect(options.printerAddress, 'synthetic-printer');
      expect(options.pageRanges, hasLength(1));
      expect(completed, isFalse);
      reply.complete([null]);
      await printing;
      expect(completed, isTrue);
    },
  );

  for (final entry in <({String method, Future<void> Function() invoke})>[
    (
      method: 'prepareBatch',
      invoke: () => FlutterPrint.prepareBatch(paths, '/synthetic/packet.pdf'),
    ),
    (method: 'printBatch', invoke: () => FlutterPrint.printBatch(packet)),
  ]) {
    test('${entry.method} preserves native errors', () async {
      final channel = BasicMessageChannel<Object?>(
        '$prefix.${entry.method}',
        FlutterPrintApi.pigeonChannelCodec,
      );
      binding.defaultBinaryMessenger.setMockDecodedMessageHandler(channel, (
        _,
      ) async {
        return ['PRINT_ERROR', 'Synthetic native failure', null];
      });
      addTearDown(
        () => binding.defaultBinaryMessenger.setMockDecodedMessageHandler(
          channel,
          null,
        ),
      );
      await expectLater(
        entry.invoke(),
        throwsA(
          isA<PlatformException>().having(
            (error) => error.code,
            'code',
            'PRINT_ERROR',
          ),
        ),
      );
    });
  }
}
