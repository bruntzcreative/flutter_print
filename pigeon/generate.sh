#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

echo "Generating Pigeon messages..."
dart run pigeon --input pigeon/messages.dart

# Pigeon 27.3.2 adds trailing spaces to these response comments.
if [[ "$(uname)" == "Darwin" ]]; then
  sed -i '' -E '/FlutterPrintApi\.(prepareBatch|printBatch)\./s/[[:blank:]]+$//' flutter_print/linux/messages.h
else
  sed -i -E '/FlutterPrintApi\.(prepareBatch|printBatch)\./s/[[:blank:]]+$//' flutter_print/linux/messages.h
fi

echo "Copying Messages.swift to macOS..."
cp flutter_print/ios/flutter_print/Sources/flutter_print/Messages.swift \
   flutter_print/macos/flutter_print/Sources/flutter_print/Messages.swift

echo "Done."
