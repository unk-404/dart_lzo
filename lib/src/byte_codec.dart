import 'dart:typed_data';

import 'package:blit/convert.dart';

import 'codec.dart';
import 'container/lzop.dart';
import 'core/codec.dart';

mixin _BlockOperations implements ByteCodecOperations {
  LzoCodec get _codec;

  @override
  Uint8List encode(Uint8List input) {
    final engine = _codec;
    final output = Uint8List(engine.compressedSizeBound(input.length));
    return Uint8List.sublistView(output, 0, engine.compressInto(input, output));
  }

  @override
  int encodeInto(Uint8List input, Uint8List output) =>
      _codec.compressInto(input, output);

  @override
  Uint8List decode(
    Uint8List input, {
    int? expectedLength,
    int? maxOutputLength,
  }) {
    final limit = decodeLimit(expectedLength, maxOutputLength);
    if (limit == null) {
      throw ArgumentError('Raw LZO needs an output length or limit');
    }
    final output = Uint8List(limit);
    return Uint8List.sublistView(
      output,
      0,
      decodeInto(input, output, expectedLength: expectedLength),
    );
  }

  @override
  int decodeInto(Uint8List input, Uint8List output, {int? expectedLength}) {
    final limit = decodeLimit(expectedLength, output.length)!;
    final destination = limit == output.length
        ? output
        : Uint8List.sublistView(output, 0, limit);
    if (input.buffer == output.buffer) input = Uint8List.fromList(input);
    return checkDecodedLength(
      _codec.decompressInto(input, destination),
      expectedLength,
    );
  }
}

/// Configures a raw LZO block. Open a session to reuse its work tables.
final class LzoBlockCodec with _BlockOperations implements ByteCodec {
  const LzoBlockCodec(
    this.algorithm, {
    this.level = 0,
    this.quality = 9,
    this.dictionary,
  });
  const LzoBlockCodec.lzo1x({this.level = 0, this.quality = 9, this.dictionary})
    : algorithm = LzoAlgorithm.lzo1x;
  final LzoAlgorithm algorithm;
  final int level;
  final int quality;
  final Uint8List? dictionary;
  @override
  LzoCodec get _codec => lzoCodec(
    algorithm,
    level: level,
    quality: quality,
    dictionary: dictionary,
  );
  @override
  ByteCodecSession openSession() => _LzoSession(_codec);
  int maxEncodedLength(int length) => _codec.compressedSizeBound(length);
}

final class _LzoSession with _BlockOperations implements ByteCodecSession {
  _LzoSession(this._engine);
  LzoCodec? _engine;
  @override
  LzoCodec get _codec => _engine ?? (throw StateError('LZO session is closed'));
  @override
  void close() => _engine = null;
}

/// A complete lzop container, including its headers and checksums.
final class LzopCodec with StatelessByteCodec {
  const LzopCodec({this.options = const LzopOptions()});
  final LzopOptions options;
  @override
  Uint8List encode(Uint8List input) =>
      const Lzop().compress(input, options: options);
  @override
  int encodeInto(Uint8List input, Uint8List output) =>
      copyCodecOutput(encode(input), output);
  @override
  Uint8List decode(
    Uint8List input, {
    int? expectedLength,
    int? maxOutputLength,
  }) {
    final limit = decodeLimit(expectedLength, maxOutputLength);
    if (expectedLength != null) {
      final output = Uint8List(expectedLength);
      decodeInto(input, output, expectedLength: expectedLength);
      return output;
    }
    return const Lzop().decompress(input, maxOutputLength: limit);
  }

  @override
  int decodeInto(Uint8List input, Uint8List output, {int? expectedLength}) {
    final limit = decodeLimit(expectedLength, output.length)!;
    final destination = limit == output.length
        ? output
        : Uint8List.sublistView(output, 0, limit);
    return checkDecodedLength(
      const Lzop().decompressInto(input, destination),
      expectedLength,
    );
  }
}
