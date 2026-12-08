@echo off
setlocal

cd /d "%~dp0.."

echo Generating Pigeon messages...
dart run pigeon --input pigeon/messages.dart
if %ERRORLEVEL% neq 0 (
  echo Pigeon generation failed.
  exit /b %ERRORLEVEL%
)

rem Pigeon 27.3.2 adds trailing spaces to these response comments.
powershell -NoProfile -Command "$generatedHeader = 'flutter_print/linux/messages.h'; $headerText = [IO.File]::ReadAllText($generatedHeader); [IO.File]::WriteAllText($generatedHeader, [regex]::Replace($headerText, '(?m)^([^\r\n]*FlutterPrintApi\.(?:prepareBatch|printBatch)\.)[ \t]+(?=\r?$)', '$1'))"
if %ERRORLEVEL% neq 0 exit /b %ERRORLEVEL%

echo Copying Messages.swift to macOS...
copy /Y "flutter_print\ios\flutter_print\Sources\flutter_print\Messages.swift" ^
        "flutter_print\macos\flutter_print\Sources\flutter_print\Messages.swift"
if %ERRORLEVEL% neq 0 (
  echo Copy failed.
  exit /b %ERRORLEVEL%
)

echo Done.
