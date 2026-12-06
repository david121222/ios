@rem
@rem Gradle wrapper script for Flutter Android builds
@rem This is a minimal wrapper; run `flutter create .` to regenerate a full wrapper.
@rem

@if "%DEBUG%"=="" @echo off
@rem Set local scope for the variables with Windows NT shell
if "%OS%"=="Windows_NT" setlocal

set DIRNAME=%~dp0
if "%DIRNAME%"=="" set DIRNAME=.
set APP_HOME=%DIRNAME%

set GRADLE_WRAPPER_JAR=%APP_HOME%\gradle\wrapper\gradle-wrapper.jar

if not exist "%GRADLE_WRAPPER_JAR%" (
    echo Gradle wrapper JAR not found. Please run 'flutter create .' to regenerate. >&2
    exit /b 1
)

java -jar "%GRADLE_WRAPPER_JAR%" %*